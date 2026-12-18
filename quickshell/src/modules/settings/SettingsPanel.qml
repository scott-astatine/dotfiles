pragma ComponentBehavior: Bound

import "../../core"
import "../../services"
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * In-Shell Cockpit Control Deck (`quickshell:settings`).
 * Replaces the standalone ApplicationWindow with an instant Vapor-animated frosted HUD.
 */
Scope {
    id: root

    property bool _dismissingState: false
    property var _activeScreen: null
    property string _queuedTool: ""

    function resolveFocusedScreen() {
        const mon = Hyprland.focusedMonitor;
        if (mon) {
            const match = Quickshell.screens.find(s => s.name === mon.name);
            if (match)
                return match;
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    function openSettings(tabIndex) {
        if (!GlobalStates.settingsOpen) {
            _activeScreen = resolveFocusedScreen();
            GlobalStates.settingsOpen = true;
        } else if (settingsLoader.item && settingsLoader.item.isDismissing) {
            settingsLoader.item.reopen();
        }
        if (tabIndex !== undefined && tabIndex >= 0 && settingsLoader.item) {
            settingsLoader.item.setTab(tabIndex);
        }
    }

    function closeSettings() {
        if (settingsLoader.item && !settingsLoader.item.isDismissing) {
            settingsLoader.item.dismiss();
        } else {
            GlobalStates.settingsOpen = false;
        }
    }

    function toggleSettings() {
        if (GlobalStates.settingsOpen && settingsLoader.item && !settingsLoader.item.isDismissing) {
            closeSettings();
        } else {
            openSettings(-1);
        }
    }

    Connections {
        target: GlobalStates

        function onSettingsOpenChanged() {
            if (GlobalStates.settingsOpen) {
                root._dismissingState = false;
                if (!root._activeScreen)
                    root._activeScreen = root.resolveFocusedScreen();
            }
        }

        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked && GlobalStates.settingsOpen)
                root.closeSettings();
        }
    }

    Loader {
        id: settingsLoader
        active: GlobalStates.settingsOpen

        sourceComponent: PanelWindow {
            id: panelWindow

            screen: root._activeScreen
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell:settings"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root._dismissingState ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            color: "transparent"

            readonly property real screenW: screen?.width ?? 1920
            readonly property real screenH: screen?.height ?? 1080
            implicitWidth: Math.round(Math.min(screenW * 0.88, 1140))
            implicitHeight: Math.round(Math.min(screenH * 0.86, 760))

            mask: Region {
                item: content
            }

            readonly property alias isDismissing: content.isDismissing
            function dismiss() { content.dismiss(); }
            function reopen() { content.reopen(); }
            function setTab(idx) { content.selectTab(idx); }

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

            SettingsContent {
                id: content
                anchors.fill: parent

                onLaunchToolRequested: tool => root._queuedTool = tool
                onOpenStarted: root._dismissingState = false
                onDismissStarted: root._dismissingState = true
                onClosed: {
                    root._dismissingState = false;
                    GlobalStates.settingsOpen = false;
                    if (root._queuedTool === "wallpaper") {
                        root._queuedTool = "";
                        GlobalStates.wallpaperSelectorOpen = true;
                    } else if (root._queuedTool === "theme") {
                        root._queuedTool = "";
                        GlobalStates.themeInspectorOpen = true;
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "settings"

        function toggle(): void {
            root.toggleSettings();
        }
        function open(): void {
            root.openSettings(-1);
        }
        function openTab(idx: int): void {
            root.openSettings(idx);
        }
        function close(): void {
            root.closeSettings();
        }
    }

    GlobalShortcut {
        name: "settingsToggle"
        description: "Toggle Cockpit Control Deck Settings"
        onPressed: root.toggleSettings()
    }
}
