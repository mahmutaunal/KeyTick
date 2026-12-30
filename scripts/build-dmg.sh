#!/usr/bin/env bash
set -euo pipefail

# KeyTick — Signed Developer ID DMG Builder
# AlpWare Studio — © 2026
#
# Usage:
#   ./scripts/build-dmg.sh
#   ./scripts/build-dmg.sh --notarize <notarytool-keychain-profile>

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_NAME="KeyTick"
VERSION="1.1.1"
BUNDLE_ID="com.alpwarestudio.KeyTick"
BUILD_DIR="$PROJECT_ROOT/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
STAGING_DIR="$BUILD_DIR/dmg-staging"
DMG_PATH="$BUILD_DIR/$APP_NAME-$VERSION.dmg"

DEFAULT_SIGN_ID="Developer ID Application: MAHMUT ALPEREN UNAL (7ZTQP8B6QR)"
SIGN_IDENTITY="${SIGN_IDENTITY:-$DEFAULT_SIGN_ID}"
NOTARY_PROFILE=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --notarize)
            NOTARY_PROFILE="${2:-}"
            shift 2
            ;;
        --identity)
            SIGN_IDENTITY="${2:-}"
            shift 2
            ;;
        *)
            echo "Unknown option: $1" >&2
            exit 1
            ;;
    esac
done

cd "$PROJECT_ROOT"

echo "1/6 Ensuring app icon exists..."
if [[ ! -f "Resources/KeyTick.icns" ]]; then
    swift "$SCRIPT_DIR/generate-icon.swift" "$PROJECT_ROOT/Resources"
fi

echo "2/6 Building release binary..."
swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"
EXECUTABLE_PATH="$BIN_DIR/$APP_NAME"

if [[ ! -f "$EXECUTABLE_PATH" ]]; then
    echo "Error: executable not found at $EXECUTABLE_PATH" >&2
    exit 1
fi

echo "3/6 Assembling $APP_NAME.app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$EXECUTABLE_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$PROJECT_ROOT/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$PROJECT_ROOT/Resources/KeyTick.icns" "$APP_BUNDLE/Contents/Resources/KeyTick.icns"

echo "4/6 Signing $APP_NAME.app with Hardened Runtime ($SIGN_IDENTITY)..."
codesign --force --deep --options runtime --timestamp \
    --sign "$SIGN_IDENTITY" \
    --identifier "$BUNDLE_ID" \
    --entitlements "$PROJECT_ROOT/Resources/KeyTick.entitlements" \
    "$APP_BUNDLE"

codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"

echo "5/6 Creating compressed DMG ($DMG_PATH)..."
rm -rf "$STAGING_DIR" "$DMG_PATH"
mkdir -p "$STAGING_DIR"
cp -R "$APP_BUNDLE" "$STAGING_DIR/$APP_NAME.app"
ln -s /Applications "$STAGING_DIR/Applications"

hdiutil create \
    -volname "$APP_NAME $VERSION" \
    -srcfolder "$STAGING_DIR" \
    -ov \
    -format UDZO \
    -imagekey zlib-level=9 \
    "$DMG_PATH"

rm -rf "$STAGING_DIR"

echo "6/6 Signing DMG ($DMG_PATH)..."
codesign --force --timestamp \
    --sign "$SIGN_IDENTITY" \
    "$DMG_PATH"

codesign --verify --verbose=2 "$DMG_PATH"
hdiutil verify "$DMG_PATH"

if [[ -n "$NOTARY_PROFILE" ]]; then
    echo "Submitting DMG for Apple notarization (profile: $NOTARY_PROFILE)..."
    xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
    echo "Stapling notarization ticket..."
    xcrun stapler staple "$DMG_PATH"
    xcrun stapler validate "$DMG_PATH"
fi

echo ""
echo "Success: $DMG_PATH"
echo "Size: $(du -h "$DMG_PATH" | cut -f1)"
