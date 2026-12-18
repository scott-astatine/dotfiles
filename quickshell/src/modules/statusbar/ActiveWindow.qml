pragma ComponentBehavior: Bound

import "../../services"
import "../../components"
import "../../core"
import QtQuick
import QtQuick.Layouts
import Quickshell.Wayland
import Quickshell.Hyprland

Item {
    id: root
    property var screen: root.QsWindow?.window?.screen ?? null
    readonly property HyprlandMonitor monitor: root.screen ? Hyprland.monitorFor(root.screen) : null
    readonly property Toplevel activeWindow: ToplevelManager.activeToplevel
    readonly property bool focusingThisMonitor: Boolean(monitor && HyprlandData.activeWorkspace?.monitor == monitor.name)
    readonly property int wsId: monitor?.activeWorkspace?.id ?? 1
    readonly property var biggestWindow: HyprlandData.biggestWindowForWorkspace(wsId)
    readonly property bool hasWindow: Boolean((focusingThisMonitor && activeWindow?.activated && biggestWindow) || biggestWindow)

    BarTheme { id: theme }

    readonly property string appLabel: {
        if (!hasWindow) return "";
        const raw = (focusingThisMonitor && activeWindow?.activated && biggestWindow)
            ? (activeWindow?.appId || "")
            : (biggestWindow?.class || "");
        return String(raw).trim();
    }
    readonly property string titleLabel: {
        if (!hasWindow) return "";
        const raw = (focusingThisMonitor && activeWindow?.activated && biggestWindow)
            ? (activeWindow?.title || "")
            : (biggestWindow?.title || "");
        return String(raw).trim();
    }
    readonly property string fullLabel: {
        if (root.appLabel && root.titleLabel) return `${root.appLabel}: ${root.titleLabel}`;
        return root.titleLabel || root.appLabel;
    }

    onAppLabelChanged: {
        if (visible) pillBg.triggerSweep();
    }
    onWsIdChanged: {
        if (visible) pillBg.triggerSweep();
    }

    visible: hasWindow
    implicitWidth: hasWindow ? chipRect.implicitWidth : 0
    implicitHeight: theme.capsuleHeight

    Item {
        id: chipRect
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        implicitWidth: Math.min(360, rowLayout.implicitWidth + 32)
        width: implicitWidth
        height: theme.capsuleHeight

        HudPillCanvas {
            id: pillBg
            anchors.fill: parent
            chamfer: 5
            fillColor: theme.pillBg
            borderColor: theme.pillBorder
            showTicks: true
            sheenOpacity: 0.11
        }

        RowLayout {
            id: rowLayout
            anchors {
                fill: parent
                leftMargin: 9
                rightMargin: 24
            }
            spacing: 5

            // >_ prompt with gently breathing underscore cursor
            Row {
                spacing: 0
                Layout.alignment: Qt.AlignVCenter
                StyledText {
                    text: ">"
                    font.family: theme.monoFont
                    font.pixelSize: theme.fsSmall
                    font.weight: Font.Bold
                    color: theme.accent
                }
                StyledText {
                    id: cursorBar
                    text: "_"
                    font.family: theme.monoFont
                    font.pixelSize: theme.fsSmall
                    font.weight: Font.Bold
                    color: theme.accent
                    SequentialAnimation on opacity {
                        running: root.visible && GlobalStates.barOpen && !GlobalStates.screenLocked
                        loops: Animation.Infinite
                        NumberAnimation { from: 1.0; to: 0.18; duration: 600; easing.type: Easing.InOutSine }
                        NumberAnimation { from: 0.18; to: 1.0; duration: 600; easing.type: Easing.InOutSine }
                    }
                }
            }

            StyledText {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                elide: Text.ElideRight
                font.family: theme.monoFont
                font.pixelSize: theme.fsMain
                color: theme.textPrimary
                text: root.fullLabel
            }
        }
    }
}
