package httpapi

import (
	"context"
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/guohuiyuan/music-lib/model"
	"github.com/interset-wq/qilv/backend/internal/sources"
)

const (
	settingOnlineEnabled    = "online.enabled"
	settingOnlineAcceptedAt = "online.acceptedAt"
)

type onlineState struct {
	Enabled    bool   `json:"enabled"`
	AcceptedAt string `json:"acceptedAt,omitempty"`
	Notice     string `json:"notice"`
}

func (s *Server) onlineState(ctx context.Context) (onlineState, error) {
	enabled, err := s.store.Setting(ctx, settingOnlineEnabled)
	if err != nil {
		return onlineState{}, err
	}
	acceptedAt, err := s.store.Setting(ctx, settingOnlineAcceptedAt)
	if err != nil {
		return onlineState{}, err
	}
	return onlineState{
		Enabled:    enabled == "true",
		AcceptedAt: acceptedAt,
		Notice:     sources.OnlineNotice,
	}, nil
}

func (s *Server) requireOnline(ctx context.Context) error {
	state, err := s.onlineState(ctx)
	if err != nil {
		return err
	}
	if !state.Enabled {
		return sources.ErrOnlineDisabled
	}
	return nil
}

func (s *Server) sourceList(w http.ResponseWriter, r *http.Request) {
	state, err := s.onlineState(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"sources": s.sources.Catalog(),
		"online":  state,
	})
}

func (s *Server) setOnline(w http.ResponseWriter, r *http.Request) {
	var request struct {
		Enabled  bool `json:"enabled"`
		Accepted bool `json:"accepted"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	if request.Enabled {
		if !request.Accepted {
			writeSourceError(w, sources.ErrTermsNotAccepted)
			return
		}
		if err := s.store.SetSetting(r.Context(), settingOnlineEnabled, "true"); err != nil {
			writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
			return
		}
		if err := s.store.SetSetting(r.Context(), settingOnlineAcceptedAt, time.Now().UTC().Format(time.RFC3339)); err != nil {
			writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
			return
		}
	} else {
		if err := s.store.SetSetting(r.Context(), settingOnlineEnabled, "false"); err != nil {
			writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
			return
		}
		if err := s.store.SetSetting(r.Context(), settingOnlineAcceptedAt, ""); err != nil {
			writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
			return
		}
	}
	state, err := s.onlineState(r.Context())
	if err != nil {
		writeError(w, http.StatusInternalServerError, "storage_error", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, state)
}

type onlineSongRequest struct {
	Source           string     `json:"source"`
	Song             model.Song `json:"song"`
	Quality          string     `json:"quality"`
	Cookie           string     `json:"cookie"`
	FilenameTemplate string     `json:"filenameTemplate"`
	TargetFormat     string     `json:"targetFormat"`
	EmbedCover       *bool      `json:"embedCover"`
}

func (s *Server) sourceQualities(w http.ResponseWriter, r *http.Request) {
	if err := s.requireOnline(r.Context()); err != nil {
		writeSourceError(w, err)
		return
	}
	var request struct {
		Source string `json:"source"`
		Cookie string `json:"cookie"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 45*time.Second)
	defer cancel()
	options, err := s.sources.Qualities(ctx, request.Source, strings.TrimSpace(request.Cookie))
	if err != nil {
		writeSourceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"source": request.Source, "options": options})
}

func (s *Server) sourceStream(w http.ResponseWriter, r *http.Request) {
	if err := s.requireOnline(r.Context()); err != nil {
		writeSourceError(w, err)
		return
	}
	var request onlineSongRequest
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 30*time.Second)
	defer cancel()
	result, err := s.sources.Stream(ctx, request.Source, request.Song, request.Quality, strings.TrimSpace(request.Cookie))
	if err != nil {
		writeSourceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, result)
}

