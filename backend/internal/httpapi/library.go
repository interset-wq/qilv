package httpapi

import (
	"database/sql"
	"errors"
	"net/http"
	"path/filepath"
	"strconv"
	"strings"

	"github.com/interset-wq/qilv/backend/internal/storage"
)

func (s *Server) roots(w http.ResponseWriter, r *http.Request) {
	roots, err := s.store.Roots(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"roots": roots})
}

func (s *Server) removeRoot(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Path string `json:"path"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	path := strings.TrimSpace(request.Path)
	if path == "" {
		writeError(w, http.StatusBadRequest, "invalid_root", "A library folder path is required")
		return
	}
	removed, err := s.store.RemoveRoot(r.Context(), path)
	if errors.Is(err, sql.ErrNoRows) {
		writeError(w, http.StatusNotFound, "root_not_found", "Library folder is not indexed")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, "root_remove_failed", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"path":    path,
		"removed": removed,
	})
}

func (s *Server) addRoot(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Path string `json:"path"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	root, err := s.scanner.AddRoot(r.Context(), request.Path)
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid_root", err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, root)
}

func (s *Server) scan(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Path string `json:"path"`
	}
	if r.ContentLength > 0 {
		if err := decodeJSON(r, &request); err != nil {
			writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
			return
		}
	}
	var count int
	var err error
	if strings.TrimSpace(request.Path) != "" {
		count, err = s.scanner.Scan(r.Context(), request.Path)
	} else {
		count, err = s.scanner.ScanRoots(r.Context())
	}
	if err != nil {
		writeError(w, http.StatusBadRequest, "scan_failed", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]int{"indexed": count})
}

func (s *Server) importTracks(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Root   string          `json:"root"`
		Tracks []storage.Track `json:"tracks"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	count, err := s.scanner.Import(r.Context(), request.Root, request.Tracks)
	if err != nil {
		writeError(w, http.StatusBadRequest, "import_failed", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]int{"indexed": count})
}

func (s *Server) pruneTracks(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Root string   `json:"root"`
		Keep []string `json:"keep"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	root := strings.TrimSpace(request.Root)
	if root == "" || (!strings.HasPrefix(root, "content://") && !filepath.IsAbs(root)) {
		writeError(w, http.StatusBadRequest, "invalid_root", "A content URI or absolute library root is required")
		return
	}
	removed, err := s.store.PruneTracks(r.Context(), root, request.Keep)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "prune_failed", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]int64{"removed": removed})
}

func (s *Server) deleteTracks(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Paths []string `json:"paths"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	removed, err := s.store.DeleteTracks(r.Context(), request.Paths)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "delete_failed", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]int64{"removed": removed})
}

func (s *Server) tracks(w http.ResponseWriter, r *http.Request) {
	tracks, err := s.store.Tracks(r.Context(), r.URL.Query().Get("q"), 500)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"tracks": s.withCovers(tracks)})
}

func (s *Server) favorites(w http.ResponseWriter, r *http.Request) {
	tracks, err := s.store.Favorites(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"tracks": s.withCovers(tracks)})
}

func (s *Server) toggleFavorite(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Path string `json:"path"`
	}
	if err := decodeJSON(r, &request); err != nil || strings.TrimSpace(request.Path) == "" {
		writeError(w, http.StatusBadRequest, "invalid_path", "A track path is required")
		return
	}
	favorite, err := s.store.ToggleFavorite(r.Context(), request.Path)
	if errors.Is(err, sql.ErrNoRows) {
		writeError(w, http.StatusNotFound, "track_not_found", "Track is not in the library")
		return
	}
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"favorite": favorite})
}

func (s *Server) setFavorites(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Paths    []string `json:"paths"`
		Favorite bool     `json:"favorite"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	hasPath := false
	for _, path := range request.Paths {
		if strings.TrimSpace(path) != "" {
			hasPath = true
			break
		}
	}
	if !hasPath {
		writeError(w, http.StatusBadRequest, "invalid_paths", "One or more track paths are required")
		return
	}
	updated, err := s.store.SetFavorites(r.Context(), request.Paths, request.Favorite)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"updated": updated})
}

func (s *Server) playlists(w http.ResponseWriter, r *http.Request) {
	playlists, err := s.store.Playlists(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"playlists": playlists})
}

