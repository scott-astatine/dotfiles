pragma ComponentBehavior: Bound

import "../../core"
import "../../services"
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: root

    Loader {
        id: fileExplorerLoader
        active: GlobalStates.fileExplorerOpen

        sourceComponent: PanelWindow {
            id: panelWindow

            screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? null
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell:fileExplorer"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: "transparent"

            // Centered floating window (larger default + persistent Ctrl+=/- resizing)
            readonly property real screenW: screen?.width ?? 1920
            readonly property real screenH: screen?.height ?? 1080
            readonly property real scaleFactor: Math.max(0.65, Math.min(1.45, Config.options.fileExplorer?.sizeScale ?? 1.0))
            implicitWidth: Math.round(Math.min(screenW * 0.96, Math.max(820, Math.min(screenW * 0.88, 1380) * scaleFactor)))
            implicitHeight: Math.round(Math.min(screenH * 0.94, Math.max(520, Math.min(screenH * 0.84, 820) * scaleFactor)))

            mask: Region {
                item: content
            }

            Component.onCompleted: {
                GlobalFocusGrab.addDismissable(panelWindow);
            }
            Component.onDestruction: {
                GlobalFocusGrab.removeDismissable(panelWindow);
            }

            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    content.dismiss();
                }
            }

            FileExplorerContent {
                id: content
                anchors.fill: parent
                onClosed: GlobalStates.fileExplorerOpen = false
            }
        }
    }

    function toggle() {
        GlobalStates.fileExplorerOpen = !GlobalStates.fileExplorerOpen;
    }

    IpcHandler {
        target: "files"

        function toggle(): void {
            root.toggle();
        }

        function open(): void {
            GlobalStates.fileExplorerOpen = true;
        }

        function close(): void {
            GlobalStates.fileExplorerOpen = false;
        }
    }

    GlobalShortcut {
        name: "fileExplorerToggle"
        description: "Toggle Neovim file explorer widget"
        onPressed: {
            root.toggle();
        }
    }
}