func (s *Server) sourceLyrics(w http.ResponseWriter, r *http.Request) {
	if err := s.requireOnline(r.Context()); err != nil {
		writeSourceError(w, err)
		return
	}
	var request onlineSongRequest
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 30*time.Second)
	defer cancel()
	lyrics, err := s.sources.Lyrics(ctx, request.Source, request.Song, strings.TrimSpace(request.Cookie))
	if err != nil {
		writeSourceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"lyrics": lyrics})
}

func writeSourceError(w http.ResponseWriter, err error) {
	if errors.Is(err, context.DeadlineExceeded) || errors.Is(err, context.Canceled) {
		writeError(w, http.StatusGatewayTimeout, "provider_unavailable", "The provider request timed out. Try again later.")
		return
	}
	code, message := sources.ClassifyError(err)
	status := http.StatusBadGateway
	switch code {
	case "online_not_enabled", "login_required", "vip_required", "provider_restricted", "preview_only":
		status = http.StatusForbidden
	case "terms_not_accepted", "capability_unsupported", "invalid_quality", "quality_unavailable":
		status = http.StatusUnprocessableEntity
	case "source_not_found":
		status = http.StatusNotFound
	case "copyright_restricted", "region_restricted":
		status = http.StatusUnavailableForLegalReasons
	case "provider_cooldown":
		status = http.StatusTooManyRequests
	case "provider_unavailable", "provider_error":
		status = http.StatusBadGateway
	}
	writeError(w, status, code, message)
}

type sourceCollectionRequest struct {
	Source string `json:"source"`
	ID     string `json:"id"`
	Cookie string `json:"cookie"`
}

