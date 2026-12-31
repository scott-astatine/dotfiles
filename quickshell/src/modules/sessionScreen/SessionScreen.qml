import "../../core"
import "../../core/functions"
import "../../services"
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Scope {
    Connections {
        target: GlobalStates

        function onSessionOpenChanged() {
            if (!GlobalStates.sessionOpen)
                return;

            SessionWarnings.refresh();
            GlobalStates.sidebarRightOpen = true;
        }

        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked)
                GlobalStates.sessionOpen = false;
        }

        function onSidebarRightOpenChanged() {
            if (!GlobalStates.sidebarRightOpen)
                GlobalStates.sessionOpen = false;
        }
    }

    IpcHandler {
        target: "session"

        function toggle(): void {
            GlobalStates.sessionOpen = !GlobalStates.sessionOpen;
        }

        function close(): void {
            GlobalStates.sessionOpen = false;
        }

        function open(): void {
            GlobalStates.sessionOpen = true;
        }
    }

    GlobalShortcut {
        name: "sessionToggle"
        description: "Toggles session screen on press"
        onPressed: GlobalStates.sessionOpen = !GlobalStates.sessionOpen
    }

    GlobalShortcut {
        name: "sessionOpen"
        description: "Opens session screen on press"
        onPressed: GlobalStates.sessionOpen = true
    }

    GlobalShortcut {
        name: "sessionClose"
        description: "Closes session screen on press"
        onPressed: GlobalStates.sessionOpen = false
    }
}
