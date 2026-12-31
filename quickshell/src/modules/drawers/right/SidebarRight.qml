pragma ComponentBehavior: Bound

import "../../../core"
import "../../../services"
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

/**
 * Right Command Deck Drawer:
 * Keeps docked on the right edge, orchestrating per-block staggered 3D + smoky dissolve
 * open/close lifecycle cleanly across the 4 modular cards.
 */
Scope {
    id: root
    property int sidebarWidth: Appearance.sizes.sidebarWidth
    property bool _sidebarActive: false
    property bool _closing: false
    readonly property bool _panelVisible: _sidebarActive || _closing

    Timer {
        id: closeCleanupTimer
        interval: 540
        repeat: false
        onTriggered: {
            root._closing = false;
            root._sidebarActive = false;
        }
    }

    Connections {
        target: GlobalStates
        function onSidebarRightOpenChanged() {
            if (GlobalStates.sidebarRightOpen) {
                closeCleanupTimer.stop();
                root._closing = false;
                root._sidebarActive = true;
            } else if (root._sidebarActive) {
                root._closing = true;
                closeCleanupTimer.restart();
            }
        }
    }

    Loader {
        id: sidebarWindowLoader
        active: root._panelVisible

        sourceComponent: PanelWindow {
            id: sidebarRoot
            visible: true

            exclusiveZone: 0
            implicitWidth: Math.min(root.sidebarWidth, (screen?.width ?? 1920) - 24)
            implicitHeight: Math.min(content.desiredPanelHeight, (screen?.height ?? 1080) - 44)
            WlrLayershell.namespace: "quickshell:sidebarRight"
            WlrLayershell.keyboardFocus: (GlobalStates.sidebarRightOpen && !root._closing)
                ? WlrKeyboardFocus.OnDemand
                : WlrKeyboardFocus.None
            color: "transparent"

            anchors {
                top: true
                right: true
            }

            margins {
                top: 10
                right: 10
            }

            function syncFocusGrab() {
                if (!GlobalStates.sidebarRightOpen || root._closing) {
                    GlobalFocusGrab.removeDismissable(sidebarRoot);
                } else {
                    GlobalFocusGrab.addDismissable(sidebarRoot);
                }
            }

            Component.onCompleted: {
                syncFocusGrab();
                Qt.callLater(() => content.ensureFocus());
            }

            Component.onDestruction: {
                GlobalFocusGrab.removeDismissable(sidebarRoot);
            }

            Connections {
                target: root
                function on_ClosingChanged() {
                    sidebarRoot.syncFocusGrab();
                }
            }

            Connections {
                target: GlobalStates
                function onSidebarRightOpenChanged() {
                    sidebarRoot.syncFocusGrab();
                    if (GlobalStates.sidebarRightOpen) {
                        Qt.callLater(() => content.ensureFocus());
                    }
                }
            }

            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    if (!GlobalStates.sidebarRightOpen || root._closing)
                        return;
                    if (GlobalStates.audioPopupOpen) {
                        // Keep sidebar open when an outside click only dismisses the Audio HUD
                        Qt.callLater(() => sidebarRoot.syncFocusGrab());
                    } else {
                        GlobalStates.sidebarRightOpen = false;
                    }
                }
            }

            SidebarRightContent {
                id: content
                anchors.fill: parent
                sidebarWidth: sidebarRoot.width
                panelOpen: GlobalStates.sidebarRightOpen
                closing: root._closing
            }
        }
    }

    IpcHandler {
        target: "sidebarRight"

        function toggle(): void {
            GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
        }

        function disable(): void {
            GlobalStates.sidebarRightOpen = false;
        }

        function enable(): void {
            GlobalStates.sidebarRightOpen = true;
        }
    }

    GlobalShortcut {
        name: "sidebarRightToggle"
        description: "Toggles right sidebar on press"

        onPressed: {
            GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
        }
    }

    GlobalShortcut {
        name: "sidebarRightOpen"
        description: "Opens right sidebar on press"

        onPressed: {
            GlobalStates.sidebarRightOpen = true;
        }
    }

    GlobalShortcut {
        name: "sidebarRightClose"
        description: "Closes right sidebar on press"

        onPressed: {
            GlobalStates.sidebarRightOpen = false;
        }
    }
}
