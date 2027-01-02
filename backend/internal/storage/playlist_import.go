package storage

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"strings"
	"time"
)

// PlaylistByName returns one persisted playlist by its exact display name.
func (s *Store) PlaylistByName(ctx context.Context, name string) (Playlist, error) {
	name = strings.TrimSpace(name)
	if name == "" {
		return Playlist{}, sql.ErrNoRows
	}
	var playlist Playlist
	var created string
	err := s.db.QueryRowContext(ctx, `
SELECT p.id, p.name, p.created_at, COUNT(pt.track_path)
FROM playlists p LEFT JOIN playlist_tracks pt ON pt.playlist_id = p.id
WHERE p.name = ? GROUP BY p.id`, name).Scan(
		&playlist.ID, &playlist.Name, &created, &playlist.TrackCount)
	if err != nil {
		return Playlist{}, err
	}
	playlist.CreatedAt, _ = time.Parse(time.RFC3339Nano, created)
	return playlist, nil
}

// CreateUniquePlaylist creates a playlist using base when free, otherwise
// appends an incrementing numeric suffix like "Mix (2)". Names stay within the
// 60-rune playlist limit.
func (s *Store) CreateUniquePlaylist(ctx context.Context, base string) (Playlist, error) {
	base = strings.TrimSpace(base)
	if base == "" {
		return Playlist{}, errors.New("playlist name is required")
	}
	for attempt := 1; attempt <= 1000; attempt++ {
		candidate := nameWithPlaylistSuffix(base, attempt)
		if _, err := s.PlaylistByName(ctx, candidate); err == nil {
			continue
		} else if !errors.Is(err, sql.ErrNoRows) {
			return Playlist{}, err
		}
		playlist, err := s.CreatePlaylist(ctx, candidate)
		if err == nil {
			return playlist, nil
		}
		if strings.Contains(strings.ToLower(err.Error()), "unique") {
			continue
		}
		return Playlist{}, err
	}
	return Playlist{}, errors.New("unable to find an available playlist name")
}

func nameWithPlaylistSuffix(base string, attempt int) string {
	if attempt <= 1 {
		runes := []rune(base)
		if len(runes) > 60 {
			runes = runes[:60]
		}
		return string(runes)
	}
	suffix := fmt.Sprintf(" (%d)", attempt)
	limit := 60 - len([]rune(suffix))
	runes := []rune(base)
	if len(runes) > limit {
		runes = runes[:limit]
	}
	return strings.TrimRight(string(runes), " ") + suffix
}

// ReplacePlaylistTracks atomically replaces the ordered tracks of a playlist.
func (s *Store) ReplacePlaylistTracks(ctx context.Context, id int64, paths []string) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	result, err := tx.ExecContext(ctx, `DELETE FROM playlist_tracks WHERE playlist_id = ?`, id)
	if err != nil {
		return err
	}
	if _, err := result.RowsAffected(); err != nil {
		return err
	}
	for position, path := range paths {
		if _, err := tx.ExecContext(ctx, `
INSERT INTO playlist_tracks(playlist_id, track_path, position)
VALUES(?, ?, ?)`, id, path, position); err != nil {
			return err
		}
	}
	return tx.Commit()
}
