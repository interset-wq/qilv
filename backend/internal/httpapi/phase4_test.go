package httpapi

import (
	"errors"
	"net/http"
	"strings"
	"testing"

	"github.com/guohuiyuan/music-lib/model"
	"github.com/interset-wq/qilv/backend/internal/assistant"
	"github.com/interset-wq/qilv/backend/internal/library"
	"github.com/interset-wq/qilv/backend/internal/sources"
	"github.com/interset-wq/qilv/backend/internal/storage"
)

type phase4Provider struct {
	httpTestProvider
	qrSession *model.QRLoginSession
	qrResult  *model.QRLoginResult
	vip       bool
	playlists []model.Playlist
}

func (p *phase4Provider) CreateQRLogin() (*model.QRLoginSession, error) {
	if p.qrSession == nil {
		return nil, errors.New("qr create failed")
	}
	return p.qrSession, nil
}

func (p *phase4Provider) CheckQRLogin(key string) (*model.QRLoginResult, error) {
	if p.qrResult == nil {
		return nil, errors.New("qr check failed")
	}
	return p.qrResult, nil
}

func (p *phase4Provider) UserPlaylists(cookie string) ([]model.Playlist, error) {
	return p.playlists, nil
}

func (p *phase4Provider) IsVIP(cookie string) (bool, error) { return p.vip, nil }

func newPhase4TestServer(t *testing.T, provider *phase4Provider) http.Handler {
	t.Helper()
	store, err := storage.Open(t.TempDir() + "/qilv.db")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = store.Close() })
	service := sources.NewWithSources([]sources.Source{{
		ID: "mock", Name: "Mock", SearchEnabled: true, Provider: provider,
		Capabilities: &sources.Capability{
			ID: "mock", Name: "Mock", Search: true, Metadata: true, Stream: true,
			Download: true, Lyrics: true, UserPlaylist: true, QRLogin: true,
			AccountStatus: true, Login: "cookie-optional",
			Authorization: "test provider authorization note",
		},
	}})
	return NewServerWithServices(store, "secret", library.NewScanner(store), service, assistant.NewService(store)).Handler()
}

func TestUserPlaylistsRequiresCookieAndReturnsList(t *testing.T) {
	provider := &phase4Provider{playlists: []model.Playlist{{ID: "p1", Name: "Mine"}}}
	handler := newPhase4TestServer(t, provider)
	enableOnline(t, handler)

	resp := onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/user-playlists", `{"source":"mock"}`)
	if resp.Code != http.StatusForbidden {
		t.Fatalf("missing cookie status=%d body=%s", resp.Code, resp.Body.String())
	}
	resp = onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/user-playlists", `{"source":"mock","cookie":"session-secret"}`)
	if resp.Code != http.StatusOK {
		t.Fatalf("status=%d body=%s", resp.Code, resp.Body.String())
	}
	if strings.Contains(resp.Body.String(), "session-secret") {
		t.Fatalf("cookie leaked in response: %s", resp.Body.String())
	}
	if !strings.Contains(resp.Body.String(), "Mine") {
		t.Fatalf("playlist missing: %s", resp.Body.String())
	}
}

func TestAccountStatusDoesNotEchoCookie(t *testing.T) {
	provider := &phase4Provider{vip: true}
	handler := newPhase4TestServer(t, provider)
	enableOnline(t, handler)
	resp := onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/account-status", `{"source":"mock","cookie":"account-secret"}`)
	if resp.Code != http.StatusOK {
		t.Fatalf("status=%d body=%s", resp.Code, resp.Body.String())
	}
	if strings.Contains(resp.Body.String(), "account-secret") {
		t.Fatalf("cookie leaked: %s", resp.Body.String())
	}
	if !strings.Contains(resp.Body.String(), `"vip":true`) {
		t.Fatalf("vip missing: %s", resp.Body.String())
	}
}

func TestQRLoginCheckIsSanitizedBeforeSuccess(t *testing.T) {
	provider := &phase4Provider{
		qrSession: &model.QRLoginSession{Source: "mock", Key: "k1", URL: "https://qr.example/1"},
		qrResult:  &model.QRLoginResult{Source: "mock", Key: "k1", Status: model.QRLoginStatusScanned, Cookie: "secret-cookie"},
	}
	handler := newPhase4TestServer(t, provider)
	enableOnline(t, handler)
	create := onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/qr-login/create", `{"source":"mock"}`)
	if create.Code != http.StatusOK || !strings.Contains(create.Body.String(), "https://qr.example/1") {
		t.Fatalf("create status=%d body=%s", create.Code, create.Body.String())
	}
	check := onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/qr-login/check", `{"source":"mock","key":"k1"}`)
	if check.Code != http.StatusOK {
		t.Fatalf("check status=%d body=%s", check.Code, check.Body.String())
	}
	if strings.Contains(check.Body.String(), "secret-cookie") {
		t.Fatalf("cookie leaked before success: %s", check.Body.String())
	}
	provider.qrResult = &model.QRLoginResult{Source: "mock", Key: "k1", Status: model.QRLoginStatusSuccess, Cookie: "handoff-cookie"}
	check = onlineRequest(t, handler, http.MethodPost, "/api/v1/sources/qr-login/check", `{"source":"mock","key":"k1"}`)
	if check.Code != http.StatusOK || !strings.Contains(check.Body.String(), `"status":"success"`) {
		t.Fatalf("success status=%d body=%s", check.Code, check.Body.String())
	}
}
