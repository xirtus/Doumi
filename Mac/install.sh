#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP="Doumi"
DEST="/Applications/$APP.app"
CLI_TARGET="$DEST/Contents/MacOS/doumi-cli"

REBUILD=false
AUTO_LAUNCH=""
BUILD_ARGS=()

for arg in "$@"; do
    case "$arg" in
        --rebuild)
            REBUILD=true
            ;;
        --universal)
            REBUILD=true
            BUILD_ARGS+=(--universal)
            ;;
        --launch)
            AUTO_LAUNCH="yes"
            ;;
        --no-launch)
            AUTO_LAUNCH="no"
            ;;
        -h|--help)
            echo "Usage: ./install.sh [--rebuild] [--universal] [--launch|--no-launch]"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            exit 1
            ;;
    esac
done

if [ "$REBUILD" = true ] || [ ! -d "$APP.app" ]; then
    echo "▸ Building $APP.app…"
    if [ "${#BUILD_ARGS[@]}" -gt 0 ]; then
        ./build-app.sh "${BUILD_ARGS[@]}"
    else
        ./build-app.sh
    fi
fi

if pgrep -x "$APP" >/dev/null 2>&1; then
    echo "▸ Stopping running $APP…"
    pkill -x "$APP" 2>/dev/null || true
    sleep 0.4
fi

echo "▸ Installing $APP.app to /Applications…"
rm -rf "$DEST"
ditto "$APP.app" "$DEST"

echo "▸ Symlinking CLI tool…"
if [ -d "/usr/local/bin" ] && [ -w "/usr/local/bin" ]; then
    ln -sf "$CLI_TARGET" /usr/local/bin/doumi
    CLI_LINK="/usr/local/bin/doumi"
else
    mkdir -p "$HOME/.local/bin"
    ln -sf "$CLI_TARGET" "$HOME/.local/bin/doumi"
    CLI_LINK="$HOME/.local/bin/doumi"
fi
echo "   ✓ $CLI_LINK → $CLI_TARGET"

if [[ ":$PATH:" != *":$(dirname "$CLI_LINK"):"* ]]; then
    echo "   Note: $(dirname "$CLI_LINK") is not in your PATH."
    echo "   Add it to ~/.zshrc, or symlink globally with:"
    echo "     sudo ln -sf \"$CLI_TARGET\" /usr/local/bin/doumi"
fi

echo ""
echo "✓ $APP installed! (menu-bar-only — zero Dock icon)"
echo "  CLI:    doumi --help"
echo "  Setup:  doumi init"

if [ "$AUTO_LAUNCH" = "yes" ]; then
    echo "▸ Launching $APP…"
    open "$DEST"
elif [ "$AUTO_LAUNCH" = "no" ]; then
    echo "  Launch: open $DEST"
elif [ -t 0 ]; then
    read -r -p "Launch $APP now? [Y/n] " reply
    case "${reply:-Y}" in
        [Yy]*)
            echo "▸ Launching $APP…"
            open "$DEST"
            ;;
        *)
            echo "  Launch anytime with: open $DEST"
            ;;
    esac
else
    echo "  Launch: open $DEST"
fi
