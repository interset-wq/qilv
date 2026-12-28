package sources

import (
	"context"
	"errors"
	"fmt"
	"strconv"
	"strings"
	"time"

	"github.com/guohuiyuan/music-lib/bilibili"
	"github.com/guohuiyuan/music-lib/kugou"
	"github.com/guohuiyuan/music-lib/kuwo"
	"github.com/guohuiyuan/music-lib/migu"
	"github.com/guohuiyuan/music-lib/model"
	"github.com/guohuiyuan/music-lib/netease"
	"github.com/guohuiyuan/music-lib/qq"
)

type topListClient interface {
	GetTopLists() ([]model.TopList, error)
	GetTopListSongs(id string) ([]model.Song, error)
}

type playlistClient interface {
	GetPlaylistSongs(id string) ([]model.Song, error)
}

type albumClient interface {
	GetAlbumSongs(id string) ([]model.Song, error)
}

type playlistCategoryClient interface {
	GetPlaylistCategories() ([]model.PlaylistCategory, error)
}
type categoryPlaylistsByPageClient interface {
	GetCategoryPlaylistsByPage(categoryID string, page, limit int) ([]model.Playlist, error)
}
type categoryPlaylistsClient interface {
	GetCategoryPlaylists(categoryID string, limit int) ([]model.Playlist, error)
}

type recommendPlaylistClient interface {
	GetRecommendedPlaylists(limit int) ([]model.Playlist, error)
}

func (s *Service) nativeClient(source Source, cookie string) (any, bool) {
	provider, ok := source.Provider.(nativeProvider)
	if !ok {
		return nil, false
	}
	return provider.nativeClient(cookie), true
}

func (s *Service) TopLists(ctx context.Context, sourceID, cookie string) ([]model.TopList, error) {
	source, ok := s.findSource(sourceID)
	if !ok {
		return nil, osErrSourceNotFound(sourceID)
	}
	client, ok := s.nativeClient(source, cookie)
	if !ok {
		return nil, ErrUnsupported
	}
	ranking, ok := client.(topListClient)
	if !ok {
		return nil, ErrUnsupported
	}
	rt, err := s.beginSourceCall(ctx, source.ID)
	if err != nil {
		return nil, err
	}
	items, err := runWithContext(ctx, func() ([]model.TopList, error) {
		return ranking.GetTopLists()
	})
	rt.end()
	s.noteSourceOutcome(source.ID, err)
	s.recordStatus(source.ID, err)
	if err != nil {
		return nil, err
	}
	if items == nil {
		items = []model.TopList{}
	}
	return items, nil
}

func (s *Service) HotSongs(ctx context.Context, sourceID, cookie string) ([]model.Song, error) {
	lists, err := s.TopLists(ctx, sourceID, cookie)
	if err != nil {
		return nil, err
	}
	if len(lists) == 0 {
		return []model.Song{}, nil
	}
	// Use the first chart as "hot songs" default.
	return s.TopListSongs(ctx, sourceID, lists[0].ID, cookie)
}

func (s *Service) TopListSongs(ctx context.Context, sourceID, topListID, cookie string) ([]model.Song, error) {
	source, ok := s.findSource(sourceID)
	if !ok {
		return nil, osErrSourceNotFound(sourceID)
	}
	topListID = strings.TrimSpace(topListID)
	if topListID == "" {
		return nil, errors.New("top list id is required")
	}
	client, ok := s.nativeClient(source, cookie)
	if !ok {
		return nil, ErrUnsupported
	}
	ranking, ok := client.(topListClient)
	if !ok {
		return nil, ErrUnsupported
	}
	rt, err := s.beginSourceCall(ctx, source.ID)
	if err != nil {
		return nil, err
	}
	songs, err := runWithContext(ctx, func() ([]model.Song, error) {
		return ranking.GetTopListSongs(topListID)
	})
	rt.end()
	s.noteSourceOutcome(source.ID, err)
	s.recordStatus(source.ID, err)
	if err != nil {
		return nil, err
	}
	if songs == nil {
		songs = []model.Song{}
	}
	return songs, nil
}

func (s *Service) PlaylistSongs(ctx context.Context, sourceID, playlistID, cookie string) ([]model.Song, error) {
	source, ok := s.findSource(sourceID)
	if !ok {
		return nil, osErrSourceNotFound(sourceID)
	}
	playlistID = strings.TrimSpace(playlistID)
	if playlistID == "" {
		return nil, errors.New("playlist id is required")
	}
	client, ok := s.nativeClient(source, cookie)
	if !ok {
		return nil, ErrUnsupported
	}
	pl, ok := client.(playlistClient)
	if !ok {
		return nil, ErrUnsupported
	}
	rt, err := s.beginSourceCall(ctx, source.ID)
	if err != nil {
		return nil, err
	}
	songs, err := runWithContext(ctx, func() ([]model.Song, error) {
		return pl.GetPlaylistSongs(playlistID)
	})
	rt.end()
	s.noteSourceOutcome(source.ID, err)
	s.recordStatus(source.ID, err)
	if err != nil {
		return nil, err
	}
	if songs == nil {
		songs = []model.Song{}
	}
	return songs, nil
}