func (s *Server) corePlaylists(w http.ResponseWriter, r *http.Request) {
	if s.playlistCore == nil {
		writeError(w, http.StatusInternalServerError, "playlist_unavailable", "Playlist service is unavailable")
		return
	}
	items, err := s.playlistCore.Catalog(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"playlists": items})
}

func (s *Server) createPlaylist(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Name string `json:"name"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	playlist, err := s.store.CreatePlaylist(r.Context(), request.Name)
	if err != nil {
		writeError(w, http.StatusBadRequest, "playlist_invalid", err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, playlist)
}

func (s *Server) renamePlaylist(w http.ResponseWriter, r *http.Request) {
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil || id < 1 {
		writeError(w, http.StatusBadRequest, "invalid_playlist", "Playlist id is invalid")
		return
	}
	var request struct {
		Name string `json:"name"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	playlist, err := s.store.RenamePlaylist(r.Context(), id, request.Name)
	if errors.Is(err, sql.ErrNoRows) {
		writeError(w, http.StatusNotFound, "playlist_not_found", "Playlist does not exist")
		return
	}
	if err != nil {
		writeError(w, http.StatusBadRequest, "playlist_invalid", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, playlist)
}

func (s *Server) deletePlaylist(w http.ResponseWriter, r *http.Request) {
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil || id < 1 {
		writeError(w, http.StatusBadRequest, "invalid_playlist", "Playlist id is invalid")
		return
	}
	if err := s.store.DeletePlaylist(r.Context(), id); errors.Is(err, sql.ErrNoRows) {
		writeError(w, http.StatusNotFound, "playlist_not_found", "Playlist does not exist")
		return
	} else if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"deleted": id})
}

func (s *Server) removePlaylistTracks(w http.ResponseWriter, r *http.Request) {
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil || id < 1 {
		writeError(w, http.StatusBadRequest, "invalid_playlist", "Playlist id is invalid")
		return
	}
	var request struct {
		Paths []string `json:"paths"`
	}
	if err := decodeJSON(r, &request); err != nil || len(request.Paths) == 0 {
		writeError(w, http.StatusBadRequest, "invalid_tracks", "One or more track paths are required")
		return
	}
	removed, err := s.store.RemovePlaylistTracks(r.Context(), id, request.Paths)
	if err != nil {
		writeError(w, http.StatusBadRequest, "playlist_update_failed", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"removed": removed})
}

func (s *Server) reorderPlaylistTracks(w http.ResponseWriter, r *http.Request) {
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil || id < 1 {
		writeError(w, http.StatusBadRequest, "invalid_playlist", "Playlist id is invalid")
		return
	}
	var request struct {
		Paths []string `json:"paths"`
	}
	if err := decodeJSON(r, &request); err != nil || len(request.Paths) == 0 {
		writeError(w, http.StatusBadRequest, "invalid_tracks", "One or more track paths are required")
		return
	}
	if err := s.store.ReorderPlaylistTracks(r.Context(), id, request.Paths); err != nil {
		writeError(w, http.StatusBadRequest, "playlist_update_failed", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"reordered": len(request.Paths)})
}

func (s *Server) playlistTracks(w http.ResponseWriter, r *http.Request) {
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil || id < 1 {
		writeError(w, http.StatusBadRequest, "invalid_playlist", "Playlist id is invalid")
		return
	}
	tracks, err := s.store.PlaylistTracks(r.Context(), id)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"tracks": s.withCovers(tracks)})
}

func (s *Server) addPlaylistTracks(w http.ResponseWriter, r *http.Request) {
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil || id < 1 {
		writeError(w, http.StatusBadRequest, "invalid_playlist", "Playlist id is invalid")
		return
	}
	var request struct {
		Paths []string `json:"paths"`
	}
	if err := decodeJSON(r, &request); err != nil || len(request.Paths) == 0 {
		writeError(w, http.StatusBadRequest, "invalid_tracks", "One or more track paths are required")
		return
	}
	if err := s.store.AddPlaylistTracks(r.Context(), id, request.Paths); err != nil {
		writeError(w, http.StatusBadRequest, "playlist_update_failed", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"added": len(request.Paths)})
}

func (s *Server) duplicates(w http.ResponseWriter, r *http.Request) {
	groups, err := s.store.Duplicates(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	for i := range groups {
		groups[i] = s.withCovers(groups[i])
	}
	writeJSON(w, http.StatusOK, map[string]any{"groups": groups})
}
