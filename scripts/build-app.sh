#!/usr/bin/env bash
set -euo pipefail

# KeyTick — builds build/KeyTick.app
#
# Signed for this Mac only, unless SIGN_IDENTITY names a certificate.

cd "$(dirname "$0")/.."
APP="build/KeyTick.app"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"

echo "Building release binary..."
swift build -c release

echo "Assembling $APP..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/KeyTick" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
cp -R Resources/KeyTick.icns Resources/*.lproj "$APP/Contents/Resources/"

echo "Signing ($SIGN_IDENTITY)..."
FLAGS=()
[[ "$SIGN_IDENTITY" == "-" ]] || FLAGS=(--options runtime --timestamp)
codesign --force ${FLAGS[@]+"${FLAGS[@]}"} --sign "$SIGN_IDENTITY" \
    --entitlements Resources/KeyTick.entitlements "$APP"
codesign --verify --strict "$APP"

echo "Done: $APP"
