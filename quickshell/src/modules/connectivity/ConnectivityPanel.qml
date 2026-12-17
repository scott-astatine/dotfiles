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

    property string _activeTab: "wifi"
    property bool _panelActive: GlobalStates.wifiPopupOpen || GlobalStates.bluetoothPopupOpen
    property bool _dismissingState: false

    function openWithTab(tabName) {
        root._activeTab = tabName;
        if (tabName === "wifi") {
            GlobalStates.bluetoothPopupOpen = false;
            GlobalStates.wifiPopupOpen = true;
        } else {
            GlobalStates.wifiPopupOpen = false;
            GlobalStates.bluetoothPopupOpen = true;
        }
    }

    function closeAll() {
        GlobalStates.wifiPopupOpen = false;
        GlobalStates.bluetoothPopupOpen = false;
    }

    Loader {
        id: connectivityLoader
        active: root._panelActive

        sourceComponent: PanelWindow {
            id: panelWindow

            screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? null
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell:connectivity"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root._dismissingState ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            color: "transparent"

            readonly property real screenW: screen?.width ?? 1920
            readonly property real screenH: screen?.height ?? 1080
            implicitWidth: Math.round(Math.min(screenW * 0.92, Math.max(880, screenW * 0.58)))
            implicitHeight: Math.round(Math.min(screenH * 0.88, Math.max(580, screenH * 0.56)))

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
            function setTab(tabName) { content.activeTab = tabName; }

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

            ConnectivityContent {
                id: content
                anchors.fill: parent
                activeTab: root._activeTab
                onActiveTabChanged: root._activeTab = activeTab
                onDismissStarted: root._dismissingState = true
                onClosed: {
                    root._dismissingState = false;
                    root._panelActive = false;
                    root.closeAll();
                }
            }
        }
    }

    Connections {
        target: GlobalStates
        function onWifiPopupOpenChanged() {
            const wantOpen = GlobalStates.wifiPopupOpen || GlobalStates.bluetoothPopupOpen;
            if (GlobalStates.wifiPopupOpen) {
                root._activeTab = "wifi";
                if (GlobalStates.bluetoothPopupOpen) GlobalStates.bluetoothPopupOpen = false;
            }
            const item = connectivityLoader.item;
            if (wantOpen) {
                root._dismissingState = false;
                root._panelActive = true;
                if (item) {
                    item.setTab(root._activeTab);
                    if (item.isDismissing) item.reopen();
                }
            } else {
                if (item) {
                    if (!item.isDismissing) {
                        root._dismissingState = true;
                        item.dismiss();
                    }
                } else {
                    root._dismissingState = false;
                    root._panelActive = false;
                }
            }
        }

        function onBluetoothPopupOpenChanged() {
            const wantOpen = GlobalStates.wifiPopupOpen || GlobalStates.bluetoothPopupOpen;
            if (GlobalStates.bluetoothPopupOpen) {
                root._activeTab = "bluetooth";
                if (GlobalStates.wifiPopupOpen) GlobalStates.wifiPopupOpen = false;
            }
            const item = connectivityLoader.item;
            if (wantOpen) {
                root._dismissingState = false;
                root._panelActive = true;
                if (item) {
                    item.setTab(root._activeTab);
                    if (item.isDismissing) item.reopen();
                }
            } else {
                if (item) {
                    if (!item.isDismissing) {
                        root._dismissingState = true;
                        item.dismiss();
                    }
                } else {
                    root._dismissingState = false;
                    root._panelActive = false;
                }
            }
        }
    }

    IpcHandler {
        target: "connectivity"

        function toggle(): void {
            if (root._panelActive && !root._dismissingState) {
                root.closeAll();
            } else {
                root.openWithTab(root._activeTab || "wifi");
            }
        }

        function open(): void {
            root.openWithTab(root._activeTab || "wifi");
        }

        function close(): void {
            root.closeAll();
        }

        function wifi(): void {
            root.openWithTab("wifi");
        }

        function bluetooth(): void {
            root.openWithTab("bluetooth");
        }
    }

    IpcHandler {
        target: "wifi"

        function toggle(): void {
            if (root._panelActive && !root._dismissingState && root._activeTab === "wifi") {
                root.closeAll();
            } else {
                root.openWithTab("wifi");
            }
        }

        function open(): void {
            root.openWithTab("wifi");
        }

        function close(): void {
            root.closeAll();
        }
    }

    IpcHandler {
        target: "bluetooth"

        function toggle(): void {
            if (root._panelActive && !root._dismissingState && root._activeTab === "bluetooth") {
                root.closeAll();
            } else {
                root.openWithTab("bluetooth");
            }
        }

        function open(): void {
            root.openWithTab("bluetooth");
        }

        function close(): void {
            root.closeAll();
        }
    }

    GlobalShortcut {
        name: "connectivityToggle"
        description: "Toggle Wi-Fi & Bluetooth control modal"
        onPressed: {
            if (root._panelActive && !root._dismissingState) {
                root.closeAll();
            } else {
                root.openWithTab(root._activeTab || "wifi");
            }
        }
    }
}
