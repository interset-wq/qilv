package storage

import "time"

type Track struct {
	Path      string    `json:"path"`
	Title     string    `json:"title"`
	Artist    string    `json:"artist"`
	Album     string    `json:"album"`
	Format    string    `json:"format"`
	Size      int64     `json:"size"`
	Duration  int       `json:"duration"`
	Favorite  bool      `json:"favorite"`
	Cover     string    `json:"cover,omitempty"`
	UpdatedAt time.Time `json:"updatedAt"`
	// Filename is an optional scan-time hint for parsing "Artist - Title"
	// fallbacks. It is never persisted.
	Filename string `json:"filename,omitempty"`
}

type Root struct {
	Path    string    `json:"path"`
	AddedAt time.Time `json:"addedAt"`
}

type Playlist struct {
	ID         int64     `json:"id"`
	Name       string    `json:"name"`
	TrackCount int       `json:"trackCount"`
	CreatedAt  time.Time `json:"createdAt"`
}

type Summary struct {
	TrackCount    int `json:"trackCount"`
	FavoriteCount int `json:"favoriteCount"`
	RootCount     int `json:"rootCount"`
}

type BackupPlaylist struct {
	Name   string   `json:"name"`
	Tracks []string `json:"tracks"`
}

type BackupOrganizeMove struct {
	Position        int    `json:"position"`
	OldPath         string `json:"oldPath"`
	NewPath         string `json:"newPath"`
	OldRelativePath string `json:"oldRelativePath,omitempty"`
	NewRelativePath string `json:"newRelativePath,omitempty"`
}

type BackupOrganizeBatch struct {
	Template  string               `json:"template"`
	CreatedAt time.Time            `json:"createdAt"`
	Moves     []BackupOrganizeMove `json:"moves"`
}

type Backup struct {
	Version         int                   `json:"version"`
	ExportedAt      time.Time             `json:"exportedAt"`
	Roots           []Root                `json:"roots"`
	Tracks          []Track               `json:"tracks"`
	Playlists       []BackupPlaylist      `json:"playlists"`
	OrganizeBatches []BackupOrganizeBatch `json:"organizeBatches"`
	Settings        map[string]string     `json:"settings,omitempty"`
}

type BackupSummary struct {
	Roots           int `json:"roots"`
	Tracks          int `json:"tracks"`
	Playlists       int `json:"playlists"`
	OrganizeBatches int `json:"organizeBatches,omitempty"`
	Settings        int `json:"settings,omitempty"`
}
