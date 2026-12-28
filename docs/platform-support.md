# Platform Support Matrix

Last verified on 2026-12-28 on the Windows 11 development host with an Android 16 x86_64 emulator (`Medium_Tablet`, API 36) and Flutter 3.50.2 / Go 1.26.5.

| Capability | Windows | Android | iOS | macOS / Linux |
| --- | --- | --- | --- | --- |
| Local library scan | Verified (folder picker, scanner) | Verified on x86_64 emulator via SAF (`content://`) | Source/config only; app-managed import via document picker, not compiled | Not verified |
| Local playback | Verified | Verified on x86_64 emulator with private cache (512 MB cap) | Source/config only (`audio_session`/`media_kit`), not compiled | Not verified |
| Background playback / media session | N/A | Verified on x86_64 emulator (`audio_service`, notification, lock screen) | Configured in `Info.plist`, not compiled | Not verified |
| Favorites / playlists / search | Verified | Verified on x86_64 emulator | Shared Flutter/Go code, not compiled | Not verified |
| Music toolbox (metadata, lyrics, backup, M3U, duplicates) | Verified | Verified metadata editing on emulator; backup/lyrics shared | Shared code, not compiled | Not verified |
| AI assistant (streaming, opt-in library context) | Verified with mocked provider tests and UI | UI present on emulator; live provider not exercised | Shared code, not compiled | Not verified |
| Online search | Verified against live providers (partial results/errors shown truthfully) | Verified on emulator (`kuwo` returned results; `netease` 403 and others 0 shown as errors/empty) | Shared code, not compiled | Not verified |
| Online playback / lyrics / downloads | Endpoint + download manager verified with mock providers and local HTTP server | Consent, source capability/cookie sheet, quality probing, and track action sheet verified on emulator | Shared code, not compiled | Not verified |
| Signed release artifacts | Portable zip scripted (unsigned; no Authenticode cert available) | Release APK/AAB scripted with env keystore; release task fails without signing inputs | `scripts/release-ios.sh` provided but unverified (no macOS/Xcode) | Not configured |
| Physical device verification | N/A | Not performed (no physical device available) | Not performed | N/A |

## Notes

- Android release builds are single-ABI only (`arm64-v8a`, `armeabi-v7a`, `x86_64`); no universal APK is produced to keep the Go core and Flutter ABI identical.
- The Android 17 preview `Medium_Phone` emulator image had a system DocumentsUI issue hiding folders; verification used Android 16 x86_64 `Medium_Tablet` instead.
- Provider availability varies by network region, account entitlement, and provider policy; QILV reports provider failures instead of fabricating results.
