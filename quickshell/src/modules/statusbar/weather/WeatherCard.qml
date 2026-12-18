pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../components"
import "../../../core"
import ".."

Rectangle {
    id: root
    BarTheme { id: theme }

    radius: 6
    color: theme.cardBg
    border.width: 1
    border.color: theme.pillBorder
    implicitWidth: columnLayout.implicitWidth + 16
    implicitHeight: columnLayout.implicitHeight + 12
    Layout.fillWidth: true

    property alias title: title.text
    property alias value: value.text
    property alias symbol: symbol.text

    ColumnLayout {
        id: columnLayout
        anchors {
            fill: parent
            leftMargin: 8
            rightMargin: 8
            topMargin: 6
            bottomMargin: 6
        }
        spacing: 2

        RowLayout {
            Layout.fillWidth: true
            spacing: 5
            MaterialSymbol {
                id: symbol
                fill: 0
                iconSize: 13
                color: theme.secondary
            }
            StyledText {
                id: title
                font.family: theme.monoFont
                font.pixelSize: 10
                color: theme.textSecondary
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
        }

        StyledText {
            id: value
            Layout.fillWidth: true
            font.family: theme.monoFont
            font.weight: Font.Bold
            font.pixelSize: 11
            color: theme.textPrimary
            elide: Text.ElideRight
        }
    }
}
