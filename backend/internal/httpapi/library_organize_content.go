package httpapi

import (
	"context"
	"database/sql"
	"errors"
	"net/http"
	"net/url"
	"strings"

	"github.com/interset-wq/qilv/backend/internal/library"
)

type contentOrganizeMoveRecord struct {
	OldPath         string `json:"oldPath"`
	NewPath         string `json:"newPath"`
	OldRelativePath string `json:"oldRelativePath"`
	NewRelativePath string `json:"newRelativePath"`
}

type contentOrganizePlanItem struct {
	Path         string `json:"path"`
	Status       string `json:"status"`
	Code         string `json:"code,omitempty"`
	Message      string `json:"message,omitempty"`
	Base         string `json:"base,omitempty"`
	RelativePath string `json:"relativePath,omitempty"`
}

// isContentURIPath reports whether path is an Android content URI.
func isContentURIPath(path string) bool {
	return strings.HasPrefix(strings.ToLower(strings.TrimSpace(path)), "content://")
}

// safContentFilename extracts the display file name from an Android SAF tree
// document URI. MediaStore and other non-tree content URIs return false.
func safContentFilename(rawPath string) (string, bool) {
	rawPath = strings.TrimSpace(rawPath)
	if !isContentURIPath(rawPath) {
		return "", false
	}
	parsed, err := url.Parse(rawPath)
	if err != nil || parsed.Host == "" {
		return "", false
	}
	segments := strings.Split(strings.Trim(parsed.EscapedPath(), "/"), "/")
	if len(segments) < 4 || segments[0] != "tree" || segments[2] != "document" {
		return "", false
	}
	if segments[1] == "" || segments[3] == "" {
		return "", false
	}
	decoded, err := url.PathUnescape(segments[3])
	if err != nil {
		decoded = segments[3]
	}
	if index := strings.LastIndexAny(decoded, `/\`); index >= 0 {
		decoded = decoded[index+1:]
	}
	if strings.TrimSpace(decoded) == "" {
		return "", false
	}
	return decoded, true
}

func isSAFContentPath(path string) bool {
	_, ok := safContentFilename(path)
	return ok
}

const maxContentOrganizeRelativeLength = 1024

// planContentOrganize validates SAF tracks and computes their target relative
// paths without touching any files. The Android client uses the plan with the
// system DocumentsContract API before committing the actual moves.
func (s *Server) planContentOrganize(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Paths    []string `json:"paths"`
		Template string   `json:"template"`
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
	if len(paths) == 0 {
		writeError(w, http.StatusBadRequest, "invalid_paths", "One or more track paths are required")
		return
	}
	if len(paths) > maxLibraryOrganizePaths {
		writeError(w, http.StatusBadRequest, "too_many_paths", "At most 500 tracks can be organized at once")
		return
	}
	items := make([]contentOrganizePlanItem, 0, len(paths))
	for _, path := range paths {
		items = append(items, s.planContentOrganizeTrack(r.Context(), path, template))
	}
	writeJSON(w, http.StatusOK, map[string]any{"items": items})
}

func (s *Server) planContentOrganizeTrack(
	ctx context.Context, path, template string,
) contentOrganizePlanItem {
	item := contentOrganizePlanItem{Path: path}
	skip := func(code, message string) contentOrganizePlanItem {
		item.Status = "skipped"
		item.Code = code
		item.Message = message
		return item
	}
	fail := func(code, message string) contentOrganizePlanItem {
		item.Status = "failed"
		item.Code = code
		item.Message = message
		return item
	}
	track, err := s.store.TrackByPath(ctx, path)
	if errors.Is(err, sql.ErrNoRows) {
		return skip("track_not_found", "Track is not in the library")
	}
	if err != nil {
		return fail("storage_error", "Unable to read track metadata")
	}
	filename, ok := safContentFilename(track.Path)
	if !ok {
		return skip("unsupported_path", "Only Android SAF folder documents can be organized")
	}
	ext := strings.TrimPrefix(strings.ToLower(strings.TrimSpace(track.Format)), ".")
	stem := filename
	if dot := strings.LastIndex(filename, "."); dot > 0 {
		stem = filename[:dot]
		if ext == "" {
			ext = strings.ToLower(strings.TrimPrefix(filename[dot:], "."))
		}
	}
	if strings.TrimSpace(ext) == "" {
		return fail("invalid_path", "Target file has no extension")
	}
	if strings.TrimSpace(stem) == "" {
		stem = strings.TrimSpace(track.Title)
	}
	if strings.TrimSpace(stem) == "" {
		stem = "track"
	}
	relative, err := library.RenderOrganizeRelativePath(
		template, track.Title, track.Artist, track.Album, stem, ext,
	)
	if err != nil {
		return fail("invalid_template", err.Error())
	}
	if len(relative) > maxContentOrganizeRelativeLength {
		return fail("invalid_template", "Organize destination path is too long")
	}
	item.Status = "ready"
	item.Base = "parent"
	if strings.Contains(relative, "/") {
		item.Base = "root"
	}
	item.RelativePath = relative
	return item
}

// commitContentOrganizeMove re-keys a SAF track after the Android client moved
// the document through DocumentsContract. Existing tracks are never overwritten.
func (s *Server) commitContentOrganizeMove(
	ctx context.Context, move contentOrganizeMoveRecord,
) libraryOrganizeResult {
	oldPath := strings.TrimSpace(move.OldPath)
	newPath := strings.TrimSpace(move.NewPath)
	fail := func(code, message string) libraryOrganizeResult {
		return libraryOrganizeResult{
			Path: oldPath, NewPath: newPath, Status: "failed",
			Code: code, Message: message,
		}
	}
	if oldPath == "" || newPath == "" || !isSAFContentPath(oldPath) || !isSAFContentPath(newPath) {
		return fail("unsupported_path", "Only Android SAF folder documents can be organized")
	}
	if oldPath == newPath {
		return libraryOrganizeResult{
			Path: oldPath, NewPath: newPath, Status: "unchanged",
		}
	}
	if len(strings.TrimSpace(move.OldRelativePath)) > 4096 ||
		len(strings.TrimSpace(move.NewRelativePath)) > 4096 {
		return fail("invalid_path", "Organize relative path is too long")
	}
	if _, err := s.store.TrackByPath(ctx, oldPath); errors.Is(err, sql.ErrNoRows) {
		return fail("track_not_found", "Track is not in the library")
	} else if err != nil {
		return fail("storage_error", "Unable to read track metadata")
	}
	if existing, err := s.store.TrackByPath(ctx, newPath); err == nil && existing.Path != oldPath {
		return fail("target_exists", "Target track already exists in the library")
	} else if err != nil && !errors.Is(err, sql.ErrNoRows) {
		return fail("storage_error", "Unable to check target track")
	}
	if err := s.store.RenameTrackPath(ctx, oldPath, newPath); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return fail("track_not_found", "Track is not in the library")
		}
		if strings.Contains(err.Error(), "already exists") {
			return fail("target_exists", "Target track already exists in the library")
		}
		return fail("storage_error", "Unable to update library index")
	}
	if s.covers != nil {
		_ = s.covers.MoveLocal(oldPath, newPath)
	}
	return libraryOrganizeResult{
		Path: oldPath, NewPath: newPath, Status: "renamed",
	}
}
