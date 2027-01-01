package httpapi

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

func TestBatchFavoritesUpdate(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	handler := NewServer(store, "").Handler()
	for _, track := range []storage.Track{
		{Path: "/music/a.flac", Title: "A", Format: "flac", Size: 10, Duration: 120},
		{Path: "/music/b.flac", Title: "B", Format: "flac", Size: 10, Duration: 90},
	} {
		if err := store.UpsertTrack(t.Context(), track); err != nil {
			t.Fatal(err)
		}
	}

	request := httptest.NewRequest(http.MethodPost, "/api/v1/favorites/batch",
		strings.NewReader(`{"paths":["/music/a.flac","/music/b.flac","/music/a.flac"],"favorite":true}`))
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, request)
	if response.Code != http.StatusOK {
		t.Fatalf("favorite batch status = %d, body = %s", response.Code, response.Body)
	}
	var payload map[string]int
	if err := json.NewDecoder(response.Body).Decode(&payload); err != nil {
		t.Fatal(err)
	}
	if payload["updated"] != 2 {
		t.Fatalf("updated = %d, want 2", payload["updated"])
	}
	favorites, err := store.Favorites(t.Context())
	if err != nil || len(favorites) != 2 {
		t.Fatalf("favorites = %+v, err = %v", favorites, err)
	}

	request = httptest.NewRequest(http.MethodPost, "/api/v1/favorites/batch",
		strings.NewReader(`{"paths":["/music/a.flac"],"favorite":false}`))
	response = httptest.NewRecorder()
	handler.ServeHTTP(response, request)
	if response.Code != http.StatusOK {
		t.Fatalf("unfavorite batch status = %d, body = %s", response.Code, response.Body)
	}
	favorites, err = store.Favorites(t.Context())
	if err != nil || len(favorites) != 1 || favorites[0].Path != "/music/b.flac" {
		t.Fatalf("favorites after unfavorite = %+v, err = %v", favorites, err)
	}

	empty := httptest.NewRequest(http.MethodPost, "/api/v1/favorites/batch",
		strings.NewReader(`{"paths":["  "],"favorite":true}`))
	emptyResponse := httptest.NewRecorder()
	handler.ServeHTTP(emptyResponse, empty)
	if emptyResponse.Code != http.StatusBadRequest {
		t.Fatalf("empty batch status = %d, want 400", emptyResponse.Code)
	}
}
