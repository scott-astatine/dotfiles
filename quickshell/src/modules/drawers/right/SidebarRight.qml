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
 * Keeps docked on the right edge with a tailored right-edge slide + frosted fade transition.
 */
Scope {
    id: root
    property int sidebarWidth: Appearance.sizes.sidebarWidth
    property bool _sidebarActive: false
    property bool _closing: false
    readonly property bool _panelVisible: _sidebarActive || _closing

    Timer {
        id: closeCleanupTimer
        interval: 220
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
            property bool _revealed: false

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
                _revealed = true;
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
                        sidebarRoot._revealed = true;
                        Qt.callLater(() => content.ensureFocus());
                    }
                }
            }

            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    if (GlobalStates.sidebarRightOpen && !root._closing) {
                        GlobalStates.sidebarRightOpen = false;
                    }
                }
            }

            Item {
                id: animWrapper
                anchors.fill: parent
                readonly property bool isShowing: GlobalStates.sidebarRightOpen && !root._closing && sidebarRoot._revealed

                // Tailored right-edge slide + frosted fade transition
                transform: Translate {
                    x: animWrapper.isShowing ? 0 : 54
                    Behavior on x {
                        NumberAnimation {
                            duration: animWrapper.isShowing ? 280 : 200
                            easing.type: animWrapper.isShowing ? Easing.OutCubic : Easing.InCubic
                        }
                    }
                }

                opacity: animWrapper.isShowing ? 1.0 : 0.0
                Behavior on opacity {
                    NumberAnimation {
                        duration: animWrapper.isShowing ? 230 : 180
                        easing.type: Easing.OutCubic
                    }
                }

                SidebarRightContent {
                    id: content
                    anchors.fill: parent
                    sidebarWidth: sidebarRoot.width
                    panelOpen: animWrapper.isShowing
                }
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
