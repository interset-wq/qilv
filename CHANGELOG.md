# Changelog

All notable changes to QILV are documented here. Versions follow Semantic Versioning.

## v1.5.0 — AI assistant

- Added streaming assistant responses over SSE (`POST /api/v1/assistant/chat/stream`) with a JSON fallback, incremental answer rendering, and a stop-generation control.
- Added local conversation history stored in platform secure storage, a clear-conversation action, and a 40-message history cap with a 12-message request window.
- Made library context explicit opt-in (`includeLibrary`, default off); only track title, artist, and album are sent and local file paths are never included.
- Added OpenAI-compatible provider settings (endpoint, model, API key) persisted in platform secure storage; keys never appear in logs or responses.
- Added mocked-provider tests for streaming deltas and library-consent gating.

## v1.4.0 — Music toolbox (phase 1)

- Added library-side metadata editing for title, artist, and album without touching original audio files (`POST /api/v1/tracks/metadata`).
- Added local lyrics sidecar reading (`.lrc` next to local files) with a track-row lyrics sheet (`GET /api/v1/tracks/lyrics`).
- Added JSON backup export and additive merge import for roots, tracks, favorites, and playlists (`GET/POST /api/v1/backup`), exposed in the toolbox with native file save/open dialogs.
- Added M3U playlist export (`GET /api/v1/playlists/{id}/export?format=m3u`) and toolbox export actions.
- Added clearer duplicate-candidate explanations in the toolbox; duplicate handling remains inspection-only.

## v1.3.0 — iOS local-first client

- Added `scripts/build-ios.sh` to build the Go core as `QilvCore.xcframework` with gomobile on macOS.
- Added an iOS `qilv/ios` method channel in `AppDelegate.swift` that starts/stops the token-protected Go core and returns the ephemeral loopback port.
- Added `AppleLibraryBridge`: the iOS document picker imports audio files into an app-managed `Documents/qilv-import` folder that the shared Go scanner indexes; rescan reuses the stored root.
- Linked `QilvCore.xcframework` in the Xcode project, configured `UIBackgroundModes: audio`, local networking, and file sharing keys for iOS.
- Note: the iOS target requires macOS and Xcode; it could not be compiled or device-tested on the Windows development host.

## v1.2.0 — Local library and playback

- Android background playback through `audio_service` with a media notification, lock-screen controls, audio focus, and persisted foreground service while the app is backgrounded.
- Persisted playback queue and position with shuffle, repeat modes (off/all/one), an expandable queue sheet, and an inline playback error banner with retry.
- SAF rescanning reports progress, supports cancellation, handles revoked permissions, and prunes tracks removed from a folder after a completed scan (`POST /api/v1/library/prune`).
- Playback cache usage and clear-cache controls in the toolbox, with the 512 MB cache cap enforced in the Android bridge.
- Responsive player bar/queue layout for narrow phones, tablets, and desktop.

## v1.1.0 — Cross-platform foundation

- Android embeds the Go core on an ephemeral loopback port and returns the active port to Flutter.
- Each mobile install generates a random local API token stored in platform secure storage; development builds no longer use a shared hard-coded token on Android.
- Go core health reports the shared application version.
- Single-ABI Android build script, local check script, CI workflow, and source line-limit check.
- Android 16 x86_64 emulator verification: embedded core startup, SAF scanning, persisted directory access, cached playback, and responsive library layout.
