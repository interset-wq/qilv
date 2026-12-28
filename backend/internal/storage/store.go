package storage

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"time"
)

type Store struct {
	db *sql.DB
}

func Open(path string) (*Store, error) {
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return nil, fmt.Errorf("create data directory: %w", err)
	}
	db, err := sql.Open(sqliteDriverName, path)
	if err != nil {
		return nil, fmt.Errorf("open database: %w", err)
	}
	db.SetMaxOpenConns(1)
	store := &Store{db: db}
	if err := store.migrate(context.Background()); err != nil {
		_ = db.Close()
		return nil, err
	}
	return store, nil
}

func (s *Store) Close() error {
	return s.db.Close()
}

func (s *Store) migrate(ctx context.Context) error {
	const schema = `
CREATE TABLE IF NOT EXISTS library_roots (
  path TEXT PRIMARY KEY,
  added_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS tracks (
  path TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  artist TEXT NOT NULL DEFAULT '',
  album TEXT NOT NULL DEFAULT '',
  format TEXT NOT NULL,
  size INTEGER NOT NULL,
  duration INTEGER NOT NULL DEFAULT 0,
  favorite INTEGER NOT NULL DEFAULT 0,
  updated_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_tracks_title ON tracks(title COLLATE NOCASE);
CREATE INDEX IF NOT EXISTS idx_tracks_artist ON tracks(artist COLLATE NOCASE);
CREATE TABLE IF NOT EXISTS playlists (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL UNIQUE,
  created_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS playlist_tracks (
  playlist_id INTEGER NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
  track_path TEXT NOT NULL REFERENCES tracks(path) ON DELETE CASCADE,
  position INTEGER NOT NULL,
  PRIMARY KEY (playlist_id, track_path)
);
`
	if _, err := s.db.ExecContext(ctx, schema); err != nil {
		return fmt.Errorf("apply database schema: %w", err)
	}
	_, err := s.db.ExecContext(ctx, "PRAGMA foreign_keys = ON")
	return err
}

func (s *Store) AddRoot(ctx context.Context, path string) (Root, error) {
	now := time.Now().UTC()
	_, err := s.db.ExecContext(ctx,
		`INSERT INTO library_roots(path, added_at) VALUES(?, ?)
		 ON CONFLICT(path) DO NOTHING`, path, now.Format(time.RFC3339Nano))
	if err != nil {
		return Root{}, fmt.Errorf("save library root: %w", err)
	}
	return Root{Path: path, AddedAt: now}, nil
}

