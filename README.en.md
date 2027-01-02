# QILV

QILV is a local-first, cross-platform music app. Its Go core owns the library, music sources, and audio tools; Flutter provides desktop and mobile clients. The toolbox and AI assistant are first-class product features.

## Status

`v3.1.0` combines the Windows desktop and Android clients: local library indexing, sorting, search and playback, queue/shuffle/repeat, crossfade, volume normalization, background media session and lock-screen controls, favorites and playlists, a music toolbox (library metadata, in-place audio tag writing, file renaming/folder organizing, missing cover and lyrics completion, lyrics, JSON backup, M3U import/export with same-name merge/rename/replace, duplicate candidates, cache and online download management), an opt-in streaming OpenAI-compatible AI assistant (read-only tools plus confirmation-gated write tools), and capability-gated online search/playback/lyrics/downloads. The Windows portable release bundles `qilv-core.exe` and starts it with a per-install token automatically. Android Go-core startup, SAF library scanning, cached playback, metadata editing, background playback, public music library downloads, and online UI flows have been verified on emulators and physical devices, and single-ABI `arm64-v8a`/`armeabi-v7a` debug APKs were built locally. iOS source and build scripts exist but have not been compiled on macOS/Xcode. See [`docs/platform-support.md`](docs/platform-support.md) for details.

## Stack

- Go for the local music core, SQLite, source adapters, jobs, and API
- Flutter for Windows, Android, iOS, macOS, Linux, and web clients
- [`music-lib`](https://github.com/guohuiyuan/music-lib) for online music-source integrations

## Local development

Requires Go 1.26+, Flutter stable, and Dart. Windows desktop is the first verified target.

```powershell
# Terminal 1: start the Go core
cd backend
go run ./cmd/qilv-core

# Terminal 2: start the Flutter desktop client
cd app
flutter pub get
flutter run -d windows
```

In development the core binds only to `127.0.0.1:43821` by default and stores data in the user config directory under `QILV/qilv.db`. Set `QILV_DATA_DIR` to change the data directory and `QILV_PORT` to change the port. The client and core must use the same `QILV_API_TOKEN`. The Windows portable release bundles `qilv-core.exe`; launching `qilv.exe` generates and securely stores a per-install token, starts the core automatically, and stops it on exit. `QILV_API_TOKEN` and `QILV_DATA_DIR` still override the development configuration.

On launch, desktop builds automatically scan `~/Music` (or `XDG_MUSIC_DIR`), and Android automatically scans the device `Music` folder through MediaStore once audio permission is granted. The native directory picker and the Storage Access Framework (SAF) remain available for adding other music folders manually. Returning to the app can automatically refresh known roots; desktop rescans prune tracks removed from disk while preserving user-edited library metadata. Settings → 曲库与扫描 lists added folders and lets you remove a folder after confirmation; removing only clears the folder record and its indexed tracks without deleting files or Android documents. Tracks are indexed by local path or `content://` URI and staged in the app-private cache (capped at 512 MB) when Android playback starts; scanning and playback do not modify originals. From a track menu or batch selection you can explicitly choose `写入音频标签` / `写入标签` after confirmation to write library title/artist/album and an existing cached cover into local MP3/FLAC/M4A files; Android `content://` tracks are copied to a fresh temporary file, tagged, and written back through Android `ContentResolver` (requiring write permission for the track or SAF folder; folder picker now requests persistent read/write access). SAF folder tracks can also read and write same-name `.lrc` lyrics sidecars without overwriting existing files. Local batch pages also offer `编辑信息` to update library display title, artist, or album for selected tracks (including `content://` tracks) without touching audio files, tags, or covers. You can also choose `整理文件` to rename local files or organize them into artist/album subfolders with templates, without overwriting existing files; the library index, playlists, favorites, history, listening statistics, cached covers, same-name `.lrc` sidecars, and the live playback queue follow the new paths. Android SAF folder documents are also supported through the system document APIs (rename, move, and create subfolders inside the granted folder; write permission required), while MediaStore tracks remain skipped. After organizing, the result dialog can undo the batch, or Toolbox → `撤销文件整理` can restore the most recent batch; occupied original paths are skipped without overwriting and partial failures stay retryable. Android builds use an NDK/cgo SQLite driver while desktop builds keep the pure-Go driver, avoiding Android x86_64 seccomp blocking of the legacy `stat`/`lstat` syscalls. Online playback and download are disabled by default and require accepting the online usage notice from the Discover page first. Each provider's real capabilities, cookie requirements, region notes, and authorization terms are documented in [`docs/provider-capabilities.md`](docs/provider-capabilities.md) and exposed via `GET /api/v1/sources`. Online playback only resolves streams for content you are authorized to access; downloads are saved to the public music library (`~/Music/qilv/` on desktop and `Music/qilv/` on Android) with SHA-256 deduplication and optional format conversion, metadata tags, and embedded covers, without DRM bypass. Provider cookies live only in device secure storage and are never written to the database. The assistant tab is optional and appears only after enabling it in Settings and saving an API key; the key is stored in device secure storage.

Android builds target one ABI at a time. The script applies the same architecture to the Flutter APK and the Go Mobile core instead of packaging every ABI. Windows Android Studio emulators usually use `x86_64`:

```powershell
.\scripts\build-android.ps1 -Architecture x86_64 -Mode debug
```

Supported architectures are `x86_64`, `arm64-v8a`, and `armeabi-v7a`; modes are `debug`, `profile`, and `release`. Install Go, the Android SDK, and the NDK, and accept the relevant Android SDK licenses yourself. Core startup, SAF authorization/scanning, persisted access after restart, and cached playback have been verified on a local Android 16 x86_64 emulator; physical-device verification is still needed.

## Documentation and releases

- FAQ: [`docs/faq.md`](docs/faq.md)
- Platform support matrix: [`docs/platform-support.md`](docs/platform-support.md)
- Known issues and limitations: [`docs/known-issues.md`](docs/known-issues.md)
- Provider capability/authorization matrix: [`docs/provider-capabilities.md`](docs/provider-capabilities.md)
- `music-lib` capability inventory and integration opportunities: [`docs/music-lib-capabilities.md`](docs/music-lib-capabilities.md)
- `v2.x.x → v3.0.0` development roadmap: [`docs/roadmap-v3.md`](docs/roadmap-v3.md)
- Release asset naming convention: [`docs/asset-naming.md`](docs/asset-naming.md)
- Security, privacy, and license review: [`docs/security-privacy.md`](docs/security-privacy.md)
- AI assistant tools, permissions, and data flow: [docs/assistant.md](docs/assistant.md)
- Release process and signing inputs: [`docs/release-process.md`](docs/release-process.md)
- Performance budgets: [`docs/performance-budgets.md`](docs/performance-budgets.md)

Bump versions with `.\scripts\bump-version.ps1 -Version <version>`; build artifacts with `.\scripts\release.ps1` into `dist/v<version>/` with `SHA256SUMS.txt`. Android release builds require keystore environment variables and fail closed when they are missing. iOS builds run `scripts/release-ios.sh` on macOS.

## License

AGPL-3.0-only. See [`LICENSE`](LICENSE).
