pragma ComponentBehavior: Bound

import "../../../../core"
import "../../../../core/functions"
import "../../../../components"
import "../../../../services"
import "../../../fileExplorer"
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Widgets

/**
 * Cyberpunk frosted-glass Input/Output Device & Volume Mixer popup.
 * Uses clean opacity/scale transition (no vapor dissolve).
 */
Item {
    id: root
    required property var theme
    property bool shown: false
    property bool isSink: true
    property int focusedDeviceIdx: 0

    signal dismiss()

    visible: shown || opacity > 0.01
    opacity: shown ? 1.0 : 0.0

    Behavior on opacity {
        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
    }

    readonly property list<var> devices: isSink ? Audio.outputDevices : Audio.inputDevices
    readonly property list<var> appNodes: isSink ? Audio.outputAppNodes : Audio.inputAppNodes
    readonly property int defaultId: isSink
        ? (Pipewire.defaultAudioSink?.id ?? -1)
        : (Pipewire.defaultAudioSource?.id ?? -1)

    PwObjectTracker {
        objects: root.devices
    }
    PwObjectTracker {
        objects: root.appNodes
    }

    onShownChanged: {
        if (shown) {
            const defIdx = devices.findIndex(d => d?.id === defaultId);
            focusedDeviceIdx = defIdx >= 0 ? defIdx : 0;
            panelKeyScope.forceActiveFocus();
        }
    }

    // Scrim backdrop
    Rectangle {
        anchors.fill: parent
        radius: 16
        color: ColorUtils.applyAlpha("#000000", 0.56)

        MouseArea {
            anchors.fill: parent
            onClicked: root.dismiss()
        }
    }

    Item {
        id: panelKeyScope
        anchors.centerIn: parent
        width: Math.min(parent.width - 36, 520)
        height: Math.min(parent.height - 48, 560)
        focus: root.shown
        scale: root.shown ? 1.0 : 0.96

        Behavior on scale {
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }

        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Escape || event.key === Qt.Key_Q) {
                root.dismiss();
                event.accepted = true;
            } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                root.isSink = !root.isSink;
                root.focusedDeviceIdx = 0;
                event.accepted = true;
            } else if (event.key === Qt.Key_J || event.key === Qt.Key_Down) {
                if (root.devices.length > 0)
                    root.focusedDeviceIdx = Math.min(root.devices.length - 1, root.focusedDeviceIdx + 1);
                event.accepted = true;
            } else if (event.key === Qt.Key_K || event.key === Qt.Key_Up) {
                if (root.devices.length > 0)
                    root.focusedDeviceIdx = Math.max(0, root.focusedDeviceIdx - 1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                const dev = root.devices[root.focusedDeviceIdx];
                if (dev) {
                    if (root.isSink) Audio.setDefaultSink(dev);
                    else Audio.setDefaultSource(dev);
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_M) {
                const dev = root.devices[root.focusedDeviceIdx];
                if (dev?.audio) dev.audio.muted = !dev.audio.muted;
                event.accepted = true;
            } else if (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal) {
                const dev = root.devices[root.focusedDeviceIdx];
                if (dev?.audio) dev.audio.volume = Math.min(1, dev.audio.volume + 0.05);
                event.accepted = true;
            } else if (event.key === Qt.Key_Minus) {
                const dev = root.devices[root.focusedDeviceIdx];
                if (dev?.audio) dev.audio.volume = Math.max(0, dev.audio.volume - 0.05);
                event.accepted = true;
            }
        }

        // Prevent scrim clicks from dismissing when clicking panel body
        MouseArea {
            anchors.fill: parent
            onClicked: {}
        }

        ChamferedFrame {
            anchors.fill: parent
            theme: root.theme
            expandedGlass: true
            chamfer: 14

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 12

                // Header + Output/Input Segmented Mode Pill
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    MaterialSymbol {
                        text: root.isSink ? "media_output" : "mic"
                        iconSize: 20
                        color: root.theme.accentPrimary
                    }

                    Text {
                        text: root.isSink ? "AUDIO OUTPUT" : "AUDIO INPUT"
                        font.family: root.theme.monoFont
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        color: root.theme.textPrimary
                    }

                    // Mode Toggle Pill
                    Rectangle {
                        Layout.preferredWidth: 158
                        Layout.preferredHeight: 28
                        radius: 6
                        color: root.theme.floatingBg
                        border.width: 1
                        border.color: root.theme.cardBorder

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 3
                            spacing: 3

                            ModeTab {
                                theme: root.theme
                                label: "OUTPUT"
                                active: root.isSink
                                onClicked: {
                                    root.isSink = true;
                                    root.focusedDeviceIdx = 0;
                                }
                            }
                            ModeTab {
                                theme: root.theme
                                label: "INPUT"
                                active: !root.isSink
                                onClicked: {
                                    root.isSink = false;
                                    root.focusedDeviceIdx = 0;
                                }
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Close Button
                    Rectangle {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        radius: 6
                        color: closeMouse.containsMouse ? root.theme.dangerBg : root.theme.cardBg
                        border.width: 1
                        border.color: closeMouse.containsMouse ? root.theme.dangerColor : root.theme.cardBorder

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
                Text {
                    text: root.isSink
                        ? `OUTPUT DEVICES // [${root.devices.length}]`
                        : `INPUT DEVICES // [${root.devices.length}]`
                    font.family: root.theme.monoFont
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: root.theme.accentPrimary
                }

                // Selectable Hardware Devices List
                ListView {
                    id: deviceList
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(220, Math.max(72, contentHeight))
                    clip: true
                    spacing: 6
                    model: root.devices

                    delegate: Rectangle {
                        id: devRow
                        required property var modelData
                        required property int index

                        readonly property bool isDefault: modelData?.id === root.defaultId
                        readonly property bool isFocused: index === root.focusedDeviceIdx
                        readonly property bool isMuted: modelData?.audio?.muted ?? false
                        readonly property int volPct: Math.round((modelData?.audio?.volume ?? 0) * 100)

                        width: deviceList.width
                        height: 52
                        radius: 8
                        color: isDefault
                            ? root.theme.pillBg
                            : (devHover.containsMouse ? root.theme.hoverRowBg : root.theme.cardBg)
                        border.width: 1
                        border.color: isDefault || isFocused
                            ? root.theme.accentPrimary
                            : root.theme.cardBorder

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
                                color: devRow.isDefault ? root.theme.accentPrimary : "transparent"
                                border.width: 1.5
                                border.color: devRow.isDefault ? root.theme.accentPrimary : root.theme.textMuted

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
                                spacing: 3

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Text {
                                        Layout.fillWidth: true
                                        text: Audio.friendlyDeviceName(devRow.modelData)
                                        font.family: root.theme.uiFont
                                        font.pixelSize: 13
                                        font.weight: devRow.isDefault ? Font.Bold : Font.Medium
                                        color: devRow.isDefault ? root.theme.textPrimary : root.theme.textSecondary
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        text: devRow.isMuted ? "MUTED" : `${devRow.volPct}%`
                                        font.family: root.theme.monoFont
                                        font.pixelSize: 11
                                        color: devRow.isMuted ? root.theme.dangerColor : root.theme.accentPrimary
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
                                        color: ColorUtils.applyAlpha(root.theme.textMuted, 0.25)
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        width: Math.max(0, Math.min(parent.width, parent.width * Math.min(1, devRow.volPct / 100)))
                                        height: 4
                                        radius: 2
                                        color: devRow.isMuted ? root.theme.textMuted : root.theme.accentPrimary
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        function setVol(mx) {
                                            if (!devRow.modelData?.audio) return;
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
                                color: devMuteMouse.containsMouse ? root.theme.hoverRowBg : root.theme.floatingBg
                                border.width: 1
                                border.color: devRow.isMuted ? root.theme.dangerColor : root.theme.cardBorder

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
                            onClicked: {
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

                // Active Application Streams
                Text {
                    text: `ACTIVE STREAMS // [${root.appNodes.length}]`
                    font.family: root.theme.monoFont
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: root.theme.accentPrimary
                }

                ListView {
                    id: streamList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 6
                    model: root.appNodes

                    delegate: Rectangle {
                        id: appRow
                        required property var modelData
                        readonly property bool isMuted: modelData?.audio?.muted ?? false
                        readonly property int volPct: Math.round((modelData?.audio?.volume ?? 0) * 100)

                        width: streamList.width
                        height: 46
                        radius: 8
                        color: root.theme.cardBg
                        border.width: 1
                        border.color: root.theme.cardBorder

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
                                spacing: 2

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        Layout.fillWidth: true
                                        text: Audio.appNodeDisplayName(appRow.modelData)
                                        font.family: root.theme.uiFont
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        color: root.theme.textPrimary
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        text: appRow.isMuted ? "MUTED" : `${appRow.volPct}%`
                                        font.family: root.theme.monoFont
                                        font.pixelSize: 11
                                        color: appRow.isMuted ? root.theme.dangerColor : root.theme.textSecondary
                                    }
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 8

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 3.5
                                        radius: 2
                                        color: ColorUtils.applyAlpha(root.theme.textMuted, 0.25)
                                    }
                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        width: Math.max(0, Math.min(parent.width, parent.width * Math.min(1, appRow.volPct / 100)))
                                        height: 3.5
                                        radius: 2
                                        color: appRow.isMuted ? root.theme.textMuted : root.theme.accentSecondary
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        function setAppVol(mx) {
                                            if (!appRow.modelData?.audio) return;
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
                                color: appMuteMouse.containsMouse ? root.theme.hoverRowBg : root.theme.floatingBg
                                border.width: 1
                                border.color: appRow.isMuted ? root.theme.dangerColor : root.theme.cardBorder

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
                                        if (appRow.modelData?.audio)
                                            appRow.modelData.audio.muted = !appRow.modelData.audio.muted;
                                    }
                                }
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
                        text: "Tab Switch  ·  j/k Nav  ·  Enter Select  ·  Esc Close"
                        font.family: root.theme.monoFont
                        font.pixelSize: 11
                        color: root.theme.textMuted
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        Layout.preferredWidth: mixerTxt.implicitWidth + 18
                        Layout.preferredHeight: 28
                        radius: 6
                        color: mixerMouse.containsMouse ? root.theme.hoverRowBg : root.theme.floatingBg
                        border.width: 1
                        border.color: root.theme.cardBorder

                        Text {
                            id: mixerTxt
                            anchors.centerIn: parent
                            text: Translation.tr("MIXER APP")
                            font.family: root.theme.monoFont
                            font.pixelSize: 11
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
        required property string label
        required property bool active
        signal clicked()

        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: 4
        color: active ? theme.accentPrimary : (mMouse.containsMouse ? theme.hoverRowBg : "transparent")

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
