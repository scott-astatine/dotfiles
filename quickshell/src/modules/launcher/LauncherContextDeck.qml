pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import "../../components"
import "../../services"
import QtQuick
import QtQuick.Layouts

/**
 * Right-hand ~40% Contextual Helper Deck:
 *   Displays live qalc Math evaluation, matching /action scripts,
 *   $ shell command quick-run, and ? web search cards cleanly beside main results.
 */
Item {
    id: root

    required property var theme
    property real deckOffsetX: 0.0

    signal executeTriggered(var fn)

    readonly property var mathCtx: LauncherSearch.contextMath
    readonly property var actionCtxList: LauncherSearch.contextActions ?? []
    readonly property var cmdCtx: LauncherSearch.contextCommand
    readonly property var webCtx: LauncherSearch.contextWeb
    readonly property bool hasAnyLiveCard: Boolean(mathCtx || actionCtxList.length > 0 || cmdCtx || webCtx)

    ColumnLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 10
        transform: Translate { x: root.deckOffsetX }

        // 1. Live qalc Math Card (`= expr -> Result: val`)
        Rectangle {
            visible: root.mathCtx !== null
            Layout.fillWidth: true
            implicitHeight: mathCol.implicitHeight + 24
            radius: 8
            color: mathMouse.containsMouse ? root.theme.cardFocusBg : root.theme.cardBg
            border.width: 1.2
            border.color: mathMouse.containsMouse ? root.theme.accentBright : root.theme.borderStrong

            ColumnLayout {
                id: mathCol
                anchors { fill: parent; margins: 12 }
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        text: `= ${root.mathCtx?.expression ?? ""}`
                        font.family: root.theme.monoFont
                        font.pixelSize: 14
                        font.weight: Font.Bold
                        color: root.theme.textPrimary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    Text {
                        text: "→"
                        font.family: root.theme.monoFont
                        font.pixelSize: 14
                        color: root.theme.accentBright
                    }
                    Text {
                        text: `Result: ${root.mathCtx?.result ?? ""}`
                        font.family: root.theme.monoFont
                        font.pixelSize: 15
                        font.weight: Font.Bold
                        color: root.theme.accentBright
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: Translation.tr("qalc live evaluation")
                        font.family: root.theme.uiFont
                        font.pixelSize: 11
                        color: root.theme.textMuted
                    }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        implicitWidth: copyTag.implicitWidth + 12
                        implicitHeight: 22
                        radius: 4
                        color: root.theme.chipBg
                        border.width: 1
                        border.color: root.theme.borderSoft
                        Text {
                            id: copyTag
                            anchors.centerIn: parent
                            text: "[ Click to Copy ]"
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: root.theme.accentBright
                        }
                    }
                }
            }

            MouseArea {
                id: mathMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (root.mathCtx) root.executeTriggered(root.mathCtx.execute)
            }
        }

        // 2. Matching /action helper cards (`/wipeclipboard`, `/wallpaper`, etc.)
        Repeater {
            model: root.actionCtxList
            delegate: Rectangle {
                id: actCard
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: actCol.implicitHeight + 22
                radius: 8
                color: actCardMouse.containsMouse ? root.theme.cardFocusBg : root.theme.cardBg
                border.width: 1
                border.color: actCardMouse.containsMouse ? root.theme.accentBright : root.theme.borderSoft

                ColumnLayout {
                    id: actCol
                    anchors { fill: parent; margins: 12 }
                    spacing: 4
                    RowLayout {
                        Layout.fillWidth: true
                        MaterialSymbol {
                            text: "settings_suggest"
                            iconSize: 16
                            color: root.theme.accentBright
                        }
                        Text {
                            text: actCard.modelData.action
                            font.family: root.theme.monoFont
                            font.pixelSize: 14
                            font.weight: Font.Bold
                            color: root.theme.textPrimary
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: "ACTION"
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                            color: root.theme.accent
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: actCard.modelData.description
                        elide: Text.ElideRight
                        font.family: root.theme.uiFont
                        font.pixelSize: 12
                        color: root.theme.textMuted
                    }
                }

                MouseArea {
                    id: actCardMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.executeTriggered(actCard.modelData.execute)
                }
            }
        }

        // 3. Quick Shell Run Card (`$ <query>`)
        Rectangle {
            visible: root.cmdCtx !== null && LauncherSearch.activeMode !== "shell"
            Layout.fillWidth: true
            implicitHeight: cmdCol.implicitHeight + 22
            radius: 8
            color: cmdCardMouse.containsMouse ? root.theme.cardFocusBg : root.theme.cardBg
            border.width: 1
            border.color: cmdCardMouse.containsMouse ? root.theme.accentBright : root.theme.borderSoft

            ColumnLayout {
                id: cmdCol
                anchors { fill: parent; margins: 12 }
                spacing: 6
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    MaterialSymbol {
                        text: "terminal"
                        iconSize: 16
                        color: root.theme.accentBright
                    }
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: `$ ${root.cmdCtx?.command ?? ""}`
                        font.family: root.theme.monoFont
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        color: root.theme.textPrimary
                    }
                    Rectangle {
                        implicitWidth: sudoLbl.implicitWidth + 10
                        implicitHeight: 20
                        radius: 4
                        color: sudoMouse.containsMouse ? root.theme.accent : root.theme.chipBg
                        border.width: 1
                        border.color: root.theme.borderSoft
                        Text {
                            id: sudoLbl
                            anchors.centerIn: parent
                            text: "sudo"
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: sudoMouse.containsMouse ? root.theme.accentFg : root.theme.textSecondary
                        }
                        MouseArea {
                            id: sudoMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.cmdCtx) root.executeTriggered(root.cmdCtx.executeSudo)
                        }
                    }
                }
                Text {
                    text: Translation.tr("Run directly as shell command")
                    font.family: root.theme.uiFont
                    font.pixelSize: 11
                    color: root.theme.textMuted
                }
            }

            MouseArea {
                id: cmdCardMouse
                anchors.fill: parent
                z: -1
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (root.cmdCtx) root.executeTriggered(root.cmdCtx.execute)
            }
        }

        // 4. Web Search Card (`? <query>`)
        Rectangle {
            visible: root.webCtx !== null && LauncherSearch.activeMode !== "web"
            Layout.fillWidth: true
            implicitHeight: webCol.implicitHeight + 22
            radius: 8
            color: webMouse.containsMouse ? root.theme.cardFocusBg : root.theme.cardBg
            border.width: 1
            border.color: webMouse.containsMouse ? root.theme.accentBright : root.theme.borderSoft

            ColumnLayout {
                id: webCol
                anchors { fill: parent; margins: 12 }
                spacing: 4
                RowLayout {
                    Layout.fillWidth: true
                    MaterialSymbol {
                        text: "travel_explore"
                        iconSize: 16
                        color: root.theme.secondary
                    }
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: `? ${root.webCtx?.query ?? ""}`
                        font.family: root.theme.uiFont
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        color: root.theme.textPrimary
                    }
                    Text {
                        text: "WEB"
                        font.family: root.theme.monoFont
                        font.pixelSize: 10
                        color: root.theme.secondary
                    }
                }
                Text {
                    text: Translation.tr("Search browser with configured engine")
                    font.family: root.theme.uiFont
                    font.pixelSize: 11
                    color: root.theme.textMuted
                }
            }

            MouseArea {
                id: webMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (root.webCtx) root.executeTriggered(root.webCtx.execute)
            }
        }

        // 5. Idle Readiness Card when no query is active
        Rectangle {
            visible: !root.hasAnyLiveCard
            Layout.fillWidth: true
            implicitHeight: idleCol.implicitHeight + 24
            radius: 8
            color: root.theme.cardBg
            border.width: 1
            border.color: root.theme.borderSoft

            ColumnLayout {
                id: idleCol
                anchors { fill: parent; margins: 14 }
                spacing: 6

                RowLayout {
                    spacing: 6
                    MaterialSymbol {
                        text: "radar"
                        iconSize: 16
                        color: root.theme.accentBright
                    }
                    Text {
                        text: "SYSTEM TELEMETRY // READY"
                        font.family: root.theme.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: root.theme.accentBright
                    }
                }

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: `${AppSearch.list.length} applications indexed · ${LauncherSearch.allActions.length} actions ready`
                    font.family: root.theme.uiFont
                    font.pixelSize: 12
                    color: root.theme.textSecondary
                }

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: "Prefixes: = math  $ shell  : emoji  / action  ? web"
                    font.family: root.theme.monoFont
                    font.pixelSize: 11
                    color: root.theme.textMuted
                }
            }
        }
    }
}
