#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP="Doumi"
BUNDLE_ID="com.doumi.app"
VERSION="0.3.0"
BUILD_DIR=".build/dist"
APP_DIR="$APP.app"

UNIVERSAL=false
for arg in "$@"; do
    case "$arg" in
        --universal)
            UNIVERSAL=true
            ;;
        -h|--help)
            echo "Usage: ./build-app.sh [--universal]"
            echo ""
            echo "Options:"
            echo "  --universal   Build universal binary (arm64 + x86_64) with lipo"
            echo "  -h, --help    Show this help message"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            echo "Usage: ./build-app.sh [--universal]" >&2
            exit 1
            ;;
    esac
done

ARCH="$(uname -m)"
if [ "$UNIVERSAL" = true ]; then
    ARCH_LABEL="universal (arm64 + x86_64)"
else
    ARCH_LABEL="native ($ARCH)"
fi

echo "╔══════════════════════════════════╗"
echo "║  Building Doumi.app  v$VERSION   ║"
echo "╚══════════════════════════════════╝"

# ── 1. Build release binaries ─────────────────────────────────────────────────
echo ""
echo "▸ Building $ARCH_LABEL release binaries…"
mkdir -p "$BUILD_DIR"

if [ "$UNIVERSAL" = true ]; then
    swift build -c release --arch arm64 --arch x86_64 2>&1
    BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
    cp "$BIN_DIR/DoumiApp" "$BUILD_DIR/DoumiApp"
    cp "$BIN_DIR/doumi"    "$BUILD_DIR/doumi"
else
    swift build -c release --arch "$ARCH" 2>&1
    BIN_DIR="$(swift build -c release --arch "$ARCH" --show-bin-path)"
    cp "$BIN_DIR/DoumiApp" "$BUILD_DIR/DoumiApp"
    cp "$BIN_DIR/doumi"    "$BUILD_DIR/doumi"
fi

# ── 2. Generate icon ──────────────────────────────────────────────────────────
echo ""
echo "▸ Generating app icon…"
swift scripts/make-icon.swift

# ── 3. Assemble .app bundle ───────────────────────────────────────────────────
echo ""
echo "▸ Assembling ${APP_DIR}…"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"

cp "$BUILD_DIR/DoumiApp" "$APP_DIR/Contents/MacOS/$APP"
# CLI goes in a helper path (avoids macOS case-insensitive filesystem collision with Doumi)
cp "$BUILD_DIR/doumi"    "$APP_DIR/Contents/MacOS/doumi-cli"
chmod +x "$APP_DIR/Contents/MacOS/$APP" "$APP_DIR/Contents/MacOS/doumi-cli"

cp AppIcon.icns "$APP_DIR/Contents/Resources/AppIcon.icns"
rm -f AppIcon.icns

if [ -f "examples/config.yaml" ]; then
    cp "examples/config.yaml" "$APP_DIR/Contents/Resources/config.example.yaml"
fi

# ── 4. Info.plist ─────────────────────────────────────────────────────────────
cat > "$APP_DIR/Contents/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>          <string>$APP</string>
    <key>CFBundleDisplayName</key>   <string>$APP</string>
    <key>CFBundleIdentifier</key>    <string>$BUNDLE_ID</string>
    <key>CFBundleVersion</key>       <string>$VERSION</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleExecutable</key>    <string>$APP</string>
    <key>CFBundleIconFile</key>      <string>AppIcon</string>
    <key>CFBundleIconName</key>      <string>AppIcon</string>
    <key>CFBundlePackageType</key>   <string>APPL</string>
    <key>NSPrincipalClass</key>      <string>NSApplication</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>LSUIElement</key>           <true/>
    <key>NSSupportsAutomaticTermination</key><false/>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSHumanReadableCopyright</key>
        <string>Copyright © 2026 Doumi. GNU GPL v3.</string>
</dict>
</plist>
PLIST

# ── 5. Ad-hoc code signing ────────────────────────────────────────────────────
echo ""
echo "▸ Ad-hoc signing ${APP_DIR}…"
codesign --force --deep --sign - "$APP_DIR"

echo "   ✓ $APP_DIR assembled and signed ($ARCH_LABEL)"
echo ""
echo "┌─────────────────────────────────────┐"
echo "│  $APP.app v$VERSION is ready!        │"
echo "│                                     │"
echo "│  Run now:  ./run.sh                 │"
echo "│  Install:  ./install.sh             │"
echo "│  DMG:      ./make-dmg.sh            │"
echo "└─────────────────────────────────────┘"
