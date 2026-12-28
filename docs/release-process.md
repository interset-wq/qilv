# Release Process

QILV uses Semantic Versioning and tags releases on `main`. Until `v2.0.0`, only Git tags are created (no GitHub Releases). From `v2.0.0` onward, tagged source plus locally built artifacts and `SHA256SUMS.txt` may be attached to a GitHub Release.

## Version bump and changelog

```powershell
# Updates backend/internal/version/version.go and app/pubspec.yaml.
# Build number increments automatically and a CHANGELOG heading is inserted
# if one does not exist for the version.
.\scripts\bump-version.ps1 -Version 2.0.1
```

For a release candidate use a SemVer prerelease suffix, for example `2.0.0-rc.1`. Edit `CHANGELOG.md` so the version section describes user-visible changes; `scripts/release.ps1` extracts that section into `RELEASE_NOTES.md`.

## Pre-release checks

```powershell
.\scripts\check.ps1
```

Checks must pass before tagging. The script covers `gofmt`, `go vet`, Go tests, `dart format`, `flutter analyze`, Flutter tests, and the 1,000-line limit for handwritten Go/Dart files.

## Release candidate and stable tag

1. Bump to `2.0.0-rc.1`, run checks, smoke-test on the available Android emulator and Windows desktop, commit, and tag `v2.0.0-rc.1`; push `main` and tags.
2. After fixing release-blocking issues, bump to the stable version, finalize `CHANGELOG.md` and docs, run checks again, commit, and tag `v2.0.0`; push `main` and tags.
3. Optional post-release fixes use patch versions (`v2.0.1`, `v2.0.2`, ...) on `main` with the same checks and tagging flow.

## Build release artifacts

```powershell
# Android release signing credentials are supplied through the environment
# and are never committed:
$env:QILV_ANDROID_KEYSTORE = "C:\secure\qilv-release.keystore"
$env:QILV_ANDROID_KEYSTORE_PASSWORD = "..."
$env:QILV_ANDROID_KEY_ALIAS = "qilv"
$env:QILV_ANDROID_KEY_PASSWORD = "..."

# Default: Windows portable zip + Android arm64-v8a signed APK.
.\scripts\release.ps1 -Platform all

# Build every single-ABI Android APK variant (no universal APK by design):
.\scripts\release.ps1 -Platform android -AndroidArchitectures arm64-v8a,armeabi-v7a,x86_64
```

### GitHub Actions release builds

Pushing a `v*` tag also triggers `.github/workflows/release.yml`, which builds release assets on GitHub-hosted runners and publishes them to a GitHub Release:

- `android` matrix builds signed single-ABI APK files for `arm64-v8a`, `x86_64`, and `armeabi-v7a` using repository secrets (`QILV_ANDROID_KEYSTORE_BASE64`, `QILV_ANDROID_KEYSTORE_PASSWORD`, `QILV_ANDROID_KEY_ALIAS`, `QILV_ANDROID_KEY_PASSWORD`). The stable keystore must be kept outside the repository and backed up securely; replacing it changes the Android signing identity.
- `windows` builds the portable zip with `RELEASE_NOTES.md` extracted from `CHANGELOG.md`.
- `publish` downloads all artifacts, writes `SHA256SUMS.txt`, and creates or updates the GitHub Release for the tag.

For an existing tag, run the workflow manually with `workflow_dispatch` and the tag name (for example `gh workflow run release.yml -f tag=v2.0.0`). The workflow verifies that the tag matches `backend/internal/version/version.go` and `app/pubspec.yaml` before building.

All release files follow the naming convention in [`asset-naming.md`](asset-naming.md): `qilv-<version>-<platform>-<arch>[-<variant>].<ext>`, plus `RELEASE_NOTES.md` and `SHA256SUMS.txt`. Both local and GitHub Actions releases include the same asset set.

Outputs from local runs are written to `dist/v<version>/` (ignored by Git):

- `qilv-<version>-windows-x64-portable.zip` — Flutter Windows release bundle plus `LICENSE`, `THIRD_PARTY_NOTICES.md`, and user docs. Windows code signing is not available in the current environment; sign the executable/installer with an Authenticode certificate before public distribution if required.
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
- [ ] Tag pushed (`git push origin main --tags`); GitHub Release is created only for `v2.0.0` and later with artifacts attached.
- [ ] Post-release fixes follow `v2.0.x` patch tags.
