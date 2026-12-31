// Package playlist defines QILV's unified playlist domain model. Local
// playlists, the playback queue, favorites, recent tracks, provider
// playlists, albums, charts, artist pages, and search result lists all use
// this aggregate shape.
package playlist

import (
	"strconv"
	"strings"

	"github.com/guohuiyuan/music-lib/model"
	"github.com/interset-wq/qilv/backend/internal/storage"
)

// Kind classifies a playlist-like collection by origin and behavior.
type Kind string

const (
	KindLocal          Kind = "local"
	KindQueue          Kind = "queue"
	KindFavorites      Kind = "favorites"
	KindRecent         Kind = "recent"
	KindAllTracks      Kind = "allTracks"
	KindRemotePlaylist Kind = "remotePlaylist"
	KindAlbum          Kind = "album"
	KindChart          Kind = "chart"
	KindArtist         Kind = "artist"
	KindSearch         Kind = "search"
)

// Label returns the user-facing label for a playlist kind.
func (k Kind) Label() string {
	switch k {
	case KindLocal:
		return "本地歌单"
	case KindQueue:
		return "播放队列"
	case KindFavorites:
		return "收藏"
	case KindRecent:
		return "最近播放"
	case KindAllTracks:
		return "全部歌曲"
	case KindRemotePlaylist:
		return "在线歌单"
	case KindAlbum:
		return "专辑"
	case KindChart:
		return "榜单"
	case KindArtist:
		return "歌手"
	case KindSearch:
		return "搜索"
	default:
		return string(k)
	}
}

// SourceRef describes how a non-persistent playlist is resolved or refreshed.
type SourceRef struct {
	SourceID     string   `json:"sourceId,omitempty"`
	CollectionID string   `json:"collectionId,omitempty"`
	Query        string   `json:"query,omitempty"`
	Album        bool     `json:"album,omitempty"`
	SourceIDs    []string `json:"sourceIds,omitempty"`
}

// HasCollection reports whether the reference points to a provider collection.
func (r SourceRef) HasCollection() bool {
	return r.SourceID != "" && r.CollectionID != ""
}

// Capabilities describes which operations a playlist supports.
type Capabilities struct {
	CanPlay     bool `json:"canPlay"`
	CanShuffle  bool `json:"canShuffle"`
	CanEdit     bool `json:"canEdit"`
	CanRefresh  bool `json:"canRefresh"`
	CanImport   bool `json:"canImport"`
	CanDownload bool `json:"canDownload"`
	CanEnqueue  bool `json:"canEnqueue"`
	Persistent  bool `json:"persistent"`
}

// CapabilitiesFor returns the default capability set for a playlist kind.
func CapabilitiesFor(kind Kind) Capabilities {
	caps := Capabilities{CanPlay: true, CanShuffle: true, CanEnqueue: true}
	switch kind {
	case KindLocal:
		caps.CanEdit = true
		caps.CanRefresh = true
		caps.Persistent = true
	case KindQueue:
		caps.CanEdit = true
		caps.CanEnqueue = false
	case KindFavorites, KindRecent, KindAllTracks:
		caps.CanRefresh = true
	case KindRemotePlaylist, KindAlbum, KindChart, KindArtist, KindSearch:
		caps.CanRefresh = true
		caps.CanImport = true
		caps.CanDownload = true
	}
	return caps
}

// Track is the unified media item shape used by playlist items.
type Track struct {
	Key      string            `json:"key"`
	Kind     string            `json:"kind"`
	Source   string            `json:"source"`
	Path     string            `json:"path,omitempty"`
	RemoteID string            `json:"remoteId,omitempty"`
	Title    string            `json:"title"`
	Artist   string            `json:"artist"`
	Album    string            `json:"album"`
	AlbumID  string            `json:"albumId,omitempty"`
	Format   string            `json:"format,omitempty"`
	Bitrate  int               `json:"bitrate,omitempty"`
	Size     int64             `json:"size,omitempty"`
	Duration int               `json:"duration"`
	Favorite bool              `json:"favorite,omitempty"`
	Cover    string            `json:"cover,omitempty"`
	Link     string            `json:"link,omitempty"`
	IsVIP    bool              `json:"isVip,omitempty"`
	Extra    map[string]string `json:"extra,omitempty"`
}

// Item is one ordered playlist entry.
type Item struct {
	Position int   `json:"position"`
	Track    Track `json:"track"`
}

