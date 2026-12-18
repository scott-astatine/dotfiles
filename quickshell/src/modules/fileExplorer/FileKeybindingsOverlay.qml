pragma ComponentBehavior: Bound

import "../../components"
import "../../core"
import "../../core/functions"
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    required property var theme

    signal closed()

    readonly property var leftSections: [
        {
            title: "NAVIGATION",
            icon: "explore",
            items: [
                { keys: ["j", "k"], desc: "Move cursor down / up" },
                { keys: ["h", "l", "Enter"], desc: "Parent dir / Open dir or file" },
                { keys: ["H", "L"], desc: "History back / forward" },
                { keys: ["go"], desc: "Go to last visited directory (persists across restarts)" },
                { keys: ["gg", "G"], desc: "Jump to top / bottom" },
                { keys: ["Ctrl+d", "Ctrl+u"], desc: "Half-page down / up" },
                { keys: ["gh", "gd", "gD", "gp"], desc: "Places: Home / Downloads / Docs / Pics" },
                { keys: ["gm", "gv", "gP", "gt"], desc: "Places: Music / Videos / Projects / Trash" },
                { keys: ["m<k>", "'<k>"], desc: "Set mark / Jump to mark" }
            ]
        },
        {
            title: "SELECTION & FILE OPS",
            icon: "content_cut",
            items: [
                { keys: ["v", "Space"], desc: "Visual range / Toggle selection" },
                { keys: ["Ctrl+c", "yy"], desc: "Copy image/file(s) to clipboard (yy also yanks)" },
                { keys: ["dd", "p"], desc: "Cut / Paste items internally" },
                { keys: ["Drag"], desc: "Drag file(s)/folder(s) into external apps" },
                { keys: ["R"], desc: "Rename current item" },
                { keys: ["D", "x"], desc: "Move selection to Trash" },
                { keys: ["X"], desc: "Permanently delete selection" },
                { keys: ["u"], desc: "Undo last op / Restore from Trash" }
            ]
        },
        {
            title: "SEARCH & PREVIEW",
            icon: "manage_search",
            items: [
                { keys: ["/"], desc: "Filter current folder (Esc clears)" },
                { keys: ["Ctrl+p", "f"], desc: "Recursive fuzzy finder (Ctrl+Enter opens)" },
                { keys: ["Tab", "P"], desc: "Expand / collapse file & media QuickLook" },
                { keys: ["+/=", "-", "0"], desc: "Zoom preview image/text in, out, or reset" },
                { keys: ["."], desc: "Toggle hidden dotfiles" },
                { keys: ["Ctrl+l"], desc: "Edit path in address bar (Tab completes)" }
            ]
        }
    ]

    readonly property var rightSections: [
        {
            title: "TABS, ACTIONS & WINDOW",
            icon: "tune",
            items: [
                { keys: ["e"], desc: "Open in nvim (-p tabs for multi-select)" },
                { keys: ["o", "t"], desc: "Open external app / Launch kitty here" },
                { keys: ["Y", "W"], desc: "Copy path(s) / Set image as wallpaper" },
                { keys: ["a", "B"], desc: "Extract/zip archive / Pin folder to Places" },
                { keys: ["Ctrl+t", "T", "Ctrl+w"], desc: "New tab / Dir in tab / Close tab" },
                { keys: ["[", "]", "Ctrl+1..9"], desc: "Prev / Next tab / Jump by index" },
                { keys: [",n", ",d", ",s", ",r"], desc: "Sort by name / date / size / reverse" },
                { keys: ["Ctrl++", "Ctrl+-", "Ctrl+0"], desc: "Resize window up / down / reset" },
                { keys: ["?", "Esc"], desc: "Toggle this cheatsheet / Close" }
            ]
        },
        {
            title: "COMMAND MODE (:)",
            icon: "terminal",
            items: [
                { keys: [":mkdir", ":touch"], desc: "Create directory / empty file" },
                { keys: [":chmod +x", ":chmod 755"], desc: "Change permissions (undoable)" },
                { keys: [":cd <dir>"], desc: "Jump to path (~ & Tab supported)" },
                { keys: [":sort[!]", "name|date|size"], desc: "Sort field (! reverses order)" },
                { keys: [":extract", ":zip <name>"], desc: "Extract archive / Compress selection" },
                { keys: [":pin", ":unpin"], desc: "Pin or unpin folder in Places" },
                { keys: [":restore", ":undo"], desc: "Restore Trash items / Undo op" },
                { keys: [":wallpaper"], desc: "Set wallpaper" },
                { keys: [":tabnew", ":nvim", ":q"], desc: "New tab / Open nvim / Close" }
            ]
        }
    ]

    // Frosted scrim outside the card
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

    // Main Frosted Glass Keybindings Card
    Rectangle {
        id: glassCard
        anchors.centerIn: parent
        width: Math.min(parent.width - 48, 1060)
        height: Math.min(parent.height - 52, cardContent.implicitHeight + 36)
        radius: 16
        clip: true
        color: Appearance.glass.floatingBg
        border.width: 1.5
        border.color: Appearance.glass.border

        // Consume clicks inside the glass card
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: {}
        }

        // Top-to-bottom frosted specular glass sheen
        Rectangle {
            anchors.fill: parent
            radius: glassCard.radius
            gradient: Gradient {
                GradientStop {
                    position: 0.0
                    color: Appearance.glass.specularTop
                }
                GradientStop {
                    position: 0.28
                    color: Appearance.glass.specularMid
                }
                GradientStop {
                    position: 1.0
                    color: "transparent"
                }
            }
        }

        // Crisp upper inner highlight hairline (macOS glass rim)
        Rectangle {
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                topMargin: 1
                leftMargin: 16
                rightMargin: 16
            }
            height: 1
            color: Appearance.glass.specularTop
        }

        ColumnLayout {
            id: cardContent
            anchors {
                fill: parent
                margins: 18
            }
            spacing: 14

            // Header Toolbar
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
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
                        text: "NEOVIM KEYBINDINGS & COMMANDS"
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 15
                        font.weight: Font.Bold
                        color: root.theme.textPrimary
                    }
                    StyledText {
                        text: "Modal navigation, file ops, QuickLook, archives & shell actions"
                        font.pixelSize: 12
                        color: root.theme.textMuted
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: escHintRow.implicitWidth + 16
                    radius: 8
                    color: root.theme.expandedViewportBg
                    border.width: 1
                    border.color: root.theme.dividerColor

                    Row {
                        id: escHintRow
                        anchors.centerIn: parent
                        spacing: 6

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: escCapText.implicitWidth + 10
                            height: 20
                            radius: 5
                            color: root.theme.keycapBg
                            border.width: 1
                            border.color: root.theme.keycapBorder
                            StyledText {
                                id: escCapText
                                anchors.centerIn: parent
                                text: "Esc"
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                color: root.theme.accentPrimary
                            }
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "or"
                            font.pixelSize: 11
                            color: root.theme.textMuted
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: qCapText.implicitWidth + 10
                            height: 20
                            radius: 5
                            color: root.theme.keycapBg
                            border.width: 1
                            border.color: root.theme.keycapBorder
                            StyledText {
                                id: qCapText
                                anchors.centerIn: parent
                                text: "?"
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                color: root.theme.accentSecondary
                            }
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "to close"
                            font.pixelSize: 11
                            color: root.theme.textSecondary
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: 8
                    color: closeHelpMouse.containsMouse ? root.theme.dangerBg : root.theme.expandedViewportBg
                    border.width: 1
                    border.color: closeHelpMouse.containsMouse ? root.theme.dangerColor : root.theme.dividerColor

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "close"
                        iconSize: 19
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

            // Scrollable Categorized Columns
            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredHeight: columnsRow.implicitHeight
                contentWidth: width
                contentHeight: columnsRow.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                RowLayout {
                    id: columnsRow
                    width: parent.width
                    spacing: 12

                    // Left Column
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.alignment: Qt.AlignTop
                        spacing: 12

                        Repeater {
                            model: root.leftSections
                            delegate: HelpSectionCard {
                                required property var modelData
                                Layout.fillWidth: true
                                sectionData: modelData
                                theme: root.theme
                            }
                        }
                    }

                    // Right Column
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.alignment: Qt.AlignTop
                        spacing: 12

                        Repeater {
                            model: root.rightSections
                            delegate: HelpSectionCard {
                                required property var modelData
                                Layout.fillWidth: true
                                sectionData: modelData
                                theme: root.theme
                            }
                        }
                    }
                }
            }
        }
    }

    component HelpSectionCard: Rectangle {
        id: secCard
        required property var sectionData
        required property var theme

        implicitHeight: secCol.implicitHeight + 22
        radius: 12
        color: secCard.theme.expandedViewportBg
        border.width: 1
        border.color: secCard.theme.dividerColor

        ColumnLayout {
            id: secCol
            anchors {
                fill: parent
                margins: 11
            }
            spacing: 7

            // Section Title
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                MaterialSymbol {
                    text: secCard.sectionData.icon
                    iconSize: 17
                    color: secCard.theme.accentSecondary
                }

                StyledText {
                    text: secCard.sectionData.title
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: secCard.theme.accentSecondary
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    height: 1
                    color: secCard.theme.dividerColor
                }
            }

            Repeater {
                model: secCard.sectionData.items

                delegate: RowLayout {
                    id: itemRow
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 10

                    Flow {
                        Layout.preferredWidth: 194
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 4

                        Repeater {
                            model: itemRow.modelData.keys

                            delegate: Rectangle {
                                id: keycapRect
                                required property string modelData
                                width: keycapLbl.implicitWidth + 13
                                height: 24
                                radius: 5
                                color: secCard.theme.keycapBg
                                border.width: 1
                                border.color: secCard.theme.keycapBorder

                                StyledText {
                                    id: keycapLbl
                                    anchors.centerIn: parent
                                    text: keycapRect.modelData
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: secCard.theme.accentPrimary
                                }
                            }
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        text: itemRow.modelData.desc
                        font.pixelSize: 13
                        color: secCard.theme.textPrimary
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }
    }
}
