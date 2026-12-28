package httpapi

import (
	"context"
	"net/http"
	"strings"
	"time"
)

type qrLoginRequest struct {
	Source    string `json:"source"`
	LoginType string `json:"loginType"`
}

type qrLoginCheckRequest struct {
	Source    string `json:"source"`
	Key       string `json:"key"`
	LoginType string `json:"loginType"`
}

func (s *Server) sourceQRLoginCreate(w http.ResponseWriter, r *http.Request) {
	if err := s.requireOnline(r.Context()); err != nil {
		writeSourceError(w, err)
		return
	}
	var request qrLoginRequest
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 30*time.Second)
	defer cancel()
	session, err := s.sources.CreateQRLogin(ctx, request.Source, request.LoginType)
	if err != nil {
		writeSourceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, session)
}

func (s *Server) sourceQRLoginCheck(w http.ResponseWriter, r *http.Request) {
	if err := s.requireOnline(r.Context()); err != nil {
		writeSourceError(w, err)
		return
	}
	var request qrLoginCheckRequest
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 30*time.Second)
	defer cancel()
	result, err := s.sources.CheckQRLogin(ctx, request.Source, request.Key, request.LoginType)
	if err != nil {
		writeSourceError(w, err)
		return
	}
	// Never echo provider cookies unless the QR flow just succeeded.
	// The confirmed cookie is a one-time secure-storage handoff; it is not logged
	// or persisted by the Go core.
	payload := map[string]any{
		"source":  result.Source,
		"key":     result.Key,
		"status":  result.Status,
		"message": result.Message,
	}
	if result.Status == "success" {
		cookie := strings.TrimSpace(result.Cookie)
		if cookie == "" && len(result.Cookies) > 0 {
			parts := make([]string, 0, len(result.Cookies))
			for k, v := range result.Cookies {
				parts = append(parts, k+"="+v)
			}
			cookie = strings.Join(parts, "; ")
		}
		if cookie != "" {
			payload["cookie"] = cookie
		}
	}
	writeJSON(w, http.StatusOK, payload)
}

type userPlaylistsRequest struct {
	Source string `json:"source"`
	Page   int    `json:"page"`
	Limit  int    `json:"limit"`
	Cookie string `json:"cookie"`
}

func (s *Server) sourceUserPlaylists(w http.ResponseWriter, r *http.Request) {
	if err := s.requireOnline(r.Context()); err != nil {
		writeSourceError(w, err)
		return
	}
	var request userPlaylistsRequest
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 35*time.Second)
	defer cancel()
	items, err := s.sources.UserPlaylists(ctx, request.Source, request.Page, request.Limit, strings.TrimSpace(request.Cookie))
	if err != nil {
		writeSourceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"source": request.Source, "playlists": items})
}

type accountStatusRequest struct {
	Source string `json:"source"`
	Cookie string `json:"cookie"`
}

func (s *Server) sourceAccountStatus(w http.ResponseWriter, r *http.Request) {
	if err := s.requireOnline(r.Context()); err != nil {
		writeSourceError(w, err)
		return
	}
	var request accountStatusRequest
	if err := decodeJSON(r, &request); err != nil {
		writeError(w, http.StatusBadRequest, "invalid_json", err.Error())
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), 20*time.Second)
	defer cancel()
	status, err := s.sources.AccountStatus(ctx, request.Source, strings.TrimSpace(request.Cookie))
	if err != nil {
		writeSourceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, status)
}
