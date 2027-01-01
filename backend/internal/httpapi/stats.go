package httpapi

import (
	"encoding/json"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/interset-wq/qilv/backend/internal/stats"
)

func parseTimezoneOffset(r *http.Request) (int, bool) {
	raw := strings.TrimSpace(r.URL.Query().Get("tzOffsetMinutes"))
	if raw == "" {
		return 0, true
	}
	value, err := strconv.Atoi(raw)
	if err != nil || value < -14*60 || value > 14*60 {
		return 0, false
	}
	return value, true
}

func (s *Server) statsOverview(w http.ResponseWriter, r *http.Request) {
	offset, ok := parseTimezoneOffset(r)
	if !ok {
		writeError(w, http.StatusBadRequest, "invalid_timezone", "tzOffsetMinutes must be between -840 and 840")
		return
	}
	events, err := s.store.PlayEvents(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	overview := stats.ComputeOverview(events, time.Now().UTC(), offset)
	writeJSON(w, http.StatusOK, overview)
}

func (s *Server) recordPlaySession(w http.ResponseWriter, r *http.Request) {
	var request struct {
		SessionID  string          `json:"sessionId"`
		Track      json.RawMessage `json:"track"`
		ListenedMs int64           `json:"listenedMs"`
		PlayedAt   string          `json:"playedAt"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	if strings.TrimSpace(request.SessionID) == "" {
		writeError(w, http.StatusBadRequest, "invalid_session", "sessionId is required")
		return
	}
	if len(request.Track) == 0 || strings.TrimSpace(string(request.Track)) == "null" {
		writeError(w, http.StatusBadRequest, "invalid_track", "A track object is required")
		return
	}
	if request.ListenedMs < 0 {
		writeError(w, http.StatusBadRequest, "invalid_duration", "listenedMs must not be negative")
		return
	}
	playedAt := time.Now().UTC()
	if raw := strings.TrimSpace(request.PlayedAt); raw != "" {
		parsed, err := time.Parse(time.RFC3339Nano, raw)
		if err != nil {
			parsed, err = time.Parse(time.RFC3339, raw)
		}
		if err != nil {
			writeError(w, http.StatusBadRequest, "invalid_time", "playedAt must be an RFC3339 timestamp")
			return
		}
		playedAt = parsed
	}
	event, err := s.store.RecordPlaySession(
		r.Context(), request.SessionID, request.Track, request.ListenedMs, playedAt,
	)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid_track", err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, event)
}

func (s *Server) trackStats(w http.ResponseWriter, r *http.Request) {
	offset, ok := parseTimezoneOffset(r)
	if !ok {
		writeError(w, http.StatusBadRequest, "invalid_timezone", "tzOffsetMinutes must be between -840 and 840")
		return
	}
	key := strings.TrimSpace(r.URL.Query().Get("key"))
	if key == "" {
		writeError(w, http.StatusBadRequest, "invalid_track_key", "track key is required")
		return
	}
	events, err := s.store.PlayEvents(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	detail := stats.ComputeTrack(events, key, time.Now().UTC(), offset)
	if detail.PlayCount == 0 {
		writeError(w, http.StatusNotFound, "not_found", "No listening history for this track")
		return
	}
	writeJSON(w, http.StatusOK, detail)
}
