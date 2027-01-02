package httpapi

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/dhowden/tag"
	"github.com/guohuiyuan/music-lib/model"
)

func TestEmbedFileMetadataEndpointWritesAudioTags(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "song.mp3")
	audio := append([]byte{0xff, 0xfb, 0x90, 0x64}, bytes.Repeat([]byte{0}, 512)...)
	if err := os.WriteFile(path, audio, 0o600); err != nil {
		t.Fatal(err)
	}
	handler := newOnlineTestServer(t, &httpTestProvider{})
	body, _ := json.Marshal(map[string]any{
		"path":       path,
		"title":      "New Title",
		"artist":     "New Artist",
		"album":      "New Album",
		"embedCover": false,
	})
	response := onlineRequest(t, handler, http.MethodPost, "/api/v1/files/embed-metadata", string(body))
	if response.Code != http.StatusOK {
		t.Fatalf("embed status = %d body=%s", response.Code, response.Body)
	}
	if strings.Contains(response.Body.String(), `"coverEmbedded":true`) {
		t.Fatalf("cover should not be embedded: %s", response.Body)
	}
	file, err := os.Open(path)
	if err != nil {
		t.Fatal(err)
	}
	defer file.Close()
	parsed, err := tag.ReadFrom(file)
	if err != nil {
		t.Fatal(err)
	}
	if parsed.Title() != "New Title" || parsed.Artist() != "New Artist" || parsed.Album() != "New Album" {
		t.Fatalf("tags = %q/%q/%q", parsed.Title(), parsed.Artist(), parsed.Album())
	}
}

