# Performance and Scale Budgets

These budgets are checked by automated tests so regressions fail CI, and were measured on the Windows 11 development host on 2026-12-29 (Go 1.26.5, SQLite via `modernc.org/sqlite`).

## Budgets

| Area | Budget | Verification |
| --- | --- | --- |
| Core startup + health | <= 2 seconds | `TestStartupAndHealthWithinBudget` (`backend/internal/core`) |
| Large library (10,000 tracks) | <= 20 seconds per operation; seed/import/query/favorites/duplicates/export/restore | `TestLargeLibraryQueryDuplicatesAndBackupBudget` (`backend/internal/storage`) |
| Playback cache | <= 512 MB hard cap on Android, with usage display and clear action | `MainActivity.kt` (`pruneAudioCache`, `cacheInfo`, `clearCache`) and toolbox cache controls |
| Online download memory | Streams directly to disk with a 32 KiB buffer; no full-file buffering in memory | `backend/internal/downloads/manager.go` |
| Database migration / backup round-trip | Legacy `v1.x` database schemas migrate in place; `v1` and `v2` backups import into current schema | `backend/internal/storage/migrations_test.go` |

## Latest local measurements

- Core startup + health round trip: `23.2 ms` (`go test -run TestStartupAndHealthWithinBudget -v ./internal/core`).
- 10,000-track library test (`go test -run TestLargeLibraryQueryDuplicatesAndBackupBudget -v ./internal/storage`):
  - seed + import backup: `204.5 ms`
  - keyword query (capped at 100 rows): `5.9 ms`
  - favorites listing (1,000 rows): `6.4 ms`
  - duplicate scan (100 duplicate tracks / 50 groups): `5.9 ms`
  - backup export (10,000 tracks): `18.9 ms`
  - restore into a second database: `209.0 ms`
- Migration and backup tests (`go test -run "TestMigration|TestBackup|TestLegacySchema|TestSchemaV2|TestImportLegacy" -v ./internal/storage`) cover:
  - opening a legacy `v1.x` schema database and migrating it to schema `v2`;
  - exporting the migrated legacy database and restoring it into a fresh database, preserving roots, tracks, favorites, playlists, and non-sensitive settings;
  - reopening a current `v2` database without losing settings;
  - importing a `v1` backup file;
  - excluding consent, AI keys, provider cookies, and other sensitive settings from backups.
- Playback cache: Android staging copies are stored in the app-private `cache/qilv-audio` directory and pruned oldest-first to stay under the 512 MB cap before each new copy; the toolbox displays current usage and clears the cache after confirmation. On-device timing was not re-measured on physical Android hardware because no device was attached.
- Mobile UI responsiveness on large libraries still depends on device storage/SQLite speed and was not measured on physical devices; Android verification used a small test library on the x86_64 emulator.

## Notes

- SQLite uses a single writer connection (`SetMaxOpenConns(1)`) to avoid lock contention; bulk operations such as backup import run inside one transaction.
- Tall lists in Flutter use `ListView`/`ListView.builder` where the dataset can grow; the toolbox duplicate list is built from the local result set and may need pagination if libraries grow far beyond 10,000 tracks with many duplicates.
- `GET /api/v1/tracks` caps a single response at 500 rows (default 200); large libraries rely on search/filter queries and lazy list building rather than loading every row at once.
