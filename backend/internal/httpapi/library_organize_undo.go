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

type contentUndoRestore struct {
	Path         string `json:"path"`
	RestoredPath string `json:"restoredPath"`
}

type contentUndoFailure struct {
	Path    string `json:"path"`
	Code    string `json:"code"`
	Message string `json:"message"`
}

type organizeUndoMovePlan struct {
	Position        int    `json:"position"`
	Kind            string `json:"kind"`
	OldPath         string `json:"oldPath"`
	NewPath         string `json:"newPath"`
	OldRelativePath string `json:"oldRelativePath,omitempty"`
	NewRelativePath string `json:"newRelativePath,omitempty"`
}

func (s *Server) resolveOrganizeBatchID(ctx context.Context, requested int64) (int64, error) {
	batchID := requested
	if batchID == 0 {
		batch, err := s.store.LatestUndoableOrganizeBatch(ctx)
		if err != nil {
			return 0, err
		}
		batchID = batch.ID
	}
	moves, err := s.store.OrganizeBatchMoves(ctx, batchID)
	if err != nil {
		return 0, err
	}
	if len(moves) == 0 {
		return 0, sql.ErrNoRows
	}
	return batchID, nil
}

// planUndoLibraryOrganize reports pending moves for the newest undoable batch
// (or batchId) so the Android client can restore SAF documents before the
// backend re-keys their index paths. No files or database rows are changed.
func (s *Server) planUndoLibraryOrganize(w http.ResponseWriter, r *http.Request) {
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
	batchID, err := s.resolveOrganizeBatchID(r.Context(), request.BatchID)
	if errors.Is(err, sql.ErrNoRows) {
		writeError(w, http.StatusNotFound, "no_organize_history", "No organize operation can be undone")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	moves, err := s.store.OrganizeBatchMoves(r.Context(), batchID)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	items := make([]organizeUndoMovePlan, 0, len(moves))
	for _, move := range moves {
		kind := "file"
		if isContentURIPath(move.OldPath) || isContentURIPath(move.NewPath) {
			kind = "content"
		}
		items = append(items, organizeUndoMovePlan{
			Position:        move.Position,
			Kind:            kind,
			OldPath:         move.OldPath,
			NewPath:         move.NewPath,
			OldRelativePath: move.OldRelativePath,
			NewRelativePath: move.NewRelativePath,
		})
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"batchId": batchID,
		"moves":   items,
	})
}

// undoLibraryOrganize restores the most recent pending organize batch, or a
// specific batch when batchId is supplied. Moves are undone in reverse order
// and existing files or library rows are never overwritten. Filesystem moves
// are restored by the backend; Android SAF moves must have been restored by
// the client's native bridge and are supplied in contentRestores. Partial
// failures stay in the journal so a later retry can finish them.
func (s *Server) undoLibraryOrganize(w http.ResponseWriter, r *http.Request) {
	var request struct {
		BatchID         int64                `json:"batchId"`
		ContentRestores []contentUndoRestore `json:"contentRestores"`
		ContentFailures []contentUndoFailure `json:"contentFailures"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	if request.BatchID < 0 {
		writeError(w, http.StatusBadRequest, "invalid_batch", "Batch ID must be positive")
		return
	}
	batchID, err := s.resolveOrganizeBatchID(r.Context(), request.BatchID)
	if errors.Is(err, sql.ErrNoRows) {
		writeError(w, http.StatusNotFound, "no_organize_history", "No organize operation can be undone")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	moves, err := s.store.OrganizeBatchMoves(r.Context(), batchID)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	restores := make(map[string]contentUndoRestore, len(request.ContentRestores))
	for _, restore := range request.ContentRestores {
		path := strings.TrimSpace(restore.Path)
		if path == "" {
			continue
		}
		restores[path] = contentUndoRestore{
			Path:         path,
			RestoredPath: strings.TrimSpace(restore.RestoredPath),
		}
	}
	failures := make(map[string]contentUndoFailure, len(request.ContentFailures))
	for _, failure := range request.ContentFailures {
		path := strings.TrimSpace(failure.Path)
		if path == "" {
			continue
		}
		failures[path] = contentUndoFailure{
			Path:    path,
			Code:    strings.TrimSpace(failure.Code),
			Message: strings.TrimSpace(failure.Message),
		}
	}
	results := make([]libraryOrganizeUndoResult, 0, len(moves))
	restored, failed := 0, 0
	for _, move := range moves {
		var result libraryOrganizeUndoResult
		if isContentURIPath(move.NewPath) || isContentURIPath(move.OldPath) {
			result = s.undoContentOrganizeMove(
				r.Context(), batchID, move, restores, failures,
			)
		} else {
			result = s.undoOrganizeMove(r.Context(), batchID, move)
		}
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

func (s *Server) undoContentOrganizeMove(
	ctx context.Context,
	batchID int64,
	move storage.OrganizeMove,
	restores map[string]contentUndoRestore,
	failures map[string]contentUndoFailure,
) libraryOrganizeUndoResult {
	fail := func(code, message string) libraryOrganizeUndoResult {
		return libraryOrganizeUndoResult{
			Path: move.NewPath, Status: "failed", Code: code, Message: message,
		}
	}
	if failure, ok := failures[move.NewPath]; ok {
		code := failure.Code
		if code == "" {
			code = "rename_failed"
		}
		message := failure.Message
		if message == "" {
			message = "Unable to restore Android content URI"
		}
		return fail(code, message)
	}
	restore, ok := restores[move.NewPath]
	if !ok || restore.RestoredPath == "" {
		return fail("content_restore_required", "Android content URI moves must be restored on Android")
	}
	restoredPath := strings.TrimSpace(restore.RestoredPath)
	if !isContentURIPath(restoredPath) {
		return fail("unsupported_path", "Only Android content URIs can be restored here")
	}
	if _, lookupErr := s.store.TrackByPath(ctx, move.NewPath); errors.Is(lookupErr, sql.ErrNoRows) {
		return fail("track_not_found", "Moved track is not in the library")
	} else if lookupErr != nil {
		return fail("storage_error", "Unable to read moved track")
	}
	if restoredPath != move.NewPath {
		if _, lookupErr := s.store.TrackByPath(ctx, restoredPath); lookupErr == nil {
			return fail("target_exists", "Original path is already present in the library")
		} else if !errors.Is(lookupErr, sql.ErrNoRows) {
			return fail("storage_error", "Unable to check original track")
		}
		if err := s.store.RenameTrackPath(ctx, move.NewPath, restoredPath); err != nil {
			if errors.Is(err, sql.ErrNoRows) {
				return fail("track_not_found", "Moved track is not in the library")
			}
			if strings.Contains(err.Error(), "already exists") {
				return fail("target_exists", "Original path is already present in the library")
			}
			return fail("storage_error", "Unable to restore library index")
		}
		if s.covers != nil {
			_ = s.covers.MoveLocal(move.NewPath, restoredPath)
		}
	}
	if err := s.store.MarkOrganizeMoveUndone(ctx, batchID, move.Position); err != nil {
		log.Printf("mark organize move undone: %v", err)
	}
	return libraryOrganizeUndoResult{
		Path: move.NewPath, RestoredPath: restoredPath, Status: "restored",
	}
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