func (s *Store) Roots(ctx context.Context) ([]Root, error) {
	rows, err := s.db.QueryContext(ctx, `SELECT path, added_at FROM library_roots ORDER BY path`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	roots := make([]Root, 0)
	for rows.Next() {
		var root Root
		var added string
		if err := rows.Scan(&root.Path, &added); err != nil {
			return nil, err
		}
		root.AddedAt, _ = time.Parse(time.RFC3339Nano, added)
		roots = append(roots, root)
	}
	return roots, rows.Err()
}

func (s *Store) UpsertTrack(ctx context.Context, track Track) error {
	track.UpdatedAt = time.Now().UTC()
	_, err := s.db.ExecContext(ctx, `
INSERT INTO tracks(path, title, artist, album, format, size, duration, updated_at)
VALUES(?, ?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(path) DO UPDATE SET
  title=excluded.title, artist=excluded.artist, album=excluded.album,
  format=excluded.format, size=excluded.size, duration=excluded.duration,
  updated_at=excluded.updated_at`,
		track.Path, track.Title, track.Artist, track.Album, track.Format,
		track.Size, track.Duration, track.UpdatedAt.Format(time.RFC3339Nano))
	if err != nil {
		return fmt.Errorf("index track: %w", err)
	}
	return nil
}

func (s *Store) Tracks(ctx context.Context, query string, limit int) ([]Track, error) {
	if limit <= 0 || limit > 500 {
		limit = 200
	}
	query = strings.TrimSpace(query)
	rows, err := s.db.QueryContext(ctx, `
SELECT path, title, artist, album, format, size, duration, favorite, updated_at
FROM tracks
WHERE (? = '' OR title LIKE ? OR artist LIKE ? OR album LIKE ? OR path LIKE ?)
ORDER BY artist COLLATE NOCASE, album COLLATE NOCASE, title COLLATE NOCASE
LIMIT ?`, query, "%"+query+"%", "%"+query+"%", "%"+query+"%", "%"+query+"%", limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return scanTracks(rows)
}

func (s *Store) Favorites(ctx context.Context) ([]Track, error) {
	rows, err := s.db.QueryContext(ctx, `
SELECT path, title, artist, album, format, size, duration, favorite, updated_at
FROM tracks WHERE favorite = 1
ORDER BY artist COLLATE NOCASE, title COLLATE NOCASE`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return scanTracks(rows)
}

func (s *Store) ToggleFavorite(ctx context.Context, path string) (bool, error) {
	result, err := s.db.ExecContext(ctx, `
UPDATE tracks SET favorite = CASE favorite WHEN 1 THEN 0 ELSE 1 END
WHERE path = ?`, path)
	if err != nil {
		return false, err
	}
	changed, err := result.RowsAffected()
	if err != nil {
		return false, err
	}
	if changed == 0 {
		return false, sql.ErrNoRows
	}
	var favorite bool
	err = s.db.QueryRowContext(ctx, `SELECT favorite FROM tracks WHERE path = ?`, path).Scan(&favorite)
	return favorite, err
}

func (s *Store) CreatePlaylist(ctx context.Context, name string) (Playlist, error) {
	name = strings.TrimSpace(name)
	if name == "" {
		return Playlist{}, errors.New("playlist name is required")
	}
	now := time.Now().UTC()
	result, err := s.db.ExecContext(ctx,
		`INSERT INTO playlists(name, created_at) VALUES(?, ?)`,
		name, now.Format(time.RFC3339Nano))
	if err != nil {
		return Playlist{}, fmt.Errorf("create playlist: %w", err)
	}
	id, err := result.LastInsertId()
	return Playlist{ID: id, Name: name, CreatedAt: now}, err
}

func (s *Store) Playlists(ctx context.Context) ([]Playlist, error) {
	rows, err := s.db.QueryContext(ctx, `
SELECT p.id, p.name, p.created_at, COUNT(pt.track_path)
FROM playlists p LEFT JOIN playlist_tracks pt ON pt.playlist_id = p.id
GROUP BY p.id ORDER BY p.created_at DESC`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	playlists := make([]Playlist, 0)
	for rows.Next() {
		var playlist Playlist
		var created string
		if err := rows.Scan(&playlist.ID, &playlist.Name, &created, &playlist.TrackCount); err != nil {
			return nil, err
		}
		playlist.CreatedAt, _ = time.Parse(time.RFC3339Nano, created)
		playlists = append(playlists, playlist)
	}
	return playlists, rows.Err()
}

func (s *Store) AddPlaylistTracks(ctx context.Context, id int64, paths []string) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	var position int
	if err := tx.QueryRowContext(ctx,
		`SELECT COUNT(*) FROM playlist_tracks WHERE playlist_id = ?`, id).Scan(&position); err != nil {
		return err
	}
	for _, path := range paths {
		if _, err := tx.ExecContext(ctx, `
INSERT INTO playlist_tracks(playlist_id, track_path, position) VALUES(?, ?, ?)
ON CONFLICT(playlist_id, track_path) DO NOTHING`, id, path, position); err != nil {
			return err
		}
		position++
	}
	return tx.Commit()
}

func (s *Store) PlaylistTracks(ctx context.Context, id int64) ([]Track, error) {
	rows, err := s.db.QueryContext(ctx, `
SELECT t.path, t.title, t.artist, t.album, t.format, t.size, t.duration, t.favorite, t.updated_at
FROM playlist_tracks pt JOIN tracks t ON t.path = pt.track_path
WHERE pt.playlist_id = ? ORDER BY pt.position`, id)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return scanTracks(rows)
}

// PruneTracks removes indexed tracks that live under rootPrefix but are no
// longer present in keep. It is used after a completed Android SAF rescan so
// deleted or renamed documents disappear from the library.
func (s *Store) PruneTracks(ctx context.Context, rootPrefix string, keep []string) (int64, error) {
	rootPrefix = strings.TrimRight(strings.TrimSpace(rootPrefix), "/")
	if rootPrefix == "" {
		return 0, errors.New("root prefix is required")
	}
	keepSet := make(map[string]struct{}, len(keep))
	for _, path := range keep {
		keepSet[strings.TrimSpace(path)] = struct{}{}
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return 0, err
	}
	defer tx.Rollback()

	pattern := escapeLike(rootPrefix) + "/%"
	rows, err := tx.QueryContext(ctx,
		`SELECT path FROM tracks WHERE path LIKE ? ESCAPE '\'`, pattern)
	if err != nil {
		return 0, err
	}
	var stale []string
	for rows.Next() {
		var path string
		if err := rows.Scan(&path); err != nil {
			rows.Close()
			return 0, err
		}
		if _, ok := keepSet[path]; !ok {
			stale = append(stale, path)
		}
	}
	if err := rows.Close(); err != nil {
		return 0, err
	}
	if err := rows.Err(); err != nil {
		return 0, err
	}
	var removed int64
	for _, path := range stale {
		result, err := tx.ExecContext(ctx, `DELETE FROM tracks WHERE path = ?`, path)
		if err != nil {
			return 0, err
		}
		affected, err := result.RowsAffected()
		if err != nil {
			return 0, err
		}
		removed += affected
	}
	if err := tx.Commit(); err != nil {
		return 0, err
	}
	return removed, nil
}

func escapeLike(value string) string {
	return strings.NewReplacer(`\`, `\\`, `%`, `\%`, `_`, `\_`).Replace(value)
}

func (s *Store) Summary(ctx context.Context) (Summary, error) {
	var summary Summary
	err := s.db.QueryRowContext(ctx, `
SELECT COUNT(*), COALESCE(SUM(favorite), 0) FROM tracks`).Scan(
		&summary.TrackCount, &summary.FavoriteCount)
	if err != nil {
		return Summary{}, err
	}
	err = s.db.QueryRowContext(ctx, `SELECT COUNT(*) FROM library_roots`).Scan(&summary.RootCount)
	return summary, err
}

func (s *Store) Duplicates(ctx context.Context) ([][]Track, error) {
	rows, err := s.db.QueryContext(ctx, `
SELECT path, title, artist, album, format, size, duration, favorite, updated_at
FROM tracks
WHERE size > 0
AND (size, title, artist) IN (
  SELECT size, title, artist FROM tracks
  GROUP BY size, title, artist HAVING COUNT(*) > 1
)
ORDER BY size, title COLLATE NOCASE, artist COLLATE NOCASE`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	tracks, err := scanTracks(rows)
	if err != nil {
		return nil, err
	}
	groups := make([][]Track, 0)
	for _, track := range tracks {
		if len(groups) == 0 || !sameCandidate(groups[len(groups)-1][0], track) {
			groups = append(groups, []Track{track})
		} else {
			groups[len(groups)-1] = append(groups[len(groups)-1], track)
		}
	}
	duplicates := groups[:0]
	for _, group := range groups {
		if len(group) > 1 {
			duplicates = append(duplicates, group)
		}
	}
	return duplicates, nil
}

func sameCandidate(first, next Track) bool {
	return first.Size == next.Size && strings.EqualFold(first.Title, next.Title) &&
		strings.EqualFold(first.Artist, next.Artist)
}

func scanTracks(rows *sql.Rows) ([]Track, error) {
	tracks := make([]Track, 0)
	for rows.Next() {
		var track Track
		var favorite int
		var updated string
		if err := rows.Scan(&track.Path, &track.Title, &track.Artist, &track.Album,
			&track.Format, &track.Size, &track.Duration, &favorite, &updated); err != nil {
			return nil, err
		}
		track.Favorite = favorite != 0
		track.UpdatedAt, _ = time.Parse(time.RFC3339Nano, updated)
		tracks = append(tracks, track)
	}
	return tracks, rows.Err()
}
