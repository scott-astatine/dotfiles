pragma ComponentBehavior: Bound

import "../../core"
import QtQuick
import QtQuick.Layouts

Item {
    id: root
    property real padding: 6
    property real chamfer: 4.5
    property bool highlighted: false
    property bool showTicks: false
    property color backgroundColor: theme.pillBg
    property color borderColor: highlighted ? theme.accent : theme.pillBorder

    BarTheme { id: theme }

    function triggerSweep() {
        backdrop.triggerSweep();
    }

    implicitWidth: gridLayout.implicitWidth + padding * 2
    implicitHeight: Math.min(Appearance.sizes.baseBarHeight - 10, Math.max(theme.capsuleHeight, gridLayout.implicitHeight + 4))
    default property alias items: gridLayout.children

    HudPillCanvas {
        id: backdrop
        anchors.fill: parent
        visible: !Config.options?.bar.borderless
        chamfer: root.chamfer
        fillColor: root.backgroundColor
        borderColor: root.borderColor
        showTicks: root.showTicks
        sheenOpacity: root.highlighted ? 0.16 : 0.10
    }

    GridLayout {
        id: gridLayout
        columns: -1
        anchors {
            verticalCenter: parent.verticalCenter
            left: parent.left
            right: parent.right
            leftMargin: root.padding
            rightMargin: root.padding
        }
        columnSpacing: 4
        rowSpacing: 4
    }
}
