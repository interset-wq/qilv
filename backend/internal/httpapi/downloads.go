package httpapi

import (
	"context"
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/interset-wq/qilv/backend/internal/downloads"
	"github.com/interset-wq/qilv/backend/internal/sources"
)

func (s *Server) downloadsAvailable(w http.ResponseWriter) bool {
	if s.downloads == nil {
		message := "Download manager is unavailable"
		if s.downloadsErr != nil {
			message = s.downloadsErr.Error()
		}
		writeError(w, http.StatusInternalServerError, "downloads_unavailable", message)
		return false
	}
	return true
}

func (s *Server) createDownload(w http.ResponseWriter, r *http.Request) {
	if err := s.requireOnline(r.Context()); err != nil {
		writeSourceError(w, err)
		return
	}
	if !s.downloadsAvailable(w) {
		return
	}
	var request onlineSongRequest
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	if capability, ok := s.sources.Capability(request.Source); !ok {
		writeError(w, http.StatusNotFound, "source_not_found", "Unknown source: "+request.Source)
		return
	} else if !capability.Download || !capability.Stream {
		writeSourceError(w, sources.ErrUnsupported)
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 30*time.Second)
	defer cancel()
	stream, err := s.sources.Stream(ctx, request.Source, request.Song, request.Quality, strings.TrimSpace(request.Cookie))
	if err != nil {
		writeSourceError(w, err)
		return
	}
	job, err := s.downloads.Enqueue(downloads.Request{
		Source: stream.Source, SongID: stream.SongID,
		Name: request.Song.Name, Artist: request.Song.Artist, Album: request.Song.Album,
		Quality: stream.Quality, Format: firstNonEmpty(stream.Format, request.Song.Ext),
		URL: stream.URL,
	})
	if err != nil {
		writeError(w, http.StatusBadRequest, "download_failed", err.Error())
		return
	}
	writeJSON(w, http.StatusAccepted, job)
}

func (s *Server) listDownloads(w http.ResponseWriter, r *http.Request) {
	if !s.downloadsAvailable(w) {
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"downloads": s.downloads.List()})
}

func (s *Server) getDownload(w http.ResponseWriter, r *http.Request) {
	if !s.downloadsAvailable(w) {
		return
	}
	job, ok := s.downloads.Get(r.PathValue("id"))
	if !ok {
		writeError(w, http.StatusNotFound, "download_not_found", "Download does not exist")
		return
	}
	writeJSON(w, http.StatusOK, job)
}

func (s *Server) pauseDownload(w http.ResponseWriter, r *http.Request) {
	if !s.downloadsAvailable(w) {
		return
	}
	job, err := s.downloads.Pause(r.PathValue("id"))
	if err != nil {
		writeDownloadError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, job)
}

func (s *Server) resumeDownload(w http.ResponseWriter, r *http.Request) {
	if !s.downloadsAvailable(w) {
		return
	}
	job, err := s.downloads.Resume(r.PathValue("id"))
	if err != nil {
		writeDownloadError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, job)
}

func (s *Server) deleteDownload(w http.ResponseWriter, r *http.Request) {
	if !s.downloadsAvailable(w) {
		return
	}
	id := r.PathValue("id")
	if err := s.downloads.Remove(id); err != nil {
		writeDownloadError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"deleted": true, "id": id})
}

func writeDownloadError(w http.ResponseWriter, err error) {
	switch {
	case errors.Is(err, downloads.ErrNotFound):
		writeError(w, http.StatusNotFound, "download_not_found", err.Error())
	case errors.Is(err, downloads.ErrNotActive):
		writeError(w, http.StatusConflict, "download_not_active", err.Error())
	case errors.Is(err, downloads.ErrNotPaused):
		writeError(w, http.StatusConflict, "download_not_paused", err.Error())
	case errors.Is(err, downloads.ErrNotResumable):
		writeError(w, http.StatusConflict, "download_not_resumable", err.Error())
	default:
		writeError(w, http.StatusBadRequest, "download_failed", err.Error())
	}
}

func firstNonEmpty(values ...string) string {
	for _, value := range values {
		if trimmed := strings.TrimSpace(value); trimmed != "" {
			return trimmed
		}
	}
	return ""
}
