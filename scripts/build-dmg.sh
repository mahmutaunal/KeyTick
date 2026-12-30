#!/usr/bin/env bash
set -euo pipefail

# KeyTick — builds a DMG signed with a Developer ID certificate.
#
# Usage: ./scripts/build-dmg.sh [--notarize <notarytool-keychain-profile>]
# Uses the first Developer ID certificate in the keychain unless SIGN_IDENTITY is set.

cd "$(dirname "$0")/.."
NOTARY_PROFILE=""
if [[ "${1:-}" == "--notarize" ]]; then
    NOTARY_PROFILE="${2:?Missing notarytool profile}"
elif [[ $# -gt 0 ]]; then
    echo "Unknown option: $1" >&2
    exit 1
fi

if [[ -z "${SIGN_IDENTITY:-}" ]]; then
    SIGN_IDENTITY="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p' | head -1)"
fi
if [[ -z "$SIGN_IDENTITY" ]]; then
    echo "Error: no Developer ID certificate found. Use build-app.sh for a local build." >&2
    exit 1
fi
export SIGN_IDENTITY

./scripts/build-app.sh

VERSION="$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)"
DMG="build/KeyTick-$VERSION.dmg"
STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT

echo "Creating $DMG..."
cp -R build/KeyTick.app "$STAGING/"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname "KeyTick $VERSION" -srcfolder "$STAGING" -ov -format UDZO "$DMG"
codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
codesign --verify "$DMG"
hdiutil verify "$DMG"

if [[ -n "$NOTARY_PROFILE" ]]; then
    xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG"
fi

echo "Done: $DMG"
