package httpapi

import (
	"context"
	"encoding/json"
	"net/http"
	"path/filepath"
	"testing"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

func TestUpdateTrackSizeRefreshesIndexedBytes(t *testing.T) {
	ctx := context.Background()
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	contentPath := "content://media/external/audio/media/11"
	if err := store.UpsertTrack(ctx, storage.Track{
		Path: contentPath, Title: "Song", Artist: "Artist", Format: "mp3", Size: 10,
	}); err != nil {
		t.Fatal(err)
	}
	handler := NewServer(store, "secret").Handler()
	body := `{"path":"` + contentPath + `","size":2048}`
	response := onlineRequest(t, handler, http.MethodPost, "/api/v1/library/tracks/size", body)
	if response.Code != http.StatusOK {
		t.Fatalf("status = %d body=%s", response.Code, response.Body)
	}
	var payload struct {
		Track storage.Track `json:"track"`
	}
	if err := json.Unmarshal(response.Body.Bytes(), &payload); err != nil {
		t.Fatal(err)
	}
	if payload.Track.Size != 2048 {
		t.Fatalf("track size = %d, want 2048", payload.Track.Size)
	}
	track, err := store.TrackByPath(ctx, contentPath)
	if err != nil || track.Size != 2048 {
		t.Fatalf("stored track = %#v, err = %v", track, err)
	}
	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/library/tracks/size",
		`{"path":"content://missing","size":10}`)
	if response.Code != http.StatusNotFound || errorCode(t, response) != "track_not_found" {
		t.Fatalf("missing status = %d body=%s", response.Code, response.Body)
	}
	response = onlineRequest(t, handler, http.MethodPost, "/api/v1/library/tracks/size",
		`{"path":"`+contentPath+`","size":-1}`)
	if response.Code != http.StatusBadRequest || errorCode(t, response) != "invalid_size" {
		t.Fatalf("negative status = %d body=%s", response.Code, response.Body)
	}
}
