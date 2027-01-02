package httpapi

import (
	"context"
	"encoding/json"
	"net/http"
	"os"
	"path/filepath"
	"testing"

	"github.com/interset-wq/qilv/backend/internal/library"
	"github.com/interset-wq/qilv/backend/internal/sources"
	"github.com/interset-wq/qilv/backend/internal/storage"
)

func TestRemoveLibraryRootKeepsFilesAndRemovesIndex(t *testing.T) {
	ctx := context.Background()
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = store.Close() })
	server := NewServerWithServices(
		store, "secret", library.NewScanner(store),
		sources.NewWithSources(nil), nil,
	)
	if server.downloads != nil {
		t.Cleanup(server.downloads.Close)
	}
	handler := server.Handler()

	root := t.TempDir()
	otherRoot := t.TempDir()
	if _, err := store.AddRoot(ctx, root); err != nil {
		t.Fatal(err)
	}
	if _, err := store.AddRoot(ctx, otherRoot); err != nil {
		t.Fatal(err)
	}
	first := filepath.Join(root, "song.mp3")
	nested := filepath.Join(root, "nested", "song2.mp3")
	other := filepath.Join(otherRoot, "keep.mp3")
	siblingPrefix := filepath.Join(filepath.Dir(root), filepath.Base(root)+"-other.mp3")
	for _, file := range []string{first, nested, other, siblingPrefix} {
		if err := os.MkdirAll(filepath.Dir(file), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(file, []byte("audio"), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	contentRoot := "content://com.android.providers.documents/tree/primary%3AMusic"
	contentTrack := contentRoot + "/document/primary%3AMusic%2Fsong.mp3"
	for _, path := range []string{first, nested, other, siblingPrefix, contentTrack} {
		if err := store.UpsertTrack(ctx, storage.Track{
			Path: path, Title: path, Format: "mp3", Size: 5,
		}); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := store.AddRoot(ctx, contentRoot); err != nil {
		t.Fatal(err)
	}
	playlist, err := store.CreatePlaylist(ctx, "Mix")
	if err != nil {
		t.Fatal(err)
	}
	if err := store.AddPlaylistTracks(ctx, playlist.ID, []string{first, other}); err != nil {
		t.Fatal(err)
	}

	body, _ := json.Marshal(map[string]any{"path": root})
	response := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/roots/remove", string(body))
	if response.Code != http.StatusOK {
		t.Fatalf("remove root status = %d body=%s", response.Code, response.Body)
	}
	var result struct {
		Path    string `json:"path"`
		Removed int64  `json:"removed"`
	}
	if err := json.Unmarshal(response.Body.Bytes(), &result); err != nil {
		t.Fatal(err)
	}
	if result.Path != root || result.Removed != 2 {
		t.Fatalf("remove root result = %#v", result)
	}
	for _, path := range []string{first, nested} {
		if _, err := store.TrackByPath(ctx, path); err == nil {
			t.Fatalf("track still indexed after root removal: %s", path)
		}
	}
	for _, path := range []string{other, siblingPrefix, contentTrack} {
		if _, err := store.TrackByPath(ctx, path); err != nil {
			t.Fatalf("unrelated track was removed: %s err=%v", path, err)
		}
	}
	for _, path := range []string{first, nested, other, siblingPrefix} {
		if _, err := os.Stat(path); err != nil {
			t.Fatalf("disk file was deleted: %s err=%v", path, err)
		}
	}
	roots, err := store.Roots(ctx)
	if err != nil || len(roots) != 2 {
		t.Fatalf("roots after removal = %#v err=%v", roots, err)
	}
	playlistTracks, err := store.PlaylistTracks(ctx, playlist.ID)
	if err != nil || len(playlistTracks) != 1 || playlistTracks[0].Path != other {
		t.Fatalf("playlist tracks = %#v err=%v", playlistTracks, err)
	}

	contentBody, _ := json.Marshal(map[string]any{"path": contentRoot})
	contentResponse := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/roots/remove", string(contentBody))
	if contentResponse.Code != http.StatusOK {
		t.Fatalf("remove content root status = %d body=%s", contentResponse.Code, contentResponse.Body)
	}
	if _, err := store.TrackByPath(ctx, contentTrack); err == nil {
		t.Fatal("content track still indexed after root removal")
	}
}

func TestRemoveLibraryRootRejectsUnknownOrEmptyPath(t *testing.T) {
	handler := newOnlineTestServer(t, &httpTestProvider{})
	empty := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/roots/remove", `{"path":" "}`)
	if empty.Code != http.StatusBadRequest || errorCode(t, empty) != "invalid_root" {
		t.Fatalf("empty root response = %d: %s", empty.Code, empty.Body)
	}
	missing := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/roots/remove", `{"path":"/not/indexed"}`)
	if missing.Code != http.StatusNotFound || errorCode(t, missing) != "root_not_found" {
		t.Fatalf("missing root response = %d: %s", missing.Code, missing.Body)
	}
}
