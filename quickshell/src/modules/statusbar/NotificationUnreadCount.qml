pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../components"
import "../../services"
import "../../core"

RowLayout {
    id: root
    property color iconColor: theme.accent
    BarTheme { id: theme }
    spacing: 3

    Item {
        implicitWidth: bellIcon.implicitWidth + 4
        implicitHeight: bellIcon.implicitHeight + 2
        Layout.alignment: Qt.AlignVCenter

        MaterialSymbol {
            id: bellIcon
            anchors.centerIn: parent
            text: Notifications.silent ? "notifications_paused" : "notifications"
            iconSize: theme.iconMain
            fill: 1
            color: Notifications.silent ? theme.textMuted : theme.accent

            SequentialAnimation on scale {
                running: Notifications.unread > 0 && !Notifications.silent && GlobalStates.barOpen && !GlobalStates.screenLocked
                loops: Animation.Infinite
                NumberAnimation { from: 1.0; to: 1.30; duration: 420; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1.30; to: 1.0; duration: 420; easing.type: Easing.InOutSine }
            }
        }

        Rectangle {
            visible: !Notifications.silent && Notifications.unread > 0
            anchors {
                top: parent.top
                right: parent.right
            }
            width: 7
            height: 7
            radius: 3.5
            color: theme.accent
            SequentialAnimation on opacity {
                running: !Notifications.silent && Notifications.unread > 0 && GlobalStates.barOpen && !GlobalStates.screenLocked
                loops: Animation.Infinite
                NumberAnimation { from: 1.0; to: 0.15; duration: 420; easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.15; to: 1.0; duration: 420; easing.type: Easing.InOutSine }
            }
        }
    }

    StyledText {
        text: String(Notifications.unread)
        font.family: theme.monoFont
        font.pixelSize: theme.fsSmall
        font.weight: Font.Bold
        color: theme.accent
        Layout.alignment: Qt.AlignVCenter
    }
}
