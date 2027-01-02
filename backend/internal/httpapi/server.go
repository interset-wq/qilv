package httpapi

import (
	"context"
	"crypto/subtle"
	"encoding/json"
	"errors"
	"io"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/interset-wq/qilv/backend/internal/assistant"
	"github.com/interset-wq/qilv/backend/internal/covers"
	"github.com/interset-wq/qilv/backend/internal/downloads"
	"github.com/interset-wq/qilv/backend/internal/library"
	"github.com/interset-wq/qilv/backend/internal/mediafile"
	"github.com/interset-wq/qilv/backend/internal/playlist"
	"github.com/interset-wq/qilv/backend/internal/sources"
	"github.com/interset-wq/qilv/backend/internal/storage"
	"github.com/interset-wq/qilv/backend/internal/version"
)

type Server struct {
	store        *storage.Store
	scanner      *library.Scanner
	sources      *sources.Service
	assistant    *assistant.Service
	downloads    *downloads.Manager
	downloadsErr error
	covers       *covers.Service
	playlistCore *playlist.Service
	token        string
}

func NewServer(store *storage.Store, token string) *Server {
	return NewServerWithServices(store, token, library.NewScanner(store),
		sources.NewService(), assistant.NewService(store))
}

func NewServerWithDownloadDir(store *storage.Store, token, downloadDir string) *Server {
	return NewServerWithServicesAndDownloadDir(
		store, token, library.NewScanner(store), sources.NewService(),
		assistant.NewService(store), downloadDir,
	)
}

func NewServerWithServices(
	store *storage.Store,
	token string,
	scanner *library.Scanner,
	sourceService *sources.Service,
	assistantService *assistant.Service,
) *Server {
	return NewServerWithServicesAndDownloadDir(
		store, token, scanner, sourceService, assistantService, "",
	)
}

func NewServerWithServicesAndDownloadDir(
	store *storage.Store,
	token string,
	scanner *library.Scanner,
	sourceService *sources.Service,
	assistantService *assistant.Service,
	downloadDir string,
) *Server {
	coverService := covers.New(store.DataDir())
	downloadsDir := strings.TrimSpace(downloadDir)
	if downloadsDir == "" {
		downloadsDir = filepath.Join(store.DataDir(), "downloads")
	}
	downloadManager, downloadErr := downloads.NewManager(downloadsDir)
	if downloadManager != nil && downloadErr == nil {
		downloadManager.SetOnComplete(func(job downloads.Job) {
			if job.FilePath == "" {
				return
			}
			ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
			defer cancel()
			format := strings.TrimPrefix(strings.ToLower(strings.TrimSpace(job.Format)), ".")
			title := strings.TrimSpace(job.Name)
			if title == "" {
				base := filepath.Base(job.FilePath)
				title = strings.TrimSuffix(base, filepath.Ext(base))
			}
			updated := job
			needsConversion := job.TargetFormat != "" && job.TargetFormat != format
			if !needsConversion && mediafile.SupportedFormat(format) {
				var cover *mediafile.Cover
				if job.EmbedCover && strings.TrimSpace(job.CoverURL) != "" {
					if result, err := coverService.Fetch(ctx, job.CoverURL, job.Source); err == nil {
						if compressed, err := mediafile.CompressCover(result.Data); err == nil {
							cover = &compressed
						}
					}
				}
				if err := mediafile.Embed(job.FilePath, mediafile.Metadata{
					Title: title, Artist: job.Artist, Album: job.Album,
				}, cover); err == nil {
					if info, statErr := os.Stat(job.FilePath); statErr == nil {
						checksum, _ := fileSHA256(job.FilePath)
						if next, updateErr := downloadManager.UpdateCompletedStats(
							job.ID, info.Size(), checksum, true,
						); updateErr == nil {
							updated = next
						}
					}
				}
			} else if !needsConversion {
				_, _ = downloadManager.UpdateCompletedStats(job.ID, 0, "", true)
			}
			_ = store.UpsertTrack(ctx, storage.Track{
				Path: updated.FilePath, Title: title, Artist: updated.Artist,
				Album: updated.Album, Format: format, Size: updated.Total,
			})
		})
	}
	if assistantService != nil && sourceService != nil {
		assistantService.SetSourceService(sourceService)
	}
	return &Server{
		store: store, scanner: scanner, sources: sourceService,
		assistant: assistantService, downloads: downloadManager,
		downloadsErr: downloadErr, covers: coverService,
		playlistCore: playlist.NewService(store),
		token:        token,
	}
}

