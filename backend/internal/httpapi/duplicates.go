package httpapi

import (
	"database/sql"
	"errors"
	"net/http"
	"strings"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

const maxDuplicateIgnorePaths = 500

// ignoreDuplicates records one duplicate candidate group (identified by its
// member track paths) as ignored so the inspector hides it until restored.
func (s *Server) ignoreDuplicates(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Paths []string `json:"paths"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	if len(request.Paths) == 0 {
		writeError(w, http.StatusBadRequest, "invalid_paths", "One or more track paths are required")
		return
	}
	if len(request.Paths) > maxDuplicateIgnorePaths {
		writeError(w, http.StatusBadRequest, "too_many_paths", "At most 500 tracks can be ignored at once")
		return
	}
	groups := make(map[string]storage.Track)
	for _, raw := range request.Paths {
		path := strings.TrimSpace(raw)
		if path == "" {
			continue
		}
		track, err := s.store.TrackByPath(r.Context(), path)
		if errors.Is(err, sql.ErrNoRows) {
			continue
		}
		if err != nil {
			writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
			return
		}
		if track.Size <= 0 {
			continue
		}
		groups[storage.DuplicateGroupKey(track.Title, track.Artist, track.Size)] = track
	}
	if len(groups) == 0 {
		writeError(w, http.StatusNotFound, "track_not_found", "No matching library tracks were found")
		return
	}
	for _, track := range groups {
		if err := s.store.IgnoreDuplicateGroup(r.Context(), track.Title, track.Artist, track.Size); err != nil {
			writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
			return
		}
	}
	writeJSON(w, http.StatusOK, map[string]any{"ignored": len(groups)})
}

// unignoreDuplicates restores a previously ignored duplicate candidate group.
func (s *Server) unignoreDuplicates(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Title  string `json:"title"`
		Artist string `json:"artist"`
		Size   int64  `json:"size"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	if strings.TrimSpace(request.Title) == "" || request.Size <= 0 {
		writeError(w, http.StatusBadRequest, "invalid_group", "Track title and positive size are required")
		return
	}
	removed, err := s.store.UnignoreDuplicateGroup(r.Context(), request.Title, request.Artist, request.Size)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	if !removed {
		writeError(w, http.StatusNotFound, "not_ignored", "Duplicate group is not ignored")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"restored": 1})
}

// ignoredDuplicates lists duplicate groups currently hidden from the inspector.
func (s *Server) ignoredDuplicates(w http.ResponseWriter, r *http.Request) {
	groups, err := s.store.IgnoredDuplicateGroups(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"groups": groups})
}
