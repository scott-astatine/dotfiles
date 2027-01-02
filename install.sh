#!/usr/bin/env bash
set -euo pipefail

readonly MIN_HYPRLAND_LUA_VERSION="0.55.0"
readonly GOOGLE_SANS_FLEX_VERSION="v4.007"
readonly GOOGLE_SANS_FLEX_SHA256="b7375131bffc5eaaebeb65c69529ba10e7f7a9962b913488f6ef35c432ce19c9"
readonly DOTFILES_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
readonly USER_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"

PACKAGES=(
    # Hyprland compositor and the companion utilities used by these configs.
    hyprland hyprcursor hyprpicker hyprshot hyprsunset hyprpolkitagent
    xdg-desktop-portal xdg-desktop-portal-hyprland xdg-desktop-portal-gtk xorg-xwayland
    # Quickshell imports these QML modules and CLI utilities directly.
    qt6-5compat qt6-positioning qt6-multimedia qt6-shadertools
    kitty dolphin fish tmux btop easyeffects
    pipewire pipewire-pulse wireplumber
    networkmanager bluez bluez-utils
    wl-clipboard cliphist grim slurp wf-recorder libnotify
    jq curl file imagemagick matugen iputils libqalculate
    brightnessctl ddcutil playerctl cava
    fcitx5 fcitx5-gtk fcitx5-qt fcitx5-hangul fcitx5-configtool qt6ct
    gnome-keyring libsecret
    noto-fonts noto-fonts-cjk noto-fonts-emoji ttf-jetbrains-mono-nerd ttf-roboto ttf-material-symbols-variable fontconfig libarchive
    python python-click python-gobject python-loguru python-tqdm
    python-opencv python-numpy python-pillow gnome-desktop-4
)

AUR_PACKAGES=(otf-space-grotesk ttf-readex-pro ttf-nanum mpvpaper)

WITH_GREETD=false
REFRESH_LOCAL_CONFIG=false
UPDATE_MODE=false
BACKUP_STAMP="$(date +%Y%m%d-%H%M%S)"

usage() {
    cat <<'EOF'
Usage: ./install.sh [OPTIONS]

Options:
  --update                  Pull latest repo updates (fast-forward only), install newly
                            missing packages, verify symlinks, merge new config.json
                            keys without overwriting local values, and reload Hyprland.
  --with-greetd             Install and configure the Quickshell greetd login screen.
  --refresh-local-config    Replace local config.json, colors.conf, and greetd/config.toml
                            from their tracked .example templates. Existing files are
                            backed up under ~/.local/state/dotfiles/config-backups/.
  -h, --help                Show this help.

Local configuration files are seeded from templates only when missing. Normal installs
and updates preserve existing local values. Tracked Quickshell source files continue to
update with the repository.
EOF
}

while (($#)); do
    case "$1" in
        --update)
            UPDATE_MODE=true
            ;;
        --with-greetd)
            WITH_GREETD=true
            ;;
        --refresh-local-config)
            REFRESH_LOCAL_CONFIG=true
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            printf 'Unknown option: %s\n' "$1" >&2
            usage >&2
            exit 2
            ;;
    esac
    shift
done

die() {
    printf 'Error: %s\n' "$*" >&2
    exit 1
}

run_privileged() {
    if (( EUID == 0 )); then
        "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@"
    else
        die "sudo is required to install packages and enable system services."
    fi
}

[[ -e /etc/arch-release ]] || die "This installer supports Arch Linux only."
command -v pacman >/dev/null 2>&1 || die "pacman was not found."
(( EUID != 0 )) || die "Run this script as your regular user; it will use sudo for system changes."
[[ -f "$DOTFILES_DIR/quickshell/shell.qml" ]] || die "Run this script from the cloned dotfiles repository."
[[ -f "$DOTFILES_DIR/hypr/hyprland.lua" ]] || die "The Hyprland config was not found in this checkout."

if [[ "$UPDATE_MODE" == true ]]; then
    command -v git >/dev/null 2>&1 || die "git is required for --update."
    [[ -d "$DOTFILES_DIR/.git" ]] || die "--update requires a git checkout."
    printf 'Pulling latest updates (fast-forward only)...\n'
    git -C "$DOTFILES_DIR" pull --ff-only || die "git pull --ff-only failed. Resolve local changes/diverged history first."
fi

missing_packages=()
for package in "${PACKAGES[@]}"; do
    if ! pacman -Qq "$package" >/dev/null 2>&1; then
        missing_packages+=("$package")
    fi
done

missing_aur_packages=()
if ! command -v quickshell >/dev/null 2>&1 && ! pacman -Qq quickshell >/dev/null 2>&1 && ! pacman -Qq quickshell-git >/dev/null 2>&1; then
    missing_aur_packages+=(quickshell-git)
