package httpapi

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"path/filepath"
	"strings"
	"testing"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

func TestLocalTrackCoverIsServedAndListed(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	server := NewServer(store, "")
	handler := server.Handler()

	path := filepath.Join(t.TempDir(), "song.flac")
	if err := store.UpsertTrack(t.Context(), storage.Track{
		Path: path, Title: "Song", Format: "flac", Size: 10,
	}); err != nil {
		t.Fatal(err)
	}
	png := []byte("\x89PNG\r\n\x1a\n" + strings.Repeat("x", 32))
	if err := server.covers.SaveLocal(path, png); err != nil {
		t.Fatal(err)
	}

	listRequest := httptest.NewRequest(http.MethodGet, "/api/v1/tracks", nil)
	listResponse := httptest.NewRecorder()
	handler.ServeHTTP(listResponse, listRequest)
	if listResponse.Code != http.StatusOK {
		t.Fatalf("tracks status = %d", listResponse.Code)
	}
	var list struct {
		Tracks []storage.Track `json:"tracks"`
	}
	if err := json.NewDecoder(listResponse.Body).Decode(&list); err != nil {
		t.Fatal(err)
	}
	if len(list.Tracks) != 1 || list.Tracks[0].Cover == "" {
		t.Fatalf("track cover missing: %+v", list.Tracks)
	}
	if !strings.Contains(list.Tracks[0].Cover, "&v=") {
		t.Fatalf("track cover url should include version: %q", list.Tracks[0].Cover)
	}

	coverRequest := httptest.NewRequest(http.MethodGet, list.Tracks[0].Cover, nil)
	coverResponse := httptest.NewRecorder()
	handler.ServeHTTP(coverResponse, coverRequest)
	if coverResponse.Code != http.StatusOK {
		t.Fatalf("cover status = %d, body = %s", coverResponse.Code, coverResponse.Body)
	}
	if coverResponse.Header().Get("Content-Type") != "image/png" {
		t.Fatalf("cover content type = %q", coverResponse.Header().Get("Content-Type"))
	}
	if coverResponse.Body.Len() != len(png) {
		t.Fatalf("cover length = %d, want %d", coverResponse.Body.Len(), len(png))
	}

	missing := httptest.NewRequest(http.MethodGet,
		"/api/v1/tracks/cover?path="+url.QueryEscape("/missing.mp3"), nil)
	missingResponse := httptest.NewRecorder()
	handler.ServeHTTP(missingResponse, missing)
	if missingResponse.Code != http.StatusNotFound {
		t.Fatalf("missing cover status = %d, want 404", missingResponse.Code)
	}
}

func TestUpdateMetadataReturnsVersionedCoverURL(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	server := NewServer(store, "")
	handler := server.Handler()
	path := filepath.Join(t.TempDir(), "track.flac")
	if err := store.UpsertTrack(t.Context(), storage.Track{
		Path: path, Title: "Old title", Format: "flac", Size: 10,
	}); err != nil {
		t.Fatal(err)
	}
	png := []byte("\x89PNG\r\n\x1a\n" + strings.Repeat("x", 32))
	if err := server.covers.SaveLocal(path, png); err != nil {
		t.Fatal(err)
	}

	body := strings.NewReader(`{"path":"` + path + `","title":"New title","artist":"Artist","album":"Album"}`)
	request := httptest.NewRequest(http.MethodPost, "/api/v1/tracks/metadata", body)
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, request)
	if response.Code != http.StatusOK {
		t.Fatalf("status = %d, body = %s", response.Code, response.Body)
	}
	var updated storage.Track
	if err := json.NewDecoder(response.Body).Decode(&updated); err != nil {
		t.Fatal(err)
	}
	if updated.Title != "New title" || updated.Artist != "Artist" || updated.Album != "Album" {
		t.Fatalf("updated metadata = %+v", updated)
	}
	if !strings.Contains(updated.Cover, "&v=") {
		t.Fatalf("updated cover url should be versioned: %q", updated.Cover)
	}
	coverRequest := httptest.NewRequest(http.MethodGet, updated.Cover, nil)
	coverResponse := httptest.NewRecorder()
	handler.ServeHTTP(coverResponse, coverRequest)
	if coverResponse.Code != http.StatusOK || coverResponse.Body.Len() != len(png) {
		t.Fatalf("cover status = %d, length = %d", coverResponse.Code, coverResponse.Body.Len())
	}
}

func TestCoverProxyRejectsPrivateTargets(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	handler := NewServer(store, "").Handler()

	for _, target := range []string{
		"http://127.0.0.1:1/cover.jpg",
		"file:///etc/passwd",
		"",
	} {
		request := httptest.NewRequest(http.MethodGet,
			"/api/v1/covers?url="+url.QueryEscape(target)+"&source=netease", nil)
		response := httptest.NewRecorder()
		handler.ServeHTTP(response, request)
		if response.Code != http.StatusBadRequest {
			t.Fatalf("proxy(%q) status = %d, want 400", target, response.Code)
		}
	}
}

func TestUpdateMetadataRejectsPrivateCoverBeforeSaving(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	handler := NewServer(store, "").Handler()
	path := "/music/track.mp3"
	if err := store.UpsertTrack(t.Context(), storage.Track{
		Path: path, Title: "Old title", Format: "mp3", Size: 10,
	}); err != nil {
		t.Fatal(err)
	}

	body := strings.NewReader(`{"path":"/music/track.mp3","title":"New title","artist":"Artist","album":"Album","coverUrl":"http://127.0.0.1/cover.png","coverSource":"netease"}`)
	request := httptest.NewRequest(http.MethodPost, "/api/v1/tracks/metadata", body)
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, request)
	if response.Code != http.StatusBadRequest {
		t.Fatalf("status = %d, body = %s", response.Code, response.Body)
	}
	tracks, err := store.Tracks(t.Context(), "", 10)
	if err != nil {
		t.Fatal(err)
	}
	if len(tracks) != 1 || tracks[0].Title != "Old title" {
		t.Fatalf("metadata changed despite cover failure: %#v", tracks)
	}
}
