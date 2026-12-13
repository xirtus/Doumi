#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP="Doumi"
VERSION="0.3.0"
DMG="$APP-$VERSION.dmg"
STAGING="/tmp/doumi-dmg-$$"

cleanup() {
    rm -rf "$STAGING"
}
trap cleanup EXIT

if [ ! -d "$APP.app" ]; then
    echo "Error: $APP.app not found. Run ./build-app.sh (or ./build-app.sh --universal) first." >&2
    exit 1
fi

echo "▸ Verifying code signature…"
if ! codesign --verify --deep --strict "$APP.app" 2>/dev/null; then
    echo "  Re-applying ad-hoc signature to $APP.app…"
    codesign --force --deep --sign - "$APP.app"
fi

echo "▸ Creating installer DMG ($DMG)…"
rm -f "$DMG"
rm -rf "$STAGING"
mkdir -p "$STAGING"

# Preserve bundle structure, permissions, and code signature
ditto "$APP.app" "$STAGING/$APP.app"
ln -s /Applications "$STAGING/Applications"

hdiutil create \
    -volname "$APP $VERSION" \
    -srcfolder "$STAGING" \
    -ov \
    -format UDZO \
    -imagekey zlib-level=9 \
    "$DMG"

echo "✓ Created $DMG ($(du -sh "$DMG" | cut -f1))"
echo ""
echo "  Share $DMG — users open it and drag Doumi to Applications."
