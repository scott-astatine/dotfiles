-- Optional Wispr Flow autostart (runs only if installed in user config)
hl.on("hyprland.start", function()
	local wf = (os.getenv("HOME") or "") .. "/.config/wispr-flow/hyprland-autostart"
	local f = io.open(wf, "r")
	if f then
		f:close()
		hl.exec_cmd('"' .. wf .. '"')
	end
end)
-- Helper function to parse legacy colors.conf dynamically

local function load_colors(file_path)
	local colors = {}
	local expanded_path = os.getenv("HOME") .. "/" .. file_path:gsub("^~/", "")
	local f = io.open(expanded_path, "r")
	if not f then
		return colors
	end
	for line in f:lines() do
		local name, val = string.match(line, "^%s*%$%s*([%w_]+)%s*=%s*(.-)%s*$")
		if name and val then
			colors[name] = val
		end
	end
	f:close()
	return colors
end

local colors = load_colors("~/.config/hypr/colors.conf")

------------------
---- MONITORS ----
------------------
-- Generic auto-config fallback for any connected display
hl.monitor({
	output = "",
	mode = "preferred",
	position = "auto",
	scale = "auto",
})
-- Optional per-connector tuning when attached
hl.monitor({
	output = "eDP-1",
	mode = "1920x1080@60",
	position = "auto",
	scale = "1",
})
hl.monitor({
	output = "HDMI-A-1",
	mode = "preferred",
	position = "auto",
	scale = "1.6",
})

------------------
---- GESTURES ----
------------------
-- 3-Finger gestures
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
hl.gesture({ fingers = 3, direction = "up", action = "move" })
hl.gesture({ fingers = 4, direction = "down", action = "close" })
hl.gesture({ fingers = 4, direction = "pinch", action = "fullscreen" })

-- 4-Finger gestures (swipe up/down to toggle scratchpad)
hl.gesture({
	fingers = 4,
	direction = "vertical",
	action = function()
		hl.dispatch(hl.dsp.workspace.toggle_special("magic"))
	end,
})

-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------
hl.env("XMODIFIERS", "@im=fcitx")
hl.env("QT_IM_MODULE", "fcitx")
hl.env("GTK_IM_MODULE", "fcitx")
hl.env("HYPRCURSOR_SIZE", "48")
hl.env("HYPRCURSOR_THEME", "Cockpit-HUD")
hl.env("XCURSOR_THEME", "Cockpit-HUD")
hl.env("XCURSOR_SIZE", "48")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("QUICKSHELL_VIRTUAL_ENV", os.getenv("HOME") .. "/.local/share/quickshell-venv")
local nvidiaIcd = io.open("/usr/share/vulkan/icd.d/nvidia_icd.json", "r")
if nvidiaIcd then
	nvidiaIcd:close()
	hl.env("LIBVA_DRIVER_NAME", "nvidia")
	hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
	hl.env("__NV_PRIME_RENDER_OFFLOAD", "1")
	hl.env("VK_DRIVER_FILES", "/usr/share/vulkan/icd.d/nvidia_icd.json")
	hl.env("NVD_BACKEND", "direct")
end
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("STEAM_FORCE_DESKTOPUI_SCALING", "1.6")

-------------------
---- AUTOSTART ----
-------------------
hl.on("hyprland.start", function()
	hl.exec_cmd("env __NV_PRIME_RENDER_OFFLOAD=0 DRI_PRIME=0 quickshell")
	hl.exec_cmd("~/.local/bin/setwall --noswitch")
	hl.exec_cmd("kitty", { workspace = "1" })
	hl.exec_cmd("kitty", { workspace = "2 silent" })
	hl.exec_cmd("systemctl --user start hyprpolkitagent")
	hl.exec_cmd("wl-paste --type text --watch cliphist store")
	hl.exec_cmd("wl-paste --type image --watch cliphist store")
	-- hl.exec_cmd("vocalinux")
	hl.exec_cmd('if [ -n "$HYPR_BLUETOOTH_DEVICE" ]; then bluetoothctl connect "$HYPR_BLUETOOTH_DEVICE"; fi')
	hl.exec_cmd("gsettings set org.gnome.desktop.interface gtk-color-scheme dark")
	hl.exec_cmd("[ -f ~/.Xresources ] && xrdb -merge ~/.Xresources")
	hl.exec_cmd("fcitx5 -d")
end)

-----------------------
---- LOOK AND FEEL ----
-----------------------
hl.config({
	render = {
		cm_auto_hdr = 0,
	},
	general = {
		gaps_in = 2,
		gaps_out = 1,
		border_size = 3,
		col = {
			active_border = {
				colors = { colors.primary or "rgba(33ccffee)", colors.secondary or "rgba(00ff99ee)" },
				angle = 45,
			},
			inactive_border = colors.surface_container or "rgba(595959aa)",
		},
		resize_on_border = true,
		allow_tearing = false,
	},

	decoration = {
		rounding = 18,
		rounding_power = 4,
		active_opacity = 1.0,

		shadow = {
			enabled = true,
			range = 4,
			render_power = 3,
			color = "0xee1a1a1a",
		},

		blur = {
			enabled = true,
			size = 7,
			passes = 2,
			ignore_opacity = true,
			contrast = 1.06,
			brightness = 0.96,
			vibrancy = 0.28,
			vibrancy_darkness = 0.15,
			noise = 0.028,
		},
	},

	animations = {
		enabled = true,
	},

	dwindle = {
		force_split = 0,
		preserve_split = false,
		smart_split = false,
		smart_resizing = true,
		permanent_direction_override = false,
		split_width_multiplier = 1.0,
		use_active_for_splits = true,
		default_split_ratio = 1.0,
		split_bias = 0,
		precise_mouse_move = false,
	},

	plugin = {
		-- hyprscrolling = {
		-- 	column_width = 0.7,
		-- 	fullscreen_on_one_column = false,
		-- },
	},

	input = {
		kb_layout = "us",
		kb_options = "ctrl:nocaps",
		follow_mouse = 1,
		sensitivity = 0.9,
		repeat_delay = 210,
		repeat_rate = 50,
		touchpad = {
			natural_scroll = false,
		},
	},

	xwayland = {
		force_zero_scaling = true,
	},
})

