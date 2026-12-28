# QILV

QILV is a local-first, cross-platform music app. Its Go core owns the library, music sources, and audio tools; Flutter provides desktop and mobile clients. The toolbox and AI assistant are first-class product features.

## Status

The MVP currently supports Windows desktop library indexing, search and playback, favorites and playlists, multi-source search, duplicate-candidate inspection, and an AI assistant using an OpenAI-compatible API. Android Go-core startup, SAF library scanning, and cached playback have been verified on an x86_64 emulator; iOS support remains in development, so this is not yet a complete mobile release.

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

The core binds only to `127.0.0.1:43821` by default and stores data in the user config directory under `QILV/qilv.db`. Set `QILV_DATA_DIR` to change the data directory and `QILV_PORT` to change the port. The client and core must use the same `QILV_API_TOKEN`. The development default is `qilv-local-dev`; production packaging must generate and securely store a unique token per device.

Desktop folder selection uses the native directory picker. Android uses the Storage Access Framework (SAF) to authorize and scan music folders. Tracks are indexed by `content://` URI and staged in the app-private cache (capped at 512 MB) when playback starts; originals are not modified. Android builds use an NDK/cgo SQLite driver while desktop builds keep the pure-Go driver, avoiding Android x86_64 seccomp blocking of the legacy `stat`/`lstat` syscalls. Online search currently displays provider metadata only; playback/download must be integrated according to each provider's capabilities and authorization. The assistant requires a user-configured OpenAI-compatible API; its key is stored in device secure storage.

Android builds target one ABI at a time. The script applies the same architecture to the Flutter APK and the Go Mobile core instead of packaging every ABI. Windows Android Studio emulators usually use `x86_64`:

```powershell
.\scripts\build-android.ps1 -Architecture x86_64 -Mode debug
```

Supported architectures are `x86_64`, `arm64-v8a`, and `armeabi-v7a`; modes are `debug`, `profile`, and `release`. Install Go, the Android SDK, and the NDK, and accept the relevant Android SDK licenses yourself. Core startup, SAF authorization/scanning, persisted access after restart, and cached playback have been verified on a local Android 16 x86_64 emulator; physical-device verification is still needed.

## License

AGPL-3.0-only. See [`LICENSE`](LICENSE).
