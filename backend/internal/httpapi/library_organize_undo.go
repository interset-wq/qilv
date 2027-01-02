package httpapi

import (
	"context"
	"database/sql"
	"errors"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strings"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

type libraryOrganizeUndoResult struct {
	Path         string `json:"path"`
	RestoredPath string `json:"restoredPath,omitempty"`
	Status       string `json:"status"`
	Code         string `json:"code,omitempty"`
	Message      string `json:"message,omitempty"`
}

// undoLibraryOrganize restores the most recent pending organize batch, or a
// specific batch when batchId is supplied. Moves are undone in reverse order
// and existing files or library rows are never overwritten. Partial failures
// stay in the journal so a later retry can finish them.
func (s *Server) undoLibraryOrganize(w http.ResponseWriter, r *http.Request) {
	var request struct {
		BatchID int64 `json:"batchId"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	if request.BatchID < 0 {
		writeError(w, http.StatusBadRequest, "invalid_batch", "Batch ID must be positive")
		return
	}
	batchID := request.BatchID
	if batchID == 0 {
		batch, err := s.store.LatestUndoableOrganizeBatch(r.Context())
		if errors.Is(err, sql.ErrNoRows) {
			writeError(w, http.StatusNotFound, "no_organize_history", "No organize operation can be undone")
			return
		}
		if err != nil {
			writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
			return
		}
		batchID = batch.ID
	}
	moves, err := s.store.OrganizeBatchMoves(r.Context(), batchID)
	if errors.Is(err, sql.ErrNoRows) || (err == nil && len(moves) == 0) {
		writeError(w, http.StatusNotFound, "no_organize_history", "No organize operation can be undone")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	results := make([]libraryOrganizeUndoResult, 0, len(moves))
	restored, failed := 0, 0
	for _, move := range moves {
		result := s.undoOrganizeMove(r.Context(), batchID, move)
		if result.Status == "restored" {
			restored++
		} else {
			failed++
		}
		results = append(results, result)
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"batchId":  batchID,
		"restored": restored,
		"failed":   failed,
		"results":  results,
	})
}

func (s *Server) undoOrganizeMove(
	ctx context.Context, batchID int64, move storage.OrganizeMove,
) libraryOrganizeUndoResult {
	fail := func(code, message string) libraryOrganizeUndoResult {
		return libraryOrganizeUndoResult{Path: move.NewPath, Status: "failed", Code: code, Message: message}
	}
	newPath := move.NewPath
	oldPath := move.OldPath
	if strings.HasPrefix(strings.ToLower(newPath), "content://") ||
		strings.HasPrefix(strings.ToLower(oldPath), "content://") ||
		!isAbsPath(newPath) || !isAbsPath(oldPath) || newPath == oldPath {
		return fail("unsupported_path", "Only local filesystem moves can be undone")
	}
	info, err := os.Stat(newPath)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return fail("file_not_found", "Moved file no longer exists")
		}
		return fail("rename_failed", "Unable to read moved file")
	}
	if !info.Mode().IsRegular() {
		return fail("invalid_path", "Moved path is not a regular file")
	}
	if _, err := os.Stat(oldPath); err == nil {
		return fail("target_exists", "Original path is already occupied")
	} else if !errors.Is(err, os.ErrNotExist) {
		return fail("rename_failed", "Unable to inspect original path")
	}
	if _, lookupErr := s.store.TrackByPath(ctx, oldPath); lookupErr == nil {
		return fail("target_exists", "Original path is already present in the library")
	} else if !errors.Is(lookupErr, sql.ErrNoRows) {
		return fail("storage_error", "Unable to check original track")
	}
	if _, lookupErr := s.store.TrackByPath(ctx, newPath); errors.Is(lookupErr, sql.ErrNoRows) {
		return fail("track_not_found", "Moved track is not in the library")
	} else if lookupErr != nil {
		return fail("storage_error", "Unable to read moved track")
	}
	if err := os.MkdirAll(filepath.Dir(oldPath), 0o755); err != nil {
		return fail("rename_failed", "Unable to create original folder")
	}
	if err := os.Rename(newPath, oldPath); err != nil {
		return fail("rename_failed", "Unable to restore file path")
	}
	newLyric := strings.TrimSuffix(newPath, filepath.Ext(newPath)) + ".lrc"
	oldLyric := strings.TrimSuffix(oldPath, filepath.Ext(oldPath)) + ".lrc"
	lyricMoved := false
	if _, lyricErr := os.Stat(newLyric); lyricErr == nil {
		if _, targetErr := os.Stat(oldLyric); errors.Is(targetErr, os.ErrNotExist) {
			if os.Rename(newLyric, oldLyric) == nil {
				lyricMoved = true
			}
		}
	}
	if err := s.store.RenameTrackPath(ctx, newPath, oldPath); err != nil {
		_ = os.Rename(oldPath, newPath)
		if lyricMoved {
			_ = os.Rename(oldLyric, newLyric)
		}
		if errors.Is(err, sql.ErrNoRows) {
			return fail("track_not_found", "Moved track is not in the library")
		}
		return fail("storage_error", "Unable to restore library index")
	}
	if s.covers != nil {
		_ = s.covers.MoveLocal(newPath, oldPath)
	}
	if err := s.store.MarkOrganizeMoveUndone(ctx, batchID, move.Position); err != nil {
		log.Printf("mark organize move undone: %v", err)
	}
	return libraryOrganizeUndoResult{
		Path: newPath, RestoredPath: oldPath, Status: "restored",
	}
}
