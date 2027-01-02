package httpapi

import (
	"context"
	"encoding/json"
	"net/http"
	"path/filepath"
	"strings"
	"testing"

	"github.com/interset-wq/qilv/backend/internal/library"
	"github.com/interset-wq/qilv/backend/internal/sources"
	"github.com/interset-wq/qilv/backend/internal/storage"
)

func TestBatchMetadataUpdatesOnlySelectedFields(t *testing.T) {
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

	first := "/music/first.mp3"
	second := "content://com.android.providers.documents/tree/primary%3AMusic/document/primary%3AMusic%2Fsecond.mp3"
	for _, track := range []storage.Track{
		{Path: first, Title: "First", Artist: "Old A", Album: "Keep A", Format: "mp3", Size: 10},
		{Path: second, Title: "Second", Artist: "Old B", Album: "Keep B", Format: "mp3", Size: 10},
	} {
		if err := store.UpsertTrack(ctx, track); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := store.ToggleFavorite(ctx, first); err != nil {
		t.Fatal(err)
	}
	if err := server.covers.SaveLocal(first, testPNGCover(t)); err != nil {
		t.Fatal(err)
	}

	body, _ := json.Marshal(map[string]any{
		"paths":  []string{first, second, first, "/music/missing.mp3"},
		"artist": " Various Artists ",
	})
	response := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/metadata/batch", string(body))
	if response.Code != http.StatusOK {
		t.Fatalf("batch metadata status = %d body=%s", response.Code, response.Body)
	}
	var summary struct {
		Updated int `json:"updated"`
		Failed  int `json:"failed"`
		Results []struct {
			Path   string         `json:"path"`
			Status string         `json:"status"`
			Code   string         `json:"code"`
			Track  *storage.Track `json:"track"`
		} `json:"results"`
	}
	if err := json.Unmarshal(response.Body.Bytes(), &summary); err != nil {
		t.Fatal(err)
	}
	if summary.Updated != 2 || summary.Failed != 1 || len(summary.Results) != 3 ||
		summary.Results[2].Path != "/music/missing.mp3" ||
		summary.Results[2].Status != "failed" || summary.Results[2].Code != "track_not_found" {
		t.Fatalf("summary = %#v", summary)
	}
	firstTrack, err := store.TrackByPath(ctx, first)
	if err != nil {
		t.Fatal(err)
	}
	if firstTrack.Title != "First" || firstTrack.Artist != "Various Artists" ||
		firstTrack.Album != "Keep A" || !firstTrack.Favorite {
		t.Fatalf("first track = %#v", firstTrack)
	}
	secondTrack, err := store.TrackByPath(ctx, second)
	if err != nil {
		t.Fatal(err)
	}
	if secondTrack.Title != "Second" || secondTrack.Artist != "Various Artists" ||
		secondTrack.Album != "Keep B" {
		t.Fatalf("second track = %#v", secondTrack)
	}
	if summary.Results[0].Track == nil || summary.Results[0].Track.Cover == "" {
		t.Fatalf("updated track result lost cover: %#v", summary.Results[0].Track)
	}

	// Explicit empty strings clear artist/album while omitted title stays intact.
	clearBody, _ := json.Marshal(map[string]any{
		"paths": []string{first}, "album": "", "artist": "",
	})
	clearResponse := onlineRequest(t, handler, http.MethodPost,
		"/api/v1/library/tracks/metadata/batch", string(clearBody))
	if clearResponse.Code != http.StatusOK {
		t.Fatalf("clear status = %d body=%s", clearResponse.Code, clearResponse.Body)
	}
	cleared, err := store.TrackByPath(ctx, first)
	if err != nil || cleared.Title != "First" || cleared.Artist != "" || cleared.Album != "" {
		t.Fatalf("cleared track = %#v err=%v", cleared, err)
	}

	// A later scan must not overwrite metadata explicitly edited in a batch.
	if err := store.UpsertTrack(ctx, storage.Track{
		Path: first, Title: "Scanned Title", Artist: "Scanned Artist",
		Album: "Scanned Album", Format: "mp3", Size: 10,
	}); err != nil {
		t.Fatal(err)
	}
	preserved, err := store.TrackByPath(ctx, first)
	if err != nil || preserved.Title != "First" || preserved.Artist != "" || preserved.Album != "" {
		t.Fatalf("batch edited metadata was overwritten by scan: %#v err=%v", preserved, err)
	}
}

func TestBatchMetadataValidatesFields(t *testing.T) {
	handler := newOnlineTestServer(t, &httpTestProvider{})
	cases := []struct {
		body string
		code string
	}{
		{`{"paths":["/music/a.mp3"]}`, "metadata_invalid"},
		{`{"paths":["/music/a.mp3"],"title":"   "}`, "metadata_invalid"},
		{`{"paths":["/music/a.mp3"],"artist":"` + strings.Repeat("x", 301) + `"}`, "metadata_invalid"},
		{`{"paths":[" "],"artist":"A"}`, "invalid_paths"},
	}
	for _, test := range cases {
		response := onlineRequest(t, handler, http.MethodPost,
			"/api/v1/library/tracks/metadata/batch", test.body)
		if response.Code != http.StatusBadRequest || errorCode(t, response) != test.code {
			t.Fatalf("body %s => %d: %s", test.body, response.Code, response.Body)
		}
	}
}
