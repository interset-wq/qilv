package sources

import (
	"context"
	"errors"
	"strings"
	"testing"

	"github.com/guohuiyuan/music-lib/model"
)

type fakeProvider struct {
	search    func(query, cookie string) ([]model.Song, error)
	qualities func(cookie string) ([]model.AudioQualityOption, error)
	stream    func(song *model.Song, quality, cookie string) (string, error)
	lyrics    func(song *model.Song, cookie string) (string, error)
}

func (f fakeProvider) Search(query, cookie string) ([]model.Song, error) {
	if f.search == nil {
		return nil, errors.New("search not configured")
	}
	return f.search(query, cookie)
}

func (f fakeProvider) Qualities(cookie string) ([]model.AudioQualityOption, error) {
	if f.qualities == nil {
		return nil, errors.New("qualities not configured")
	}
	return f.qualities(cookie)
}

func (f fakeProvider) ResolveStream(song *model.Song, quality, cookie string) (string, error) {
	if f.stream == nil {
		return "", errors.New("stream not configured")
	}
	return f.stream(song, quality, cookie)
}

func (f fakeProvider) Lyrics(song *model.Song, cookie string) (string, error) {
	if f.lyrics == nil {
		return "", errors.New("lyrics not configured")
	}
	return f.lyrics(song, cookie)
}

func fullCapability(id, name string) *Capability {
	return &Capability{
		ID: id, Name: name, Search: true, Metadata: true, Stream: true,
		Download: true, Lyrics: true, ParseLink: true, SearchAlbum: true,
		SearchPlaylist: true, Album: true, Playlist: true, Ranking: true,
		HotSongs: true, Category: true, Recommended: true, UserPlaylist: true,
		QRLogin: true, AccountStatus: true, Login: "cookie-optional",
		Authorization: authorizationNote,
	}
}

func TestCapabilityMatrixListsTruthfulProviderRequirements(t *testing.T) {
	catalog := NewService().Catalog()
	if len(catalog) != 13 {
		t.Fatalf("catalog length = %d, want 13", len(catalog))
	}
	byID := map[string]SourceInfo{}
	for _, info := range catalog {
		byID[info.ID] = info
		c := info.Capabilities
		if !c.Search || !c.Stream || !c.Lyrics {
			t.Fatalf("source %s is missing expected capabilities: %#v", info.ID, c)
		}
		if c.PreviewOnly {
			if c.Download {
				t.Fatalf("preview-only source %s must not advertise download: %#v", info.ID, c)
			}
		} else if !c.Download {
			t.Fatalf("non-preview source %s should support download: %#v", info.ID, c)
		}
		if c.Authorization == "" || c.Login == "" || c.Region == "" {
			t.Fatalf("source %s is missing authorization notes: %#v", info.ID, c)
		}
		if info.Status.State != "unknown" {
			t.Fatalf("source %s initial status = %q", info.ID, info.Status.State)
		}
	}
	if byID["qq"].Capabilities.Login != "cookie-optional" {
		t.Fatalf("qq login requirement = %q", byID["qq"].Capabilities.Login)
	}
	if byID["jamendo"].Capabilities.Login != "none" {
		t.Fatalf("jamendo login requirement = %q", byID["jamendo"].Capabilities.Login)
	}
	for _, id := range []string{"migu", "qianqian", "jamendo", "fivesing", "bilibili", "joox", "soda", "apple", "spotify"} {
		if _, ok := byID[id]; !ok {
			t.Fatalf("missing provider %s", id)
		}
	}
	for _, id := range []string{"soda", "apple", "spotify"} {
		if !byID[id].Capabilities.PreviewOnly {
			t.Fatalf("%s must be previewOnly", id)
		}
	}
	if !strings.Contains(OnlineNotice, "DRM") || !strings.Contains(OnlineNotice, "在线") {
		t.Fatalf("online notice should explain online policy in Chinese: %q", OnlineNotice)
	}
}