// Playlist is the unified playlist aggregate returned by core use cases.
type Playlist struct {
	ID              string            `json:"id"`
	Title           string            `json:"title"`
	Kind            Kind              `json:"kind"`
	Description     string            `json:"description,omitempty"`
	CoverURL        string            `json:"coverUrl,omitempty"`
	Creator         string            `json:"creator,omitempty"`
	SourceID        string            `json:"sourceId,omitempty"`
	Link            string            `json:"link,omitempty"`
	TrackCount      int               `json:"trackCount"`
	PlayCount       int64             `json:"playCount,omitempty"`
	UpdateFrequency string            `json:"updateFrequency,omitempty"`
	Extra           map[string]string `json:"extra,omitempty"`
	Items           []Item            `json:"items,omitempty"`
	SourceRef       SourceRef         `json:"sourceRef"`
	Loaded          bool              `json:"loaded"`
	Capabilities    Capabilities      `json:"capabilities"`
}

// LocalTrack adapts a stored library track into the unified track shape.
func LocalTrack(track storage.Track) Track {
	return Track{
		Key:      "local:" + track.Path,
		Kind:     "local",
		Source:   "local",
		Path:     track.Path,
		Title:    track.Title,
		Artist:   track.Artist,
		Album:    track.Album,
		Format:   track.Format,
		Size:     track.Size,
		Duration: track.Duration,
		Favorite: track.Favorite,
		Cover:    track.Cover,
	}
}

// RemoteTrack adapts a music-lib song into the unified track shape.
func RemoteTrack(song model.Song) Track {
	source := strings.TrimSpace(song.Source)
	key := "remote:"
	if source != "" {
		key += source + ":"
	}
	key += song.ID
	return Track{
		Key:      key,
		Kind:     "remote",
		Source:   source,
		RemoteID: song.ID,
		Title:    song.Name,
		Artist:   song.Artist,
		Album:    song.Album,
		AlbumID:  song.AlbumID,
		Format:   song.Ext,
		Bitrate:  song.Bitrate,
		Size:     song.Size,
		Duration: song.Duration,
		Cover:    song.Cover,
		Link:     song.Link,
		IsVIP:    song.IsVIP,
		Extra:    cloneExtra(song.Extra),
	}
}

func localItems(tracks []storage.Track) []Item {
	items := make([]Item, 0, len(tracks))
	for index, track := range tracks {
		items = append(items, Item{Position: index, Track: LocalTrack(track)})
	}
	return items
}

// LocalPlaylist adapts one persisted local playlist. A nil tracks slice
// creates an unloaded descriptor while a non-nil slice (including empty)
// marks the playlist contents as loaded.
func LocalPlaylist(source storage.Playlist, tracks []storage.Track) Playlist {
	loaded := tracks != nil
	var items []Item
	if loaded {
		items = localItems(tracks)
	}
	title := strings.TrimSpace(source.Name)
	if title == "" {
		title = "未命名歌单"
	}
	return Playlist{
		ID:           "local:" + formatID(source.ID),
		Title:        title,
		Kind:         KindLocal,
		TrackCount:   source.TrackCount,
		Items:        items,
		Loaded:       loaded,
		SourceRef:    SourceRef{CollectionID: formatID(source.ID)},
		Capabilities: CapabilitiesFor(KindLocal),
	}
}

// Favorites builds the read-only favorites system playlist.
func Favorites(tracks []storage.Track) Playlist {
	return Playlist{
		ID:           "system:favorites",
		Title:        "收藏",
		Kind:         KindFavorites,
		TrackCount:   len(tracks),
		Items:        localItems(tracks),
		Loaded:       true,
		Capabilities: CapabilitiesFor(KindFavorites),
	}
}

// Recent builds the read-only recently-played system playlist descriptor.
func Recent(count int) Playlist {
	return Playlist{
		ID:           "system:recent",
		Title:        "最近播放",
		Kind:         KindRecent,
		TrackCount:   count,
		Loaded:       false,
		Capabilities: CapabilitiesFor(KindRecent),
	}
}

// AllTracks builds the all-library-tracks system playlist descriptor.
func AllTracks(trackCount int) Playlist {
	return Playlist{
		ID:           "system:all-tracks",
		Title:        "全部歌曲",
		Kind:         KindAllTracks,
		TrackCount:   trackCount,
		Loaded:       false,
		Capabilities: CapabilitiesFor(KindAllTracks),
	}
}

