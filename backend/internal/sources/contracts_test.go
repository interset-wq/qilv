package sources

import (
	"context"
	"errors"
	"testing"

	"github.com/guohuiyuan/music-lib/model"
)

type fullMockProvider struct {
	fakeProvider
}

func (fullMockProvider) ParseLink(link, cookie string) ([]model.Song, error) {
	return []model.Song{{ID: "parsed", Source: "mock"}}, nil
}

func (fullMockProvider) AlbumSongs(id, cookie string) ([]model.Song, error) {
	return []model.Song{{ID: "album-song", Source: "mock"}}, nil
}

func (fullMockProvider) PlaylistSongs(id, cookie string) ([]model.Song, error) {
	return []model.Song{{ID: "playlist-song", Source: "mock"}}, nil
}

func (fullMockProvider) TopLists(cookie string) ([]model.TopList, error) {
	return []model.TopList{{ID: "top1", Name: "Top 1"}}, nil
}

func (fullMockProvider) TopListSongs(id, cookie string) ([]model.Song, error) {
	return []model.Song{{ID: "top-song", Source: "mock"}}, nil
}

func (fullMockProvider) PlaylistCategories(cookie string) ([]model.PlaylistCategory, error) {
	return []model.PlaylistCategory{{ID: "c1", Name: "Pop"}}, nil
}

func (fullMockProvider) CategoryPlaylists(categoryID string, page, limit int, cookie string) ([]model.Playlist, error) {
	return []model.Playlist{{ID: "p1", Name: "Playlist 1"}}, nil
}

func (fullMockProvider) UserPlaylists(cookie string) ([]model.Playlist, error) {
	return []model.Playlist{{ID: "u1", Name: "Mine"}}, nil
}

func (fullMockProvider) CreateQRLogin() (*model.QRLoginSession, error) {
	return &model.QRLoginSession{Key: "k", URL: "https://example.test/qr"}, nil
}

func (fullMockProvider) CheckQRLogin(key string) (*model.QRLoginResult, error) {
	return &model.QRLoginResult{Status: model.QRLoginStatusWaiting}, nil
}

func (fullMockProvider) IsVIP(cookie string) (bool, error) {
	return false, nil
}

var (
	_ SearchProvider        = (*fullMockProvider)(nil)
	_ ParseLinkProvider     = (*fullMockProvider)(nil)
	_ AlbumProvider         = (*fullMockProvider)(nil)
	_ PlaylistProvider      = (*fullMockProvider)(nil)
	_ RankingProvider       = (*fullMockProvider)(nil)
	_ CategoryProvider      = (*fullMockProvider)(nil)
	_ UserPlaylistProvider  = (*fullMockProvider)(nil)
	_ LyricsProvider        = (*fullMockProvider)(nil)
	_ QualityProvider       = (*fullMockProvider)(nil)
	_ StreamProvider        = (*fullMockProvider)(nil)
	_ QRLoginProvider       = (*fullMockProvider)(nil)
	_ AccountStatusProvider = (*fullMockProvider)(nil)
)

func TestCapabilityContractsCompileForMockProvider(t *testing.T) {
	var p fullMockProvider
	songs, err := p.ParseLink("https://example.test/song", "")
	if err != nil || len(songs) != 1 {
		t.Fatalf("ParseLink = %#v err=%v", songs, err)
	}
	album, err := p.AlbumSongs("a1", "")
	if err != nil || len(album) != 1 {
		t.Fatalf("AlbumSongs = %#v err=%v", album, err)
	}
	lists, err := p.TopLists("")
	if err != nil || len(lists) != 1 {
		t.Fatalf("TopLists = %#v err=%v", lists, err)
	}
	qr, err := p.CreateQRLogin()
	if err != nil || qr.Key != "k" {
		t.Fatalf("CreateQRLogin = %#v err=%v", qr, err)
	}
	status, err := p.CheckQRLogin("k")
	if err != nil || status.Status != model.QRLoginStatusWaiting {
		t.Fatalf("CheckQRLogin = %#v err=%v", status, err)
	}
	vip, err := p.IsVIP("")
	if err != nil || vip {
		t.Fatalf("IsVIP = %v err=%v", vip, err)
	}
}

func TestSearchCooldownBlocksAfterRepeatedFailures(t *testing.T) {
	calls := 0
	service := NewWithSources([]Source{{
		ID: "flaky", Name: "Flaky", Capabilities: fullCapability("flaky", "Flaky"),
		Provider: fakeProvider{search: func(query, cookie string) ([]model.Song, error) {
			calls++
			return nil, errors.New("timeout")
		}},
	}})
	ctx := context.Background()
	for i := 0; i < cooldownFailureThreshold; i++ {
		_ = service.SearchWithCredentials(ctx, "q", []string{"flaky"}, nil)
	}
	result := service.SearchWithCredentials(ctx, "q", []string{"flaky"}, nil)
	if len(result.Groups) != 1 {
		t.Fatalf("groups = %#v", result.Groups)
	}
	code, message := ClassifyError(errors.New(result.Groups[0].Error))
	if code != "provider_cooldown" || message == "" {
		t.Fatalf("cooldown classify = %q %q (raw=%q)", code, message, result.Groups[0].Error)
	}
	if calls != cooldownFailureThreshold {
		t.Fatalf("search calls = %d, want %d (last should be blocked by cooldown)", calls, cooldownFailureThreshold)
	}
}

type nativeMockClient struct{}

func (nativeMockClient) GetTopLists() ([]model.TopList, error) {
	return []model.TopList{{ID: "t1", Name: "Top"}}, nil
}
func (nativeMockClient) GetTopListSongs(id string) ([]model.Song, error) {
	return []model.Song{{ID: "s1", Name: "Song", Source: "mock"}}, nil
}
func (nativeMockClient) GetPlaylistSongs(id string) ([]model.Song, error) {
	return []model.Song{{ID: "p1", Name: "P"}}, nil
}
func (nativeMockClient) GetAlbumSongs(id string) ([]model.Song, error) {
	return []model.Song{{ID: "a1", Name: "A"}}, nil
}

type nativeMockProvider struct{ fakeProvider }

func (nativeMockProvider) nativeClient(cookie string) any { return nativeMockClient{} }

func TestDiscoverServiceUsesNativeClientCapabilities(t *testing.T) {
	service := NewWithSources([]Source{{
		ID: "mock", Name: "Mock", Capabilities: fullCapability("mock", "Mock"),
		Provider: nativeMockProvider{fakeProvider{}},
	}})
	ctx := context.Background()
	lists, err := service.TopLists(ctx, "mock", "")
	if err != nil || len(lists) != 1 || lists[0].ID != "t1" {
		t.Fatalf("TopLists=%#v err=%v", lists, err)
	}
	songs, err := service.TopListSongs(ctx, "mock", "t1", "")
	if err != nil || len(songs) != 1 {
		t.Fatalf("TopListSongs=%#v err=%v", songs, err)
	}
	ps, err := service.PlaylistSongs(ctx, "mock", "p1", "")
	if err != nil || len(ps) != 1 {
		t.Fatalf("PlaylistSongs=%#v err=%v", ps, err)
	}
	as, err := service.AlbumSongs(ctx, "mock", "a1", "")
	if err != nil || len(as) != 1 {
		t.Fatalf("AlbumSongs=%#v err=%v", as, err)
	}
}
