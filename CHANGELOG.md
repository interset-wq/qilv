# Changelog

All notable changes to QILV are documented here. Versions follow Semantic Versioning.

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
