# Hyprland + Quickshell Cockpit Dotfiles

A custom keyboard-first Arch Linux desktop powered by **Hyprland (`>= 0.55.0` Lua config)** and a **Quickshell** avionics HUD shell with dynamic OKLab wallpaper color extraction, compiled Qt6 GLSL shaders, and zero-scrim frosted glass panels.

---

## Key Capabilities & HUD Modules

- **Cockpit Top Bar** ([quickshell/src/modules/statusbar/](file:///home/scott/Projects/remote-repos/dotfiles/quickshell/src/modules/statusbar))
  - Workspace strip with dynamic occupied/active status, active window title, centered chamfered telemetry bridge (CPU load sparkline, auto-discovered CPU temperature, optional NVIDIA GPU temperature/load/VRAM with clean fallback on non-NVIDIA hosts, RAM, live network throughput), weather pill, live audio equalizer media pill, system tray, volume/mic pills, battery `%` indicator (toggleable), and clock.
  - Hovering/clicking the centerpiece opens the live multi-card **Telemetry Inspector** popup.
- **Cockpit Visor App Launcher** ([quickshell/src/modules/launcher/](file:///home/scott/Projects/remote-repos/dotfiles/quickshell/src/modules/launcher))
  - Chamfered curved canopy housing over transparent desktop space with GPU ignition shockwave, horizon arc unfurl (`hud_arc_wipe.frag.qsb`), `hud_glitch` mode switches, and launch payload trajectory (`hud_visor_fx.frag.qsb`).
  - Toggleable **Workspace Arc Strip** (`ScreencopyView` live workspace previews) that auto-hides as soon as you start typing.
  - Single-key `Tab` / `Shift+Tab` mode cycling across **Apps**, **Math (`=` via `qalc`)**, **Shell (`$`)**, **Emoji (`:`)**, **Actions (`/`)**, and **Web (`?`)**, plus `Ctrl+N`/`Ctrl+P` navigation and inline `F1–F4` sub-actions.
- **Chamfered Clipboard HUD** ([quickshell/src/modules/clipboard/](file:///home/scott/Projects/remote-repos/dotfiles/quickshell/src/modules/clipboard))
  - Standalone `VaporTransitionContainer` overlay backed by `cliphist` (`wl-paste --type text` + `wl-paste --type image`).
  - Automatically classifies **IMAGE** (lazy-decoded thumbnail + high-res inspector), **CODE** (multi-line decoded preview), **URL**, **COLOR** (live hex/RGB swatch), and **TEXT**, with persistent session timestamps (`clipboard_meta.json`) and `Tab` category filtering.
- **Cockpit Control Deck Settings** ([quickshell/src/modules/settings/](file:///home/scott/Projects/remote-repos/dotfiles/quickshell/src/modules/settings))
  - In-shell `VaporTransitionContainer` settings HUD with animated glowing navigation rail, glitch tab transitions, live search bar, configurable **Display Username** (`sidebar.displayName`, defaulting to OS username), Battery `%` toggle, **Keybindings** viewer (parsed live from `hypr/keybindings.lua`), and **Autostart Apps** inspector (parsed live from `hypr/hyprland.lua`).
- **Right Operations Center, Connectivity Hub & Lockscreen**
  - Block-staged **Right Sidebar** ([drawers/right](file:///home/scott/Projects/remote-repos/dotfiles/quickshell/src/modules/drawers/right)) with real-time mic waveform, media card, calendar, and notification center (`hud_glitch` + vapor dissolve).
  - Keyboard-centric **Wi-Fi / Bluetooth Hub** ([connectivity](file:///home/scott/Projects/remote-repos/dotfiles/quickshell/src/modules/connectivity)) and custom PAM **HUD Lockscreen** ([lockscreen](file:///home/scott/Projects/remote-repos/dotfiles/quickshell/src/modules/lockscreen)) with monitor resolution telemetry.
- **Wallpaper Picker, Theme Cursor & OKLab Palette Engine**
  - Dedicated Static, Video (`mpvpaper`), Custom Explorer, and Online Random Anime tabs with perceptual OKLab theme generation ([extract_colors.py](file:///home/scott/Projects/remote-repos/dotfiles/quickshell/src/scripts/wallpaper/extract_colors.py)) syncing Quickshell, Hyprland, Kitty, Tmux, and a live theme-colored **Cockpit-HUD** vector cursor ([generate_cursor.py](file:///home/scott/Projects/remote-repos/dotfiles/quickshell/src/scripts/cursor/generate_cursor.py) with animated `progress`/`wait` radar spinners), plus a bundled fallback wallpaper ([default_wallpaper.jpg](file:///home/scott/Projects/remote-repos/dotfiles/quickshell/assets/default_wallpaper.jpg)).

---

## Requirements & Installation (Arch Linux)

Requires **Arch Linux**, **Hyprland `>= 0.55.0`** (with `hyprland-luaconf`), and an AUR helper (`yay` or `paru`) for AUR dependencies (`quickshell-git`, `mpvpaper`, `otf-space-grotesk`, `ttf-readex-pro`, `ttf-nanum`).

```bash
git clone <your-repo-url> ~/dotfiles
cd ~/dotfiles
./install.sh
```

`quickshell/config.json`, `hypr/colors.conf`, and `greetd/config.toml` are local settings. Their tracked `*.example` templates provide defaults, while the installer preserves existing files when you update. On a first install, it imports Quickshell and Hyprland settings from the existing config directory and imports an existing `/etc/greetd/config.toml` when installing greetd. To intentionally replace local settings with the repository defaults, run `./install.sh --refresh-local-config`; it saves copies under `~/.local/state/dotfiles/config-backups/` first. Add `--with-greetd` to install the greetd service as part of the same run.

The installer updates the repository-managed Quickshell source through its normal symlink, while the ignored `quickshell/config.json` remains yours to customize.

What [`install.sh`](file:///home/scott/Projects/remote-repos/dotfiles/install.sh) does:
1. Installs required Pacman & AUR packages plus **Google Sans Flex** (checksum-verified).
2. Preserves existing local settings, backs up config destinations, and symlinks `quickshell/`, `hypr/`, `kitty/`, `fish/`, `setwall`, and `shufflewallpaper`.
3. Initializes `quickshell-venv` (`~/.local/share/quickshell-venv`) and enables `NetworkManager`, `bluetooth`, and PipeWire user sockets.
4. Notes optional `i2c` group setup for external DDC/CI monitor brightness (`ddcutil`).

---

## Default Keybindings (`ALT` = Main Modifier)

All bindings live in [`hypr/keybindings.lua`](file:///home/scott/Projects/remote-repos/dotfiles/hypr/keybindings.lua) and can also be browsed live inside **Settings -> Keybindings**:

| Shortcut | Action |
| :--- | :--- |
| `ALT + Space` / `ALT + /` / `ALT + R` | Toggle Cockpit Visor App Launcher |
| `ALT + V` | Toggle Chamfered Clipboard HUD |
| `F8` | Toggle Wi-Fi & Bluetooth Connectivity Hub |
| `F11` | Toggle Audio Output / Input Device Popup |
| `ALT + Shift + N` | Toggle Right Operations Sidebar |
| `SUPER + Ctrl + Space` | Toggle Wallpaper Picker |
| `WIN + S` | Shuffle Wallpaper (`shufflewallpaper`) |
| `Insert` | Lock Screen (`quickshell:lock`) |
| `ALT + E` / `ALT + Shift + E` | File Explorer HUD / Dolphin |
| `ALT + Q` / `ALT + T` | Open Kitty Terminal |
| `ALT + W` / `ALT + F` / `ALT + Shift + F` | Close Window / Fullscreen / Float Toggle |
| `ALT + H/J/K/L` | Focus Window Left / Down / Up / Right |
| `ALT + 1..0` / `ALT + Shift + 1..0` | Focus / Move Window to Workspace 1–10 |
| `ALT + Shift + S` / `ALT + Shift + Y` | Region Screenshot (`hyprshot`) / Color Picker (`hyprpicker`) |

---

## Customization Notes

- **Monitors & Dual-Screen Defaults**: [`hypr/hyprland.lua`](file:///home/scott/Projects/remote-repos/dotfiles/hypr/hyprland.lua) uses an automatic catch-all display rule (`scale = "auto"`) and applies `eDP-1` + `HDMI-A-1` workspace pinning only when both connectors are active in `/sys/class/drm`.
- **Display Username**: Leave `sidebar.displayName` blank to show your OS username, or set a custom name anytime inside **Settings -> Profile & Theme**.
- **GPU Telemetry**: NVIDIA `nvidia-smi` telemetry is queried automatically and hidden cleanly on non-NVIDIA systems.
