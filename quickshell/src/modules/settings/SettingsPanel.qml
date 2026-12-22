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
 * Stationary fullscreen transparent PanelWindow hosting a movable SettingsContent item:
 *   - True per-shape frosted glass blur via Hyprland `layer_rule` `ignore_alpha`
 *   - Zero-jitter, zero-feedback-loop dragging in fixed screen coordinates
 *   - Click-through outside Settings (`mask: Region { item: content }`), never closes on outside click
 *   - Escape closes Settings (or clears active filter text first)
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
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: root._dismissingState ? WlrKeyboardFocus.None : WlrKeyboardFocus.OnDemand
            color: "transparent"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            readonly property real screenW: width > 0 ? width : (screen?.width ?? 1920)
            readonly property real screenH: height > 0 ? height : (screen?.height ?? 1080)
            readonly property real panelW: Math.round(Math.min(screenW * 0.88, 1140))
            readonly property real panelH: Math.round(Math.min(screenH * 0.86, 760))

            property bool _posInitialized: false
            property real posX: Math.round((screenW - panelW) * 0.5)
            property real posY: Math.round((screenH - panelH) * 0.5)
            property real _dragStartGX: 0
            property real _dragStartGY: 0
            property real _dragStartPosX: 0
            property real _dragStartPosY: 0

            onWidthChanged: {
                if (!_posInitialized && width > 0 && height > 0) {
                    posX = Math.round((width - panelW) * 0.5);
                    posY = Math.round((height - panelH) * 0.5);
                    _posInitialized = true;
                }
            }

            function beginDrag(gx, gy) {
                _posInitialized = true;
                _dragStartGX = gx;
                _dragStartGY = gy;
                _dragStartPosX = posX;
                _dragStartPosY = posY;
            }

            function updateDrag(gx, gy) {
                const minX = -panelW + 180;
                const maxX = screenW - 180;
                const minY = 24;
                const maxY = screenH - 120;
                posX = Math.round(Math.max(minX, Math.min(maxX, _dragStartPosX + (gx - _dragStartGX))));
                posY = Math.round(Math.max(minY, Math.min(maxY, _dragStartPosY + (gy - _dragStartGY))));
            }

            // Clicks outside Settings pass straight through to underlying apps
            mask: Region {
                item: content
            }

            readonly property alias isDismissing: content.isDismissing
            function dismiss() { content.dismiss(); }
            function reopen() { content.reopen(); }
            function setTab(idx) { content.selectTab(idx); }

            SettingsContent {
                id: content
                x: panelWindow.posX
                y: panelWindow.posY
                width: panelWindow.panelW
                height: panelWindow.panelH

                onDragBegin: (gx, gy) => panelWindow.beginDrag(gx, gy)
                onDragUpdate: (gx, gy) => panelWindow.updateDrag(gx, gy)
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
