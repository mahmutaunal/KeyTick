#!/usr/bin/env bash
set -euo pipefail

# KeyTick — Build & Package Script
# AlpWare Studio — © 2026

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_NAME="KeyTick"
BUNDLE_ID="com.alpwarestudio.KeyTick"
BUILD_DIR="$PROJECT_ROOT/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"

cd "$PROJECT_ROOT"

echo "1/4 Generating app icon..."
if [[ ! -f "Resources/KeyTick.icns" ]]; then
    swift "$SCRIPT_DIR/generate-icon.swift" "$PROJECT_ROOT/Resources"
fi

echo "2/4 Building release binary..."
swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
EXECUTABLE_PATH="$BIN_DIR/$APP_NAME"

if [[ ! -f "$EXECUTABLE_PATH" ]]; then
    echo "Error: executable not found at $EXECUTABLE_PATH" >&2
    exit 1
fi

echo "3/4 Assembling $APP_NAME.app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$EXECUTABLE_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$PROJECT_ROOT/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$PROJECT_ROOT/Resources/KeyTick.icns" "$APP_BUNDLE/Contents/Resources/KeyTick.icns"

echo "4/4 Ad-hoc code signing ($BUNDLE_ID)..."
codesign --force --deep --sign - --identifier "$BUNDLE_ID" \
    --entitlements "$PROJECT_ROOT/Resources/KeyTick.entitlements" "$APP_BUNDLE"
codesign --verify --verbose=2 "$APP_BUNDLE"

echo ""
echo "Success: $APP_BUNDLE"
echo "Run with: open \"$APP_BUNDLE\""
