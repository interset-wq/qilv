package httpapi

import (
	"encoding/json"
	"net/http"
	"strconv"
	"strings"
	"time"
)

func (s *Server) history(w http.ResponseWriter, r *http.Request) {
	limit := 50
	if raw := strings.TrimSpace(r.URL.Query().Get("limit")); raw != "" {
		parsed, err := strconv.Atoi(raw)
		if err != nil || parsed < 1 {
			writeError(w, http.StatusBadRequest, "invalid_limit", "limit must be a positive integer")
			return
		}
		limit = parsed
	}
	entries, err := s.store.History(r.Context(), limit)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"entries": entries})
}

func (s *Server) recordPlay(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Track json.RawMessage `json:"track"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	if len(request.Track) == 0 || strings.TrimSpace(string(request.Track)) == "null" {
		writeError(w, http.StatusBadRequest, "invalid_track", "A track object is required")
		return
	}
	entry, err := s.store.RecordPlay(r.Context(), request.Track, time.Now().UTC())
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid_track", err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, entry)
}

func (s *Server) clearHistory(w http.ResponseWriter, r *http.Request) {
	cleared, err := s.store.ClearHistory(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"cleared": cleared})
}
