package downloads

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

func waitJob(t *testing.T, manager *Manager, id string, ready func(Job) bool) Job {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for time.Now().Before(deadline) {
		job, ok := manager.Get(id)
		if ok && ready(job) {
			return job
		}
		time.Sleep(10 * time.Millisecond)
	}
	job, _ := manager.Get(id)
	t.Fatalf("job %s did not reach expected state: %#v", id, job)
	return Job{}
}

func TestDownloadCompletesChecksumsAndDeduplicates(t *testing.T) {
	payload := bytes.Repeat([]byte("qilv-audio-"), 2048)
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Length", strconv.Itoa(len(payload)))
		_, _ = w.Write(payload)
	}))
	defer server.Close()

	manager, err := NewManager(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	first, err := manager.Enqueue(Request{
		Source: "mock", SongID: "song-1", Name: "Track", Artist: "Artist",
		Quality: "high", Format: "mp3", URL: server.URL + "/audio",
	})
	if err != nil {
		t.Fatal(err)
	}
	first = waitJob(t, manager, first.ID, func(job Job) bool { return job.Status == StatusCompleted })
	wantSum := sha256.Sum256(payload)
	wantChecksum := hex.EncodeToString(wantSum[:])
	if first.Checksum != wantChecksum || first.Bytes != int64(len(payload)) || first.FilePath == "" {
		t.Fatalf("completed job = %#v", first)
	}
	content, err := os.ReadFile(first.FilePath)
	if err != nil || !bytes.Equal(content, payload) {
		t.Fatalf("downloaded file mismatch, err = %v", err)
	}

	again, err := manager.Enqueue(Request{
		Source: "mock", SongID: "song-1", Name: "Track", Artist: "Artist",
		Quality: "high", Format: "mp3", URL: server.URL + "/audio",
	})
	if err != nil {
		t.Fatal(err)
	}
	if again.ID != first.ID || !again.Duplicate {
		t.Fatalf("same song enqueue = %#v, want duplicate of %s", again, first.ID)
	}

	second, err := manager.Enqueue(Request{
		Source: "mock", SongID: "song-2", Name: "Other Name", Artist: "Artist",
		Quality: "high", Format: "mp3", URL: server.URL + "/audio",
	})
	if err != nil {
		t.Fatal(err)
	}
	second = waitJob(t, manager, second.ID, func(job Job) bool { return job.Status == StatusCompleted })
	if !second.Duplicate || second.DuplicateOf != first.ID || second.FilePath != first.FilePath {
		t.Fatalf("checksum duplicate job = %#v, want duplicate of %s", second, first.ID)
	}
	entries, err := os.ReadDir(manager.Dir())
	if err != nil {
		t.Fatal(err)
	}
	audioFiles := 0
	for _, entry := range entries {
		if strings.HasSuffix(entry.Name(), ".mp3") {
			audioFiles++
		}
	}
	if audioFiles != 1 {
		t.Fatalf("audio file count = %d, want 1", audioFiles)
	}
	if err := manager.Remove(first.ID); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(first.FilePath); !os.IsNotExist(err) {
		t.Fatalf("completed file was not removed: %v", err)
	}
}

func TestPublishRemovesStagedFileAndMarksDuplicateJobs(t *testing.T) {
	payload := bytes.Repeat([]byte("qilv-publish-"), 1024)
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Length", strconv.Itoa(len(payload)))
		_, _ = w.Write(payload)
	}))
	defer server.Close()

	manager, err := NewManager(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	first, err := manager.Enqueue(Request{
		Source: "mock", SongID: "song-1", Name: "Track", Artist: "Artist",
		Quality: "high", Format: "mp3", URL: server.URL + "/audio",
	})
	if err != nil {
		t.Fatal(err)
	}
	first = waitJob(t, manager, first.ID, func(job Job) bool { return job.Status == StatusCompleted })
	duplicate, err := manager.Enqueue(Request{
		Source: "mock", SongID: "song-2", Name: "Other", Artist: "Artist",
		Quality: "high", Format: "mp3", URL: server.URL + "/audio",
	})
	if err != nil {
		t.Fatal(err)
	}
	duplicate = waitJob(t, manager, duplicate.ID, func(job Job) bool { return job.Status == StatusCompleted })
	if !duplicate.Duplicate || duplicate.FilePath != first.FilePath {
		t.Fatalf("duplicate job = %#v", duplicate)
	}

	published, err := manager.Publish(
		first.ID,
		"content://media/external/audio/media/42",
		"/storage/emulated/0/Music/qilv/Track.mp3",
	)
	if err != nil {
		t.Fatal(err)
	}
	if published.PublicURI != "content://media/external/audio/media/42" ||
		published.PublicPath != "/storage/emulated/0/Music/qilv/Track.mp3" {
		t.Fatalf("published job = %#v", published)
	}
	if _, err := os.Stat(first.FilePath); !os.IsNotExist(err) {
		t.Fatalf("staged file still exists after publish: %v", err)
	}
	updatedDuplicate, ok := manager.Get(duplicate.ID)
	if !ok || updatedDuplicate.PublicURI != published.PublicURI ||
		updatedDuplicate.PublicPath != published.PublicPath {
		t.Fatalf("duplicate job was not published: %#v", updatedDuplicate)
	}
	again, err := manager.Enqueue(Request{
		Source: "mock", SongID: "song-1", Name: "Track", Artist: "Artist",
		Quality: "high", Format: "mp3", URL: server.URL + "/audio",
	})
	if err != nil || !again.Duplicate || again.PublicURI != published.PublicURI {
		t.Fatalf("published duplicate lookup = %#v, err = %v", again, err)
	}
}

