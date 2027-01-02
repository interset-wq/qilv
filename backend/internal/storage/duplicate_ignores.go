package storage

import (
	"context"
	"strconv"
	"strings"
	"time"
)

// IgnoredDuplicateGroup is a duplicate group the user chose not to see in the
// duplicate inspector again until it is explicitly restored.
type IgnoredDuplicateGroup struct {
	Title     string    `json:"title"`
	Artist    string    `json:"artist"`
	Size      int64     `json:"size"`
	IgnoredAt time.Time `json:"ignoredAt"`
}

func duplicateGroupKey(title, artist string, size int64) string {
	return strings.ToLower(strings.TrimSpace(title)) + "\x1f" +
		strings.ToLower(strings.TrimSpace(artist)) + "\x1f" +
		strconv.FormatInt(size, 10)
}

// DuplicateGroupKey returns the stable identity used to ignore and restore a
// duplicate group.
func DuplicateGroupKey(title, artist string, size int64) string {
	return duplicateGroupKey(title, artist, size)
}

// IgnoreDuplicateGroup records a duplicate group as ignored. Re-ignoring an
// existing group refreshes its timestamp.
func (s *Store) IgnoreDuplicateGroup(ctx context.Context, title, artist string, size int64) error {
	if size <= 0 {
		return nil
	}
	title = strings.TrimSpace(title)
	artist = strings.TrimSpace(artist)
	_, err := s.db.ExecContext(ctx, `
INSERT INTO duplicate_ignores(group_key, title, artist, size, ignored_at)
VALUES(?, ?, ?, ?, ?)
ON CONFLICT(group_key) DO UPDATE SET
  title = excluded.title, artist = excluded.artist, size = excluded.size, ignored_at = excluded.ignored_at`,
		duplicateGroupKey(title, artist, size), title, artist, size,
		time.Now().UTC().Format(time.RFC3339Nano))
	return err
}

// UnignoreDuplicateGroup removes one ignored duplicate group. It reports
// whether a stored entry was removed.
func (s *Store) UnignoreDuplicateGroup(ctx context.Context, title, artist string, size int64) (bool, error) {
	result, err := s.db.ExecContext(ctx,
		`DELETE FROM duplicate_ignores WHERE group_key = ?`,
		duplicateGroupKey(title, artist, size))
	if err != nil {
		return false, err
	}
	removed, err := result.RowsAffected()
	if err != nil {
		return false, err
	}
	return removed > 0, nil
}

// IgnoredDuplicateGroups lists ignored duplicate groups in display order.
func (s *Store) IgnoredDuplicateGroups(ctx context.Context) ([]IgnoredDuplicateGroup, error) {
	rows, err := s.db.QueryContext(ctx, `
SELECT title, artist, size, ignored_at
FROM duplicate_ignores
ORDER BY title COLLATE NOCASE, artist COLLATE NOCASE, size`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	groups := make([]IgnoredDuplicateGroup, 0)
	for rows.Next() {
		var group IgnoredDuplicateGroup
		var ignoredAt string
		if err := rows.Scan(&group.Title, &group.Artist, &group.Size, &ignoredAt); err != nil {
			return nil, err
		}
		group.IgnoredAt, _ = time.Parse(time.RFC3339Nano, ignoredAt)
		groups = append(groups, group)
	}
	return groups, rows.Err()
}

func (s *Store) ignoredDuplicateKeySet(ctx context.Context) (map[string]struct{}, error) {
	rows, err := s.db.QueryContext(ctx, `SELECT group_key FROM duplicate_ignores`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	keys := make(map[string]struct{})
	for rows.Next() {
		var key string
		if err := rows.Scan(&key); err != nil {
			return nil, err
		}
		keys[key] = struct{}{}
	}
	return keys, rows.Err()
}