fi
for package in "${AUR_PACKAGES[@]}"; do
    if ! pacman -Qq "$package" >/dev/null 2>&1; then
        missing_aur_packages+=("$package")
    fi
done

if ((${#missing_aur_packages[@]})) && ! command -v yay >/dev/null 2>&1 && ! command -v paru >/dev/null 2>&1; then
    die "Install yay or paru to install the AUR packages: ${missing_aur_packages[*]}"
fi

if pacman -Qq hyprland >/dev/null 2>&1; then
    installed_hyprland_version="$(pacman -Q hyprland | awk '{print $2}')"
    if (( $(vercmp "$installed_hyprland_version" "$MIN_HYPRLAND_LUA_VERSION") < 0 )); then
        missing_packages+=(hyprland)
        printf 'Hyprland %s is too old for this Lua config; %s or newer is required.\n' \
            "$installed_hyprland_version" "$MIN_HYPRLAND_LUA_VERSION"
    fi
fi

if ((${#missing_packages[@]})); then
    printf 'Installing missing Arch packages:\n'
    printf '  %s\n' "${missing_packages[@]}"
    run_privileged pacman -S --needed "${missing_packages[@]}"
else
    printf 'All required Pacman packages are already installed.\n'
fi

for package in "${PACKAGES[@]}"; do
    pacman -Qq "$package" >/dev/null 2>&1 || die "Package installation did not provide '$package'."
done

if ((${#missing_aur_packages[@]})); then
    if command -v yay >/dev/null 2>&1; then
        yay -S --needed "${missing_aur_packages[@]}"
    elif command -v paru >/dev/null 2>&1; then
        paru -S --needed "${missing_aur_packages[@]}"
    fi
fi

for package in "${AUR_PACKAGES[@]}"; do
    pacman -Qq "$package" >/dev/null 2>&1 || die "AUR package installation did not provide '$package'."
done
command -v quickshell >/dev/null 2>&1 || die "Quickshell binary was not found after installation."

installed_hyprland_version="$(pacman -Q hyprland | awk '{print $2}')"
(( $(vercmp "$installed_hyprland_version" "$MIN_HYPRLAND_LUA_VERSION") >= 0 )) || \
    die "Hyprland $MIN_HYPRLAND_LUA_VERSION or newer is required; installed $installed_hyprland_version."

install_google_sans_flex() (
    if [[ "$(fc-match -f '%{family}' 'Google Sans Flex')" == *"Google Sans Flex"* ]]; then
        printf 'Google Sans Flex is already installed.\n'
        return
    fi

    local temp_dir archive_path font_path font_name download_url
    temp_dir="$(mktemp -d)"
    trap 'rm -rf -- "$temp_dir"' EXIT
    font_name='GoogleSansFlex[GRAD,ROND,opsz,slnt,wdth,wght].ttf'
    archive_path="$temp_dir/GoogleSansFlex-${GOOGLE_SANS_FLEX_VERSION}.zip"
    font_path="$HOME/.local/share/fonts/$font_name"
    download_url="https://github.com/googlefonts/googlesans-flex/releases/download/${GOOGLE_SANS_FLEX_VERSION}/GoogleSansFlex-${GOOGLE_SANS_FLEX_VERSION}.zip"

    curl --fail --location --silent --show-error "$download_url" --output "$archive_path"
    printf '%s  %s\n' "$GOOGLE_SANS_FLEX_SHA256" "$archive_path" | sha256sum --check --status || \
        die "Google Sans Flex archive checksum verification failed."

    mkdir -p -- "$(dirname -- "$font_path")"
    bsdtar -xOf "$archive_path" 'GoogleSansFlex*.ttf' > "$temp_dir/$font_name" || \
        die "Google Sans Flex archive did not contain the expected font file."
    fc-scan --format '%{family}\n' "$temp_dir/$font_name" | grep -Fq 'Google Sans Flex' || \
        die "Downloaded file is not a valid Google Sans Flex font."
    install -m 644 -- "$temp_dir/$font_name" "$font_path"
    fc-cache --force "$HOME/.local/share/fonts"
    printf 'Installed Google Sans Flex to %s\n' "$font_path"
)

install_google_sans_flex

link_path() {
    local source="$1"
    local destination="$2"
    local backup stamp suffix

    [[ -e "$source" ]] || die "Cannot link missing source: $source"
    mkdir -p -- "$(dirname -- "$destination")"

    if [[ -L "$destination" ]] && [[ "$(readlink -f -- "$destination" 2>/dev/null || true)" == "$(readlink -f -- "$source")" ]]; then
        printf 'Already linked: %s\n' "$destination"
        return
    fi

    if [[ -e "$destination" || -L "$destination" ]]; then
        stamp="$(date +%Y%m%d-%H%M%S)"
        backup="${destination}.backup.${stamp}"
        suffix=1
        while [[ -e "$backup" || -L "$backup" ]]; do
            backup="${destination}.backup.${stamp}.${suffix}"
            ((suffix += 1))
        done
        mv -- "$destination" "$backup"
        printf 'Moved existing config to: %s\n' "$backup"
    fi

    ln -s -- "$source" "$destination"
    printf 'Linked: %s -> %s\n' "$destination" "$source"
}

preserve_existing_local_config() {
    local old_path="$1"
    local local_path="$2"
    local label="$3"

    # An existing config may live in a real ~/.config directory or in a symlink to
    # a previous checkout. Bring it into the new checkout before link_path backs it up.
    if [[ -f "$old_path" && ! -e "$local_path" ]]; then
        mkdir -p -- "$(dirname -- "$local_path")"
        cp -a -- "$old_path" "$local_path"
        printf 'Preserved existing %s as %s\n' "$label" "$local_path"
    fi
}

seed_local_config() {
    local template="$1"
    local destination="$2"
    local label="$3"
    local backup_root="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/config-backups"
    local backup_dir temp_path

    [[ -f "$template" ]] || die "Missing local config template: $template"
    if [[ -e "$destination" || -L "$destination" ]]; then
        if [[ "$REFRESH_LOCAL_CONFIG" != true ]]; then
            printf 'Preserving local %s: %s\n' "$label" "$destination"
            return
        fi

        backup_dir="$backup_root/$BACKUP_STAMP"
        mkdir -p -- "$backup_dir"
        cp -a -- "$destination" "$backup_dir/$label"
        printf 'Backed up %s -> %s\n' "$destination" "$backup_dir/$label"
    else
        printf 'Seeding local %s from template.\n' "$label"
    fi

    mkdir -p -- "$(dirname -- "$destination")"
    temp_path="$(mktemp "${destination}.tmp.XXXXXX")"
    cp -- "$template" "$temp_path"
    chmod --reference="$template" "$temp_path"
    mv -f -- "$temp_path" "$destination"
}

merge_missing_json_keys() {
    local template="$1"
    local target="$2"
    [[ -f "$template" && -f "$target" ]] || return 0
    python3 - "$template" "$target" <<'PY'
import json, os, sys, tempfile

template_path, target_path = sys.argv[1], sys.argv[2]
try:
    with open(template_path, "r", encoding="utf-8") as f:
        template = json.load(f)
    with open(target_path, "r", encoding="utf-8") as f:
        current = json.load(f)
except Exception as exc:
    print(f"Warning: skipping config.json merge ({exc})", file=sys.stderr)
    sys.exit(0)

if not isinstance(template, dict) or not isinstance(current, dict):
    sys.exit(0)

added = []
def merge(dst, src, prefix=""):
    for k, v in src.items():
        path = f"{prefix}.{k}" if prefix else k
        if k not in dst:
            dst[k] = v
            added.append(path)
        elif isinstance(dst[k], dict) and isinstance(v, dict):
            merge(dst[k], v, path)

merge(current, template)
if not added:
    print("Local quickshell/config.json already has all template keys.")
    sys.exit(0)

dir_name = os.path.dirname(os.path.abspath(target_path))
fd, tmp_path = tempfile.mkstemp(prefix="config.json.tmp.", dir=dir_name)
try:
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(current, f, indent=2, ensure_ascii=False)
        f.write("\n")
    os.chmod(tmp_path, os.stat(target_path).st_mode & 0o777)
    os.replace(tmp_path, target_path)
    print(f"Added {len(added)} new default key(s) to quickshell/config.json: {', '.join(added[:8])}" + (" ..." if len(added) > 8 else ""))
except Exception:
    if os.path.exists(tmp_path):
        os.unlink(tmp_path)
    raise
PY
}

# Migrate local files from an existing config directory or an older checkout
# before replacing those directories with links to this checkout.
preserve_existing_local_config \
    "$USER_CONFIG_DIR/quickshell/config.json" "$DOTFILES_DIR/quickshell/config.json" "quickshell-config.json"
preserve_existing_local_config \
    "$USER_CONFIG_DIR/hypr/colors.conf" "$DOTFILES_DIR/hypr/colors.conf" "hypr-colors.conf"
if [[ "$WITH_GREETD" == true && -f /etc/greetd/config.toml ]] && grep -Fq '/etc/greetd/hyprland.lua' /etc/greetd/config.toml 2>/dev/null; then
    preserve_existing_local_config \
        "/etc/greetd/config.toml" "$DOTFILES_DIR/greetd/config.toml" "greetd-config.toml"
fi

seed_local_config "$DOTFILES_DIR/quickshell/config.json.example" \
    "$DOTFILES_DIR/quickshell/config.json" "quickshell-config.json"
seed_local_config "$DOTFILES_DIR/hypr/colors.conf.example" \
    "$DOTFILES_DIR/hypr/colors.conf" "hypr-colors.conf"
seed_local_config "$DOTFILES_DIR/greetd/config.toml.example" \
    "$DOTFILES_DIR/greetd/config.toml" "greetd-config.toml"

if [[ "$UPDATE_MODE" == true && "$REFRESH_LOCAL_CONFIG" != true ]]; then
    merge_missing_json_keys "$DOTFILES_DIR/quickshell/config.json.example" "$DOTFILES_DIR/quickshell/config.json"
fi

link_path "$DOTFILES_DIR/quickshell" "$USER_CONFIG_DIR/quickshell"
link_path "$DOTFILES_DIR/hypr" "$USER_CONFIG_DIR/hypr"
link_path "$DOTFILES_DIR/kitty/kitty.conf" "$USER_CONFIG_DIR/kitty/kitty.conf"
link_path "$DOTFILES_DIR/fish/config.fish" "$USER_CONFIG_DIR/fish/config.fish"
link_path "$DOTFILES_DIR/quickshell/src/scripts/wallpaper/setwallpaper.sh" "$HOME/.local/bin/setwall"
link_path "$DOTFILES_DIR/quickshell/src/scripts/wallpaper/shufflewallpaper" "$HOME/.local/bin/shufflewallpaper"

mkdir -p -- "$HOME/.cache"

mkdir -p -- "$HOME/.local/share"
if [[ ! -x "$HOME/.local/share/quickshell-venv/bin/python" ]]; then
    python -m venv --system-site-packages "$HOME/.local/share/quickshell-venv"
else
    printf 'quickshell-venv already exists.\n'
fi

# Build initial theme-synced Cockpit-HUD cursor pack (Hyprcursor + Xcursor) if missing
if [[ ! -f "$HOME/.icons/Cockpit-HUD/manifest.hl" ]]; then
    python3 "$DOTFILES_DIR/quickshell/src/scripts/cursor/generate_cursor.py" --force --no-reload
else
    printf 'Cockpit-HUD cursor theme already built.\n'
fi

if [[ "$WITH_GREETD" == true ]]; then
    run_privileged pacman -S --needed greetd
    run_privileged bash "$DOTFILES_DIR/greetd/install-greetd.sh"
fi

if [[ "$UPDATE_MODE" != true ]]; then
    run_privileged systemctl enable --now NetworkManager.service bluetooth.service
    if ! systemctl --user enable --now pipewire.socket pipewire-pulse.socket wireplumber.service; then
        printf 'Warning: could not start PipeWire user services now; they can be started after login.\n' >&2
    fi
else
    if ! systemctl is-enabled NetworkManager.service >/dev/null 2>&1 || ! systemctl is-enabled bluetooth.service >/dev/null 2>&1; then
        run_privileged systemctl enable --now NetworkManager.service bluetooth.service
    fi
fi

if [[ "$UPDATE_MODE" == true && -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null 2>&1; then
    printf 'Reloading Hyprland configuration...\n'
    hyprctl reload >/dev/null || printf 'Warning: hyprctl reload returned non-zero.\n' >&2
fi

if getent group i2c >/dev/null 2>&1 && ! id -nG "$USER" | grep -qw i2c; then
    printf 'Note: add your user to the i2c group for external monitor DDC brightness (`sudo usermod -aG i2c %s`).\n' "$USER"
fi

printf '\nInstallation complete. Log out and choose the Hyprland session to start the desktop.\n'
printf 'Note: tmux configs are not managed by this script. For a first install, link/copy them manually:\n'
printf '  ln -s "%s/tmux/.tmux.conf" "$HOME/.tmux.conf"\n' "$DOTFILES_DIR"
printf '  ln -s "%s/tmux/.tmux-manage" "$HOME/.tmux-manage"\n' "$DOTFILES_DIR"
printf '  cp "%s/tmux/.tmux-colors.conf" "$HOME/.tmux-colors.conf"\n' "$DOTFILES_DIR"
if [[ "$WITH_GREETD" != true ]]; then
    printf 'Optional: run `sudo %s/greetd/install-greetd.sh` to replace SDDM with the Quickshell greetd login screen.\n' "$DOTFILES_DIR"
fi
printf 'Optional bindings for Spotify, Discord, Antigravity, and Zen Browser assume those apps are installed separately.\n'
