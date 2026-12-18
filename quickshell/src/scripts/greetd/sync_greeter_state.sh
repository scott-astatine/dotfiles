#!/usr/bin/env bash
set -euo pipefail

# Sync non-sensitive visual state (wallpaper, OKLab palette, lock display options)
# for the read-only greetd Quickshell greeter user. Silently no-ops if the shared
# cache directory does not exist or is not writable by the current user.

GREETER_DIR="${QUICKSHELL_GREETER_STATE_DIR:-/var/cache/quickshell-greeter}"
[[ -d "$GREETER_DIR" && -w "$GREETER_DIR" ]] || exit 0

CONFIG_FILE="$HOME/.config/quickshell/config.json"
THEME_STATE="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user/generated/theme_state.json"
COLORS_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user/generated/colors.json"
DEFAULT_WALL="$HOME/.config/quickshell/assets/default_wallpaper.jpg"

atomic_copy() {
    local src="$1"
    local dst="$2"
    [[ -f "$src" ]] || return 1
    local tmp
    tmp="$(mktemp "$GREETER_DIR/.tmp.XXXXXX")"
    cp -f -- "$src" "$tmp"
    chmod 644 -- "$tmp"
    mv -f -- "$tmp" "$dst"
}

WALL_SRC=""
if [[ -f "$CONFIG_FILE" ]] && command -v jq >/dev/null 2>&1; then
    WALL_RAW="$(jq -r '.background.wallpaperPath // empty' "$CONFIG_FILE" 2>/dev/null || true)"
    THUMB_RAW="$(jq -r '.background.thumbnailPath // empty' "$CONFIG_FILE" 2>/dev/null || true)"
    case "${WALL_RAW,,}" in
        *.mp4|*.webm|*.mkv|*.avi|*.mov|*.gif)
            if [[ -n "$THUMB_RAW" && -f "$THUMB_RAW" ]]; then
                WALL_SRC="$THUMB_RAW"
            elif [[ -f "$HOME/.cache/video_wallpaper_thumb.jpg" ]]; then
                WALL_SRC="$HOME/.cache/video_wallpaper_thumb.jpg"
            fi
            ;;
        *)
            [[ -n "$WALL_RAW" && -f "$WALL_RAW" ]] && WALL_SRC="$WALL_RAW"
            ;;
    esac
fi

if [[ -z "$WALL_SRC" && -f "$DEFAULT_WALL" ]]; then
    WALL_SRC="$DEFAULT_WALL"
fi

GREETER_WALL=""
if [[ -n "$WALL_SRC" ]]; then
    ext="${WALL_SRC##*.}"
    [[ -n "$ext" && "$ext" != "$WALL_SRC" ]] || ext="jpg"
    GREETER_WALL="$GREETER_DIR/wallpaper.${ext,,}"
    # Remove any prior wallpaper.* with a different extension
    find "$GREETER_DIR" -maxdepth 1 -type f -name 'wallpaper.*' ! -name "wallpaper.${ext,,}" -delete 2>/dev/null || true
    atomic_copy "$WALL_SRC" "$GREETER_WALL" || GREETER_WALL=""
fi

if [[ -f "$THEME_STATE" ]]; then
    atomic_copy "$THEME_STATE" "$GREETER_DIR/theme_state.json" || true
fi

if [[ -f "$COLORS_FILE" ]]; then
    atomic_copy "$COLORS_FILE" "$GREETER_DIR/colors.json" || true
fi

if [[ -f "$CONFIG_FILE" ]] && command -v jq >/dev/null 2>&1; then
    tmp_cfg="$(mktemp "$GREETER_DIR/.cfg.XXXXXX")"
    if jq --arg wall "$GREETER_WALL" '{
        appearance: .appearance,
        background: {
            wallpaperPath: $wall,
            thumbnailPath: $wall
        },
        lock: .lock,
        sidebar: {
            displayName: (.sidebar.displayName // "")
        },
        time: .time,
        language: .language
    }' "$CONFIG_FILE" > "$tmp_cfg" 2>/dev/null; then
        chmod 644 -- "$tmp_cfg"
        mv -f -- "$tmp_cfg" "$GREETER_DIR/config.json"
    else
        rm -f -- "$tmp_cfg"
    fi
fi
