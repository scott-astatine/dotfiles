pragma ComponentBehavior: Bound

import QtQuick
import "../../components"
import "../../core"

Row {
    id: root
    required property var icon
    required property var label
    BarTheme { id: theme }
    spacing: 6

    MaterialSymbol {
        anchors.verticalCenter: parent.verticalCenter
        fill: 1
        text: root.icon
        iconSize: 15
        color: theme.accent
    }

    StyledText {
        anchors.verticalCenter: parent.verticalCenter
        text: String(root.label).toUpperCase()
        font.family: theme.monoFont
        font.weight: Font.Bold
        font.pixelSize: 11
        color: theme.textPrimary
    }
}
