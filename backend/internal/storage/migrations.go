package storage

import (
	"context"
	"database/sql"
	"fmt"
)

// schemaVersion is stored in SQLite PRAGMA user_version. Every new schema
// change must add the next sequential migration below.
const schemaVersion = 3

const schemaV1 = `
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

const schemaV2 = `
CREATE TABLE IF NOT EXISTS settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
);
`

const schemaV3 = `
CREATE TABLE IF NOT EXISTS play_history (
  track_key TEXT PRIMARY KEY,
  track_json TEXT NOT NULL,
  play_count INTEGER NOT NULL DEFAULT 1,
  last_played_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_play_history_last_played ON play_history(last_played_at DESC);
`

func (s *Store) migrate(ctx context.Context) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return fmt.Errorf("begin database migration: %w", err)
	}
	defer tx.Rollback()

	var version int
	if err := tx.QueryRowContext(ctx, `PRAGMA user_version`).Scan(&version); err != nil {
		return fmt.Errorf("read schema version: %w", err)
	}
	if version > schemaVersion {
		return fmt.Errorf("database schema version %d is newer than supported version %d", version, schemaVersion)
	}
	if version < 1 {
		if err := applyMigration(ctx, tx, 1, schemaV1); err != nil {
			return err
		}
		version = 1
	}
	if version < 2 {
		if err := applyMigration(ctx, tx, 2, schemaV2); err != nil {
			return err
		}
		version = 2
	}
	if version < 3 {
		if err := applyMigration(ctx, tx, 3, schemaV3); err != nil {
			return err
		}
		version = 3
	}
	if err := tx.Commit(); err != nil {
		return fmt.Errorf("commit database migration: %w", err)
	}
	if _, err := s.db.ExecContext(ctx, "PRAGMA foreign_keys = ON"); err != nil {
		return err
	}
	return nil
}

func applyMigration(ctx context.Context, tx *sql.Tx, version int, schema string) error {
	if _, err := tx.ExecContext(ctx, schema); err != nil {
		return fmt.Errorf("apply schema migration %d: %w", version, err)
	}
	if _, err := tx.ExecContext(ctx, fmt.Sprintf("PRAGMA user_version = %d", version)); err != nil {
		return fmt.Errorf("record schema version %d: %w", version, err)
	}
	return nil
}

// SchemaVersion reports the current database schema version.
func (s *Store) SchemaVersion(ctx context.Context) (int, error) {
	var version int
	err := s.db.QueryRowContext(ctx, `PRAGMA user_version`).Scan(&version)
	return version, err
}
