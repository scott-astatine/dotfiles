pragma ComponentBehavior: Bound

import "../../core"
import "../../services"
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * Standalone Clipboard HUD Window (`quickshell:clipboard`),
 * opening with smoky plasma vapor + sparks and frosted chamfered glass panes.
 */
Scope {
    id: root

    property bool _dismissingState: false
    property var _activeScreen: null

    function resolveFocusedScreen() {
        const mon = Hyprland.focusedMonitor;
        if (mon) {
            const match = Quickshell.screens.find(s => s.name === mon.name);
            if (match)
                return match;
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    function openClipboard() {
        if (!GlobalStates.clipboardOpen) {
            _activeScreen = resolveFocusedScreen();
            GlobalStates.clipboardOpen = true;
        } else if (clipLoader.item && clipLoader.item.isDismissing) {
            clipLoader.item.reopen();
        }
    }

    function closeClipboard() {
        if (clipLoader.item && !clipLoader.item.isDismissing) {
            clipLoader.item.dismiss();
        } else {
            GlobalStates.clipboardOpen = false;
        }
    }

    function toggleClipboard() {
        if (GlobalStates.clipboardOpen && clipLoader.item && !clipLoader.item.isDismissing) {
            closeClipboard();
        } else {
            openClipboard();
        }
    }

    Connections {
        target: GlobalStates

        function onClipboardOpenChanged() {
            if (GlobalStates.clipboardOpen) {
                root._dismissingState = false;
                if (!root._activeScreen)
                    root._activeScreen = root.resolveFocusedScreen();
            }
        }

        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked && GlobalStates.clipboardOpen)
                root.closeClipboard();
        }
    }

    Loader {
        id: clipLoader
        active: GlobalStates.clipboardOpen

        sourceComponent: PanelWindow {
            id: panelWindow

            screen: root._activeScreen
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell:clipboard"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root._dismissingState ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            color: "transparent"

            readonly property real screenW: screen?.width ?? 1920
            readonly property real screenH: screen?.height ?? 1080
            implicitWidth: Math.round(Math.min(screenW * 0.90, 1220))
            implicitHeight: Math.round(Math.min(screenH * 0.86, 760))

            mask: Region {
                item: content
            }

            readonly property alias isDismissing: content.isDismissing
            function dismiss() { content.dismiss(); }
            function reopen() { content.reopen(); }

            function syncFocusGrab() {
                if (root._dismissingState) {
                    GlobalFocusGrab.removeDismissable(panelWindow);
                } else {
                    GlobalFocusGrab.addDismissable(panelWindow);
                }
            }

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
                    if (!root._dismissingState)
                        content.dismiss();
                }
            }

            ClipboardContent {
                id: content
                anchors.fill: parent

                onOpenStarted: {
                    root._dismissingState = false;
                }
                onDismissStarted: {
                    root._dismissingState = true;
                }
                onClosed: {
                    root._dismissingState = false;
                    GlobalStates.clipboardOpen = false;
                }
            }
        }
    }

    IpcHandler {
        target: "clipboard"

        function toggle(): void {
            root.toggleClipboard();
        }
        function open(): void {
            root.openClipboard();
        }
        function close(): void {
            root.closeClipboard();
        }
    }

    GlobalShortcut {
        name: "clipboardToggle"
        description: "Toggle standalone Clipboard HUD"
        onPressed: root.toggleClipboard()
    }
}
