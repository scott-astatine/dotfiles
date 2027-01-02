#!/usr/bin/env bash
set -euo pipefail

# Install and enable the Quickshell HUD greeter via greetd (with gnome-keyring PAM unlock).
# Usage: sudo ./greetd/install-greetd.sh

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"

if (( EUID != 0 )); then
    exec sudo -- "$0" "$@"
fi

TARGET_USER="${SUDO_USER:-}"
if [[ -z "$TARGET_USER" || "$TARGET_USER" == "root" ]]; then
    echo "Error: Run via sudo from your normal user account (e.g. sudo ./greetd/install-greetd.sh)." >&2
    exit 1
fi

TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
[[ -d "$TARGET_HOME" ]] || { echo "Error: Could not resolve home directory for $TARGET_USER." >&2; exit 1; }

LOCAL_GREETD_CONFIG="$SCRIPT_DIR/config.toml"
GREETD_CONFIG_TEMPLATE="$SCRIPT_DIR/config.toml.example"
TARGET_GROUP="$(id -gn "$TARGET_USER")"
if [[ ! -f "$LOCAL_GREETD_CONFIG" ]]; then
    if [[ -f /etc/greetd/config.toml ]] && grep -Fq '/etc/greetd/hyprland.lua' /etc/greetd/config.toml 2>/dev/null; then
        cp -- /etc/greetd/config.toml "$LOCAL_GREETD_CONFIG"
        chown "$TARGET_USER:$TARGET_GROUP" "$LOCAL_GREETD_CONFIG"
        chmod 644 "$LOCAL_GREETD_CONFIG"
        echo ":: Preserved existing Quickshell /etc/greetd/config.toml as $LOCAL_GREETD_CONFIG"
    elif [[ -f "$GREETD_CONFIG_TEMPLATE" ]]; then
        cp -- "$GREETD_CONFIG_TEMPLATE" "$LOCAL_GREETD_CONFIG"
        chown "$TARGET_USER:$TARGET_GROUP" "$LOCAL_GREETD_CONFIG"
        chmod 644 "$LOCAL_GREETD_CONFIG"
        echo ":: Seeded $LOCAL_GREETD_CONFIG from template"
    else
        echo "Error: Neither a local greetd config nor its template exists." >&2
        exit 1
    fi
fi

command -v greetd >/dev/null 2>&1 || { echo "Error: greetd is not installed (install with: pacman -S greetd)." >&2; exit 1; }
command -v Hyprland >/dev/null 2>&1 || { echo "Error: Hyprland is not installed." >&2; exit 1; }
command -v start-hyprland >/dev/null 2>&1 || { echo "Error: start-hyprland is not installed." >&2; exit 1; }
command -v quickshell >/dev/null 2>&1 || { echo "Error: quickshell is not installed." >&2; exit 1; }

stamp="$(date +%Y%m%d-%H%M%S)"
STAGED_HYPRLAND_CONFIG=""
TEMP_RUNTIME_DIR=""
cleanup() {
    [[ -z "$STAGED_HYPRLAND_CONFIG" ]] || rm -f -- "$STAGED_HYPRLAND_CONFIG"
    [[ -z "$TEMP_RUNTIME_DIR" ]] || rm -rf -- "$TEMP_RUNTIME_DIR"
}
trap cleanup EXIT

backup_if_exists() {
    local target="$1"
    if [[ -e "$target" && ! -e "${target}.pre-quickshell.bak" ]]; then
        cp -a -- "$target" "${target}.pre-quickshell.bak"
        echo ":: Backed up $target -> ${target}.pre-quickshell.bak"
    elif [[ -e "$target" ]]; then
        cp -a -- "$target" "${target}.bak.${stamp}"
    fi
}

mkdir -p /etc/greetd /etc/greetd/quickshell /var/cache/quickshell-greeter

STAGED_HYPRLAND_CONFIG="$(mktemp /tmp/quickshell-greetd-hyprland.XXXXXX.lua)"
sed "s/@TARGET_USER@/${TARGET_USER}/g" "$SCRIPT_DIR/hyprland.lua" > "$STAGED_HYPRLAND_CONFIG"
chmod 644 "$STAGED_HYPRLAND_CONFIG"

echo ":: Verifying generated greetd Hyprland config as $TARGET_USER"
VERIFY_UID="$(id -u "$TARGET_USER")"
VERIFY_GID="$(id -g "$TARGET_USER")"
VERIFY_RUNTIME_DIR="/run/user/$VERIFY_UID"
if [[ ! -d "$VERIFY_RUNTIME_DIR" \
    || "$(stat -c '%u' "$VERIFY_RUNTIME_DIR" 2>/dev/null || true)" != "$VERIFY_UID" \
    || "$(stat -c '%a' "$VERIFY_RUNTIME_DIR" 2>/dev/null || true)" != "700" ]]; then
    TEMP_RUNTIME_DIR="$(mktemp -d)"
    chown "$VERIFY_UID:$VERIFY_GID" "$TEMP_RUNTIME_DIR"
    chmod 700 "$TEMP_RUNTIME_DIR"
    VERIFY_RUNTIME_DIR="$TEMP_RUNTIME_DIR"
