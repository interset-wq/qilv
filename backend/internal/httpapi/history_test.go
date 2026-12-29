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

func TestHistoryEndpointsRecordListAndClear(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	handler := NewServer(store, "").Handler()

	first := `{"track":{"path":"C:\\Music\\one.flac","title":"One","artist":"Artist","format":"flac","size":10,"duration":180,"favorite":false}}`
	second := `{"track":{"path":"https://example.invalid/stream","title":"Two","remoteSource":"kuwo","remoteId":"7","remotePayload":{"rid":7}}}`
	for _, body := range []string{first, second} {
		request := httptest.NewRequest(http.MethodPost, "/api/v1/history", strings.NewReader(body))
		response := httptest.NewRecorder()
		handler.ServeHTTP(response, request)
		if response.Code != http.StatusCreated {
			t.Fatalf("record status = %d, body = %s", response.Code, response.Body)
		}
	}

	listRequest := httptest.NewRequest(http.MethodGet, "/api/v1/history?limit=5", nil)
	listResponse := httptest.NewRecorder()
	handler.ServeHTTP(listResponse, listRequest)
	if listResponse.Code != http.StatusOK {
		t.Fatalf("history status = %d, body = %s", listResponse.Code, listResponse.Body)
	}
	var list struct {
		Entries []storage.PlayHistoryEntry `json:"entries"`
	}
	if err := json.NewDecoder(listResponse.Body).Decode(&list); err != nil {
		t.Fatal(err)
	}
	if len(list.Entries) != 2 {
		t.Fatalf("entries = %d, want 2", len(list.Entries))
	}
	if list.Entries[0].TrackKey != "remote:kuwo:7" {
		t.Fatalf("newest entry = %+v", list.Entries[0])
	}

	invalidRequest := httptest.NewRequest(http.MethodPost, "/api/v1/history", strings.NewReader(`{"track":{"title":"No Path"}}`))
	invalidResponse := httptest.NewRecorder()
	handler.ServeHTTP(invalidResponse, invalidRequest)
	if invalidResponse.Code != http.StatusBadRequest {
		t.Fatalf("invalid status = %d, want 400", invalidResponse.Code)
	}

	clearRequest := httptest.NewRequest(http.MethodDelete, "/api/v1/history", nil)
	clearResponse := httptest.NewRecorder()
	handler.ServeHTTP(clearResponse, clearRequest)
	if clearResponse.Code != http.StatusOK {
		t.Fatalf("clear status = %d, body = %s", clearResponse.Code, clearResponse.Body)
	}
	var cleared map[string]int64
	if err := json.NewDecoder(clearResponse.Body).Decode(&cleared); err != nil {
		t.Fatal(err)
	}
	if cleared["cleared"] != 2 {
		t.Fatalf("cleared = %#v", cleared)
	}
}
