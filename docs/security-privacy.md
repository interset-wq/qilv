# Security, Privacy, and License Review

This review covers the v3.0.0 codebase and its release inputs. No production signing keys, provider cookies, or AI API keys are stored in this repository.

## Local API and token handling

- The desktop core binds to `127.0.0.1` only; the mobile embedded core binds to an ephemeral loopback port (`127.0.0.1:0`) and returns the active port to Flutter.
- Android/iOS generate a random 256-bit URL-safe token per install and keep it in `flutter_secure_storage`. The Go core requires `X-Qilv-Token` on every authenticated endpoint using constant-time comparison (`crypto/subtle`).
- The Windows portable release bundles `qilv-core.exe`; `qilv.exe` generates a random per-install token, stores it in Windows secure storage, and passes it to the bundled core via the process environment (falling back to a per-process token if secure storage is unavailable). The core still binds only to `127.0.0.1`.
- The desktop development fallback token (`qilv-local-dev`) is only used when the app runs without a bundled core and without `QILV_API_TOKEN` (the source-checkout development workflow).
- Request logging records only the HTTP method and path (`log.Printf("%s %s", r.Method, r.URL.Path)`); tokens, cookies, API keys, and request bodies are never logged.
- JSON responses use `Cache-Control: no-store` and `X-Content-Type-Options: nosniff`.
- Request bodies are capped at 4 MiB and JSON decoding rejects unknown fields.

## Provider cookies and online consent

- Online playback, quality probing, lyrics, and downloads are disabled until the user accepts the online usage notice (`POST /api/v1/sources/online` with `accepted: true`).
- Provider cookies are entered in the source settings sheet, stored only in platform secure storage, and forwarded per request to the local Go core over the loopback API. They are not written to SQLite, sent to other providers, or included in backups.
- Search credentials are sent only for the selected matching source.
- Provider data such as `extra` metadata and `is_vip` flags is preserved rather than dropped, so capability decisions remain truthful.
- QILV does not bypass DRM, scrape unauthorized endpoints, or embed provider credentials in the repository.

## AI assistant

- The assistant uses a user-configured OpenAI-compatible endpoint. The endpoint, model, API key, opt-in flag, tool permissions, write-tools master switch, and local history are stored in `flutter_secure_storage`.
- Library context is opt-in (`includeLibrary`, default off). When enabled, only track titles, artists, and albums are sent; file paths are never included.
- History is capped (40 stored messages, 12 sent per request), and users can clear history or stop generation.
- Read-only tools are individually switchable; local read-only tools are on by default and online tools are off by default. Tool results never include file paths or stream URLs, are capped at 16 KB, and are wrapped as untrusted data. Prompt-injection defenses are described in [`assistant.md`](assistant.md).
- Write tools (favorite, playlist add/remove, library metadata edit) are disabled by default (`enableWrites=false`), require an explicit in-app confirmation button for every action (single-use id, five-minute expiry), and append a bounded audit entry to `<core data dir>/assistant_audit.jsonl` without paths, API keys, or cookies.
- The desktop/Android core logs only HTTP method and path; assistant request bodies, model responses, tool arguments, and secrets are never logged. Provider errors never echo the API key.

## Downloads

- Downloads are saved only inside `<core data dir>/downloads/`; file names are sanitized and all removals are restricted to that directory.
- Provider stream URLs are short-lived secrets: they are held in memory only and are not persisted to `jobs.json` or returned in job listings.
- Download records store SHA-256 checksums and deduplicate identical content. Partial files are written to `.part` files and finalized only on completion.
- Original local audio bytes are kept as-is unless the user explicitly runs local conversion (which writes a new file) and never modifies the original. Downloaded media tags/covers are rewritten only when the user enables the corresponding download preferences.

## Backups and database

- JSON backups include library roots, tracks (including favorites), playlists, pending organize batches (including SAF relative paths), and non-sensitive settings.
- Backup import and export explicitly exclude online consent (`online.*`) and any setting containing `token`, `secret`, `cookie`, `password`, `credential`, `key`, or `auth`. Restoring a backup never enables online features without a new explicit consent.
- SQLite schema migrations use `PRAGMA user_version` with sequential migrations and refuse databases from newer, unsupported schemas.
- Android uses `/data/data/<package>/...` app-private storage; SAF tracks remain `content://` URIs. Scanning, playback, metadata calibration (including batch `编辑信息`), and cover completion never modify the documents; only explicit confirmed tag writing copies to a temporary file and writes back through `ContentResolver` when Android grants write access, confirmed batch lyrics completion may create a new sibling `.lrc` document inside a write-granted SAF folder without overwriting existing files, and confirmed organize actions may rename/move SAF documents, create subfolders inside the granted folder tree, and move their `.lrc` sidecars without overwriting existing files.

## Dependency and license review

- QILV is licensed `AGPL-3.0-only`.
- `github.com/guohuiyuan/music-lib` is AGPL-3.0; it is enclosed behind `backend/internal/sources` adapters. Binary distributions must include the AGPL license and provide corresponding source access/relink information as required by AGPL/GPL terms.
- `media_kit` bundles `libmpv` and platform audio libraries under LGPL-2.1-or-later/GPL-compatible terms; include upstream notices and license texts in distributions and preserve relinking rights for LGPL components.
- Go SQLite drivers: `modernc.org/sqlite` (BSD-3-Clause) on desktop, `github.com/mattn/go-sqlite3` (MIT, SQLite public domain) on Android.
- Flutter packages (`audio_service`, `audio_session`, `file_picker`, `flutter_secure_storage`, `flutter_svg`, `http`, `material_ui`, `path_provider`, `provider`, `shared_preferences`, `cupertino_icons`) are listed with their licenses in `app/pubspec.lock`; see `THIRD_PARTY_NOTICES.md` and include the authoritative license texts with release artifacts.
- No telemetry, analytics, or crash-reporting SDK is included.

## Release verification

- `scripts/check.ps1` runs `gofmt`, `go vet`, Go tests (including migrations, backups, capability gating, downloads, and scale budgets), `dart format`, `flutter analyze`, Flutter tests, and the 1,000-line source limit check.
- Release builds are produced by `scripts/release.ps1` locally or by `.github/workflows/release.yml` on tag pushes. Android release tasks fail closed when signing environment variables are missing, preventing accidentally shipping debug-signed APKs.
- The Android release keystore and passwords live only in local secure storage and GitHub Actions repository secrets (`QILV_ANDROID_KEYSTORE_BASE64`, `QILV_ANDROID_KEYSTORE_PASSWORD`, `QILV_ANDROID_KEY_ALIAS`, `QILV_ANDROID_KEY_PASSWORD`); they are decoded only on release runners, never committed, and never printed in workflow logs.
- Remaining limitations are tracked in `docs/known-issues.md`: iOS was not compiled on Windows, no physical Android device was available (single-ABI `arm64-v8a`/`armeabi-v7a` debug APKs were built locally but not run on hardware), and no Windows Authenticode certificate was available in this environment. Android release signing is performed in the release workflow from repository secrets and verified with `apksigner verify --print-certs`.