func (s *Service) AlbumSongs(ctx context.Context, sourceID, albumID, cookie string) ([]model.Song, error) {
	source, ok := s.findSource(sourceID)
	if !ok {
		return nil, osErrSourceNotFound(sourceID)
	}
	albumID = strings.TrimSpace(albumID)
	if albumID == "" {
		return nil, errors.New("album id is required")
	}
	client, ok := s.nativeClient(source, cookie)
	if !ok {
		return nil, ErrUnsupported
	}
	al, ok := client.(albumClient)
	if !ok {
		return nil, ErrUnsupported
	}
	rt, err := s.beginSourceCall(ctx, source.ID)
	if err != nil {
		return nil, err
	}
	songs, err := runWithContext(ctx, func() ([]model.Song, error) {
		return al.GetAlbumSongs(albumID)
	})
	rt.end()
	s.noteSourceOutcome(source.ID, err)
	s.recordStatus(source.ID, err)
	if err != nil {
		return nil, err
	}
	if songs == nil {
		songs = []model.Song{}
	}
	return songs, nil
}

const discoverCacheTTL = 2 * time.Minute

func (s *Service) discoverCacheGet(key string) (any, bool) {
	s.mu.RLock()
	entry, ok := s.discoverCache[key]
	s.mu.RUnlock()
	if !ok || time.Now().After(entry.expiresAt) {
		if ok {
			s.mu.Lock()
			delete(s.discoverCache, key)
			s.mu.Unlock()
		}
		return nil, false
	}
	return entry.value, true
}

func (s *Service) discoverCacheSet(key string, value any) {
	s.mu.Lock()
	if s.discoverCache == nil {
		s.discoverCache = map[string]discoverCacheEntry{}
	}
	s.discoverCache[key] = discoverCacheEntry{value: value, expiresAt: time.Now().Add(discoverCacheTTL)}
	s.mu.Unlock()
}

func discoverCacheKey(parts ...string) string {
	return strings.Join(parts, "\x00")
}

func (s *Service) PlaylistCategories(ctx context.Context, sourceID, cookie string) ([]model.PlaylistCategory, error) {
	key := discoverCacheKey("categories", sourceID, cookieFingerprint(cookie))
	if v, ok := s.discoverCacheGet(key); ok {
		if items, ok := v.([]model.PlaylistCategory); ok {
			return items, nil
		}
	}
	source, ok := s.findSource(sourceID)
	if !ok {
		return nil, osErrSourceNotFound(sourceID)
	}
	capability := s.capabilityFor(source)
	if !capability.Category {
		return nil, ErrUnsupported
	}
	rt, err := s.beginSourceCall(ctx, source.ID)
	if err != nil {
		return nil, err
	}
	var items []model.PlaylistCategory
	if provider, ok := source.Provider.(CategoryProvider); ok {
		items, err = runWithContext(ctx, func() ([]model.PlaylistCategory, error) { return provider.PlaylistCategories(cookie) })
	} else {
		client, cok := s.nativeClient(source, cookie)
		if !cok {
			rt.end()
			return nil, ErrUnsupported
		}
		pc, cok := client.(playlistCategoryClient)
		if !cok {
			rt.end()
			return nil, ErrUnsupported
		}
		items, err = runWithContext(ctx, func() ([]model.PlaylistCategory, error) { return pc.GetPlaylistCategories() })
	}
	rt.end()
	s.noteSourceOutcome(source.ID, err)
	s.recordStatus(source.ID, err)
	if err != nil {
		return nil, err
	}
	if items == nil {
		items = []model.PlaylistCategory{}
	}
	s.discoverCacheSet(key, items)
	return items, nil
}

