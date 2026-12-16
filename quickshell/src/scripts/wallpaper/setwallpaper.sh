#!/bin/bash

# -----------------------------------------------------------------------------
#  QUINKSHELL NATIVE WALLPAPER & MATERIAL YOU COLOR AUTOMATOR
# -----------------------------------------------------------------------------

SCRIPT_DIR=$(dirname "$(realpath "$0")")

if [ -z "$1" ]; then
    echo "Usage: $0 <path_to_wallpaper>"
    exit 1
fi

WALLPAPER=$(realpath "$1")
if [ ! -f "$WALLPAPER" ]; then
    echo "Error: File not found: $WALLPAPER"
    exit 1
fi

echo ":: Updating wallpaper path to: $WALLPAPER"
if [ -f "$HOME/.cache/current_wallpaper.jpg" ]; then
    cp "$HOME/.cache/current_wallpaper.jpg" "$HOME/.cache/prev_wallpaper.jpg" 2>/dev/null || true
fi
if ! cp "$WALLPAPER" "$HOME/.cache/current_wallpaper.jpg"; then
    echo "Error: Could not copy wallpaper to the active cache." >&2
    exit 1
fi

# 1. Update Quickshell config.json
if [ -f "$HOME/.config/quickshell/config.json" ]; then
    if ! command -v jq >/dev/null 2>&1; then
        echo "Error: jq is required to update the Quickshell wallpaper setting." >&2
        exit 1
    fi
    if ! jq --arg path "$WALLPAPER" '.background.wallpaperPath = $path' "$HOME/.config/quickshell/config.json" > "$HOME/.config/quickshell/config.json.tmp"; then
        rm -f "$HOME/.config/quickshell/config.json.tmp"
        echo "Error: Could not update the Quickshell wallpaper setting." >&2
        exit 1
    fi
    if ! mv "$HOME/.config/quickshell/config.json.tmp" "$HOME/.config/quickshell/config.json"; then
        echo "Error: Could not save the Quickshell wallpaper setting." >&2
        exit 1
    fi
fi

# 2. Terminate legacy swaybg instances
killall swaybg 2>/dev/null || true
systemctl --user stop swaybg-wallpaper 2>/dev/null || true

# 3. Extract Material You dynamic colors
echo ":: Extracting Material You colors..."
if [ -f "$SCRIPT_DIR/extract_colors.py" ]; then
    python3 "$SCRIPT_DIR/extract_colors.py" "$WALLPAPER"
fi

# Config.qml watches config.json. Updating background.wallpaperPath above
# causes Background.qml and the lock screen to load this wallpaper directly.
# Calling `wallpapers apply` here would launch this same setter again.
echo ":: Quickshell will load the updated wallpaper path from config.json."

echo ":: Reloading desktop themes..."
hyprctl reload 2>/dev/null || true
tmux source-file ~/.tmux.conf 2>/dev/null || true

echo ":: Done! Quickshell wallpaper updated and Material You palette applied."