func TestSearchWithCredentialsTracksStatusAndPartialFailures(t *testing.T) {
	var seenCookie string
	service := NewWithSources([]Source{
		{ID: "good", Name: "Good", Provider: fakeProvider{search: func(query, cookie string) ([]model.Song, error) {
			seenCookie = cookie
			return []model.Song{{ID: "a", Source: "good"}, {ID: "b", Source: "good"}}, nil
		}}, Capabilities: fullCapability("good", "Good")},
		{ID: "bad", Name: "Bad", Provider: fakeProvider{search: func(query, cookie string) ([]model.Song, error) {
			return nil, errors.New("provider offline")
		}}, Capabilities: fullCapability("bad", "Bad")},
	})
	result := service.SearchWithCredentials(context.Background(), "query", nil, map[string]string{"good": "session=abc"})
	if result.Total != 2 || len(result.Groups) != 2 {
		t.Fatalf("unexpected search result: %#v", result)
	}
	if seenCookie != "session=abc" {
		t.Fatalf("provider cookie = %q", seenCookie)
	}
	if result.Groups[0].Error != "" || result.Groups[1].Error == "" ||
		strings.Contains(result.Groups[1].Error, "provider offline") {
		t.Fatalf("group errors = %#v", result.Groups)
	}
	statuses := map[string]SourceStatus{}
	for _, info := range service.Catalog() {
		statuses[info.ID] = info.Status
	}
	if statuses["good"].State != "online" {
		t.Fatalf("good status = %#v", statuses["good"])
	}
	if statuses["bad"].State != "offline" || statuses["bad"].LastError == "" {
		t.Fatalf("bad status = %#v", statuses["bad"])
	}
}

func TestStreamQualitiesAndLyricsUseAdapterWithoutSilentDowngrade(t *testing.T) {
	var qualitySeen, cookieSeen string
	provider := fakeProvider{
		qualities: func(cookie string) ([]model.AudioQualityOption, error) {
			cookieSeen = cookie
			return []model.AudioQualityOption{{Value: model.AudioQualityHigh, Label: "High", Format: "mp3", Bitrate: 320}}, nil
		},
		stream: func(song *model.Song, quality, cookie string) (string, error) {
			qualitySeen = quality
			cookieSeen = cookie
			song.Ext = "flac"
			return "https://provider.example/stream", nil
		},
		lyrics: func(song *model.Song, cookie string) (string, error) {
			cookieSeen = cookie
			return "[00:00]line", nil
		},
	}
	service := NewWithSources([]Source{
		{ID: "mock", Name: "Mock", Provider: provider, Capabilities: fullCapability("mock", "Mock")},
		{ID: "nos", Name: "No Stream", Capabilities: &Capability{ID: "nos", Name: "No Stream", Search: true}},
	})
	ctx := context.Background()
	options, err := service.Qualities(ctx, "mock", "c=1")
	if err != nil || len(options) != 1 || options[0].Value != model.AudioQualityHigh {
		t.Fatalf("qualities = %#v, err = %v", options, err)
	}
	result, err := service.Stream(ctx, "mock", model.Song{ID: "s1", Name: "Song", Source: "mock"}, "high", "c=2")
	if err != nil {
		t.Fatal(err)
	}
	if qualitySeen != "high" || cookieSeen != "c=2" || result.URL != "https://provider.example/stream" || result.Format != "flac" {
		t.Fatalf("stream result = %#v, quality = %q, cookie = %q", result, qualitySeen, cookieSeen)
	}
	if _, err := service.Stream(ctx, "mock", model.Song{ID: "s1", Source: "mock"}, "bogus", ""); !errors.Is(err, ErrInvalidQuality) {
		t.Fatalf("invalid quality err = %v", err)
	}
	if _, err := service.Stream(ctx, "nos", model.Song{ID: "s1", Source: "nos"}, "auto", ""); !errors.Is(err, ErrUnsupported) {
		t.Fatalf("unsupported stream err = %v", err)
	}
	lyrics, err := service.Lyrics(ctx, "mock", model.Song{ID: "s1", Source: "mock"}, "c=3")
	if err != nil || lyrics != "[00:00]line" || cookieSeen != "c=3" {
		t.Fatalf("lyrics = %q, cookie = %q, err = %v", lyrics, cookieSeen, err)
	}
}

func TestClassifyErrorCoversProviderFailures(t *testing.T) {
	cases := []struct {
		err  error
		code string
	}{
		{ErrOnlineDisabled, "online_not_enabled"},
		{ErrTermsNotAccepted, "terms_not_accepted"},
		{ErrLoginRequired, "login_required"},
		{ErrUnsupported, "capability_unsupported"},
		{ErrInvalidQuality, "invalid_quality"},
		{errors.New("download url not found (might be vip or copyright restricted)"), "provider_restricted"},
		{errors.New("copyright restricted track"), "copyright_restricted"},
		{errors.New("not available in your region"), "region_restricted"},
		{errors.New("vip required for this quality"), "vip_required"},
		{errors.New("qq returned 128 instead of 320 bitrate"), "quality_unavailable"},
		{errors.New("dial tcp: connection refused"), "provider_unavailable"},
		{context.Canceled, "provider_unavailable"},
		{ErrSourceCooldown, "provider_cooldown"},
		{errors.New("too many requests"), "provider_unavailable"},
	}
	for _, tc := range cases {
		code, message := ClassifyError(tc.err)
		if code != tc.code || message == "" {
			t.Errorf("ClassifyError(%v) = %q, %q; want %q", tc.err, code, message, tc.code)
		}
	}
}

