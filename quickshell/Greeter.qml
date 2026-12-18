//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

pragma ComponentBehavior: Bound

import "src/core"
import "src/core/panels/lock"
import "src/modules/lockscreen"
import "src/services"
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

/**
 * Standalone Greetd graphical login host.
 * Reuses LockSurface + LockAuthCard + LockHudOverlay directly via GreetdContext
 * so the boot login screen matches the desktop lockscreen HUD identically.
 */
ShellRoot {
    id: root

    Component.onCompleted: {
        PaletteManager.reapplyTheme();
    }

    GreetdContext {
        id: greetdContext
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: greeterWindow
            required property var modelData

            screen: modelData
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            WlrLayershell.namespace: "quickshell:greeter"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: {
                const focused = Hyprland.focusedMonitor?.name ?? "";
                if (focused && modelData?.name === focused) return WlrKeyboardFocus.Exclusive;
                return modelData === Quickshell.screens[0] ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand;
            }

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            LockSurface {
                anchors.fill: parent
                context: greetdContext
                isGreeter: true
                greeterUser: greetdContext.targetUser
            }
        }
    }
}
