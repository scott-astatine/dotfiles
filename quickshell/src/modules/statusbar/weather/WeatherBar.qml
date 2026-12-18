pragma ComponentBehavior: Bound

import "../../../core"
import "../../../components"
import "../../../services"
import ".."
import Quickshell
import QtQuick
import QtQuick.Layouts

MouseArea {
    id: root
    BarTheme { id: theme }

    function triggerSweep() {
        pillBg.triggerSweep();
    }

    implicitWidth: pillItem.implicitWidth
    implicitHeight: theme.capsuleHeight

    acceptedButtons: Qt.LeftButton | Qt.RightButton
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    scale: containsMouse ? 1.06 : 1.0
    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack } }

    onEntered: pillBg.triggerSweep()

    onPressed: mouse => {
        if (mouse.button === Qt.RightButton) {
            Weather.getData();
            pillBg.triggerSweep();
            Quickshell.execDetached([
                "notify-send",
                Translation.tr("Weather"),
                Translation.tr("Refreshing weather telemetry…"),
                "-a", "Shell"
            ]);
            mouse.accepted = true;
        }
    }

    Item {
        id: pillItem
        anchors.fill: parent
        implicitWidth: rowLayout.implicitWidth + 14
        implicitHeight: theme.capsuleHeight

        HudPillCanvas {
            id: pillBg
            anchors.fill: parent
            chamfer: 4.5
            fillColor: root.containsMouse ? theme.hoverBg : theme.pillBg
            borderColor: root.containsMouse ? theme.accent : theme.pillBorder
            sheenOpacity: 0.12
        }

        RowLayout {
            id: rowLayout
            anchors.centerIn: parent
            spacing: 4

            MaterialSymbol {
                fill: 1
                text: Icons.getWeatherIcon(Weather.data.wCode) ?? "cloud"
                iconSize: theme.iconMain
                color: theme.accent
                Layout.alignment: Qt.AlignVCenter
            }

            StyledText {
                font.family: theme.monoFont
                font.pixelSize: theme.fsSmall
                font.weight: Font.DemiBold
                color: theme.textPrimary
                text: Weather.data?.temp ?? "--°"
                Layout.alignment: Qt.AlignVCenter
            }
        }
    }

    WeatherPopup {
        id: weatherPopup
        hoverTarget: root
    }
}
