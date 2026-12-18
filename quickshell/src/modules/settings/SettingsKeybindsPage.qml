pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import "../../components"
import "../../services"
import QtQuick
import QtQuick.Layouts

/**
 * Displays all Hyprland keybindings parsed live from ~/.config/hypr/keybindings.lua.
 */
Item {
    id: root

    required property var theme
    required property var reader
    property string filterQuery: ""

    readonly property var filteredBinds: {
        const list = reader?.keybindings ?? [];
        const q = filterQuery.trim().toLowerCase();
        if (q === "")
            return list;
        return list.filter(b =>
            (b.keys || "").toLowerCase().includes(q)
            || (b.action || "").toLowerCase().includes(q)
            || (b.category || "").toLowerCase().includes(q)
        );
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            MaterialSymbol {
                text: "keyboard"
                iconSize: 16
                color: root.theme.accentBright
            }
            Text {
                text: Translation.tr("HYPRLAND KEYBINDINGS (%1)").arg(root.filteredBinds.length)
                font.family: root.theme.monoFont
                font.pixelSize: 12
                font.weight: Font.Bold
                color: root.theme.accentBright
            }
            Text {
                text: "·  ~/.config/hypr/keybindings.lua"
                font.family: root.theme.monoFont
                font.pixelSize: 11
                color: root.theme.textMuted
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                implicitWidth: reloadLbl.implicitWidth + 16
                implicitHeight: 24
                radius: 4
                color: reloadM.containsMouse ? root.theme.accent : root.theme.chipBg
                border.width: 1
                border.color: reloadM.containsMouse ? root.theme.borderBright : root.theme.borderSoft
                Text {
                    id: reloadLbl
                    anchors.centerIn: parent
                    text: Translation.tr("RELOAD")
                    font.family: root.theme.monoFont
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    color: reloadM.containsMouse ? root.theme.accentFg : root.theme.textPrimary
                }
                MouseArea {
                    id: reloadM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.reader?.reload()
                }
            }
        }

        ListView {
            id: bindsList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 6
            reuseItems: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.filteredBinds

            delegate: Rectangle {
                id: bindCard
                required property var modelData
                width: bindsList.width
                implicitHeight: bindRow.implicitHeight + 14
                radius: 7
                color: bindHover.containsMouse ? root.theme.cardFocusBg : root.theme.cardBg
                border.width: 1
                border.color: bindHover.containsMouse ? root.theme.borderStrong : root.theme.borderSoft

                MouseArea {
                    id: bindHover
                    anchors.fill: parent
                    hoverEnabled: true
                }

                RowLayout {
                    id: bindRow
                    anchors {
                        fill: parent
                        leftMargin: 10
                        rightMargin: 10
                        topMargin: 7
                        bottomMargin: 7
                    }
                    spacing: 10

                    // Key combo badge
                    Rectangle {
                        Layout.preferredWidth: 190
                        Layout.alignment: Qt.AlignVCenter
                        implicitHeight: Math.max(24, keysTxt.implicitHeight + 8)
                        radius: 5
                        color: ColorUtils.applyAlpha(root.theme.accent, 0.16)
                        border.width: 1
                        border.color: root.theme.borderStrong

                        Text {
                            id: keysTxt
                            anchors.centerIn: parent
                            width: parent.width - 10
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: bindCard.modelData.keys || ""
                            font.family: root.theme.monoFont
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: root.theme.accentBright
                        }
                    }

                    // Bound command / dispatcher
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            text: bindCard.modelData.action || ""
                            font.family: root.theme.monoFont
                            font.pixelSize: 12
                            color: root.theme.textPrimary
                        }
                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: bindCard.modelData.flags
                                ? `${bindCard.modelData.category} · ${bindCard.modelData.flags}`
                                : (bindCard.modelData.category || "General")
                            font.family: root.theme.uiFont
                            font.pixelSize: 11
                            color: root.theme.textMuted
                        }
                    }
                }
            }
        }
    }
}
