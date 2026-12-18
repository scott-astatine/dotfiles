pragma ComponentBehavior: Bound

import "../../core"
import "../../components"
import "../../services"
import QtQuick
import QtQuick.Layouts

MouseArea {
    id: root
    property bool showDate: Config.options.bar.verbose
    property bool embedded: false

    BarTheme { id: theme }

    readonly property var koDays: ["일", "월", "화", "수", "목", "금", "토"]
    readonly property string timeStr: {
        const d = DateTime.clock.date;
        const hh = String(d.getHours()).padStart(2, "0");
        const mm = String(d.getMinutes()).padStart(2, "0");
        const ss = String(d.getSeconds()).padStart(2, "0");
        return `${hh}:${mm}:${ss}`;
    }
    readonly property string dateStr: {
        const d = DateTime.clock.date;
        const m = String(d.getMonth() + 1).padStart(2, "0");
        const day = String(d.getDate()).padStart(2, "0");
        const wk = koDays[d.getDay()] || "";
        return `${m}/${day} (${wk})`;
    }

    implicitWidth: root.embedded ? rowLayout.implicitWidth : pillRect.implicitWidth
    implicitHeight: root.embedded ? 24 : theme.capsuleHeight
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton
    onClicked: GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen
    scale: containsMouse ? 1.04 : 1.0
    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }

    Rectangle {
        id: pillRect
        anchors.fill: parent
        implicitWidth: rowLayout.implicitWidth + (root.embedded ? 0 : 12)
        implicitHeight: theme.capsuleHeight
        radius: 5
        color: root.embedded ? "transparent" : (root.containsMouse ? theme.hoverBg : theme.pillBg)
        border.width: root.embedded ? 0 : 1
        border.color: (root.containsMouse || GlobalStates.sidebarRightOpen) ? theme.pillBorderStrong : theme.pillBorder

        RowLayout {
            id: rowLayout
            anchors.centerIn: parent
            spacing: 5

            StyledText {
                text: root.timeStr
                font.family: theme.monoFont
                font.pixelSize: theme.fsMain
                font.weight: Font.Bold
                color: root.containsMouse ? theme.accent : theme.textPrimary
                Layout.alignment: Qt.AlignVCenter
            }

            StyledText {
                visible: root.showDate
                text: "•"
                font.family: theme.monoFont
                font.pixelSize: theme.fsMicro
                color: theme.accent
                Layout.alignment: Qt.AlignVCenter
            }

            StyledText {
                visible: root.showDate
                text: root.dateStr
                font.family: theme.monoFont
                font.pixelSize: theme.fsSmall
                font.weight: Font.Medium
                color: theme.textSecondary
                Layout.alignment: Qt.AlignVCenter
            }
        }
    }
}
