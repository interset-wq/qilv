package httpapi

import (
	"encoding/json"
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

type collectionTestProvider struct {
	*httpTestProvider
	albumErr     error
	playlistErr  error
	seenAlbum    string
	seenPlaylist string
	seenCookie   string
}

func (p *collectionTestProvider) SearchAlbum(query, cookie string) ([]model.Playlist, error) {
	p.seenAlbum = query
	p.seenCookie = cookie
	if p.albumErr != nil {
		return nil, p.albumErr
	}
	return []model.Playlist{{ID: "alb-1", Name: "Album One", Source: "mock", TrackCount: 4}}, nil
}

func (p *collectionTestProvider) SearchPlaylist(query, cookie string) ([]model.Playlist, error) {
	p.seenPlaylist = query
	p.seenCookie = cookie
	if p.playlistErr != nil {
		return nil, p.playlistErr
	}
	return []model.Playlist{{ID: "pl-1", Name: "Playlist One", Source: "mock", TrackCount: 7}}, nil
}

func newCollectionTestServer(t *testing.T, provider *collectionTestProvider) http.Handler {
	t.Helper()
	store, err := storage.Open(t.TempDir() + "/qilv.db")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = store.Close() })
	service := sources.NewWithSources([]sources.Source{
		{
			ID: "mock", Name: "Mock", SearchEnabled: true, Provider: provider,
			Capabilities: &sources.Capability{
				ID: "mock", Name: "Mock", Search: true, SearchAlbum: true,
				SearchPlaylist: true, Login: "none", Authorization: "test only",
			},
		},
		{
			ID: "plain", Name: "Plain", SearchEnabled: true,
			Capabilities: &sources.Capability{
				ID: "plain", Name: "Plain", Search: true, Login: "none",
				Authorization: "test only",
			},
		},
	})
	return NewServerWithServices(store, "secret", library.NewScanner(store), service, assistant.NewService(store)).Handler()
}

func TestSearchAlbumsAndPlaylistsUseCapabilitiesAndCredentials(t *testing.T) {
	provider := &collectionTestProvider{httpTestProvider: &httpTestProvider{}}
	handler := newCollectionTestServer(t, provider)

	resp := onlineRequest(t, handler, http.MethodPost, "/api/v1/search/albums",
		`{"query":"jazz","sources":["mock","plain","missing"],"credentials":{"mock":"album-cookie"}}`)
	if resp.Code != http.StatusOK {
		t.Fatalf("album search status=%d body=%s", resp.Code, resp.Body.String())
	}
	if provider.seenAlbum != "jazz" || provider.seenCookie != "album-cookie" {
		t.Fatalf("album query=%q cookie=%q", provider.seenAlbum, provider.seenCookie)
	}
	var albumResult sources.CollectionSearchResult
	if err := json.Unmarshal(resp.Body.Bytes(), &albumResult); err != nil {
		t.Fatal(err)
	}
	if albumResult.Type != "album" || albumResult.Total != 1 || len(albumResult.Groups) != 2 {
		t.Fatalf("album result = %#v", albumResult)
	}
	if albumResult.Groups[0].Source != "mock" || albumResult.Groups[0].Playlists[0].Name != "Album One" {
		t.Fatalf("album group = %#v", albumResult.Groups[0])
	}
	if !albumResult.Groups[1].Skipped || albumResult.Groups[1].SkipReason == "" {
		t.Fatalf("plain group should be skipped without provider call: %#v", albumResult.Groups[1])
	}
	if strings.Contains(resp.Body.String(), "album-cookie") {
		t.Fatalf("cookie leaked in response: %s", resp.Body.String())
	}

	resp = onlineRequest(t, handler, http.MethodPost, "/api/v1/search/playlists",
		`{"query":"road trip","sources":["mock"],"credentials":{"mock":"playlist-cookie"}}`)
	if resp.Code != http.StatusOK {
		t.Fatalf("playlist search status=%d body=%s", resp.Code, resp.Body.String())
	}
	if provider.seenPlaylist != "road trip" || provider.seenCookie != "playlist-cookie" {
		t.Fatalf("playlist query=%q cookie=%q", provider.seenPlaylist, provider.seenCookie)
	}
	var playlistResult sources.CollectionSearchResult
	if err := json.Unmarshal(resp.Body.Bytes(), &playlistResult); err != nil {
		t.Fatal(err)
	}
	if playlistResult.Type != "playlist" || playlistResult.Total != 1 {
		t.Fatalf("playlist result = %#v", playlistResult)
	}
}

func TestSearchCollectionsRejectsMissingQueryAndKeepsProviderErrors(t *testing.T) {
	provider := &collectionTestProvider{httpTestProvider: &httpTestProvider{}, albumErr: errors.New("provider down")}
	handler := newCollectionTestServer(t, provider)

	resp := onlineRequest(t, handler, http.MethodPost, "/api/v1/search/albums", `{"query":"  "}`)
	if resp.Code != http.StatusBadRequest || errorCode(t, resp) != "query_required" {
		t.Fatalf("empty query status=%d body=%s", resp.Code, resp.Body.String())
	}

	resp = onlineRequest(t, handler, http.MethodPost, "/api/v1/search/albums",
		`{"query":"broken","sources":["mock"]}`)
	if resp.Code != http.StatusOK {
		t.Fatalf("provider error should stay in group, status=%d body=%s", resp.Code, resp.Body.String())
	}
	var result sources.CollectionSearchResult
	if err := json.Unmarshal(resp.Body.Bytes(), &result); err != nil {
		t.Fatal(err)
	}
	if len(result.Groups) != 1 || result.Groups[0].Error == "" || result.Total != 0 {
		t.Fatalf("error result = %#v", result)
	}
}