func (s *Server) Handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /api/v1/health", s.health)
	mux.HandleFunc("GET /api/v1/library/summary", s.summary)
	mux.HandleFunc("GET /api/v1/library/roots", s.roots)
	mux.HandleFunc("POST /api/v1/library/roots", s.addRoot)
	mux.HandleFunc("POST /api/v1/library/roots/remove", s.removeRoot)
	mux.HandleFunc("POST /api/v1/library/scan", s.scan)
	mux.HandleFunc("POST /api/v1/library/import", s.importTracks)
	mux.HandleFunc("POST /api/v1/library/prune", s.pruneTracks)
	mux.HandleFunc("POST /api/v1/library/tracks/delete", s.deleteTracks)
	mux.HandleFunc("GET /api/v1/tracks", s.tracks)
	mux.HandleFunc("POST /api/v1/tracks/metadata", s.updateTrackMetadata)
	mux.HandleFunc("POST /api/v1/library/tracks/metadata/batch", s.updateLibraryTrackMetadataBatch)
	mux.HandleFunc("POST /api/v1/library/tracks/embed-tags", s.embedLibraryTrackTags)
	mux.HandleFunc("POST /api/v1/library/tracks/size", s.updateTrackSize)
	mux.HandleFunc("POST /api/v1/library/tracks/organize", s.organizeLibraryTracks)
	mux.HandleFunc("POST /api/v1/library/tracks/organize/content/plan", s.planContentOrganize)
	mux.HandleFunc("POST /api/v1/library/tracks/organize/undo/plan", s.planUndoLibraryOrganize)
	mux.HandleFunc("POST /api/v1/library/tracks/organize/undo", s.undoLibraryOrganize)
	mux.HandleFunc("GET /api/v1/tracks/lyrics", s.trackLyrics)
	mux.HandleFunc("POST /api/v1/tracks/lyrics", s.saveTrackLyrics)
	mux.HandleFunc("GET /api/v1/tracks/cover", s.trackCover)
	mux.HandleFunc("POST /api/v1/tracks/cover", s.saveTrackCover)
	mux.HandleFunc("GET /api/v1/covers", s.coverProxy)
	mux.HandleFunc("GET /api/v1/favorites", s.favorites)
	mux.HandleFunc("POST /api/v1/favorites/toggle", s.toggleFavorite)
	mux.HandleFunc("POST /api/v1/favorites/batch", s.setFavorites)
	mux.HandleFunc("GET /api/v1/history", s.history)
	mux.HandleFunc("POST /api/v1/history", s.recordPlay)
	mux.HandleFunc("DELETE /api/v1/history", s.clearHistory)
	mux.HandleFunc("GET /api/v1/stats", s.statsOverview)
	mux.HandleFunc("POST /api/v1/stats/plays", s.recordPlaySession)
	mux.HandleFunc("GET /api/v1/stats/track", s.trackStats)
	mux.HandleFunc("GET /api/v1/playlists", s.playlists)
	mux.HandleFunc("GET /api/v1/playlists/core", s.corePlaylists)
	mux.HandleFunc("POST /api/v1/playlists", s.createPlaylist)
	mux.HandleFunc("PATCH /api/v1/playlists/{id}", s.renamePlaylist)
	mux.HandleFunc("DELETE /api/v1/playlists/{id}", s.deletePlaylist)
	mux.HandleFunc("GET /api/v1/playlists/{id}/tracks", s.playlistTracks)
	mux.HandleFunc("POST /api/v1/playlists/{id}/tracks", s.addPlaylistTracks)
	mux.HandleFunc("POST /api/v1/playlists/{id}/tracks/remove", s.removePlaylistTracks)
	mux.HandleFunc("POST /api/v1/playlists/{id}/tracks/reorder", s.reorderPlaylistTracks)
	mux.HandleFunc("GET /api/v1/playlists/{id}/export", s.exportPlaylist)
	mux.HandleFunc("POST /api/v1/playlists/import-m3u", s.importPlaylistM3U)
	mux.HandleFunc("GET /api/v1/toolbox/library-gaps", s.libraryGaps)
	mux.HandleFunc("GET /api/v1/toolbox/duplicates", s.duplicates)
	mux.HandleFunc("GET /api/v1/toolbox/duplicates/ignored", s.ignoredDuplicates)
	mux.HandleFunc("POST /api/v1/toolbox/duplicates/ignore", s.ignoreDuplicates)
	mux.HandleFunc("POST /api/v1/toolbox/duplicates/unignore", s.unignoreDuplicates)
	mux.HandleFunc("GET /api/v1/backup", s.exportBackup)
	mux.HandleFunc("POST /api/v1/backup", s.importBackup)
	mux.HandleFunc("GET /api/v1/sources", s.sourceList)
	mux.HandleFunc("POST /api/v1/sources/online", s.setOnline)
	mux.HandleFunc("POST /api/v1/sources/qualities", s.sourceQualities)
	mux.HandleFunc("POST /api/v1/sources/stream", s.sourceStream)
	mux.HandleFunc("POST /api/v1/sources/lyrics", s.sourceLyrics)
	mux.HandleFunc("POST /api/v1/sources/toplists", s.sourceTopLists)
	mux.HandleFunc("POST /api/v1/sources/hot-songs", s.sourceHotSongs)
	mux.HandleFunc("POST /api/v1/sources/toplist-songs", s.sourceTopListSongs)
	mux.HandleFunc("POST /api/v1/sources/playlist-songs", s.sourcePlaylistSongs)
	mux.HandleFunc("POST /api/v1/sources/album-songs", s.sourceAlbumSongs)
	mux.HandleFunc("POST /api/v1/sources/parse-link", s.sourceParseLink)
	mux.HandleFunc("POST /api/v1/sources/detect-link", s.sourceDetectLink)
	mux.HandleFunc("POST /api/v1/sources/playlist-categories", s.sourcePlaylistCategories)
	mux.HandleFunc("POST /api/v1/sources/category-playlists", s.sourceCategoryPlaylists)
	mux.HandleFunc("POST /api/v1/sources/recommended-playlists", s.sourceRecommendedPlaylists)
	mux.HandleFunc("POST /api/v1/sources/qr-login/create", s.sourceQRLoginCreate)
	mux.HandleFunc("POST /api/v1/sources/qr-login/check", s.sourceQRLoginCheck)
	mux.HandleFunc("POST /api/v1/sources/account-status", s.sourceAccountStatus)
	mux.HandleFunc("POST /api/v1/sources/user-playlists", s.sourceUserPlaylists)
	mux.HandleFunc("POST /api/v1/search", s.search)
	mux.HandleFunc("POST /api/v1/search/albums", s.searchAlbums)
	mux.HandleFunc("POST /api/v1/search/playlists", s.searchPlaylists)
	mux.HandleFunc("GET /api/v1/downloads", s.listDownloads)
	mux.HandleFunc("POST /api/v1/downloads/{id}/finalize", s.finalizeDownload)
	mux.HandleFunc("POST /api/v1/downloads/{id}/replace", s.replaceConvertedDownload)
	mux.HandleFunc("POST /api/v1/downloads/{id}/publish", s.publishDownload)
	mux.HandleFunc("POST /api/v1/files/embed-metadata", s.embedLocalFileMetadata)
	mux.HandleFunc("POST /api/v1/downloads", s.createDownload)
	mux.HandleFunc("GET /api/v1/downloads/{id}", s.getDownload)
	mux.HandleFunc("GET /api/v1/downloads/{id}/file", s.downloadFile)
	mux.HandleFunc("POST /api/v1/downloads/{id}/pause", s.pauseDownload)
	mux.HandleFunc("POST /api/v1/downloads/{id}/resume", s.resumeDownload)
	mux.HandleFunc("DELETE /api/v1/downloads/{id}", s.deleteDownload)
	mux.HandleFunc("POST /api/v1/assistant/chat", s.chat)
	mux.HandleFunc("POST /api/v1/assistant/test", s.assistantTest)
	mux.HandleFunc("POST /api/v1/assistant/confirm", s.assistantConfirm)
	mux.HandleFunc("POST /api/v1/assistant/chat/stream", s.chatStream)
	mux.HandleFunc("GET /api/v1/assistant/audit", s.assistantAudit)
	mux.HandleFunc("POST /api/v1/assistant/audit/clear", s.assistantAuditClear)
	return s.securityHeaders(s.authenticate(mux))
}

