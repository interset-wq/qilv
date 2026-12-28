package httpapi

import (
	"crypto/subtle"
	"encoding/json"
	"errors"
	"io"
	"log"
	"net/http"
	"time"

	"github.com/interset-wq/qilv/backend/internal/assistant"
	"github.com/interset-wq/qilv/backend/internal/library"
	"github.com/interset-wq/qilv/backend/internal/sources"
	"github.com/interset-wq/qilv/backend/internal/storage"
	"github.com/interset-wq/qilv/backend/internal/version"
)

type Server struct {
	store     *storage.Store
	scanner   *library.Scanner
	sources   *sources.Service
	assistant *assistant.Service
	token     string
}

func NewServer(store *storage.Store, token string) *Server {
	return &Server{
		store: store, scanner: library.NewScanner(store), sources: sources.NewService(),
		assistant: assistant.NewService(store), token: token,
	}
}

func NewServerWithServices(
	store *storage.Store,
	token string,
	scanner *library.Scanner,
	sourceService *sources.Service,
	assistantService *assistant.Service,
) *Server {
	return &Server{
		store: store, scanner: scanner, sources: sourceService,
		assistant: assistantService, token: token,
	}
}

func (s *Server) Handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /api/v1/health", s.health)
	mux.HandleFunc("GET /api/v1/library/summary", s.summary)
	mux.HandleFunc("GET /api/v1/library/roots", s.roots)
	mux.HandleFunc("POST /api/v1/library/roots", s.addRoot)
	mux.HandleFunc("POST /api/v1/library/scan", s.scan)
	mux.HandleFunc("POST /api/v1/library/import", s.importTracks)
	mux.HandleFunc("POST /api/v1/library/prune", s.pruneTracks)
	mux.HandleFunc("GET /api/v1/tracks", s.tracks)
	mux.HandleFunc("POST /api/v1/tracks/metadata", s.updateTrackMetadata)
	mux.HandleFunc("GET /api/v1/tracks/lyrics", s.trackLyrics)
	mux.HandleFunc("GET /api/v1/favorites", s.favorites)
	mux.HandleFunc("POST /api/v1/favorites/toggle", s.toggleFavorite)
	mux.HandleFunc("GET /api/v1/playlists", s.playlists)
	mux.HandleFunc("POST /api/v1/playlists", s.createPlaylist)
	mux.HandleFunc("GET /api/v1/playlists/{id}/tracks", s.playlistTracks)
	mux.HandleFunc("POST /api/v1/playlists/{id}/tracks", s.addPlaylistTracks)
	mux.HandleFunc("GET /api/v1/playlists/{id}/export", s.exportPlaylist)
	mux.HandleFunc("GET /api/v1/toolbox/duplicates", s.duplicates)
	mux.HandleFunc("GET /api/v1/backup", s.exportBackup)
	mux.HandleFunc("POST /api/v1/backup", s.importBackup)
	mux.HandleFunc("GET /api/v1/sources", s.sourceList)
	mux.HandleFunc("POST /api/v1/search", s.search)
	mux.HandleFunc("POST /api/v1/assistant/chat", s.chat)
	mux.HandleFunc("POST /api/v1/assistant/chat/stream", s.chatStream)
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

func (s *Server) sourceList(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, http.StatusOK, map[string]any{"sources": s.sources.Sources()})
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
