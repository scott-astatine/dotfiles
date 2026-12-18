pragma ComponentBehavior: Bound

import "."
import "../services"
import QtQuick
import Quickshell

/**
 * Stack container for popup notifications or notification center groups.
 * Disables StyledListView's generic add pop-in so NotificationGroup drives its own
 * dramatic Kinetic Signal-Lock + Scan Sweep entrance without clipping outer glow/brackets.
 */
StyledListView {
    id: root
    property bool popup: false

    spacing: 10
    clip: false
    popin: false
    animateAppearance: !root.popup
    animateMovement: true

    model: ScriptModel {
        values: root.popup ? Notifications.popupAppNameList : Notifications.appNameList
    }
    delegate: NotificationGroup {
        required property int index
        required property var modelData
        popup: root.popup
        width: ListView.view.width
        notificationGroup: popup
            ? Notifications.popupGroupsByAppName[modelData]
            : Notifications.groupsByAppName[modelData]
    }
}
