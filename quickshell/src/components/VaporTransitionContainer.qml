pragma ComponentBehavior: Bound

import "../core"
import QtQuick

/**
 * Reusable GPU plasma-vapor dissolve + optional dual-ring shockwave transition wrapper.
 * Zero shader overhead when settled (`layer.enabled` activates only during open/close).
 */
Item {
    id: root

    default property alias contentData: stageRoot.data

    property int openDuration: 760
    property int closeDuration: 680
    property int rippleOpenDuration: Math.round(openDuration * 1.06)
    property int rippleCloseDuration: Math.round(closeDuration * 0.96)
    property int settleOpenDuration: openDuration
    property int settleCloseDuration: Math.round(closeDuration * 0.92)
    property int startDelayMs: 40
    property bool autoStart: true
    property bool enableRipples: true

    property real rippleCenterY: height * 0.5
    property real rippleMaxWidth: Math.min(width * 0.94, Math.max(width * 0.72, height * 1.35))
    property real rippleAspect: 0.56
    property color glowCoreColor: Appearance.semantic.primary
    property color glowEdgeColor: Appearance.semantic.tertiary

    property real vaporProgress: 0.0
    property real settleProgress: 0.0
    property real rippleProgress: 0.0
    property bool isDismissing: false
    property bool _closingShaderMode: false
    readonly property bool transitionShaderActive: vaporProgress < 0.999

    signal openStarted()
    signal dismissStarted()
    signal closed()

    function openNow() {
        openStartTimer.stop();
        closeAnim.stop();
        root.isDismissing = false;
        root._closingShaderMode = false;
        root.openStarted();
        openAnim.restart();
    }

    function dismiss() {
        if (root.isDismissing) return;
        openStartTimer.stop();
        openAnim.stop();
        root.isDismissing = true;
        root._closingShaderMode = true;
        root.dismissStarted();
        closeAnim.restart();
    }

    function reopen() {
        if (!root.isDismissing) return;
        closeAnim.stop();
        openStartTimer.stop();
        root.isDismissing = false;
        root._closingShaderMode = false;
        root.openStarted();
        openAnim.restart();
    }

    Timer {
        id: openStartTimer
        interval: Math.max(0, root.startDelayMs)
        repeat: false
        onTriggered: {
            if (!root.isDismissing) {
                root.openNow();
            }
        }
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation {
            target: root
            property: "vaporProgress"
            from: 0.0
            to: 1.0
            duration: root.openDuration
            easing.type: Easing.InOutSine
        }
        NumberAnimation {
            target: root
            property: "settleProgress"
            from: 0.0
            to: 1.0
            duration: root.settleOpenDuration
            easing.type: Easing.OutBack
            easing.overshoot: 0.72
        }
        NumberAnimation {
            target: root
            property: "rippleProgress"
            from: 0.0
            to: 1.0
            duration: root.rippleOpenDuration
            easing.type: Easing.OutCubic
        }
    }

    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "vaporProgress"
                to: 0.0
                duration: root.closeDuration
                easing.type: Easing.InOutSine
            }
            NumberAnimation {
                target: root
                property: "settleProgress"
                to: 0.0
                duration: root.settleCloseDuration
                easing.type: Easing.InOutCubic
            }
            NumberAnimation {
                target: root
                property: "rippleProgress"
                from: 0.0
                to: 1.0
                duration: root.rippleCloseDuration
                easing.type: Easing.OutCubic
            }
        }
        ScriptAction {
            script: {
                root.isDismissing = false;
                root.closed();
            }
        }
    }

    Component.onCompleted: {
        if (root.autoStart) {
            root.vaporProgress = 0.0;
            root.settleProgress = 0.0;
            root.rippleProgress = 0.0;
            openStartTimer.start();
        }
    }

    Component.onDestruction: {
        openStartTimer.stop();
    }

    Item {
        id: stageRoot
        anchors.fill: parent
        layer.enabled: root.transitionShaderActive
        layer.smooth: true
        layer.effect: ShaderEffect {
            readonly property real progress: root.vaporProgress
            readonly property real closing: root._closingShaderMode ? 1.0 : 0.0
            readonly property vector2d resolution: Qt.vector2d(Math.max(1, root.width), Math.max(1, root.height))
            readonly property color glowCore: root.glowCoreColor
            readonly property color glowEdge: root.glowEdgeColor
            fragmentShader: Qt.resolvedUrl("shaders/vapor_dissolve.frag.qsb")
        }

        // Primary Expanding Neon Shockwave Ring
        Rectangle {
            visible: root.enableRipples && root.rippleProgress > 0.005 && root.rippleProgress < 0.995
            x: (stageRoot.width - width) * 0.5
            y: root.rippleCenterY - height * 0.5
            z: 50
            width: 90 + root.rippleProgress * Math.max(120, root.rippleMaxWidth - 90)
            height: width * root.rippleAspect
            radius: width * 0.5
            color: "transparent"
            border.width: Math.max(1, 3.2 * (1.0 - root.rippleProgress))
            border.color: root.glowCoreColor
            opacity: (1.0 - root.rippleProgress) * 0.72
        }

        // Trailing Secondary Neon Shockwave Ring
        Rectangle {
            visible: root.enableRipples && root.rippleProgress > 0.08 && root.rippleProgress < 0.995
            x: (stageRoot.width - width) * 0.5
            y: root.rippleCenterY - height * 0.5
            z: 50
            width: 60 + root.rippleProgress * Math.max(90, root.rippleMaxWidth * 0.76 - 60)
            height: width * root.rippleAspect
            radius: width * 0.5
            color: "transparent"
            border.width: Math.max(1, 2.4 * (1.0 - root.rippleProgress))
            border.color: root.glowEdgeColor
            opacity: (1.0 - root.rippleProgress) * 0.56
        }
    }
}
