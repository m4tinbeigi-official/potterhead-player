#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_NAME="Potterhead Player"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"
DMG_PATH="$DIST_DIR/Potterhead-Player-1.0.0.dmg"
STAGING="$ROOT_DIR/build/dmg-staging"

if [ ! -d "$APP_BUNDLE" ]; then
    "$ROOT_DIR/scripts/build-app.sh" release
fi

rm -rf "$STAGING" "$DMG_PATH"
mkdir -p "$STAGING"
cp -R "$APP_BUNDLE" "$STAGING/"
ln -s /Applications "$STAGING/Applications"

echo "==> Creating DMG installer at ${DMG_PATH}..."
hdiutil create -volname "$APP_NAME" \
    -srcfolder "$STAGING" \
    -ov -format UDZO \
    "$DMG_PATH"

rm -rf "$STAGING"
echo "SUCCESS: Created $DMG_PATH"
ls -lh "$DMG_PATH"
