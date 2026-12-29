# Release Process

QILV uses Semantic Versioning and tags releases on `main`. Every tagged release triggers `.github/workflows/release.yml`, which builds signed single-ABI Android APKs and the Windows portable zip and publishes them to a GitHub Release with `SHA256SUMS.txt`.

## Version bump and changelog

```powershell
# Updates backend/internal/version/version.go and app/pubspec.yaml.
# Build number increments automatically and a CHANGELOG heading is inserted
# if one does not exist for the version.
.\scripts\bump-version.ps1 -Version 3.0.0-rc.1
```

Use a SemVer prerelease suffix for release candidates (for example `3.0.0-rc.1`). Edit `CHANGELOG.md` so the version section describes user-visible changes; `scripts/release.ps1` extracts that section into `RELEASE_NOTES.md`.

## Pre-release checks

```powershell
.\scripts\check.ps1
```

Checks must pass before tagging. The script covers `gofmt`, `go vet`, Go tests (including the 10,000-track scale and migration tests), `dart format`, `flutter analyze`, Flutter tests, and the 1,000-line limit for handwritten Go/Dart files.

## Release candidate and stable tag

1. Bump to the release candidate (for example `3.0.0-rc.1`), run checks, smoke-test on the available Android emulator and Windows desktop, commit, and tag `v3.0.0-rc.1`; push `main` and tags.
2. Wait for CI and the Release workflow on the candidate tag; review the produced assets/checksums and fix release-blocking issues.
3. Bump to the stable version, finalize `CHANGELOG.md` and docs, run checks again, commit, and tag `v3.0.0`; push `main` and tags.
4. Optional post-release fixes use patch versions (`v3.0.1`, ...) on `main` with the same checks and tagging flow.

## Build release artifacts

```powershell
# Android release signing credentials are supplied through the environment
# and are never committed:
$env:QILV_ANDROID_KEYSTORE = "C:\secure\qilv-release.keystore"
$env:QILV_ANDROID_KEYSTORE_PASSWORD = "..."
$env:QILV_ANDROID_KEY_ALIAS = "qilv"
$env:QILV_ANDROID_KEY_PASSWORD = "...";

# Default: Windows portable zip + Android arm64-v8a signed APK.
.\scripts\release.ps1 -Platform all

# Build every single-ABI Android APK variant (no universal APK by design):
.\scripts\release.ps1 -Platform android -AndroidArchitectures arm64-v8a,armeabi-v7a,x86_64
```

`scripts/release.ps1` verifies that the requested version matches `backend/internal/version/version.go` and `app/pubspec.yaml`, runs `scripts/check.ps1` unless `-SkipChecks` is passed, and rewrites `dist/v<version>/`. Android builds fail closed when any signing variable is missing. Windows code signing is not available in the current environment; the portable zip contains an unsigned `qilv.exe`.

### GitHub Actions release builds

Pushing a `v*` tag triggers `.github/workflows/release.yml`:

- `prepare` validates that the tag matches the shared version in `backend/internal/version/version.go` and `app/pubspec.yaml`.
- `android` builds signed single-ABI APK files for `arm64-v8a`, `x86_64`, and `armeabi-v7a` using repository secrets (`QILV_ANDROID_KEYSTORE_BASE64`, `QILV_ANDROID_KEYSTORE_PASSWORD`, `QILV_ANDROID_KEY_ALIAS`, `QILV_ANDROID_KEY_PASSWORD`), then verifies each signature with `apksigner verify --print-certs`. The keystore is decoded only into the runner temporary directory. The stable keystore must be kept outside the repository and backed up securely; replacing it changes the Android signing identity.
- `windows` builds the portable zip with `RELEASE_NOTES.md` extracted from `CHANGELOG.md`.
- `publish` downloads all artifacts, writes `SHA256SUMS.txt`, and creates or updates the GitHub Release for the tag.

For an existing tag, run the workflow manually with `workflow_dispatch` and the tag name (for example `gh workflow run release.yml -f tag=v3.0.0`).

All release files follow the naming convention in [`asset-naming.md`](asset-naming.md): `qilv-<version>-<platform>-<arch>[-<variant>].<ext>`, plus `RELEASE_NOTES.md` and `SHA256SUMS.txt`. Both local and GitHub Actions releases include the same asset set.

Outputs from local runs are written to `dist/v<version>/` (ignored by Git):

- `qilv-<version>-windows-x64-portable.zip` — Flutter Windows release bundle plus `LICENSE`, `THIRD_PARTY_NOTICES.md`, and user docs. Windows Authenticode signing and an Inno Setup installer are not available in the current environment; sign the executable/installer with an Authenticode certificate before public distribution if required.
- `qilv-<version>-android-<abi>.apk` — single-ABI release APKs signed with the provided keystore. Android App Bundles are not produced because QILV is not distributed through app stores. Builds fail closed when signing variables are missing.
- `RELEASE_NOTES.md` — extracted from `CHANGELOG.md`; also used as the GitHub Release body.
- `SHA256SUMS.txt` — SHA-256 of every other asset in the folder (including `RELEASE_NOTES.md`), sorted by filename.

Android builds target one ABI at a time; the script and Gradle configuration intentionally reject multi-ABI targets so Go Mobile and Flutter always use the same architecture.

## iOS

iOS release builds require macOS with Xcode, CocoaPods, and Apple signing credentials:

```bash
./scripts/release-ios.sh
```

The script builds the Go `QilvCore.xcframework` with `scripts/build-ios.sh` and runs `flutter build ipa --release --export-method app-store`. This path has not been executed on the Windows development host and must be validated on macOS before TestFlight/App Store submission.

## Release checklist

- [ ] Working tree contains only release changes; `docs/ui-design.html`, `reference/`, and `dist/` are not staged.
- [ ] `scripts/bump-version.ps1` updated shared version and build number.
- [ ] `CHANGELOG.md` has user-visible notes for the version.
- [ ] `scripts/check.ps1` passes.
- [ ] `scripts/release.ps1` produces artifacts and `SHA256SUMS.txt`.
- [ ] Android artifacts are signed with the production keystore (verify with `apksigner verify --print-certs`).
- [ ] Windows artifacts are reviewed; sign installers/executables if an Authenticode certificate is available.
- [ ] iOS archive is built and uploaded on macOS (TestFlight) before store submission.
- [ ] Tag pushed (`git push origin main --tags`); Release workflow published assets and `SHA256SUMS.txt`.
- [ ] Post-release fixes follow `v3.0.x` patch tags.
