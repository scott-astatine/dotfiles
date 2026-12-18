pragma ComponentBehavior: Bound

import QtQuick
import "../../components"
import QtQuick.Layouts
import "../../core"

RowLayout {
    id: root
    required property string icon
    required property string label
    required property string value
    BarTheme { id: theme }
    spacing: 6

    MaterialSymbol {
        text: root.icon
        color: theme.secondary
        iconSize: 14
    }
    StyledText {
        text: root.label
        font.family: theme.monoFont
        font.pixelSize: 11
        color: theme.textSecondary
    }
    StyledText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignRight
        visible: root.value !== ""
        font.family: theme.monoFont
        font.weight: Font.DemiBold
        font.pixelSize: 11
        color: theme.textPrimary
        text: root.value
    }
}
