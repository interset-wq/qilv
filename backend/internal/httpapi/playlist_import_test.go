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

func postImportM3U(t *testing.T, handler http.Handler, body map[string]any) (*httptest.ResponseRecorder, map[string]any) {
	t.Helper()
	payload, err := json.Marshal(body)
	if err != nil {
		t.Fatal(err)
	}
	request := httptest.NewRequest(http.MethodPost,
		"/api/v1/playlists/import-m3u", strings.NewReader(string(payload)))
	request.Header.Set("Content-Type", "application/json")
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, request)
	var parsed map[string]any
	if response.Code == http.StatusOK {
		if err := json.Unmarshal(response.Body.Bytes(), &parsed); err != nil {
			t.Fatal(err)
		}
	}
	return response, parsed
}

func TestImportPlaylistM3UConflictModes(t *testing.T) {
	ctx := t.Context()
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	handler := NewServer(store, "").Handler()
	trackA := filepath.Join(t.TempDir(), "a.mp3")
	trackB := filepath.Join(t.TempDir(), "b.mp3")
	for _, track := range []storage.Track{
		{Path: trackA, Title: "A", Artist: "Artist", Format: "mp3", Size: 5},
		{Path: trackB, Title: "B", Artist: "Artist", Format: "mp3", Size: 5},
	} {
		if err := store.UpsertTrack(ctx, track); err != nil {
			t.Fatal(err)
		}
	}
	existing, err := store.CreatePlaylist(ctx, "Mix")
	if err != nil {
		t.Fatal(err)
	}
	if err := store.AddPlaylistTracks(ctx, existing.ID, []string{trackA}); err != nil {
		t.Fatal(err)
	}
	content := strings.Join([]string{"#EXTM3U", trackB, filepath.Join(t.TempDir(), "missing.mp3")}, "\n")

	response, _ := postImportM3U(t, handler, map[string]any{
		"name": "Mix", "content": content,
	})
	if response.Code != http.StatusConflict || errorCode(t, response) != "playlist_exists" {
		t.Fatalf("default conflict response = %d: %s", response.Code, response.Body)
	}

	response, merged := postImportM3U(t, handler, map[string]any{
		"name": "Mix", "content": content, "conflictMode": "merge",
	})
	if response.Code != http.StatusOK {
		t.Fatalf("merge status = %d body=%s", response.Code, response.Body)
	}
	if merged["mode"] != "merged" || merged["imported"].(float64) != 1 ||
		merged["added"].(float64) != 1 || merged["duplicates"].(float64) != 0 ||
		merged["skipped"].(float64) != 1 {
		t.Fatalf("merge result = %#v", merged)
	}
	playlistMap := merged["playlist"].(map[string]any)
	if playlistMap["name"] != "Mix" || playlistMap["trackCount"].(float64) != 2 {
		t.Fatalf("merged playlist = %#v", playlistMap)
	}
	tracks, err := store.PlaylistTracks(ctx, existing.ID)
	if err != nil || len(tracks) != 2 || tracks[0].Path != trackA || tracks[1].Path != trackB {
		t.Fatalf("merged tracks = %#v, err = %v", tracks, err)
	}

	response, duplicateMerge := postImportM3U(t, handler, map[string]any{
		"name": "Mix", "content": content, "conflictMode": "merge",
	})
	if response.Code != http.StatusOK {
		t.Fatalf("duplicate merge status = %d body=%s", response.Code, response.Body)
	}
	if duplicateMerge["added"].(float64) != 0 || duplicateMerge["duplicates"].(float64) != 1 {
		t.Fatalf("duplicate merge = %#v", duplicateMerge)
	}
	tracks, _ = store.PlaylistTracks(ctx, existing.ID)
	if len(tracks) != 2 {
		t.Fatalf("merge duplicated playlist entries: %#v", tracks)
	}

	response, renamed := postImportM3U(t, handler, map[string]any{
		"name": "Mix", "content": content, "conflictMode": "rename",
	})
	if response.Code != http.StatusOK {
		t.Fatalf("rename status = %d body=%s", response.Code, response.Body)
	}
	if renamed["mode"] != "renamed" || renamed["playlist"].(map[string]any)["name"] != "Mix (2)" {
		t.Fatalf("renamed result = %#v", renamed)
	}
	response, renamedAgain := postImportM3U(t, handler, map[string]any{
		"name": "Mix", "content": content, "conflictMode": "rename",
	})
	if response.Code != http.StatusOK ||
		renamedAgain["playlist"].(map[string]any)["name"] != "Mix (3)" {
		t.Fatalf("second rename = %d %#v", response.Code, renamedAgain)
	}

	response, replaced := postImportM3U(t, handler, map[string]any{
		"name": "Mix", "content": content, "conflictMode": "replace",
	})
	if response.Code != http.StatusOK {
		t.Fatalf("replace status = %d body=%s", response.Code, response.Body)
	}
	if replaced["mode"] != "replaced" || replaced["added"].(float64) != 1 ||
		replaced["playlist"].(map[string]any)["trackCount"].(float64) != 1 {
		t.Fatalf("replace result = %#v", replaced)
	}
	tracks, _ = store.PlaylistTracks(ctx, existing.ID)
	if len(tracks) != 1 || tracks[0].Path != trackB {
		t.Fatalf("replaced tracks = %#v", tracks)
	}

	missingOnly := filepath.Join(t.TempDir(), "missing-only.mp3")
	response, _ = postImportM3U(t, handler, map[string]any{
		"name": "Mix", "content": missingOnly, "conflictMode": "replace",
	})
	if response.Code != http.StatusBadRequest || errorCode(t, response) != "no_matching_tracks" {
		t.Fatalf("empty replace response = %d: %s", response.Code, response.Body)
	}
	tracks, _ = store.PlaylistTracks(ctx, existing.ID)
	if len(tracks) != 1 || tracks[0].Path != trackB {
		t.Fatalf("failed replace modified playlist: %#v", tracks)
	}

	response, _ = postImportM3U(t, handler, map[string]any{
		"name": "Mix", "content": content, "conflictMode": "bogus",
	})
	if response.Code != http.StatusBadRequest || errorCode(t, response) != "invalid_conflict_mode" {
		t.Fatalf("invalid mode response = %d: %s", response.Code, response.Body)
	}
}

func TestCreateUniquePlaylistTruncatesLongNames(t *testing.T) {
	ctx := t.Context()
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	longName := strings.Repeat("长", 60)
	first, err := store.CreateUniquePlaylist(ctx, longName)
	if err != nil || first.Name != longName {
		t.Fatalf("first unique playlist = %#v, err = %v", first, err)
	}
	second, err := store.CreateUniquePlaylist(ctx, longName)
	if err != nil {
		t.Fatal(err)
	}
	if len([]rune(second.Name)) > 60 || !strings.HasSuffix(second.Name, " (2)") {
		t.Fatalf("second unique playlist name = %q (runes=%d)", second.Name, len([]rune(second.Name)))
	}
}
