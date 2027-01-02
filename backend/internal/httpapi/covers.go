package httpapi

import (
	"database/sql"
	"errors"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"

	"github.com/interset-wq/qilv/backend/internal/covers"
	"github.com/interset-wq/qilv/backend/internal/library"
	"github.com/interset-wq/qilv/backend/internal/storage"
)

func trackCoverURL(trackPath string) string {
	return "/api/v1/tracks/cover?path=" + url.QueryEscape(trackPath)
}

func versionedTrackCoverURL(trackPath string, updatedAt time.Time) string {
	url := trackCoverURL(trackPath)
	if !updatedAt.IsZero() {
		url += "&v=" + strconv.FormatInt(updatedAt.UnixNano(), 10)
	}
	return url
}

// withCovers adds the local track cover endpoint to tracks that have a stored
// embedded or sidecar cover.
func (s *Server) withCovers(tracks []storage.Track) []storage.Track {
	if s.covers == nil {
		return tracks
	}
	for i := range tracks {
		tracks[i].Title = library.RepairMetadataText(tracks[i].Title)
		tracks[i].Artist = library.RepairMetadataText(tracks[i].Artist)
		tracks[i].Album = library.RepairMetadataText(tracks[i].Album)
		if s.covers.HasLocal(tracks[i].Path) {
			tracks[i].Cover = versionedTrackCoverURL(
				tracks[i].Path, tracks[i].UpdatedAt,
			)
		}
	}
	return tracks
}

func (s *Server) coverProxy(w http.ResponseWriter, r *http.Request) {
	if s.covers == nil {
		writeError(w, http.StatusServiceUnavailable, "covers_unavailable", "Cover cache is not available")
		return
	}
	rawURL := strings.TrimSpace(r.URL.Query().Get("url"))
	if rawURL == "" {
		writeError(w, http.StatusBadRequest, "invalid_cover_url", "A cover url is required")
		return
	}
	result, err := s.covers.Fetch(r.Context(), rawURL, r.URL.Query().Get("source"))
	if err != nil {
		writeCoverError(w, err)
		return
	}
	writeImage(w, result)
}

func writeCoverError(w http.ResponseWriter, err error) {
	switch {
	case errors.Is(err, covers.ErrInvalidURL):
		writeError(w, http.StatusBadRequest, "invalid_cover_url", "Only public HTTP(S) cover urls are allowed")
	case errors.Is(err, covers.ErrNotImage):
		writeError(w, http.StatusBadGateway, "cover_not_image", "The provider did not return an image")
	case errors.Is(err, covers.ErrTooLarge):
		writeError(w, http.StatusBadGateway, "cover_too_large", "The cover image is too large")
	default:
		writeError(w, http.StatusBadGateway, "cover_unavailable", "Unable to load cover: "+err.Error())
	}
}

func (s *Server) trackCover(w http.ResponseWriter, r *http.Request) {
	if s.covers == nil {
		writeError(w, http.StatusServiceUnavailable, "covers_unavailable", "Cover store is not available")
		return
	}
	trackPath := strings.TrimSpace(r.URL.Query().Get("path"))
	if trackPath == "" {
		writeError(w, http.StatusBadRequest, "invalid_path", "A track path is required")
		return
	}
	result, err := s.covers.ReadLocal(trackPath)
	if err != nil {
		writeError(w, http.StatusNotFound, "cover_not_found", "No cover is stored for this track")
		return
	}
	writeImage(w, result)
}

func writeImage(w http.ResponseWriter, result covers.Result) {
	w.Header().Set("Content-Type", result.ContentType)
	w.Header().Set("Content-Length", strconv.Itoa(len(result.Data)))
	w.Header().Set("Cache-Control", "public, max-age=86400")
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write(result.Data)
}

// saveTrackCover fetches a provider cover through the SSRF-safe cover pipeline
// and stores it in the local cover cache for an existing library track without
// modifying the track's display metadata or audio file.
func (s *Server) saveTrackCover(w http.ResponseWriter, r *http.Request) {
	if s.covers == nil {
		writeError(w, http.StatusServiceUnavailable, "covers_unavailable", "Cover store is not available")
		return
	}
	var request struct {
		Path   string `json:"path"`
		URL    string `json:"url"`
		Source string `json:"source"`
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
	rawURL := strings.TrimSpace(request.URL)
	if rawURL == "" {
		writeError(w, http.StatusBadRequest, "invalid_cover_url", "A cover url is required")
		return
	}
	track, err := s.store.TrackByPath(r.Context(), path)
	if errors.Is(err, sql.ErrNoRows) {
		writeError(w, http.StatusNotFound, "track_not_found", "Track is not in the library")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	result, err := s.covers.Fetch(r.Context(), rawURL, strings.TrimSpace(request.Source))
	if err != nil {
		writeCoverError(w, err)
		return
	}
	if err := s.covers.SaveLocal(track.Path, result.Data); err != nil {
		writeError(w, http.StatusInternalServerError, "cover_save_failed", "Unable to store track cover")
		return
	}
	updated := s.withCovers([]storage.Track{track})
	writeJSON(w, http.StatusOK, map[string]any{"track": updated[0]})
}
