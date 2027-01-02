package httpapi

import (
	"context"
	"encoding/json"
	"net/http"
	"os"
	"path/filepath"
	"testing"

	"github.com/interset-wq/qilv/backend/internal/assistant"
	"github.com/interset-wq/qilv/backend/internal/library"
	"github.com/interset-wq/qilv/backend/internal/sources"
	"github.com/interset-wq/qilv/backend/internal/storage"
)

func TestLibraryGapsAndSaveLyrics(t *testing.T) {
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
	gapPath := filepath.Join(dir, "gap.mp3")
	completePath := filepath.Join(dir, "complete.mp3")
	for _, path := range []string{gapPath, completePath} {
		if err := os.WriteFile(path, []byte("audio-bytes"), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	if err := os.WriteFile(
		filepath.Join(dir, "complete.lrc"), []byte("[00:00]complete"), 0o600,
	); err != nil {
		t.Fatal(err)
	}
	if err := server.covers.SaveLocal(completePath, testPNGCover(t)); err != nil {
		t.Fatal(err)
	}
	contentPath := "content://media/external/audio/media/7"
	for _, track := range []storage.Track{
		{Path: gapPath, Title: "Gap", Artist: "Artist", Format: "mp3", Size: 11},
		{Path: completePath, Title: "Complete", Artist: "Artist", Format: "mp3", Size: 11},
		{Path: contentPath, Title: "Content", Artist: "Artist", Format: "mp3", Size: 11},
	} {
		if err := store.UpsertTrack(ctx, track); err != nil {
			t.Fatal(err)
		}
	}

	response := onlineRequest(t, handler, http.MethodGet, "/api/v1/toolbox/library-gaps", "")
	if response.Code != http.StatusOK {
		t.Fatalf("gaps status = %d body=%s", response.Code, response.Body)
	}
	var gaps struct {
		Tracks []struct {
			Track              storage.Track `json:"track"`
			MissingCover       bool          `json:"missingCover"`
			MissingLyrics      bool          `json:"missingLyrics"`
			ContentLyricsCheck bool          `json:"contentLyricsCheck"`
		} `json:"tracks"`
		MissingCover  int  `json:"missingCover"`
		MissingLyrics int  `json:"missingLyrics"`
		Total         int  `json:"total"`
		Truncated     bool `json:"truncated"`
	}
	if err := json.Unmarshal(response.Body.Bytes(), &gaps); err != nil {
		t.Fatal(err)
	}
	if gaps.MissingCover != 2 || gaps.MissingLyrics != 1 || gaps.Total != 2 ||
		gaps.Truncated || len(gaps.Tracks) != 2 {
		t.Fatalf("gaps = %#v", gaps)
	}
	byPath := map[string]bool{}
	for _, gap := range gaps.Tracks {
		byPath[gap.Track.Path] = gap.MissingCover && gap.MissingLyrics
	}
	if !byPath[gapPath] {
		t.Fatalf("gap track = %#v", gaps.Tracks)
	}
	if _, ok := byPath[completePath]; ok {
		t.Fatal("complete track should not be listed")
	}
	contentGap := false
	for _, gap := range gaps.Tracks {
		if gap.Track.Path == contentPath {
			contentGap = gap.MissingCover && !gap.MissingLyrics && gap.ContentLyricsCheck
		}
		if gap.Track.Path == gapPath && gap.ContentLyricsCheck {
			t.Fatalf("filesystem gap marked for content lyrics check: %#v", gap)
		}
	}
	if !contentGap {
		t.Fatalf("content track gap = %#v", gaps.Tracks)
	}

	lyricsBody, _ := json.Marshal(map[string]any{
		"path": gapPath, "lyrics": "[00:00]saved lyric\n[00:05]next",
	})
	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/tracks/lyrics", string(lyricsBody))
	if response.Code != http.StatusOK {
		t.Fatalf("save lyrics status = %d body=%s", response.Code, response.Body)
	}
	sidecar := filepath.Join(dir, "gap.lrc")
	if data, err := os.ReadFile(sidecar); err != nil || string(data) != "[00:00]saved lyric\n[00:05]next" {
		t.Fatalf("sidecar = %q, err = %v", data, err)
	}
	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/tracks/lyrics", string(lyricsBody))
	if response.Code != http.StatusConflict || errorCode(t, response) != "lyrics_exists" {
		t.Fatalf("second save status = %d body=%s", response.Code, response.Body)
	}
	if data, _ := os.ReadFile(sidecar); string(data) != "[00:00]saved lyric\n[00:05]next" {
		t.Fatalf("existing sidecar was overwritten: %q", data)
	}
	contentBody, _ := json.Marshal(map[string]any{"path": contentPath, "lyrics": "[00:00]x"})
	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/tracks/lyrics", string(contentBody))
	if response.Code != http.StatusBadRequest || errorCode(t, response) != "unsupported_path" {
		t.Fatalf("content save status = %d body=%s", response.Code, response.Body)
	}
	emptyBody, _ := json.Marshal(map[string]any{"path": gapPath, "lyrics": "   "})
	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/tracks/lyrics", string(emptyBody))
	if response.Code != http.StatusBadRequest || errorCode(t, response) != "lyrics_empty" {
		t.Fatalf("empty save status = %d body=%s", response.Code, response.Body)
	}

	missingCoverBody, _ := json.Marshal(map[string]any{
		"path": gapPath, "url": "file:///etc/passwd",
	})
	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/tracks/cover", string(missingCoverBody))
	if response.Code != http.StatusBadRequest || errorCode(t, response) != "invalid_cover_url" {
		t.Fatalf("invalid cover status = %d body=%s", response.Code, response.Body)
	}
	unknownTrackBody, _ := json.Marshal(map[string]any{
		"path": filepath.Join(dir, "unknown.mp3"), "url": "https://example.com/a.jpg",
	})
	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/tracks/cover", string(unknownTrackBody))
	if response.Code != http.StatusNotFound || errorCode(t, response) != "track_not_found" {
		t.Fatalf("unknown track cover status = %d body=%s", response.Code, response.Body)
	}
}