func TestQualitiesCacheReusesProviderResult(t *testing.T) {
	calls := 0
	service := NewWithSources([]Source{{
		ID: "mock", Name: "Mock", Capabilities: fullCapability("mock", "Mock"),
		Provider: fakeProvider{qualities: func(cookie string) ([]model.AudioQualityOption, error) {
			calls++
			return []model.AudioQualityOption{{Value: model.AudioQualityStandard, Label: "Standard"}}, nil
		}},
	}})
	ctx := context.Background()
	first, err := service.Qualities(ctx, "mock", "cookie-a")
	if err != nil {
		t.Fatal(err)
	}
	second, err := service.Qualities(ctx, "mock", "cookie-a")
	if err != nil {
		t.Fatal(err)
	}
	if calls != 1 {
		t.Fatalf("qualities calls = %d, want 1", calls)
	}
	if len(first) != 1 || len(second) != 1 || second[0].Value != first[0].Value {
		t.Fatalf("cached qualities mismatch: first=%#v second=%#v", first, second)
	}
	if _, err := service.Qualities(ctx, "mock", "cookie-b"); err != nil {
		t.Fatal(err)
	}
	if calls != 2 {
		t.Fatalf("qualities calls after cookie change = %d, want 2", calls)
	}
}

func TestCooldownBlocksAfterRepeatedProviderFailures(t *testing.T) {
	calls := 0
	service := NewWithSources([]Source{{
		ID: "flaky", Name: "Flaky", Capabilities: fullCapability("flaky", "Flaky"),
		Provider: fakeProvider{stream: func(song *model.Song, quality, cookie string) (string, error) {
			calls++
			return "", errors.New("connection refused")
		}},
	}})
	ctx := context.Background()
	for i := 0; i < cooldownFailureThreshold; i++ {
		_, err := service.Stream(ctx, "flaky", model.Song{ID: "1", Source: "flaky"}, "auto", "")
		if err == nil {
			t.Fatal("expected failure")
		}
	}
	_, err := service.Stream(ctx, "flaky", model.Song{ID: "1", Source: "flaky"}, "auto", "")
	if !errors.Is(err, ErrSourceCooldown) {
		t.Fatalf("expected cooldown error, got %v", err)
	}
	if calls != cooldownFailureThreshold {
		t.Fatalf("provider calls = %d, want %d", calls, cooldownFailureThreshold)
	}
	status := service.statusFor("flaky")
	if status.State != "cooldown" || status.CooldownUntil == "" {
		t.Fatalf("status = %#v, want cooldown", status)
	}
	code, message := ClassifyError(err)
	if code != "provider_cooldown" || message == "" {
		t.Fatalf("classify cooldown = %q %q", code, message)
	}
}

