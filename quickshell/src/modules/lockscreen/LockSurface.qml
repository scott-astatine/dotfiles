pragma ComponentBehavior: Bound

import QtQuick
import "../../components"
import "../../services"
import "../../core"
import "../../core/functions"
import "../../core/panels/lock"
import Quickshell
import Quickshell.Hyprland

/**
 * Redesigned Cyberpunk HUD Lock Surface:
 *   - Crisp unblurred active wallpaper backdrop (with video fallback to cached still frame)
 *   - Top-center live HH:MM:SS clock + date badge, top-left hollowed Arch crest & session info,
 *     top-right telemetry pills, and 4-corner true per-monitor resolution crosshairs
 *   - Bottom-left AUTHENTICATION card (Caps Lock warning, Shuffle Wallpaper, shake + red error flash)
 *   - Bottom-right auto-hiding NOW PLAYING // MPRIS PLAYER card
 *   - Smoky VaporTransitionContainer entry & unlock transition synced across monitors
 */
MouseArea {
    id: root
    required property var context
    property bool isGreeter: false
    property string greeterUser: ""
    property bool ctrlHeld: false

    // Exact physical per-monitor pixel dimensions matched cleanly from Hyprland.monitors
    readonly property var _matchedMonitor: {
        const mons = Hyprland.monitors?.values ?? [];
        const lw = Math.round(root.width);
        const lh = Math.round(root.height);
        for (let i = 0; i < mons.length; i++) {
            const m = mons[i];
            if (!m || m.width <= 0) continue;
            const s = (m.scale && m.scale > 0) ? m.scale : 1.0;
            if (Math.abs(Math.round(m.width / s) - lw) <= 4 && Math.abs(Math.round(m.height / s) - lh) <= 4) {
                return m;
            }
        }
        return null;
    }
    readonly property int physicalWidth: _matchedMonitor ? Math.round(_matchedMonitor.width) : Math.max(1, Math.round(root.width))
    readonly property int physicalHeight: _matchedMonitor ? Math.round(_matchedMonitor.height) : Math.max(1, Math.round(root.height))

    LockTheme {
        id: lockTheme
    }

    readonly property string fallbackWallpaperPath: Quickshell.shellPath("assets/default_wallpaper.jpg")

    function resolvedWallpaperSource() {
        let path = (Config.options.background.wallpaperPath && Config.options.background.wallpaperPath.length > 0)
            ? Config.options.background.wallpaperPath
            : root.fallbackWallpaperPath;

        // Video wallpapers fall back cleanly to their extracted poster thumbnail so lock stays crisp & lightweight
        const lower = path.toLowerCase();
        if (lower.endsWith(".mp4") || lower.endsWith(".webm") || lower.endsWith(".mkv") || lower.endsWith(".mov") || lower.endsWith(".gif")) {
            path = (Config.options.background.thumbnailPath && Config.options.background.thumbnailPath.length > 0)
                ? Config.options.background.thumbnailPath
                : (Quickshell.env("HOME") + "/.cache/video_wallpaper_thumb.jpg");
        }
        if (!path.startsWith("file://") && path.startsWith("/")) {
            path = "file://" + path;
        }
        return path;
    }

    function reloadWallpaper() {
        const src = resolvedWallpaperSource();
        bgImage.source = "";
        bgImage.source = src + "?v=" + Date.now();
    }

    Connections {
        target: Config.options.background
        function onWallpaperPathChanged() { root.reloadWallpaper(); }
    }
    Connections {
        target: Wallpapers
        function onChanged() { root.reloadWallpaper(); }
    }

    // Crisp unblurred wallpaper backdrop with subtle corner darkening for readability
    Image {
        id: bgImage
        anchors.fill: parent
        source: root.resolvedWallpaperSource()
        onStatusChanged: {
            if (status === Image.Error && !String(source).includes("default_wallpaper.jpg")) {
                source = "file://" + root.fallbackWallpaperPath;
            }
        }
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false

        // Light dark wash & subtle top/bottom edge scrims without blurring details
        Rectangle {
            anchors.fill: parent
            color: ColorUtils.applyAlpha("#070709", 0.22)
        }
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: parent.height * 0.24
            gradient: Gradient {
                GradientStop { position: 0.0; color: ColorUtils.applyAlpha("#060608", 0.58) }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: parent.height * 0.28
            gradient: Gradient {
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 1.0; color: ColorUtils.applyAlpha("#060608", 0.52) }
            }
        }
    }

    // Keep keyboard input focused safely on password entry
    function forceFieldFocus() {
        authCard.focusInput();
    }

    Connections {
        target: root.context
        function onShouldReFocus() { root.forceFieldFocus(); }
        function onUnlockingTransitionChanged() {
            if (root.context.unlockingTransition) {
                hudVaporFx.dismiss();
            } else if (root.isGreeter || GlobalStates.screenLocked) {
                hudVaporFx.reopen();
            }
        }
    }

    focus: true
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton
    onPressed: forceFieldFocus()
    onVisibleChanged: {
        if (visible) focusTimer.restart();
    }

    Timer {
        id: focusTimer
        interval: 60
        repeat: false
        onTriggered: root.forceFieldFocus()
    }

    Component.onCompleted: {
        forceFieldFocus();
        focusTimer.restart();
    }

    Keys.onPressed: event => {
        root.context.resetClearTimer();
        if (event.key === Qt.Key_Control) root.ctrlHeld = true;
        if (event.key === Qt.Key_Escape) root.context.currentText = "";
        forceFieldFocus();
    }
    Keys.onReleased: event => {
        if (event.key === Qt.Key_Control) root.ctrlHeld = false;
        forceFieldFocus();
    }

    // Smoky Vapor Wrapper around HUD Overlays & Cards
    VaporTransitionContainer {
        id: hudVaporFx
        anchors.fill: parent
        openDuration: Math.round((Config.options?.appearance?.animations?.panelOpenDuration ?? 680) * (Config.options?.appearance?.animations?.speedScale ?? 1.0))
        closeDuration: Math.round((Config.options?.appearance?.animations?.panelCloseDuration ?? 560) * (Config.options?.appearance?.animations?.speedScale ?? 1.0))
        startDelayMs: 20
        enableRipples: false
        glowCoreColor: lockTheme.accentPrimary
        glowEdgeColor: lockTheme.accentTertiary

        onClosed: {
            if (root.context.unlockingTransition) {
                root.context.finishUnlock();
            }
        }

        // Top-level HUD Telemetry Layer
        LockHudOverlay {
            anchors.fill: parent
            theme: lockTheme
            physicalWidth: root.physicalWidth
            physicalHeight: root.physicalHeight
            isGreeter: root.isGreeter
            greeterUser: root.greeterUser
        }

        // Bottom-Left AUTHENTICATION Card
        LockAuthCard {
            id: authCard
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.leftMargin: Math.max(46, parent.width * 0.048)
            anchors.bottomMargin: Math.max(54, parent.height * 0.068)
            width: Math.min(540, parent.width * 0.43)
            theme: lockTheme
            context: root.context
            isGreeter: root.isGreeter
            greeterUser: root.greeterUser
            ctrlHeld: root.ctrlHeld
        }

        // Bottom-Right NOW PLAYING // MPRIS PLAYER Card (1.7x scaled, auto-hides when idle)
        LockMediaCard {
            id: mediaCard
            visible: !root.isGreeter
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: Math.max(46, parent.width * 0.048)
            anchors.bottomMargin: Math.max(54, parent.height * 0.068)
            width: Math.min(918, Math.max(460, parent.width - authCard.width - Math.max(46, parent.width * 0.048) * 2 - 28))
            theme: lockTheme
            lockActive: (!root.isGreeter && GlobalStates.screenLocked) && !root.context.unlockingTransition
        }
    }
}
