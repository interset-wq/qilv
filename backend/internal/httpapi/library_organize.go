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

	"github.com/interset-wq/qilv/backend/internal/library"
	"github.com/interset-wq/qilv/backend/internal/storage"
)

const maxLibraryOrganizePaths = 500

type libraryOrganizeResult struct {
	Path    string `json:"path"`
	NewPath string `json:"newPath,omitempty"`
	Status  string `json:"status"`
	Code    string `json:"code,omitempty"`
	Message string `json:"message,omitempty"`
}

// organizeLibraryTracks renames or moves selected local audio files according
// to a metadata template and re-keys the library index, playlists, history,
// listening statistics, and cached local covers to the new paths. Existing
// files and database rows are never overwritten.
func (s *Server) organizeLibraryTracks(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Paths        []string                    `json:"paths"`
		Template     string                      `json:"template"`
		ContentMoves []contentOrganizeMoveRecord `json:"contentMoves"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	template := strings.TrimSpace(request.Template)
	if err := library.ValidateOrganizeTemplate(template); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_template", err.Error())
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
	if len(paths) == 0 && len(request.ContentMoves) == 0 {
		writeError(w, http.StatusBadRequest, "invalid_paths", "One or more track paths are required")
		return
	}
	if len(paths)+len(request.ContentMoves) > maxLibraryOrganizePaths {
		writeError(w, http.StatusBadRequest, "too_many_paths", "At most 500 tracks can be organized at once")
		return
	}
	roots, err := s.store.Roots(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	rootPaths := make([]string, 0, len(roots))
	for _, root := range roots {
		rootPaths = append(rootPaths, root.Path)
	}
	results := make([]libraryOrganizeResult, 0, len(paths))
	moves := make([]storage.OrganizeMove, 0, len(paths))
	renamed, unchanged, skipped, failed := 0, 0, 0, 0
	for _, path := range paths {
		result := s.organizeLibraryTrack(r.Context(), rootPaths, path, template)
		switch result.Status {
		case "renamed":
			renamed++
			moves = append(moves, storage.OrganizeMove{
				Position: renamed, OldPath: result.Path, NewPath: result.NewPath,
			})
		case "unchanged":
			unchanged++
		case "skipped":
			skipped++
		default:
			failed++
		}
		results = append(results, result)
	}
	seenContent := make(map[string]struct{}, len(request.ContentMoves))
	for _, contentMove := range request.ContentMoves {
		oldPath := strings.TrimSpace(contentMove.OldPath)
		if oldPath == "" {
			continue
		}
		if _, exists := seenContent[oldPath]; exists {
			continue
		}
		seenContent[oldPath] = struct{}{}
		result := s.commitContentOrganizeMove(r.Context(), contentMove)
		switch result.Status {
		case "renamed":
			renamed++
			moves = append(moves, storage.OrganizeMove{
				Position:        renamed,
				OldPath:         result.Path,
				NewPath:         result.NewPath,
				OldRelativePath: strings.TrimSpace(contentMove.OldRelativePath),
				NewRelativePath: strings.TrimSpace(contentMove.NewRelativePath),
			})
		case "unchanged":
			unchanged++
		case "skipped":
			skipped++
		default:
			failed++
		}
		results = append(results, result)
	}
	var batchID int64
	if len(moves) > 0 {
		created, err := s.store.CreateOrganizeBatch(r.Context(), template, moves)
		if err != nil {
			log.Printf("record organize batch: %v", err)
		} else {
			batchID = created
		}
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"renamed":   renamed,
		"unchanged": unchanged,
		"skipped":   skipped,
		"failed":    failed,
		"batchId":   batchID,
		"results":   results,
	})
}

func (s *Server) organizeLibraryTrack(
	ctx context.Context, roots []string, path, template string,
) libraryOrganizeResult {
	skip := func(code, message string) libraryOrganizeResult {
		return libraryOrganizeResult{Path: path, Status: "skipped", Code: code, Message: message}
	}
	fail := func(code, message string) libraryOrganizeResult {
		return libraryOrganizeResult{Path: path, Status: "failed", Code: code, Message: message}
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
		return skip("unsupported_path", "Only local filesystem paths can be organized")
	}
	info, err := os.Stat(trackPath)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return fail("file_not_found", "Target file does not exist")
		}
		return fail("rename_failed", "Unable to read target file")
	}
	if !info.Mode().IsRegular() {
		return fail("invalid_path", "Target path is not a regular file")
	}
	ext := strings.TrimPrefix(strings.ToLower(filepath.Ext(trackPath)), ".")
	if ext == "" {
		return fail("invalid_path", "Target file has no extension")
	}
	stem := strings.TrimSuffix(filepath.Base(trackPath), filepath.Ext(trackPath))
	relative, err := library.RenderOrganizeRelativePath(
		template, track.Title, track.Artist, track.Album, stem, ext,
	)
	if err != nil {
		return fail("invalid_template", err.Error())
	}
	base := filepath.Dir(trackPath)
	if strings.Contains(relative, "/") {
		if root := library.MatchLibraryRoot(roots, trackPath); root != "" {
			base = root
		}
	}
	cleanBase := filepath.Clean(base)
	destination := filepath.Clean(filepath.Join(cleanBase, filepath.FromSlash(relative)))
	if rel, relErr := filepath.Rel(cleanBase, destination); relErr != nil || rel == ".." ||
		strings.HasPrefix(rel, ".."+string(filepath.Separator)) || filepath.IsAbs(rel) {
		return fail("invalid_template", "Organize destination escapes the base folder")
	}
	if destination == trackPath {
		return libraryOrganizeResult{Path: trackPath, NewPath: destination, Status: "unchanged"}
	}
	if targetInfo, statErr := os.Stat(destination); statErr == nil {
		if !os.SameFile(info, targetInfo) {
			return fail("target_exists", "Target file already exists")
		}
	} else if !errors.Is(statErr, os.ErrNotExist) {
		return fail("rename_failed", "Unable to inspect target path")
	}
	if existing, lookupErr := s.store.TrackByPath(ctx, destination); lookupErr == nil && existing.Path != trackPath {
		return fail("target_exists", "Target track already exists in the library")
	} else if lookupErr != nil && !errors.Is(lookupErr, sql.ErrNoRows) {
		return fail("storage_error", "Unable to check target track")
	}
	if err := os.MkdirAll(filepath.Dir(destination), 0o755); err != nil {
		return fail("rename_failed", "Unable to create destination folder")
	}
	if err := os.Rename(trackPath, destination); err != nil {
		return fail("rename_failed", "Unable to rename or move file")
	}
	oldLyric := strings.TrimSuffix(trackPath, filepath.Ext(trackPath)) + ".lrc"
	newLyric := strings.TrimSuffix(destination, filepath.Ext(destination)) + ".lrc"
	lyricMoved := false
	if _, lyricErr := os.Stat(oldLyric); lyricErr == nil {
		if _, targetErr := os.Stat(newLyric); errors.Is(targetErr, os.ErrNotExist) {
			if os.Rename(oldLyric, newLyric) == nil {
				lyricMoved = true
			}
		}
	}
	if err := s.store.RenameTrackPath(ctx, trackPath, destination); err != nil {
		_ = os.Rename(destination, trackPath)
		if lyricMoved {
			_ = os.Rename(newLyric, oldLyric)
		}
		if errors.Is(err, sql.ErrNoRows) {
			return fail("track_not_found", "Track is not in the library")
		}
		return fail("storage_error", "Unable to update library index")
	}
	if s.covers != nil {
		_ = s.covers.MoveLocal(trackPath, destination)
	}
	return libraryOrganizeResult{Path: trackPath, NewPath: destination, Status: "renamed"}
}