// RemotePlaylist adapts a provider playlist or album descriptor.
func RemotePlaylist(source model.Playlist, sourceID string, album bool) Playlist {
	resolvedSource := strings.TrimSpace(sourceID)
	if resolvedSource == "" {
		resolvedSource = strings.TrimSpace(source.Source)
	}
	kind := KindRemotePlaylist
	if album {
		kind = KindAlbum
	}
	title := strings.TrimSpace(source.Name)
	if title == "" {
		if album {
			title = "未命名专辑"
		} else {
			title = "未命名歌单"
		}
	}
	prefix := resolvedSource
	if prefix == "" {
		prefix = "remote"
	}
	return Playlist{
		ID:           prefix + ":" + string(kind) + ":" + source.ID,
		Title:        title,
		Kind:         kind,
		Description:  source.Description,
		CoverURL:     source.Cover,
		Creator:      source.Creator,
		SourceID:     resolvedSource,
		Link:         source.Link,
		TrackCount:   source.TrackCount,
		PlayCount:    int64(source.PlayCount),
		Extra:        cloneExtra(source.Extra),
		Loaded:       false,
		SourceRef:    SourceRef{SourceID: resolvedSource, CollectionID: source.ID, Album: album},
		Capabilities: CapabilitiesFor(kind),
	}
}

// TopList adapts a provider chart descriptor.
func TopList(source model.TopList, sourceID string) Playlist {
	resolvedSource := strings.TrimSpace(sourceID)
	if resolvedSource == "" {
		resolvedSource = strings.TrimSpace(source.Source)
	}
	title := strings.TrimSpace(source.Name)
	if title == "" {
		title = "未命名榜单"
	}
	prefix := resolvedSource
	if prefix == "" {
		prefix = "remote"
	}
	return Playlist{
		ID:              prefix + ":chart:" + source.ID,
		Title:           title,
		Kind:            KindChart,
		Description:     source.Description,
		CoverURL:        source.Cover,
		SourceID:        resolvedSource,
		Link:            source.Link,
		TrackCount:      source.TrackCount,
		PlayCount:       source.PlayCount,
		UpdateFrequency: source.UpdateFrequency,
		Extra:           cloneExtra(source.Extra),
		Loaded:          false,
		SourceRef:       SourceRef{SourceID: resolvedSource, CollectionID: source.ID},
		Capabilities:    CapabilitiesFor(KindChart),
	}
}

// Artist builds a search-API-backed artist page descriptor.
func Artist(name string) Playlist {
	trimmed := strings.TrimSpace(name)
	if trimmed == "" {
		trimmed = "未知歌手"
	}
	return Playlist{
		ID:           "artist:" + slug(trimmed),
		Title:        trimmed,
		Kind:         KindArtist,
		Description:  "通过搜索 API 汇集本地曲库与多个在线音源中的同歌手曲目。",
		Loaded:       false,
		SourceRef:    SourceRef{Query: trimmed},
		Capabilities: CapabilitiesFor(KindArtist),
	}
}

// AlbumPage builds a search-API-backed album page descriptor.
func AlbumPage(name string) Playlist {
	trimmed := strings.TrimSpace(name)
	if trimmed == "" {
		trimmed = "未知专辑"
	}
	return Playlist{
		ID:           "album:" + slug(trimmed),
		Title:        trimmed,
		Kind:         KindAlbum,
		Description:  "通过搜索 API 汇集本地曲库与多个在线音源中的同专辑曲目。",
		Loaded:       false,
		SourceRef:    SourceRef{Query: trimmed, Album: true},
		Capabilities: CapabilitiesFor(KindAlbum),
	}
}

// Search builds a transient search result playlist descriptor.
func Search(query string, sourceIDs []string) Playlist {
	trimmed := strings.TrimSpace(query)
	title := trimmed
	if title == "" {
		title = "搜索"
	}
	sources := make([]string, 0, len(sourceIDs))
	for _, source := range sourceIDs {
		if value := strings.TrimSpace(source); value != "" {
			sources = append(sources, value)
		}
	}
	return Playlist{
		ID:           "search:" + slug(trimmed),
		Title:        title,
		Kind:         KindSearch,
		Loaded:       false,
		SourceRef:    SourceRef{Query: trimmed, SourceIDs: sources},
		Capabilities: CapabilitiesFor(KindSearch),
	}
}

func formatID(id int64) string {
	return strconv.FormatInt(id, 10)
}

func cloneExtra(extra map[string]string) map[string]string {
	if len(extra) == 0 {
		return nil
	}
	copied := make(map[string]string, len(extra))
	for key, value := range extra {
		copied[key] = value
	}
	return copied
}

func slug(value string) string {
	return strings.Join(strings.Fields(strings.ToLower(strings.TrimSpace(value))), "-")
}
