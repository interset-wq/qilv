package httpapi

import (
	"database/sql"
	"errors"
	"net/http"
	"strings"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

// updateTrackSize refreshes the indexed byte size after an Android content
// URI tag write replaced the document bytes through ContentResolver.
func (s *Server) updateTrackSize(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Path string `json:"path"`
		Size int64  `json:"size"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	path := strings.TrimSpace(request.Path)
	if path == "" {
		writeError(w, http.StatusBadRequest, "invalid_path", "A track path is required")
		return
	}
	if request.Size < 0 {
		writeError(w, http.StatusBadRequest, "invalid_size", "Track size must not be negative")
		return
	}
	if _, err := s.store.TrackByPath(r.Context(), path); errors.Is(err, sql.ErrNoRows) {
		writeError(w, http.StatusNotFound, "track_not_found", "Track is not in the library")
		return
	} else if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	if err := s.store.UpdateTrackFileSize(r.Context(), path, request.Size); err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	track, err := s.store.TrackByPath(r.Context(), path)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	updated := s.withCovers([]storage.Track{track})
	writeJSON(w, http.StatusOK, map[string]any{"track": updated[0]})
}
