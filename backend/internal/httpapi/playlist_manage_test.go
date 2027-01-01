package httpapi

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strconv"
	"strings"
	"testing"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

func TestPlaylistRenameRemoveAndDelete(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	handler := NewServer(store, "").Handler()

	if err := store.UpsertTrack(t.Context(), storage.Track{
		Path: "/music/one.flac", Title: "One", Format: "flac", Size: 10, Duration: 120,
	}); err != nil {
		t.Fatal(err)
	}
	if err := store.UpsertTrack(t.Context(), storage.Track{
		Path: "/music/two.flac", Title: "Two", Format: "flac", Size: 10, Duration: 90,
	}); err != nil {
		t.Fatal(err)
	}
	playlist, err := store.CreatePlaylist(t.Context(), "Night")
	if err != nil {
		t.Fatal(err)
	}
	if err := store.AddPlaylistTracks(t.Context(), playlist.ID, []string{"/music/one.flac", "/music/two.flac"}); err != nil {
		t.Fatal(err)
	}
	playlistPath := "/api/v1/playlists/" + strconv.FormatInt(playlist.ID, 10)

	renameRequest := httptest.NewRequest(http.MethodPatch, playlistPath, strings.NewReader(`{"name":"  Late Night  "}`))
	renameResponse := httptest.NewRecorder()
	handler.ServeHTTP(renameResponse, renameRequest)
	if renameResponse.Code != http.StatusOK {
		t.Fatalf("rename status = %d, body = %s", renameResponse.Code, renameResponse.Body)
	}
	var renamed storage.Playlist
	if err := json.NewDecoder(renameResponse.Body).Decode(&renamed); err != nil {
		t.Fatal(err)
	}
	if renamed.Name != "Late Night" || renamed.TrackCount != 2 {
		t.Fatalf("renamed playlist = %+v", renamed)
	}

	emptyRename := httptest.NewRequest(http.MethodPatch, playlistPath, strings.NewReader(`{"name":"   "}`))
	emptyRenameResponse := httptest.NewRecorder()
	handler.ServeHTTP(emptyRenameResponse, emptyRename)
	if emptyRenameResponse.Code != http.StatusBadRequest {
		t.Fatalf("empty rename status = %d, want 400", emptyRenameResponse.Code)
	}

	removeRequest := httptest.NewRequest(http.MethodPost, playlistPath+"/tracks/remove", strings.NewReader(`{"paths":["/music/one.flac"]}`))
	removeResponse := httptest.NewRecorder()
	handler.ServeHTTP(removeResponse, removeRequest)
	if removeResponse.Code != http.StatusOK {
		t.Fatalf("remove status = %d, body = %s", removeResponse.Code, removeResponse.Body)
	}
	var removed map[string]int
	if err := json.NewDecoder(removeResponse.Body).Decode(&removed); err != nil {
		t.Fatal(err)
	}
	if removed["removed"] != 1 {
		t.Fatalf("removed = %d, want 1", removed["removed"])
	}
	tracks, err := store.PlaylistTracks(t.Context(), playlist.ID)
	if err != nil || len(tracks) != 1 || tracks[0].Path != "/music/two.flac" {
		t.Fatalf("playlist tracks = %+v, err = %v", tracks, err)
	}

	deleteRequest := httptest.NewRequest(http.MethodDelete, playlistPath, nil)
	deleteResponse := httptest.NewRecorder()
	handler.ServeHTTP(deleteResponse, deleteRequest)
	if deleteResponse.Code != http.StatusOK {
		t.Fatalf("delete status = %d, body = %s", deleteResponse.Code, deleteResponse.Body)
	}
	playlists, err := store.Playlists(t.Context())
	if err != nil || len(playlists) != 0 {
		t.Fatalf("playlists after delete = %+v, err = %v", playlists, err)
	}
	// Deleting the playlist must keep the indexed tracks intact.
	allTracks, err := store.Tracks(t.Context(), "", 10)
	if err != nil || len(allTracks) != 2 {
		t.Fatalf("tracks after delete = %+v, err = %v", allTracks, err)
	}

	missingDelete := httptest.NewRequest(http.MethodDelete, playlistPath, nil)
	missingResponse := httptest.NewRecorder()
	handler.ServeHTTP(missingResponse, missingDelete)
	if missingResponse.Code != http.StatusNotFound {
		t.Fatalf("missing delete status = %d, want 404", missingResponse.Code)
	}
}

func TestPlaylistReorderTracks(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	handler := NewServer(store, "").Handler()
	for _, path := range []string{"/music/a.flac", "/music/b.flac", "/music/c.flac"} {
		if err := store.UpsertTrack(t.Context(), storage.Track{
			Path: path, Title: path, Format: "flac", Size: 10, Duration: 60,
		}); err != nil {
			t.Fatal(err)
		}
	}
	playlist, err := store.CreatePlaylist(t.Context(), "Order")
	if err != nil {
		t.Fatal(err)
	}
	if err := store.AddPlaylistTracks(t.Context(), playlist.ID, []string{
		"/music/a.flac", "/music/b.flac", "/music/c.flac",
	}); err != nil {
		t.Fatal(err)
	}
	path := "/api/v1/playlists/" + strconv.FormatInt(playlist.ID, 10) + "/tracks/reorder"

	request := httptest.NewRequest(http.MethodPost, path,
		strings.NewReader(`{"paths":["/music/c.flac","/music/a.flac","/music/b.flac"]}`))
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, request)
	if response.Code != http.StatusOK {
		t.Fatalf("reorder status = %d, body = %s", response.Code, response.Body)
	}
	tracks, err := store.PlaylistTracks(t.Context(), playlist.ID)
	if err != nil {
		t.Fatal(err)
	}
	if len(tracks) != 3 || tracks[0].Path != "/music/c.flac" ||
		tracks[1].Path != "/music/a.flac" || tracks[2].Path != "/music/b.flac" {
		t.Fatalf("reordered tracks = %+v", tracks)
	}

	partial := httptest.NewRequest(http.MethodPost, path,
		strings.NewReader(`{"paths":["/music/a.flac"]}`))
	partialResponse := httptest.NewRecorder()
	handler.ServeHTTP(partialResponse, partial)
	if partialResponse.Code != http.StatusBadRequest {
		t.Fatalf("partial reorder status = %d, want 400", partialResponse.Code)
	}
	unknown := httptest.NewRequest(http.MethodPost, path,
		strings.NewReader(`{"paths":["/music/c.flac","/music/a.flac","/music/missing.flac"]}`))
	unknownResponse := httptest.NewRecorder()
	handler.ServeHTTP(unknownResponse, unknown)
	if unknownResponse.Code != http.StatusBadRequest {
		t.Fatalf("unknown reorder status = %d, want 400", unknownResponse.Code)
	}
}
