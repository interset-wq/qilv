package httpapi

import (
	"database/sql"
	"errors"
	"net/http"
	"os"
	"path/filepath"
	"strings"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

const (
	maxLibraryGapTracks = 2000
	maxSavedLyricsBytes = 512 * 1024
	lyricsSidecarSuffix = ".lrc"
)

type libraryGapTrack struct {
	Track              storage.Track `json:"track"`
	MissingCover       bool          `json:"missingCover"`
	MissingLyrics      bool          `json:"missingLyrics"`
	ContentLyricsCheck bool          `json:"contentLyricsCheck"`
}

// libraryGaps lists local library tracks that still lack a cached local cover
// or local lyrics. Lyrics checks cover filesystem paths only; Android SAF
// content:// tracks are reported for missing covers only.
func (s *Server) libraryGaps(w http.ResponseWriter, r *http.Request) {
	tracks, err := s.store.AllTracks(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	gaps := make([]libraryGapTrack, 0)
	missingCover, missingLyrics, totalGapTracks := 0, 0, 0
	for _, track := range tracks {
		coverMissing := s.covers == nil || !s.covers.HasLocal(track.Path)
		lyricsMissing := false
		if _, _, found := localTrackLyrics(track.Path); isFilesystemTrackPath(track.Path) {
			lyricsMissing = !found
		}
		contentLyricsCheck := strings.HasPrefix(strings.ToLower(track.Path), "content://")
		if coverMissing {
			missingCover++
		}
		if lyricsMissing {
			missingLyrics++
		}
		if !coverMissing && !lyricsMissing && !contentLyricsCheck {
			continue
		}
		totalGapTracks++
		if len(gaps) >= maxLibraryGapTracks {
			continue
		}
		gaps = append(gaps, libraryGapTrack{
			Track:              s.withCovers([]storage.Track{track})[0],
			MissingCover:       coverMissing,
			MissingLyrics:      lyricsMissing,
			ContentLyricsCheck: contentLyricsCheck,
		})
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"tracks":        gaps,
		"missingCover":  missingCover,
		"missingLyrics": missingLyrics,
		"total":         totalGapTracks,
		"truncated":     totalGapTracks > len(gaps),
	})
}

func isFilesystemTrackPath(path string) bool {
	path = strings.TrimSpace(path)
	return path != "" && !strings.HasPrefix(strings.ToLower(path), "content://") && isAbsPath(path)
}

// saveTrackLyrics writes lyrics to a new same-name .lrc sidecar next to the
// local audio file. Existing sidecars are never overwritten.
func (s *Server) saveTrackLyrics(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Path   string `json:"path"`
		Lyrics string `json:"lyrics"`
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
	if !isFilesystemTrackPath(path) {
		writeError(w, http.StatusBadRequest, "unsupported_path", "Lyrics can only be saved for local filesystem tracks")
		return
	}
	lyrics := strings.TrimSpace(request.Lyrics)
	if lyrics == "" {
		writeError(w, http.StatusBadRequest, "lyrics_empty", "Lyrics content is required")
		return
	}
	if len(lyrics) > maxSavedLyricsBytes {
		writeError(w, http.StatusBadRequest, "lyrics_too_large", "Lyrics content is too large")
		return
	}
	if _, err := s.store.TrackByPath(r.Context(), path); errors.Is(err, sql.ErrNoRows) {
		writeError(w, http.StatusNotFound, "track_not_found", "Track is not in the library")
		return
	} else if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	if _, err := os.Stat(path); err != nil {
		if errors.Is(err, os.ErrNotExist) {
			writeError(w, http.StatusNotFound, "file_not_found", "Target audio file does not exist")
			return
		}
		writeError(w, http.StatusInternalServerError, "lyrics_write_failed", "Unable to inspect target audio file")
		return
	}
	sidecar := strings.TrimSuffix(path, filepath.Ext(path)) + lyricsSidecarSuffix
	file, err := os.OpenFile(sidecar, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0o644)
	if err != nil {
		if errors.Is(err, os.ErrExist) {
			writeError(w, http.StatusConflict, "lyrics_exists", "A lyrics sidecar already exists for this track")
			return
		}
		writeError(w, http.StatusInternalServerError, "lyrics_write_failed", "Unable to create lyrics sidecar")
		return
	}
	if _, err := file.WriteString(request.Lyrics); err != nil {
		_ = file.Close()
		_ = os.Remove(sidecar)
		writeError(w, http.StatusInternalServerError, "lyrics_write_failed", "Unable to write lyrics sidecar")
		return
	}
	if err := file.Close(); err != nil {
		_ = os.Remove(sidecar)
		writeError(w, http.StatusInternalServerError, "lyrics_write_failed", "Unable to save lyrics sidecar")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"path":    path,
		"sidecar": sidecar,
		"saved":   true,
	})
}