func TestCatalogExposesTruthfulMusicLibCapabilities(t *testing.T) {
	service := NewService()
	byID := map[string]SourceInfo{}
	for _, info := range service.Catalog() {
		byID[info.ID] = info
	}
	expected := map[string]map[string]bool{
		"netease":  {"ParseLink": true, "SearchAlbum": true, "SearchPlaylist": true, "Album": true, "Playlist": true, "Ranking": true, "HotSongs": true, "Category": true, "Recommended": true, "UserPlaylist": true, "QRLogin": true, "AccountStatus": true},
		"qq":       {"ParseLink": true, "SearchAlbum": true, "SearchPlaylist": true, "Album": true, "Playlist": true, "Ranking": true, "HotSongs": true, "Category": true, "Recommended": true, "UserPlaylist": true, "QRLogin": true, "AccountStatus": true},
		"kugou":    {"ParseLink": true, "SearchAlbum": true, "SearchPlaylist": true, "Album": true, "Playlist": true, "Ranking": true, "HotSongs": true, "Category": true, "Recommended": true, "UserPlaylist": true, "QRLogin": true, "AccountStatus": true},
		"kuwo":     {"ParseLink": true, "SearchAlbum": true, "SearchPlaylist": true, "Album": true, "Playlist": true, "Ranking": true, "HotSongs": true, "Category": true, "Recommended": true, "UserPlaylist": false, "QRLogin": false, "AccountStatus": false},
		"migu":     {"ParseLink": true, "SearchAlbum": true, "SearchPlaylist": true, "Album": true, "Playlist": true, "Ranking": true, "HotSongs": true, "Category": true, "Recommended": false, "UserPlaylist": false, "QRLogin": false, "AccountStatus": false},
		"qianqian": {"ParseLink": true, "SearchAlbum": true, "SearchPlaylist": true, "Album": true, "Playlist": true, "Ranking": false, "HotSongs": false, "Category": true, "Recommended": false, "UserPlaylist": false, "QRLogin": false, "AccountStatus": false},
		"jamendo":  {"ParseLink": true, "SearchAlbum": true, "SearchPlaylist": true, "Album": true, "Playlist": true, "Ranking": false, "HotSongs": false, "Category": false, "Recommended": false, "UserPlaylist": false, "QRLogin": false, "AccountStatus": false},
		"fivesing": {"ParseLink": true, "SearchAlbum": false, "SearchPlaylist": true, "Album": false, "Playlist": true, "Ranking": false, "HotSongs": false, "Category": false, "Recommended": false, "UserPlaylist": false, "QRLogin": false, "AccountStatus": false},
		"bilibili": {"ParseLink": true, "SearchAlbum": false, "SearchPlaylist": true, "Album": false, "Playlist": true, "Ranking": false, "HotSongs": false, "Category": false, "Recommended": false, "UserPlaylist": false, "QRLogin": true, "AccountStatus": true},
		"joox":     {"ParseLink": true, "SearchAlbum": true, "SearchPlaylist": true, "Album": true, "Playlist": true, "Ranking": false, "HotSongs": false, "Category": true, "Recommended": false, "UserPlaylist": false, "QRLogin": false, "AccountStatus": false},
		"soda":     {"ParseLink": true, "SearchAlbum": true, "SearchPlaylist": true, "Album": true, "Playlist": true, "Ranking": true, "HotSongs": true, "Category": true, "Recommended": false, "UserPlaylist": true, "QRLogin": false, "AccountStatus": false},
		"apple":    {"ParseLink": true, "SearchAlbum": true, "SearchPlaylist": true, "Album": true, "Playlist": true, "Ranking": true, "HotSongs": true, "Category": true, "Recommended": false, "UserPlaylist": false, "QRLogin": false, "AccountStatus": false},
		"spotify":  {"ParseLink": true, "SearchAlbum": true, "SearchPlaylist": true, "Album": true, "Playlist": true, "Ranking": true, "HotSongs": true, "Category": true, "Recommended": true, "UserPlaylist": true, "QRLogin": false, "AccountStatus": false},
	}
	get := func(c Capability, field string) bool {
		switch field {
		case "ParseLink":
			return c.ParseLink
		case "SearchAlbum":
			return c.SearchAlbum
		case "SearchPlaylist":
			return c.SearchPlaylist
		case "Album":
			return c.Album
		case "Playlist":
			return c.Playlist
		case "Ranking":
			return c.Ranking
		case "HotSongs":
			return c.HotSongs
		case "Category":
			return c.Category
		case "Recommended":
			return c.Recommended
		case "UserPlaylist":
			return c.UserPlaylist
		case "QRLogin":
			return c.QRLogin
		case "AccountStatus":
			return c.AccountStatus
		}
		return false
	}
	for id, fields := range expected {
		info, ok := byID[id]
		if !ok {
			t.Fatalf("missing provider %s", id)
		}
		for field, want := range fields {
			if got := get(info.Capabilities, field); got != want {
				t.Fatalf("%s capability %s = %v, want %v", id, field, got, want)
			}
		}
	}
	for _, id := range []string{"soda", "apple", "spotify"} {
		if byID[id].Capabilities.Download {
			t.Fatalf("preview-only source %s must not advertise download", id)
		}
	}
}

