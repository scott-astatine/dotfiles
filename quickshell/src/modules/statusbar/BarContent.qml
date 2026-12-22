pragma ComponentBehavior: Bound

import "./weather"
import "../../components"
import "../../services"
import "../../core"
import "../../core/functions"
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower

Item {
    id: root

    BarTheme { id: theme }

    readonly property real notchDepth: Math.max(0, Math.min(Math.round(Appearance.sizes.baseBarHeight * 0.48), Config.options?.bar?.notchDepth ?? 9))
    readonly property real stripHeight: Appearance.sizes.baseBarHeight - notchDepth
    readonly property real floatGap: Config.options.bar.cornerStyle === 1 ? Appearance.sizes.hyprlandGapsOut : 0

    property var screen: root.QsWindow.window?.screen
    property var brightnessMonitor: Brightness.getMonitorForScreen(screen)
    property real useShortenedForm: (Appearance.sizes.barHellaShortenScreenWidthThreshold >= screen?.width)
        ? 2
        : ((Appearance.sizes.barShortenScreenWidthThreshold >= screen?.width) ? 1 : 0)

    readonly property bool hasTrayItems: (TrayService.pinnedItems.length + TrayService.unpinnedItems.length) > 0

    // Synchronized Center-Outward Cockpit Shockwave + Dual-Echo Harmonic Trail
    property real kineticWave: -0.2
    property real echoWave: -0.2
    property real cutoutFlare: 0.0
    property real _glitchProgress: 0.0
    property real _glitchSeed: 1.0
    readonly property bool barHovered: barLeftSideMouseArea.containsMouse || barRightSideMouseArea.containsMouse || resourcesBay.containsMouse
    readonly property bool animMasterEnabled: Config.options?.appearance?.animations?.enabled ?? true
    readonly property bool shockwaveEnabled: animMasterEnabled && (Config.options?.appearance?.animations?.barShockwaveEnabled ?? true)
    readonly property bool laserPulseEnabled: animMasterEnabled && (Config.options?.appearance?.animations?.barLaserPulseEnabled ?? true)
    readonly property bool pillSweepEnabled: animMasterEnabled && (Config.options?.appearance?.animations?.barPillSweepEnabled ?? true)
    readonly property bool barGlitchEnabled: animMasterEnabled && (Config.options?.appearance?.animations?.barGlitchEnabled ?? true)

    onLaserPulseEnabledChanged: {
        if (!laserPulseEnabled) {
            kineticAnim.stop();
            echoAnim.stop();
            echoDelayTimer.stop();
            root.kineticWave = -0.2;
            root.echoWave = -0.2;
        }
    }
    onShockwaveEnabledChanged: {
        if (!shockwaveEnabled) {
            cutoutFlareAnim.stop();
            root.cutoutFlare = 0.0;
        }
    }
    onPillSweepEnabledChanged: {
        if (!pillSweepEnabled) {
            rightCascadeTimer.stop();
            mediaCascadeTimer.stop();
            trayCascadeTimer.stop();
            capsuleCascadeTimer.stop();
        }
    }
    onBarGlitchEnabledChanged: {
        if (!barGlitchEnabled) {
            barGlitchAnim.stop();
            root._glitchProgress = 0.0;
        }
    }

    Timer {
        interval: Math.max(800, Config.options?.appearance?.animations?.barPulseInterval ?? 3200)
        running: GlobalStates.barOpen && !GlobalStates.screenLocked && Config.options.bar.showBackground
            && (root.shockwaveEnabled || root.laserPulseEnabled || root.pillSweepEnabled)
        repeat: true
        onTriggered: {
            if (root.shockwaveEnabled)
                resourcesBay.triggerShockwave();
            if (root.shockwaveEnabled) {
                wingLaunchTimer.restart();
            } else {
                if (root.laserPulseEnabled) {
                    kineticAnim.restart();
                    echoDelayTimer.restart();
                }
                if (root.pillSweepEnabled)
                    rightCascadeTimer.restart();
            }
        }
    }
    Timer {
        id: wingLaunchTimer
        interval: 190
        repeat: false
        onTriggered: {
            if (root.shockwaveEnabled)
                cutoutFlareAnim.restart();
            if (root.laserPulseEnabled) {
                kineticAnim.restart();
                echoDelayTimer.restart();
            }
            if (root.pillSweepEnabled)
                rightCascadeTimer.restart();
        }
    }
    Timer {
        id: echoDelayTimer
        interval: 145
        repeat: false
        onTriggered: {
            if (root.laserPulseEnabled)
                echoAnim.restart();
        }
    }
    Timer {
        id: rightCascadeTimer
        interval: 110
        repeat: false
        onTriggered: {
            if (!root.pillSweepEnabled) return;
            if (weatherLoader.item && typeof weatherLoader.item.triggerSweep === "function")
                weatherLoader.item.triggerSweep();
            mediaCascadeTimer.restart();
        }
    }
    Timer {
        id: mediaCascadeTimer
        interval: 95
        repeat: false
        onTriggered: {
            if (!root.pillSweepEnabled) return;
            if (mediaPill.visible) mediaPill.triggerSweep();
            trayCascadeTimer.restart();
        }
    }
    Timer {
        id: trayCascadeTimer
        interval: 95
        repeat: false
        onTriggered: {
            if (!root.pillSweepEnabled) return;
            if (trayGroup.visible) trayGroup.triggerSweep();
            capsuleCascadeTimer.restart();
        }
    }
    Timer {
        id: capsuleCascadeTimer
        interval: 95
        repeat: false
        onTriggered: {
            if (!root.pillSweepEnabled) return;
            rightCapsule.triggerSweep();
        }
    }
    NumberAnimation {
        id: cutoutFlareAnim
        target: root
        property: "cutoutFlare"
        from: 1.0
        to: 0.0
        duration: 420
        easing.type: Easing.OutCubic
    }
    NumberAnimation {
        id: kineticAnim
        target: root
        property: "kineticWave"
        from: 0.0
        to: 1.15
        duration: Math.round((Config.options?.appearance?.animations?.barWaveDuration ?? 880) * (Config.options?.appearance?.animations?.speedScale ?? 1.0))
        easing.type: Easing.OutCubic
        onFinished: root.kineticWave = -0.2
    }
    NumberAnimation {
        id: echoAnim
        target: root
        property: "echoWave"
        from: 0.0
        to: 1.15
        duration: Math.round((Config.options?.appearance?.animations?.barWaveDuration ?? 880) * 1.07 * (Config.options?.appearance?.animations?.speedScale ?? 1.0))
        easing.type: Easing.OutCubic
        onFinished: root.echoWave = -0.2
    }

    // Periodic Kinetic Signal Sync HUD glitch (paused while hovered or locked)
    Timer {
        interval: Math.max(1000, Config.options?.appearance?.animations?.barGlitchInterval ?? 6500)
        running: GlobalStates.barOpen && !GlobalStates.screenLocked && !root.barHovered && root.barGlitchEnabled
        repeat: true
        onTriggered: {
            root._glitchSeed = Math.random() * 50.0 + 1.0;
            barGlitchAnim.restart();
        }
    }
    NumberAnimation {
        id: barGlitchAnim
        target: root
        property: "_glitchProgress"
        from: 0.0
        to: 1.0
        duration: 300
        easing.type: Easing.Linear
        onFinished: root._glitchProgress = 0.0
    }

    // Smoked frosted-glass HUD backing for Hug/Rect modes (cornerStyle !== 1)
    Rectangle {
        id: barBackground
        visible: Config.options.bar.cornerStyle !== 1
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        height: root.stripHeight
        gradient: Gradient {
            GradientStop {
                position: 0.0
                color: Config.options.bar.showBackground
                    ? ColorUtils.applyAlpha(ColorUtils.mix("#ffffff", theme.barBg, 0.05), theme.barBg.a)
                    : "transparent"
            }
            GradientStop {
                position: 0.42
                color: Config.options.bar.showBackground ? theme.barBg : "transparent"
            }
            GradientStop {
                position: 1.0
                color: Config.options.bar.showBackground
                    ? ColorUtils.applyAlpha(ColorUtils.mix("#000000", theme.barBg, 0.18), theme.barBg.a)
                    : "transparent"
            }
        }

        // Ultra-faint top glass specular edge
        Rectangle {
            visible: Config.options.bar.showBackground
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
            }
            height: 1
            color: Qt.rgba(1.0, 1.0, 1.0, 0.07)
        }
    }

    // Unified Float mode cockpit wings with parallel / and \ angled cutouts around the center island
    Canvas {
        id: floatShellCanvas
        anchors.fill: parent
        visible: Config.options.bar.showBackground && Config.options.bar.cornerStyle === 1
        antialiasing: true

        readonly property real gap: root.floatGap
        readonly property real sh: root.stripHeight
        readonly property real nxLeft: middleSection.x
        readonly property real nxRight: middleSection.x + middleSection.width
        readonly property real rad: Appearance.rounding.windowRounding
        readonly property color bg: theme.barBg
        readonly property color bd: theme.pillBorder
        readonly property color bds: theme.pillBorderStrong
        readonly property real cFlare: root.cutoutFlare

        onGapChanged: requestPaint()
        onShChanged: requestPaint()
        onNxLeftChanged: requestPaint()
        onNxRightChanged: requestPaint()
        onBgChanged: requestPaint()
        onBdChanged: requestPaint()
        onBdsChanged: requestPaint()
        onCFlareChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            ctx.clearRect(0, 0, w, h);
            if (w <= 40 || h <= 20) return;

            const g = floatShellCanvas.gap;
            const y0 = g;
            const y1 = g + floatShellCanvas.sh;
            const r = Math.min(floatShellCanvas.rad, floatShellCanvas.sh * 0.48);
            const lx0 = g;
            const rx1 = w - g;

            // Parallel slope matching Resources.qml (/_____________\): dx/dy = 24 / 45 = 0.5333
            const slopeDx = (y1 - y0) * (24.0 / 45.0);
            const lxBot = Math.max(lx0 + r + 8, floatShellCanvas.nxLeft - 3);
            const lxTop = lxBot + slopeDx;
            const rxBot = Math.min(rx1 - r - 8, floatShellCanvas.nxRight + 3);
            const rxTop = rxBot - slopeDx;

            const grad = ctx.createLinearGradient(0, y0, 0, y1);
            grad.addColorStop(0.0, ColorUtils.applyAlpha(ColorUtils.mix("#ffffff", floatShellCanvas.bg, 0.04), floatShellCanvas.bg.a));
            grad.addColorStop(0.45, floatShellCanvas.bg);
            grad.addColorStop(1.0, ColorUtils.applyAlpha(ColorUtils.mix("#000000", floatShellCanvas.bg, 0.18), floatShellCanvas.bg.a));

            function drawWing(isLeft) {
                ctx.beginPath();
                if (isLeft) {
                    ctx.moveTo(lx0 + r, y0);
                    ctx.lineTo(lxTop - 2, y0);
                    ctx.quadraticCurveTo(lxTop + 1, y0, lxTop - 1, y0 + 3);
                    ctx.lineTo(lxBot + 2, y1 - 3);
                    ctx.quadraticCurveTo(lxBot, y1, lxBot - 3, y1);
                    ctx.lineTo(lx0 + r, y1);
                    ctx.quadraticCurveTo(lx0, y1, lx0, y1 - r);
                    ctx.lineTo(lx0, y0 + r);
                    ctx.quadraticCurveTo(lx0, y0, lx0 + r, y0);
                } else {
                    ctx.moveTo(rxTop + 2, y0);
                    ctx.lineTo(rx1 - r, y0);
                    ctx.quadraticCurveTo(rx1, y0, rx1, y0 + r);
                    ctx.lineTo(rx1, y1 - r);
                    ctx.quadraticCurveTo(rx1, y1, rx1 - r, y1);
                    ctx.lineTo(rxBot + 3, y1);
                    ctx.quadraticCurveTo(rxBot, y1, rxBot - 2, y1 - 3);
                    ctx.lineTo(rxTop + 1, y0 + 3);
                    ctx.quadraticCurveTo(rxTop - 1, y0, rxTop + 2, y0);
                }
                ctx.closePath();
                ctx.fillStyle = grad;
                ctx.fill();

                ctx.lineWidth = 1.1;
                ctx.strokeStyle = floatShellCanvas.bd;
                ctx.stroke();

                // Brightened inner angled cutout wall (/ on left wing, \ on right wing) with shockwave handoff flare
                const fl = floatShellCanvas.cFlare;
                const wallCol = fl > 0.02
                    ? ColorUtils.mix(ColorUtils.mix("#ffffff", theme.accent, 0.45), floatShellCanvas.bds, fl * 0.85)
                    : floatShellCanvas.bds;
                ctx.beginPath();
                if (isLeft) {
                    ctx.moveTo(lxTop - 1, y0 + 2);
                    ctx.lineTo(lxBot + 1, y1 - 2);
                } else {
                    ctx.moveTo(rxTop + 1, y0 + 2);
                    ctx.lineTo(rxBot - 1, y1 - 2);
                }
                ctx.lineWidth = 1.3 + fl * 1.1;
                ctx.strokeStyle = wallCol;
                ctx.stroke();
            }

            drawWing(true);
            drawWing(false);
        }
    }

    // Shader container wraps interactive bar content & hairlines cleanly for brief idle HUD sync ripples
    Item {
        id: barStage
        anchors.fill: parent
        layer.enabled: root._glitchProgress > 0.001 && root._glitchProgress < 0.999
        layer.smooth: false
        layer.effect: ShaderEffect {
            readonly property real progress: root._glitchProgress
            readonly property real seed: root._glitchSeed
            readonly property vector2d resolution: Qt.vector2d(Math.max(1, barStage.width), Math.max(1, barStage.height))
            readonly property color accentColor: theme.accent
            fragmentShader: Qt.resolvedUrl("../../components/shaders/hud_glitch.frag.qsb")
        }

        // Split glowing bottom hairlines with clipped dual-echo bi-tonal comets
        Item {
            visible: Config.options.bar.showBackground
            clip: true
            anchors {
                left: parent.left
                leftMargin: Config.options.bar.cornerStyle === 1
                    ? (root.floatGap + Math.min(Appearance.rounding.windowRounding, root.stripHeight * 0.48) - 1)
                    : 0
                right: middleSection.left
                rightMargin: Config.options.bar.cornerStyle === 1 ? 6 : -1
            }
            y: root.floatGap + root.stripHeight - 1.1
            height: 3

            Rectangle {
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 1.2
                color: theme.pillBorderStrong
            }
            // Primary directional comet (right -> left: sharp head on left, tapering secondary tail on right)
            Rectangle {
                visible: root.kineticWave >= 0.0 && root.kineticWave <= 1.15
                y: 0
                width: Math.max(80, parent.width * 0.28)
                height: 2.5
                x: (1.0 - root.kineticWave) * parent.width - width * 0.5
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 0.18; color: ColorUtils.mix("#ffffff", theme.hairlinePulse, 0.45) }
                    GradientStop { position: 0.42; color: theme.hairlinePulse }
                    GradientStop { position: 0.72; color: ColorUtils.applyAlpha(theme.secondary, 0.55) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }
            // Secondary harmonic echo trail
            Rectangle {
                visible: root.echoWave >= 0.0 && root.echoWave <= 1.15
                y: 0.2
                width: Math.max(55, parent.width * 0.20)
                height: 1.5
                opacity: 0.46
                x: (1.0 - root.echoWave) * parent.width - width * 0.5
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 0.26; color: theme.secondary }
                    GradientStop { position: 0.60; color: ColorUtils.applyAlpha(theme.secondary, 0.45) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }
        }
        Item {
            visible: Config.options.bar.showBackground
            clip: true
            anchors {
                left: middleSection.right
                leftMargin: Config.options.bar.cornerStyle === 1 ? 6 : -1
                right: parent.right
                rightMargin: Config.options.bar.cornerStyle === 1
                    ? (root.floatGap + Math.min(Appearance.rounding.windowRounding, root.stripHeight * 0.48) - 1)
                    : 0
            }
            y: root.floatGap + root.stripHeight - 1.1
            height: 3

            Rectangle {
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 1.2
                color: theme.pillBorderStrong
            }
            // Primary directional comet (left -> right: tapering secondary tail on left, sharp head on right)
            Rectangle {
                visible: root.kineticWave >= 0.0 && root.kineticWave <= 1.15
                y: 0
                width: Math.max(80, parent.width * 0.28)
                height: 2.5
                x: root.kineticWave * parent.width - width * 0.5
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 0.28; color: ColorUtils.applyAlpha(theme.secondary, 0.55) }
                    GradientStop { position: 0.58; color: theme.hairlinePulse }
                    GradientStop { position: 0.82; color: ColorUtils.mix("#ffffff", theme.hairlinePulse, 0.45) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }
            // Secondary harmonic echo trail
            Rectangle {
                visible: root.echoWave >= 0.0 && root.echoWave <= 1.15
                y: 0.2
                width: Math.max(55, parent.width * 0.20)
                height: 1.5
                opacity: 0.46
                x: root.echoWave * parent.width - width * 0.5
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 0.40; color: ColorUtils.applyAlpha(theme.secondary, 0.45) }
                    GradientStop { position: 0.74; color: theme.secondary }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }
        }

        // LEFT CLUSTER: Arch Launcher | Workspaces (1-4+) | Active Window Chip (scroll = brightness)
        FocusedScrollMouseArea {
            id: barLeftSideMouseArea

            anchors {
                top: parent.top
                topMargin: root.floatGap
                left: parent.left
                leftMargin: root.floatGap
                right: middleSection.left
                rightMargin: 6
            }
            height: root.stripHeight
            implicitWidth: leftSectionRowLayout.implicitWidth
            implicitHeight: root.stripHeight

            onScrollDown: Brightness.decreaseBrightnessForScreen(screen?.name)
            onScrollUp: Brightness.increaseBrightnessForScreen(screen?.name)
            onMovedAway: GlobalStates.osdBrightnessOpen = false
            onPressed: event => {
                if (event.button === Qt.LeftButton) {
                    GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
                }
            }

            RowLayout {
                id: leftSectionRowLayout
                anchors {
                    fill: parent
                    leftMargin: 10
                    rightMargin: 8
                }
                spacing: 8

                // Hollowed Outlined Arch Crest Overview Toggle matching SidebarHeader emblem
                Item {
                    id: distroLauncherButton
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 32
                    implicitHeight: theme.capsuleHeight

                    HudPillCanvas {
                        anchors.fill: parent
                        chamfer: 4.5
                        fillColor: (launcherMouse.containsMouse || GlobalStates.overviewOpen)
                            ? theme.hoverBg
                            : ColorUtils.applyAlpha(theme.pillBg, 0.45)
                        borderColor: (launcherMouse.containsMouse || GlobalStates.overviewOpen)
                            ? theme.accent
                            : theme.pillBorder
                        sheenOpacity: 0.14
                    }

                    Item {
                        anchors.centerIn: parent
                        width: 22
                        height: 22
                        scale: launcherMouse.containsMouse ? 1.08 : 1.0
                        Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack } }

                        Shape {
                            width: 214
                            height: 214
                            transformOrigin: Item.TopLeft
                            scale: 22 / 214
                            preferredRendererType: Shape.CurveRenderer

                            // Outer soft neon glow trace
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: ColorUtils.applyAlpha(theme.accent, 0.30)
                                strokeWidth: 22
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin
                                PathSvg {
                                    path: "M 106.917,11.651 C 98.46,32.385 93.359,45.948 83.943,66.066 C 89.716,72.186 96.802,79.312 108.31,87.361 C 95.938,82.27 87.499,77.158 81.192,71.854 C 69.141,97 50.262,132.818 11.949,201.659 C 42.062,184.274 65.404,173.556 87.159,169.467 C 86.225,165.449 85.694,161.103 85.73,156.568 L 85.765,155.604 C 86.243,136.311 96.279,121.475 108.168,122.483 C 120.056,123.49 129.297,139.956 128.819,159.248 C 128.729,162.878 128.32,166.371 127.604,169.61 C 149.123,173.819 172.216,184.509 201.921,201.659 C 196.064,190.875 190.836,181.154 185.843,171.896 C 177.979,165.801 169.776,157.868 153.043,149.28 C 164.544,152.268 172.779,155.716 179.197,159.57 C 128.435,65.06 124.325,52.501 106.917,11.651 Z"
                                }
                            }

                            // Crisp hollowed primary stroke + subtle inner tint
                            ShapePath {
                                fillColor: ColorUtils.applyAlpha(theme.accent, 0.10)
                                strokeColor: theme.accent
                                strokeWidth: 11
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin
                                PathSvg {
                                    path: "M 106.917,11.651 C 98.46,32.385 93.359,45.948 83.943,66.066 C 89.716,72.186 96.802,79.312 108.31,87.361 C 95.938,82.27 87.499,77.158 81.192,71.854 C 69.141,97 50.262,132.818 11.949,201.659 C 42.062,184.274 65.404,173.556 87.159,169.467 C 86.225,165.449 85.694,161.103 85.73,156.568 L 85.765,155.604 C 86.243,136.311 96.279,121.475 108.168,122.483 C 120.056,123.49 129.297,139.956 128.819,159.248 C 128.729,162.878 128.32,166.371 127.604,169.61 C 149.123,173.819 172.216,184.509 201.921,201.659 C 196.064,190.875 190.836,181.154 185.843,171.896 C 177.979,165.801 169.776,157.868 153.043,149.28 C 164.544,152.268 172.779,155.716 179.197,159.57 C 128.435,65.06 124.325,52.501 106.917,11.651 Z"
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: launcherMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: GlobalStates.overviewOpen = !GlobalStates.overviewOpen
                    }
                }

                // Workspaces 1-4+ sliding chamfered chips
                Workspaces {
                    id: workspacesWidget
                    screen: root.screen
                    Layout.alignment: Qt.AlignVCenter
                }

                ActiveWindow {
                    id: activeWindowWidget
                    screen: root.screen
                    Layout.alignment: Qt.AlignVCenter
                    visible: activeWindowWidget.hasWindow && root.useShortenedForm === 0
                }

                Item { Layout.fillWidth: true }
            }
        }

        // CENTER CLUSTER: Chamfered Notched Telemetry Bay dipping below stripHeight
        Item {
            id: middleSection
            anchors {
                top: parent.top
                topMargin: root.floatGap
                bottom: parent.bottom
                bottomMargin: root.floatGap
                horizontalCenter: parent.horizontalCenter
            }
            implicitWidth: resourcesBay.implicitWidth

            Resources {
                id: resourcesBay
                notchStartY: root.stripHeight - 0.5
                anchors {
                    top: parent.top
                    bottom: parent.bottom
                    horizontalCenter: parent.horizontalCenter
                }
            }
        }

        // RIGHT CLUSTER: Weather | Media | SysTray | Compact Unified Status + Clock Capsule (scroll = volume)
        FocusedScrollMouseArea {
            id: barRightSideMouseArea

            anchors {
                top: parent.top
                topMargin: root.floatGap
                left: middleSection.right
                leftMargin: 6
                right: parent.right
                rightMargin: root.floatGap
            }
            height: root.stripHeight
            implicitWidth: rightSectionRowLayout.implicitWidth
            implicitHeight: root.stripHeight

            onScrollDown: Audio.decrementVolume()
            onScrollUp: Audio.incrementVolume()
            onMovedAway: GlobalStates.osdVolumeOpen = false
            onPressed: event => {
                if (event.button === Qt.LeftButton) {
                    GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
                }
            }

            RowLayout {
                id: rightSectionRowLayout
                anchors {
                    fill: parent
                    leftMargin: 6
                    rightMargin: 8
                }
                spacing: 4

                Item { Layout.fillWidth: true }

                // 1. Weather Temperature Pill
                Loader {
                    id: weatherLoader
                    Layout.alignment: Qt.AlignVCenter
                    active: Config.options.bar.weather.enable
                    visible: active
                    sourceComponent: WeatherBar {}
                }

                // 2. Compact Mini Cava Equalizer Media Pill (auto-hidden when no media active, no title)
                Media {
                    id: mediaPill
                    Layout.alignment: Qt.AlignVCenter
                    visible: hasMedia && root.useShortenedForm < 2
                }

                // 3. System Tray right before Wi-Fi / Bluetooth
                BarGroup {
                    id: trayGroup
                    Layout.alignment: Qt.AlignVCenter
                    visible: root.useShortenedForm === 0 && root.hasTrayItems
                    padding: 5
                    backgroundColor: ColorUtils.applyAlpha(theme.pillBg, 0.42)
                    borderColor: theme.pillBorder
                    SysTray {
                        Layout.alignment: Qt.AlignVCenter
                        invertSide: Config?.options.bar.bottom
                        showOverflowMenu: false
                        showSeparator: false
                    }
                }

                // 4. Compact Unified Right Cockpit Capsule: [Wi-Fi BT Vol% (Mic) Bat% (Bell) | Clock • Date ///]
                BarGroup {
                    id: rightCapsule
                    Layout.alignment: Qt.AlignVCenter
                    padding: 7
                    showTicks: true
                    highlighted: GlobalStates.wifiPopupOpen || GlobalStates.bluetoothPopupOpen || GlobalStates.sidebarRightOpen

                    RowLayout {
                        spacing: 7

                        // Wi-Fi
                        MouseArea {
                            implicitWidth: wifiIcon.implicitWidth
                            implicitHeight: 24
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            scale: containsMouse ? 1.15 : 1.0
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                            onPressed: event => {
                                event.accepted = true;
                                rightCapsule.triggerSweep();
                                GlobalStates.wifiPopupOpen = !GlobalStates.wifiPopupOpen;
                            }
                            MaterialSymbol {
                                id: wifiIcon
                                anchors.centerIn: parent
                                text: Network.materialSymbol
                                iconSize: theme.iconMain
                                color: GlobalStates.wifiPopupOpen ? theme.accent : (parent.containsMouse ? theme.textPrimary : theme.textSecondary)
                            }
                        }

                        // Bluetooth
                        MouseArea {
                            visible: BluetoothStatus.available
                            implicitWidth: btIcon.implicitWidth
                            implicitHeight: 24
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            scale: containsMouse ? 1.15 : 1.0
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                            onPressed: event => {
                                event.accepted = true;
                                rightCapsule.triggerSweep();
                                GlobalStates.bluetoothPopupOpen = !GlobalStates.bluetoothPopupOpen;
                            }
                            MaterialSymbol {
                                id: btIcon
                                anchors.centerIn: parent
                                text: BluetoothStatus.connected ? "bluetooth_connected" : BluetoothStatus.enabled ? "bluetooth" : "bluetooth_disabled"
                                iconSize: theme.iconMain
                                color: GlobalStates.bluetoothPopupOpen
                                    ? theme.accent
                                    : (BluetoothStatus.connected ? theme.secondary : (parent.containsMouse ? theme.textPrimary : theme.textSecondary))
                            }
                        }

                        // Audio Volume Icon + % + micro fill bar
                        MouseArea {
                            id: audioBtn
                            implicitWidth: audioCol.implicitWidth
                            implicitHeight: 24
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            scale: containsMouse ? 1.06 : 1.0
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                            onPressed: event => {
                                event.accepted = true;
                                rightCapsule.triggerSweep();
                                Audio.toggleMute();
                            }
                            ColumnLayout {
                                id: audioCol
                                anchors.centerIn: parent
                                spacing: 1
                                readonly property bool isMuted: Audio.sink?.audio?.muted ?? false
                                RowLayout {
                                    spacing: 2
                                    MaterialSymbol {
                                        text: audioCol.isMuted ? "volume_off" : ((Audio.value || 0) >= 0.5 ? "volume_up" : "volume_down")
                                        iconSize: theme.iconMain
                                        fill: 1
                                        color: audioCol.isMuted ? theme.error : (audioBtn.containsMouse ? theme.accent : theme.textSecondary)
                                    }
                                    StyledText {
                                        text: `${Math.round((Audio.value || 0) * 100)}%`
                                        font.family: theme.monoFont
                                        font.pixelSize: theme.fsSmall
                                        font.weight: Font.DemiBold
                                        color: audioCol.isMuted ? theme.textMuted : theme.textPrimary
                                    }
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 1.5
                                    color: ColorUtils.applyAlpha(theme.dividerColor, 0.5)
                                    Rectangle {
                                        height: parent.height
                                        width: audioCol.isMuted ? 0 : Math.max(2, parent.width * Math.max(0, Math.min(1, Audio.value || 0)))
                                        color: audioCol.isMuted ? theme.error : theme.accent
                                        Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                    }
                                }
                            }
                        }

                        // Microphone icon: visible ONLY when muted OR actively recording/captured
                        MouseArea {
                            id: micBtn
                            readonly property bool micMuted: Audio.source?.audio?.muted ?? false
                            readonly property bool micInUse: Privacy.micActive || ((Audio.inputAppNodes?.length ?? 0) > 0)
                            readonly property bool showMic: micMuted || micInUse
                            visible: showMic
                            implicitWidth: showMic ? (micIcon.implicitWidth + 4) : 0
                            implicitHeight: 24
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            scale: containsMouse ? 1.15 : 1.0
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                            onPressed: event => {
                                event.accepted = true;
                                rightCapsule.triggerSweep();
                                Audio.toggleMicMute();
                            }
                            MaterialSymbol {
                                id: micIcon
                                anchors.centerIn: parent
                                text: micBtn.micMuted ? "mic_off" : "mic"
                                iconSize: theme.iconMain
                                fill: 1
                                color: micBtn.micMuted ? theme.error : theme.accent
                                SequentialAnimation on scale {
                                    running: micBtn.micInUse && !micBtn.micMuted && GlobalStates.barOpen && !GlobalStates.screenLocked
                                    loops: Animation.Infinite
                                    NumberAnimation { from: 1.0; to: 1.32; duration: 400; easing.type: Easing.InOutSine }
                                    NumberAnimation { from: 1.32; to: 1.0; duration: 400; easing.type: Easing.InOutSine }
                                }
                            }
                            Rectangle {
                                visible: micBtn.micInUse && !micBtn.micMuted
                                anchors {
                                    top: parent.top
                                    right: parent.right
                                    topMargin: 1
                                }
                                width: 6
                                height: 6
                                radius: 3
                                color: theme.accent
                                SequentialAnimation on opacity {
                                    running: micBtn.micInUse && !micBtn.micMuted && GlobalStates.barOpen && !GlobalStates.screenLocked
                                    loops: Animation.Infinite
                                    NumberAnimation { from: 1.0; to: 0.15; duration: 400; easing.type: Easing.InOutSine }
                                    NumberAnimation { from: 0.15; to: 1.0; duration: 400; easing.type: Easing.InOutSine }
                                }
                            }
                        }

                        // Compact horizontal battery with percentage overlaid inside icon
                        BatteryIndicator {
                            visible: Battery.available
                            Layout.alignment: Qt.AlignVCenter
                        }

                        // Notifications bell: visible ONLY when unread notifications > 0
                        MouseArea {
                            id: notifBtn
                            visible: Notifications.unread > 0
                            implicitWidth: visible ? notifRow.implicitWidth : 0
                            implicitHeight: 24
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            scale: containsMouse ? 1.12 : 1.0
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                            onPressed: event => {
                                event.accepted = true;
                                rightCapsule.triggerSweep();
                                GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
                            }
                            NotificationUnreadCount {
                                id: notifRow
                                anchors.centerIn: parent
                            }
                        }

                        // Divider between Status Indicators & Clock
                        Rectangle {
                            width: 1
                            height: 16
                            color: theme.dividerColor
                            Layout.alignment: Qt.AlignVCenter
                        }

                        // Clock & Korean Weekday embedded inside unified right capsule (room for /// ticks)
                        ClockWidget {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.rightMargin: 14
                            embedded: true
                            showDate: (Config.options.bar.verbose && root.useShortenedForm < 2)
                        }
                    }
                }
            }
        }
    }
}
