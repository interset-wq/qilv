package assistant

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestChatUsesOpenAICompatibleEndpoint(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/v1/chat/completions" {
			t.Errorf("path = %s", r.URL.Path)
		}
		if r.Header.Get("Authorization") != "Bearer secret" {
			t.Error("authorization header was not forwarded")
		}
		var payload struct {
			Model    string    `json:"model"`
			Messages []Message `json:"messages"`
		}
		if err := json.NewDecoder(r.Body).Decode(&payload); err != nil {
			t.Fatal(err)
		}
		if payload.Model != "test-model" || len(payload.Messages) < 2 {
			t.Fatalf("unexpected payload: %#v", payload)
		}
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(`{"choices":[{"message":{"content":"Hello from the test model."}}]}`))
	}))
	defer server.Close()

	service := NewService(nil)
	answer, err := service.Chat(context.Background(), Config{
		BaseURL: server.URL + "/v1", Model: "test-model", APIKey: "secret",
	}, []Message{{Role: "user", Content: "Recommend something"}})
	if err != nil {
		t.Fatal(err)
	}
	if answer != "Hello from the test model." {
		t.Fatalf("answer = %q", answer)
	}
}

func TestChatRejectsNonLocalHTTPProvider(t *testing.T) {
	_, err := chatEndpoint("http://example.com/v1")
	if err == nil {
		t.Fatal("expected insecure remote endpoint to be rejected")
	}
}
