# Platform Support Matrix

Last verified on 2026-12-29 on the Windows 11 development host (Flutter 3.50.2 / Go 1.26.5), with an Android 16 x86_64 emulator (`Medium_Tablet`, API 36). Additional Android physical-device verification on 2027-01-02 covered download publishing to public `Music/qilv/` and tag embedding using a temporary debug-signed package id (see [`known-issues.md`](known-issues.md)). For `v3.0.0` (and the `v3.0.0-rc.1` candidate), the Windows portable release was smoke-tested locally, single-ABI `arm64-v8a`/`armeabi-v7a` debug APKs were built locally, `v3.0.0-rc.1` assets were published and checksum-verified by the release workflow, and the x86_64 debug APK was smoke-tested on the Android emulator (core startup plus Library, Discover, and Assistant pages).

| Capability | Windows | Android | iOS | macOS / Linux |
| --- | --- | --- | --- | --- |
| Local library scan | Verified (folder picker, scanner, 10,000-track scale test) | Verified on x86_64 emulator via SAF (`content://`) | Source/config only; app-managed import via document picker, not compiled | Not verified |
| Local playback | Verified | Verified on x86_64 emulator with private cache (512 MB cap) | Source/config only (`audio_session`/`media_kit`), not compiled | Not verified |
| Background playback / media session | N/A | Verified on x86_64 emulator (`audio_service`, notification, lock screen) | Configured in `Info.plist`, not compiled | Not verified |
| Favorites / playlists / search | Verified | Verified on x86_64 emulator | Shared Flutter/Go code, not compiled | Not verified |
| Music toolbox (metadata, tag writing, organize, lyrics, backup, M3U, duplicates) | Verified | Verified metadata editing on emulator; tag writing supports filesystem paths and `content://` write-back through `ContentResolver`, SAF documents support `.lrc` sibling lyrics read/write, and SAF organize uses `DocumentsContract` rename/move with native undo (Android write permission required; native write-back, SAF lyrics, and SAF organize compile-verified via `:app:compileDebugKotlin` but not yet device-verified); MediaStore organize is skipped; backup/lyrics shared | Shared code, not compiled | Not verified |
| AI assistant (streaming, opt-in library context, tools) | Verified with mocked provider tests and UI | UI present on emulator; live provider not exercised | Shared code, not compiled | Not verified |
| Online search | Verified against live providers (partial results/errors shown truthfully) | Verified on emulator (`kuwo` returned results; `netease` 403 and others 0 shown as errors/empty) | Shared code, not compiled | Not verified |
| Online playback / lyrics / downloads | Endpoint + download manager verified with mock providers and local HTTP server | Consent, source capability/cookie sheet, quality probing, track action sheet, and public `Music/qilv/` publishing verified on emulator and physical arm64 device | Shared code, not compiled | Not verified |
| Portable / release package | `qilv-<version>-windows-x64-portable.zip` built with `scripts/release.ps1`, includes `qilv-core.exe`; extracted zip smoke-tested (auto-start core, token-protected health check, clean exit); `v3.0.0-rc.1` release asset checksum-verified | Single-ABI debug APKs for `arm64-v8a` and `armeabi-v7a` built locally; release APKs signed and verified in the GitHub Actions release workflow using repository secrets (`v3.0.0-rc.1` published) | `scripts/release-ios.sh` provided but unverified (no macOS/Xcode) | Not configured |
| Physical device verification | N/A | Partial: arm64 device verified download publishing/tag embedding with a temporary debug-signed package id; full platform release matrix remains unverified | Not performed | N/A |

## Notes

- Android release builds are single-ABI only (`arm64-v8a`, `armeabi-v7a`, `x86_64`); no universal APK is produced to keep the Go core and Flutter ABI identical. Local builds reject release mode unless keystore environment variables are provided (fail closed).
- The Android 17 preview `Medium_Phone` emulator image had a system DocumentsUI issue hiding folders; verification used Android 16 x86_64 `Medium_Tablet` instead.
- Windows portable builds bundle an unsigned `qilv-core.exe` and `qilv.exe`; no Authenticode certificate or Inno Setup installer was available in this environment.
- Provider availability varies by network region, account entitlement, and provider policy; QILV reports provider failures instead of fabricating results.
- iOS/macOS targets require macOS with Xcode/CocoaPods; source, `Info.plist` background-audio configuration, document picker, and build scripts are kept ready but were not compiled here.
