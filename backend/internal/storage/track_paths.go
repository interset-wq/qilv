package storage

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"strings"
	"time"
)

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

// RenameTrackPath re-keys one indexed local track after its file was renamed
// or moved. It preserves favorites, user-edited metadata, and playlists, and
// updates local play history and listening statistics to the new path.
func (s *Store) RenameTrackPath(ctx context.Context, oldPath, newPath string) error {
	oldPath = strings.TrimSpace(oldPath)
	newPath = strings.TrimSpace(newPath)
	if oldPath == "" || newPath == "" {
		return errors.New("track path is required")
	}
	if oldPath == newPath {
		return nil
	}
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	var existing int
	if err := tx.QueryRowContext(ctx,
		`SELECT COUNT(*) FROM tracks WHERE path = ?`, newPath).Scan(&existing); err != nil {
		return err
	}
	if existing > 0 {
		return errors.New("target track already exists")
	}
	result, err := tx.ExecContext(ctx, `
INSERT INTO tracks(path, title, artist, album, format, size, duration, favorite, updated_at, metadata_edited)
SELECT ?, title, artist, album, format, size, duration, favorite, updated_at, metadata_edited
FROM tracks WHERE path = ?`, newPath, oldPath)
	if err != nil {
		return err
	}
	inserted, err := result.RowsAffected()
	if err != nil {
		return err
	}
	if inserted == 0 {
		return sql.ErrNoRows
	}
	if _, err := tx.ExecContext(ctx,
		`UPDATE playlist_tracks SET track_path = ? WHERE track_path = ?`,
		newPath, oldPath); err != nil {
		return err
	}
	oldKey := "local:" + oldPath
	newKey := "local:" + newPath
	var oldRaw string
	var oldCount int
	var oldPlayed string
	err = tx.QueryRowContext(ctx, `
SELECT track_json, play_count, last_played_at
FROM play_history WHERE track_key = ?`, oldKey).Scan(&oldRaw, &oldCount, &oldPlayed)
	if err == nil {
		updatedRaw := replaceHistoryTrackPath(oldRaw, newPath)
		var newRaw string
		var newCount int
		var newPlayed string
		conflictErr := tx.QueryRowContext(ctx, `
SELECT track_json, play_count, last_played_at
FROM play_history WHERE track_key = ?`, newKey).Scan(&newRaw, &newCount, &newPlayed)
		switch {
		case errors.Is(conflictErr, sql.ErrNoRows):
			if _, err := tx.ExecContext(ctx,
				`UPDATE play_history SET track_key = ?, track_json = ? WHERE track_key = ?`,
				newKey, updatedRaw, oldKey); err != nil {
				return err
			}
		case conflictErr != nil:
			return conflictErr
		default:
			mergedRaw := newRaw
			if updatedRaw != "" && oldPlayed >= newPlayed {
				mergedRaw = updatedRaw
			}
			latest := newPlayed
			if oldPlayed > latest {
				latest = oldPlayed
			}
			if _, err := tx.ExecContext(ctx,
				`DELETE FROM play_history WHERE track_key = ?`, oldKey); err != nil {
				return err
			}
			if _, err := tx.ExecContext(ctx, `
UPDATE play_history SET track_json = ?, play_count = ?, last_played_at = ?
WHERE track_key = ?`, mergedRaw, oldCount+newCount, latest, newKey); err != nil {
				return err
			}
		}
	} else if !errors.Is(err, sql.ErrNoRows) {
		return err
	}
	if _, err := tx.ExecContext(ctx,
		`UPDATE play_events SET track_key = ? WHERE track_key = ? AND source = 'local'`,
		newKey, oldKey); err != nil {
		return err
	}
	if _, err := tx.ExecContext(ctx, `DELETE FROM tracks WHERE path = ?`, oldPath); err != nil {
		return err
	}
	return tx.Commit()
}

func replaceHistoryTrackPath(raw, newPath string) string {
	var payload map[string]any
	if err := json.Unmarshal([]byte(raw), &payload); err != nil {
		return raw
	}
	payload["path"] = newPath
	// Local cover URLs are keyed by the old path; drop the stale snapshot so
	// history renders the refreshed library track or a clean placeholder.
	delete(payload, "cover")
	encoded, err := json.Marshal(payload)
	if err != nil {
		return raw
	}
	return string(encoded)
}

// AllTracks returns every indexed track ordered for library-wide inspection
// (metadata gaps, backups, and similar batch tools).
func (s *Store) AllTracks(ctx context.Context) ([]Track, error) {
	rows, err := s.db.QueryContext(ctx, `
SELECT path, title, artist, album, format, size, duration, favorite, updated_at
FROM tracks
ORDER BY artist COLLATE NOCASE, album COLLATE NOCASE, title COLLATE NOCASE, path`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	return scanTracks(rows)
}
