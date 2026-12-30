#!/usr/bin/env bash
set -euo pipefail

# KeyTick — writes the version and checksum of a finished DMG into the Homebrew cask.
# Run it on the exact file that gets uploaded; a rebuilt DMG has a different checksum.
# Usage: ./scripts/update-cask.sh build/KeyTick-1.2.0.dmg

DMG="${1:?Usage: update-cask.sh <path-to-dmg>}"
CASK="$(cd "$(dirname "$0")/.." && pwd)/Casks/keytick.rb"

VERSION="$(basename "$DMG" .dmg)"
VERSION="${VERSION#KeyTick-}"
SHA="$(shasum -a 256 "$DMG" | cut -d' ' -f1)"

sed -i '' -e "s/^  version \".*\"/  version \"$VERSION\"/" -e "s/^  sha256 \".*\"/  sha256 \"$SHA\"/" "$CASK"
grep -E '^  (version|sha256)' "$CASK"
