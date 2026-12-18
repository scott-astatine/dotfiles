pragma ComponentBehavior: Bound

import "../../core"
import QtQuick
import QtQuick.Layouts

/**
 * Bottom tactical keybind & bearing footer pill for the Cockpit Visor Launcher.
 */
Rectangle {
    id: root
    required property var theme

    implicitWidth: footerRow.implicitWidth + 28
    implicitHeight: 30
    radius: 6
    color: root.theme.panelBg
    border.width: 1
    border.color: root.theme.borderSoft

    RowLayout {
        id: footerRow
        anchors.centerIn: parent
        spacing: 10

        Repeater {
            model: [
                "[ ↑/↓ · Ctrl+N/P NAVIGATE ]",
                "[ Tab MODE ]",
                "[ Enter EXECUTE ]",
                "[ F1-F4 ACTIONS ]",
                "[ Esc CLOSE ]"
            ]
            delegate: Row {
                id: footerItem
                required property string modelData
                required property int index
                spacing: 10
                Text {
                    text: footerItem.modelData
                    font.family: root.theme.monoFont
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    color: root.theme.textSecondary
                }
                Text {
                    visible: true
                    text: "·"
                    font.family: root.theme.monoFont
                    font.pixelSize: 11
                    color: root.theme.accent
                }
            }
        }

        // Decorative HUD slashes + bearing tag
        Row {
            spacing: 3
            Repeater {
                model: 5
                delegate: Rectangle {
                    required property int index
                    width: 2
                    height: 11
                    rotation: 20
                    radius: 1
                    color: index >= 3 ? root.theme.accentBright : root.theme.borderSoft
                }
            }
        }

        Text {
            text: "090° HUD"
            font.family: root.theme.monoFont
            font.pixelSize: 11
            font.weight: Font.Bold
            color: root.theme.accentBright
        }
    }
}
