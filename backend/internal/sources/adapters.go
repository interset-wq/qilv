package sources

import (
	"strings"
	"sync"

	"github.com/guohuiyuan/music-lib/apple"
	"github.com/guohuiyuan/music-lib/bilibili"
	"github.com/guohuiyuan/music-lib/fivesing"
	"github.com/guohuiyuan/music-lib/jamendo"
	"github.com/guohuiyuan/music-lib/joox"
	"github.com/guohuiyuan/music-lib/kugou"
	"github.com/guohuiyuan/music-lib/kuwo"
	"github.com/guohuiyuan/music-lib/migu"
	"github.com/guohuiyuan/music-lib/model"
	"github.com/guohuiyuan/music-lib/netease"
	"github.com/guohuiyuan/music-lib/qianqian"
	"github.com/guohuiyuan/music-lib/qq"
	"github.com/guohuiyuan/music-lib/soda"
	"github.com/guohuiyuan/music-lib/spotify"
)

// Provider hides every music-lib package behind one adapter contract. Each
// adapter reports real provider behaviour and never fabricates streams.
type Provider interface {
	Search(query, cookie string) ([]model.Song, error)
	Qualities(cookie string) ([]model.AudioQualityOption, error)
	ResolveStream(song *model.Song, quality, cookie string) (string, error)
	Lyrics(song *model.Song, cookie string) (string, error)
}

// nativeProvider exposes the underlying music-lib client for optional
// capability checks. The returned value is a per-cookie cached client.
type nativeProvider interface {
	nativeClient(cookie string) any
}

type neteaseAdapter struct {
	mu      sync.Mutex
	clients map[string]*netease.Netease
}

func (a *neteaseAdapter) client(cookie string) *netease.Netease {
	key := cookieFingerprint(cookie)
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.clients == nil {
		a.clients = map[string]*netease.Netease{}
	}
	if client, ok := a.clients[key]; ok {
		return client
	}
	client := netease.New(cookie)
	a.clients[key] = client
	return client
}

func (a *neteaseAdapter) Search(query, cookie string) ([]model.Song, error) {
	return a.client(cookie).Search(query)
}

func (a *neteaseAdapter) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	return a.client(cookie).AvailableQualityOptions()
}

func (a *neteaseAdapter) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	return a.client(cookie).GetDownloadURLWithQuality(song, quality)
}

func (a *neteaseAdapter) Lyrics(song *model.Song, cookie string) (string, error) {
	return a.client(cookie).GetLyrics(song)
}

func (a *neteaseAdapter) nativeClient(cookie string) any { return a.client(cookie) }

type qqAdapter struct {
	mu      sync.Mutex
	clients map[string]*qq.QQ
}

func (a *qqAdapter) client(cookie string) *qq.QQ {
	key := cookieFingerprint(cookie)
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.clients == nil {
		a.clients = map[string]*qq.QQ{}
	}
	if client, ok := a.clients[key]; ok {
		return client
	}
	client := qq.New(cookie)
	a.clients[key] = client
	return client
}

func (a *qqAdapter) Search(query, cookie string) ([]model.Song, error) {
	return a.client(cookie).Search(query)
}

func (a *qqAdapter) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	if strings.TrimSpace(cookie) == "" {
		return nil, ErrLoginRequired
	}
	return a.client(cookie).AvailableQualityOptions()
}

func (a *qqAdapter) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	// music-lib reports no playable QQ stream tier for anonymous requests, so
	// ask for a Cookie instead of returning a misleading empty stream.
	if strings.TrimSpace(cookie) == "" {
		return "", ErrLoginRequired
	}
	return a.client(cookie).GetDownloadURLWithQuality(song, quality)
}

func (a *qqAdapter) Lyrics(song *model.Song, cookie string) (string, error) {
	return a.client(cookie).GetLyrics(song)
}

func (a *qqAdapter) nativeClient(cookie string) any { return a.client(cookie) }

type kugouAdapter struct {
	mu      sync.Mutex
	clients map[string]*kugou.Kugou
}

func (a *kugouAdapter) client(cookie string) *kugou.Kugou {
	key := cookieFingerprint(cookie)
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.clients == nil {
		a.clients = map[string]*kugou.Kugou{}
	}
	if client, ok := a.clients[key]; ok {
		return client
	}
	client := kugou.New(cookie)
	a.clients[key] = client
	return client
}

func (a *kugouAdapter) Search(query, cookie string) ([]model.Song, error) {
	return a.client(cookie).Search(query)
}

func (a *kugouAdapter) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	return a.client(cookie).AvailableQualityOptions()
}

func (a *kugouAdapter) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	return a.client(cookie).GetDownloadURLWithQuality(song, quality)
}

func (a *kugouAdapter) Lyrics(song *model.Song, cookie string) (string, error) {
	return a.client(cookie).GetLyrics(song)
}

func (a *kugouAdapter) nativeClient(cookie string) any { return a.client(cookie) }

type kuwoAdapter struct {
	mu      sync.Mutex
	clients map[string]*kuwo.Kuwo
}

