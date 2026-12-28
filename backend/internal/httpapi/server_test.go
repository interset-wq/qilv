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
