package sources

import (
	"context"
	"errors"
	"strings"

	"github.com/guohuiyuan/music-lib/model"
)

type linkSongParser interface {
	Parse(link string) (*model.Song, error)
}

type linkPlaylistParser interface {
	ParsePlaylist(link string) (*model.Playlist, []model.Song, error)
}

type linkAlbumParser interface {
	ParseAlbum(link string) (*model.Playlist, []model.Song, error)
}

// DetectSource infers the provider from a shared URL. It returns an empty
// source when no known provider domain matches.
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
	case strings.Contains(l, "91q.com"), strings.Contains(l, "taihe.com"), strings.Contains(l, "qianqian.com"):
		return "qianqian", "qianqian"
	case strings.Contains(l, "bilibili.com"), strings.Contains(l, "b23.tv"):
		return "bilibili", "bilibili"
	case strings.Contains(l, "jamendo.com"):
		return "jamendo", "jamendo"
	case strings.Contains(l, "music.apple.com"), strings.Contains(l, "itunes.apple.com"):
		return "apple", "apple"
	case strings.Contains(l, "open.spotify.com"), strings.Contains(l, "spotify.com"):
		return "spotify", "spotify"
	default:
		return "", ""
	}
}

// ParseLink resolves a provider-specific share URL into tracks. If sourceID
// is empty it attempts to detect the provider from the link.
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
	var songs []model.Song
	if provider, ok := source.Provider.(ParseLinkProvider); ok {
		songs, err = runWithContext(ctx, func() ([]model.Song, error) {
			return provider.ParseLink(link, cookie)
		})
	} else {
		client, cok := s.nativeClient(source, cookie)
		if !cok {
			rt.end()
			return nil, ErrUnsupported
		}
		songs, err = runWithContext(ctx, func() ([]model.Song, error) {
			return parseLinkByClient(client, link)
		})
	}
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

func parseLinkByClient(client any, link string) ([]model.Song, error) {
	lower := strings.ToLower(link)
	switch {
	case isPlaylistLink(lower):
		parser, ok := client.(linkPlaylistParser)
		if !ok {
			return nil, ErrUnsupported
		}
		_, songs, err := parser.ParsePlaylist(link)
		return songs, err
	case isAlbumLink(lower) && !hasTrackQuery(lower):
		parser, ok := client.(linkAlbumParser)
		if !ok {
			return nil, ErrUnsupported
		}
		_, songs, err := parser.ParseAlbum(link)
		return songs, err
	default:
		parser, ok := client.(linkSongParser)
		if !ok {
			return nil, ErrUnsupported
		}
		song, err := parser.Parse(link)
		if err != nil {
			return nil, err
		}
		if song == nil {
			return []model.Song{}, nil
		}
		return []model.Song{*song}, nil
	}
}

func isPlaylistLink(lower string) bool {
	for _, marker := range []string{
		"playlist", "songlist", "tracklist", "/dj/", "medialist", "favlist", "season",
	} {
		if strings.Contains(lower, marker) {
			return true
		}
	}
	return false
}

func isAlbumLink(lower string) bool {
	return strings.Contains(lower, "album")
}

// Apple Music shares a single track as an album URL with an `i` query
// parameter; it must go through the song parser, not ParseAlbum.
func hasTrackQuery(lower string) bool {
	return strings.Contains(lower, "?i=") || strings.Contains(lower, "&i=")
}
