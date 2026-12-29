package httpapi

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

func writeAssistantSSE(w http.ResponseWriter, chunks ...string) {
	w.Header().Set("Content-Type", "text/event-stream")
	for _, chunk := range chunks {
		_, _ = w.Write([]byte(chunk))
	}
}

func TestAssistantStreamEmitsTypedToolAndConfirmEvents(t *testing.T) {
	store, err := storage.Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	if err := store.UpsertTrack(context.Background(), storage.Track{
		Path:  `C:\Music\Song.mp3`,
		Title: "Song", Artist: "Artist", Album: "Album", Format: "mp3", Size: 1024, Duration: 120,
	}); err != nil {
		t.Fatal(err)
	}
	mock := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var payload struct {
			Messages []map[string]any `json:"messages"`
		}
		_ = json.NewDecoder(r.Body).Decode(&payload)
		hasToolResult := false
		for _, message := range payload.Messages {
			if message["role"] == "tool" {
				hasToolResult = true
			}
		}
		if !hasToolResult {
			writeAssistantSSE(w,
				"data: {\"choices\":[{\"delta\":{\"tool_calls\":[{\"index\":0,\"id\":\"call_1\",\"type\":\"function\",\"function\":{\"name\":\"library_search\",\"arguments\":\"{\\\"query\\\":\\\"Song\\\"}\"}}]}}]}\n\n",
				"data: [DONE]\n\n")
			return
		}
		writeAssistantSSE(w,
			"data: {\"choices\":[{\"delta\":{\"tool_calls\":[{\"index\":0,\"id\":\"call_2\",\"type\":\"function\",\"function\":{\"name\":\"favorite_set\",\"arguments\":\"{\\\"query\\\":\\\"Song\\\",\\\"favorite\\\":true}\"}}]}}]}\n\n",
			"data: [DONE]\n\n")
	}))
	defer mock.Close()
	handler := NewServer(store, "secret").Handler()
	body := `{
		"config":{"baseUrl":"` + mock.URL + `/v1","model":"m","apiKey":"k",
			"tools":{"library_search":true,"favorite_set":true},"enableWrites":true},
		"messages":[{"role":"user","content":"favorite Song"}]
	}`
	request := httptest.NewRequest(http.MethodPost, "/api/v1/assistant/chat/stream", strings.NewReader(body))
	request.Header.Set("X-Qilv-Token", "secret")
	request.Header.Set("Content-Type", "application/json")
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, request)
	if response.Code != http.StatusOK {
		t.Fatalf("stream status = %d body = %s", response.Code, response.Body)
	}
	streamBody := response.Body.String()
	for _, expected := range []string{`"type":"tool"`, `"type":"confirm"`, `"type":"done"`} {
		if !strings.Contains(streamBody, expected) {
			t.Fatalf("stream missing %s: %s", expected, streamBody)
		}
	}
	confirmID := ""
	for _, line := range strings.Split(streamBody, "\n") {
		if !strings.HasPrefix(line, "data:") {
			continue
		}
		var event struct {
			Type string `json:"type"`
			ID   string `json:"id"`
		}
		if json.Unmarshal([]byte(strings.TrimSpace(strings.TrimPrefix(line, "data:"))), &event) == nil &&
			event.Type == "confirm" {
			confirmID = event.ID
		}
	}
	if confirmID == "" {
		t.Fatalf("missing confirmation id: %s", streamBody)
	}
	confirmBody := `{"id":"` + confirmID + `","approved":true}`
	confirmRequest := httptest.NewRequest(http.MethodPost, "/api/v1/assistant/confirm", strings.NewReader(confirmBody))
	confirmRequest.Header.Set("X-Qilv-Token", "secret")
	confirmRequest.Header.Set("Content-Type", "application/json")
	confirmResponse := httptest.NewRecorder()
	handler.ServeHTTP(confirmResponse, confirmRequest)
	if confirmResponse.Code != http.StatusOK {
		t.Fatalf("confirm status = %d body = %s", confirmResponse.Code, confirmResponse.Body)
	}
	var result map[string]any
	if err := json.NewDecoder(confirmResponse.Body).Decode(&result); err != nil {
		t.Fatal(err)
	}
	if result["status"] != "executed" || result["tool"] != "favorite_set" {
		t.Fatalf("confirm result = %#v", result)
	}
	missingRequest := httptest.NewRequest(http.MethodPost, "/api/v1/assistant/confirm", strings.NewReader(`{"id":"missing","approved":true}`))
	missingRequest.Header.Set("X-Qilv-Token", "secret")
	missingResponse := httptest.NewRecorder()
	handler.ServeHTTP(missingResponse, missingRequest)
	if missingResponse.Code != http.StatusNotFound {
		t.Fatalf("missing confirmation status = %d", missingResponse.Code)
	}
}
