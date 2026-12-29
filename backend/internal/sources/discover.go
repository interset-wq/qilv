package sources

import (
	"context"
	"errors"
	"strconv"
	"strings"
	"time"

	"github.com/guohuiyuan/music-lib/model"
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

type hotSongsClient interface {
	GetHotSongs(limit int) ([]model.Song, error)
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
	if !s.capabilityFor(source).Ranking {
		return nil, ErrUnsupported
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
	return s.HotSongsWithLimit(ctx, sourceID, 20, cookie)
}

// HotSongsWithLimit asks the provider's native hot-song endpoint directly.
// It never substitutes a chart list or fabricates popular tracks.
func (s *Service) HotSongsWithLimit(ctx context.Context, sourceID string, limit int, cookie string) ([]model.Song, error) {
	source, ok := s.findSource(sourceID)
	if !ok {
		return nil, osErrSourceNotFound(sourceID)
	}
	if !s.capabilityFor(source).HotSongs {
		return nil, ErrUnsupported
	}
	if limit <= 0 {
		limit = 20
	}
	client, ok := s.nativeClient(source, cookie)
	if !ok {
		return nil, ErrUnsupported
	}
	hot, ok := client.(hotSongsClient)
	if !ok {
		return nil, ErrUnsupported
	}
	rt, err := s.beginSourceCall(ctx, source.ID)
	if err != nil {
		return nil, err
	}
	songs, err := runWithContext(ctx, func() ([]model.Song, error) {
		return hot.GetHotSongs(limit)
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

func (s *Service) TopListSongs(ctx context.Context, sourceID, topListID, cookie string) ([]model.Song, error) {
	source, ok := s.findSource(sourceID)
	if !ok {
		return nil, osErrSourceNotFound(sourceID)
	}
	topListID = strings.TrimSpace(topListID)
	if topListID == "" {
		return nil, errors.New("top list id is required")
	}
	if !s.capabilityFor(source).Ranking {
		return nil, ErrUnsupported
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
	if !s.capabilityFor(source).Playlist {
		return nil, ErrUnsupported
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
	if !s.capabilityFor(source).Album {
		return nil, ErrUnsupported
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
	if !s.capabilityFor(source).Recommended {
		return nil, ErrUnsupported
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
