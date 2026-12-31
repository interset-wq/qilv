package sources

import (
	"context"
	"errors"
	"testing"

	"github.com/guohuiyuan/music-lib/model"
)

func TestDetectSource(t *testing.T) {
	svc := NewService()
	tests := []struct {
		link string
		want string
	}{
		{"https://music.163.com/#/song?id=1", "netease"},
		{"https://y.qq.com/n/ryqq/songDetail/001", "qq"},
		{"https://www.kugou.com/song/#hash=ABC", "kugou"},
		{"https://www.kuwo.cn/play_detail/1", "kuwo"},
		{"https://music.migu.cn/v3/music/song/1", "migu"},
		{"https://www.bilibili.com/video/BV1xx", "bilibili"},
		{"https://5sing.kugou.com/yc/1.html", "fivesing"},
		{"https://www.jamendo.com/track/1", "jamendo"},
		{"https://music.91q.com/song/abc", "qianqian"},
		{"https://www.joox.com/hk/single/abc", "joox"},
		{"https://qishui.douyin.com/s/abc", "soda"},
		{"https://music.apple.com/us/album/1", "apple"},
		{"https://open.spotify.com/track/abc", "spotify"},
		{"https://example.com/nope", ""},
	}
	for _, tt := range tests {
		got, _ := svc.DetectSource(tt.link)
		if got != tt.want {
			t.Fatalf("DetectSource(%q)=%q want %q", tt.link, got, tt.want)
		}
	}
}

func TestParseLinkRequiresLink(t *testing.T) {
	svc := NewService()
	_, err := svc.ParseLink(context.Background(), "netease", "   ", "")
	if err == nil || err.Error() != "link is required" {
		t.Fatalf("expected link required error, got %v", err)
	}
}

func TestParseLinkDetectsSource(t *testing.T) {
	svc := NewService()
	_, err := svc.ParseLink(context.Background(), "", "https://example.com/unknown", "")
	if err == nil {
		t.Fatalf("expected error")
	}
	if err.Error() != "could not detect source from link; please select a source" {
		t.Fatalf("unexpected error: %v", err)
	}
}

func TestParseLinkUnsupportedSource(t *testing.T) {
	svc := NewService()
	_, err := svc.ParseLink(context.Background(), "nosuch", "https://music.163.com/#/song?id=1", "")
	if err == nil {
		t.Fatalf("expected error")
	}
	// should be source not found
	_ = err
}

func TestPlaylistCategoriesUnsupported(t *testing.T) {
	svc := NewWithSources([]Source{{ID: "plain", Name: "Plain"}})
	_, err := svc.PlaylistCategories(context.Background(), "plain", "")
	if !errors.Is(err, ErrUnsupported) {
		t.Fatalf("expected ErrUnsupported, got %v", err)
	}
}

func TestNativeDiscoveryClientsMatchCapabilities(t *testing.T) {
	svc := NewService()
	for _, source := range svc.sources {
		capability := svc.capabilityFor(source)
		client, ok := svc.nativeClient(source, "")
		if !ok {
			t.Fatalf("%s: missing native client", source.ID)
		}
		if capability.Ranking {
			if _, ok := client.(topListClient); !ok {
				t.Fatalf("%s: ranking capability without top-list client", source.ID)
			}
		}
		if capability.HotSongs {
			if _, ok := client.(hotSongsClient); !ok {
				t.Fatalf("%s: hotSongs capability without hot-songs client", source.ID)
			}
		}
		if capability.Playlist {
			if _, ok := client.(playlistClient); !ok {
				t.Fatalf("%s: playlist capability without playlist client", source.ID)
			}
		}
		if capability.Album {
			if _, ok := client.(albumClient); !ok {
				t.Fatalf("%s: album capability without album client", source.ID)
			}
		}
		if capability.Category {
			if _, ok := client.(playlistCategoryClient); !ok {
				t.Fatalf("%s: category capability without category client", source.ID)
			}
			if _, ok := client.(categoryPlaylistsClient); !ok {
				t.Fatalf("%s: category capability without category playlists client", source.ID)
			}
		}
		if capability.Recommended {
			if _, ok := client.(recommendPlaylistClient); !ok {
				t.Fatalf("%s: recommended capability without recommended client", source.ID)
			}
		}
		if capability.UserPlaylist {
			if _, ok := client.(userPlaylistClient); !ok {
				t.Fatalf("%s: userPlaylist capability without user playlist client", source.ID)
			}
		}
	}
}

type recommendProvider struct {
	fakeProvider
	client any
}

func (p recommendProvider) nativeClient(string) any { return p.client }

type recommendClient struct {
	items []model.Playlist
}

func (c recommendClient) GetRecommendedPlaylists() ([]model.Playlist, error) {
	return c.items, nil
}

func TestRecommendedPlaylistsUsesNativeSignatureAndLimit(t *testing.T) {
	capability := fullCapability("rec", "Rec")
	svc := NewWithSources([]Source{{
		ID:            "rec",
		Name:          "Rec",
		SearchEnabled: true,
		Provider: recommendProvider{client: recommendClient{items: []model.Playlist{
			{ID: "1"}, {ID: "2"}, {ID: "3"},
		}}},
		Capabilities: capability,
	}})
	items, err := svc.RecommendedPlaylists(context.Background(), "rec", 2, "")
	if err != nil {
		t.Fatalf("RecommendedPlaylists error: %v", err)
	}
	if len(items) != 2 || items[0].ID != "1" || items[1].ID != "2" {
		t.Fatalf("RecommendedPlaylists = %#v", items)
	}
}

type categoryProvider struct {
	fakeProvider
	client any
}

func (p categoryProvider) nativeClient(string) any { return p.client }

type categoryClient struct {
	pages []model.Playlist
}

func (c categoryClient) GetCategoryPlaylists(categoryID string, page, limit int) ([]model.Playlist, error) {
	return c.pages, nil
}

func TestCategoryPlaylistsUsesNativeSignature(t *testing.T) {
	capability := fullCapability("cat", "Cat")
	svc := NewWithSources([]Source{{
		ID:            "cat",
		Name:          "Cat",
		SearchEnabled: true,
		Provider: categoryProvider{client: categoryClient{pages: []model.Playlist{
			{ID: "7"},
		}}},
		Capabilities: capability,
	}})
	items, err := svc.CategoryPlaylists(context.Background(), "cat", "cat-id", 1, 10, "")
	if err != nil {
		t.Fatalf("CategoryPlaylists error: %v", err)
	}
	if len(items) != 1 || items[0].ID != "7" {
		t.Fatalf("CategoryPlaylists = %#v", items)
	}
}
