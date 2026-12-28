package sources

import (
	"strings"

	"github.com/guohuiyuan/music-lib/kugou"
	"github.com/guohuiyuan/music-lib/kuwo"
	"github.com/guohuiyuan/music-lib/model"
	"github.com/guohuiyuan/music-lib/netease"
	"github.com/guohuiyuan/music-lib/qq"
)

// Provider hides every music-lib package behind one adapter contract. Each
// adapter reports real provider behaviour and never fabricates streams.
type Provider interface {
	Search(query, cookie string) ([]model.Song, error)
	Qualities(cookie string) ([]model.AudioQualityOption, error)
	ResolveStream(song *model.Song, quality, cookie string) (string, error)
	Lyrics(song *model.Song, cookie string) (string, error)
}

type neteaseAdapter struct{}

func (neteaseAdapter) Search(query, cookie string) ([]model.Song, error) {
	return netease.New(cookie).Search(query)
}

func (neteaseAdapter) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	return netease.New(cookie).AvailableQualityOptions()
}

func (neteaseAdapter) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	return netease.New(cookie).GetDownloadURLWithQuality(song, quality)
}

func (neteaseAdapter) Lyrics(song *model.Song, cookie string) (string, error) {
	return netease.New(cookie).GetLyrics(song)
}

type qqAdapter struct{}

func (qqAdapter) Search(query, cookie string) ([]model.Song, error) {
	return qq.New(cookie).Search(query)
}

func (qqAdapter) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	if strings.TrimSpace(cookie) == "" {
		return nil, ErrLoginRequired
	}
	return qq.New(cookie).AvailableQualityOptions()
}

func (qqAdapter) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	// music-lib reports no playable QQ stream tier for anonymous requests, so
	// ask for a Cookie instead of returning a misleading empty stream.
	if strings.TrimSpace(cookie) == "" {
		return "", ErrLoginRequired
	}
	return qq.New(cookie).GetDownloadURLWithQuality(song, quality)
}

func (qqAdapter) Lyrics(song *model.Song, cookie string) (string, error) {
	return qq.New(cookie).GetLyrics(song)
}

type kugouAdapter struct{}

func (kugouAdapter) Search(query, cookie string) ([]model.Song, error) {
	return kugou.New(cookie).Search(query)
}

func (kugouAdapter) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	return kugou.New(cookie).AvailableQualityOptions()
}

func (kugouAdapter) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	return kugou.New(cookie).GetDownloadURLWithQuality(song, quality)
}

func (kugouAdapter) Lyrics(song *model.Song, cookie string) (string, error) {
	return kugou.New(cookie).GetLyrics(song)
}

type kuwoAdapter struct{}

func (kuwoAdapter) Search(query, cookie string) ([]model.Song, error) {
	return kuwo.New(cookie).Search(query)
}

func (kuwoAdapter) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	return kuwo.New(cookie).AvailableQualityOptions()
}

func (kuwoAdapter) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	return kuwo.New(cookie).GetDownloadURLWithQuality(song, quality)
}

func (kuwoAdapter) Lyrics(song *model.Song, cookie string) (string, error) {
	return kuwo.New(cookie).GetLyrics(song)
}
