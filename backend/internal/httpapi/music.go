package httpapi

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"strings"
	"time"

	"github.com/interset-wq/qilv/backend/internal/assistant"
	"github.com/interset-wq/qilv/backend/internal/sources"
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

func (s *Server) searchAlbums(w http.ResponseWriter, r *http.Request) {
	s.searchCollections(w, r, sources.CollectionKindAlbum)
}

func (s *Server) searchPlaylists(w http.ResponseWriter, r *http.Request) {
	s.searchCollections(w, r, sources.CollectionKindPlaylist)
}

func (s *Server) searchCollections(w http.ResponseWriter, r *http.Request, kind string) {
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
	result := s.sources.SearchCollections(ctx, kind, request.Query, request.Sources, request.Credentials)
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
	err := s.assistant.StreamChatEvents(ctx, request.Config, request.Messages, func(event assistant.Event) error {
		return writeEvent(event.Type, event)
	})
	if err != nil {
		_ = writeEvent("error", assistant.Event{Type: "error", Error: err.Error()})
	}
}

func (s *Server) assistantConfirm(w http.ResponseWriter, r *http.Request) {
	var request struct {
		ID       string `json:"id"`
		Approved bool   `json:"approved"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 45*time.Second)
	defer cancel()
	result, err := s.assistant.Confirm(ctx, request.ID, request.Approved)
	if err != nil {
		writeError(w, http.StatusNotFound, "confirmation_unavailable", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, result)
}

func (s *Server) assistantAudit(w http.ResponseWriter, r *http.Request) {
	entries, err := s.assistant.AuditEntries(100)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "audit_read_failed", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"entries": entries})
}

func (s *Server) assistantAuditClear(w http.ResponseWriter, r *http.Request) {
	if err := s.assistant.ClearAudit(); err != nil {
		writeError(w, http.StatusInternalServerError, "audit_clear_failed", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"ok": true})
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
