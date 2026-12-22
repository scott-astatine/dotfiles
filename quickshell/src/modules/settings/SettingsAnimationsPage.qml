pragma ComponentBehavior: Bound

import "../../core"
import "../../services"
import QtQuick
import QtQuick.Layouts

Flickable {
    id: root

    required property var theme
    property string filterQuery: ""

    contentWidth: width
    contentHeight: col.implicitHeight + 12
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    readonly property bool masterOn: Config.options?.appearance?.animations?.enabled ?? true
    readonly property bool barShockOn: Config.options?.appearance?.animations?.barShockwaveEnabled ?? true
    readonly property bool barLaserOn: Config.options?.appearance?.animations?.barLaserPulseEnabled ?? true
    readonly property bool barSweepOn: Config.options?.appearance?.animations?.barPillSweepEnabled ?? true
    readonly property bool barGlitchOn: Config.options?.appearance?.animations?.barGlitchEnabled ?? true
    readonly property bool allBarOn: barShockOn && barLaserOn && barSweepOn && barGlitchOn
    readonly property bool sidebarGlitchOn: Config.options?.appearance?.animations?.sidebarGlitchEnabled ?? true
    readonly property bool notifScanOn: Config.options?.appearance?.animations?.notificationScanEnabled ?? true

    function matches(text) {
        const q = filterQuery.trim().toLowerCase();
        return q === "" || text.toLowerCase().includes(q);
    }

    function setAllBarAnimations(enabled) {
        const a = Config.options.appearance.animations;
        a.barShockwaveEnabled = enabled;
        a.barLaserPulseEnabled = enabled;
        a.barPillSweepEnabled = enabled;
        a.barGlitchEnabled = enabled;
    }

    function resetDefaults() {
        const a = Config.options.appearance.animations;
        a.enabled = true;
        a.speedScale = 1.0;
        a.panelRipplesEnabled = true;
        a.panelOpenDuration = 680;
        a.panelCloseDuration = 560;
        a.sidebarOpenDuration = 460;
        a.sidebarCloseDuration = 360;
        a.sidebarGlitchEnabled = true;
        a.sidebarGlitchInterval = 850;
        a.notificationScanEnabled = true;
        a.notificationEnterDuration = 280;
        a.notificationScanDuration = 420;
        a.barShockwaveEnabled = true;
        a.barLaserPulseEnabled = true;
        a.barPillSweepEnabled = true;
        a.barGlitchEnabled = true;
        a.barPulseInterval = 3200;
        a.barWaveDuration = 880;
        a.barGlitchInterval = 6500;
    }

    ColumnLayout {
        id: col
        width: root.width
        spacing: 12

        SettingsHudPrimitives { id: ui }

        // 1. Global Timing & Master Switch
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Global Timing & Effects")
            icon: "speed"
            badge: root.masterOn ? "ACTIVE" : "OFF"
            visible: root.matches("global master enable disable speed scale multiplier fast slow reset animations")

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Enable ambient & HUD animations")
                description: Translation.tr("Master switch for bar pulses, ripples, glitch bursts, and scan sweeps")
                checked: root.masterOn
                onToggled: v => Config.options.appearance.animations.enabled = v
            }

            SettingsHudPrimitives.HudSliderRow {
                theme: root.theme
                label: Translation.tr("Animation speed scale")
                from: 0.4; to: 2.0; stepSize: 0.05; suffix: "x"
                value: Number((Config.options?.appearance?.animations?.speedScale ?? 1.0).toFixed(2))
                onMoved: v => Config.options.appearance.animations.speedScale = Math.round(v * 20) / 20
            }

            SettingsHudPrimitives.HudActionRow {
                theme: root.theme
                label: Translation.tr("Reset animation settings")
                description: Translation.tr("Restore all toggles and timings to defaults (lower scale = faster)")
                buttonText: Translation.tr("RESET")
                icon: "restart_alt"
                onTriggered: root.resetDefaults()
            }
        }

        // 2. Top Bar Animations & Geometry
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Top Bar Animations & Height")
            icon: "pulse_alert"
            badge: root.masterOn
                ? `${(root.barShockOn ? 1 : 0) + (root.barLaserOn ? 1 : 0) + (root.barSweepOn ? 1 : 0) + (root.barGlitchOn ? 1 : 0)} / 4 ON`
                : "MUTED"
            visible: root.matches("bar top trapezoid height notch dip shockwave laser pulse wave echo sweep pill glitch interval enable disable")

            SettingsHudPrimitives.HudActionRow {
                theme: root.theme
                label: Translation.tr("All top bar animations")
                description: Translation.tr("Quickly enable or disable shockwave, laser wave, pill sweep, and glitch together")
                buttonText: root.allBarOn ? Translation.tr("DISABLE ALL") : Translation.tr("ENABLE ALL")
                icon: root.allBarOn ? "visibility_off" : "visibility"
                onTriggered: root.setAllBarAnimations(!root.allBarOn)
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Center trapezoid shockwave")
                description: Translation.tr("Concentric shockwave ring and angled cutout wall flare inside the center island")
                checked: root.barShockOn
                onToggled: v => Config.options.appearance.animations.barShockwaveEnabled = v
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Outward laser pulse wave")
                description: Translation.tr("Primary laser pulse and trailing harmonic echo sweeping out along the top wings")
                checked: root.barLaserOn
                onToggled: v => Config.options.appearance.animations.barLaserPulseEnabled = v
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Right-side pill cascade sweep")
                description: Translation.tr("Sequenced highlight sweep across weather, media, tray, and clock pills")
                checked: root.barSweepOn
                onToggled: v => Config.options.appearance.animations.barPillSweepEnabled = v
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Top bar ambient glitch")
                description: Translation.tr("Periodic RGB tear and scanline burst across the bar while un-hovered")
                checked: root.barGlitchOn
                onToggled: v => Config.options.appearance.animations.barGlitchEnabled = v
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: root.theme.dividerColor
            }

            SettingsHudPrimitives.HudSpinRow {
                theme: root.theme
                visible: root.barShockOn || root.barLaserOn || root.barSweepOn
                label: Translation.tr("Pulse cycle interval")
                description: Translation.tr("Delay between shockwave, laser pulse, and pill sweep cycles")
                from: 1000; to: 10000; stepSize: 200; suffix: " ms"
                value: Config.options?.appearance?.animations?.barPulseInterval ?? 3200
                onModified: v => Config.options.appearance.animations.barPulseInterval = Math.round(v)
            }

            SettingsHudPrimitives.HudSpinRow {
                theme: root.theme
                visible: root.barLaserOn
                label: Translation.tr("Outward wave duration")
                from: 300; to: 1800; stepSize: 40; suffix: " ms"
                value: Config.options?.appearance?.animations?.barWaveDuration ?? 880
                onModified: v => Config.options.appearance.animations.barWaveDuration = Math.round(v)
            }

            SettingsHudPrimitives.HudSpinRow {
                theme: root.theme
                visible: root.barGlitchOn
                label: Translation.tr("Ambient glitch interval")
                from: 1500; to: 20000; stepSize: 500; suffix: " ms"
                value: Config.options?.appearance?.animations?.barGlitchInterval ?? 6500
                onModified: v => Config.options.appearance.animations.barGlitchInterval = Math.round(v)
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: root.theme.dividerColor
            }

            SettingsHudPrimitives.HudSliderRow {
                theme: root.theme
                label: Translation.tr("Top bar height (including trapezoid)")
                from: 36; to: 72; stepSize: 1; suffix: " px"
                value: Config.options?.bar?.height ?? 49
                onMoved: v => Config.options.bar.height = Math.round(v)
            }

            SettingsHudPrimitives.HudSliderRow {
                theme: root.theme
                label: Translation.tr("Center trapezoid dip")
                from: 0; to: 24; stepSize: 1; suffix: " px"
                value: Config.options?.bar?.notchDepth ?? 9
                onMoved: v => Config.options.bar.notchDepth = Math.round(v)
            }
        }

        // 3. Floating HUD Panels (VaporTransitionContainer)
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Floating HUD Panels")
            icon: "layers"
            visible: root.matches("panels explorer clipboard settings connectivity lockscreen vapor ripple open close duration")

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Vapor ripple rings")
                description: Translation.tr("Expanding glow ripples during panel open and close transitions")
                checked: Config.options?.appearance?.animations?.panelRipplesEnabled ?? true
                onToggled: v => Config.options.appearance.animations.panelRipplesEnabled = v
            }

            SettingsHudPrimitives.HudSpinRow {
                theme: root.theme
                label: Translation.tr("Panel open duration")
                description: Translation.tr("Applies to File Explorer, Clipboard, Settings, Connectivity, and Lock Screen")
                from: 180; to: 1400; stepSize: 20; suffix: " ms"
                value: Config.options?.appearance?.animations?.panelOpenDuration ?? 680
                onModified: v => Config.options.appearance.animations.panelOpenDuration = Math.round(v)
            }

            SettingsHudPrimitives.HudSpinRow {
                theme: root.theme
                label: Translation.tr("Panel close duration")
                description: Translation.tr("Duration of the smoky dissolve closing transition")
                from: 160; to: 1200; stepSize: 20; suffix: " ms"
                value: Config.options?.appearance?.animations?.panelCloseDuration ?? 560
                onModified: v => Config.options.appearance.animations.panelCloseDuration = Math.round(v)
            }
        }

        // 4. Right Sidebar Command Center
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Right Sidebar")
            icon: "view_sidebar"
            visible: root.matches("sidebar command center blocks unfold fold glitch rgb tear interval duration")

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Idle RGB tear glitches")
                description: Translation.tr("Ambient scanline & chromatic split bursts across sidebar cards while un-hovered")
                checked: root.sidebarGlitchOn
                onToggled: v => Config.options.appearance.animations.sidebarGlitchEnabled = v
            }

            SettingsHudPrimitives.HudSpinRow {
                theme: root.theme
                label: Translation.tr("Block open duration")
                from: 150; to: 1000; stepSize: 20; suffix: " ms"
                value: Config.options?.appearance?.animations?.sidebarOpenDuration ?? 460
                onModified: v => Config.options.appearance.animations.sidebarOpenDuration = Math.round(v)
            }

            SettingsHudPrimitives.HudSpinRow {
                theme: root.theme
                label: Translation.tr("Block close duration")
                from: 120; to: 900; stepSize: 20; suffix: " ms"
                value: Config.options?.appearance?.animations?.sidebarCloseDuration ?? 360
                onModified: v => Config.options.appearance.animations.sidebarCloseDuration = Math.round(v)
            }

            SettingsHudPrimitives.HudSpinRow {
                theme: root.theme
                visible: root.sidebarGlitchOn
                label: Translation.tr("Idle glitch interval")
                from: 300; to: 5000; stepSize: 50; suffix: " ms"
                value: Config.options?.appearance?.animations?.sidebarGlitchInterval ?? 850
                onModified: v => Config.options.appearance.animations.sidebarGlitchInterval = Math.round(v)
            }
        }

        // 5. Notifications
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Notifications")
            icon: "notifications_active"
            visible: root.matches("notifications toast signal lock scan sweep enter duration flicker")

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Cross-scan laser sweep & flicker")
                description: Translation.tr("Horizontal/vertical laser passes and signal-lock flicker on incoming toasts")
                checked: root.notifScanOn
                onToggled: v => Config.options.appearance.animations.notificationScanEnabled = v
            }

            SettingsHudPrimitives.HudSpinRow {
                theme: root.theme
                label: Translation.tr("Signal-Lock enter duration")
                from: 120; to: 800; stepSize: 20; suffix: " ms"
                value: Config.options?.appearance?.animations?.notificationEnterDuration ?? 280
                onModified: v => Config.options.appearance.animations.notificationEnterDuration = Math.round(v)
            }

            SettingsHudPrimitives.HudSpinRow {
                theme: root.theme
                visible: root.notifScanOn
                label: Translation.tr("Cross-scan sweep duration")
                from: 160; to: 1000; stepSize: 20; suffix: " ms"
                value: Config.options?.appearance?.animations?.notificationScanDuration ?? 420
                onModified: v => Config.options.appearance.animations.notificationScanDuration = Math.round(v)
            }
        }
    }
}
