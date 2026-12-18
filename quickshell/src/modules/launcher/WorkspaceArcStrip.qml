pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import "../../services"
import QtQuick
import QtQuick.Layouts
import Quickshell.Hyprland
import Quickshell.Wayland

/**
 * Curved upper Workspace Arc Strip (`WS 01 // 030° // ...`) with live ScreencopyView
 * thumbnails (reusing OverviewWindow), 3D canopy blade swing animation, and
 * automatic collapse while typing to keep Screencopy overhead zero during search.
 */
Item {
    id: root

    required property var screen
    required property var theme
    property bool enabled: false
    property bool typing: false
    property real bladeOpen: 1.0 // 0 -> swung up -55deg, 1 -> locked down 0deg
    property int lockTargetWorkspace: -1

    readonly property bool shouldShow: enabled && !typing
    readonly property HyprlandMonitor monitor: root.screen ? Hyprland.monitorFor(root.screen) : null
    readonly property int activeWorkspaceId: Math.max(1, Math.min(100, monitor?.activeWorkspace?.id ?? 1))
    readonly property var windows: HyprlandData.windowList
    readonly property var windowByAddress: HyprlandData.windowByAddress
    readonly property var monitorData: HyprlandData.monitors.find(m => m.id === root.monitor?.id)

    readonly property var workspaceIds: {
        const set = { 1: true, 2: true, 3: true, 4: true };
        const wsList = Hyprland.workspaces.values || [];
        for (let i = 0; i < wsList.length; i++) {
            const ws = wsList[i];
            if (ws && ws.id > 0 && ws.id <= 10) set[ws.id] = true;
        }
        return Object.keys(set).map(k => parseInt(k, 10)).sort((a, b) => a - b).slice(0, 7);
    }

    function flashWorkspaceLock(wsId) {
        lockTargetWorkspace = wsId;
        lockFlashTimer.restart();
    }

    function bearingFor(idx, total) {
        if (total <= 1) return "090°";
        const deg = Math.round(30 + (idx / (total - 1)) * 120);
        return String(deg).padStart(3, "0") + "°";
    }

    function labelForWorkspace(wsId) {
        const win = HyprlandData.biggestWindowForWorkspace(wsId);
        if (win?.class) {
            const c = String(win.class).toLowerCase();
            if (c.includes("kitty") || c.includes("terminal")) return "terminal";
            if (c.includes("zen") || c.includes("firefox") || c.includes("chrom")) return "web";
            if (c.includes("discord")) return "comms";
            return String(win.class).split(".").pop();
        }
        if (wsId <= 2) return "shell";
        if (wsId === 3) return "web";
        if (wsId === 4) return "comms";
        return "standby";
    }

    Timer {
        id: lockFlashTimer
        interval: 260
        onTriggered: root.lockTargetWorkspace = -1
    }

    clip: false
    implicitWidth: Math.min((screen?.width ?? 1920) * 0.84, 1280)
    implicitHeight: shouldShow ? 156 : 0
    opacity: shouldShow ? 1.0 : 0.0
    visible: shouldShow || opacity > 0.02

    Behavior on implicitHeight {
        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
    }
    Behavior on opacity {
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    Row {
        id: arcRow
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 8
        spacing: 12

        Repeater {
            model: root.shouldShow ? root.workspaceIds : []

            delegate: Item {
                id: blade
                required property int modelData
                required property int index

                readonly property int wsId: modelData
                readonly property int totalCount: root.workspaceIds.length
                readonly property real midIdx: (totalCount - 1) * 0.5
                readonly property real normOffset: totalCount > 1 ? (index - midIdx) / Math.max(1, midIdx) : 0
                readonly property bool isActive: wsId === root.activeWorkspaceId
                readonly property bool isLockedTarget: wsId === root.lockTargetWorkspace
                readonly property var biggestWin: HyprlandData.biggestWindowForWorkspace(wsId)
                readonly property real thumbW: isActive ? 168 : 148
                readonly property real thumbH: isActive ? 98 : 86
                readonly property real previewScale: thumbW / Math.max(1, (root.monitor?.width ?? 1920))

                width: thumbW
                height: thumbH + 40
                // Gentle canopy arc curve: center sits higher along 090deg crest, flanks curve down
                y: Math.pow(Math.abs(normOffset), 1.65) * 18

                transform: [
                    Rotation {
                        origin.x: blade.width * 0.5
                        origin.y: 0
                        axis { x: 1; y: 0; z: 0 }
                        angle: (1.0 - root.bladeOpen) * -55
                    },
                    Rotation {
                        origin.x: blade.width * 0.5
                        origin.y: blade.height * 0.5
                        axis { x: 0; y: 0; z: 1 }
                        angle: blade.normOffset * 2.2
                    }
                ]

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 4

                    // Bearing Header: WS 01 // 030° // label
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: `WS ${String(blade.wsId).padStart(2, "0")} // ${root.bearingFor(blade.index, blade.totalCount)} // ${root.labelForWorkspace(blade.wsId)}`
                        font.family: root.theme.monoFont
                        font.pixelSize: 10
                        font.weight: blade.isActive ? Font.Bold : Font.Medium
                        color: (blade.isActive || blade.isLockedTarget) ? root.theme.accentBright : root.theme.textSecondary
                    }

                    // Live Workspace Preview Blade
                    Rectangle {
                        id: previewBox
                        Layout.alignment: Qt.AlignHCenter
                        width: blade.thumbW
                        height: blade.thumbH
                        radius: 6
                        clip: true
                        color: root.theme.cardBg
                        border.width: (blade.isActive || blade.isLockedTarget || bladeMouse.containsMouse) ? 1.6 : 1.0
                        border.color: (blade.isLockedTarget || blade.isActive)
                            ? root.theme.accentBright
                            : (bladeMouse.containsMouse ? root.theme.borderStrong : root.theme.borderSoft)

                        // Live window previews clipped inside thumbnail
                        Repeater {
                            model: root.windows.filter(w => w.workspace?.id === blade.wsId)
                            delegate: OverviewWindow {
                                required property var modelData
                                toplevel: root.monitor ? (Array.from(ToplevelManager.toplevels).find(t => t.HyprlandToplevel?.address === modelData.address) ?? null) : null
                                windowData: modelData
                                monitorData: root.monitorData
                                widgetMonitor: root.monitor
                                widgetMonitorId: root.monitor?.id ?? 0
                                scale: blade.previewScale
                                topLeftRadius: 4
                                topRightRadius: 4
                                bottomLeftRadius: 4
                                bottomRightRadius: 4
                            }
                        }

                        // Standby indicator when workspace is empty
                        Text {
                            visible: blade.biggestWin === null
                            anchors.centerIn: parent
                            text: "STANDBY"
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                            color: ColorUtils.applyAlpha(root.theme.textMuted, 0.55)
                        }

                        // Target LOCK flash badge during payload launch
                        Rectangle {
                            visible: blade.isLockedTarget
                            anchors.centerIn: parent
                            width: lockTxt.implicitWidth + 14
                            height: 22
                            radius: 4
                            color: ColorUtils.applyAlpha(root.theme.accent, 0.25)
                            border.width: 1.5
                            border.color: root.theme.accentBright
                            Text {
                                id: lockTxt
                                anchors.centerIn: parent
                                text: "[ LOCK ]"
                                font.family: root.theme.monoFont
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                color: root.theme.accentBright
                            }
                        }

                        MouseArea {
                            id: bladeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Hyprland.dispatch(`workspace ${blade.wsId}`);
                                GlobalStates.overviewOpen = false;
                            }
                        }
                    }

                    // Active workspace bottom chip (`>_ kitty`)
                    Rectangle {
                        visible: blade.isActive && blade.biggestWin !== null
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: Math.min(blade.thumbW, activeAppLbl.implicitWidth + 14)
                        implicitHeight: 18
                        radius: 4
                        color: root.theme.chipBg
                        border.width: 1
                        border.color: root.theme.borderSoft
                        Text {
                            id: activeAppLbl
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, blade.thumbW - 14)
                            elide: Text.ElideRight
                            text: `>_ ${blade.biggestWin?.class || ""}`
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                            color: root.theme.accentBright
                        }
                    }
                }
            }
        }
    }
}
