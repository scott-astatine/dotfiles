pragma ComponentBehavior: Bound

import "../../../core"
import "../../../components"
import QtQuick

/**
 * Per-block animation stage for the modular Right Command Deck:
 *   - Combines staggered 3D perspective hinge unfold + smoky VaporTransitionContainer dissolve
 *   - Runs lightweight idle Kinetic Signal Sync / RGB Tear glitch bursts strictly when settled & un-hovered
 */
Item {
    id: root
    required property var theme
    required property bool panelOpen
    required property bool closing

    property int openDelayMs: 0
    property int closeDelayMs: 0
    property real tiltYDeg: 26
    property real tiltXDeg: 7
    property real slideDistance: 46

    property real _reveal3d: 0.0
    property real _glitchProgress: 0.0
    property real _glitchSeed: 1.0

    readonly property real _animScale: Config.options?.appearance?.animations?.speedScale ?? 1.0
    readonly property int _openDur: Math.max(80, Math.round((Config.options?.appearance?.animations?.sidebarOpenDuration ?? 460) * _animScale))
    readonly property int _closeDur: Math.max(80, Math.round((Config.options?.appearance?.animations?.sidebarCloseDuration ?? 360) * _animScale))

    default property alias contentData: glitchHost.data

    readonly property bool isBusyTransitioning: vaporFx.transitionShaderActive || _reveal3d < 0.99 || root.closing

    function startOpenSequence() {
        closeDelayTimer.stop();
        close3dAnim.stop();
        stopGlitch();

        if (root.openDelayMs <= 0) {
            open3dAnim.restart();
            vaporFx.openNow();
        } else {
            openDelayTimer.restart();
        }
    }

    function startCloseSequence() {
        openDelayTimer.stop();
        open3dAnim.stop();
        stopGlitch();

        if (root.closeDelayMs <= 0) {
            close3dAnim.restart();
            vaporFx.dismiss();
        } else {
            closeDelayTimer.restart();
        }
    }

    function triggerGlitch(seedVal) {
        if (root.isBusyTransitioning || !root.panelOpen || root.closing) return;
        root._glitchSeed = seedVal || (Math.random() * 50.0 + 1.0);
        glitchAnim.restart();
    }

    function stopGlitch() {
        glitchAnim.stop();
        root._glitchProgress = 0.0;
    }

    onPanelOpenChanged: {
        if (root.panelOpen && !root.closing) {
            startOpenSequence();
        }
    }

    onClosingChanged: {
        if (root.closing) {
            startCloseSequence();
        }
    }

    Component.onCompleted: {
        if (root.panelOpen && !root.closing) {
            startOpenSequence();
        }
    }

    Timer {
        id: openDelayTimer
        interval: Math.max(1, root.openDelayMs)
        repeat: false
        onTriggered: {
            if (root.panelOpen && !root.closing) {
                open3dAnim.restart();
                vaporFx.openNow();
            }
        }
    }

    Timer {
        id: closeDelayTimer
        interval: Math.max(1, root.closeDelayMs)
        repeat: false
        onTriggered: {
            if (root.closing) {
                close3dAnim.restart();
                vaporFx.dismiss();
            }
        }
    }

    NumberAnimation {
        id: open3dAnim
        target: root
        property: "_reveal3d"
        from: 0.0
        to: 1.0
        duration: Math.max(80, Math.round(root._openDur * (480 / 460)))
        easing.type: Easing.OutBack
        easing.overshoot: 0.52
    }

    NumberAnimation {
        id: close3dAnim
        target: root
        property: "_reveal3d"
        to: 0.0
        duration: root._closeDur
        easing.type: Easing.InCubic
    }

    NumberAnimation {
        id: glitchAnim
        target: root
        property: "_glitchProgress"
        from: 0.0
        to: 1.0
        duration: Math.max(80, Math.round(300 * root._animScale))
        easing.type: Easing.Linear
        onFinished: root._glitchProgress = 0.0
    }

    Item {
        id: transformStage
        anchors.fill: parent
        scale: 0.92 + 0.08 * root._reveal3d
        transform: [
            Rotation {
                origin.x: transformStage.width
                origin.y: transformStage.height * 0.5
                axis { x: 0; y: 1; z: 0 }
                angle: (1.0 - root._reveal3d) * root.tiltYDeg
            },
            Rotation {
                origin.x: transformStage.width * 0.5
                origin.y: 0
                axis { x: 1; y: 0; z: 0 }
                angle: (1.0 - root._reveal3d) * root.tiltXDeg
            },
            Translate {
                x: (1.0 - root._reveal3d) * root.slideDistance
            }
        ]

        VaporTransitionContainer {
            id: vaporFx
            anchors.fill: parent
            autoStart: false
            openDuration: root._openDur
            closeDuration: root._closeDur
            rippleOpenDuration: root._openDur
            rippleCloseDuration: root._closeDur
            startDelayMs: 0
            enableRipples: false
            glowCoreColor: root.theme.accentPrimary
            glowEdgeColor: root.theme.accentTertiary

            Item {
                id: glitchHost
                anchors.fill: parent
                layer.enabled: root._glitchProgress > 0.001 && root._glitchProgress < 0.999 && !vaporFx.transitionShaderActive
                layer.smooth: false
                layer.effect: ShaderEffect {
                    readonly property real progress: root._glitchProgress
                    readonly property real seed: root._glitchSeed
                    readonly property vector2d resolution: Qt.vector2d(Math.max(1, glitchHost.width), Math.max(1, glitchHost.height))
                    readonly property color accentColor: root.theme.accentPrimary
                    fragmentShader: Qt.resolvedUrl("../../../components/shaders/hud_glitch.frag.qsb")
                }
            }
        }
    }
}
