#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

APP_NAME="Potterhead Player"
BIN_NAME="PotterheadPlayer"
CONFIG="${1:-release}" # release or debug
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RES_DIR="$CONTENTS_DIR/Resources"
FONTS_DIR="$RES_DIR/Fonts"

echo "==> Generating AppIcon.icns..."
ICONSET_DIR="$ROOT_DIR/build/AppIcon.iconset"
swift "$ROOT_DIR/scripts/generate-icon.swift" "$ICONSET_DIR"
mkdir -p "$ROOT_DIR/Resources"
iconutil -c icns "$ICONSET_DIR" -o "$ROOT_DIR/Resources/AppIcon.icns"

echo "==> Building ${BIN_NAME} (${CONFIG})..."
UNIVERSAL_BUILT=0
if [ "$CONFIG" = "release" ]; then
    if swift build -c release --arch arm64 --arch x86_64 2>/tmp/ph_universal_build.log; then
        BIN_PATH="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/${BIN_NAME}"
        UNIVERSAL_BUILT=1
    elif swift build -c release --triple x86_64-apple-macosx14.0 2>>/tmp/ph_universal_build.log \
         && swift build -c release --triple arm64-apple-macosx14.0 2>>/tmp/ph_universal_build.log; then
        X86_BIN="$(swift build -c release --triple x86_64-apple-macosx14.0 --show-bin-path)/${BIN_NAME}"
        ARM_BIN="$(swift build -c release --triple arm64-apple-macosx14.0 --show-bin-path)/${BIN_NAME}"
        mkdir -p "$ROOT_DIR/build"
        BIN_PATH="$ROOT_DIR/build/${BIN_NAME}-universal"
        echo "==> Combining x86_64 and arm64 slices with lipo..."
        lipo -create "$X86_BIN" "$ARM_BIN" -output "$BIN_PATH"
        UNIVERSAL_BUILT=1
    else
        echo "Note: Universal arm64+x86_64 build unavailable on this toolchain; building native arch."
        echo "      (See /tmp/ph_universal_build.log for details.)"
        swift build -c release
        BIN_PATH="$(swift build -c release --show-bin-path)/${BIN_NAME}"
    fi
else
    swift build -c debug
    BIN_PATH="$(swift build -c debug --show-bin-path)/${BIN_NAME}"
fi

echo "==> Binary path: $BIN_PATH"
file "$BIN_PATH" || true

echo "==> Assembling app bundle at ${APP_BUNDLE}..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$FONTS_DIR"

cp "$BIN_PATH" "$MACOS_DIR/${BIN_NAME}"
chmod +x "$MACOS_DIR/${BIN_NAME}"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$RES_DIR/AppIcon.icns"
cp "$ROOT_DIR/Resources/Fonts/"*.ttf "$FONTS_DIR/"

echo "==> Ad-hoc code signing..."
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --verbose=2 "$APP_BUNDLE"

if [ "$UNIVERSAL_BUILT" = "1" ]; then
    echo "SUCCESS: Built Universal (arm64 + x86_64) ${APP_BUNDLE}"
else
    echo "SUCCESS: Built native-arch ${APP_BUNDLE}"
fi
