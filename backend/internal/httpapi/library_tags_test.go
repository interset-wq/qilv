package httpapi

import (
	"bytes"
	"context"
	"encoding/json"
	"image"
	"image/color"
	"image/png"
	"net/http"
	"os"
	"path/filepath"
	"testing"

	"github.com/dhowden/tag"
	"github.com/interset-wq/qilv/backend/internal/assistant"
	"github.com/interset-wq/qilv/backend/internal/library"
	"github.com/interset-wq/qilv/backend/internal/sources"
	"github.com/interset-wq/qilv/backend/internal/storage"
)

func testPNGCover(t *testing.T) []byte {
	t.Helper()
	img := image.NewNRGBA(image.Rect(0, 0, 4, 4))
	for y := 0; y < 4; y++ {
		for x := 0; x < 4; x++ {
			img.SetNRGBA(x, y, color.NRGBA{R: 30, G: 160, B: 140, A: 255})
		}
	}
	var buf bytes.Buffer
	if err := png.Encode(&buf, img); err != nil {
		t.Fatal(err)
	}
	return buf.Bytes()
}

func TestEmbedLibraryTrackTagsBatch(t *testing.T) {
	ctx := context.Background()
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = store.Close() })
	server := NewServerWithServices(
		store, "secret", library.NewScanner(store),
		sources.NewWithSources(nil), assistant.NewService(store),
	)
	if server.downloads != nil {
		t.Cleanup(server.downloads.Close)
	}
	handler := server.Handler()

	dir := t.TempDir()
	mp3Path := filepath.Join(dir, "song.mp3")
	mp3Bytes := append([]byte{0xff, 0xfb, 0x90, 0x64}, bytes.Repeat([]byte{0}, 512)...)
	if err := os.WriteFile(mp3Path, mp3Bytes, 0o600); err != nil {
		t.Fatal(err)
	}
	flacPath := filepath.Join(dir, "song.flac")
	var flac bytes.Buffer
	flac.WriteString("fLaC")
	flac.Write([]byte{0x80, 0x00, 0x00, 0x22})
	flac.Write(make([]byte, 34))
	flac.Write([]byte{0xff, 0xf8, 0x69, 0x08, 0x00, 0x00, 0x00, 0x00})
	if err := os.WriteFile(flacPath, flac.Bytes(), 0o600); err != nil {
		t.Fatal(err)
	}
	wavPath := filepath.Join(dir, "song.wav")
	if err := os.WriteFile(wavPath, []byte("RIFF0000WAVE"), 0o600); err != nil {
		t.Fatal(err)
	}
	missingPath := filepath.Join(dir, "missing.mp3")
	contentPath := "content://media/external/audio/media/1"
	unknownPath := filepath.Join(dir, "unknown.mp3")
	if err := os.WriteFile(unknownPath, mp3Bytes, 0o600); err != nil {
		t.Fatal(err)
	}
	for _, track := range []storage.Track{
		{Path: mp3Path, Title: "Tag Title", Artist: "Tag Artist", Album: "Tag Album", Format: "mp3", Size: int64(len(mp3Bytes))},
		{Path: flacPath, Title: "Flac Title", Artist: "Flac Artist", Album: "Flac Album", Format: "flac", Size: int64(flac.Len())},
		{Path: wavPath, Title: "Wav Title", Artist: "Wav Artist", Format: "wav", Size: 12},
		{Path: missingPath, Title: "Missing", Format: "mp3", Size: 100},
		{Path: contentPath, Title: "Content", Format: "mp3", Size: 100},
	} {
		if err := store.UpsertTrack(ctx, track); err != nil {
			t.Fatal(err)
		}
	}
	if err := server.covers.SaveLocal(mp3Path, testPNGCover(t)); err != nil {
		t.Fatal(err)
	}

	body, _ := json.Marshal(map[string]any{
		"paths": []string{
			mp3Path, flacPath, wavPath, missingPath, contentPath, unknownPath, mp3Path,
		},
		"embedCover": true,
	})
	response := onlineRequest(t, handler, http.MethodPost, "/api/v1/library/tracks/embed-tags", string(body))
	if response.Code != http.StatusOK {
		t.Fatalf("embed batch status = %d body=%s", response.Code, response.Body)
	}
	var summary struct {
		Embedded int `json:"embedded"`
		Skipped  int `json:"skipped"`
		Failed   int `json:"failed"`
		Results  []struct {
			Path          string `json:"path"`
			Status        string `json:"status"`
			Code          string `json:"code"`
			Size          int64  `json:"size"`
			CoverEmbedded bool   `json:"coverEmbedded"`
		} `json:"results"`
	}
	if err := json.Unmarshal(response.Body.Bytes(), &summary); err != nil {
		t.Fatal(err)
	}
	if summary.Embedded != 2 || summary.Skipped != 3 || summary.Failed != 1 || len(summary.Results) != 6 {
		t.Fatalf("summary = %#v", summary)
	}
	byPath := map[string]int{}
	for index, result := range summary.Results {
		byPath[result.Path] = index
	}
	expectStatus := func(path, status, code string) {
		t.Helper()
		index, ok := byPath[path]
		if !ok {
			t.Fatalf("missing result for %s", path)
		}
		result := summary.Results[index]
		if result.Status != status || result.Code != code {
			t.Fatalf("%s result = %s/%s, want %s/%s", path, result.Status, result.Code, status, code)
		}
	}
	expectStatus(mp3Path, "embedded", "")
	expectStatus(flacPath, "embedded", "")
	expectStatus(wavPath, "skipped", "unsupported_format")
	expectStatus(missingPath, "failed", "file_not_found")
	expectStatus(contentPath, "skipped", "unsupported_path")
	expectStatus(unknownPath, "skipped", "track_not_found")
	if !summary.Results[byPath[mp3Path]].CoverEmbedded {
		t.Fatal("expected stored local cover to be embedded into MP3")
	}
	if summary.Results[byPath[flacPath]].CoverEmbedded {
		t.Fatal("FLAC had no stored cover and should not report one")
	}

	mp3File, err := os.Open(mp3Path)
	if err != nil {
		t.Fatal(err)
	}
	parsed, err := tag.ReadFrom(mp3File)
	_ = mp3File.Close()
	if err != nil {
		t.Fatal(err)
	}
	if parsed.Title() != "Tag Title" || parsed.Artist() != "Tag Artist" ||
		parsed.Album() != "Tag Album" || parsed.Picture() == nil {
		t.Fatalf("MP3 tags = %q/%q/%q cover=%v",
			parsed.Title(), parsed.Artist(), parsed.Album(), parsed.Picture() != nil)
	}
	flacData, err := os.ReadFile(flacPath)
	if err != nil {
		t.Fatal(err)
	}
	for _, needle := range [][]byte{
		[]byte("TITLE=Flac Title"), []byte("ARTIST=Flac Artist"), []byte("ALBUM=Flac Album"),
	} {
		if !bytes.Contains(flacData, needle) {
			t.Fatalf("FLAC output missing %q", needle)
		}
	}

	tracks, err := store.Tracks(ctx, "", 20)
	if err != nil {
		t.Fatal(err)
	}
	mp3Stat, err := os.Stat(mp3Path)
	if err != nil {
		t.Fatal(err)
	}
	found := false
	for _, track := range tracks {
		if track.Path == mp3Path {
			found = true
			if track.Size != mp3Stat.Size() || track.Title != "Tag Title" {
				t.Fatalf("indexed mp3 after tag write = %#v, stat size = %d", track, mp3Stat.Size())
			}
		}
	}
	if !found {
		t.Fatal("mp3 track disappeared from library index")
	}
}

func TestEmbedLibraryTrackTagsRejectsEmptyPaths(t *testing.T) {
	handler := newOnlineTestServer(t, &httpTestProvider{})
	response := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/embed-tags", `{"paths":["  "],"embedCover":false}`)
	if response.Code != http.StatusBadRequest || errorCode(t, response) != "invalid_paths" {
		t.Fatalf("empty paths response = %d: %s", response.Code, response.Body)
	}
}
