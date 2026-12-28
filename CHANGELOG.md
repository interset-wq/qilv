# Changelog

All notable changes to QILV are documented here. Versions follow Semantic Versioning.

## v1.1.0 — Cross-platform foundation

- Android embeds the Go core on an ephemeral loopback port and returns the active port to Flutter.
- Each mobile install generates a random local API token stored in platform secure storage; development builds no longer use a shared hard-coded token on Android.
- Go core health reports the shared application version.
- Single-ABI Android build script, local check script, CI workflow, and source line-limit check.
- Android 16 x86_64 emulator verification: embedded core startup, SAF scanning, persisted directory access, cached playback, and responsive library layout.
