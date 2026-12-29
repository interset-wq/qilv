package sources

import (
	"context"
	"errors"
	"testing"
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
