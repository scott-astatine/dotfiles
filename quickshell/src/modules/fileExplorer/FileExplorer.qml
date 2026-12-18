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

    property bool _explorerActive: GlobalStates.fileExplorerOpen
    property bool _dismissingState: false
    property bool _externalDragActive: false

    Loader {
        id: fileExplorerLoader
        active: root._explorerActive

        sourceComponent: PanelWindow {
            id: panelWindow

            screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? null
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell:fileExplorer"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: (root._dismissingState || root._externalDragActive) ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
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

            function syncFocusGrab() {
                if (root._dismissingState || root._externalDragActive) {
                    GlobalFocusGrab.removeDismissable(panelWindow);
                } else {
                    GlobalFocusGrab.addDismissable(panelWindow);
                }
            }

            readonly property alias isDismissing: content.isDismissing
            function dismiss() { content.dismiss(); }
            function reopen() { content.reopen(); }

            Component.onCompleted: syncFocusGrab()
            Component.onDestruction: GlobalFocusGrab.removeDismissable(panelWindow)

            Connections {
                target: root
                function on_DismissingStateChanged() {
                    panelWindow.syncFocusGrab();
                }
                function on_ExternalDragActiveChanged() {
                    panelWindow.syncFocusGrab();
                }
            }

            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    if (!root._dismissingState) {
                        content.dismiss();
                    }
                }
            }

            FileExplorerContent {
                id: content
                anchors.fill: parent
                onExternalDragActiveChanged: root._externalDragActive = content.externalDragActive
                onDismissStarted: {
                    root._externalDragActive = false;
                    root._dismissingState = true;
                }
                onClosed: {
                    root._externalDragActive = false;
                    root._dismissingState = false;
                    root._explorerActive = false;
                    if (GlobalStates.fileExplorerOpen) {
                        GlobalStates.fileExplorerOpen = false;
                    }
                }
            }
        }
    }

    Connections {
        target: GlobalStates
        function onFileExplorerOpenChanged() {
            const item = fileExplorerLoader.item;
            if (GlobalStates.fileExplorerOpen) {
                root._dismissingState = false;
                root._explorerActive = true;
                if (item && item.isDismissing) {
                    item.reopen();
                }
            } else {
                if (item) {
                    if (!item.isDismissing) {
                        root._dismissingState = true;
                        item.dismiss();
                    }
                } else {
                    root._dismissingState = false;
                    root._explorerActive = false;
                }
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
