pragma ComponentBehavior: Bound

import "../../services"
import "../../components"
import "../../core"
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * Top-right overlay notification host with clean breathing gap below the top bar
 * and away from screen edges so chamfered HUD frames, glow rims, and corner brackets render intact.
 */
Scope {
    id: notificationPopup

    PanelWindow {
        id: root
        visible: (Notifications.popupList.length > 0) && !GlobalStates.screenLocked
        screen: Quickshell.screens.find(s =>
            Config.options.notifications?.monitor?.enable
                ? s.name === Config.options.notifications?.monitor?.name
                : s.name === Hyprland.focusedMonitor?.name
        ) ?? null

        WlrLayershell.namespace: "quickshell:notificationPopup"
        WlrLayershell.layer: WlrLayer.Overlay
        exclusiveZone: 0

        anchors {
            top: true
            right: true
            bottom: true
        }

        mask: Region {
            item: listview.contentItem
        }

        color: "transparent"
        implicitWidth: Math.max(Appearance.sizes.notificationPopupWidth, 438) + 28

        NotificationListView {
            id: listview
            anchors {
                top: parent.top
                bottom: parent.bottom
                right: parent.right
                topMargin: 14
                rightMargin: 14
            }
            width: Math.max(Appearance.sizes.notificationPopupWidth, 438)
            popup: true
        }
    }
}
