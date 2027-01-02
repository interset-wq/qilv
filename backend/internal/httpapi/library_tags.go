package httpapi

import (
	"context"
	"database/sql"
	"errors"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/interset-wq/qilv/backend/internal/mediafile"
)

const maxLibraryTagWritePaths = 500

type libraryTagWriteResult struct {
	Path          string `json:"path"`
	Status        string `json:"status"`
	Code          string `json:"code,omitempty"`
	Message       string `json:"message,omitempty"`
	Size          int64  `json:"size,omitempty"`
	CoverEmbedded bool   `json:"coverEmbedded,omitempty"`
}

// embedLibraryTrackTags writes the library's display metadata (and optionally
// the locally stored cover) into existing local MP3/FLAC/M4A files. Each file
// is replaced atomically by mediafile.Embed and individual failures are
// reported per track instead of aborting the whole batch.
func (s *Server) embedLibraryTrackTags(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Paths      []string `json:"paths"`
		EmbedCover bool     `json:"embedCover"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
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
	if len(paths) > maxLibraryTagWritePaths {
		writeError(w, http.StatusBadRequest, "too_many_paths", "At most 500 tracks can be written at once")
		return
	}

	results := make([]libraryTagWriteResult, 0, len(paths))
	embedded, skipped, failed := 0, 0, 0
	for _, requestedPath := range paths {
		result := s.embedLibraryTrackTag(r.Context(), requestedPath, request.EmbedCover)
		switch result.Status {
		case "embedded":
			embedded++
		case "skipped":
			skipped++
		default:
			failed++
		}
		results = append(results, result)
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"embedded": embedded,
		"skipped":  skipped,
		"failed":   failed,
		"results":  results,
	})
}

func (s *Server) embedLibraryTrackTag(ctx context.Context, path string, embedCover bool) libraryTagWriteResult {
	skip := func(code, message string) libraryTagWriteResult {
		return libraryTagWriteResult{Path: path, Status: "skipped", Code: code, Message: message}
	}
	fail := func(code, message string) libraryTagWriteResult {
		return libraryTagWriteResult{Path: path, Status: "failed", Code: code, Message: message}
	}
	track, err := s.store.TrackByPath(ctx, path)
	if errors.Is(err, sql.ErrNoRows) {
		return skip("track_not_found", "Track is not in the library")
	}
	if err != nil {
		return fail("storage_error", "Unable to read track metadata")
	}
	trackPath := track.Path
	if strings.HasPrefix(strings.ToLower(trackPath), "content://") || !isAbsPath(trackPath) {
		return skip("unsupported_path", "Only local filesystem paths can be written")
	}
	if !mediafile.SupportedFormat(filepath.Ext(trackPath)) {
		return skip("unsupported_format", "Only MP3, FLAC, and M4A tag writing are supported")
	}
	info, err := os.Stat(trackPath)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return fail("file_not_found", "Target file does not exist")
		}
		return fail("tag_write_failed", "Unable to read target file")
	}
	if info.IsDir() {
		return fail("invalid_path", "Target path is a directory")
	}
	title := strings.TrimSpace(track.Title)
	if title == "" {
		base := filepath.Base(trackPath)
		title = strings.TrimSuffix(base, filepath.Ext(base))
	}
	writeCtx, cancel := context.WithTimeout(ctx, 60*time.Second)
	size, coverEmbedded, err := s.embedFileMetadata(
		writeCtx, trackPath,
		mediafile.Metadata{
			Title:  title,
			Artist: strings.TrimSpace(track.Artist),
			Album:  strings.TrimSpace(track.Album),
		},
		embedCover, trackPath, "", "",
	)
	cancel()
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return fail("file_not_found", "Target file does not exist")
		}
		return fail("tag_write_failed", err.Error())
	}
	updateCtx, updateCancel := context.WithTimeout(context.Background(), 5*time.Second)
	_ = s.store.UpdateTrackFileSize(updateCtx, trackPath, size)
	updateCancel()
	return libraryTagWriteResult{
		Path:          trackPath,
		Status:        "embedded",
		Size:          size,
		CoverEmbedded: coverEmbedded,
	}
}
