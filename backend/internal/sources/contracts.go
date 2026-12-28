package sources

import "github.com/guohuiyuan/music-lib/model"

// SearchProvider finds songs for a text query.
type SearchProvider interface {
	Search(query, cookie string) ([]model.Song, error)
}

// ParseLinkProvider resolves a provider-specific share URL into tracks.
type ParseLinkProvider interface {
	ParseLink(link, cookie string) ([]model.Song, error)
}

// AlbumProvider loads an album's tracks. Providers may return playlist-like
// metadata through ParseLink/Playlist; this contract keeps album access explicit.
type AlbumProvider interface {
	AlbumSongs(id, cookie string) ([]model.Song, error)
}

// PlaylistProvider loads a playlist's metadata and tracks.
type PlaylistProvider interface {
	PlaylistSongs(id, cookie string) ([]model.Song, error)
}

// RankingProvider exposes top lists and their songs.
type RankingProvider interface {
	TopLists(cookie string) ([]model.TopList, error)
	TopListSongs(id, cookie string) ([]model.Song, error)
}

// CategoryProvider exposes playlist categories and category results.
type CategoryProvider interface {
	PlaylistCategories(cookie string) ([]model.PlaylistCategory, error)
	CategoryPlaylists(categoryID string, page, limit int, cookie string) ([]model.Playlist, error)
}

// UserPlaylistProvider lists playlists owned by the authenticated account.
type UserPlaylistProvider interface {
	UserPlaylists(cookie string) ([]model.Playlist, error)
}

// LyricsProvider fetches lyrics for a song.
type LyricsProvider interface {
	Lyrics(song *model.Song, cookie string) (string, error)
}

// QualityProvider reports available quality tiers for the current account.
type QualityProvider interface {
	Qualities(cookie string) ([]model.AudioQualityOption, error)
}

// StreamProvider resolves a playable/downloadable stream URL.
type StreamProvider interface {
	ResolveStream(song *model.Song, quality, cookie string) (string, error)
}

// QRLoginProvider supports QR-code login sessions.
type QRLoginProvider interface {
	CreateQRLogin() (*model.QRLoginSession, error)
	CheckQRLogin(key string) (*model.QRLoginResult, error)
}

// AccountStatusProvider reports whether the current credential is valid.
type AccountStatusProvider interface {
	IsVIP(cookie string) (bool, error)
}