func TestDownloadNotifiesCompletionCallback(t *testing.T) {
	payload := []byte("qilv-callback")
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		_, _ = w.Write(payload)
	}))
	defer server.Close()
	manager, err := NewManager(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	completed := make(chan Job, 1)
	manager.SetOnComplete(func(job Job) { completed <- job })
	job, err := manager.Enqueue(Request{
		Source: "mock", SongID: "song-1", Name: "Track", Artist: "Artist",
		Quality: "auto", Format: "mp3", URL: server.URL,
	})
	if err != nil {
		t.Fatal(err)
	}
	select {
	case done := <-completed:
		if done.ID != job.ID || done.Status != StatusCompleted || done.FilePath == "" {
			t.Fatalf("callback job = %#v", done)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("completion callback was not invoked")
	}
}

func TestPauseAndResumeUsesHTTPRange(t *testing.T) {
	payload := bytes.Repeat([]byte("0123456789abcdef"), 8192) // 128 KiB
	var requests atomic.Int32
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		attempt := requests.Add(1)
		if rangeHeader := r.Header.Get("Range"); rangeHeader != "" {
			var offset int
			if _, err := fmt.Sscanf(rangeHeader, "bytes=%d-", &offset); err != nil || offset <= 0 || offset >= len(payload) {
				http.Error(w, "bad range", http.StatusRequestedRangeNotSatisfiable)
				return
			}
			w.Header().Set("Accept-Ranges", "bytes")
			w.Header().Set("Content-Range", fmt.Sprintf("bytes %d-%d/%d", offset, len(payload)-1, len(payload)))
			w.Header().Set("Content-Length", strconv.Itoa(len(payload)-offset))
			w.WriteHeader(http.StatusPartialContent)
			_, _ = w.Write(payload[offset:])
			return
		}
		if attempt != 1 {
			http.Error(w, "unexpected second full request", http.StatusBadRequest)
			return
		}
		w.Header().Set("Accept-Ranges", "bytes")
		w.Header().Set("Content-Length", strconv.Itoa(len(payload)))
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write(payload[:4096])
		if flusher, ok := w.(http.Flusher); ok {
			flusher.Flush()
		}
		<-r.Context().Done()
	}))
	defer server.Close()

	manager, err := NewManager(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	job, err := manager.Enqueue(Request{
		Source: "mock", SongID: "stream-1", Name: "Stream", Artist: "Artist",
		Quality: "auto", Format: "mp3", URL: server.URL + "/stream",
	})
	if err != nil {
		t.Fatal(err)
	}
	waitJob(t, manager, job.ID, func(job Job) bool { return job.Bytes >= 4096 })
	paused, err := manager.Pause(job.ID)
	if err != nil {
		t.Fatal(err)
	}
	if paused.Status != StatusPaused || paused.Bytes < 4096 || !paused.Resumable {
		t.Fatalf("paused job = %#v", paused)
	}
	if _, err := manager.Resume(job.ID); err != nil {
		t.Fatal(err)
	}
	completed := waitJob(t, manager, job.ID, func(job Job) bool {
		return job.Status == StatusCompleted || job.Status == StatusFailed
	})
	if completed.Status != StatusCompleted {
		t.Fatalf("resumed job = %#v", completed)
	}
	content, err := os.ReadFile(completed.FilePath)
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(content, payload) {
		t.Fatalf("resumed content mismatch: got %d bytes, want %d", len(content), len(payload))
	}
	sum := sha256.Sum256(payload)
	if completed.Checksum != hex.EncodeToString(sum[:]) {
		t.Fatalf("checksum = %s", completed.Checksum)
	}
	if requests.Load() != 2 {
		t.Fatalf("requests = %d, want 2", requests.Load())
	}
}