func (s *Server) sourceTopLists(w http.ResponseWriter, r *http.Request) {
	if err := s.requireOnline(r.Context()); err != nil {
		writeSourceError(w, err)
		return
	}
	var request struct {
		Source string `json:"source"`
		Cookie string `json:"cookie"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 30*time.Second)
	defer cancel()
	items, err := s.sources.TopLists(ctx, request.Source, strings.TrimSpace(request.Cookie))
	if err != nil {
		writeSourceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"source": request.Source, "items": items})
}

func (s *Server) sourceHotSongs(w http.ResponseWriter, r *http.Request) {
	if err := s.requireOnline(r.Context()); err != nil {
		writeSourceError(w, err)
		return
	}
	var request struct {
		Source string `json:"source"`
		Cookie string `json:"cookie"`
		Limit  int    `json:"limit"`
	}
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 30*time.Second)
	defer cancel()
	songs, err := s.sources.HotSongsWithLimit(ctx, request.Source, request.Limit, strings.TrimSpace(request.Cookie))
	if err != nil {
		writeSourceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"source": request.Source, "songs": songs})
}

func (s *Server) sourceTopListSongs(w http.ResponseWriter, r *http.Request) {
	if err := s.requireOnline(r.Context()); err != nil {
		writeSourceError(w, err)
		return
	}
	var request sourceCollectionRequest
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 45*time.Second)
	defer cancel()
	songs, err := s.sources.TopListSongs(ctx, request.Source, request.ID, strings.TrimSpace(request.Cookie))
	if err != nil {
		writeSourceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"source": request.Source, "id": request.ID, "songs": songs})
}

func (s *Server) sourcePlaylistSongs(w http.ResponseWriter, r *http.Request) {
	if err := s.requireOnline(r.Context()); err != nil {
		writeSourceError(w, err)
		return
	}
	var request sourceCollectionRequest
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 45*time.Second)
	defer cancel()
	songs, err := s.sources.PlaylistSongs(ctx, request.Source, request.ID, strings.TrimSpace(request.Cookie))
	if err != nil {
		writeSourceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"source": request.Source, "id": request.ID, "songs": songs})
}

func (s *Server) sourceAlbumSongs(w http.ResponseWriter, r *http.Request) {
	if err := s.requireOnline(r.Context()); err != nil {
		writeSourceError(w, err)
		return
	}
	var request sourceCollectionRequest
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 45*time.Second)
	defer cancel()
	songs, err := s.sources.AlbumSongs(ctx, request.Source, request.ID, strings.TrimSpace(request.Cookie))
	if err != nil {
		writeSourceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"source": request.Source, "id": request.ID, "songs": songs})
}

type sourceParseLinkRequest struct {
	Source string `json:"source"`
	Link   string `json:"link"`
	Cookie string `json:"cookie"`
}

func (s *Server) sourceParseLink(w http.ResponseWriter, r *http.Request) {
	if err := s.requireOnline(r.Context()); err != nil {
		writeSourceError(w, err)
		return
	}
	var request sourceParseLinkRequest
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 45*time.Second)
	defer cancel()
	detectedSource, _ := s.sources.DetectSource(request.Link)
	source := request.Source
	if strings.TrimSpace(source) == "" {
		source = detectedSource
	}
	parsed, err := s.sources.ParseLinkDetailed(ctx, source, request.Link, strings.TrimSpace(request.Cookie))
	if err != nil {
		writeSourceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"source":         source,
		"detectedSource": detectedSource,
		"link":           strings.TrimSpace(request.Link),
		"kind":           parsed.Kind,
		"playlist":       parsed.Playlist,
		"songs":          parsed.Songs,
	})
}

type sourceCategoryRequest struct {
	Source string `json:"source"`
	Cookie string `json:"cookie"`
}

func (s *Server) sourcePlaylistCategories(w http.ResponseWriter, r *http.Request) {
	if err := s.requireOnline(r.Context()); err != nil {
		writeSourceError(w, err)
		return
	}
	var request sourceCategoryRequest
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 30*time.Second)
	defer cancel()
	items, err := s.sources.PlaylistCategories(ctx, request.Source, strings.TrimSpace(request.Cookie))
	if err != nil {
		writeSourceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"source": request.Source, "categories": items})
}

type sourceCategoryPlaylistsRequest struct {
	Source     string `json:"source"`
	CategoryID string `json:"categoryId"`
	Page       int    `json:"page"`
	Limit      int    `json:"limit"`
	Cookie     string `json:"cookie"`
}

func (s *Server) sourceCategoryPlaylists(w http.ResponseWriter, r *http.Request) {
	if err := s.requireOnline(r.Context()); err != nil {
		writeSourceError(w, err)
		return
	}
	var request sourceCategoryPlaylistsRequest
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 30*time.Second)
	defer cancel()
	items, err := s.sources.CategoryPlaylists(ctx, request.Source, request.CategoryID, request.Page, request.Limit, strings.TrimSpace(request.Cookie))
	if err != nil {
		writeSourceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"source": request.Source, "categoryId": request.CategoryID, "playlists": items})
}

type sourceRecommendedRequest struct {
	Source string `json:"source"`
	Limit  int    `json:"limit"`
	Cookie string `json:"cookie"`
}

func (s *Server) sourceRecommendedPlaylists(w http.ResponseWriter, r *http.Request) {
	if err := s.requireOnline(r.Context()); err != nil {
		writeSourceError(w, err)
		return
	}
	var request sourceRecommendedRequest
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 30*time.Second)
	defer cancel()
	items, err := s.sources.RecommendedPlaylists(ctx, request.Source, request.Limit, strings.TrimSpace(request.Cookie))
	if err != nil {
		writeSourceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"source": request.Source, "playlists": items})
}

type sourceDetectLinkRequest struct {
	Link string `json:"link"`
}

func (s *Server) sourceDetectLink(w http.ResponseWriter, r *http.Request) {
	var request sourceDetectLinkRequest
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	sourceID, name := s.sources.DetectSource(request.Link)
	writeJSON(w, http.StatusOK, map[string]any{"link": strings.TrimSpace(request.Link), "source": sourceID, "name": name, "supported": sourceID != ""})
}
