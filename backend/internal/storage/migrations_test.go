package storage

import (
	"context"
	"database/sql"
	"path/filepath"
	"strings"
	"testing"
)

func TestMigrationFromLegacyDatabasePreservesData(t *testing.T) {
	ctx := context.Background()
	dbPath := filepath.Join(t.TempDir(), "qilv.db")
	legacy, err := sql.Open(sqliteDriverName, dbPath)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := legacy.ExecContext(ctx, schemaV1); err != nil {
		t.Fatal(err)
	}
	if _, err := legacy.ExecContext(ctx, `
INSERT INTO tracks(path, title, artist, album, format, size, duration, favorite, updated_at)
VALUES('C:\Music\old.flac', 'Old Song', 'Artist', 'Album', 'flac', 1024, 180, 1, '2026-01-01T00:00:00Z')`); err != nil {
		t.Fatal(err)
	}
	if _, err := legacy.ExecContext(ctx, `
INSERT INTO playlists(name, created_at) VALUES('Legacy Mix', '2026-01-01T00:00:00Z')`); err != nil {
		t.Fatal(err)
	}
	if _, err := legacy.ExecContext(ctx, `
INSERT INTO playlist_tracks(playlist_id, track_path, position)
SELECT id, 'C:\Music\old.flac', 0 FROM playlists WHERE name = 'Legacy Mix'`); err != nil {
		t.Fatal(err)
	}
	if err := legacy.Close(); err != nil {
		t.Fatal(err)
	}

	store, err := Open(dbPath)
	if err != nil {
		t.Fatalf("open legacy database: %v", err)
	}
	defer store.Close()
	version, err := store.SchemaVersion(ctx)
	if err != nil || version != schemaVersion {
		t.Fatalf("schema version = %d, err = %v, want %d", version, err, schemaVersion)
	}
	tracks, err := store.Tracks(ctx, "old", 10)
	if err != nil || len(tracks) != 1 || tracks[0].Title != "Old Song" || !tracks[0].Favorite {
		t.Fatalf("legacy tracks = %#v, err = %v", tracks, err)
	}
	playlists, err := store.Playlists(ctx)
	if err != nil || len(playlists) != 1 || playlists[0].Name != "Legacy Mix" || playlists[0].TrackCount != 1 {
		t.Fatalf("legacy playlists = %#v, err = %v", playlists, err)
	}
	if err := store.SetSetting(ctx, "ui.theme", "dark"); err != nil {
		t.Fatal(err)
	}
	if value, err := store.Setting(ctx, "ui.theme"); err != nil || value != "dark" {
		t.Fatalf("setting = %q, err = %v", value, err)
	}
}

func TestMigrationRejectsNewerSchemaVersion(t *testing.T) {
	dbPath := filepath.Join(t.TempDir(), "qilv.db")
	db, err := sql.Open(sqliteDriverName, dbPath)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := db.Exec(`PRAGMA user_version = 999`); err != nil {
		t.Fatal(err)
	}
	_ = db.Close()
	if _, err := Open(dbPath); err == nil || !strings.Contains(err.Error(), "newer than supported") {
		t.Fatalf("Open error = %v, want unsupported newer schema version", err)
	}
}

