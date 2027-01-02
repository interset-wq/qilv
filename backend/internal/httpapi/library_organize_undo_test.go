package httpapi

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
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

type organizeUndoResponse struct {
	BatchID  int64 `json:"batchId"`
	Restored int   `json:"restored"`
	Failed   int   `json:"failed"`
	Results  []struct {
		Path         string `json:"path"`
		RestoredPath string `json:"restoredPath"`
		Status       string `json:"status"`
		Code         string `json:"code"`
	} `json:"results"`
}

func newOrganizeUndoServer(t *testing.T) (*Server, http.Handler, context.Context) {
	t.Helper()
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
	return server, server.Handler(), ctx
}

func postOrganizeUndo(t *testing.T, handler http.Handler, batchID int64) (*httptest.ResponseRecorder, organizeUndoResponse) {
	t.Helper()
	body, _ := json.Marshal(map[string]any{"batchId": batchID})
	response := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/organize/undo", string(body))
	var parsed organizeUndoResponse
	if response.Code == http.StatusOK {
		if err := json.Unmarshal(response.Body.Bytes(), &parsed); err != nil {
			t.Fatal(err)
		}
	}
	return response, parsed
}

func TestUndoOrganizeRestoresFilesIndexReferencesAndCover(t *testing.T) {
	server, handler, ctx := newOrganizeUndoServer(t)
	store := server.store
	root := t.TempDir()
	if _, err := store.AddRoot(ctx, root); err != nil {
		t.Fatal(err)
	}
	oldPath := filepath.Join(root, "old-name.mp3")
	audio := []byte("audio-content-undo")
	if err := os.WriteFile(oldPath, audio, 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(strings.TrimSuffix(oldPath, ".mp3")+".lrc", []byte("[00:00]lyrics"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := store.UpsertTrack(ctx, storage.Track{
		Path: oldPath, Title: "Original", Artist: "Artist", Album: "Album",
		Format: "mp3", Size: int64(len(audio)),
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
	trackJSON, _ := json.Marshal(map[string]any{"path": oldPath, "title": "Custom Title"})
	if _, err := store.RecordPlay(ctx, trackJSON, time.Now()); err != nil {
		t.Fatal(err)
	}
	if _, err := store.RecordPlaySession(ctx, "session-undo", trackJSON, 12_000, time.Now()); err != nil {
		t.Fatal(err)
	}
	coverData := testPNGCover(t)
	if err := server.covers.SaveLocal(oldPath, coverData); err != nil {
		t.Fatal(err)
	}

	body, _ := json.Marshal(map[string]any{
		"paths": []string{oldPath}, "template": "{artist}/{album}/{title}",
	})
	response := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/organize", string(body))
	if response.Code != http.StatusOK {
		t.Fatalf("organize status = %d body=%s", response.Code, response.Body)
	}
	var organized struct {
		BatchID int64 `json:"batchId"`
		Renamed int   `json:"renamed"`
	}
	if err := json.Unmarshal(response.Body.Bytes(), &organized); err != nil {
		t.Fatal(err)
	}
	newPath := filepath.Join(root, "Custom Artist", "Custom Album", "Custom Title.mp3")
	if organized.Renamed != 1 || organized.BatchID <= 0 {
		t.Fatalf("organized response = %#v", organized)
	}

	undoResponse, undo := postOrganizeUndo(t, handler, 0)
	if undoResponse.Code != http.StatusOK {
		t.Fatalf("undo status = %d body=%s", undoResponse.Code, undoResponse.Body)
	}
	if undo.BatchID != organized.BatchID || undo.Restored != 1 || undo.Failed != 0 ||
		len(undo.Results) != 1 || undo.Results[0].Status != "restored" ||
		undo.Results[0].Path != newPath || undo.Results[0].RestoredPath != oldPath {
		t.Fatalf("undo summary = %#v", undo)
	}
	if _, err := os.Stat(newPath); !os.IsNotExist(err) {
		t.Fatalf("organized file still exists after undo: %v", err)
	}
	restored, err := os.ReadFile(oldPath)
	if err != nil || string(restored) != string(audio) {
		t.Fatalf("restored file = %q, err = %v", restored, err)
	}
	if _, err := os.Stat(strings.TrimSuffix(oldPath, ".mp3") + ".lrc"); err != nil {
		t.Fatalf("sidecar lyrics did not follow undo: %v", err)
	}
	if server.covers.HasLocal(newPath) || !server.covers.HasLocal(oldPath) {
		t.Fatal("cover cache was not moved back to the original path")
	}
	coverResult, err := server.covers.ReadLocal(oldPath)
	if err != nil || string(coverResult.Data) != string(coverData) {
		t.Fatalf("restored cover = %v, err = %v", coverResult.Data, err)
	}
	track, err := store.TrackByPath(ctx, oldPath)
	if err != nil {
		t.Fatal(err)
	}
	if !track.Favorite || track.Title != "Custom Title" || track.Artist != "Custom Artist" ||
		track.Album != "Custom Album" {
		t.Fatalf("track after undo = %#v", track)
	}
	if _, err := store.TrackByPath(ctx, newPath); err == nil {
		t.Fatal("organized track path is still indexed after undo")
	}
	playlistTracks, err := store.PlaylistTracks(ctx, playlist.ID)
	if err != nil || len(playlistTracks) != 1 || playlistTracks[0].Path != oldPath {
		t.Fatalf("playlist tracks after undo = %#v, err = %v", playlistTracks, err)
	}
	history, err := store.History(ctx, 10)
	if err != nil || len(history) != 1 || history[0].TrackKey != "local:"+oldPath {
		t.Fatalf("history after undo = %#v, err = %v", history, err)
	}
	events, err := store.PlayEvents(ctx)
	if err != nil || len(events) != 1 || events[0].TrackKey != "local:"+oldPath {
		t.Fatalf("play events after undo = %#v, err = %v", events, err)
	}

	again, _ := postOrganizeUndo(t, handler, 0)
	if again.Code != http.StatusNotFound || errorCode(t, again) != "no_organize_history" {
		t.Fatalf("second undo response = %d: %s", again.Code, again.Body)
	}
}

func TestUndoOrganizeReversesNestedRenamesAndRetriesConflicts(t *testing.T) {
	server, handler, ctx := newOrganizeUndoServer(t)
	store := server.store
	root := t.TempDir()
	if _, err := store.AddRoot(ctx, root); err != nil {
		t.Fatal(err)
	}
	aPath := filepath.Join(root, "a.mp3")
	bPath := filepath.Join(root, "b.mp3")
	for _, file := range []struct {
		path  string
		title string
	}{{aPath, "b"}, {bPath, "c"}} {
		if err := os.WriteFile(file.path, []byte(file.title), 0o600); err != nil {
			t.Fatal(err)
		}
		if err := store.UpsertTrack(ctx, storage.Track{
			Path: file.path, Title: file.title, Artist: "Artist", Format: "mp3", Size: 1,
		}); err != nil {
			t.Fatal(err)
		}
	}
	body, _ := json.Marshal(map[string]any{
		"paths": []string{bPath, aPath}, "template": "{title}",
	})
	response := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/organize", string(body))
	if response.Code != http.StatusOK {
		t.Fatalf("organize status = %d body=%s", response.Code, response.Body)
	}
	var organized struct {
		BatchID int64 `json:"batchId"`
		Renamed int   `json:"renamed"`
	}
	if err := json.Unmarshal(response.Body.Bytes(), &organized); err != nil {
		t.Fatal(err)
	}
	cPath := filepath.Join(root, "c.mp3")
	if organized.Renamed != 2 || organized.BatchID <= 0 {
		t.Fatalf("organized response = %#v", organized)
	}
	if _, err := os.Stat(cPath); err != nil {
		t.Fatalf("c.mp3 missing after nested organize: %v", err)
	}
	if _, err := os.Stat(bPath); err != nil {
		t.Fatalf("b.mp3 missing after nested organize: %v", err)
	}

	// An occupied original path must block only that move and remain retryable.
	if err := os.WriteFile(aPath, []byte("occupied"), 0o600); err != nil {
		t.Fatal(err)
	}
	conflictResponse, conflict := postOrganizeUndo(t, handler, organized.BatchID)
	if conflictResponse.Code != http.StatusOK || conflict.Restored != 0 || conflict.Failed != 2 {
		t.Fatalf("conflict undo = %d %#v body=%s", conflictResponse.Code, conflict, conflictResponse.Body)
	}
	for _, result := range conflict.Results {
		if result.Status != "failed" || result.Code != "target_exists" {
			t.Fatalf("conflict result = %#v", conflict.Results)
		}
	}
	if data, _ := os.ReadFile(aPath); string(data) != "occupied" {
		t.Fatalf("blocked original path was overwritten: %q", data)
	}
	if data, _ := os.ReadFile(bPath); string(data) != "b" {
		t.Fatalf("blocked nested move unexpectedly touched b.mp3: %q", data)
	}
	if data, _ := os.ReadFile(cPath); string(data) != "c" {
		t.Fatalf("blocked c.mp3 was unexpectedly moved: %q", data)
	}
	if err := os.Remove(aPath); err != nil {
		t.Fatal(err)
	}

	retryResponse, retry := postOrganizeUndo(t, handler, 0)
	if retryResponse.Code != http.StatusOK || retry.Restored != 2 || retry.Failed != 0 {
		t.Fatalf("retry undo = %d %#v body=%s", retryResponse.Code, retry, retryResponse.Body)
	}
	if _, err := os.Stat(cPath); !os.IsNotExist(err) {
		t.Fatalf("c.mp3 still exists after retry: %v", err)
	}
	if data, err := os.ReadFile(bPath); err != nil || string(data) != "c" {
		t.Fatalf("restored b.mp3 = %q, err = %v", data, err)
	}
	if data, err := os.ReadFile(aPath); err != nil || string(data) != "b" {
		t.Fatalf("restored a.mp3 = %q, err = %v", data, err)
	}
	if _, err := store.TrackByPath(ctx, aPath); err != nil {
		t.Fatalf("a.mp3 not re-indexed: %v", err)
	}
	if _, err := store.TrackByPath(ctx, bPath); err != nil {
		t.Fatalf("b.mp3 not re-indexed: %v", err)
	}
}
