pragma ComponentBehavior: Bound

import "../services"
import "../core"
import "../core/functions"
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications

/**
 * Option A Notification Message Row / Sub-Card
 * Clean summary/body typography, zero right-edge clipping, immediate action chips
 * when server actions are present, and body click-to-focus signal forwarding.
 */
Item {
    id: root

    property var notificationObject
    property bool expanded: false
    property bool onlyNotification: false

    signal itemActivated(var notif)
    signal dismissRequested()

    readonly property bool isCritical: notificationObject?.urgency === NotificationUrgency.Critical
        || String(notificationObject?.urgency ?? "") === NotificationUrgency.Critical.toString()
        || String(notificationObject?.urgency ?? "").toLowerCase() === "critical"
    readonly property color accentCol: isCritical ? Appearance.semantic.destructive : Appearance.semantic.primary
    readonly property bool showActionRow: Boolean(
        notificationObject && (
            (notificationObject.actions && notificationObject.actions.length > 0) ||
            (root.expanded && (root.onlyNotification || !root.onlyNotification))
        )
    )

    readonly property string rawBody: String(notificationObject?.body ?? "").trim()
    readonly property string compactBody: {
        if (!rawBody) return "";
        const processed = NotificationUtils.processNotificationBody(
            rawBody,
            notificationObject?.appName || notificationObject?.summary || ""
        );
        return processed.replace(/\r?\n+/g, " • ");
    }
    readonly property string richBody: {
        if (!rawBody) return "";
        const processed = NotificationUtils.processNotificationBody(
            rawBody,
            notificationObject?.appName || notificationObject?.summary || ""
        );
        return processed.replace(/\r?\n/g, "<br/>");
    }

    implicitHeight: cardContainer.implicitHeight

    Rectangle {
        id: cardContainer
        width: parent.width
        implicitHeight: bodyCol.implicitHeight + (root.onlyNotification ? 0 : 14)
        radius: root.onlyNotification ? 0 : 7
        color: root.onlyNotification
            ? "transparent"
            : (itemMouse.containsMouse
                ? ColorUtils.applyAlpha(root.accentCol, 0.14)
                : ColorUtils.applyAlpha(Appearance.semantic.surfaceSecondary, 0.62))
        border.width: root.onlyNotification ? 0 : 1
        border.color: root.onlyNotification
            ? "transparent"
            : ColorUtils.applyAlpha(root.accentCol, itemMouse.containsMouse ? 0.55 : 0.22)

        Behavior on implicitHeight { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 120 } }

        // Sub-card click handler (for grouped items; disabled over hyperlinks)
        MouseArea {
            id: itemMouse
            anchors.fill: parent
            enabled: !root.onlyNotification && expandedBodyText.hoveredLink === ""
            hoverEnabled: !root.onlyNotification
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: mouse => {
                if (mouse.button === Qt.MiddleButton) {
                    if (root.notificationObject) {
                        Notifications.discardNotification(root.notificationObject.notificationId);
                    } else {
                        root.dismissRequested();
                    }
                } else if (mouse.button === Qt.LeftButton) {
                    root.itemActivated(root.notificationObject);
                }
            }
        }

        ColumnLayout {
            id: bodyCol
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: root.onlyNotification ? 0 : 8
            }
            spacing: 4

            // Summary headline row (with optional right thumbnail inside expanded groups)
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                // Tiny left status pip inside multi-notification groups
                Rectangle {
                    visible: !root.onlyNotification
                    Layout.preferredWidth: 3
                    Layout.preferredHeight: 14
                    Layout.alignment: Qt.AlignVCenter
                    radius: 1.5
                    color: root.accentCol
                }

                StyledText {
                    id: summaryLabel
                    Layout.fillWidth: true
                    visible: String(root.notificationObject?.summary ?? "").trim() !== ""
                    text: root.notificationObject?.summary ?? ""
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Appearance.semantic.textPrimary
                    wrapMode: root.expanded ? Text.Wrap : Text.NoWrap
                    maximumLineCount: root.expanded ? 3 : 1
                    elide: Text.ElideRight
                }
            }

            // Collapsed 1-2 line preview body
            StyledText {
                id: collapsedBodyText
                visible: !root.expanded && root.compactBody !== ""
                Layout.fillWidth: true
                text: root.compactBody
                font.pixelSize: 13
                color: Appearance.semantic.textSecondary
                wrapMode: Text.Wrap
                maximumLineCount: root.onlyNotification ? 3 : 1
                elide: Text.ElideRight
                textFormat: Text.StyledText
            }

            // Expanded rich body + hyperlinks
            StyledText {
                id: expandedBodyText
                visible: root.expanded && root.richBody !== ""
                Layout.fillWidth: true
                text: root.richBody
                font.pixelSize: 13
                color: Appearance.semantic.textSecondary
                wrapMode: Text.Wrap
                elide: Text.ElideRight
                textFormat: Text.RichText

                onLinkActivated: link => {
                    Qt.openUrlExternally(link);
                    GlobalStates.sidebarRightOpen = false;
                }
                PointingHandLinkHover {}
            }

            // Expanded artwork preview inside grouped notifications
            RowLayout {
                visible: root.expanded && !root.onlyNotification && String(root.notificationObject?.image ?? "") !== ""
                Layout.fillWidth: true
                Layout.topMargin: 2

                NotificationAppIcon {
                    emblemSize: 44
                    image: root.notificationObject?.image ?? ""
                    appIcon: root.notificationObject?.appIcon ?? ""
                    appName: root.notificationObject?.appName ?? ""
                    desktopEntry: root.notificationObject?.desktopEntry ?? ""
                    urgency: root.isCritical ? NotificationUrgency.Critical : NotificationUrgency.Normal
                }
            }

            // Quick Actions Row (app actions shown immediately; Copy/Close shown when expanded)
            Flow {
                visible: root.showActionRow
                Layout.fillWidth: true
                Layout.topMargin: 4
                spacing: 6

                Repeater {
                    model: root.notificationObject?.actions ?? []
                    delegate: NotificationActionButton {
                        required property var modelData
                        buttonText: modelData.text || ""
                        urgency: root.notificationObject?.urgency ?? NotificationUrgency.Normal.toString()
                        onClicked: {
                            if (root.notificationObject) {
                                Notifications.attemptInvokeAction(root.notificationObject.notificationId, modelData.identifier);
                            }
                        }
                    }
                }

                NotificationActionButton {
                    visible: root.expanded && root.rawBody !== ""
                    iconName: copyResetTimer.running ? "check" : "content_copy"
                    buttonText: copyResetTimer.running ? "COPIED" : "COPY"
                    urgency: root.notificationObject?.urgency ?? NotificationUrgency.Normal.toString()
                    onClicked: {
                        Quickshell.clipboardText = root.rawBody;
                        Quickshell.execDetached(["wl-copy", root.rawBody]);
                        copyResetTimer.restart();
                    }

                    Timer {
                        id: copyResetTimer
                        interval: 1300
                        repeat: false
                    }
                }

                NotificationActionButton {
                    visible: root.expanded
                    iconName: "close"
                    buttonText: "DISMISS"
                    danger: true
                    urgency: root.notificationObject?.urgency ?? NotificationUrgency.Normal.toString()
                    onClicked: {
                        if (!root.onlyNotification && root.notificationObject) {
                            Notifications.discardNotification(root.notificationObject.notificationId);
                        } else {
                            root.dismissRequested();
                        }
                    }
                }
            }
        }
    }
}
