package httpapi

import (
	"context"
	"encoding/json"
	"net/http"
	"path/filepath"
	"strings"
	"testing"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

func TestDuplicateIgnoreEndpointsHideAndRestoreGroups(t *testing.T) {
	ctx := context.Background()
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	for _, path := range []string{`C:\A\song.mp3`, `D:\B\copy.mp3`} {
		if err := store.UpsertTrack(ctx, storage.Track{
			Path: path, Title: "Same Song", Artist: "Same Artist", Format: "mp3", Size: 42,
		}); err != nil {
			t.Fatal(err)
		}
	}
	handler := NewServer(store, "secret").Handler()

	response := onlineRequest(t, handler, http.MethodGet, "/api/v1/toolbox/duplicates", "")
	if response.Code != http.StatusOK {
		t.Fatalf("duplicates status = %d body=%s", response.Code, response.Body)
	}
	var listing struct {
		Groups [][]storage.Track `json:"groups"`
	}
	if err := json.Unmarshal(response.Body.Bytes(), &listing); err != nil {
		t.Fatal(err)
	}
	if len(listing.Groups) != 1 || len(listing.Groups[0]) != 2 {
		t.Fatalf("duplicates = %#v", listing.Groups)
	}

	ignoreBody, _ := json.Marshal(map[string]any{
		"paths": []string{`C:\A\song.mp3`, `D:\B\copy.mp3`},
	})
	response = onlineRequest(t, handler, http.MethodPost,
		"/api/v1/toolbox/duplicates/ignore", string(ignoreBody))
	if response.Code != http.StatusOK || !strings.Contains(response.Body.String(), `"ignored":1`) {
		t.Fatalf("ignore status = %d body=%s", response.Code, response.Body)
	}
	response = onlineRequest(t, handler, http.MethodGet, "/api/v1/toolbox/duplicates", "")
	if err := json.Unmarshal(response.Body.Bytes(), &listing); err != nil {
		t.Fatal(err)
	}
	if len(listing.Groups) != 0 {
		t.Fatalf("duplicates after ignore = %#v", listing.Groups)
	}
	response = onlineRequest(t, handler, http.MethodGet,
		"/api/v1/toolbox/duplicates/ignored", "")
	var ignored struct {
		Groups []storage.IgnoredDuplicateGroup `json:"groups"`
	}
	if err := json.Unmarshal(response.Body.Bytes(), &ignored); err != nil {
		t.Fatal(err)
	}
	if len(ignored.Groups) != 1 || ignored.Groups[0].Title != "Same Song" {
		t.Fatalf("ignored groups = %#v", ignored.Groups)
	}

	unignoreBody, _ := json.Marshal(map[string]any{
		"title": "Same Song", "artist": "Same Artist", "size": 42,
	})
	response = onlineRequest(t, handler, http.MethodPost,
		"/api/v1/toolbox/duplicates/unignore", string(unignoreBody))
	if response.Code != http.StatusOK {
		t.Fatalf("unignore status = %d body=%s", response.Code, response.Body)
	}
	response = onlineRequest(t, handler, http.MethodGet, "/api/v1/toolbox/duplicates", "")
	if err := json.Unmarshal(response.Body.Bytes(), &listing); err != nil {
		t.Fatal(err)
	}
	if len(listing.Groups) != 1 {
		t.Fatalf("duplicates after restore = %#v", listing.Groups)
	}
	response = onlineRequest(t, handler, http.MethodPost,
		"/api/v1/toolbox/duplicates/unignore", string(unignoreBody))
	if response.Code != http.StatusNotFound || errorCode(t, response) != "not_ignored" {
		t.Fatalf("second unignore = %d body=%s", response.Code, response.Body)
	}
}