fi
runuser -u "$TARGET_USER" -- env XDG_RUNTIME_DIR="$VERIFY_RUNTIME_DIR" \
    Hyprland --verify-config -c "$STAGED_HYPRLAND_CONFIG"

backup_if_exists /etc/greetd/config.toml
install -m 644 "$LOCAL_GREETD_CONFIG" /etc/greetd/config.toml
backup_if_exists /etc/greetd/hyprland.lua
install -m 644 "$STAGED_HYPRLAND_CONFIG" /etc/greetd/hyprland.lua
rm -f /etc/greetd/hyprland.conf

backup_if_exists /etc/pam.d/greetd
install -m 644 "$SCRIPT_DIR/pam-greetd" /etc/pam.d/greetd

echo ":: Deploying Quickshell greeter bundle -> /etc/greetd/quickshell"
rm -rf /etc/greetd/quickshell.staging
mkdir -p /etc/greetd/quickshell.staging
cp -a "$REPO_DIR/quickshell/." /etc/greetd/quickshell.staging/
rm -rf \
    /etc/greetd/quickshell.staging/config.json \
    /etc/greetd/quickshell.staging/graphify-out \
    /etc/greetd/quickshell.staging/.agents
find /etc/greetd/quickshell.staging -type d -name '__pycache__' -exec rm -rf {} + 2>/dev/null || true
chown -R root:root /etc/greetd/quickshell.staging
chmod -R a+rX /etc/greetd/quickshell.staging
rm -rf /etc/greetd/quickshell
mv /etc/greetd/quickshell.staging /etc/greetd/quickshell

if [[ -d "$TARGET_HOME/.icons/Cockpit-HUD" ]]; then
    echo ":: Installing Cockpit-HUD cursor theme -> /usr/share/icons/Cockpit-HUD"
    rm -rf /usr/share/icons/Cockpit-HUD.staging
    mkdir -p /usr/share/icons/Cockpit-HUD.staging
    cp -a "$TARGET_HOME/.icons/Cockpit-HUD/." /usr/share/icons/Cockpit-HUD.staging/
    chmod -R a+rX /usr/share/icons/Cockpit-HUD.staging
    rm -rf /usr/share/icons/Cockpit-HUD
    mv /usr/share/icons/Cockpit-HUD.staging /usr/share/icons/Cockpit-HUD
fi

# Ensure Material Symbols Rounded (and Google Sans Flex if only in user fonts) are readable by `greeter`
if [[ -f "$TARGET_HOME/.local/share/fonts/MaterialSymbolsRounded.ttf" ]]; then
    echo ":: Installing greeter fonts -> /usr/local/share/fonts/quickshell-greeter"
    mkdir -p /usr/local/share/fonts/quickshell-greeter
    install -m 644 "$TARGET_HOME/.local/share/fonts/MaterialSymbolsRounded.ttf" /usr/local/share/fonts/quickshell-greeter/
    for extra in "$TARGET_HOME/.local/share/fonts"/GoogleSansFlex*.ttf; do
        [[ -f "$extra" ]] && install -m 644 "$extra" /usr/local/share/fonts/quickshell-greeter/
    done
    if command -v fc-cache >/dev/null 2>&1; then
        fc-cache -f /usr/local/share/fonts/quickshell-greeter >/dev/null 2>&1 || true
    fi
fi

chown -R "${TARGET_USER}:greeter" /var/cache/quickshell-greeter 2>/dev/null || chown -R "$TARGET_USER" /var/cache/quickshell-greeter
chmod 755 /var/cache/quickshell-greeter

if [[ -x "$REPO_DIR/quickshell/src/scripts/greetd/sync_greeter_state.sh" ]]; then
    echo ":: Syncing active wallpaper, palette, and display config for $TARGET_USER"
    su -s /bin/bash "$TARGET_USER" -c "HOME='$TARGET_HOME' bash '$REPO_DIR/quickshell/src/scripts/greetd/sync_greeter_state.sh'" || true
fi

if systemctl is-enabled sddm.service >/dev/null 2>&1; then
    echo ":: Disabling sddm.service (active session remains untouched until reboot)"
    systemctl disable sddm.service
fi

echo ":: Enabling greetd.service"
systemctl enable greetd.service

echo ""
echo "Done! Changes applied:"
echo "  - /etc/greetd/config.toml & /etc/greetd/hyprland.lua (user=$TARGET_USER)"
echo "  - /etc/pam.d/greetd (system-login + pam_gnome_keyring unlock)"
echo "  - /etc/greetd/quickshell, /usr/local/share/fonts/quickshell-greeter & /var/cache/quickshell-greeter synced"
echo "  - greetd.service enabled (sddm.service disabled)"
echo "Reboot when ready to test your Quickshell greetd login screen."
