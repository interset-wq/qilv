package storage

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"
)

// ExportBackup snapshots roots, tracks, favorites, and playlists into a
// portable JSON structure.
func (s *Store) ExportBackup(ctx context.Context) (Backup, error) {
	backup := Backup{
		Version: 4, ExportedAt: time.Now().UTC(),
		Tracks: []Track{}, Playlists: []BackupPlaylist{},
		OrganizeBatches: []BackupOrganizeBatch{},
	}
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
	batchRows, err := s.db.QueryContext(ctx, `
SELECT b.id, b.template, b.created_at
FROM organize_batches b
WHERE EXISTS (
  SELECT 1 FROM organize_items i
  WHERE i.batch_id = b.id AND i.undone = 0
)
ORDER BY b.id`)
	if err != nil {
		return Backup{}, err
	}
	type pendingBatch struct {
		id        int64
		template  string
		createdAt time.Time
	}
	pending := make([]pendingBatch, 0)
	for batchRows.Next() {
		var batch pendingBatch
		var created string
		if err := batchRows.Scan(&batch.id, &batch.template, &created); err != nil {
			batchRows.Close()
			return Backup{}, err
		}
		batch.createdAt, _ = time.Parse(time.RFC3339Nano, created)
		pending = append(pending, batch)
	}
	if err := batchRows.Close(); err != nil {
		return Backup{}, err
	}
	if err := batchRows.Err(); err != nil {
		return Backup{}, err
	}
	for _, batch := range pending {
		moveRows, err := s.db.QueryContext(ctx, `
SELECT position, old_path, new_path, old_relative, new_relative
FROM organize_items
WHERE batch_id = ? AND undone = 0
ORDER BY position`, batch.id)
		if err != nil {
			return Backup{}, err
		}
		moves := make([]BackupOrganizeMove, 0)
		for moveRows.Next() {
			var move BackupOrganizeMove
			if err := moveRows.Scan(
				&move.Position, &move.OldPath, &move.NewPath,
				&move.OldRelativePath, &move.NewRelativePath,
			); err != nil {
				moveRows.Close()
				return Backup{}, err
			}
			moves = append(moves, move)
		}
		if err := moveRows.Close(); err != nil {
			return Backup{}, err
		}
		if err := moveRows.Err(); err != nil {
			return Backup{}, err
		}
		if len(moves) > 0 {
			backup.OrganizeBatches = append(backup.OrganizeBatches, BackupOrganizeBatch{
				Template: batch.template, CreatedAt: batch.createdAt, Moves: moves,
			})
		}
	}
	return backup, nil
}

// ImportBackup merges a backup additively: missing roots, tracks, and playlist
// entries are added; existing tracks keep their identity while metadata and
// favorites come from the backup. Tracks missing from the backup are untouched.
func (s *Store) ImportBackup(ctx context.Context, backup Backup) (BackupSummary, error) {
	if backup.Version < 1 || backup.Version > 4 {
		return BackupSummary{}, fmt.Errorf("unsupported backup version %d", backup.Version)
	}
	if len(backup.Tracks) > 100000 || len(backup.Playlists) > 10000 || len(backup.Settings) > 1000 ||
		len(backup.OrganizeBatches) > 10000 {
		return BackupSummary{}, errors.New("backup contains too many entries")
	}
	organizeMoves := 0
	for _, batch := range backup.OrganizeBatches {
		organizeMoves += len(batch.Moves)
		if organizeMoves > 100000 {
			return BackupSummary{}, errors.New("backup contains too many entries")
		}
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
	for _, batch := range backup.OrganizeBatches {
		template := strings.TrimSpace(batch.Template)
		created := batch.CreatedAt.UTC().Format(time.RFC3339Nano)
		if batch.CreatedAt.IsZero() {
			created = now
		}
		moves := make([]BackupOrganizeMove, 0, len(batch.Moves))
		for _, move := range batch.Moves {
			oldPath := strings.TrimSpace(move.OldPath)
			newPath := strings.TrimSpace(move.NewPath)
			if oldPath == "" || newPath == "" || oldPath == newPath {
				continue
			}
			oldRelative := strings.TrimSpace(move.OldRelativePath)
			newRelative := strings.TrimSpace(move.NewRelativePath)
			if len(oldRelative) > 4096 || len(newRelative) > 4096 {
				return BackupSummary{}, errors.New("backup organize path is too long")
			}
			moves = append(moves, BackupOrganizeMove{
				OldPath: oldPath, NewPath: newPath,
				OldRelativePath: oldRelative, NewRelativePath: newRelative,
			})
		}
		if len(moves) == 0 {
			continue
		}
		var existing int
		if err := tx.QueryRowContext(ctx, `
SELECT COUNT(*) FROM organize_batches WHERE template = ? AND created_at = ?`,
			template, created).Scan(&existing); err != nil {
			return BackupSummary{}, err
		}
		if existing > 0 {
			continue
		}
		result, err := tx.ExecContext(ctx, `
INSERT INTO organize_batches(template, created_at) VALUES(?, ?)`, template, created)
		if err != nil {
			return BackupSummary{}, err
		}
		batchID, err := result.LastInsertId()
		if err != nil {
			return BackupSummary{}, err
		}
		for index, move := range moves {
			if _, err := tx.ExecContext(ctx, `
INSERT INTO organize_items(
  batch_id, position, old_path, new_path, old_relative, new_relative
) VALUES(?, ?, ?, ?, ?, ?)`, batchID, index+1, move.OldPath, move.NewPath,
				move.OldRelativePath, move.NewRelativePath); err != nil {
				return BackupSummary{}, err
			}
		}
		summary.OrganizeBatches++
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
