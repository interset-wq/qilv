#!/usr/bin/env bash
# Build the embedded Go core as an XCFramework for iOS (run on macOS with Xcode).
#
#   ./scripts/build-ios.sh
#
# Requirements: Go 1.26+, gomobile + gobind on PATH, Xcode command line tools.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

need() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "missing required command: $1" >&2
    exit 1
  }
}

need go
need gomobile
need gobind

cd "$ROOT/backend"
OUT="$ROOT/app/ios/Frameworks/QilvCore.xcframework"
rm -rf "$OUT"
mkdir -p "$(dirname "$OUT")"
gomobile bind \
  -target=ios \
  -ldflags "-s -w" \
  -o "$OUT" \
  ./mobile
echo "built $OUT"