func (s *Service) CategoryPlaylists(ctx context.Context, sourceID, categoryID string, page, limit int, cookie string) ([]model.Playlist, error) {
	if page <= 0 {
		page = 1
	}
	if limit <= 0 {
		limit = 30
	}
	key := discoverCacheKey("category-playlists", sourceID, categoryID, strconv.Itoa(page), strconv.Itoa(limit), cookieFingerprint(cookie))
	if v, ok := s.discoverCacheGet(key); ok {
		if items, ok := v.([]model.Playlist); ok {
			return items, nil
		}
	}
	source, ok := s.findSource(sourceID)
	if !ok {
		return nil, osErrSourceNotFound(sourceID)
	}
	capability := s.capabilityFor(source)
	if !capability.Category {
		return nil, ErrUnsupported
	}
	rt, err := s.beginSourceCall(ctx, source.ID)
	if err != nil {
		return nil, err
	}
	var items []model.Playlist
	if provider, ok := source.Provider.(CategoryProvider); ok {
		items, err = runWithContext(ctx, func() ([]model.Playlist, error) {
			return provider.CategoryPlaylists(categoryID, page, limit, cookie)
		})
	} else {
		client, cok := s.nativeClient(source, cookie)
		if !cok {
			rt.end()
			return nil, ErrUnsupported
		}
		if pc, cok := client.(categoryPlaylistsByPageClient); cok {
			items, err = runWithContext(ctx, func() ([]model.Playlist, error) { return pc.GetCategoryPlaylistsByPage(categoryID, page, limit) })
		} else if pc, cok := client.(categoryPlaylistsClient); cok {
			items, err = runWithContext(ctx, func() ([]model.Playlist, error) { return pc.GetCategoryPlaylists(categoryID, limit) })
		} else {
			rt.end()
			return nil, ErrUnsupported
		}
	}
	rt.end()
	s.noteSourceOutcome(source.ID, err)
	s.recordStatus(source.ID, err)
	if err != nil {
		return nil, err
	}
	if items == nil {
		items = []model.Playlist{}
	}
	s.discoverCacheSet(key, items)
	return items, nil
}

type userPlaylistClient interface {
	GetUserPlaylists(page, limit int) ([]model.Playlist, error)
}

// UserPlaylists lists playlists owned by the authenticated account.
// It requires a provider cookie and is never cached.
func (s *Service) UserPlaylists(ctx context.Context, sourceID string, page, limit int, cookie string) ([]model.Playlist, error) {
	if page <= 0 {
		page = 1
	}
	if limit <= 0 {
		limit = 30
	}
	source, ok := s.findSource(sourceID)
	if !ok {
		return nil, osErrSourceNotFound(sourceID)
	}
	capability := s.capabilityFor(source)
	if !capability.UserPlaylist {
		return nil, ErrUnsupported
	}
	if strings.TrimSpace(cookie) == "" {
		return nil, ErrLoginRequired
	}
	rt, err := s.beginSourceCall(ctx, source.ID)
	if err != nil {
		return nil, err
	}
	var items []model.Playlist
	if provider, ok := source.Provider.(UserPlaylistProvider); ok {
		items, err = runWithContext(ctx, func() ([]model.Playlist, error) {
			return provider.UserPlaylists(cookie)
		})
	} else {
		client, cok := s.nativeClient(source, cookie)
		if !cok {
			rt.end()
			return nil, ErrUnsupported
		}
		uc, cok := client.(userPlaylistClient)
		if !cok {
			rt.end()
			return nil, ErrUnsupported
		}
		items, err = runWithContext(ctx, func() ([]model.Playlist, error) {
			return uc.GetUserPlaylists(page, limit)
		})
	}
	rt.end()
	s.noteSourceOutcome(source.ID, err)
	s.recordStatus(source.ID, err)
	if err != nil {
		return nil, err
	}
	if items == nil {
		items = []model.Playlist{}
	}
	return items, nil
}

func (s *Service) RecommendedPlaylists(ctx context.Context, sourceID string, limit int, cookie string) ([]model.Playlist, error) {
	if limit <= 0 {
		limit = 20
	}
	key := discoverCacheKey("recommended", sourceID, strconv.Itoa(limit), cookieFingerprint(cookie))
	if v, ok := s.discoverCacheGet(key); ok {
		if items, ok := v.([]model.Playlist); ok {
			return items, nil
		}
	}
	source, ok := s.findSource(sourceID)
	if !ok {
		return nil, osErrSourceNotFound(sourceID)
	}
	client, ok := s.nativeClient(source, cookie)
	if !ok {
		return nil, ErrUnsupported
	}
	rec, ok := client.(recommendPlaylistClient)
	if !ok {
		// Fallback: try categories -> first category playlists.
		items, err := s.CategoryPlaylists(ctx, sourceID, "", 1, limit, cookie)
		if err == nil {
			return items, nil
		}
		return nil, ErrUnsupported
	}
	rt, err := s.beginSourceCall(ctx, source.ID)
	if err != nil {
		return nil, err
	}
	items, err := runWithContext(ctx, func() ([]model.Playlist, error) { return rec.GetRecommendedPlaylists(limit) })
	rt.end()
	s.noteSourceOutcome(source.ID, err)
	s.recordStatus(source.ID, err)
	if err != nil {
		return nil, err
	}
	if items == nil {
		items = []model.Playlist{}
	}
	s.discoverCacheSet(key, items)
	return items, nil
}

