package httpapi

import (
	"database/sql"
	"errors"
	"fmt"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strconv"
	"strings"

	"github.com/dhowden/tag"
	"github.com/interset-wq/qilv/backend/internal/storage"
)

func (s *Server) updateTrackMetadata(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Path        string `json:"path"`
		Title       string `json:"title"`
		Artist      string `json:"artist"`
		Album       string `json:"album"`
		CoverURL    string `json:"coverUrl"`
		CoverSource string `json:"coverSource"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	var coverData []byte
	if strings.TrimSpace(request.CoverURL) != "" {
		if s.covers == nil {
			writeError(w, http.StatusServiceUnavailable, "covers_unavailable", "Cover store is not available")
			return
		}
		result, err := s.covers.Fetch(r.Context(), request.CoverURL, request.CoverSource)
		if err != nil {
			writeCoverError(w, err)
			return
		}
		coverData = result.Data
	}
	track, err := s.store.UpdateTrackMetadata(r.Context(), request.Path, request.Title, request.Artist, request.Album)
	if errors.Is(err, sql.ErrNoRows) {
		writeError(w, http.StatusNotFound, "track_not_found", "Track is not in the library")
		return
	}
	if err != nil {
		writeError(w, http.StatusBadRequest, "metadata_invalid", err.Error())
		return
	}
	if len(coverData) > 0 && s.covers != nil {
		if err := s.covers.SaveLocal(track.Path, coverData); err != nil {
			writeError(w, http.StatusInternalServerError, "cover_save_failed", "Unable to store track cover: "+err.Error())
			return
		}
	}
	if s.covers != nil && s.covers.HasLocal(track.Path) {
		track.Cover = versionedTrackCoverURL(track.Path, track.UpdatedAt)
	}
	writeJSON(w, http.StatusOK, track)
}

func (s *Server) trackLyrics(w http.ResponseWriter, r *http.Request) {
	path := strings.TrimSpace(r.URL.Query().Get("path"))
	if path == "" {
		writeError(w, http.StatusBadRequest, "invalid_path", "A track path is required")
		return
	}
	if strings.HasPrefix(path, "content://") || !filepath.IsAbs(path) {
		writeJSON(w, http.StatusOK, map[string]any{"lyrics": "", "found": false})
		return
	}
	sidecar := strings.TrimSuffix(path, filepath.Ext(path)) + ".lrc"
	if info, err := os.Stat(sidecar); err == nil && !info.IsDir() && info.Size() <= 512*1024 {
		if content, err := os.ReadFile(sidecar); err == nil {
			writeJSON(w, http.StatusOK, map[string]any{
				"lyrics": string(content),
				"found":  true,
				"source": "sidecar",
			})
			return
		}
	}
	if file, err := os.Open(path); err == nil {
		defer file.Close()
		if metadata, err := tag.ReadFrom(file); err == nil {
			lyrics := strings.TrimSpace(metadata.Lyrics())
			if lyrics != "" && len(lyrics) <= 512*1024 {
				writeJSON(w, http.StatusOK, map[string]any{
					"lyrics": lyrics,
					"found":  true,
					"source": "embedded",
				})
				return
			}
		}
	}
	writeJSON(w, http.StatusOK, map[string]any{"lyrics": "", "found": false})
}

func (s *Server) exportBackup(w http.ResponseWriter, r *http.Request) {
	backup, err := s.store.ExportBackup(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "backup_failed", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, backup)
}

func (s *Server) importBackup(w http.ResponseWriter, r *http.Request) {
	var backup storage.Backup
	if err := decodeJSON(r, &backup); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	summary, err := s.store.ImportBackup(r.Context(), backup)
	if err != nil {
		writeError(w, http.StatusBadRequest, "backup_invalid", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, summary)
}

func (s *Server) exportPlaylist(w http.ResponseWriter, r *http.Request) {
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil || id < 1 {
		writeError(w, http.StatusBadRequest, "invalid_playlist", "Playlist id is invalid")
		return
	}
	format := strings.ToLower(strings.TrimSpace(r.URL.Query().Get("format")))
	if format == "" {
		format = "m3u"
	}
	if format != "m3u" && format != "m3u8" {
		writeError(w, http.StatusBadRequest, "invalid_format", "Only m3u and m3u8 exports are supported")
		return
	}
	playlists, err := s.store.Playlists(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	found := false
	for _, playlist := range playlists {
		if playlist.ID == id {
			found = true
			break
		}
	}
	if !found {
		writeError(w, http.StatusNotFound, "playlist_not_found", "Playlist does not exist")
		return
	}
	tracks, err := s.store.PlaylistTracks(r.Context(), id)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	var builder strings.Builder
	builder.WriteString("#EXTM3U\n")
	for _, track := range tracks {
		label := track.Title
		if track.Artist != "" {
			label = track.Artist + " - " + track.Title
		}
		fmt.Fprintf(&builder, "#EXTINF:%d,%s\n%s\n", track.Duration,
			singleLine(label), singleLine(track.Path))
	}
	w.Header().Set("Content-Type", "audio/x-mpegurl; charset=utf-8")
	w.Header().Set("Content-Disposition", fmt.Sprintf("attachment; filename=\"qilv-playlist-%d.%s\"", id, format))
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write([]byte(builder.String()))
}

func (s *Server) importPlaylistM3U(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Name     string `json:"name"`
		Content  string `json:"content"`
		BasePath string `json:"basePath"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	paths := parseM3UPaths(request.Content)
	basePath := strings.TrimSpace(request.BasePath)
	if strings.HasPrefix(basePath, "content://") {
		basePath = ""
	}
	if basePath != "" {
		resolved := make([]string, 0, len(paths))
		for _, path := range paths {
			path = strings.TrimSpace(path)
			if path == "" {
				continue
			}
			if strings.HasPrefix(path, "content://") || isAbsPath(path) {
				resolved = append(resolved, path)
				continue
			}
			resolved = append(resolved, filepath.Clean(filepath.Join(basePath, path)))
		}
		paths = resolved
	}
	name := strings.TrimSpace(request.Name)
	if name == "" {
		name = "Imported Playlist"
	}
	if len([]rune(name)) > 60 {
		writeError(w, http.StatusBadRequest, "playlist_name_invalid", "Playlist name must be at most 60 characters")
		return
	}
	playlist, err := s.store.CreatePlaylist(r.Context(), name)
	if err != nil {
		writeError(w, http.StatusBadRequest, "playlist_create_failed", err.Error())
		return
	}
	existing, err := s.store.ExistingTrackPaths(r.Context(), paths)
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	if len(existing) > 0 {
		if err := s.store.AddPlaylistTracks(r.Context(), playlist.ID, existing); err != nil {
			writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
			return
		}
	}
	missing := make([]string, 0)
	existingSet := make(map[string]struct{}, len(existing))
	for _, path := range existing {
		existingSet[path] = struct{}{}
	}
	seenMissing := make(map[string]struct{})
	for _, path := range paths {
		path = strings.TrimSpace(path)
		if path == "" {
			continue
		}
		if _, ok := existingSet[path]; ok {
			continue
		}
		if _, ok := seenMissing[path]; ok {
			continue
		}
		seenMissing[path] = struct{}{}
		if len(missing) < 20 {
			missing = append(missing, path)
		}
	}
	playlist.TrackCount = len(existing)
	writeJSON(w, http.StatusOK, map[string]any{
		"playlist": playlist,
		"imported": len(existing),
		"skipped":  len(seenMissing),
		"missing":  missing,
	})
}

func isAbsPath(path string) bool {
	if filepath.IsAbs(path) {
		return true
	}
	if len(path) >= 3 && path[1] == ':' && (path[2] == '\\' || path[2] == '/') {
		c := path[0]
		return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
	}
	return false
}

func parseM3UPaths(content string) []string {
	lines := strings.Split(strings.ReplaceAll(content, "\r\n", "\n"), "\n")
	paths := make([]string, 0, len(lines))
	for _, line := range lines {
		line = strings.TrimSpace(strings.TrimPrefix(line, "\ufeff"))
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		if strings.HasPrefix(strings.ToLower(line), "file://") {
			if parsed, err := url.Parse(line); err == nil && parsed.Path != "" {
				path := parsed.Path
				if unescaped, err := url.PathUnescape(parsed.Path); err == nil {
					path = unescaped
				}
				if len(path) >= 3 && path[0] == '/' && path[2] == ':' {
					path = path[1:]
				}
				line = path
			}
		}
		paths = append(paths, line)
	}
	return paths
}

func singleLine(value string) string {
	return strings.NewReplacer("\r", " ", "\n", " ").Replace(value)
}