func TestQualitiesCacheNotStoredOnErrorAndCanBeInvalidated(t *testing.T) {
	calls := 0
	fail := true
	service := NewWithSources([]Source{{
		ID: "mock", Name: "Mock", Capabilities: fullCapability("mock", "Mock"),
		Provider: fakeProvider{qualities: func(cookie string) ([]model.AudioQualityOption, error) {
			calls++
			if fail {
				return nil, errors.New("temporary")
			}
			return []model.AudioQualityOption{{Value: model.AudioQualityStandard, Label: "Standard"}}, nil
		}},
	}})
	ctx := context.Background()
	if _, err := service.Qualities(ctx, "mock", "c"); err == nil {
		t.Fatal("expected error")
	}
	fail = false
	if _, err := service.Qualities(ctx, "mock", "c"); err != nil {
		t.Fatal(err)
	}
	if _, err := service.Qualities(ctx, "mock", "c"); err != nil {
		t.Fatal(err)
	}
	if calls != 2 {
		t.Fatalf("calls=%d want 2 (error not cached, then cached)", calls)
	}
	service.invalidateQualityCache("mock")
	if _, err := service.Qualities(ctx, "mock", "c"); err != nil {
		t.Fatal(err)
	}
	if calls != 3 {
		t.Fatalf("calls after invalidate=%d want 3", calls)
	}
}

func TestBilibiliStreamIncludesCDNHeaders(t *testing.T) {
	service := NewWithSources([]Source{{
		ID: "bilibili", Name: "Bilibili",
		Provider: fakeProvider{stream: func(song *model.Song, quality, cookie string) (string, error) {
			return "https://cdn.example/audio.m4s", nil
		}},
		Capabilities: &Capability{
			ID: "bilibili", Name: "Bilibili", Stream: true,
			Login: "cookie-optional", Authorization: authorizationNote,
		},
	}})
	result, err := service.Stream(context.Background(), "bilibili", model.Song{ID: "BV1|1", Source: "bilibili"}, "auto", "")
	if err != nil {
		t.Fatalf("stream failed: %v", err)
	}
	if result.Headers["Referer"] != "https://www.bilibili.com/" ||
		result.Headers["User-Agent"] == "" {
		t.Fatalf("bilibili stream headers = %#v", result.Headers)
	}
}

func TestPreviewOnlySourceRejectsFullQuality(t *testing.T) {
	service := NewWithSources([]Source{{
		ID: "apple", Name: "Apple Music", Provider: fakeProvider{stream: func(song *model.Song, quality, cookie string) (string, error) {
			return "https://preview.example/a.m4a", nil
		}}, Capabilities: &Capability{ID: "apple", Name: "Apple Music", Search: true, Metadata: true, Stream: true, Lyrics: true, PreviewOnly: true, Authorization: "preview only"},
	}})
	_, err := service.Stream(context.Background(), "apple", model.Song{ID: "1", Source: "apple"}, "high", "")
	code, _ := ClassifyError(err)
	if code != "preview_only" {
		t.Fatalf("expected preview_only, got %q err=%v", code, err)
	}
	res, err := service.Stream(context.Background(), "apple", model.Song{ID: "1", Source: "apple"}, "preview", "")
	if err != nil {
		t.Fatalf("preview stream failed: %v", err)
	}
	if res.Quality != "preview" || res.URL == "" {
		t.Fatalf("unexpected preview result: %#v", res)
	}
}

func TestStreamFormatUsesURLSuffixOverCatalogHint(t *testing.T) {
	cases := []struct {
		name   string
		song   model.Song
		stream string
		want   string
	}{
		{
			name:   "qq ogg URL without catalog suffix",
			song:   model.Song{ID: "q1", Source: "mock"},
			stream: "https://ws.stream.qqmusic.qq.com/O801q1q1.ogg?vkey=abc",
			want:   "ogg",
		},
		{
			name:   "URL suffix overrides generic mp3 hint",
			song:   model.Song{ID: "q2", Source: "mock", Ext: "mp3"},
			stream: "https://provider.example/audio/track.ogg?token=1",
			want:   "ogg",
		},
		{
			name:   "extensionless URL falls back to catalog suffix",
			song:   model.Song{ID: "q3", Source: "mock", Ext: ".flac"},
			stream: "https://provider.example/stream",
			want:   "flac",
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			provider := fakeProvider{
				stream: func(song *model.Song, quality, cookie string) (string, error) {
					return tc.stream, nil
				},
			}
			service := NewWithSources([]Source{
				{ID: "mock", Name: "Mock", Provider: provider, Capabilities: fullCapability("mock", "Mock")},
			})
			result, err := service.Stream(context.Background(), "mock", tc.song, "auto", "")
			if err != nil {
				t.Fatal(err)
			}
			if result.Format != tc.want {
				t.Fatalf("format = %q, want %q", result.Format, tc.want)
			}
		})
	}
}
