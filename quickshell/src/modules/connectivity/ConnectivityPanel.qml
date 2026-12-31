pragma ComponentBehavior: Bound

import "../../core"
import "../../services"
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * Manages two standalone Clipboard-style chamfered HUD windows:
 *   - `quickshell:wifi`      (Alt+Shift+O / `wifi toggle`)
 *   - `quickshell:bluetooth` (F8 / `bluetooth toggle`)
 */
Scope {
    id: root

    property bool _wifiActive: GlobalStates.wifiPopupOpen
    property bool _wifiDismissing: false
    property bool _btActive: GlobalStates.bluetoothPopupOpen
    property bool _btDismissing: false

    function openWifi() {
        if (GlobalStates.bluetoothPopupOpen)
            GlobalStates.bluetoothPopupOpen = false;
        GlobalStates.wifiPopupOpen = true;
    }

    function closeWifi() {
        GlobalStates.wifiPopupOpen = false;
    }

    function toggleWifi() {
        if (GlobalStates.wifiPopupOpen && !root._wifiDismissing)
            closeWifi();
        else
            openWifi();
    }

    function openBluetooth() {
        if (GlobalStates.wifiPopupOpen)
            GlobalStates.wifiPopupOpen = false;
        GlobalStates.bluetoothPopupOpen = true;
    }

    function closeBluetooth() {
        GlobalStates.bluetoothPopupOpen = false;
    }

    function toggleBluetooth() {
        if (GlobalStates.bluetoothPopupOpen && !root._btDismissing)
            closeBluetooth();
        else
            openBluetooth();
    }

    function closeAll() {
        GlobalStates.wifiPopupOpen = false;
        GlobalStates.bluetoothPopupOpen = false;
    }

    // Standalone Wi-Fi HUD Window
    Loader {
        id: wifiLoader
        active: root._wifiActive

        sourceComponent: PanelWindow {
            id: wifiWindow

            screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? null
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell:wifi"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root._wifiDismissing ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            color: "transparent"

            readonly property real screenW: screen?.width ?? 1920
            readonly property real screenH: screen?.height ?? 1080
            implicitWidth: Math.round(Math.min(screenW * 0.90, 1220))
            implicitHeight: Math.round(Math.min(screenH * 0.86, 760))

            mask: Region {
                item: wifiContent
            }

            readonly property alias isDismissing: wifiContent.isDismissing
            function dismiss() { wifiContent.dismiss(); }
            function reopen() { wifiContent.reopen(); }

            function syncFocusGrab() {
                if (root._wifiDismissing)
                    GlobalFocusGrab.removeDismissable(wifiWindow);
                else
                    GlobalFocusGrab.addDismissable(wifiWindow);
            }

            Component.onCompleted: syncFocusGrab()
            Component.onDestruction: GlobalFocusGrab.removeDismissable(wifiWindow)

            Connections {
                target: root
                function on_WifiDismissingChanged() {
                    wifiWindow.syncFocusGrab();
                }
            }

            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    if (!root._wifiDismissing)
                        wifiContent.dismiss();
                }
            }

            ConnectivityContent {
                id: wifiContent
                anchors.fill: parent
                activeTab: "wifi"
                standaloneMode: true
                onDismissStarted: root._wifiDismissing = true
                onClosed: {
                    root._wifiDismissing = false;
                    root._wifiActive = false;
                    GlobalStates.wifiPopupOpen = false;
                }
            }
        }
    }

    // Standalone Bluetooth HUD Window
    Loader {
        id: btLoader
        active: root._btActive

        sourceComponent: PanelWindow {
            id: btWindow

            screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? null
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell:bluetooth"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root._btDismissing ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            color: "transparent"

            readonly property real screenW: screen?.width ?? 1920
            readonly property real screenH: screen?.height ?? 1080
            implicitWidth: Math.round(Math.min(screenW * 0.90, 1220))
            implicitHeight: Math.round(Math.min(screenH * 0.86, 760))

            mask: Region {
                item: btContent
            }

            readonly property alias isDismissing: btContent.isDismissing
            function dismiss() { btContent.dismiss(); }
            function reopen() { btContent.reopen(); }

            function syncFocusGrab() {
                if (root._btDismissing)
                    GlobalFocusGrab.removeDismissable(btWindow);
                else
                    GlobalFocusGrab.addDismissable(btWindow);
            }

            Component.onCompleted: syncFocusGrab()
            Component.onDestruction: GlobalFocusGrab.removeDismissable(btWindow)

            Connections {
                target: root
                function on_BtDismissingChanged() {
                    btWindow.syncFocusGrab();
                }
            }

            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    if (!root._btDismissing)
                        btContent.dismiss();
                }
            }

            ConnectivityContent {
                id: btContent
                anchors.fill: parent
                activeTab: "bluetooth"
                standaloneMode: true
                onDismissStarted: root._btDismissing = true
                onClosed: {
                    root._btDismissing = false;
                    root._btActive = false;
                    GlobalStates.bluetoothPopupOpen = false;
                }
            }
        }
    }

    Connections {
        target: GlobalStates

        function onWifiPopupOpenChanged() {
            const item = wifiLoader.item;
            if (GlobalStates.wifiPopupOpen) {
                root._wifiDismissing = false;
                root._wifiActive = true;
                if (item && item.isDismissing)
                    item.reopen();
            } else {
                if (item) {
                    if (!item.isDismissing) {
                        root._wifiDismissing = true;
                        item.dismiss();
                    }
                } else {
                    root._wifiDismissing = false;
                    root._wifiActive = false;
                }
            }
        }

        function onBluetoothPopupOpenChanged() {
            const item = btLoader.item;
            if (GlobalStates.bluetoothPopupOpen) {
                root._btDismissing = false;
                root._btActive = true;
                if (item && item.isDismissing)
                    item.reopen();
            } else {
                if (item) {
                    if (!item.isDismissing) {
                        root._btDismissing = true;
                        item.dismiss();
                    }
                } else {
                    root._btDismissing = false;
                    root._btActive = false;
                }
            }
        }
    }

    IpcHandler {
        target: "wifi"
        function toggle(): void { root.toggleWifi(); }
        function open(): void { root.openWifi(); }
        function close(): void { root.closeWifi(); }
    }

    IpcHandler {
        target: "bluetooth"
        function toggle(): void { root.toggleBluetooth(); }
        function open(): void { root.openBluetooth(); }
        function close(): void { root.closeBluetooth(); }
    }

    IpcHandler {
        target: "connectivity"
        function toggle(): void { root.toggleBluetooth(); }
        function open(): void { root.openBluetooth(); }
        function close(): void { root.closeAll(); }
        function wifi(): void { root.openWifi(); }
        function bluetooth(): void { root.openBluetooth(); }
    }

    GlobalShortcut {
        name: "wifiToggle"
        description: "Toggle standalone Wi-Fi HUD"
        onPressed: root.toggleWifi()
    }

    GlobalShortcut {
        name: "bluetoothToggle"
        description: "Toggle standalone Bluetooth HUD"
        onPressed: root.toggleBluetooth()
    }
}
