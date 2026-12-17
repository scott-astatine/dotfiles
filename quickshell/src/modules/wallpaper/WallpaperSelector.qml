pragma ComponentBehavior: Bound

import "../../services"
import "../../core"
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: root

    property bool _selectorActive: GlobalStates.wallpaperSelectorOpen
    property bool _dismissingState: false

    Loader {
        id: wallpaperSelectorLoader
        active: root._selectorActive

        sourceComponent: PanelWindow {
            id: panelWindow

            screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? null
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell:wallpaperSelector"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root._dismissingState ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            color: "transparent"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            mask: Region {
                item: content
            }

            function syncFocusGrab() {
                if (root._dismissingState) {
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
            }

            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    if (!root._dismissingState) {
                        content.dismiss();
                    }
                }
            }

            WallpaperSelectorContent {
                id: content
                anchors.fill: parent
                onDismissStarted: root._dismissingState = true
                onClosed: {
                    root._dismissingState = false;
                    root._selectorActive = false;
                    if (GlobalStates.wallpaperSelectorOpen) {
                        GlobalStates.wallpaperSelectorOpen = false;
                    }
                }
            }
        }
    }

    Connections {
        target: GlobalStates
        function onWallpaperSelectorOpenChanged() {
            const item = wallpaperSelectorLoader.item;
            if (GlobalStates.wallpaperSelectorOpen) {
                root._dismissingState = false;
                root._selectorActive = true;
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
                    root._selectorActive = false;
                }
            }
        }
    }

    function toggleWallpaperSelector() {
        GlobalStates.wallpaperSelectorOpen = !GlobalStates.wallpaperSelectorOpen;
    }

    IpcHandler {
        target: "wallpaperSelector"

        function toggle(): void {
            root.toggleWallpaperSelector();
        }

        function open(): void {
            GlobalStates.wallpaperSelectorOpen = true;
        }

        function close(): void {
            GlobalStates.wallpaperSelectorOpen = false;
        }

        function random(): void {
            Wallpapers.randomFromCurrentFolder();
        }
    }

    GlobalShortcut {
        name: "wallpaperSelectorToggle"
        description: "Toggle wallpaper selector"
        onPressed: {
            root.toggleWallpaperSelector();
        }
    }

    GlobalShortcut {
        name: "wallpaperSelectorRandom"
        description: "Select random wallpaper in current folder"
        onPressed: {
            Wallpapers.randomFromCurrentFolder();
        }
    }
}
