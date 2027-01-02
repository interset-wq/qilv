package sources

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func withNeteaseSearchEndpoint(t *testing.T, endpoint string) {
	t.Helper()
	previous := neteaseCloudSearchEndpoint
	neteaseCloudSearchEndpoint = endpoint
	t.Cleanup(func() { neteaseCloudSearchEndpoint = previous })
}

func TestNeteaseSearchUsesEAPICloudSearch(t *testing.T) {
	var gotPath, gotParams, gotReferer, gotCookie string
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		gotPath = r.URL.Path
		if err := r.ParseForm(); err != nil {
			t.Errorf("parse form: %v", err)
		}
		gotParams = r.Form.Get("params")
		gotReferer = r.Header.Get("Referer")
		gotCookie = r.Header.Get("Cookie")
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(`{
			"code": 200,
			"result": {
				"songs": [
					{
						"id": 186016,
						"name": "晴天",
						"ar": [{"name": "周杰伦"}],
						"al": {"name": "叶惠美", "picUrl": "https://cover.example/a.jpg"},
						"dt": 269000,
						"privilege": {"fl": 0},
						"h": {"size": 10700000},
						"m": {"size": 8600000},
						"l": {"size": 4300000}
					}
				]
			}
		}`))
	}))
	defer server.Close()
	withNeteaseSearchEndpoint(t, server.URL+"/eapi/cloudsearch/pc")

	var adapter neteaseAdapter
	songs, err := adapter.Search("晴天", "MUSIC_U=test")
	if err != nil {
		t.Fatalf("search failed: %v", err)
	}
	if len(songs) != 1 {
		t.Fatalf("songs = %#v", songs)
	}
	if songs[0].Name != "晴天" || songs[0].Artist != "周杰伦" ||
		songs[0].Album != "叶惠美" || songs[0].ID != "186016" ||
		songs[0].Duration != 269 || songs[0].Size != 4300000 {
		t.Fatalf("song = %#v", songs[0])
	}
	if gotPath != "/eapi/cloudsearch/pc" || gotParams == "" {
		t.Fatalf("request path=%q params=%q", gotPath, gotParams)
	}
	if gotReferer != "https://music.163.com/" || gotCookie != "MUSIC_U=test" {
		t.Fatalf("headers referer=%q cookie=%q", gotReferer, gotCookie)
	}
}

func TestNeteaseSearchReportsHTTPAndAPIErrors(t *testing.T) {
	forbidden := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusForbidden)
	}))
	defer forbidden.Close()
	withNeteaseSearchEndpoint(t, forbidden.URL)
	var adapter neteaseAdapter
	if _, err := adapter.Search("晴天", ""); err == nil ||
		!strings.Contains(err.Error(), "403") {
		t.Fatalf("expected 403 error, got %v", err)
	}

	apiError := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		_, _ = w.Write([]byte(`{"code":-460,"message":"Cheating"}`))
	}))
	defer apiError.Close()
	withNeteaseSearchEndpoint(t, apiError.URL)
	if _, err := adapter.Search("晴天", ""); err == nil ||
		!strings.Contains(err.Error(), "-460") {
		t.Fatalf("expected API code error, got %v", err)
	}
}

func TestNeteaseCollectionSearchParsers(t *testing.T) {
	albums, err := parseNeteaseAlbumSearch([]byte(`{
		"result": {"albums": [{
			"id": 32311, "name": "叶惠美", "picUrl": "https://cover.example/album.jpg",
			"size": 11, "company": "Sony", "description": "desc", "publishTime": 1059667200000,
			"artists": [{"name": "周杰伦"}, {"name": "方文山"}]
		}]}
	}`))
	if err != nil || len(albums) != 1 {
		t.Fatalf("albums = %#v err=%v", albums, err)
	}
	if albums[0].Source != "netease" || albums[0].ID != "32311" ||
		albums[0].Name != "叶惠美" || albums[0].Creator != "周杰伦, 方文山" ||
		albums[0].TrackCount != 11 {
		t.Fatalf("album = %#v", albums[0])
	}

	playlists, err := parseNeteasePlaylistSearch([]byte(`{
		"result": {"playlists": [{
			"id": 7507256008, "name": "夜晚慢听", "coverImgUrl": "https://cover.example/pl.jpg",
			"creator": {"nickname": "栖律"}, "trackCount": 20, "playCount": 300,
			"description": "说明"
		}]}
	}`))
	if err != nil || len(playlists) != 1 {
		t.Fatalf("playlists = %#v err=%v", playlists, err)
	}
	if playlists[0].Source != "netease" || playlists[0].ID != "7507256008" ||
		playlists[0].Name != "夜晚慢听" || playlists[0].Creator != "栖律" ||
		playlists[0].PlayCount != 300 {
		t.Fatalf("playlist = %#v", playlists[0])
	}
}

func TestNeteaseAdapterImplementsCollectionSearch(t *testing.T) {
	var adapter neteaseAdapter
	var album AlbumSearchProvider = &adapter
	var playlist PlaylistSearchProvider = &adapter
	if album == nil || playlist == nil {
		t.Fatal("netease adapter must implement album and playlist search")
	}
}