func TestBackupRoundTripRestoresLibraryButNotConsentOrSecrets(t *testing.T) {
	ctx := context.Background()
	source, err := Open(filepath.Join(t.TempDir(), "source.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer source.Close()
	if _, err := source.AddRoot(ctx, `C:\Music`); err != nil {
		t.Fatal(err)
	}
	if err := source.UpsertTrack(ctx, Track{
		Path: `C:\Music\song.flac`, Title: "Song", Artist: "Artist",
		Album: "Album", Format: "flac", Size: 2048, Duration: 200,
	}); err != nil {
		t.Fatal(err)
	}
	if _, err := source.ToggleFavorite(ctx, `C:\Music\song.flac`); err != nil {
		t.Fatal(err)
	}
	playlist, err := source.CreatePlaylist(ctx, "Mix")
	if err != nil {
		t.Fatal(err)
	}
	if err := source.AddPlaylistTracks(ctx, playlist.ID, []string{`C:\Music\song.flac`}); err != nil {
		t.Fatal(err)
	}
	for key, value := range map[string]string{
		"ui.theme":         "dark",
		"online.enabled":   "true",
		"ai.apiKey":        "secret-key",
		"provider.cookie":  "session-cookie",
		"downloads.layout": "compact",
	} {
		if err := source.SetSetting(ctx, key, value); err != nil {
			t.Fatal(err)
		}
	}
	backup, err := source.ExportBackup(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if backup.Version != 3 {
		t.Fatalf("backup version = %d, want 3", backup.Version)
	}
	if len(backup.Settings) != 2 || backup.Settings["ui.theme"] != "dark" || backup.Settings["downloads.layout"] != "compact" {
		t.Fatalf("backup settings = %#v", backup.Settings)
	}
	for _, forbidden := range []string{"online.enabled", "ai.apiKey", "provider.cookie"} {
		if _, present := backup.Settings[forbidden]; present {
			t.Fatalf("backup leaked sensitive setting %q", forbidden)
		}
	}

	target, err := Open(filepath.Join(t.TempDir(), "target.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer target.Close()
	summary, err := target.ImportBackup(ctx, backup)
	if err != nil {
		t.Fatal(err)
	}
	if summary.Tracks != 1 || summary.Playlists != 1 || summary.Settings != 2 {
		t.Fatalf("import summary = %#v", summary)
	}
	if value, _ := target.Setting(ctx, "ui.theme"); value != "dark" {
		t.Fatalf("restored ui.theme = %q", value)
	}
	if value, _ := target.Setting(ctx, "online.enabled"); value != "" {
		t.Fatalf("online consent was unexpectedly restored: %q", value)
	}
	tracks, err := target.Favorites(ctx)
	if err != nil || len(tracks) != 1 || !tracks[0].Favorite {
		t.Fatalf("restored favorites = %#v, err = %v", tracks, err)
	}
}

func TestLegacySchemaV1DatabaseRoundTripThroughBackup(t *testing.T) {
	ctx := context.Background()
	dbPath := filepath.Join(t.TempDir(), "legacy-v1.db")
	legacy, err := sql.Open(sqliteDriverName, dbPath)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := legacy.ExecContext(ctx, schemaV1); err != nil {
		t.Fatal(err)
	}
	if _, err := legacy.ExecContext(ctx, `PRAGMA user_version = 1`); err != nil {
		t.Fatal(err)
	}
	if _, err := legacy.ExecContext(ctx, `
INSERT INTO library_roots(path, added_at) VALUES('C:\Music', '2025-01-01T00:00:00Z');
INSERT INTO tracks(path, title, artist, album, format, size, duration, favorite, updated_at)
VALUES('C:\Music\one.flac', 'One', 'Artist', 'Album', 'flac', 4096, 200, 1, '2025-01-01T00:00:00Z'),
      ('C:\Music\two.mp3', 'Two', 'Artist', 'Album', 'mp3', 2048, 180, 0, '2025-01-01T00:00:00Z');
INSERT INTO playlists(name, created_at) VALUES('Legacy Mix', '2025-01-01T00:00:00Z');
INSERT INTO playlist_tracks(playlist_id, track_path, position)
SELECT id, 'C:\Music\one.flac', 0 FROM playlists WHERE name = 'Legacy Mix';
INSERT INTO playlist_tracks(playlist_id, track_path, position)
SELECT id, 'C:\Music\two.mp3', 1 FROM playlists WHERE name = 'Legacy Mix';`); err != nil {
		t.Fatal(err)
	}
	if err := legacy.Close(); err != nil {
		t.Fatal(err)
	}

	store, err := Open(dbPath)
	if err != nil {
		t.Fatalf("open v1 database: %v", err)
	}
	defer store.Close()
	if version, err := store.SchemaVersion(ctx); err != nil || version != schemaVersion {
		t.Fatalf("migrated schema version = %d, err = %v, want %d", version, err, schemaVersion)
	}
	if err := store.SetSetting(ctx, "ui.theme", "light"); err != nil {
		t.Fatal(err)
	}
	backup, err := store.ExportBackup(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if backup.Version != 3 || len(backup.Tracks) != 2 || len(backup.Roots) != 1 || len(backup.Playlists) != 1 {
		t.Fatalf("exported legacy backup = %#v", backup)
	}
	if len(backup.Playlists[0].Tracks) != 2 {
		t.Fatalf("exported legacy playlist tracks = %#v", backup.Playlists[0].Tracks)
	}

	restored, err := Open(filepath.Join(t.TempDir(), "restored.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer restored.Close()
	summary, err := restored.ImportBackup(ctx, backup)
	if err != nil {
		t.Fatal(err)
	}
	if summary.Tracks != 2 || summary.Roots != 1 || summary.Playlists != 1 || summary.Settings != 1 {
		t.Fatalf("restored legacy summary = %#v", summary)
	}
	if value, err := restored.Setting(ctx, "ui.theme"); err != nil || value != "light" {
		t.Fatalf("restored setting = %q, err = %v", value, err)
	}
	playlists, err := restored.Playlists(ctx)
	if err != nil || len(playlists) != 1 || playlists[0].TrackCount != 2 {
		t.Fatalf("restored playlists = %#v, err = %v", playlists, err)
	}
}

func TestSchemaV2DatabaseKeepsSettingsAcrossReopen(t *testing.T) {
	ctx := context.Background()
	dbPath := filepath.Join(t.TempDir(), "v2.db")
	store, err := Open(dbPath)
	if err != nil {
		t.Fatal(err)
	}
	if version, err := store.SchemaVersion(ctx); err != nil || version != schemaVersion {
		t.Fatalf("schema version = %d, err = %v, want %d", version, err, schemaVersion)
	}
	if err := store.SetSetting(ctx, "ui.theme", "dark"); err != nil {
		t.Fatal(err)
	}
	if err := store.SetSetting(ctx, "downloads.layout", "compact"); err != nil {
		t.Fatal(err)
	}
	if err := store.Close(); err != nil {
		t.Fatal(err)
	}

	reopened, err := Open(dbPath)
	if err != nil {
		t.Fatalf("reopen v2 database: %v", err)
	}
	defer reopened.Close()
	if version, err := reopened.SchemaVersion(ctx); err != nil || version != schemaVersion {
		t.Fatalf("reopened schema version = %d, err = %v, want %d", version, err, schemaVersion)
	}
	if value, err := reopened.Setting(ctx, "ui.theme"); err != nil || value != "dark" {
		t.Fatalf("reopened ui.theme = %q, err = %v", value, err)
	}
	if value, err := reopened.Setting(ctx, "downloads.layout"); err != nil || value != "compact" {
		t.Fatalf("reopened downloads.layout = %q, err = %v", value, err)
	}
	backup, err := reopened.ExportBackup(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if backup.Version != 3 || len(backup.Settings) != 2 {
		t.Fatalf("v2 backup = %#v", backup)
	}
}

func TestImportLegacyVersionOneBackup(t *testing.T) {
	ctx := context.Background()
	store, err := Open(filepath.Join(t.TempDir(), "qilv.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	legacy := Backup{
		Version: 1,
		Tracks: []Track{{
			Path: `C:\Music\legacy.mp3`, Title: "Legacy", Format: "mp3", Size: 10,
		}},
		Roots:     []Root{{Path: `C:\Music`}},
		Playlists: []BackupPlaylist{{Name: "Legacy", Tracks: []string{`C:\Music\legacy.mp3`}}},
	}
	summary, err := store.ImportBackup(ctx, legacy)
	if err != nil {
		t.Fatal(err)
	}
	if summary.Tracks != 1 || summary.Roots != 1 || summary.Playlists != 1 {
		t.Fatalf("legacy import summary = %#v", summary)
	}
}
