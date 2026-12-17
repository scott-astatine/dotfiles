pragma ComponentBehavior: Bound

import "../../components"
import "../../core"
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    required property var theme

    signal closed()

    readonly property var sections: [
        {
            title: "NAVIGATION & SEARCH",
            icon: "explore",
            items: [
                { keys: ["j", "k"], desc: "Move cursor down / up" },
                { keys: ["gg", "G"], desc: "Jump to top / bottom of list" },
                { keys: ["Ctrl+d", "Ctrl+u"], desc: "Half-page down / up" },
                { keys: ["Tab", "H/L"], desc: "Switch between WI-FI and BLUETOOTH" },
                { keys: ["1", "2"], desc: "Jump directly to WI-FI (1) or BLUETOOTH (2)" },
                { keys: ["/"], desc: "Filter networks or devices (Esc clears)" }
            ]
        },
        {
            title: "RADIO & CONNECTION OPS",
            icon: "settings_ethernet",
            items: [
                { keys: ["Enter"], desc: "Connect / Disconnect / Pair & Trust selected" },
                { keys: ["p"], desc: "Toggle Wi-Fi radio or Bluetooth adapter power" },
                { keys: ["a"], desc: "Toggle Auto-Connect / Auto-Reconnect (Trusted)" },
                { keys: ["r"], desc: "Rescan Wi-Fi networks / Bluetooth discovery" },
                { keys: ["f"], desc: "Forget selected saved network or Bluetooth device" },
                { keys: ["."], desc: "Toggle unnamed MAC-only Bluetooth devices" },
                { keys: ["?", "Esc"], desc: "Toggle this cheatsheet / Close panel" }
            ]
        }
    ]

    Rectangle {
        anchors.fill: parent
        radius: 16
        color: Appearance.glass.scrim

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: root.closed()
        }
    }

    Rectangle {
        id: glassCard
        anchors.centerIn: parent
        width: Math.min(parent.width - 48, 880)
        height: Math.min(parent.height - 48, cardContent.implicitHeight + 36)
        radius: 16
        clip: true
        color: Appearance.glass.floatingBg
        border.width: 1.5
        border.color: Appearance.glass.border

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: {}
        }

        ColumnLayout {
            id: cardContent
            anchors {
                fill: parent
                margins: 18
            }
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    radius: 9
                    color: root.theme.expandedViewportBg
                    border.width: 1
                    border.color: root.theme.keycapBorder

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "keyboard"
                        iconSize: 20
                        color: root.theme.accentSecondary
                    }
                }

                ColumnLayout {
                    spacing: 1
                    StyledText {
                        text: "CONNECTIVITY KEYBINDINGS"
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 15
                        font.weight: Font.Bold
                        color: root.theme.textPrimary
                    }
                    StyledText {
                        text: "Neovim-style navigation for Wi-Fi networks & Bluetooth devices"
                        font.pixelSize: 12
                        color: root.theme.textMuted
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 8
                    color: closeHelpMouse.containsMouse ? root.theme.dangerBg : root.theme.expandedViewportBg
                    border.width: 1
                    border.color: closeHelpMouse.containsMouse ? root.theme.dangerColor : root.theme.dividerColor

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "close"
                        iconSize: 18
                        color: closeHelpMouse.containsMouse ? root.theme.dangerColor : root.theme.textSecondary
                    }
                    MouseArea {
                        id: closeHelpMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closed()
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Repeater {
                    model: root.sections

                    delegate: Rectangle {
                        id: secCard
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredHeight: secCol.implicitHeight + 24
                        radius: 12
                        color: root.theme.expandedViewportBg
                        border.width: 1
                        border.color: root.theme.dividerColor

                        ColumnLayout {
                            id: secCol
                            anchors {
                                fill: parent
                                margins: 12
                            }
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                MaterialSymbol {
                                    text: secCard.modelData.icon
                                    iconSize: 17
                                    color: root.theme.accentSecondary
                                }
                                StyledText {
                                    text: secCard.modelData.title
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                    color: root.theme.accentSecondary
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 1
                                    color: root.theme.dividerColor
                                }
                            }

                            Repeater {
                                model: secCard.modelData.items

                                delegate: RowLayout {
                                    id: itemRow
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 10

                                    Flow {
                                        Layout.preferredWidth: 144
                                        Layout.alignment: Qt.AlignVCenter
                                        spacing: 4

                                        Repeater {
                                            model: itemRow.modelData.keys

                                            delegate: Rectangle {
                                                id: keycapRect
                                                required property string modelData
                                                width: keycapLbl.implicitWidth + 12
                                                height: 24
                                                radius: 5
                                                color: root.theme.keycapBg
                                                border.width: 1
                                                border.color: root.theme.keycapBorder

                                                StyledText {
                                                    id: keycapLbl
                                                    anchors.centerIn: parent
                                                    text: keycapRect.modelData
                                                    font.family: Appearance.font.family.monospace
                                                    font.pixelSize: 12
                                                    font.weight: Font.DemiBold
                                                    color: root.theme.accentPrimary
                                                }
                                            }
                                        }
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                        text: itemRow.modelData.desc
                                        font.pixelSize: 13
                                        color: root.theme.textPrimary
                                        wrapMode: Text.WordWrap
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
