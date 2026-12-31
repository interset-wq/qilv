package sources

import (
	"context"
	"errors"
	"strings"

	"github.com/guohuiyuan/music-lib/model"
)

const (
	LinkKindSong     = "song"
	LinkKindPlaylist = "playlist"
	LinkKindAlbum    = "album"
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

// ParsedLink keeps both provider collection metadata and its tracks. The
// Playlist field is populated only when the provider returned one (playlist
// or album links); song links leave it nil.
type ParsedLink struct {
	Source   string          `json:"source"`
	Kind     string          `json:"kind"`
	Playlist *model.Playlist `json:"playlist,omitempty"`
	Songs    []model.Song    `json:"songs"`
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
	case strings.Contains(l, "joox.com"):
		return "joox", "joox"
	case strings.Contains(l, "qishui.douyin.com"), strings.Contains(l, "qishui.com"), strings.Contains(l, "luna.douyin.com"):
		return "soda", "soda"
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
	parsed, err := s.ParseLinkDetailed(ctx, sourceID, link, cookie)
	if err != nil {
		return nil, err
	}
	return parsed.Songs, nil
}

// ParseLinkDetailed resolves a share URL while preserving collection metadata
// returned by music-lib playlist and album parsers.
func (s *Service) ParseLinkDetailed(ctx context.Context, sourceID, link, cookie string) (*ParsedLink, error) {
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
	parsed := &ParsedLink{Source: source.ID, Kind: linkKind(link), Songs: []model.Song{}}
	if provider, ok := source.Provider.(ParseLinkProvider); ok {
		songs, parseErr := runWithContext(ctx, func() ([]model.Song, error) {
			return provider.ParseLink(link, cookie)
		})
		parsed.Songs = songs
		err = parseErr
	} else {
		client, cok := s.nativeClient(source, cookie)
		if !cok {
			rt.end()
			return nil, ErrUnsupported
		}
		type clientParse struct {
			playlist *model.Playlist
			songs    []model.Song
		}
		result, parseErr := runWithContext(ctx, func() (clientParse, error) {
			playlist, songs, parseErr := parseLinkByClient(client, link)
			return clientParse{playlist: playlist, songs: songs}, parseErr
		})
		parsed.Playlist = result.playlist
		parsed.Songs = result.songs
		err = parseErr
	}
	rt.end()
	s.noteSourceOutcome(source.ID, err)
	s.recordStatus(source.ID, err)
	if err != nil {
		return nil, err
	}
	if parsed.Songs == nil {
		parsed.Songs = []model.Song{}
	}
	if parsed.Playlist != nil && strings.TrimSpace(parsed.Playlist.Source) == "" {
		parsed.Playlist.Source = source.ID
	}
	return parsed, nil
}

func parseLinkByClient(client any, link string) (*model.Playlist, []model.Song, error) {
	switch linkKind(link) {
	case LinkKindPlaylist:
		parser, ok := client.(linkPlaylistParser)
		if !ok {
			return nil, nil, ErrUnsupported
		}
		return parser.ParsePlaylist(link)
	case LinkKindAlbum:
		parser, ok := client.(linkAlbumParser)
		if !ok {
			return nil, nil, ErrUnsupported
		}
		return parser.ParseAlbum(link)
	default:
		parser, ok := client.(linkSongParser)
		if !ok {
			return nil, nil, ErrUnsupported
		}
		song, err := parser.Parse(link)
		if err != nil {
			return nil, nil, err
		}
		if song == nil {
			return nil, []model.Song{}, nil
		}
		return nil, []model.Song{*song}, nil
	}
}

func linkKind(link string) string {
	lower := strings.ToLower(link)
	switch {
	case isPlaylistLink(lower):
		return LinkKindPlaylist
	case isAlbumLink(lower) && !hasTrackQuery(lower):
		return LinkKindAlbum
	default:
		return LinkKindSong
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
