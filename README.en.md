# QILV

QILV is a local-first, cross-platform music app. Its Go core owns the library, music sources, and audio tools; Flutter provides desktop and mobile clients. The toolbox and AI assistant are first-class product features.

## Status

The MVP currently supports Windows desktop library indexing, search and playback, favorites and playlists, multi-source search, duplicate-candidate inspection, and an AI assistant using an OpenAI-compatible API. Android/iOS core-process startup and system-folder authorization are still in development; this is not yet a complete mobile release.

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

Desktop folder selection uses the native directory picker. Android's Storage Access Framework returns `content://` grants that are not yet connected to the Go scanner, and mobile core-process lifecycle integration is incomplete. Online search currently displays provider metadata only; playback/download must be integrated according to each provider's capabilities and authorization. The assistant requires a user-configured OpenAI-compatible API; its key is stored in device secure storage.

## License

AGPL-3.0-only. See [`LICENSE`](LICENSE).
