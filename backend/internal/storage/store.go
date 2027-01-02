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
	db  *sql.DB
	dir string
}

func Open(path string) (*Store, error) {
	dir := filepath.Dir(path)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return nil, fmt.Errorf("create data directory: %w", err)
	}
	db, err := sql.Open(sqliteDriverName, path)
	if err != nil {
		return nil, fmt.Errorf("open database: %w", err)
	}
	db.SetMaxOpenConns(1)
	store := &Store{db: db, dir: dir}
	if err := store.migrate(context.Background()); err != nil {
		_ = db.Close()
		return nil, err
	}
	return store, nil
}

func (s *Store) Close() error {
	return s.db.Close()
}

// DataDir returns the directory that holds the database and app data files.
func (s *Store) DataDir() string {
	return s.dir
}

// Setting reads a persisted key/value setting. Missing keys return an empty
// value and no error.
func (s *Store) Setting(ctx context.Context, key string) (string, error) {
	var value string
	err := s.db.QueryRowContext(ctx, `SELECT value FROM settings WHERE key = ?`, key).Scan(&value)
	if errors.Is(err, sql.ErrNoRows) {
		return "", nil
	}
	return value, err
}

// SetSetting stores or replaces a persisted key/value setting.
func (s *Store) SetSetting(ctx context.Context, key, value string) error {
	_, err := s.db.ExecContext(ctx, `
INSERT INTO settings(key, value) VALUES(?, ?)
ON CONFLICT(key) DO UPDATE SET value = excluded.value`, key, value)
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
  title=CASE WHEN metadata_edited = 1 THEN title ELSE excluded.title END,
  artist=CASE WHEN metadata_edited = 1 THEN artist ELSE excluded.artist END,
  album=CASE WHEN metadata_edited = 1 THEN album ELSE excluded.album END,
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

// TrackByPath returns one indexed track by its exact path or content URI.
func (s *Store) TrackByPath(ctx context.Context, path string) (Track, error) {
	path = strings.TrimSpace(path)
	if path == "" {
		return Track{}, sql.ErrNoRows
	}
	var track Track
	var favorite int
	var updated string
	err := s.db.QueryRowContext(ctx, `
SELECT path, title, artist, album, format, size, duration, favorite, updated_at
FROM tracks WHERE path = ?`, path).Scan(
		&track.Path, &track.Title, &track.Artist, &track.Album, &track.Format,
		&track.Size, &track.Duration, &favorite, &updated)
	if err != nil {
		return Track{}, err
	}
	track.Favorite = favorite != 0
	track.UpdatedAt, _ = time.Parse(time.RFC3339Nano, updated)
	return track, nil
}

// UpdateTrackFileSize updates the indexed file size after safe in-place tag
// writing changed the audio file's byte length.
func (s *Store) UpdateTrackFileSize(ctx context.Context, path string, size int64) error {
	path = strings.TrimSpace(path)
	if path == "" || size < 0 {
		return errors.New("invalid track size")
	}
	_, err := s.db.ExecContext(ctx, `UPDATE tracks SET size = ? WHERE path = ?`, size, path)
	return err
}

// UpdateTrackMetadata updates the library-side display metadata without
// touching the original audio file. It is safe for content:// and local paths.
func (s *Store) UpdateTrackMetadata(ctx context.Context, path, title, artist, album string) (Track, error) {
	path = strings.TrimSpace(path)
	title = strings.TrimSpace(title)
	artist = strings.TrimSpace(artist)
	album = strings.TrimSpace(album)
	if path == "" {
		return Track{}, errors.New("track path is required")
	}
	if title == "" {
		return Track{}, errors.New("track title is required")
	}
	if len(title) > 300 || len(artist) > 300 || len(album) > 300 {
		return Track{}, errors.New("track metadata is too long")
	}
	now := time.Now().UTC()
	result, err := s.db.ExecContext(ctx, `
UPDATE tracks SET title = ?, artist = ?, album = ?, metadata_edited = 1, updated_at = ? WHERE path = ?`,
		title, artist, album, now.Format(time.RFC3339Nano), path)
	if err != nil {
		return Track{}, err
	}
	changed, err := result.RowsAffected()
	if err != nil {
		return Track{}, err
	}
	if changed == 0 {
		return Track{}, sql.ErrNoRows
	}
	return s.TrackByPath(ctx, path)
}

// ExportBackup snapshots roots, tracks, favorites, and playlists into a
// portable JSON structure.
func (s *Store) ExportBackup(ctx context.Context) (Backup, error) {
	backup := Backup{Version: 2, ExportedAt: time.Now().UTC(), Tracks: []Track{}, Playlists: []BackupPlaylist{}}
	roots, err := s.Roots(ctx)
	if err != nil {
		return Backup{}, err
	}
	backup.Roots = roots
	rows, err := s.db.QueryContext(ctx, `
SELECT path, title, artist, album, format, size, duration, favorite, updated_at
FROM tracks ORDER BY path`)
	if err != nil {
		return Backup{}, err
	}
	tracks, err := scanTracks(rows)
	rows.Close()
	if err != nil {
		return Backup{}, err
	}
	backup.Tracks = tracks
	playlists, err := s.Playlists(ctx)
	if err != nil {
		return Backup{}, err
	}
	for _, playlist := range playlists {
		pathRows, err := s.db.QueryContext(ctx,
			`SELECT track_path FROM playlist_tracks WHERE playlist_id = ? ORDER BY position`, playlist.ID)
		if err != nil {
			return Backup{}, err
		}
		paths := make([]string, 0)
		for pathRows.Next() {
			var path string
			if err := pathRows.Scan(&path); err != nil {
				pathRows.Close()
				return Backup{}, err
			}
			paths = append(paths, path)
		}
		if err := pathRows.Close(); err != nil {
			return Backup{}, err
		}
		if err := pathRows.Err(); err != nil {
			return Backup{}, err
		}
		backup.Playlists = append(backup.Playlists, BackupPlaylist{Name: playlist.Name, Tracks: paths})
	}
	settingRows, err := s.db.QueryContext(ctx, `SELECT key, value FROM settings ORDER BY key`)
	if err != nil {
		return Backup{}, err
	}
	for settingRows.Next() {
		var key, value string
		if err := settingRows.Scan(&key, &value); err != nil {
			settingRows.Close()
			return Backup{}, err
		}
		if safeBackupSetting(key) {
			if backup.Settings == nil {
				backup.Settings = map[string]string{}
			}
			backup.Settings[key] = value
		}
	}
	if err := settingRows.Close(); err != nil {
		return Backup{}, err
	}
	if err := settingRows.Err(); err != nil {
		return Backup{}, err
	}
	return backup, nil
}

// ImportBackup merges a backup additively: missing roots, tracks, and playlist
// entries are added; existing tracks keep their identity while metadata and
// favorites come from the backup. Tracks missing from the backup are untouched.
func (s *Store) ImportBackup(ctx context.Context, backup Backup) (BackupSummary, error) {
	if backup.Version != 1 && backup.Version != 2 {
		return BackupSummary{}, fmt.Errorf("unsupported backup version %d", backup.Version)
	}
	if len(backup.Tracks) > 100000 || len(backup.Playlists) > 10000 || len(backup.Settings) > 1000 {
		return BackupSummary{}, errors.New("backup contains too many entries")
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return BackupSummary{}, err
	}
	defer tx.Rollback()
	now := time.Now().UTC().Format(time.RFC3339Nano)
	var summary BackupSummary
	for _, root := range backup.Roots {
		rootPath := strings.TrimSpace(root.Path)
		if rootPath == "" {
			continue
		}
		if _, err := tx.ExecContext(ctx,
			`INSERT INTO library_roots(path, added_at) VALUES(?, ?) ON CONFLICT(path) DO NOTHING`,
			rootPath, now); err != nil {
			return BackupSummary{}, err
		}
		summary.Roots++
	}
	for _, track := range backup.Tracks {
		path := strings.TrimSpace(track.Path)
		title := strings.TrimSpace(track.Title)
		if path == "" || title == "" || track.Format == "" {
			continue
		}
		if _, err := tx.ExecContext(ctx, `
INSERT INTO tracks(path, title, artist, album, format, size, duration, favorite, updated_at)
VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(path) DO UPDATE SET
  title=excluded.title, artist=excluded.artist, album=excluded.album,
  format=excluded.format, size=excluded.size, duration=excluded.duration,
  favorite=excluded.favorite, updated_at=excluded.updated_at`,
			path, title, strings.TrimSpace(track.Artist), strings.TrimSpace(track.Album),
			track.Format, track.Size, track.Duration, track.Favorite, now); err != nil {
			return BackupSummary{}, err
		}
		summary.Tracks++
	}
	for _, playlist := range backup.Playlists {
		name := strings.TrimSpace(playlist.Name)
		if name == "" {
			continue
		}
		if _, err := tx.ExecContext(ctx,
			`INSERT INTO playlists(name, created_at) VALUES(?, ?) ON CONFLICT(name) DO NOTHING`,
			name, now); err != nil {
			return BackupSummary{}, err
		}
		var playlistID int64
		if err := tx.QueryRowContext(ctx, `SELECT id FROM playlists WHERE name = ?`, name).Scan(&playlistID); err != nil {
			return BackupSummary{}, err
		}
		var position int
		if err := tx.QueryRowContext(ctx,
			`SELECT COALESCE(MAX(position) + 1, 0) FROM playlist_tracks WHERE playlist_id = ?`,
			playlistID).Scan(&position); err != nil {
			return BackupSummary{}, err
		}
		for _, trackPath := range playlist.Tracks {
			result, err := tx.ExecContext(ctx, `
INSERT INTO playlist_tracks(playlist_id, track_path, position)
SELECT ?, path, ? FROM tracks WHERE path = ?
ON CONFLICT(playlist_id, track_path) DO NOTHING`, playlistID, position, trackPath)
			if err != nil {
				return BackupSummary{}, err
			}
			added, _ := result.RowsAffected()
			if added > 0 {
				position++
			}
		}
		summary.Playlists++
	}
	for key, value := range backup.Settings {
		key = strings.TrimSpace(key)
		if !safeBackupSetting(key) {
			continue
		}
		if len(value) > 4096 {
			return BackupSummary{}, errors.New("backup setting value is too long")
		}
		if _, err := tx.ExecContext(ctx, `
INSERT INTO settings(key, value) VALUES(?, ?)
ON CONFLICT(key) DO UPDATE SET value = excluded.value`, key, value); err != nil {
			return BackupSummary{}, err
		}
		summary.Settings++
	}
	if err := tx.Commit(); err != nil {
		return BackupSummary{}, err
	}
	return summary, nil
}

// safeBackupSetting keeps secrets, credentials, and online consent out of
// portable backups. Consent must always be granted explicitly on each install.
func safeBackupSetting(key string) bool {
	key = strings.ToLower(strings.TrimSpace(key))
	if key == "" || len(key) > 128 {
		return false
	}
	for _, forbidden := range []string{"token", "secret", "cookie", "password", "credential", "key", "auth", "online."} {
		if strings.Contains(key, forbidden) {
			return false
		}
	}
	return true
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

// SetFavorites sets the favorite flag for each indexed track path in one
// transaction and reports how many existing library tracks were matched.
func (s *Store) SetFavorites(ctx context.Context, paths []string, favorite bool) (int64, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return 0, err
	}
	defer tx.Rollback()
	flag := 0
	if favorite {
		flag = 1
	}
	seen := make(map[string]struct{}, len(paths))
	var updated int64
	for _, rawPath := range paths {
		path := strings.TrimSpace(rawPath)
		if path == "" {
			continue
		}
		if _, ok := seen[path]; ok {
			continue
		}
		seen[path] = struct{}{}
		result, err := tx.ExecContext(ctx,
			`UPDATE tracks SET favorite = ? WHERE path = ?`, flag, path)
		if err != nil {
			return 0, err
		}
		affected, err := result.RowsAffected()
		if err != nil {
			return 0, err
		}
		updated += affected
	}
	if err := tx.Commit(); err != nil {
		return 0, err
	}
	return updated, nil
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

// RenamePlaylist updates a playlist's display name and returns the updated
// playlist with its current track count.
func (s *Store) RenamePlaylist(ctx context.Context, id int64, name string) (Playlist, error) {
	name = strings.TrimSpace(name)
	if name == "" {
		return Playlist{}, errors.New("playlist name is required")
	}
	if len([]rune(name)) > 60 {
		return Playlist{}, errors.New("playlist name must be at most 60 characters")
	}
	result, err := s.db.ExecContext(ctx, `UPDATE playlists SET name = ? WHERE id = ?`, name, id)
	if err != nil {
		return Playlist{}, fmt.Errorf("rename playlist: %w", err)
	}
	affected, err := result.RowsAffected()
	if err != nil {
		return Playlist{}, err
	}
	if affected == 0 {
		return Playlist{}, sql.ErrNoRows
	}
	return s.playlistByID(ctx, id)
}

func (s *Store) playlistByID(ctx context.Context, id int64) (Playlist, error) {
	var playlist Playlist
	var created string
	err := s.db.QueryRowContext(ctx, `
SELECT p.id, p.name, p.created_at, COUNT(pt.track_path)
FROM playlists p LEFT JOIN playlist_tracks pt ON pt.playlist_id = p.id
WHERE p.id = ? GROUP BY p.id`, id).Scan(
		&playlist.ID, &playlist.Name, &created, &playlist.TrackCount)
	if err != nil {
		return Playlist{}, err
	}
	playlist.CreatedAt, _ = time.Parse(time.RFC3339Nano, created)
	return playlist, nil
}

// DeletePlaylist removes a playlist and its track associations without
// touching the indexed tracks themselves.
func (s *Store) DeletePlaylist(ctx context.Context, id int64) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if _, err := tx.ExecContext(ctx,
		`DELETE FROM playlist_tracks WHERE playlist_id = ?`, id); err != nil {
		return err
	}
	result, err := tx.ExecContext(ctx, `DELETE FROM playlists WHERE id = ?`, id)
	if err != nil {
		return err
	}
	affected, err := result.RowsAffected()
	if err != nil {
		return err
	}
	if affected == 0 {
		return sql.ErrNoRows
	}
	return tx.Commit()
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

// RemovePlaylistTracks removes the given track paths from one playlist and
// reports how many playlist entries were actually removed.
func (s *Store) RemovePlaylistTracks(ctx context.Context, id int64, paths []string) (int64, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return 0, err
	}
	defer tx.Rollback()
	var removed int64
	for _, path := range paths {
		path = strings.TrimSpace(path)
		if path == "" {
			continue
		}
		result, err := tx.ExecContext(ctx,
			`DELETE FROM playlist_tracks WHERE playlist_id = ? AND track_path = ?`, id, path)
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

// ReorderPlaylistTracks replaces the stored order of a playlist. Paths must
// contain every track currently in the playlist exactly once.
func (s *Store) ReorderPlaylistTracks(ctx context.Context, id int64, paths []string) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	rows, err := tx.QueryContext(ctx,
		`SELECT track_path FROM playlist_tracks WHERE playlist_id = ? ORDER BY position`, id)
	if err != nil {
		return err
	}
	existing := make(map[string]struct{})
	var existingCount int
	for rows.Next() {
		var path string
		if err := rows.Scan(&path); err != nil {
			rows.Close()
			return err
		}
		existing[path] = struct{}{}
		existingCount++
	}
	if err := rows.Err(); err != nil {
		rows.Close()
		return err
	}
	rows.Close()
	if len(paths) != existingCount {
		return errors.New("paths must contain every playlist track exactly once")
	}
	seen := make(map[string]struct{}, len(paths))
	order := make([]string, 0, len(paths))
	for _, rawPath := range paths {
		path := strings.TrimSpace(rawPath)
		if path == "" {
			return errors.New("track path is required")
		}
		if _, ok := existing[path]; !ok {
			return errors.New("track is not in playlist")
		}
		if _, ok := seen[path]; ok {
			return errors.New("duplicate track path")
		}
		seen[path] = struct{}{}
		order = append(order, path)
	}
	for position, path := range order {
		if _, err := tx.ExecContext(ctx,
			`UPDATE playlist_tracks SET position = ? WHERE playlist_id = ? AND track_path = ?`,
			position, id, path); err != nil {
			return err
		}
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
	trimmed := strings.TrimSpace(rootPrefix)
	if trimmed == "" {
		return 0, errors.New("root prefix is required")
	}
	separator := string(filepath.Separator)
	if strings.HasPrefix(trimmed, "content://") {
		trimmed = strings.TrimRight(trimmed, "/")
		separator = "/"
	} else {
		trimmed = strings.TrimRight(trimmed, `/\`)
	}
	if trimmed == "" {
		return 0, errors.New("root prefix is required")
	}
	rootPrefix = trimmed
	keepSet := make(map[string]struct{}, len(keep))
	for _, path := range keep {
		keepSet[strings.TrimSpace(path)] = struct{}{}
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return 0, err
	}
	defer tx.Rollback()

	pattern := escapeLike(rootPrefix+separator) + "%"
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

// DeleteTracks removes track records from the library index. It does not delete
// files on disk. Related playlist entries are removed by foreign-key cascade.
func (s *Store) DeleteTracks(ctx context.Context, paths []string) (int64, error) {
	cleaned := make([]string, 0, len(paths))
	seen := make(map[string]struct{}, len(paths))
	for _, path := range paths {
		path = strings.TrimSpace(path)
		if path == "" {
			continue
		}
		if _, ok := seen[path]; ok {
			continue
		}
		seen[path] = struct{}{}
		cleaned = append(cleaned, path)
	}
	if len(cleaned) == 0 {
		return 0, nil
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return 0, err
	}
	defer tx.Rollback()
	var removed int64
	for _, path := range cleaned {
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

// ExistingTrackPaths returns the subset of paths that are present in the
// tracks table, preserving the input order and removing duplicates.
func (s *Store) ExistingTrackPaths(ctx context.Context, paths []string) ([]string, error) {
	seen := make(map[string]struct{}, len(paths))
	ordered := make([]string, 0, len(paths))
	for _, path := range paths {
		path = strings.TrimSpace(path)
		if path == "" {
			continue
		}
		if _, ok := seen[path]; ok {
			continue
		}
		seen[path] = struct{}{}
		ordered = append(ordered, path)
	}
	if len(ordered) == 0 {
		return []string{}, nil
	}
	existing := make(map[string]struct{}, len(ordered))
	const chunkSize = 500
	for start := 0; start < len(ordered); start += chunkSize {
		end := start + chunkSize
		if end > len(ordered) {
			end = len(ordered)
		}
		chunk := ordered[start:end]
		placeholders := strings.TrimRight(strings.Repeat("?,", len(chunk)), ",")
		args := make([]any, 0, len(chunk))
		for _, path := range chunk {
			args = append(args, path)
		}
		rows, err := s.db.QueryContext(ctx,
			`SELECT path FROM tracks WHERE path IN (`+placeholders+`)`, args...)
		if err != nil {
			return nil, err
		}
		for rows.Next() {
			var path string
			if err := rows.Scan(&path); err != nil {
				rows.Close()
				return nil, err
			}
			existing[path] = struct{}{}
		}
		if err := rows.Close(); err != nil {
			return nil, err
		}
		if err := rows.Err(); err != nil {
			return nil, err
		}
	}
	result := make([]string, 0, len(existing))
	for _, path := range ordered {
		if _, ok := existing[path]; ok {
			result = append(result, path)
		}
	}
	return result, nil
}
