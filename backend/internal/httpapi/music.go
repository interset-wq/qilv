package httpapi

import (
	"context"
	"net/http"
	"strings"
	"time"

	"github.com/interset-wq/qilv/backend/internal/assistant"
)

func (s *Server) search(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Query   string   `json:"query"`
		Sources []string `json:"sources"`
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
	result := s.sources.Search(ctx, request.Query, request.Sources)
	writeJSON(w, http.StatusOK, result)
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
