#!/usr/bin/env bash
# Build an iOS archive/IPA for App Store Connect / TestFlight.
# Run on macOS with Xcode, CocoaPods, and an installed signing team/profile.
#
#   ./scripts/release-ios.sh
#
# Signing is read from the Xcode project or standard Flutter iOS signing
# environment variables; credentials are never stored in this repository.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "release-ios.sh must run on macOS with Xcode installed." >&2
  exit 1
fi

need() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "missing required command: $1" >&2
    exit 1
  }
}

need flutter
need xcodebuild

cd "$ROOT"
"$ROOT/scripts/build-ios.sh"

cd "$ROOT/app"
flutter pub get
flutter build ipa --release --export-method app-store

echo "iOS IPA output: $ROOT/app/build/ios/ipa"
