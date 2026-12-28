package sources

import (
	"context"
	"errors"
	"strings"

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

type parseLinkClient interface {
	ParseLink(link string) ([]model.Song, error)
}

// ParseLink resolves a provider-specific share URL into tracks.
func (s *Service) ParseLink(ctx context.Context, sourceID, link, cookie string) ([]model.Song, error) {
	source, ok := s.findSource(sourceID)
	if !ok {
		return nil, osErrSourceNotFound(sourceID)
	}
	capability := s.capabilityFor(source)
	if !capability.ParseLink && source.Provider == nil {
		return nil, ErrUnsupported
	}
	link = strings.TrimSpace(link)
	if link == "" {
		return nil, errors.New("link is required")
	}
	// Prefer explicit adapter contract.
	if provider, ok := source.Provider.(ParseLinkProvider); ok {
		rt, err := s.beginSourceCall(ctx, source.ID)
		if err != nil {
			return nil, err
		}
		songs, err := runWithContext(ctx, func() ([]model.Song, error) {
			return provider.ParseLink(link, cookie)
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
	client, ok := s.nativeClient(source, cookie)
	if !ok {
		return nil, ErrUnsupported
	}
	parser, ok := client.(parseLinkClient)
	if !ok {
		return nil, ErrUnsupported
	}
	rt, err := s.beginSourceCall(ctx, source.ID)
	if err != nil {
		return nil, err
	}
	songs, err := runWithContext(ctx, func() ([]model.Song, error) {
		return parser.ParseLink(link)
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
