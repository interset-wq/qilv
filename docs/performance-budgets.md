# Performance and Scale Budgets

These budgets are checked by automated Go tests so regressions fail CI, and were measured on the Windows 11 development host on 2026-12-28.

## Budgets

| Area | Budget | Verification |
| --- | --- | --- |
| Core startup + health | <= 2 seconds | `TestStartupAndHealthWithinBudget` (`backend/internal/core`) |
| Large library (5,000 tracks) | <= 20 seconds per operation; seed/import/query/duplicates/export/restore | `TestLargeLibraryQueryDuplicatesAndBackupBudget` (`backend/internal/storage`) |
| Playback cache | <= 512 MB hard cap on Android, with usage display and clear action | Android bridge implementation in `MainActivity.kt` and toolbox cache controls |
| Online download memory | Streams directly to disk with a 32 KiB buffer; no full-file buffering in memory | `backend/internal/downloads/manager.go` |

## Latest local measurements

- Core startup + health round trip: typically a few milliseconds locally (asserted under 2 seconds in tests; run `go test -run TestStartupAndHealthWithinBudget -v ./internal/core` for the exact value on your machine).
- 5,000-track library test (`go test -run TestLargeLibraryQueryDuplicatesAndBackupBudget -v ./internal/storage`):
  - import: ~83 ms
  - query: ~2 ms
  - duplicate scan (50 groups): ~3 ms
  - backup export: ~8 ms
  - restore into a second database: ~87 ms
- Mobile UI responsiveness on large libraries still depends on device storage/SQLite speed and was not measured on physical devices; Android verification used a small test library on an x86_64 emulator.

## Notes

- SQLite uses a single writer connection (`SetMaxOpenConns(1)`) to avoid lock contention; bulk operations such as backup import run inside one transaction.
- Tall lists in Flutter use `ListView`/`ListView.builder` where the dataset can grow; the toolbox duplicate list is built from the local result set and may need pagination if libraries grow far beyond 5,000 tracks with many duplicates.
