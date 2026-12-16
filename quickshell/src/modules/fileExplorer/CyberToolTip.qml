pragma ComponentBehavior: Bound

import "../../components"
import "../../core"
import QtQuick
import QtQuick.Controls

ToolTip {
    id: root
    required property var theme
    required property bool shown

    visible: shown
    delay: 350
    timeout: 4000
    verticalPadding: 4
    horizontalPadding: 9
    margins: 6

    background: Rectangle {
        radius: 6
        color: root.theme.tooltipBg
        border.width: 1
        border.color: root.theme.tooltipBorder
    }

    contentItem: StyledText {
        text: root.text
        font.family: Appearance.font.family.main
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: root.theme.textPrimary
    }
}