func TestDownloadEmbedsTagsAndReplaceOrFinalizeConversion(t *testing.T) {
	audio := append([]byte{0xff, 0xfb, 0x90, 0x64}, bytes.Repeat([]byte{0}, 512)...)
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Length", strconv.Itoa(len(audio)))
		_, _ = w.Write(audio)
	}))
	defer server.Close()
	provider := &httpTestProvider{
		streamFunc: func(song *model.Song, quality, cookie string) (string, error) {
			return server.URL + "/audio.mp3", nil
		},
	}
	handler := newOnlineTestServer(t, provider)
	enableOnline(t, handler)

	waitJob := func(id string, done func(map[string]any) bool) map[string]any {
		t.Helper()
		deadline := time.Now().Add(5 * time.Second)
		for {
			response := onlineRequest(t, handler, http.MethodGet, "/api/v1/downloads/"+id, "")
			if response.Code != http.StatusOK {
				t.Fatalf("poll status = %d: %s", response.Code, response.Body)
			}
			var job map[string]any
			if err := json.Unmarshal(response.Body.Bytes(), &job); err != nil {
				t.Fatal(err)
			}
			if done(job) {
				return job
			}
			if time.Now().After(deadline) {
				t.Fatalf("download did not reach expected state: %#v", job)
			}
			time.Sleep(20 * time.Millisecond)
		}
	}

	// 1. Filename template and automatic tag embedding on completion.
	body := `{"source":"mock","song":{"id":"t1","name":"Track","artist":"Artist","album":"Album","source":"mock","ext":"mp3"},"quality":"high","filenameTemplate":"{title} - {artist}","embedCover":false}`
	response := onlineRequest(t, handler, http.MethodPost, "/api/v1/downloads", body)
	if response.Code != http.StatusAccepted {
		t.Fatalf("create status = %d: %s", response.Code, response.Body)
	}
	var created struct {
		ID string `json:"id"`
	}
	if err := json.Unmarshal(response.Body.Bytes(), &created); err != nil {
		t.Fatal(err)
	}
	completed := waitJob(created.ID, func(job map[string]any) bool {
		return job["status"] == "completed" && job["metadataEmbedded"] == true
	})
	path, _ := completed["filePath"].(string)
	if filepath.Base(path) != "Track - Artist.mp3" {
		t.Fatalf("download filename = %q", filepath.Base(path))
	}
	file, err := os.Open(path)
	if err != nil {
		t.Fatal(err)
	}
	parsed, err := tag.ReadFrom(file)
	_ = file.Close()
	if err != nil {
		t.Fatal(err)
	}
	if parsed.Title() != "Track" || parsed.Artist() != "Artist" || parsed.Album() != "Album" || parsed.Picture() != nil {
		t.Fatalf("download tags = %q/%q/%q cover=%v", parsed.Title(), parsed.Artist(), parsed.Album(), parsed.Picture() != nil)
	}

	// 2. A conversion job must leave tags to the client and support finalize.
	convertBody := `{"source":"mock","song":{"id":"t2","name":"Finalize","artist":"Artist","album":"Album","source":"mock","ext":"mp3"},"quality":"high","targetFormat":"flac","embedCover":false}`
	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/downloads", convertBody)
	if response.Code != http.StatusAccepted {
		t.Fatalf("create convert status = %d: %s", response.Code, response.Body)
	}
	if err := json.Unmarshal(response.Body.Bytes(), &created); err != nil {
		t.Fatal(err)
	}
	converted := waitJob(created.ID, func(job map[string]any) bool {
		return job["status"] == "completed"
	})
	if converted["metadataEmbedded"] == true || converted["targetFormat"] != "flac" {
		t.Fatalf("conversion job should wait for client: %#v", converted)
	}
	finalize := onlineRequest(t, handler, http.MethodPost, "/api/v1/downloads/"+created.ID+"/finalize", "")
	if finalize.Code != http.StatusOK {
		t.Fatalf("finalize status = %d: %s", finalize.Code, finalize.Body)
	}
	waitJob(created.ID, func(job map[string]any) bool {
		return job["metadataEmbedded"] == true && job["targetFormat"] == nil
	})

	// 3. Replace endpoint accepts converted file, embeds tags and removes old file.
	replaceBody := `{"source":"mock","song":{"id":"t3","name":"Replace","artist":"Artist","album":"Album","source":"mock","ext":"mp3"},"quality":"high","targetFormat":"flac","embedCover":false}`
	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/downloads", replaceBody)
	if response.Code != http.StatusAccepted {
		t.Fatalf("create replace status = %d: %s", response.Code, response.Body)
	}
	if err := json.Unmarshal(response.Body.Bytes(), &created); err != nil {
		t.Fatal(err)
	}
	replaceJob := waitJob(created.ID, func(job map[string]any) bool {
		return job["status"] == "completed"
	})
	oldPath, _ := replaceJob["filePath"].(string)
	convertedPath := filepath.Join(filepath.Dir(oldPath), "replace-converted.flac")
	flac := bytes.NewBufferString("fLaC")
	flac.Write([]byte{0x80, 0x00, 0x00, 0x22})
	flac.Write(make([]byte, 34))
	flac.Write([]byte{0xff, 0xf8, 0x69, 0x08, 0x00, 0x00, 0x00, 0x00})
	if err := os.WriteFile(convertedPath, flac.Bytes(), 0o600); err != nil {
		t.Fatal(err)
	}
	payload, _ := json.Marshal(map[string]string{"path": convertedPath})
	replace := onlineRequest(t, handler, http.MethodPost, "/api/v1/downloads/"+created.ID+"/replace", string(payload))
	if replace.Code != http.StatusOK {
		t.Fatalf("replace status = %d: %s", replace.Code, replace.Body)
	}
	if _, err := os.Stat(oldPath); !os.IsNotExist(err) {
		t.Fatalf("original download file still exists: %v", err)
	}
	data, err := os.ReadFile(convertedPath)
	if err != nil {
		t.Fatal(err)
	}
	for _, needle := range [][]byte{[]byte("TITLE=Replace"), []byte("ARTIST=Artist"), []byte("ALBUM=Album")} {
		if !bytes.Contains(data, needle) {
			t.Fatalf("converted file missing %q", needle)
		}
	}
}
