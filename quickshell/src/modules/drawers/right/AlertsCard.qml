pragma ComponentBehavior: Bound

import "../../../core"
import "../../../core/functions"
import "../../../components"
import "../../../services"
import "../../fileExplorer"
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

/**
 * Floating Lower-Right Alerts / Notifications Feed:
 *   Header: ALERTS // [count] + CLEAR ALL
 *   Cards : Circular app icon, AppName · time ago, summary + body on left,
 *           stacked [Action] + × and optional thumbnail cleanly on right.
 */
ChamferedFrame {
    id: root
    chamfer: 14
    borderWidth: focusedPane ? 1.8 : 1.3
    property bool focusedPane: false
    property int selectedIndex: 0

    readonly property var alertList: Notifications.list

    onAlertListChanged: {
        if (alertList.length === 0) selectedIndex = 0;
        else if (selectedIndex >= alertList.length) selectedIndex = alertList.length - 1;
    }

    function resolveIconSource(appIcon, appName) {
        if (appIcon && appIcon.length > 0 && !appIcon.startsWith("image://")) {
            const p = Quickshell.iconPath(appIcon, "");
            if (p && !p.includes("image-missing") && !p.includes("application-x-executable")) return p;
        }
        return "";
    }

    function moveSelection(delta) {
        if (alertList.length === 0) return;
        selectedIndex = Math.max(0, Math.min(alertList.length - 1, selectedIndex + delta));
        alertListView.positionViewAtIndex(selectedIndex, ListView.Contain);
    }

    function invokeSelectedAction() {
        if (alertList.length === 0) return;
        const n = alertList[Math.max(0, Math.min(alertList.length - 1, selectedIndex))];
        if (n && n.actions && n.actions.length > 0) {
            Notifications.attemptInvokeAction(n.notificationId, n.actions[0].identifier);
        }
    }

    function dismissSelected() {
        if (alertList.length === 0) return;
        const idx = Math.max(0, Math.min(alertList.length - 1, selectedIndex));
        const n = alertList[idx];
        if (n) Notifications.discardNotification(n.notificationId);
    }

    function clearAll() {
        Notifications.discardAllNotifications();
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 8

        // Alerts Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: `ALERTS // [${root.alertList.length}]`
                font.family: root.theme.monoFont
                font.pixelSize: 13
                font.weight: Font.Bold
                color: root.theme.accentPrimary
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                Layout.preferredWidth: clearTxt.implicitWidth + 16
                Layout.preferredHeight: 24
                radius: 5
                opacity: root.alertList.length > 0 ? 1.0 : 0.45
                color: clearMouse.containsMouse ? root.theme.dangerBg : root.theme.floatingBg
                border.width: 1
                border.color: clearMouse.containsMouse ? root.theme.dangerColor : root.theme.cardBorder

                Text {
                    id: clearTxt
                    anchors.centerIn: parent
                    text: "CLEAR ALL"
                    font.family: root.theme.monoFont
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: clearMouse.containsMouse ? root.theme.dangerColor : root.theme.textSecondary
                }

                MouseArea {
                    id: clearMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.alertList.length > 0
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.clearAll()
                }
            }
        }

        // Scrollable Notifications List
        ListView {
            id: alertListView
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 7
            model: root.alertList

            delegate: Rectangle {
                id: alertCard
                required property var modelData
                required property int index

                readonly property bool isSelected: root.focusedPane && index === root.selectedIndex
                readonly property bool isUrgent: modelData?.urgency === "critical" || modelData?.urgency === "2"
                readonly property bool hasPrimaryAction: modelData?.actions && modelData.actions.length > 0
                readonly property string cleanBody: NotificationUtils.processNotificationBody(modelData?.body ?? "", modelData?.appName ?? "")
                readonly property string resolvedAppIcon: root.resolveIconSource(modelData?.appIcon ?? "", modelData?.appName ?? "")
                readonly property string validThumbSource: {
                    const img = String(modelData?.image ?? "");
                    if (!img) return "";
                    if (img.startsWith("image://qsimage/") && !modelData?.notification) return "";
                    return img;
                }

                width: alertListView.width
                implicitHeight: Math.max(66, bodyRow.implicitHeight + 16)
                radius: 9
                color: isSelected
                    ? root.theme.pillBg
                    : (cardHover.containsMouse ? root.theme.hoverRowBg : root.theme.floatingBg)
                border.width: 1
                border.color: isUrgent
                    ? root.theme.dangerColor
                    : (isSelected ? root.theme.accentPrimary : root.theme.cardBorder)

                RowLayout {
                    id: bodyRow
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 10

                    // Circular App Icon Badge
                    Rectangle {
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                        Layout.alignment: Qt.AlignVCenter
                        radius: 17
                        color: ColorUtils.applyAlpha(root.theme.accentPrimary, 0.14)
                        border.width: 1
                        border.color: ColorUtils.applyAlpha(root.theme.accentPrimary, 0.36)

                        IconImage {
                            anchors.centerIn: parent
                            implicitSize: 20
                            asynchronous: true
                            visible: alertCard.resolvedAppIcon !== ""
                            source: alertCard.resolvedAppIcon
                        }

                        MaterialSymbol {
                            anchors.centerIn: parent
                            visible: alertCard.resolvedAppIcon === ""
                            text: NotificationUtils.findSuitableMaterialSymbol(
                                `${alertCard.modelData?.appName ?? ""} ${alertCard.modelData?.summary ?? ""}`
                            )
                            iconSize: 18
                            color: root.theme.accentPrimary
                        }
                    }

                    // Center Text Block (App · time, summary, body)
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            text: {
                                const app = alertCard.modelData?.appName || Translation.tr("System");
                                const rel = NotificationUtils.getFriendlyNotifTimeString(alertCard.modelData?.time);
                                return rel ? `${app} · ${rel}` : app;
                            }
                            font.family: root.theme.monoFont
                            font.pixelSize: 11
                            color: root.theme.textSecondary
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: alertCard.modelData?.summary || ""
                            font.family: root.theme.uiFont
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            color: root.theme.textPrimary
                            elide: Text.ElideRight
                            visible: text.length > 0
                        }

                        Text {
                            Layout.fillWidth: true
                            text: alertCard.cleanBody
                            font.family: root.theme.uiFont
                            font.pixelSize: 11
                            color: root.theme.textSecondary
                            maximumLineCount: 2
                            wrapMode: Text.WordWrap
                            elide: Text.ElideRight
                            visible: text.length > 0
                        }
                    }

                    // Right Controls + Thumbnail Stack
                    ColumnLayout {
                        Layout.alignment: Qt.AlignTop | Qt.AlignRight
                        spacing: 5

                        RowLayout {
                            Layout.alignment: Qt.AlignRight
                            spacing: 4

                            Rectangle {
                                visible: alertCard.hasPrimaryAction
                                Layout.preferredWidth: actionTxt.implicitWidth + 12
                                Layout.preferredHeight: 20
                                radius: 5
                                color: actionMouse.containsMouse
                                    ? ColorUtils.applyAlpha(root.theme.accentPrimary, 0.28)
                                    : ColorUtils.applyAlpha(root.theme.accentPrimary, 0.14)
                                border.width: 1
                                border.color: ColorUtils.applyAlpha(root.theme.accentPrimary, 0.58)

                                Text {
                                    id: actionTxt
                                    anchors.centerIn: parent
                                    text: alertCard.hasPrimaryAction ? alertCard.modelData.actions[0].text : ""
                                    font.family: root.theme.monoFont
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                    color: root.theme.accentPrimary
                                }

                                MouseArea {
                                    id: actionMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const act = alertCard.modelData.actions[0];
                                        Notifications.attemptInvokeAction(alertCard.modelData.notificationId, act.identifier);
                                    }
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                radius: 4
                                color: dismissMouse.containsMouse ? root.theme.dangerBg : "transparent"

                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: "close"
                                    iconSize: 14
                                    color: dismissMouse.containsMouse ? root.theme.dangerColor : root.theme.textMuted
                                }

                                MouseArea {
                                    id: dismissMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Notifications.discardNotification(alertCard.modelData.notificationId)
                                }
                            }
                        }

                        Rectangle {
                            visible: notifThumb.status === Image.Ready && alertCard.validThumbSource !== ""
                            Layout.alignment: Qt.AlignRight
                            Layout.preferredWidth: 46
                            Layout.preferredHeight: 32
                            radius: 5
                            color: root.theme.cardBg
                            border.width: 1
                            border.color: root.theme.cardBorder
                            clip: true

                            Image {
                                id: notifThumb
                                anchors.fill: parent
                                source: alertCard.validThumbSource
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }
                        }
                    }
                }

                MouseArea {
                    id: cardHover
                    anchors.fill: parent
                    z: -1
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    onClicked: (mouse) => {
                        root.selectedIndex = alertCard.index;
                        if (mouse.button === Qt.MiddleButton) {
                            Notifications.discardNotification(alertCard.modelData.notificationId);
                        }
                    }
                }
            }

            // Empty State
            Column {
                anchors.centerIn: parent
                spacing: 6
                visible: root.alertList.length === 0

                MaterialSymbol {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "notifications_none"
                    iconSize: 32
                    color: root.theme.textMuted
                    opacity: 0.6
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Translation.tr("ZERO ALERTS // ALL CLEAR")
                    font.family: root.theme.monoFont
                    font.pixelSize: 12
                    color: root.theme.textMuted
                }
            }
        }
    }
}
