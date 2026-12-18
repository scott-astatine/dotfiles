-- Minimal Hyprland Lua config exclusively for the greetd Quickshell greeter

hl.monitor({
	output = "",
	mode = "preferred",
	position = "auto",
	scale = "auto",
})

hl.env("QUICKSHELL_GREETER_MODE", "1")
hl.env("QUICKSHELL_GREETER_STATE_DIR", "/var/cache/quickshell-greeter")
hl.env("GREETER_USER", "@TARGET_USER@")
hl.env("__NV_PRIME_RENDER_OFFLOAD", "0")
hl.env("DRI_PRIME", "0")
hl.env("QT_QUICK_CONTROLS_STYLE", "Basic")
hl.env("HYPRCURSOR_THEME", "Cockpit-HUD")
hl.env("HYPRCURSOR_SIZE", "48")
hl.env("XCURSOR_THEME", "Cockpit-HUD")
hl.env("XCURSOR_SIZE", "48")

hl.config({
	general = {
		border_size = 0,
		gaps_in = 0,
		gaps_out = 0,
	},

	decoration = {
		rounding = 0,
	},

	animations = {
		enabled = false,
	},

	misc = {
		disable_hyprland_logo = true,
		disable_splash_rendering = true,
		force_default_wallpaper = 0,
		background_color = "0x0a0b0e",
	},
})

-- Safety escape hatch if the greeter ever needs to exit manually
hl.bind("SUPER + SHIFT + Escape", hl.dsp.exit())

hl.on("hyprland.start", function()
	hl.exec_cmd("quickshell -p /etc/greetd/quickshell/Greeter.qml; hyprctl dispatch 'hl.dsp.exit()'")
end)
