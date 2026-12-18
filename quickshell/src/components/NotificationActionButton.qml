pragma ComponentBehavior: Bound

import "../core"
import "../core/functions"
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Notifications

/**
 * Compact chamfer-styled HUD action button for notification quick actions.
 */
Rectangle {
    id: button

    property string buttonText: ""
    property string iconName: ""
    property var urgency: NotificationUrgency.Normal
    property bool danger: false

    signal clicked()

    readonly property bool isCritical: urgency === NotificationUrgency.Critical
        || String(urgency ?? "") === NotificationUrgency.Critical.toString()
        || String(urgency ?? "").toLowerCase() === "critical"
    readonly property color accentCol: (danger || isCritical) ? Appearance.semantic.destructive : Appearance.semantic.primary

    implicitHeight: 28
    implicitWidth: Math.max(btnRow.implicitWidth + 18, 32)
    radius: 6
    color: btnMouse.containsMouse
        ? ColorUtils.applyAlpha(accentCol, 0.22)
        : ColorUtils.applyAlpha(Appearance.semantic.surfaceSecondary, 0.78)
    border.width: 1
    border.color: btnMouse.containsMouse
        ? ColorUtils.applyAlpha(accentCol, 0.85)
        : ColorUtils.applyAlpha(accentCol, 0.32)
    scale: btnMouse.pressed ? 0.96 : 1.0

    Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }
    Behavior on border.color { ColorAnimation { duration: 120 } }
    Behavior on color { ColorAnimation { duration: 120 } }

    RowLayout {
        id: btnRow
        anchors.centerIn: parent
        spacing: 5

        MaterialSymbol {
            visible: button.iconName !== ""
            text: button.iconName
            iconSize: 15
            color: btnMouse.containsMouse ? button.accentCol : Appearance.semantic.textPrimary
        }

        StyledText {
            visible: button.buttonText !== ""
            text: button.buttonText
            font.family: Appearance.font.family.monospace
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: btnMouse.containsMouse ? Appearance.semantic.textPrimary : Appearance.semantic.textSecondary
        }
    }

    MouseArea {
        id: btnMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: button.clicked()
    }
}
