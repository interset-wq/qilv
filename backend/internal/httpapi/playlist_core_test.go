package httpapi

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"testing"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

func TestCorePlaylistsExposeUnifiedDescriptors(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	ctx := t.Context()
	if err := store.UpsertTrack(ctx, storage.Track{
		Path: "/music/a.flac", Title: "One", Artist: "Artist", Format: "flac",
		Size: 10, Duration: 120,
	}); err != nil {
		t.Fatal(err)
	}
	if _, err := store.ToggleFavorite(ctx, "/music/a.flac"); err != nil {
		t.Fatal(err)
	}
	created, err := store.CreatePlaylist(ctx, "Night")
	if err != nil {
		t.Fatal(err)
	}
	if err := store.AddPlaylistTracks(ctx, created.ID, []string{"/music/a.flac"}); err != nil {
		t.Fatal(err)
	}
	handler := NewServer(store, "secret").Handler()
	request := httptest.NewRequest(http.MethodGet, "/api/v1/playlists/core", nil)
	request.Header.Set("X-Qilv-Token", "secret")
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, request)
	if response.Code != http.StatusOK {
		t.Fatalf("status = %d body = %s", response.Code, response.Body)
	}
	var payload struct {
		Playlists []struct {
			ID           string `json:"id"`
			Title        string `json:"title"`
			Kind         string `json:"kind"`
			TrackCount   int    `json:"trackCount"`
			Loaded       bool   `json:"loaded"`
			Capabilities struct {
				CanEdit    bool `json:"canEdit"`
				Persistent bool `json:"persistent"`
			} `json:"capabilities"`
		} `json:"playlists"`
	}
	if err := json.NewDecoder(response.Body).Decode(&payload); err != nil {
		t.Fatal(err)
	}
	kinds := map[string]bool{}
	for _, item := range payload.Playlists {
		kinds[item.Kind] = true
		if item.Kind == "local" {
			if item.Title != "Night" || item.TrackCount != 1 ||
				item.ID != "local:1" || item.Loaded ||
				!item.Capabilities.CanEdit || !item.Capabilities.Persistent {
				t.Fatalf("local descriptor = %+v", item)
			}
		}
	}
	for _, kind := range []string{"local", "favorites", "recent", "allTracks"} {
		if !kinds[kind] {
			t.Fatalf("missing %s in %+v", kind, payload.Playlists)
		}
	}

	legacy := httptest.NewRequest(http.MethodGet, "/api/v1/playlists", nil)
	legacy.Header.Set("X-Qilv-Token", "secret")
	legacyResponse := httptest.NewRecorder()
	handler.ServeHTTP(legacyResponse, legacy)
	if legacyResponse.Code != http.StatusOK {
		t.Fatalf("legacy playlists status = %d", legacyResponse.Code)
	}
	var legacyPayload struct {
		Playlists []struct {
			ID         int64  `json:"id"`
			Name       string `json:"name"`
			TrackCount int    `json:"trackCount"`
		} `json:"playlists"`
	}
	if err := json.NewDecoder(legacyResponse.Body).Decode(&legacyPayload); err != nil {
		t.Fatal(err)
	}
	if len(legacyPayload.Playlists) != 1 || legacyPayload.Playlists[0].ID != 1 ||
		legacyPayload.Playlists[0].Name != "Night" ||
		legacyPayload.Playlists[0].TrackCount != 1 {
		t.Fatalf("legacy payload = %+v", legacyPayload)
	}
}
