package httpapi

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

func TestHealthRequiresLocalToken(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	handler := NewServer(store, "secret").Handler()

	unauthorized := httptest.NewRecorder()
	handler.ServeHTTP(unauthorized, httptest.NewRequest(http.MethodGet, "/api/v1/health", nil))
	if unauthorized.Code != http.StatusUnauthorized {
		t.Fatalf("unauthorized status = %d", unauthorized.Code)
	}

	request := httptest.NewRequest(http.MethodGet, "/api/v1/health", nil)
	request.Header.Set("X-Qilv-Token", "secret")
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, request)
	if response.Code != http.StatusOK {
		t.Fatalf("health status = %d: %s", response.Code, response.Body)
	}
	var health struct {
		Status  string `json:"status"`
		Version string `json:"version"`
	}
	if err := json.NewDecoder(response.Body).Decode(&health); err != nil {
		t.Fatal(err)
	}
	if health.Status != "ok" || health.Version == "" {
		t.Fatalf("health = %+v, want ok status and version", health)
	}
}

func TestImportIndexesAndroidContentURIs(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	handler := NewServer(store, "").Handler()
	body := `{
		"root":"content://com.android.providers.documents/tree/primary%3AMusic",
		"tracks":[{
			"path":"content://com.android.providers.documents/document/primary%3AMusic%2Fsong.mp3",
			"title":"Song","artist":"Artist","album":"","format":"mp3","size":1024,"duration":185
		}]
	}`
	request := httptest.NewRequest(http.MethodPost, "/api/v1/library/import", strings.NewReader(body))
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, request)
	if response.Code != http.StatusOK {
		t.Fatalf("status = %d, body = %s", response.Code, response.Body)
	}
	var result map[string]int
	if err := json.NewDecoder(response.Body).Decode(&result); err != nil {
		t.Fatal(err)
	}
	if result["indexed"] != 1 {
		t.Fatalf("indexed = %d, want 1", result["indexed"])
	}
}

func TestPruneRemovesStaleContentTracks(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	handler := NewServer(store, "").Handler()
	root := "content://com.android.providers.documents/tree/primary%3AMusic"
	keep := root + "/document/keep.mp3"
	stale := root + "/document/stale.mp3"
	importBody := `{"root":"` + root + `","tracks":[` +
		`{"path":"` + keep + `","title":"Keep","format":"mp3","size":10},` +
		`{"path":"` + stale + `","title":"Stale","format":"mp3","size":10}]}`
	importRequest := httptest.NewRequest(http.MethodPost, "/api/v1/library/import", strings.NewReader(importBody))
	importResponse := httptest.NewRecorder()
	handler.ServeHTTP(importResponse, importRequest)
	if importResponse.Code != http.StatusOK {
		t.Fatalf("import status = %d, body = %s", importResponse.Code, importResponse.Body)
	}
	pruneBody := `{"root":"` + root + `","keep":["` + keep + `"]}`
	pruneRequest := httptest.NewRequest(http.MethodPost, "/api/v1/library/prune", strings.NewReader(pruneBody))
	pruneResponse := httptest.NewRecorder()
	handler.ServeHTTP(pruneResponse, pruneRequest)
	if pruneResponse.Code != http.StatusOK {
		t.Fatalf("prune status = %d, body = %s", pruneResponse.Code, pruneResponse.Body)
	}
	var pruned map[string]int64
	if err := json.NewDecoder(pruneResponse.Body).Decode(&pruned); err != nil {
		t.Fatal(err)
	}
	if pruned["removed"] != 1 {
		t.Fatalf("removed = %d, want 1", pruned["removed"])
	}
	invalidRequest := httptest.NewRequest(http.MethodPost, "/api/v1/library/prune", strings.NewReader(`{"root":"relative","keep":[]}`))
	invalidResponse := httptest.NewRecorder()
	handler.ServeHTTP(invalidResponse, invalidRequest)
	if invalidResponse.Code != http.StatusBadRequest {
		t.Fatalf("invalid root status = %d, want 400", invalidResponse.Code)
	}
}

