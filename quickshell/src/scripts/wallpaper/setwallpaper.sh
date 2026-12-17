#!/bin/bash

# -----------------------------------------------------------------------------
#  QUICKSHELL NATIVE WALLPAPER & PERCEPTUAL PALETTE SETTER
# -----------------------------------------------------------------------------

SCRIPT_DIR=$(dirname "$(realpath "$0")")
CONFIG_FILE="$HOME/.config/quickshell/config.json"

WALLPAPER=""
MODE_ARG=""
SCHEME_ARG=""
NOSWITCH=0
FORCE_ARG=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --mode)
            MODE_ARG="${2:-}"
            shift 2
            ;;
        --scheme|--type)
            SCHEME_ARG="${2:-}"
            shift 2
            ;;
        --noswitch)
            NOSWITCH=1
            shift
            ;;
        --force)
            FORCE_ARG="--force"
            shift
            ;;
        -h|--help)
            echo "Usage: $0 [--mode dark|light] [--scheme <type>] [--noswitch] [--force] [<path_to_wallpaper>]"
            exit 0
            ;;
        *)
            if [[ -z "$WALLPAPER" ]]; then
                WALLPAPER="$1"
            fi
            shift
            ;;
    esac
done

if [[ "$NOSWITCH" -eq 1 && -z "$WALLPAPER" && -f "$CONFIG_FILE" ]] && command -v jq >/dev/null 2>&1; then
    WALLPAPER=$(jq -r '.background.wallpaperPath // empty' "$CONFIG_FILE")
fi
if [[ "$NOSWITCH" -eq 1 && -z "$WALLPAPER" ]]; then
    WALLPAPER="$HOME/.cache/current_wallpaper.jpg"
fi

if [[ -z "$WALLPAPER" ]]; then
    echo "Usage: $0 [--mode dark|light] [--scheme <type>] [--noswitch] [--force] <path_to_wallpaper>" >&2
    exit 1
fi

WALLPAPER=$(realpath "$WALLPAPER" 2>/dev/null || echo "$WALLPAPER")
if [[ ! -f "$WALLPAPER" ]]; then
    echo "Error: File not found: $WALLPAPER" >&2
    exit 1
fi

IS_VIDEO=0
case "${WALLPAPER,,}" in
    *.mp4|*.webm|*.mkv|*.avi|*.mov)
        IS_VIDEO=1
        ;;
esac

if [[ "$NOSWITCH" -eq 0 ]]; then
    echo ":: Updating wallpaper path to: $WALLPAPER"
    if [[ -f "$HOME/.cache/current_wallpaper.jpg" ]]; then
        cp "$HOME/.cache/current_wallpaper.jpg" "$HOME/.cache/prev_wallpaper.jpg" 2>/dev/null || true
    fi

    THUMB_TARGET=""
    if [[ "$IS_VIDEO" -eq 1 ]]; then
        if ! command -v ffmpeg >/dev/null 2>&1; then
            echo "Error: ffmpeg is required for video wallpapers." >&2
            exit 1
        fi
        THUMB_TMP=$(mktemp "$HOME/.cache/.current_wallpaper_video.XXXXXX.jpg")
        if ! ffmpeg -y -i "$WALLPAPER" -vframes 1 -q:v 2 "$THUMB_TMP" >/dev/null 2>&1 || [[ ! -s "$THUMB_TMP" ]]; then
            rm -f "$THUMB_TMP"
            echo "Error: Could not extract preview frame from video wallpaper." >&2
            exit 1
        fi
        THUMB_TARGET="$HOME/.cache/current_wallpaper_video_thumb.jpg"
        cp "$THUMB_TMP" "$THUMB_TARGET" || { rm -f "$THUMB_TMP"; exit 1; }
        mv -f "$THUMB_TMP" "$HOME/.cache/current_wallpaper.jpg"
    elif [[ "$WALLPAPER" != "$(realpath "$HOME/.cache/current_wallpaper.jpg" 2>/dev/null || echo "")" ]]; then
        if ! cp "$WALLPAPER" "$HOME/.cache/.current_wallpaper.tmp" || ! mv -f "$HOME/.cache/.current_wallpaper.tmp" "$HOME/.cache/current_wallpaper.jpg"; then
            rm -f "$HOME/.cache/.current_wallpaper.tmp"
            echo "Error: Could not copy wallpaper to the active cache." >&2
            exit 1
        fi
    fi

    if [[ -f "$CONFIG_FILE" ]]; then
        if ! command -v jq >/dev/null 2>&1; then
            echo "Error: jq is required to update the Quickshell wallpaper setting." >&2
            exit 1
        fi
        if ! jq --arg path "$WALLPAPER" --arg thumb "$THUMB_TARGET" \
            '.background.wallpaperPath = $path | .background.thumbnailPath = $thumb' "$CONFIG_FILE" > "$CONFIG_FILE.tmp"; then
            rm -f "$CONFIG_FILE.tmp"
            echo "Error: Could not update the Quickshell wallpaper setting." >&2
            exit 1
        fi
        if ! mv "$CONFIG_FILE.tmp" "$CONFIG_FILE"; then
            echo "Error: Could not save the Quickshell wallpaper setting." >&2
            exit 1
        fi
    fi

    killall swaybg 2>/dev/null || true
    systemctl --user stop swaybg-wallpaper 2>/dev/null || true
fi

EXTRACT_ARGS=("$WALLPAPER")
[[ -n "$MODE_ARG" ]] && EXTRACT_ARGS+=(--mode "$MODE_ARG")
[[ -n "$SCHEME_ARG" ]] && EXTRACT_ARGS+=(--scheme "$SCHEME_ARG")
[[ -n "$FORCE_ARG" ]] && EXTRACT_ARGS+=("$FORCE_ARG")

echo ":: Extracting perceptual theme palette..."
if [[ -f "$SCRIPT_DIR/extract_colors.py" ]]; then
    python3 "$SCRIPT_DIR/extract_colors.py" "${EXTRACT_ARGS[@]}"
fi

echo ":: Reloading desktop integrations..."
if command -v hyprctl >/dev/null 2>&1; then
    hyprctl reload >/dev/null 2>&1 || true
fi
if command -v tmux >/dev/null 2>&1 && tmux info >/dev/null 2>&1 && [[ -f "$HOME/.tmux.conf" ]]; then
    tmux source-file "$HOME/.tmux.conf" >/dev/null 2>&1 || true
fi

echo ":: Done! Quickshell wallpaper theme updated."
