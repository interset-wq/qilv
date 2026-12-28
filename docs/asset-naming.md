# Release Asset Naming Convention

This convention applies to every QILV release built locally with `scripts/release.ps1` or by `.github/workflows/release.yml`.

## Pattern

```
qilv-<version>-<platform>-<arch>[-<variant>].<ext>
```

- `qilv`: fixed lowercase product prefix.
- `<version>`: SemVer without the leading `v` (`2.1.0`, `2.1.0-rc.1`, `3.0.0`). Git tags keep the `v` prefix (`v2.1.0`).
- `<platform>`: `windows`, `android`, `ios`, `macos`, or `linux`.
- `<arch>`: desktop uses `x64`, `arm64`, or `universal`; Android uses the canonical ABI names `arm64-v8a`, `armeabi-v7a`, `x86_64`; iOS distribution IPA uses `release`; iOS simulator build uses `simulator`.
- `[-<variant>]`: optional lowercase variant such as `portable`, `setup`, `release`, or `simulator`.
- `<ext>`: lowercase extension (`zip`, `exe`, `apk`, `aab`, `ipa`, `dmg`, `AppImage`, `tar.gz`).
- No build numbers, dates, git hashes, spaces, underscores, or uppercase letters in filenames.

## Planned asset names

| Platform | Asset | Notes |
| --- | --- | --- |
| Windows | `qilv-<version>-windows-x64-portable.zip` | Current default; Flutter Windows release bundle plus license/notices/docs |
| Windows | `qilv-<version>-windows-arm64-portable.zip` | Reserved if Windows ARM64 builds are enabled |
| Windows | `qilv-<version>-windows-x64-setup.exe` | Reserved for a signed Inno Setup installer |
| Android | `qilv-<version>-android-arm64-v8a.apk` | Signed single-ABI APK |
| Android | `qilv-<version>-android-arm64-v8a.aab` | Signed single-ABI App Bundle |
| Android | `qilv-<version>-android-armeabi-v7a.apk` / `.aab` | Signed single-ABI artifacts |
| Android | `qilv-<version>-android-x86_64.apk` / `.aab` | Signed single-ABI artifacts (emulator/testing) |
| Android | `qilv-<version>-android-universal.apk` / `.aab` | Reserved only if multi-ABI builds are explicitly enabled; current design is single-ABI |
| iOS | `qilv-<version>-ios-release.ipa` | Reserved for a signed App Store/TestFlight build on macOS |
| iOS | `qilv-<version>-ios-simulator.zip` | Reserved for an unsigned simulator build artifact |
| macOS | `qilv-<version>-macos-arm64.dmg` | Reserved; `macos-x64.dmg` and `macos-universal.dmg` follow the same rule |
| Linux | `qilv-<version>-linux-x64.AppImage` | Reserved; `qilv-<version>-linux-x64.tar.gz` for a portable tarball |

Android artifacts are intentionally produced per ABI because the embedded Go core and Flutter libraries share one `--target-platform` ABI; `android-universal` must not be produced unless the build pipeline is changed to build matching multi-ABI Go cores.

## Shared release assets

| Asset | Contents |
| --- | --- |
| `RELEASE_NOTES.md` | The version section extracted from `CHANGELOG.md`; also used as the GitHub Release body |
| `SHA256SUMS.txt` | SHA-256 of every other release asset in the same folder (including `RELEASE_NOTES.md`), one per line: `<64 lowercase hex>  <filename>`, sorted by filename; excludes itself |

Rules:

- `SHA256SUMS.txt` is always regenerated after all platform artifacts and `RELEASE_NOTES.md` are collected, so local `dist/v<version>/` output and GitHub Release assets are identical.
- Files from different platforms must never share a name; each file is self-describing by platform, architecture, and extension.
- Signing is verified before an asset is published: Android APKs must pass `apksigner verify --print-certs` and AABs must pass `jarsigner -verify`. Signing credentials are never embedded in asset names or filenames.
- Git tags use `v<version>` while asset filenames use `<version>`; for example tag `v2.1.0` produces `qilv-2.1.0-android-arm64-v8a.apk`.
- `docs/provider-capabilities.md` and `CHANGELOG.md` stay in the repository and in the Windows portable archive; they are not separate release assets.

## Examples

```
qilv-2.1.0-windows-x64-portable.zip
qilv-2.1.0-android-arm64-v8a.apk
qilv-2.1.0-android-arm64-v8a.aab
qilv-2.1.0-android-armeabi-v7a.apk
qilv-2.1.0-android-armeabi-v7a.aab
qilv-2.1.0-android-x86_64.apk
qilv-2.1.0-android-x86_64.aab
qilv-2.1.0-rc.1-windows-x64-portable.zip
qilv-2.1.0-rc.1-android-arm64-v8a.apk
RELEASE_NOTES.md
SHA256SUMS.txt
```
