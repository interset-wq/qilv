package httpapi

import (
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
