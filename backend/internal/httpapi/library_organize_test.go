package httpapi

import (
	"context"
	"encoding/json"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/interset-wq/qilv/backend/internal/assistant"
	"github.com/interset-wq/qilv/backend/internal/library"
	"github.com/interset-wq/qilv/backend/internal/sources"
	"github.com/interset-wq/qilv/backend/internal/storage"
)

func TestOrganizeLibraryTracksUpdatesIndexAndReferences(t *testing.T) {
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

	root := t.TempDir()
	if _, err := store.AddRoot(ctx, root); err != nil {
		t.Fatal(err)
	}
	oldPath := filepath.Join(root, "old-name.mp3")
	audio := []byte("audio-content-123")
	if err := os.WriteFile(oldPath, audio, 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(strings.TrimSuffix(oldPath, ".mp3")+".lrc", []byte("[00:00]lyrics"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := store.UpsertTrack(ctx, storage.Track{
		Path: oldPath, Title: "Original", Artist: "Original Artist",
		Album: "Original Album", Format: "mp3", Size: int64(len(audio)),
	}); err != nil {
		t.Fatal(err)
	}
	if _, err := store.UpdateTrackMetadata(ctx, oldPath, "Custom Title", "Custom Artist", "Custom Album"); err != nil {
		t.Fatal(err)
	}
	if _, err := store.ToggleFavorite(ctx, oldPath); err != nil {
		t.Fatal(err)
	}
	playlist, err := store.CreatePlaylist(ctx, "Mix")
	if err != nil {
		t.Fatal(err)
	}
	if err := store.AddPlaylistTracks(ctx, playlist.ID, []string{oldPath}); err != nil {
		t.Fatal(err)
	}
	trackJSON := []byte(`{"path":"` + strings.ReplaceAll(oldPath, `\`, `\\`) + `","title":"Custom Title","cover":"/api/v1/tracks/cover?path=old"}`)
	if _, err := store.RecordPlay(ctx, trackJSON, time.Now()); err != nil {
		t.Fatal(err)
	}
	if _, err := store.RecordPlaySession(ctx, "session-1", trackJSON, 12_000, time.Now()); err != nil {
		t.Fatal(err)
	}
	coverData := testPNGCover(t)
	if err := server.covers.SaveLocal(oldPath, coverData); err != nil {
		t.Fatal(err)
	}
	body, _ := json.Marshal(map[string]any{
		"paths":    []string{oldPath, oldPath},
		"template": "{artist}/{album}/{title}",
	})
	response := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/organize", string(body))
	if response.Code != http.StatusOK {
		t.Fatalf("organize status = %d body=%s", response.Code, response.Body)
	}
	var summary struct {
		Renamed   int `json:"renamed"`
		Unchanged int `json:"unchanged"`
		Skipped   int `json:"skipped"`
		Failed    int `json:"failed"`
		Results   []struct {
			Path    string `json:"path"`
			NewPath string `json:"newPath"`
			Status  string `json:"status"`
			Code    string `json:"code"`
		} `json:"results"`
	}
	if err := json.Unmarshal(response.Body.Bytes(), &summary); err != nil {
		t.Fatal(err)
	}
	newPath := filepath.Join(root, "Custom Artist", "Custom Album", "Custom Title.mp3")
	if summary.Renamed != 1 || summary.Unchanged != 0 || summary.Skipped != 0 ||
		summary.Failed != 0 || len(summary.Results) != 1 ||
		summary.Results[0].Status != "renamed" || summary.Results[0].NewPath != newPath {
		t.Fatalf("summary = %#v (want newPath %q)", summary, newPath)
	}
	if _, err := os.Stat(oldPath); !os.IsNotExist(err) {
		t.Fatalf("old file still exists: %v", err)
	}
	moved, err := os.ReadFile(newPath)
	if err != nil || string(moved) != string(audio) {
		t.Fatalf("moved file content = %q, err = %v", moved, err)
	}
	if _, err := os.Stat(filepath.Join(root, "Custom Artist", "Custom Album", "Custom Title.lrc")); err != nil {
		t.Fatalf("sidecar lyrics did not follow rename: %v", err)
	}
	if server.covers.HasLocal(oldPath) || !server.covers.HasLocal(newPath) {
		t.Fatal("local cover cache was not re-keyed to the new path")
	}
	coverResult, err := server.covers.ReadLocal(newPath)
	if err != nil || string(coverResult.Data) != string(coverData) {
		t.Fatalf("moved cover = %v, err = %v", coverResult.Data, err)
	}
	track, err := store.TrackByPath(ctx, newPath)
	if err != nil {
		t.Fatal(err)
	}
	if !track.Favorite || track.Title != "Custom Title" || track.Artist != "Custom Artist" ||
		track.Album != "Custom Album" {
		t.Fatalf("track after rename = %#v", track)
	}
	if _, err := store.TrackByPath(ctx, oldPath); err == nil {
		t.Fatal("old track path is still indexed")
	}
	// A later rescan must not overwrite metadata that the user had edited.
	if err := store.UpsertTrack(ctx, storage.Track{
		Path: newPath, Title: "Original", Artist: "Original Artist",
		Album: "Original Album", Format: "mp3", Size: 1,
	}); err != nil {
		t.Fatal(err)
	}
	refreshed, err := store.TrackByPath(ctx, newPath)
	if err != nil || refreshed.Title != "Custom Title" || !refreshed.Favorite {
		t.Fatalf("refreshed track = %#v, err = %v", refreshed, err)
	}
	playlistTracks, err := store.PlaylistTracks(ctx, playlist.ID)
	if err != nil || len(playlistTracks) != 1 || playlistTracks[0].Path != newPath {
		t.Fatalf("playlist tracks = %#v, err = %v", playlistTracks, err)
	}
	history, err := store.History(ctx, 10)
	if err != nil || len(history) != 1 || history[0].TrackKey != "local:"+newPath {
		t.Fatalf("history = %#v, err = %v", history, err)
	}
	if strings.Contains(string(history[0].Track), oldPath) {
		t.Fatalf("history snapshot still contains old path: %s", history[0].Track)
	}
	var historyPath string
	var snapshot map[string]any
	if err := json.Unmarshal(history[0].Track, &snapshot); err != nil {
		t.Fatal(err)
	}
	historyPath, _ = snapshot["path"].(string)
	if historyPath != newPath {
		t.Fatalf("history snapshot path = %q, want %q", historyPath, newPath)
	}
	if _, ok := snapshot["cover"]; ok {
		t.Fatal("history snapshot kept stale path-based cover url")
	}
	events, err := store.PlayEvents(ctx)
	if err != nil || len(events) != 1 || events[0].TrackKey != "local:"+newPath {
		t.Fatalf("play events = %#v, err = %v", events, err)
	}
}

func TestOrganizeLibraryTracksHandlesConflictsAndSkips(t *testing.T) {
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
	root := t.TempDir()
	if _, err := store.AddRoot(ctx, root); err != nil {
		t.Fatal(err)
	}
	collisionPath := filepath.Join(root, "Collision.mp3")
	sourcePath := filepath.Join(root, "source.mp3")
	for _, path := range []string{collisionPath, sourcePath} {
		if err := os.WriteFile(path, []byte("audio"), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	unchangedPath := filepath.Join(root, "Already Named.flac")
	if err := os.WriteFile(unchangedPath, []byte("flac"), 0o600); err != nil {
		t.Fatal(err)
	}
	missingPath := filepath.Join(root, "missing.mp3")
	contentPath := "content://media/external/audio/media/9"
	for _, track := range []storage.Track{
		{Path: sourcePath, Title: "Collision", Artist: "Artist", Format: "mp3", Size: 5},
		{Path: unchangedPath, Title: "Already Named", Artist: "Artist", Format: "flac", Size: 4},
		{Path: missingPath, Title: "Missing", Artist: "Artist", Format: "mp3", Size: 5},
		{Path: contentPath, Title: "Content", Artist: "Artist", Format: "mp3", Size: 5},
	} {
		if err := store.UpsertTrack(ctx, track); err != nil {
			t.Fatal(err)
		}
	}
	body, _ := json.Marshal(map[string]any{
		"paths":    []string{sourcePath, unchangedPath, missingPath, contentPath, filepath.Join(root, "unknown.mp3")},
		"template": "{title}",
	})
	response := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/organize", string(body))
	if response.Code != http.StatusOK {
		t.Fatalf("organize status = %d body=%s", response.Code, response.Body)
	}
	var summary struct {
		Unchanged int `json:"unchanged"`
		Skipped   int `json:"skipped"`
		Failed    int `json:"failed"`
		Results   []struct {
			Path   string `json:"path"`
			Status string `json:"status"`
			Code   string `json:"code"`
		} `json:"results"`
	}
	if err := json.Unmarshal(response.Body.Bytes(), &summary); err != nil {
		t.Fatal(err)
	}
	if summary.Unchanged != 1 || summary.Skipped != 2 || summary.Failed != 2 || len(summary.Results) != 5 {
		t.Fatalf("summary = %#v", summary)
	}
	byPath := map[string]string{}
	for _, result := range summary.Results {
		byPath[result.Path] = result.Status + ":" + result.Code
	}
	expect := map[string]string{
		sourcePath:    "failed:target_exists",
		unchangedPath: "unchanged:",
		missingPath:   "failed:file_not_found",
		contentPath:   "skipped:unsupported_path",
	}
	for path, want := range expect {
		if byPath[path] != want {
			t.Fatalf("%s result = %q, want %q (all=%#v)", path, byPath[path], want, summary.Results)
		}
	}
	if _, err := os.Stat(sourcePath); err != nil {
		t.Fatalf("conflicting source file was touched: %v", err)
	}
	if data, err := os.ReadFile(collisionPath); err != nil || string(data) != "audio" {
		t.Fatalf("existing target was overwritten: %q, %v", data, err)
	}
}

func TestOrganizeLibraryTracksRejectsInvalidRequest(t *testing.T) {
	handler := newOnlineTestServer(t, &httpTestProvider{})
	response := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/organize", `{"paths":["/music/a.mp3"],"template":"plain"}`)
	if response.Code != http.StatusBadRequest || errorCode(t, response) != "invalid_template" {
		t.Fatalf("invalid template response = %d: %s", response.Code, response.Body)
	}
	response = onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/organize", `{"paths":[" "],"template":"{title}"}`)
	if response.Code != http.StatusBadRequest || errorCode(t, response) != "invalid_paths" {
		t.Fatalf("empty paths response = %d: %s", response.Code, response.Body)
	}
}
