package httpapi

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"strings"
	"time"

	"github.com/interset-wq/qilv/backend/internal/assistant"
)

func (s *Server) search(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Query       string            `json:"query"`
		Sources     []string          `json:"sources"`
		Credentials map[string]string `json:"credentials,omitempty"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	if strings.TrimSpace(request.Query) == "" {
		writeError(w, http.StatusBadRequest, "query_required", "Enter a search phrase")
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 20*time.Second)
	defer cancel()
	result := s.sources.SearchWithCredentials(ctx, request.Query, request.Sources, request.Credentials)
	writeJSON(w, http.StatusOK, result)
}

func (s *Server) chatStream(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Config   assistant.Config    `json:"config"`
		Messages []assistant.Message `json:"messages"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	flusher, ok := w.(http.Flusher)
	if !ok {
		writeError(w, http.StatusInternalServerError, "stream_unsupported", "Streaming is not supported")
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 120*time.Second)
	defer cancel()
	w.Header().Set("Content-Type", "text/event-stream; charset=utf-8")
	w.Header().Set("Cache-Control", "no-cache")
	w.Header().Set("Connection", "keep-alive")
	w.WriteHeader(http.StatusOK)
	flusher.Flush()

	writeEvent := func(event string, value any) error {
		payload, err := json.Marshal(value)
		if err != nil {
			return err
		}
		if _, err := fmt.Fprintf(w, "event: %s\ndata: %s\n\n", event, payload); err != nil {
			return err
		}
		flusher.Flush()
		return nil
	}
	err := s.assistant.StreamChat(ctx, request.Config, request.Messages, func(delta string) error {
		return writeEvent("delta", map[string]string{"delta": delta})
	})
	if err != nil {
		_ = writeEvent("error", map[string]string{"error": err.Error()})
		return
	}
	_ = writeEvent("done", map[string]bool{"done": true})
}

func (s *Server) assistantTest(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Config assistant.Config `json:"config"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 45*time.Second)
	defer cancel()
	answer, err := s.assistant.TestConnection(ctx, request.Config)
	if err != nil {
		writeError(w, http.StatusBadGateway, "assistant_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"ok": "true", "answer": answer})
}

func (s *Server) chat(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Config   assistant.Config    `json:"config"`
		Messages []assistant.Message `json:"messages"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 65*time.Second)
	defer cancel()
	answer, err := s.assistant.Chat(ctx, request.Config, request.Messages)
	if err != nil {
		writeError(w, http.StatusBadGateway, "assistant_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"answer": answer})
}