-- Custom Curves
hl.curve("overshot", { type = "bezier", points = { { 0.09, 0.9 }, { 0.05, 1.05 } } })

-- Custom Animations
hl.animation({ leaf = "windows", enabled = true, speed = 4, bezier = "overshot", style = "slide" })
hl.animation({ leaf = "border", enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "fade", enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 6, bezier = "overshot", style = "slidehori" })

-- Device specific
hl.device({
	name = "epic-mouse-v1",
	sensitivity = -0.5,
})

-------------------------------
---- WINDOWS AND WORKSPACES ---
-------------------------------

-- Helper to check DRM connector status without blocking subprocesses
local function is_connector_connected(name)
	local p = io.popen("cat /sys/class/drm/card*-" .. name .. "/status 2>/dev/null")
	if not p then
		return false
	end
	for line in p:lines() do
		if line == "connected" then
			p:close()
			return true
		end
	end
	p:close()
	return false
end

-- Persistent default workspaces (split across eDP-1 & HDMI-A-1 when both are connected; portable otherwise)
if is_connector_connected("eDP-1") and is_connector_connected("HDMI-A-1") then
	hl.workspace_rule({ workspace = "1", monitor = "eDP-1", default = true, persistent = true })
	hl.workspace_rule({ workspace = "2", monitor = "HDMI-A-1", default = true, persistent = true })
	hl.workspace_rule({ workspace = "3", monitor = "HDMI-A-1", persistent = true })
	hl.workspace_rule({ workspace = "4", monitor = "eDP-1", persistent = true })
else
	hl.workspace_rule({ workspace = "1", default = true, persistent = true })
	hl.workspace_rule({ workspace = "2", persistent = true })
	hl.workspace_rule({ workspace = "3", persistent = true })
	hl.workspace_rule({ workspace = "4", persistent = true })
end

hl.window_rule({
	name = "zen-workspace-3",
	match = { class = "^(zen|zen-browser)$" },
	workspace = "3",
})

hl.window_rule({
	name = "zen-workspace-3",
	match = { class = "^(chrome|google-chrome-unstable)$" },
	workspace = "3",
})

hl.window_rule({
	name = "discord-workspace-4",
	match = { class = "^(discord|Discord|discord-canary)$" },
	workspace = "4 silent",
})

hl.window_rule({
	name = "spotify-workspace-5",
	match = { class = "^(spotify|Spotify)$" },
	workspace = "5",
})

-- Keep ChatGPT's transparent voice surface free of compositor effects.
-- The voice surface and main app share the same window class.
hl.window_rule({
	name = "chatgpt-voice-surface",
	match = { class = "^chatgpt$" },
	no_blur = true,
	border_size = 0,
	rounding = 0,
	no_shadow = true,
})

-- XWayland video bridge fixes
hl.window_rule({
	name = "xwayland-video-bridge-fixes",
	match = { class = "xwaylandvideobridge" },
	no_initial_focus = true,
	no_focus = true,
	no_anim = true,
	no_blur = true,
	max_size = "1 1",
	opacity = 0.0,
})

-- Focus rule
hl.window_rule({
	name = "suppress-focus-xwayland",
	match = {
		class = "^$",
		title = "^$",
		xwayland = true,
		float = true,
		fullscreen = false,
		pin = false,
	},
	no_focus = true,
})

-- Quickshell Blur & Transparency
hl.layer_rule({
	name = "quickshell-blur",
	match = { namespace = "^quickshell:.*$" },
	blur = true,
	ignore_alpha = 0.18,
	xray = false,
})

-- Apply frosted glass blur strictly inside the shaped Cockpit Visor HUD (>= 0.20 alpha)
hl.layer_rule({
	name = "quickshell-overview-glass",
	match = { namespace = "^quickshell:overview$" },
	blur = true,
	ignore_alpha = 0.20,
	xray = false,
})

-- Apply frosted glass blur strictly inside standalone Clipboard HUD chamfered panes
hl.layer_rule({
	name = "quickshell-clipboard-glass",
	match = { namespace = "^quickshell:clipboard$" },
	blur = true,
	ignore_alpha = 0.24,
	xray = false,
})

-- Apply frosted glass blur strictly inside standalone Wi-Fi & Bluetooth chamfered panes
hl.layer_rule({
	name = "quickshell-wifi-glass",
	match = { namespace = "^quickshell:wifi$" },
	blur = true,
	ignore_alpha = 0.24,
	xray = false,
})

hl.layer_rule({
	name = "quickshell-bluetooth-glass",
	match = { namespace = "^quickshell:bluetooth$" },
	blur = true,
	ignore_alpha = 0.24,
	xray = false,
})

-- Apply frosted glass blur strictly inside standalone Audio Mixer HUD chamfered pane
hl.layer_rule({
	name = "quickshell-audio-glass",
	match = { namespace = "^quickshell:audio$" },
	blur = true,
	ignore_alpha = 0.22,
	xray = false,
})

-- Apply frosted glass blur strictly inside Cockpit Settings HUD chamfered panes
hl.layer_rule({
	name = "quickshell-settings-glass",
	match = { namespace = "^quickshell:settings$" },
	blur = true,
	ignore_alpha = 0.24,
	xray = false,
})

-- Import Keybindings
require("keybindings")
