pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import "../../components"
import "../../services"
import "../fileExplorer"
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell.Io

/**
 * Lock Screen Authentication Card:
 *   - AUTHENTICATION header + live CAPS LOCK ON indicator + Shuffle Wallpaper button
 *   - Password entry box (PasswordChars) + inline Return submit button
 *   - ErrorShakeAnimation + destructive red border flash on failed password
 */
Item {
    id: root
    required property var theme
    required property var context
    property bool isGreeter: false
    property string greeterUser: ""
    property bool ctrlHeld: false
    property bool capsLockOn: false

    readonly property bool hasError: GlobalStates.screenUnlockFailed || root.context.showFailure
    property bool _errorFlash: false
    property real _sweatProgress: 0.0
    property real _shakeX: 0.0
    property real _shakeY: 0.0

    implicitWidth: Math.min(560, parent ? parent.width * 0.44 : 560)
    implicitHeight: 164

    function focusInput() {
        passwordBox.forceActiveFocus();
    }

    function refreshCapsLock() {
        capsQueryProc.running = false;
        capsQueryProc.running = true;
    }

    // Query Hyprland kernel keyboard state directly so Caps Lock is always accurate
    Process {
        id: capsQueryProc
        command: ["bash", "-c", "hyprctl devices -j | python3 -c \"import sys,json; d=json.load(sys.stdin); print('1' if any(k.get('capsLock') for k in d.get('keyboards',[])) else '0')\" 2>/dev/null || echo 0"]
        stdout: SplitParser {
            onRead: line => {
                const v = line.trim();
                if (v === "1" || v === "0") {
                    root.capsLockOn = (v === "1");
                }
            }
        }
    }

    Timer {
        id: capsRecheckTimer
        interval: 60
        repeat: false
        onTriggered: root.refreshCapsLock()
    }

    Timer {
        id: errorFlashTimer
        interval: 1150
        repeat: false
        onTriggered: root._errorFlash = false
    }

    NumberAnimation {
        id: sweatAnim
        target: root
        property: "_sweatProgress"
        from: 0.0
        to: 1.0
        duration: 1150
        easing.type: Easing.OutQuad
        onFinished: root._sweatProgress = 0.0
    }

    function triggerDenialEffect() {
        root._errorFlash = true;
        errorFlashTimer.restart();
        wrongPasswordShakeAnim.restart();
        sweatAnim.restart();
    }

    Connections {
        target: GlobalStates
        function onScreenUnlockFailedChanged() {
            if (GlobalStates.screenUnlockFailed) {
                root.triggerDenialEffect();
            } else {
                root._errorFlash = false;
            }
        }
        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked) {
                root._errorFlash = false;
                root._sweatProgress = 0.0;
                root._shakeX = 0.0;
                root._shakeY = 0.0;
                root.refreshCapsLock();
            }
        }
    }

    Connections {
        target: root.context
        function onFailed() {
            root.triggerDenialEffect();
        }
    }

    // Whole-card multi-beat nervous shudder animation
    ParallelAnimation {
        id: wrongPasswordShakeAnim
        SequentialAnimation {
            NumberAnimation { target: root; property: "_shakeX"; to: -22; duration: 42; easing.type: Easing.OutQuad }
            NumberAnimation { target: root; property: "_shakeX"; to: 22; duration: 48; easing.type: Easing.InOutQuad }
            NumberAnimation { target: root; property: "_shakeX"; to: -16; duration: 45; easing.type: Easing.InOutQuad }
            NumberAnimation { target: root; property: "_shakeX"; to: 15; duration: 45; easing.type: Easing.InOutQuad }
            NumberAnimation { target: root; property: "_shakeX"; to: -9; duration: 42; easing.type: Easing.InOutQuad }
            NumberAnimation { target: root; property: "_shakeX"; to: 7; duration: 42; easing.type: Easing.InOutQuad }
            NumberAnimation { target: root; property: "_shakeX"; to: 0; duration: 50; easing.type: Easing.OutCubic }
        }
        SequentialAnimation {
            NumberAnimation { target: root; property: "_shakeY"; to: -3; duration: 45 }
            NumberAnimation { target: root; property: "_shakeY"; to: 3; duration: 50 }
            NumberAnimation { target: root; property: "_shakeY"; to: -2; duration: 45 }
            NumberAnimation { target: root; property: "_shakeY"; to: 2; duration: 45 }
            NumberAnimation { target: root; property: "_shakeY"; to: 0; duration: 60 }
        }
    }

    // GPU-rendered nervous sweat splash extending beyond card boundaries on denial
    ShaderEffect {
        id: sweatOverlay
        z: 20
        visible: root._sweatProgress > 0.001 && root._sweatProgress < 0.999
        x: authFrame.x - 58 + root._shakeX * 0.35
        y: authFrame.y - 72 + root._shakeY * 0.35
        width: authFrame.width + 116
        height: authFrame.height + 96

        readonly property real progress: root._sweatProgress
        readonly property vector2d resolution: Qt.vector2d(Math.max(1, width), Math.max(1, height))
        readonly property vector4d cardBounds: Qt.vector4d(
            58 / Math.max(1, width),
            72 / Math.max(1, height),
            (58 + authFrame.width) / Math.max(1, width),
            (72 + authFrame.height) / Math.max(1, height)
        )
        readonly property color accentColor: root.theme.accentPrimary
        fragmentShader: Qt.resolvedUrl("../../components/shaders/sweat_splash.frag.qsb")
    }

    Component.onCompleted: root.refreshCapsLock()

    // Error border proxy theme so wrong password flashes red cleanly across ChamferedFrame
    QtObject {
        id: cardFrameTheme
        readonly property color frameBg: root.theme.frameBg
        readonly property color expandedFrameBg: root.theme.expandedFrameBg
        readonly property color borderCyan: root._errorFlash ? root.theme.dangerColor : root.theme.borderCyan
        readonly property color borderViolet: root._errorFlash ? root.theme.dangerColor : root.theme.borderViolet
        readonly property color borderMagenta: root._errorFlash ? root.theme.dangerColor : root.theme.borderMagenta
        readonly property color cornerGlow: root._errorFlash ? root.theme.dangerColor : root.theme.cornerGlow
    }

    ChamferedFrame {
        id: authFrame
        anchors.fill: parent
        theme: cardFrameTheme
        chamfer: 14
        borderWidth: root._errorFlash ? 2.2 : 1.5
        transform: Translate {
            x: root._shakeX
            y: root._shakeY
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 22
            anchors.rightMargin: 22
            anchors.topMargin: 16
            anchors.bottomMargin: 18
            spacing: 12

            // Header Row: Lock Icon + AUTHENTICATION + CAPS LOCK warning + Shuffle Wallpaper
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                MaterialSymbol {
                    text: root._errorFlash ? "lock_open" : "lock"
                    iconSize: 16
                    color: root._errorFlash ? root.theme.dangerColor : root.theme.accentPrimary
                }

                Text {
                    text: root.hasError ? "AUTHENTICATION // DENIED" : (root.isGreeter ? "LOGIN // GREETD" : "AUTHENTICATION")
                    font.family: root.theme.monoFont
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    font.letterSpacing: 1.0
                    color: root.hasError ? root.theme.dangerColor : root.theme.textSecondary
                }

                // Live Caps Lock Warning Pill
                Rectangle {
                    visible: root.capsLockOn
                    Layout.preferredWidth: capsRow.implicitWidth + 14
                    Layout.preferredHeight: 22
                    radius: 4
                    color: ColorUtils.applyAlpha(root.theme.warningColor, 0.18)
                    border.width: 1
                    border.color: root.theme.warningColor

                    Row {
                        id: capsRow
                        anchors.centerIn: parent
                        spacing: 4
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "keyboard_capslock"
                            iconSize: 13
                            color: root.theme.warningColor
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "CAPS LOCK"
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: root.theme.warningColor
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                // Shuffle Wallpaper Pill Button (hidden in read-only greeter mode)
                Rectangle {
                    visible: !root.isGreeter
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 26
                    radius: 6
                    color: shuffleMouse.containsMouse ? root.theme.hoverRowBg : root.theme.floatingBg
                    border.width: 1
                    border.color: shuffleMouse.containsMouse
                        ? root.theme.accentPrimary
                        : ColorUtils.applyAlpha(root.theme.accentPrimary, 0.35)

                    MaterialSymbol {
                        id: shuffleGlyph
                        anchors.centerIn: parent
                        text: "wallpaper"
                        iconSize: 15
                        color: shuffleMouse.containsMouse ? root.theme.accentPrimary : root.theme.textSecondary
                        property real spinAngle: 0
                        rotation: spinAngle
                        Behavior on rotation {
                            NumberAnimation { duration: 550; easing.type: Easing.OutBack }
                        }
                    }

                    MouseArea {
                        id: shuffleMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            shuffleGlyph.spinAngle += 360;
                            Wallpapers.shuffle();
                            root.focusInput();
                        }
                    }

                    StyledToolTip {
                        text: Translation.tr("Shuffle wallpaper")
                        visible: shuffleMouse.containsMouse
                    }
                }
            }

            // Password Input Row + Return Action Key (whole card shakes via authFrame)
            RowLayout {
                id: inputShakeRow
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                // Rounded Password Input Box
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48
                    radius: 8
                    color: root.theme.inputBg
                    border.width: (root._errorFlash || passwordBox.activeFocus) ? 1.5 : 1.0
                    border.color: root._errorFlash
                        ? root.theme.dangerColor
                        : (passwordBox.activeFocus
                            ? root.theme.accentPrimary
                            : ColorUtils.applyAlpha(root.theme.accentPrimary, 0.38))

                    Behavior on border.color { ColorAnimation { duration: 140 } }

                    TextInput {
                        id: passwordBox
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        focus: true

                        enabled: !root.context.unlockInProgress
                        echoMode: TextInput.Password
                        inputMethodHints: Qt.ImhNoAutoUppercase
                        passwordCharacter: "•"
                        font.family: root.theme.monoFont
                        font.pixelSize: 18
                        color: ColorUtils.transparentize(root.theme.textPrimary, materialShapeChars ? 1 : 0)
                        selectedTextColor: materialShapeChars ? "transparent" : root.theme.accentForeground
                        selectionColor: materialShapeChars ? "transparent" : root.theme.accentPrimary

                        readonly property bool materialShapeChars: Config.options.lock.materialShapeChars

                        onTextChanged: root.context.currentText = text
                        onAccepted: root.context.tryUnlock(root.ctrlHeld)

                        Connections {
                            target: root.context
                            function onCurrentTextChanged() {
                                if (passwordBox.text !== root.context.currentText) {
                                    passwordBox.text = root.context.currentText;
                                }
                            }
                        }

                        Keys.onPressed: event => {
                            root.context.resetClearTimer();
                            if (event.key === Qt.Key_CapsLock) {
                                capsRecheckTimer.restart();
                            }
                        }
                        Keys.onReleased: event => {
                            if (event.key === Qt.Key_CapsLock) {
                                capsRecheckTimer.restart();
                            }
                        }

                        // Subtle placeholder when empty
                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: root.hasError
                                ? Translation.tr("Incorrect password — try again")
                                : Translation.tr("Enter password...")
                            font.family: root.theme.monoFont
                            font.pixelSize: 13
                            color: root.hasError ? root.theme.dangerColor : root.theme.textMuted
                            visible: root.context.currentText.length === 0
                        }

                        Loader {
                            active: passwordBox.materialShapeChars
                            anchors.fill: parent
                            sourceComponent: PasswordChars {
                                length: root.context.currentText.length
                                selectionStart: passwordBox.selectionStart
                                selectionEnd: passwordBox.selectionEnd
                                cursorPosition: passwordBox.cursorPosition
                                color: root.theme.textPrimary
                            }
                        }
                    }
                }

                // Inline Return / Submit Keycap Button
                Rectangle {
                    Layout.preferredWidth: 48
                    Layout.preferredHeight: 48
                    radius: 8
                    opacity: root.context.unlockInProgress ? 0.5 : 1.0
                    color: submitMouse.containsMouse
                        ? ColorUtils.applyAlpha(root.theme.accentPrimary, 0.24)
                        : root.theme.floatingBg
                    border.width: 1
                    border.color: submitMouse.containsMouse
                        ? root.theme.accentPrimary
                        : ColorUtils.applyAlpha(root.theme.accentPrimary, 0.45)

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: root.ctrlHeld ? "coffee" : "keyboard_return"
                        iconSize: 20
                        color: root.theme.accentPrimary
                    }

                    MouseArea {
                        id: submitMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !root.context.unlockInProgress
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.context.tryUnlock(root.ctrlHeld)
                    }
                }
            }
        }
    }
}