func TestToolboxMetadataLyricsBackupAndPlaylistExport(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	handler := NewServer(store, "").Handler()

	songDir := t.TempDir()
	songPath := filepath.Join(songDir, "Evening.mp3")
	if err := os.WriteFile(songPath, []byte("not real audio"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(songDir, "Evening.lrc"), []byte("[00:00.00]Evening line\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := store.UpsertTrack(t.Context(), storage.Track{
		Path: songPath, Title: "Evening", Artist: "Old Artist", Format: "mp3", Size: 14, Duration: 180,
	}); err != nil {
		t.Fatal(err)
	}

	body, _ := json.Marshal(map[string]string{
		"path": songPath, "title": "Evening Light", "artist": "QILV", "album": "First Light",
	})
	metadataRequest := httptest.NewRequest(http.MethodPost, "/api/v1/tracks/metadata", strings.NewReader(string(body)))
	metadataResponse := httptest.NewRecorder()
	handler.ServeHTTP(metadataResponse, metadataRequest)
	if metadataResponse.Code != http.StatusOK {
		t.Fatalf("metadata status = %d, body = %s", metadataResponse.Code, metadataResponse.Body)
	}
	var updated storage.Track
	if err := json.NewDecoder(metadataResponse.Body).Decode(&updated); err != nil {
		t.Fatal(err)
	}
	if updated.Title != "Evening Light" || updated.Artist != "QILV" || updated.Album != "First Light" {
		t.Fatalf("updated track = %+v", updated)
	}

	lyricsRequest := httptest.NewRequest(http.MethodGet,
		"/api/v1/tracks/lyrics?path="+url.QueryEscape(songPath), nil)
	lyricsResponse := httptest.NewRecorder()
	handler.ServeHTTP(lyricsResponse, lyricsRequest)
	if lyricsResponse.Code != http.StatusOK {
		t.Fatalf("lyrics status = %d", lyricsResponse.Code)
	}
	var lyrics struct {
		Lyrics string `json:"lyrics"`
		Found  bool   `json:"found"`
	}
	if err := json.NewDecoder(lyricsResponse.Body).Decode(&lyrics); err != nil {
		t.Fatal(err)
	}
	if !lyrics.Found || !strings.Contains(lyrics.Lyrics, "Evening line") {
		t.Fatalf("lyrics = %+v", lyrics)
	}

	createPlaylist := httptest.NewRequest(http.MethodPost, "/api/v1/playlists", strings.NewReader(`{"name":"Night"}`))
	createPlaylistResponse := httptest.NewRecorder()
	handler.ServeHTTP(createPlaylistResponse, createPlaylist)
	var playlist storage.Playlist
	if err := json.NewDecoder(createPlaylistResponse.Body).Decode(&playlist); err != nil {
		t.Fatal(err)
	}
	addBody, _ := json.Marshal(map[string]any{"paths": []string{songPath}})
	addRequest := httptest.NewRequest(http.MethodPost,
		"/api/v1/playlists/"+strconv.FormatInt(playlist.ID, 10)+"/tracks", strings.NewReader(string(addBody)))
	addResponse := httptest.NewRecorder()
	handler.ServeHTTP(addResponse, addRequest)
	if addResponse.Code != http.StatusOK {
		t.Fatalf("add playlist tracks status = %d, body = %s", addResponse.Code, addResponse.Body)
	}
	exportRequest := httptest.NewRequest(http.MethodGet,
		"/api/v1/playlists/"+strconv.FormatInt(playlist.ID, 10)+"/export?format=m3u", nil)
	exportResponse := httptest.NewRecorder()
	handler.ServeHTTP(exportResponse, exportRequest)
	if exportResponse.Code != http.StatusOK {
		t.Fatalf("export status = %d, body = %s", exportResponse.Code, exportResponse.Body)
	}
	exported := exportResponse.Body.String()
	if !strings.Contains(exported, "#EXTM3U") || !strings.Contains(exported, songPath) || !strings.Contains(exported, "QILV - Evening Light") {
		t.Fatalf("m3u export = %q", exported)
	}

	backupRequest := httptest.NewRequest(http.MethodGet, "/api/v1/backup", nil)
	backupResponse := httptest.NewRecorder()
	handler.ServeHTTP(backupResponse, backupRequest)
	if backupResponse.Code != http.StatusOK {
		t.Fatalf("backup status = %d", backupResponse.Code)
	}
	backupBytes := backupResponse.Body.Bytes()

	restoredStore, err := storage.Open(filepath.Join(t.TempDir(), "restored.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer restoredStore.Close()
	restoredHandler := NewServer(restoredStore, "").Handler()
	importRequest := httptest.NewRequest(http.MethodPost, "/api/v1/backup", strings.NewReader(string(backupBytes)))
	importResponse := httptest.NewRecorder()
	restoredHandler.ServeHTTP(importResponse, importRequest)
	if importResponse.Code != http.StatusOK {
		t.Fatalf("import backup status = %d, body = %s", importResponse.Code, importResponse.Body)
	}
	restoredTracks, err := restoredStore.Tracks(t.Context(), "Evening Light", 10)
	if err != nil || len(restoredTracks) != 1 {
		t.Fatalf("restored tracks = %#v, %v", restoredTracks, err)
	}
	restoredPlaylists, err := restoredStore.Playlists(t.Context())
	if err != nil || len(restoredPlaylists) != 1 || restoredPlaylists[0].TrackCount != 1 {
		t.Fatalf("restored playlists = %#v, %v", restoredPlaylists, err)
	}
}

func TestJSONEndpointsRejectTrailingValues(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	handler := NewServer(store, "").Handler()
	request := httptest.NewRequest(
		http.MethodPost,
		"/api/v1/library/scan",
		strings.NewReader(`{"path":"first"}{"path":"second"}`),
	)
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, request)
	if response.Code != http.StatusBadRequest {
		t.Fatalf("status = %d, body = %s", response.Code, response.Body)
	}
}

func TestBrowserOriginsDoNotReceiveCorsAccess(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	handler := NewServer(store, "").Handler()
	request := httptest.NewRequest(http.MethodGet, "/api/v1/health", nil)
	request.Header.Set("Origin", "http://localhost:5173")
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, request)
	if response.Header().Get("Access-Control-Allow-Origin") != "" {
		t.Fatal("local browser origins must not receive cross-origin access")
	}
}

func TestServer_ImportPlaylistM3U(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()

	musicDir := t.TempDir()
	songPath := filepath.Join(musicDir, "song.mp3")
	if err := os.WriteFile(songPath, []byte("audio"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := store.UpsertTrack(t.Context(), storage.Track{
		Path:   songPath,
		Title:  "Song",
		Artist: "Artist",
		Format: "mp3",
		Size:   5,
	}); err != nil {
		t.Fatal(err)
	}

	handler := NewServer(store, "").Handler()
	body := map[string]any{
		"name": "Imported",
		"content": strings.Join([]string{
			"#EXTM3U",
			"#EXTINF:1,Artist - Song",
			songPath,
			filepath.Join(musicDir, "missing.mp3"),
			"",
		}, "\n"),
	}
	payload, _ := json.Marshal(body)
	request := httptest.NewRequest(http.MethodPost, "/api/v1/playlists/import-m3u", strings.NewReader(string(payload)))
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, request)
	if response.Code != http.StatusOK {
		t.Fatalf("status = %d, body = %s", response.Code, response.Body.String())
	}
	var result struct {
		Playlist storage.Playlist `json:"playlist"`
		Imported int              `json:"imported"`
		Skipped  int              `json:"skipped"`
		Missing  []string         `json:"missing"`
	}
	if err := json.NewDecoder(response.Body).Decode(&result); err != nil {
		t.Fatal(err)
	}
	if result.Playlist.Name != "Imported" || result.Imported != 1 || result.Skipped != 1 {
		t.Fatalf("result = %+v", result)
	}
	if len(result.Missing) != 1 || result.Missing[0] != filepath.Join(musicDir, "missing.mp3") {
		t.Fatalf("missing = %#v", result.Missing)
	}
	tracks, err := store.PlaylistTracks(t.Context(), result.Playlist.ID)
	if err != nil {
		t.Fatal(err)
	}
	if len(tracks) != 1 || tracks[0].Path != songPath {
		t.Fatalf("tracks = %#v", tracks)
	}
}

func TestServer_DeleteTracks(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	if err := store.UpsertTrack(t.Context(), storage.Track{Path: "/tmp/a.mp3", Title: "A", Format: "mp3"}); err != nil {
		t.Fatal(err)
	}
	if err := store.UpsertTrack(t.Context(), storage.Track{Path: "/tmp/b.mp3", Title: "B", Format: "mp3"}); err != nil {
		t.Fatal(err)
	}
	handler := NewServer(store, "").Handler()
	body := `{"paths":["/tmp/a.mp3","/tmp/a.mp3",""]}`
	request := httptest.NewRequest(http.MethodPost, "/api/v1/library/tracks/delete", strings.NewReader(body))
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, request)
	if response.Code != http.StatusOK {
		t.Fatalf("status=%d body=%s", response.Code, response.Body.String())
	}
	var result map[string]int64
	if err := json.NewDecoder(response.Body).Decode(&result); err != nil {
		t.Fatal(err)
	}
	if result["removed"] != 1 {
		t.Fatalf("removed=%v", result)
	}
	tracks, err := store.Tracks(t.Context(), "", 10)
	if err != nil {
		t.Fatal(err)
	}
	if len(tracks) != 1 || tracks[0].Path != "/tmp/b.mp3" {
		t.Fatalf("tracks=%#v", tracks)
	}
}

func TestServer_ImportPlaylistM3U_BasePath(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	musicDir := t.TempDir()
	songPath := filepath.Join(musicDir, "song.mp3")
	if err := os.WriteFile(songPath, []byte("audio"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := store.UpsertTrack(t.Context(), storage.Track{Path: songPath, Title: "Song", Format: "mp3", Size: 5}); err != nil {
		t.Fatal(err)
	}
	handler := NewServer(store, "").Handler()
	body := map[string]any{
		"name":     "Rel",
		"content":  "#EXTM3U\nsong.mp3\n",
		"basePath": musicDir,
	}
	payload, _ := json.Marshal(body)
	request := httptest.NewRequest(http.MethodPost, "/api/v1/playlists/import-m3u", strings.NewReader(string(payload)))
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, request)
	if response.Code != http.StatusOK {
		t.Fatalf("status=%d body=%s", response.Code, response.Body.String())
	}
	var result struct {
		Imported int `json:"imported"`
	}
	if err := json.NewDecoder(response.Body).Decode(&result); err != nil {
		t.Fatal(err)
	}
	if result.Imported != 1 {
		t.Fatalf("imported=%d", result.Imported)
	}
}