func (a *kuwoAdapter) client(cookie string) *kuwo.Kuwo {
	key := cookieFingerprint(cookie)
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.clients == nil {
		a.clients = map[string]*kuwo.Kuwo{}
	}
	if client, ok := a.clients[key]; ok {
		return client
	}
	client := kuwo.New(cookie)
	a.clients[key] = client
	return client
}

func (a *kuwoAdapter) Search(query, cookie string) ([]model.Song, error) {
	return a.client(cookie).Search(query)
}

func (a *kuwoAdapter) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	return a.client(cookie).AvailableQualityOptions()
}

func (a *kuwoAdapter) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	return a.client(cookie).GetDownloadURLWithQuality(song, quality)
}

func (a *kuwoAdapter) Lyrics(song *model.Song, cookie string) (string, error) {
	return a.client(cookie).GetLyrics(song)
}

func (a *kuwoAdapter) nativeClient(cookie string) any { return a.client(cookie) }

type miguAdapter struct {
	mu      sync.Mutex
	clients map[string]*migu.Migu
}

func (a *miguAdapter) client(cookie string) *migu.Migu {
	key := cookieFingerprint(cookie)
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.clients == nil {
		a.clients = map[string]*migu.Migu{}
	}
	if client, ok := a.clients[key]; ok {
		return client
	}
	client := migu.New(cookie)
	a.clients[key] = client
	return client
}

func (a *miguAdapter) Search(query, cookie string) ([]model.Song, error) {
	return a.client(cookie).Search(query)
}

func (a *miguAdapter) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	return a.client(cookie).AvailableQualityOptions()
}

func (a *miguAdapter) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	return a.client(cookie).GetDownloadURLWithQuality(song, quality)
}

func (a *miguAdapter) Lyrics(song *model.Song, cookie string) (string, error) {
	return a.client(cookie).GetLyrics(song)
}

func (a *miguAdapter) nativeClient(cookie string) any { return a.client(cookie) }

type qianqianAdapter struct {
	mu      sync.Mutex
	clients map[string]*qianqian.Qianqian
}

func (a *qianqianAdapter) client(cookie string) *qianqian.Qianqian {
	key := cookieFingerprint(cookie)
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.clients == nil {
		a.clients = map[string]*qianqian.Qianqian{}
	}
	if client, ok := a.clients[key]; ok {
		return client
	}
	client := qianqian.New(cookie)
	a.clients[key] = client
	return client
}

func (a *qianqianAdapter) Search(query, cookie string) ([]model.Song, error) {
	return a.client(cookie).Search(query)
}

func (a *qianqianAdapter) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	return a.client(cookie).AvailableQualityOptions()
}

func (a *qianqianAdapter) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	return a.client(cookie).GetDownloadURLWithQuality(song, quality)
}

func (a *qianqianAdapter) Lyrics(song *model.Song, cookie string) (string, error) {
	return a.client(cookie).GetLyrics(song)
}

func (a *qianqianAdapter) nativeClient(cookie string) any { return a.client(cookie) }

type jamendoAdapter struct {
	mu      sync.Mutex
	clients map[string]*jamendo.Jamendo
}

func (a *jamendoAdapter) client(cookie string) *jamendo.Jamendo {
	key := cookieFingerprint(cookie)
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.clients == nil {
		a.clients = map[string]*jamendo.Jamendo{}
	}
	if client, ok := a.clients[key]; ok {
		return client
	}
	client := jamendo.New(cookie)
	a.clients[key] = client
	return client
}

func (a *jamendoAdapter) Search(query, cookie string) ([]model.Song, error) {
	return a.client(cookie).Search(query)
}

func (a *jamendoAdapter) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	return a.client(cookie).AvailableQualityOptions()
}

func (a *jamendoAdapter) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	return a.client(cookie).GetDownloadURLWithQuality(song, quality)
}

func (a *jamendoAdapter) Lyrics(song *model.Song, cookie string) (string, error) {
	return a.client(cookie).GetLyrics(song)
}

func (a *jamendoAdapter) nativeClient(cookie string) any { return a.client(cookie) }

type fivesingAdapter struct {
	mu      sync.Mutex
	clients map[string]*fivesing.Fivesing
}

func (a *fivesingAdapter) client(cookie string) *fivesing.Fivesing {
	key := cookieFingerprint(cookie)
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.clients == nil {
		a.clients = map[string]*fivesing.Fivesing{}
	}
	if client, ok := a.clients[key]; ok {
		return client
	}
	client := fivesing.New(cookie)
	a.clients[key] = client
	return client
}

func (a *fivesingAdapter) Search(query, cookie string) ([]model.Song, error) {
	return a.client(cookie).Search(query)
}

func (a *fivesingAdapter) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	return a.client(cookie).AvailableQualityOptions()
}

func (a *fivesingAdapter) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	return a.client(cookie).GetDownloadURLWithQuality(song, quality)
}

func (a *fivesingAdapter) Lyrics(song *model.Song, cookie string) (string, error) {
	return a.client(cookie).GetLyrics(song)
}

func (a *fivesingAdapter) nativeClient(cookie string) any { return a.client(cookie) }