func (s *Server) authenticate(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method == http.MethodOptions {
			next.ServeHTTP(w, r)
			return
		}
		if s.token != "" && subtle.ConstantTimeCompare(
			[]byte(r.Header.Get("X-Qilv-Token")), []byte(s.token)) != 1 {
			writeError(w, http.StatusUnauthorized, "unauthorized", "Invalid local API token")
			return
		}
		next.ServeHTTP(w, r)
	})
}

func (s *Server) securityHeaders(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("Cache-Control", "no-store")
		next.ServeHTTP(w, r)
	})
}

func (s *Server) health(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, http.StatusOK, map[string]any{
		"status": "ok", "name": "qilv-core", "version": version.Version,
		"time": time.Now().UTC(),
	})
}

func (s *Server) summary(w http.ResponseWriter, r *http.Request) {
	summary, err := s.store.Summary(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, summary)
}

func (s *Server) logRequest(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		log.Printf("%s %s", r.Method, r.URL.Path)
		next.ServeHTTP(w, r)
	})
}

func decodeJSON(r *http.Request, target any) error {
	decoder := json.NewDecoder(http.MaxBytesReader(nil, r.Body, 4<<20))
	decoder.DisallowUnknownFields()
	if err := decoder.Decode(target); err != nil {
		return err
	}
	if err := decoder.Decode(new(any)); !errors.Is(err, io.EOF) {
		if err == nil {
			return errors.New("request must contain one JSON value")
		}
		return err
	}
	return nil
}

func writeJSON(w http.ResponseWriter, status int, value any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	if err := json.NewEncoder(w).Encode(value); err != nil {
		log.Printf("write JSON response: %v", err)
	}
}

func writeError(w http.ResponseWriter, status int, code, message string) {
	writeJSON(w, status, map[string]any{
		"error": map[string]string{"code": code, "message": message},
	})
}
