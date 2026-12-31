pragma ComponentBehavior: Bound

import "../../../../core"
import "../../../../services"
import ".."
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

/**
 * Standalone glossy Audio Output/Input & Stream Mixer HUD (`quickshell:audio`),
 * opening and closing with VaporTransitionContainer plasma/smoke dissolve matched
 * to Clipboard, Wi-Fi, and Bluetooth.
 * Toggleable globally via F11 (`quickshell ipc --any-display call audio toggle`)
 * or from the Right Sidebar Audio/Mic cards (leaving the sidebar open behind it).
 */
Scope {
    id: root

    property bool _panelActive: GlobalStates.audioPopupOpen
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

    function openAudio(isSink) {
        if (isSink !== undefined)
            GlobalStates.audioPopupIsSink = isSink;
        if (!GlobalStates.audioPopupOpen) {
            root._activeScreen = resolveFocusedScreen();
            root._dismissingState = false;
            root._panelActive = true;
            GlobalStates.audioPopupOpen = true;
        } else if (audioLoader.item && audioLoader.item.isDismissing) {
            audioLoader.item.reopen();
        }
    }

    function closeAudio() {
        const item = audioLoader.item;
        if (item && !item.isDismissing) {
            item.dismiss();
        } else {
            root._dismissingState = false;
            root._panelActive = false;
            GlobalStates.audioPopupOpen = false;
        }
    }

    function toggleAudio() {
        if (GlobalStates.audioPopupOpen && !root._dismissingState)
            closeAudio();
        else
            openAudio();
    }

    SidebarRightTheme {
        id: theme
    }

    Connections {
        target: GlobalStates

        function onAudioPopupOpenChanged() {
            const item = audioLoader.item;
            if (GlobalStates.audioPopupOpen) {
                if (!root._activeScreen)
                    root._activeScreen = root.resolveFocusedScreen();
                root._dismissingState = false;
                root._panelActive = true;
                if (item && item.isDismissing)
                    item.reopen();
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

        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked && GlobalStates.audioPopupOpen)
                root.closeAudio();
        }
    }

    Loader {
        id: audioLoader
        active: root._panelActive

        sourceComponent: PanelWindow {
            id: audioWindow

            screen: root._activeScreen
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell:audio"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root._dismissingState ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            color: "transparent"

            readonly property real screenW: screen?.width ?? 1920
            readonly property real screenH: screen?.height ?? 1080
            readonly property int vaporPad: 48 // 24 px margin per side for vapor wisps
            readonly property int maxPanelHeight: Math.round(Math.min(screenH - 64, 820))
            implicitWidth: Math.round(Math.min(screenW - 24, 560 + vaporPad))
            implicitHeight: Math.max(320, Math.min(maxPanelHeight, audioContent.desiredHeight)) + vaporPad

            Behavior on implicitHeight {
                NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
            }

            mask: Region {
                item: audioContent
            }

            readonly property alias isDismissing: audioContent.isDismissing
            function dismiss() { audioContent.dismiss(); }
            function reopen() { audioContent.reopen(); }

            function syncFocusGrab() {
                if (root._dismissingState)
                    GlobalFocusGrab.removeDismissable(audioWindow);
                else
                    GlobalFocusGrab.addDismissable(audioWindow);
            }

            Component.onCompleted: syncFocusGrab()
            Component.onDestruction: GlobalFocusGrab.removeDismissable(audioWindow)

            Connections {
                target: root
                function on_DismissingStateChanged() {
                    audioWindow.syncFocusGrab();
                }
            }

            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    if (!root._dismissingState)
                        audioContent.dismiss();
                }
            }

            AudioDevicePopup {
                id: audioContent
                anchors.fill: parent
                theme: theme
                standaloneMode: true
                isSink: GlobalStates.audioPopupIsSink
                onIsSinkChanged: {
                    if (GlobalStates.audioPopupIsSink !== isSink)
                        GlobalStates.audioPopupIsSink = isSink;
                }
                onOpenStarted: {
                    root._dismissingState = false;
                }
                onDismissStarted: {
                    root._dismissingState = true;
                }
                onClosed: {
                    root._dismissingState = false;
                    root._panelActive = false;
                    GlobalStates.audioPopupOpen = false;
                }
            }
        }
    }

    IpcHandler {
        target: "audio"

        function toggle(): void { root.toggleAudio(); }
        function open(): void { root.openAudio(); }
        function close(): void { root.closeAudio(); }
        function output(): void { root.openAudio(true); }
        function input(): void { root.openAudio(false); }
    }

    GlobalShortcut {
        name: "audioToggle"
        description: "Toggle standalone Audio Mixer HUD"
        onPressed: root.toggleAudio()
    }
}
