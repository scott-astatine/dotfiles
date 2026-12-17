import "../../core"
import "../../services"
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

Scope {
    id: root

    Loader {
        id: inspectorLoader
        active: GlobalStates.themeInspectorOpen

        sourceComponent: PanelWindow {
            id: panelWindow

            screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? null
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell:blur"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: "transparent"

            readonly property int targetWidth: Math.min(Math.max(820, Math.round((screen?.width ?? 1920) * 0.72)), 1260)
            readonly property int targetHeight: Math.min(Math.max(580, Math.round((screen?.height ?? 1080) * 0.80)), 860)

            implicitWidth: targetWidth
            implicitHeight: targetHeight

            anchors {
                top: false
                bottom: false
                left: false
                right: false
            }

            Component.onCompleted: {
                GlobalFocusGrab.addDismissable(panelWindow);
                content.openInit();
            }
            Component.onDestruction: {
                GlobalFocusGrab.removeDismissable(panelWindow);
            }

            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    GlobalStates.themeInspectorOpen = false;
                }
            }

            ThemeInspectorContent {
                id: content
                anchors.fill: parent
                onClosed: GlobalStates.themeInspectorOpen = false
            }
        }
    }
}
