pragma ComponentBehavior: Bound

import "../../components"
import "../../core"
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    required property var theme
    required property var places
    required property string currentPath
    required property var devices
    required property var ioLevels

    signal navigateTo(string path)
    signal unpinPlace(string path)

    color: root.theme.sidebarBg
    radius: 10
    border.width: 1
    border.color: root.theme.dividerColor

    ColumnLayout {
        anchors {
            fill: parent
            margins: 10
        }
        spacing: 8

        // Places list
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3

            Repeater {
                model: root.places

                delegate: Rectangle {
                    id: placeItem
                    required property var modelData
                    required property int index
                    readonly property bool isActive: {
                        const cleanCurrent = root.currentPath.replace(/\/$/, "") || "/";
                        const cleanTarget = modelData.path.replace(/\/$/, "") || "/";
                        if (cleanCurrent !== cleanTarget) return false;
                        // Never highlight a fallback alias identically to Home
                        if (index > 0 && root.places.length > 0) {
                            const homeClean = root.places[0].path.replace(/\/$/, "") || "/";
                            if (cleanTarget === homeClean) return false;
                        }
                        return true;
                    }

                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    radius: 8
                    border.width: isActive ? 1 : 0
                    border.color: isActive ? root.theme.activeRowBorder : "transparent"

                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop {
                            position: 0.0
                            color: placeItem.isActive
                                ? root.theme.activeRowStart
                                : (placeMouse.containsMouse ? root.theme.hoverRowBg : "transparent")
                        }
                        GradientStop {
                            position: 1.0
                            color: placeItem.isActive
                                ? root.theme.activeRowEnd
                                : (placeMouse.containsMouse ? root.theme.hoverRowBg : "transparent")
                        }
                    }

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: 10
                            rightMargin: 8
                        }
                        spacing: 10

                        MaterialSymbol {
                            Layout.preferredWidth: 24
                            horizontalAlignment: Text.AlignHCenter
                            text: placeItem.modelData.icon
                            iconSize: 22
                            fill: placeItem.isActive ? 1 : 0
                            color: placeItem.isActive ? root.theme.accentPrimary : root.theme.textSecondary
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: placeItem.modelData.label
                            font.pixelSize: 15
                            font.weight: placeItem.isActive ? Font.DemiBold : Font.Normal
                            color: placeItem.isActive ? root.theme.textPrimary : root.theme.textSecondary
                            elide: Text.ElideRight
                        }

                        StyledText {
                            visible: Boolean(placeItem.modelData.shortcut)
                            text: placeItem.modelData.shortcut
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: 12
                            color: placeItem.isActive ? root.theme.accentSecondary : root.theme.textMuted
                            opacity: placeMouse.containsMouse || placeItem.isActive ? 0.95 : 0.65
                        }

                        MaterialSymbol {
                            visible: Boolean(placeItem.modelData.pinned) && (placeMouse.containsMouse || unpinMouse.containsMouse)
                            text: "close"
                            iconSize: 16
                            color: unpinMouse.containsMouse ? root.theme.dangerColor : root.theme.textMuted

                            MouseArea {
                                id: unpinMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.unpinPlace(placeItem.modelData.path)
                            }
                        }
                    }

                    MouseArea {
                        id: placeMouse
                        anchors {
                            top: parent.top
                            bottom: parent.bottom
                            left: parent.left
                            right: parent.right
                            rightMargin: placeItem.modelData.pinned ? 24 : 0
                        }
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.navigateTo(placeItem.modelData.path)
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: root.theme.dividerColor
        }

        // Devices section
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            StyledText {
                text: "Devices"
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: root.theme.textSecondary
            }

            Repeater {
                model: root.devices

                delegate: Rectangle {
                    id: devItem
                    required property var modelData
                    readonly property bool isCurrentMount: root.currentPath === modelData.mount
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    radius: 7
                    color: devMouse.containsMouse ? root.theme.hoverRowBg : "transparent"

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: 4
                            rightMargin: 4
                        }
                        spacing: 9

                        MaterialSymbol {
                            Layout.preferredWidth: 24
                            horizontalAlignment: Text.AlignHCenter
                            text: devItem.modelData.mount === "/" ? "hard_drive" : "storage"
                            iconSize: 23
                            color: devItem.isCurrentMount ? root.theme.accentSecondary : root.theme.textSecondary
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                StyledText {
                                    text: devItem.modelData.label
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    color: root.theme.textPrimary
                                    elide: Text.ElideRight
                                }

                                Item { Layout.fillWidth: true }

                                StyledText {
                                    text: devItem.modelData.freeHuman
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 12
                                    color: root.theme.textSecondary
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 4
                                radius: 2
                                color: root.theme.inputBg

                                Rectangle {
                                    height: parent.height
                                    radius: 2
                                    width: Math.max(4, parent.width * Math.min(1, Math.max(0.04, devItem.modelData.usedFraction)))
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0.0; color: root.theme.borderViolet }
                                        GradientStop { position: 1.0; color: root.theme.borderCyan }
                                    }
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: devMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.navigateTo(devItem.modelData.mount)
                    }
                }
            }
        }

        Item { Layout.fillHeight: true }

        // Live Disk I/O Activity Bars
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            RowLayout {
                Layout.fillWidth: true

                StyledText {
                    text: "DISK I/O"
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: root.theme.textMuted
                }

                Item { Layout.fillWidth: true }

                StyledText {
                    text: "LIVE"
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: 12
                    color: root.theme.accentSecondary
                }
            }

            Row {
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                spacing: 3

                Repeater {
                    model: root.ioLevels

                    delegate: Item {
                        id: ioBarItem
                        required property real modelData
                        required property int index
                        width: Math.max(3, (parent.width - (root.ioLevels.length - 1) * 3) / root.ioLevels.length)
                        height: parent.height

                        Rectangle {
                            anchors {
                                bottom: parent.bottom
                                left: parent.left
                                right: parent.right
                            }
                            height: Math.max(3, parent.height * Math.min(1.0, Math.max(0.08, ioBarItem.modelData)))
                            radius: 1.5
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: root.theme.accentSecondary }
                                GradientStop { position: 0.45; color: root.theme.borderMagenta }
                                GradientStop { position: 1.0; color: root.theme.borderViolet }
                            }

                            Behavior on height {
                                NumberAnimation {
                                    duration: 180
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