type bilibiliAdapter struct {
	mu      sync.Mutex
	clients map[string]*bilibili.Bilibili
}

func (a *bilibiliAdapter) client(cookie string) *bilibili.Bilibili {
	key := cookieFingerprint(cookie)
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.clients == nil {
		a.clients = map[string]*bilibili.Bilibili{}
	}
	if client, ok := a.clients[key]; ok {
		return client
	}
	client := bilibili.New(cookie)
	a.clients[key] = client
	return client
}

func (a *bilibiliAdapter) Search(query, cookie string) ([]model.Song, error) {
	return a.client(cookie).Search(query)
}

func (a *bilibiliAdapter) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	return a.client(cookie).AvailableQualityOptions()
}

func (a *bilibiliAdapter) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	return a.client(cookie).GetDownloadURLWithQuality(song, quality)
}

func (a *bilibiliAdapter) Lyrics(song *model.Song, cookie string) (string, error) {
	return a.client(cookie).GetLyrics(song)
}

func (a *bilibiliAdapter) nativeClient(cookie string) any { return a.client(cookie) }

type appleAdapter struct {
	mu      sync.Mutex
	clients map[string]*apple.Apple
}

func (a *appleAdapter) client(cookie string) *apple.Apple {
	key := cookieFingerprint(cookie)
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.clients == nil {
		a.clients = map[string]*apple.Apple{}
	}
	if client, ok := a.clients[key]; ok {
		return client
	}
	client := apple.New(cookie)
	a.clients[key] = client
	return client
}
func (a *appleAdapter) Search(query, cookie string) ([]model.Song, error) {
	return a.client(cookie).Search(query)
}
func (a *appleAdapter) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	return a.client(cookie).AvailableQualityOptions()
}
func (a *appleAdapter) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	return a.client(cookie).GetDownloadURL(song)
}
func (a *appleAdapter) Lyrics(song *model.Song, cookie string) (string, error) {
	return a.client(cookie).GetLyrics(song)
}
func (a *appleAdapter) nativeClient(cookie string) any { return a.client(cookie) }

type spotifyAdapter struct {
	mu      sync.Mutex
	clients map[string]*spotify.Spotify
}

func (a *spotifyAdapter) client(cookie string) *spotify.Spotify {
	key := cookieFingerprint(cookie)
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.clients == nil {
		a.clients = map[string]*spotify.Spotify{}
	}
	if client, ok := a.clients[key]; ok {
		return client
	}
	client := spotify.New(cookie)
	a.clients[key] = client
	return client
}
func (a *spotifyAdapter) Search(query, cookie string) ([]model.Song, error) {
	return a.client(cookie).Search(query)
}
func (a *spotifyAdapter) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	return a.client(cookie).AvailableQualityOptions()
}
func (a *spotifyAdapter) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	return a.client(cookie).GetDownloadURL(song)
}
func (a *spotifyAdapter) Lyrics(song *model.Song, cookie string) (string, error) {
	return a.client(cookie).GetLyrics(song)
}
func (a *spotifyAdapter) nativeClient(cookie string) any { return a.client(cookie) }

type jooxAdapter struct {
	mu      sync.Mutex
	clients map[string]*joox.Joox
}

func (a *jooxAdapter) client(cookie string) *joox.Joox {
	key := cookieFingerprint(cookie)
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.clients == nil {
		a.clients = map[string]*joox.Joox{}
	}
	if client, ok := a.clients[key]; ok {
		return client
	}
	client := joox.New(cookie)
	a.clients[key] = client
	return client
}
func (a *jooxAdapter) Search(query, cookie string) ([]model.Song, error) {
	return a.client(cookie).Search(query)
}
func (a *jooxAdapter) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	return a.client(cookie).AvailableQualityOptions()
}
func (a *jooxAdapter) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	return a.client(cookie).GetDownloadURLWithQuality(song, quality)
}
func (a *jooxAdapter) Lyrics(song *model.Song, cookie string) (string, error) {
	return a.client(cookie).GetLyrics(song)
}
func (a *jooxAdapter) nativeClient(cookie string) any { return a.client(cookie) }

type sodaAdapter struct {
	mu      sync.Mutex
	clients map[string]*soda.Soda
}

func (a *sodaAdapter) client(cookie string) *soda.Soda {
	key := cookieFingerprint(cookie)
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.clients == nil {
		a.clients = map[string]*soda.Soda{}
	}
	if client, ok := a.clients[key]; ok {
		return client
	}
	client := soda.New(cookie)
	a.clients[key] = client
	return client
}
func (a *sodaAdapter) Search(query, cookie string) ([]model.Song, error) {
	return a.client(cookie).Search(query)
}
func (a *sodaAdapter) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	return a.client(cookie).AvailableQualityOptions()
}
func (a *sodaAdapter) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	return a.client(cookie).GetDownloadURLWithQuality(song, quality)
}
func (a *sodaAdapter) Lyrics(song *model.Song, cookie string) (string, error) {
	return a.client(cookie).GetLyrics(song)
}
func (a *sodaAdapter) nativeClient(cookie string) any { return a.client(cookie) }
