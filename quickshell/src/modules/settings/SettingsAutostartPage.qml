pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import "../../components"
import "../../services"
import QtQuick
import QtQuick.Layouts

/**
 * Displays all Hyprland autostart applications parsed live from ~/.config/hypr/hyprland.lua.
 */
Item {
    id: root

    required property var theme
    required property var reader
    property string filterQuery: ""

    readonly property var filteredApps: {
        const list = reader?.autostartApps ?? [];
        const q = filterQuery.trim().toLowerCase();
        if (q === "")
            return list;
        return list.filter(a =>
            (a.command || "").toLowerCase().includes(q)
            || (a.binary || "").toLowerCase().includes(q)
            || (a.workspace || "").toLowerCase().includes(q)
        );
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            MaterialSymbol {
                text: "rocket_launch"
                iconSize: 16
                color: root.theme.accentBright
            }
            Text {
                text: Translation.tr("HYPRLAND AUTOSTART (%1)").arg(root.filteredApps.length)
                font.family: root.theme.monoFont
                font.pixelSize: 12
                font.weight: Font.Bold
                color: root.theme.accentBright
            }
            Text {
                text: "·  ~/.config/hypr/hyprland.lua"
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
                    text: Translation.tr("REFRESH")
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
            id: appList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 8
            boundsBehavior: Flickable.StopAtBounds
            model: root.filteredApps

            delegate: Rectangle {
                id: appCard
                required property var modelData
                readonly property string binName: modelData.binary || ""
                readonly property bool isKnownBin: binName !== "" && root.reader?._binaryStatus[binName] !== undefined
                readonly property bool isInstalled: isKnownBin ? !!root.reader._binaryStatus[binName] : true

                width: appList.width
                implicitHeight: appCol.implicitHeight + 16
                radius: 8
                color: appMouse.containsMouse ? root.theme.cardFocusBg : root.theme.cardBg
                border.width: 1
                border.color: appMouse.containsMouse ? root.theme.borderStrong : root.theme.borderSoft

                MouseArea {
                    id: appMouse
                    anchors.fill: parent
                    hoverEnabled: true
                }

                ColumnLayout {
                    id: appCol
                    anchors {
                        fill: parent
                        leftMargin: 12
                        rightMargin: 12
                        topMargin: 8
                        bottomMargin: 8
                    }
                    spacing: 5

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        MaterialSymbol {
                            text: "terminal"
                            iconSize: 15
                            color: root.theme.accentBright
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            text: appCard.binName !== "" ? appCard.binName : Translation.tr("Shell Command")
                            font.family: root.theme.monoFont
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            color: root.theme.textPrimary
                        }

                        // Workspace pill
                        Rectangle {
                            visible: (appCard.modelData.workspace || "") !== ""
                            implicitWidth: wsTxt.implicitWidth + 12
                            implicitHeight: 20
                            radius: 4
                            color: ColorUtils.applyAlpha(root.theme.accent, 0.16)
                            border.width: 1
                            border.color: root.theme.borderStrong
                            Text {
                                id: wsTxt
                                anchors.centerIn: parent
                                text: `WS ${appCard.modelData.workspace}`
                                font.family: root.theme.monoFont
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: root.theme.accentBright
                            }
                        }

                        // Optional tag
                        Rectangle {
                            visible: !!appCard.modelData.optional
                            implicitWidth: optTxt.implicitWidth + 12
                            implicitHeight: 20
                            radius: 4
                            color: root.theme.chipBg
                            border.width: 1
                            border.color: root.theme.borderSoft
                            Text {
                                id: optTxt
                                anchors.centerIn: parent
                                text: "OPTIONAL"
                                font.family: root.theme.monoFont
                                font.pixelSize: 10
                                color: root.theme.textMuted
                            }
                        }

                        // Binary availability badge
                        Rectangle {
                            visible: appCard.isKnownBin
                            implicitWidth: stTxt.implicitWidth + 12
                            implicitHeight: 20
                            radius: 4
                            color: appCard.isInstalled
                                ? ColorUtils.applyAlpha(root.theme.success, 0.16)
                                : ColorUtils.applyAlpha(root.theme.warning, 0.18)
                            border.width: 1
                            border.color: appCard.isInstalled ? root.theme.success : root.theme.warning
                            Text {
                                id: stTxt
                                anchors.centerIn: parent
                                text: appCard.isInstalled ? "READY" : "MISSING"
                                font.family: root.theme.monoFont
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: appCard.isInstalled ? root.theme.success : root.theme.warning
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        text: appCard.modelData.command || ""
                        font.family: root.theme.monoFont
                        font.pixelSize: 12
                        color: root.theme.textSecondary
                    }
                }
            }
        }
    }
}
