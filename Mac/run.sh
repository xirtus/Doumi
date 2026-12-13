#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP="Doumi"
NO_BUILD=false
BUILD_ARGS=()

for arg in "$@"; do
    case "$arg" in
        --no-build)
            NO_BUILD=true
            ;;
        --universal)
            BUILD_ARGS+=(--universal)
            ;;
        -h|--help)
            echo "Usage: ./run.sh [--no-build] [--universal]"
            echo ""
            echo "Stops any running Doumi instance, builds Doumi.app (fast native release),"
            echo "and launches it in the menu bar with zero Dock icon."
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            exit 1
            ;;
    esac
done

if pgrep -x "$APP" >/dev/null 2>&1; then
    echo "▸ Stopping running $APP…"
    pkill -x "$APP" 2>/dev/null || true
    sleep 0.4
fi

if [ "$NO_BUILD" = false ]; then
    if [ "${#BUILD_ARGS[@]}" -gt 0 ]; then
        ./build-app.sh "${BUILD_ARGS[@]}"
    else
        ./build-app.sh
    fi
elif [ ! -d "$APP.app" ]; then
    echo "Error: $APP.app not found. Run without --no-build first." >&2
    exit 1
fi

echo ""
echo "▸ Launching $APP.app…"
open "./$APP.app"
echo "✓ $APP is running in the menu bar (top-right, zero Dock icon)."
