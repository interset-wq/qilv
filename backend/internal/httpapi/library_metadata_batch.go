package httpapi

import (
	"context"
	"database/sql"
	"errors"
	"net/http"
	"strings"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

const maxMetadataBatchPaths = 500

type metadataBatchResult struct {
	Path    string         `json:"path"`
	Status  string         `json:"status"`
	Track   *storage.Track `json:"track,omitempty"`
	Code    string         `json:"code,omitempty"`
	Message string         `json:"message,omitempty"`
}

// updateLibraryTrackMetadataBatch applies optional title/artist/album changes
// to selected library tracks without touching audio files or covers. Omitted
// fields stay unchanged; an explicitly empty artist or album clears that field.
func (s *Server) updateLibraryTrackMetadataBatch(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Paths  []string `json:"paths"`
		Title  *string  `json:"title"`
		Artist *string  `json:"artist"`
		Album  *string  `json:"album"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	if request.Title == nil && request.Artist == nil && request.Album == nil {
		writeError(w, http.StatusBadRequest, "metadata_invalid", "At least one metadata field is required")
		return
	}
	if request.Title != nil && strings.TrimSpace(*request.Title) == "" {
		writeError(w, http.StatusBadRequest, "metadata_invalid", "Track title is required")
		return
	}
	for _, field := range []*string{request.Title, request.Artist, request.Album} {
		if field != nil && len(strings.TrimSpace(*field)) > 300 {
			writeError(w, http.StatusBadRequest, "metadata_invalid", "Track metadata is too long")
			return
		}
	}
	seen := make(map[string]struct{}, len(request.Paths))
	paths := make([]string, 0, len(request.Paths))
	for _, raw := range request.Paths {
		path := strings.TrimSpace(raw)
		if path == "" {
			continue
		}
		if _, exists := seen[path]; exists {
			continue
		}
		seen[path] = struct{}{}
		paths = append(paths, path)
	}
	if len(paths) == 0 {
		writeError(w, http.StatusBadRequest, "invalid_paths", "One or more track paths are required")
		return
	}
	if len(paths) > maxMetadataBatchPaths {
		writeError(w, http.StatusBadRequest, "too_many_paths", "At most 500 tracks can be updated at once")
		return
	}
	results := make([]metadataBatchResult, 0, len(paths))
	updatedCount, failed := 0, 0
	for _, path := range paths {
		result := s.updateBatchMetadataTrack(r.Context(), path, request.Title, request.Artist, request.Album)
		if result.Status == "updated" {
			updatedCount++
		} else {
			failed++
		}
		results = append(results, result)
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"updated": updatedCount,
		"failed":  failed,
		"results": results,
	})
}

func (s *Server) updateBatchMetadataTrack(
	ctx context.Context,
	path string,
	titleField, artistField, albumField *string,
) metadataBatchResult {
	fail := func(code, message string) metadataBatchResult {
		return metadataBatchResult{Path: path, Status: "failed", Code: code, Message: message}
	}
	track, err := s.store.TrackByPath(ctx, path)
	if errors.Is(err, sql.ErrNoRows) {
		return fail("track_not_found", "Track is not in the library")
	}
	if err != nil {
		return fail("storage_error", "Unable to read track metadata")
	}
	title, artist, album := track.Title, track.Artist, track.Album
	if titleField != nil {
		title = strings.TrimSpace(*titleField)
	}
	if artistField != nil {
		artist = strings.TrimSpace(*artistField)
	}
	if albumField != nil {
		album = strings.TrimSpace(*albumField)
	}
	updated, err := s.store.UpdateTrackMetadata(ctx, path, title, artist, album)
	if errors.Is(err, sql.ErrNoRows) {
		return fail("track_not_found", "Track is not in the library")
	}
	if err != nil {
		if strings.Contains(err.Error(), "too long") || strings.Contains(err.Error(), "required") {
			return fail("metadata_invalid", err.Error())
		}
		return fail("storage_error", "Unable to update track metadata")
	}
	if s.covers != nil {
		updated = s.withCovers([]storage.Track{updated})[0]
	}
	return metadataBatchResult{
		Path: path, Status: "updated", Track: &updated,
	}
}
