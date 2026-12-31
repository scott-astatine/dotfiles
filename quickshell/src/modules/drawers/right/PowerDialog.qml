pragma ComponentBehavior: Bound

import "../../../components"
import "../../../core"
import "../../../core/functions"
import "../../../services"
import "../../fileExplorer"
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects

Item {
    id: root
    required property var theme

    property bool shown: false
    required property Item backdropSource
    signal dismiss()

    anchors.fill: parent
    visible: shown || opacity > 0.01
    enabled: shown
    opacity: shown ? 1 : 0
    z: 20

    Behavior on opacity {
        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
    }

    onShownChanged: {
        if (shown) Qt.callLater(focusFirstAction);
    }

    function close() {
        root.dismiss();
    }

    function focusFirstAction() {
        sessionLock.forceActiveFocus();
    }

    // Outside clicks dismiss; the rest of the sidebar stays visually unchanged.
    MouseArea {
        anchors.fill: parent
        onClicked: root.close()
    }

    // Sample only the sidebar content beneath the dialog, never its controls.
    ShaderEffectSource {
        id: backdrop
        sourceItem: root.backdropSource
        sourceRect: Qt.rect(sessionPanel.x + 12, sessionPanel.y + 12,
                            Math.max(0, sessionPanel.width - 24),
                            Math.max(0, sessionPanel.height - 24))
        textureSize: Qt.size(Math.max(1, sourceRect.width), Math.max(1, sourceRect.height))
        live: root.shown
        hideSource: false
        visible: false
    }

    Item {
        x: sessionPanel.x + 12
        y: sessionPanel.y + 12
        width: Math.max(0, sessionPanel.width - 24)
        height: Math.max(0, sessionPanel.height - 24)
        clip: true

        MultiEffect {
            anchors.fill: parent
            source: backdrop
            blurEnabled: true
            blurMax: 12
            blur: 0.35
            autoPaddingEnabled: false
        }
    }

    ChamferedFrame {
        id: sessionPanel
        anchors.centerIn: parent
        width: Math.max(0, Math.min(420, parent.width - 36))
        height: panelContent.implicitHeight + 36
        theme: root.theme
        expandedGlass: true
        chamfer: 12
        borderWidth: 1.3
        scale: root.shown ? 1.0 : 0.96

        Behavior on scale {
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }

        MouseArea {
            anchors.fill: parent
        }

        ColumnLayout {
            id: panelContent
            anchors.fill: parent
            anchors.margins: 16
            spacing: 11

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                MaterialSymbol {
                    text: "power_settings_new"
                    iconSize: 20
                    color: root.theme.accentPrimary
                }

                Text {
                    Layout.fillWidth: true
                    text: Translation.tr("POWER")
                    font.family: root.theme.monoFont
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: root.theme.textPrimary
                }

                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 6
                    color: closeMouse.containsMouse ? root.theme.dangerBg : root.theme.cardBg
                    border.width: 1
                    border.color: closeMouse.containsMouse ? root.theme.dangerColor : root.theme.cardBorder

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "close"
                        iconSize: 16
                        color: closeMouse.containsMouse ? root.theme.dangerColor : root.theme.textSecondary
                    }

                    MouseArea {
                        id: closeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.close()
                    }
                }
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 7
                rowSpacing: 7

                ActionTile {
                    id: sessionLock
                    Layout.fillWidth: true
                    actionIcon: "lock"
                    actionLabel: Translation.tr("Lock")
                    KeyNavigation.right: sessionSleep
                    KeyNavigation.down: sessionReboot
                    onActivated: {
                        Session.lock();
                        root.close();
                    }
                }

                ActionTile {
                    id: sessionSleep
                    Layout.fillWidth: true
                    actionIcon: "dark_mode"
                    actionLabel: Translation.tr("Sleep")
                    KeyNavigation.left: sessionLock
                    KeyNavigation.down: sessionShutdown
                    onActivated: {
                        Session.suspend();
                        root.close();
                    }
                }

                ActionTile {
                    id: sessionReboot
                    Layout.fillWidth: true
                    actionIcon: "restart_alt"
                    actionLabel: Translation.tr("Reboot")
                    KeyNavigation.up: sessionLock
                    KeyNavigation.right: sessionShutdown
                    onActivated: {
                        Session.reboot();
                        root.close();
                    }
                }

                ActionTile {
                    id: sessionShutdown
                    Layout.fillWidth: true
                    actionIcon: "power_settings_new"
                    actionLabel: Translation.tr("Shut down")
                    destructive: true
                    KeyNavigation.up: sessionSleep
                    KeyNavigation.left: sessionReboot
                    onActivated: {
                        Session.poweroff();
                        root.close();
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 5

                WarningBanner {
                    Layout.fillWidth: true
                    visible: SessionWarnings.downloadRunning
                    warningText: Translation.tr("A download may still be running. Check Downloads before shutting down.")
                }

                WarningBanner {
                    Layout.fillWidth: true
                    visible: SessionWarnings.packageManagerRunning
                    warningText: Translation.tr("A package manager is still running.")
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: Translation.tr("ARROWS  ·  ENTER  ·  ESC")
                font.family: root.theme.monoFont
                font.pixelSize: 9
                color: root.theme.textMuted
            }
        }
    }

    component WarningBanner: Rectangle {
        id: banner
        property string warningText: ""

        implicitHeight: warningLabel.implicitHeight + 12
        radius: 5
        color: root.theme.dangerBg
        border.width: 1
        border.color: ColorUtils.applyAlpha(root.theme.dangerColor, 0.55)

        Text {
            id: warningLabel
            anchors.fill: parent
            anchors.margins: 6
            text: banner.warningText
            wrapMode: Text.WordWrap
            font.family: root.theme.uiFont
            font.pixelSize: 11
            color: root.theme.textPrimary
        }
    }

    component ActionTile: Rectangle {
        id: tile
        signal activated()
        property string actionIcon: ""
        property string actionLabel: ""
        property bool destructive: false

        readonly property color actionAccent: destructive ? root.theme.dangerColor : root.theme.accentPrimary

        implicitHeight: 54
        radius: 6
        focus: true
        activeFocusOnTab: true
        color: activeFocus
            ? ColorUtils.applyAlpha(actionAccent, 0.2)
            : (tileMouse.containsMouse ? root.theme.hoverRowBg : root.theme.floatingBg)
        border.width: activeFocus || tileMouse.containsMouse ? 1.2 : 1
        border.color: activeFocus || tileMouse.containsMouse
            ? ColorUtils.applyAlpha(actionAccent, 0.78)
            : root.theme.cardBorder

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 8

            MaterialSymbol {
                text: tile.actionIcon
                iconSize: 18
                color: tile.actionAccent
            }

            Text {
                Layout.fillWidth: true
                text: tile.actionLabel
                font.family: root.theme.uiFont
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: root.theme.textPrimary
            }

            Text {
                text: "↵"
                font.family: root.theme.monoFont
                font.pixelSize: 11
                color: tile.actionAccent
                visible: tile.activeFocus
            }
        }

        MouseArea {
            id: tileMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: tile.forceActiveFocus()
            onClicked: tile.activated()
        }

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                root.close();
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                tile.activated();
                event.accepted = true;
            }
        }
    }
}
