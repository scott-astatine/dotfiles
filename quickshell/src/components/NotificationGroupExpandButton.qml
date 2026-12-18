pragma ComponentBehavior: Bound

import "../core"
import "../core/functions"
import QtQuick
import QtQuick.Layouts

/**
 * Compact HUD group expand pill (+N + chevron) for grouped app notifications.
 */
Rectangle {
    id: root

    required property int count
    required property bool expanded
    property real fontSize: 11
    property real iconSize: 15
    property color accentColor: Appearance.semantic.primary

    signal clicked()
    property var altAction: () => {}

    implicitHeight: 22
    implicitWidth: Math.max(contentRow.implicitWidth + 12, 24)
    Layout.alignment: Qt.AlignVCenter
    Layout.fillHeight: false
    radius: 5
    color: btnMouse.containsMouse
        ? ColorUtils.applyAlpha(root.accentColor, 0.22)
        : ColorUtils.applyAlpha(Appearance.semantic.surfaceSecondary, 0.72)
    border.width: 1
    border.color: btnMouse.containsMouse
        ? ColorUtils.applyAlpha(root.accentColor, 0.75)
        : ColorUtils.applyAlpha(root.accentColor, 0.30)

    RowLayout {
        id: contentRow
        anchors.centerIn: parent
        spacing: 2

        StyledText {
            visible: root.count > 1
            text: `×${root.count}`
            font.family: Appearance.font.family.monospace
            font.pixelSize: root.fontSize
            font.weight: Font.Bold
            color: root.accentColor
        }

        MaterialSymbol {
            text: "keyboard_arrow_down"
            iconSize: root.iconSize
            color: btnMouse.containsMouse ? Appearance.semantic.textPrimary : Appearance.semantic.textSecondary
            rotation: root.expanded ? 180 : 0
            Behavior on rotation { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
        }
    }

    MouseArea {
        id: btnMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton && typeof root.altAction === "function") {
                root.altAction();
            } else {
                root.clicked();
            }
        }
    }
}