// DetectSource infers provider from a shared URL. Returns empty source when unknown.
func (s *Service) DetectSource(link string) (string, string) {
	l := strings.ToLower(strings.TrimSpace(link))
	switch {
	case strings.Contains(l, "music.163.com"), strings.Contains(l, "163cn.tv"):
		return "netease", "netease"
	case strings.Contains(l, "y.qq.com"), strings.Contains(l, "qq.com"):
		return "qq", "qq"
	case strings.Contains(l, "5sing"):
		return "fivesing", "fivesing"
	case strings.Contains(l, "kugou.com"):
		return "kugou", "kugou"
	case strings.Contains(l, "kuwo.cn"):
		return "kuwo", "kuwo"
	case strings.Contains(l, "migu.cn"):
		return "migu", "migu"
	case strings.Contains(l, "taihe.com"), strings.Contains(l, "qianqian.com"):
		return "qianqian", "qianqian"
	case strings.Contains(l, "bilibili.com"), strings.Contains(l, "b23.tv"):
		return "bilibili", "bilibili"
	case strings.Contains(l, "jamendo.com"):
		return "jamendo", "jamendo"
	default:
		return "", ""
	}
}

// ParseLink resolves a provider-specific share URL into tracks.
// If sourceID is empty, it attempts to detect the source from the link.
func (s *Service) ParseLink(ctx context.Context, sourceID, link, cookie string) ([]model.Song, error) {
	link = strings.TrimSpace(link)
	if link == "" {
		return nil, errors.New("link is required")
	}
	if strings.TrimSpace(sourceID) == "" {
		if detected, _ := s.DetectSource(link); detected != "" {
			sourceID = detected
		} else {
			return nil, errors.New("could not detect source from link; please select a source")
		}
	}
	source, ok := s.findSource(sourceID)
	if !ok {
		return nil, osErrSourceNotFound(sourceID)
	}
	capability := s.capabilityFor(source)
	if !capability.ParseLink {
		return nil, ErrUnsupported
	}
	rt, err := s.beginSourceCall(ctx, source.ID)
	if err != nil {
		return nil, err
	}
	songs, err := runWithContext(ctx, func() ([]model.Song, error) {
		return parseLinkBySource(source.ID, link)
	})
	rt.end()
	s.noteSourceOutcome(source.ID, err)
	s.recordStatus(source.ID, err)
	if err != nil {
		return nil, err
	}
	if songs == nil {
		songs = []model.Song{}
	}
	return songs, nil
}

func parseLinkBySource(sourceID, link string) ([]model.Song, error) {
	lower := strings.ToLower(link)
	switch sourceID {
	case "netease":
		if strings.Contains(lower, "playlist") {
			_, songs, err := netease.ParsePlaylist(link)
			return songs, err
		}
		if strings.Contains(lower, "album") {
			_, songs, err := netease.ParseAlbum(link)
			return songs, err
		}
		song, err := netease.Parse(link)
		if err != nil {
			return nil, err
		}
		if song == nil {
			return []model.Song{}, nil
		}
		return []model.Song{*song}, nil
	case "qq":
		if strings.Contains(lower, "playlist") || strings.Contains(lower, "details") {
			_, songs, err := qq.ParsePlaylist(link)
			return songs, err
		}
		song, err := qq.Parse(link)
		if err != nil {
			return nil, err
		}
		if song == nil {
			return []model.Song{}, nil
		}
		return []model.Song{*song}, nil
	case "kugou":
		if strings.Contains(lower, "playlist") || strings.Contains(lower, "special") || strings.Contains(lower, "album") {
			_, songs, err := kugou.ParsePlaylist(link)
			return songs, err
		}
		song, err := kugou.Parse(link)
		if err != nil {
			return nil, err
		}
		if song == nil {
			return []model.Song{}, nil
		}
		return []model.Song{*song}, nil
	case "kuwo":
		if strings.Contains(lower, "playlist") {
			_, songs, err := kuwo.ParsePlaylist(link)
			return songs, err
		}
		song, err := kuwo.Parse(link)
		if err != nil {
			return nil, err
		}
		if song == nil {
			return []model.Song{}, nil
		}
		return []model.Song{*song}, nil
	case "migu":
		// migu supports song/playlist parsing via package functions where available.
		song, err := migu.Parse(link)
		if err == nil && song != nil {
			return []model.Song{*song}, nil
		}
		return nil, fmt.Errorf("migu link parse unsupported or failed: %w", ErrUnsupported)
	case "bilibili":
		if strings.Contains(lower, "medialist") || strings.Contains(lower, "favlist") || strings.Contains(lower, "season") {
			_, songs, err := bilibili.ParsePlaylist(link)
			return songs, err
		}
		song, err := bilibili.Parse(link)
		if err != nil {
			return nil, err
		}
		if song == nil {
			return []model.Song{}, nil
		}
		return []model.Song{*song}, nil
	default:
		return nil, ErrUnsupported
	}
}