func TestOpenFileRequiresCompletedDownloadInsideDir(t *testing.T) {
	payload := []byte("qilv-open-file")
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		_, _ = w.Write(payload)
	}))
	defer server.Close()
	manager, err := NewManager(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	if _, _, err := manager.OpenFile("missing"); !errors.Is(err, ErrNotFound) {
		t.Fatalf("missing OpenFile error = %v", err)
	}
	job, err := manager.Enqueue(Request{
		Source: "mock", SongID: "open-1", Name: "Open", Artist: "Artist",
		Quality: "auto", Format: "mp3", URL: server.URL,
	})
	if err != nil {
		t.Fatal(err)
	}
	job = waitJob(t, manager, job.ID, func(job Job) bool { return job.Status == StatusCompleted })
	opened, file, err := manager.OpenFile(job.ID)
	if err != nil {
		t.Fatal(err)
	}
	content, err := io.ReadAll(file)
	_ = file.Close()
	if err != nil || !bytes.Equal(content, payload) || opened.ID != job.ID {
		t.Fatalf("OpenFile = %q, err = %v", content, err)
	}
	if err := os.Remove(job.FilePath); err != nil {
		t.Fatal(err)
	}
	if _, _, err := manager.OpenFile(job.ID); !errors.Is(err, ErrFileMissing) {
		t.Fatalf("missing file OpenFile error = %v", err)
	}
}

func TestInterruptedJobsRecoverOnRestart(t *testing.T) {
	dir := t.TempDir()
	now := time.Now().UTC()
	raw, err := json.Marshal([]*Job{{
		ID: "interrupted", Source: "mock", SongID: "s1", Name: "Track",
		Quality: "auto", Format: "mp3", Status: StatusDownloading,
		Bytes: 10, Total: 100, CreatedAt: now, UpdatedAt: now,
	}})
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "jobs.json"), raw, 0o600); err != nil {
		t.Fatal(err)
	}
	part := filepath.Join(dir, "Track.part")
	if err := os.WriteFile(part, []byte("partial"), 0o600); err != nil {
		t.Fatal(err)
	}
	manager, err := NewManager(dir)
	if err != nil {
		t.Fatal(err)
	}
	job, ok := manager.Get("interrupted")
	if !ok || job.Status != StatusFailed || job.ErrorCode != "download_interrupted" {
		t.Fatalf("recovered job = %#v, ok = %v", job, ok)
	}
	if _, err := os.Stat(part); !os.IsNotExist(err) {
		t.Fatalf("stale partial file was not cleaned: %v", err)
	}
}

func TestRenderFilenameTemplate(t *testing.T) {
	job := &Job{
		SongID: "song-9", Name: "夜曲", Artist: "周杰伦",
		Album: "十一月的萧邦",
	}
	cases := map[string]string{
		"":                             "周杰伦 - 夜曲",
		"{title} - {artist}":           "夜曲 - 周杰伦",
		"{artist}_{album}_{title}":     "周杰伦_十一月的萧邦_夜曲",
		"{artist} - {title} {missing}": "周杰伦 - 夜曲 {missing}",
		"{artist}/{title}":             "周杰伦_夜曲",
		"{id}":                         "song-9",
	}
	for template, want := range cases {
		if got := renderFilename(template, job); got != want {
			t.Fatalf("renderFilename(%q) = %q, want %q", template, got, want)
		}
	}
	emptyArtist := &Job{SongID: "x", Name: "Song"}
	if got := renderFilename("{artist} - {title}", emptyArtist); got != "Song" {
		t.Fatalf("empty artist filename = %q, want Song", got)
	}
}

func TestDownloadRenamesToDetectedAudioFormat(t *testing.T) {
	payload := append([]byte("OggS"), bytes.Repeat([]byte{0x01, 0x02}, 2048)...)
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		http.ServeContent(w, r, "track.mp3", time.Now(), bytes.NewReader(payload))
	}))
	defer server.Close()
	manager, err := NewManager(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	job, err := manager.Enqueue(Request{
		Source: "qq", SongID: "song-ogg", Name: "Track", Artist: "Artist",
		Quality: "ultra", Format: "mp3", URL: server.URL + "/track.ogg",
	})
	if err != nil {
		t.Fatal(err)
	}
	job = waitJob(t, manager, job.ID, func(job Job) bool { return job.Status == StatusCompleted })
	if job.Format != "ogg" || !strings.HasSuffix(job.FilePath, ".ogg") {
		t.Fatalf("completed format/path = %q, %q; want ogg suffix", job.Format, job.FilePath)
	}
	data, err := os.ReadFile(job.FilePath)
	if err != nil || !bytes.Equal(data, payload) {
		t.Fatalf("downloaded ogg content mismatch, err = %v", err)
	}
}
