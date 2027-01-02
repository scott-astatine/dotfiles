pragma ComponentBehavior: Bound

import "../../../../core"
import "../../../../core/functions"
import "../../../../components"
import "../../../../services"
import "../../../clipboard" as Clip
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Widgets

/**
 * Glossy frosted-glass Audio Output/Input Device & Active Streams Mixer.
 * Supports seamless keyboard navigation across both hardware devices and active
 * application streams (`j/k` or `Up/Down` crosses sections, `h/l` or `Left/Right`
 * adjusts volume, `m` mutes the focused device or stream, `Enter` sets default
 * device or toggles stream mute, `Tab`/`1`/`2` switches Output/Input).
 */
VaporTransitionContainer {
    id: root

    openDuration: Math.round((Config.options?.appearance?.animations?.panelOpenDuration ?? 680) * (Config.options?.appearance?.animations?.speedScale ?? 1.0))
    closeDuration: Math.round((Config.options?.appearance?.animations?.panelCloseDuration ?? 560) * (Config.options?.appearance?.animations?.speedScale ?? 1.0))
    startDelayMs: 30
    enableRipples: (Config.options?.appearance?.animations?.enabled ?? true) && (Config.options?.appearance?.animations?.panelRipplesEnabled ?? true)
    glowCoreColor: theme.accentPrimary
    glowEdgeColor: theme.accentSecondary

    required property var theme
    property bool isSink: true
    property bool standaloneMode: true

    property string focusedSection: "devices" // "devices" | "streams"
    property int focusedDeviceIdx: 0
    property int focusedStreamIdx: 0

    readonly property list<var> devices: isSink ? Audio.outputDevices : Audio.inputDevices
    readonly property list<var> appNodes: isSink ? Audio.outputAppNodes : Audio.inputAppNodes
    readonly property int defaultId: isSink
        ? (Pipewire.defaultAudioSink?.id ?? -1)
        : (Pipewire.defaultAudioSource?.id ?? -1)

    // Exact natural heights from row metrics (avoids ListView.contentHeight binding loops)
    readonly property int _chromeHeight: 204
    readonly property int devicesNaturalHeight: devices.length > 0
        ? (devices.length * 54 + (devices.length - 1) * 6)
        : 52
    readonly property int streamsNaturalHeight: appNodes.length > 0
        ? (appNodes.length * 48 + (appNodes.length - 1) * 6)
        : 56
    readonly property int desiredHeight: _chromeHeight + devicesNaturalHeight + streamsNaturalHeight

    // Restrained glossy smoked-glass palette matched to Clipboard HUD
    readonly property color accent: theme.accentPrimary
    readonly property color accentBright: ColorUtils.mix("#ffffff", theme.accentPrimary, 0.42)
    readonly property color _darkBase: ColorUtils.mix("#090b0f", Appearance.semantic.background, 0.48)
    readonly property color glassFill: ColorUtils.applyAlpha(
        ColorUtils.mix(_darkBase, Appearance.glass.panelBg, 0.56),
        Math.max(0.62, Math.min(0.76, Appearance.glassPanelOpacity + 0.16))
    )
    readonly property color cardFill: ColorUtils.applyAlpha(
        ColorUtils.mix("#0e1016", Appearance.semantic.surface, 0.48),
        Math.max(0.46, Math.min(0.62, Appearance.glassCardOpacity + 0.20))
    )
    readonly property color cardFocusFill: ColorUtils.applyAlpha(
        ColorUtils.mix(theme.accentPrimary, "#14161e", 0.24),
        Math.max(0.60, Math.min(0.76, Appearance.glassCardOpacity + 0.34))
    )
    readonly property color borderSoft: ColorUtils.applyAlpha(theme.accentPrimary, 0.30)
    readonly property color borderStrong: ColorUtils.applyAlpha(theme.accentPrimary, 0.78)
    readonly property color chipFill: ColorUtils.applyAlpha(
        ColorUtils.mix(_darkBase, Appearance.glass.cardBg, 0.48),
        Math.max(0.50, Math.min(0.68, Appearance.glassCardOpacity + 0.22))
    )

    PwObjectTracker {
        objects: root.devices
    }
    PwObjectTracker {
        objects: root.appNodes
    }

    function _focusDefaultDeviceOrStream() {
        if (root.devices.length > 0) {
            const defIdx = root.devices.findIndex(d => d?.id === root.defaultId);
            root.focusedSection = "devices";
            root.focusedDeviceIdx = defIdx >= 0 ? defIdx : 0;
            root.focusedStreamIdx = 0;
            deviceList.positionViewAtIndex(root.focusedDeviceIdx, ListView.Contain);
        } else if (root.appNodes.length > 0) {
            root.focusedSection = "streams";
            root.focusedDeviceIdx = 0;
            root.focusedStreamIdx = 0;
            streamList.positionViewAtIndex(0, ListView.Contain);
        } else {
            root.focusedSection = "devices";
            root.focusedDeviceIdx = 0;
            root.focusedStreamIdx = 0;
        }
    }

    function _clampFocus() {
        if (root.focusedSection === "streams") {
            if (root.appNodes.length === 0) {
                root.focusedSection = "devices";
                root.focusedDeviceIdx = Math.max(0, Math.min(root.devices.length - 1, root.focusedDeviceIdx));
            } else if (root.focusedStreamIdx >= root.appNodes.length) {
                root.focusedStreamIdx = root.appNodes.length - 1;
            }
        } else {
            if (root.devices.length === 0 && root.appNodes.length > 0) {
                root.focusedSection = "streams";
                root.focusedStreamIdx = 0;
            } else if (root.devices.length > 0 && root.focusedDeviceIdx >= root.devices.length) {
                root.focusedDeviceIdx = root.devices.length - 1;
            }
        }
    }

    function moveFocus(delta) {
        const dCount = root.devices.length;
        const sCount = root.appNodes.length;
        const total = dCount + sCount;
        if (total === 0) return;

        let flatIdx = root.focusedSection === "streams"
            ? (dCount + Math.max(0, Math.min(sCount - 1, root.focusedStreamIdx)))
            : Math.max(0, Math.min(Math.max(0, dCount - 1), root.focusedDeviceIdx));

        flatIdx = Math.max(0, Math.min(total - 1, flatIdx + delta));

        if (flatIdx < dCount) {
            root.focusedSection = "devices";
            root.focusedDeviceIdx = flatIdx;
            deviceList.positionViewAtIndex(flatIdx, ListView.Contain);
        } else {
            root.focusedSection = "streams";
            root.focusedStreamIdx = flatIdx - dCount;
            streamList.positionViewAtIndex(root.focusedStreamIdx, ListView.Contain);
        }
    }

    function focusedNode() {
        if (root.focusedSection === "streams") {
            if (root.appNodes.length === 0) return null;
            return root.appNodes[Math.max(0, Math.min(root.appNodes.length - 1, root.focusedStreamIdx))] ?? null;
        }
        if (root.devices.length === 0) return null;
        return root.devices[Math.max(0, Math.min(root.devices.length - 1, root.focusedDeviceIdx))] ?? null;
    }

    function adjustFocusedVolume(delta) {
        const node = focusedNode();
        if (!node?.audio) return;
        const next = Math.max(0, Math.min(1, node.audio.volume + delta));
        if (delta > 0 && node.audio.muted)
            node.audio.muted = false;
        node.audio.volume = next;
    }

    function toggleFocusedMute() {
        const node = focusedNode();
        if (!node?.audio) return;
        node.audio.muted = !node.audio.muted;
    }

    function activateFocused() {
        const node = focusedNode();
        if (!node) return;
        if (root.focusedSection === "devices") {
            if (root.isSink) Audio.setDefaultSink(node);
            else Audio.setDefaultSource(node);
        } else if (node.audio) {
            node.audio.muted = !node.audio.muted;
        }
    }

    function setMode(sinkMode) {
        if (root.isSink === sinkMode) return;
        root.isSink = sinkMode;
        Qt.callLater(() => root._focusDefaultDeviceOrStream());
    }

    onDevicesChanged: _clampFocus()
    onAppNodesChanged: _clampFocus()

    onOpenStarted: {
        Qt.callLater(() => {
            root._focusDefaultDeviceOrStream();
            panelKeyScope.forceActiveFocus();
        });
    }

    Item {
        id: panelKeyScope
        anchors {
            fill: root.standaloneMode ? parent : undefined
            margins: root.standaloneMode ? 24 : 0
        }
        anchors.centerIn: root.standaloneMode ? undefined : parent
        width: root.standaloneMode ? undefined : Math.min(parent.width - 48, 560)
        height: root.standaloneMode ? undefined : Math.min(parent.height - 64, 760)
        focus: true
        scale: 0.96 + 0.04 * root.settleProgress

        Keys.onPressed: (event) => {
            const shift = Boolean(event.modifiers & Qt.ShiftModifier);
            const step = shift ? 0.01 : 0.05;

            if (event.key === Qt.Key_Escape || event.key === Qt.Key_Q) {
                root.dismiss();
                event.accepted = true;
            } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                root.setMode(!root.isSink);
                event.accepted = true;
            } else if (event.key === Qt.Key_1) {
                root.setMode(true);
                event.accepted = true;
            } else if (event.key === Qt.Key_2) {
                root.setMode(false);
                event.accepted = true;
            } else if (event.key === Qt.Key_J || event.key === Qt.Key_Down) {
                root.moveFocus(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_K || event.key === Qt.Key_Up) {
                root.moveFocus(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_L || event.key === Qt.Key_Right || event.key === Qt.Key_Plus || event.key === Qt.Key_Equal) {
                root.adjustFocusedVolume(step);
                event.accepted = true;
            } else if (event.key === Qt.Key_H || event.key === Qt.Key_Left || event.key === Qt.Key_Minus) {
                root.adjustFocusedVolume(-step);
                event.accepted = true;
            } else if (event.key === Qt.Key_M) {
                root.toggleFocusedMute();
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                root.activateFocused();
                event.accepted = true;
            }
        }

        // Prevent scrim clicks from dismissing when clicking panel body
        MouseArea {
            anchors.fill: parent
            onClicked: {}
        }

        Clip.ChamferedFrame {
            anchors.fill: parent
            fillColor: root.glassFill
            borderColor: root.borderStrong
            innerGlowColor: ColorUtils.applyAlpha(root.accent, 0.14)
            borderWidth: 1.4
            chamfer: 14

            // Subtle top-edge glossy sheen strictly inside the chamfered frame
            Rectangle {
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                    topMargin: 2
                    leftMargin: 16
                    rightMargin: 16
                }
                height: Math.round(parent.height * 0.24)
                radius: 8
                opacity: 0.7
                gradient: Gradient {
                    GradientStop { position: 0.0; color: ColorUtils.applyAlpha("#ffffff", 0.075) }
                    GradientStop { position: 0.45; color: ColorUtils.applyAlpha("#ffffff", 0.018) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }

            ColumnLayout {
                id: mainCol
                anchors.fill: parent
                anchors.margins: 18
                spacing: 12

                readonly property real availableListHeight: Math.max(
                    112,
                    height - (root._chromeHeight - 36)
                )
                readonly property real deviceTargetHeight: {
                    const dNat = root.devicesNaturalHeight;
                    const sNat = root.streamsNaturalHeight;
                    const avail = availableListHeight;
                    if (dNat + sNat <= avail)
                        return dNat;
                    if (dNat <= avail * 0.58)
                        return dNat;
                    if (sNat <= avail * 0.42)
                        return Math.max(60, avail - sNat);
                    return Math.round(avail * 0.56);
                }

                // Header with left title, dead-center equal-width Output/Input pill, and right close button
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.isSink ? "media_output" : "mic"
                            iconSize: 20
                            color: root.accentBright
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.isSink ? "AUDIO OUTPUT" : "AUDIO INPUT"
                            font.family: root.theme.monoFont
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            color: root.theme.textPrimary
                        }
                    }

                    // Dead-center Mode Toggle Pill (exact 50/50 halves, never shifts on tab switch)
                    Rectangle {
                        anchors.centerIn: parent
                        width: 168
                        height: 28
                        radius: 6
                        color: root.chipFill
                        border.width: 1
                        border.color: root.borderSoft

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 3
                            spacing: 3

                            ModeTab {
                                theme: root.theme
                                accentColor: root.accent
                                label: "OUTPUT"
                                active: root.isSink
                                onClicked: root.setMode(true)
                            }
                            ModeTab {
                                theme: root.theme
                                accentColor: root.accent
                                label: "INPUT"
                                active: !root.isSink
                                onClicked: root.setMode(false)
                            }
                        }
                    }

                    // Close Button
                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 28
                        height: 28
                        radius: 6
                        color: closeMouse.containsMouse ? root.theme.dangerBg : root.chipFill
                        border.width: 1
                        border.color: closeMouse.containsMouse ? root.theme.dangerColor : root.borderSoft

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "close"
                            iconSize: 16
                            color: closeMouse.containsMouse ? root.theme.dangerColor : root.theme.textSecondary
                        }

                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.dismiss()
                        }
                    }
                }

                // Section Label: Hardware Devices
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        width: 3
                        height: 12
                        radius: 2
                        color: root.focusedSection === "devices" ? root.accentBright : ColorUtils.applyAlpha(root.theme.textMuted, 0.35)
                    }

                    Text {
                        text: root.isSink
                            ? `OUTPUT DEVICES // [${root.devices.length}]`
                            : `INPUT DEVICES // [${root.devices.length}]`
                        font.family: root.theme.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: root.focusedSection === "devices" ? root.accentBright : root.theme.textSecondary
                    }
                }

                // Selectable Hardware Devices List
                ListView {
                    id: deviceList
                    Layout.fillWidth: true
                    Layout.preferredHeight: mainCol.deviceTargetHeight
                    rightMargin: devScrollBar.visible ? 10 : 0
                    clip: true
                    spacing: 6
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.devices

                    property bool scrollBarVisible: false
                    Timer {
                        id: devScrollHold
                        interval: 900
                        repeat: false
                        onTriggered: deviceList.scrollBarVisible = false
                    }
                    function _bumpScroll() {
                        if (deviceList.contentHeight > deviceList.height + 1) {
                            deviceList.scrollBarVisible = true;
                            devScrollHold.restart();
                        }
                    }
                    onContentYChanged: _bumpScroll()
                    onMovingChanged: if (moving) _bumpScroll()

                    ScrollBar.vertical: ScrollBar {
                        id: devScrollBar
                        policy: ScrollBar.AlwaysOn
                        width: 5
                        active: deviceList.scrollBarVisible || hovered || pressed
                        visible: deviceList.contentHeight > deviceList.height + 1

                        background: Rectangle {
                            implicitWidth: 5
                            radius: 3
                            color: ColorUtils.applyAlpha("#ffffff", 0.06)
                            opacity: devScrollBar.active ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 200 } }
                        }
                        contentItem: Rectangle {
                            implicitWidth: 5
                            radius: 3
                            color: (devScrollBar.hovered || devScrollBar.pressed)
                                ? root.accentBright
                                : ColorUtils.applyAlpha(root.accentBright, 0.78)
                            opacity: devScrollBar.active ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 200 } }
                        }
                    }

                    delegate: Rectangle {
                        id: devRow
                        required property var modelData
                        required property int index

                        readonly property bool isDefault: modelData?.id === root.defaultId
                        readonly property bool isFocused: root.focusedSection === "devices" && index === root.focusedDeviceIdx
                        readonly property bool isMuted: modelData?.audio?.muted ?? false
                        readonly property int volPct: Math.round((modelData?.audio?.volume ?? 0) * 100)

                        width: deviceList.width - deviceList.rightMargin
                        height: 54
                        radius: 8
                        color: isFocused
                            ? root.cardFocusFill
                            : (isDefault ? ColorUtils.applyAlpha(root.accent, 0.14) : root.cardFill)
                        border.width: isFocused ? 1.5 : 1.0
                        border.color: isFocused
                            ? root.accentBright
                            : (isDefault ? ColorUtils.applyAlpha(root.accent, 0.60) : root.borderSoft)

                        Behavior on color { ColorAnimation { duration: 100 } }
                        Behavior on border.color { ColorAnimation { duration: 100 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 10

                            // Active radio dot / check
                            Rectangle {
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                radius: 9
                                color: devRow.isDefault ? root.accent : "transparent"
                                border.width: 1.5
                                border.color: devRow.isDefault ? root.accentBright : root.theme.textMuted

                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    visible: devRow.isDefault
                                    text: "check"
                                    iconSize: 12
                                    color: root.theme.accentForeground
                                }
                            }

                            // Device Name + Volume Bar
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Text {
                                        Layout.fillWidth: true
                                        text: Audio.friendlyDeviceName(devRow.modelData)
                                        font.family: root.theme.uiFont
                                        font.pixelSize: 13
                                        font.weight: (devRow.isDefault || devRow.isFocused) ? Font.Bold : Font.Medium
                                        color: (devRow.isDefault || devRow.isFocused) ? root.theme.textPrimary : root.theme.textSecondary
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        text: devRow.isMuted ? "MUTED" : `${devRow.volPct}%`
                                        font.family: root.theme.monoFont
                                        font.pixelSize: 11
                                        font.weight: devRow.isFocused ? Font.Bold : Font.Medium
                                        color: devRow.isMuted ? root.theme.dangerColor : root.accentBright
                                    }
                                }

                                // Interactive Volume Slider Track
                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 10

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 4
                                        radius: 2
                                        color: ColorUtils.applyAlpha("#ffffff", 0.14)
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        width: Math.max(0, Math.min(parent.width, parent.width * Math.min(1, devRow.volPct / 100)))
                                        height: 4
                                        radius: 2
                                        color: devRow.isMuted ? root.theme.textMuted : root.accentBright
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        function setVol(mx) {
                                            if (!devRow.modelData?.audio) return;
                                            root.focusedSection = "devices";
                                            root.focusedDeviceIdx = devRow.index;
                                            const r = Math.max(0, Math.min(1, mx / width));
                                            devRow.modelData.audio.muted = false;
                                            devRow.modelData.audio.volume = r;
                                        }
                                        onPressed: (mouse) => setVol(mouse.x)
                                        onPositionChanged: (mouse) => {
                                            if (pressed) setVol(mouse.x);
                                        }
                                    }
                                }
                            }

                            // Device Mute Button
                            Rectangle {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                radius: 6
                                color: devMuteMouse.containsMouse ? ColorUtils.applyAlpha(root.accent, 0.22) : root.chipFill
                                border.width: 1
                                border.color: devRow.isMuted ? root.theme.dangerColor : root.borderSoft

                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: devRow.isMuted
                                        ? (root.isSink ? "volume_off" : "mic_off")
                                        : (root.isSink ? "volume_up" : "mic")
                                    iconSize: 15
                                    color: devRow.isMuted ? root.theme.dangerColor : root.theme.textSecondary
                                }

                                MouseArea {
                                    id: devMuteMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.focusedSection = "devices";
                                        root.focusedDeviceIdx = devRow.index;
                                        if (devRow.modelData?.audio)
                                            devRow.modelData.audio.muted = !devRow.modelData.audio.muted;
                                    }
                                }
                            }
                        }

                        MouseArea {
                            id: devHover
                            anchors.fill: parent
                            z: -1
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: {
                                root.focusedSection = "devices";
                                root.focusedDeviceIdx = devRow.index;
                            }
                            onClicked: {
                                root.focusedSection = "devices";
                                root.focusedDeviceIdx = devRow.index;
                                if (root.isSink) Audio.setDefaultSink(devRow.modelData);
                                else Audio.setDefaultSource(devRow.modelData);
                            }
                        }
                    }
                }

                // Thin divider
                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: root.theme.dividerColor
                }

                // Section Label: Active Application Streams
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        width: 3
                        height: 12
                        radius: 2
                        color: root.focusedSection === "streams" ? root.accentBright : ColorUtils.applyAlpha(root.theme.textMuted, 0.35)
                    }

                    Text {
                        text: `ACTIVE STREAMS // [${root.appNodes.length}]`
                        font.family: root.theme.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: root.focusedSection === "streams" ? root.accentBright : root.theme.textSecondary
                    }
                }

                ListView {
                    id: streamList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    rightMargin: streamScrollBar.visible ? 10 : 0
                    clip: true
                    spacing: 6
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.appNodes

                    property bool scrollBarVisible: false
                    Timer {
                        id: streamScrollHold
                        interval: 900
                        repeat: false
                        onTriggered: streamList.scrollBarVisible = false
                    }
                    function _bumpScroll() {
                        if (streamList.contentHeight > streamList.height + 1) {
                            streamList.scrollBarVisible = true;
                            streamScrollHold.restart();
                        }
                    }
                    onContentYChanged: _bumpScroll()
                    onMovingChanged: if (moving) _bumpScroll()

                    ScrollBar.vertical: ScrollBar {
                        id: streamScrollBar
                        policy: ScrollBar.AlwaysOn
                        width: 5
                        active: streamList.scrollBarVisible || hovered || pressed
                        visible: streamList.contentHeight > streamList.height + 1

                        background: Rectangle {
                            implicitWidth: 5
                            radius: 3
                            color: ColorUtils.applyAlpha("#ffffff", 0.06)
                            opacity: streamScrollBar.active ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 200 } }
                        }
                        contentItem: Rectangle {
                            implicitWidth: 5
                            radius: 3
                            color: (streamScrollBar.hovered || streamScrollBar.pressed)
                                ? root.accentBright
                                : ColorUtils.applyAlpha(root.accentBright, 0.78)
                            opacity: streamScrollBar.active ? 1.0 : 0.0
                            Behavior on opacity { NumberAnimation { duration: 200 } }
                        }
                    }

                    delegate: Rectangle {
                        id: appRow
                        required property var modelData
                        required property int index

                        readonly property bool isFocused: root.focusedSection === "streams" && index === root.focusedStreamIdx
                        readonly property bool isMuted: modelData?.audio?.muted ?? false
                        readonly property int volPct: Math.round((modelData?.audio?.volume ?? 0) * 100)

                        width: streamList.width - streamList.rightMargin
                        height: 48
                        radius: 8
                        color: isFocused ? root.cardFocusFill : root.cardFill
                        border.width: isFocused ? 1.5 : 1.0
                        border.color: isFocused ? root.accentBright : root.borderSoft

                        Behavior on color { ColorAnimation { duration: 100 } }
                        Behavior on border.color { ColorAnimation { duration: 100 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 10

                            IconImage {
                                implicitSize: 22
                                asynchronous: true
                                source: {
                                    let ic = AppSearch.guessIcon(appRow.modelData?.properties?.["application.icon-name"] ?? "");
                                    if (AppSearch.iconExists(ic)) return Quickshell.iconPath(ic, "image-missing");
                                    ic = AppSearch.guessIcon(appRow.modelData?.properties?.["node.name"] ?? "");
                                    return Quickshell.iconPath(ic, "audio-card");
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 3

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        Layout.fillWidth: true
                                        text: Audio.appNodeDisplayName(appRow.modelData)
                                        font.family: root.theme.uiFont
                                        font.pixelSize: 12
                                        font.weight: appRow.isFocused ? Font.Bold : Font.Medium
                                        color: appRow.isFocused ? root.theme.textPrimary : root.theme.textSecondary
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        text: appRow.isMuted ? "MUTED" : `${appRow.volPct}%`
                                        font.family: root.theme.monoFont
                                        font.pixelSize: 11
                                        font.weight: appRow.isFocused ? Font.Bold : Font.Medium
                                        color: appRow.isMuted ? root.theme.dangerColor : (appRow.isFocused ? root.accentBright : root.theme.textSecondary)
                                    }
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 9

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 3.5
                                        radius: 2
                                        color: ColorUtils.applyAlpha("#ffffff", 0.14)
                                    }
                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        width: Math.max(0, Math.min(parent.width, parent.width * Math.min(1, appRow.volPct / 100)))
                                        height: 3.5
                                        radius: 2
                                        color: appRow.isMuted ? root.theme.textMuted : (appRow.isFocused ? root.accentBright : root.theme.accentSecondary)
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        function setAppVol(mx) {
                                            if (!appRow.modelData?.audio) return;
                                            root.focusedSection = "streams";
                                            root.focusedStreamIdx = appRow.index;
                                            const r = Math.max(0, Math.min(1, mx / width));
                                            appRow.modelData.audio.muted = false;
                                            appRow.modelData.audio.volume = r;
                                        }
                                        onPressed: (mouse) => setAppVol(mouse.x)
                                        onPositionChanged: (mouse) => {
                                            if (pressed) setAppVol(mouse.x);
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 26
                                Layout.preferredHeight: 26
                                radius: 6
                                color: appMuteMouse.containsMouse ? ColorUtils.applyAlpha(root.accent, 0.22) : root.chipFill
                                border.width: 1
                                border.color: appRow.isMuted ? root.theme.dangerColor : root.borderSoft

                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: appRow.isMuted ? "volume_off" : "volume_up"
                                    iconSize: 14
                                    color: appRow.isMuted ? root.theme.dangerColor : root.theme.textSecondary
                                }

                                MouseArea {
                                    id: appMuteMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.focusedSection = "streams";
                                        root.focusedStreamIdx = appRow.index;
                                        if (appRow.modelData?.audio)
                                            appRow.modelData.audio.muted = !appRow.modelData.audio.muted;
                                    }
                                }
                            }
                        }

                        MouseArea {
                            id: appHover
                            anchors.fill: parent
                            z: -1
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: {
                                root.focusedSection = "streams";
                                root.focusedStreamIdx = appRow.index;
                            }
                            onClicked: {
                                root.focusedSection = "streams";
                                root.focusedStreamIdx = appRow.index;
                                if (appRow.modelData?.audio)
                                    appRow.modelData.audio.muted = !appRow.modelData.audio.muted;
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: root.appNodes.length === 0
                        text: Translation.tr("NO ACTIVE AUDIO STREAMS")
                        font.family: root.theme.monoFont
                        font.pixelSize: 12
                        color: root.theme.textMuted
                    }
                }

                // Bottom Footer Row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: "Tab Mode · j/k Devices↔Streams · h/l ±Vol · m Mute · Enter Select"
                        font.family: root.theme.monoFont
                        font.pixelSize: 10
                        color: root.theme.textMuted
                    }

                    Rectangle {
                        Layout.preferredWidth: mixerTxt.implicitWidth + 18
                        Layout.preferredHeight: 28
                        radius: 6
                        color: mixerMouse.containsMouse ? ColorUtils.applyAlpha(root.accent, 0.24) : root.chipFill
                        border.width: 1
                        border.color: mixerMouse.containsMouse ? root.accentBright : root.borderSoft

                        Text {
                            id: mixerTxt
                            anchors.centerIn: parent
                            text: Translation.tr("MIXER APP")
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: root.theme.textSecondary
                        }

                        MouseArea {
                            id: mixerMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Quickshell.execDetached(["bash", "-c", `${Config.options.apps.volumeMixer}`]);
                                GlobalStates.audioPopupOpen = false;
                                GlobalStates.sidebarRightOpen = false;
                            }
                        }
                    }
                }
            }
        }
    }

    component ModeTab: Rectangle {
        id: mTab
        required property var theme
        required property color accentColor
        required property string label
        required property bool active
        signal clicked()

        Layout.preferredWidth: 0
        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: 4
        color: active ? accentColor : (mMouse.containsMouse ? ColorUtils.applyAlpha(accentColor, 0.16) : "transparent")

        Text {
            anchors.centerIn: parent
            text: mTab.label
            font.family: mTab.theme.monoFont
            font.pixelSize: 11
            font.weight: mTab.active ? Font.Bold : Font.Medium
            color: mTab.active ? mTab.theme.accentForeground : mTab.theme.textSecondary
        }

        MouseArea {
            id: mMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mTab.clicked()
        }
    }
}
