pragma ComponentBehavior: Bound

import "../../core"
import "../../core/models"
import "../../core/functions"
import "../../components"
import "../../services"
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

/**
 * Reusable Launcher Result Card (ListView reuseItems-compatible).
 * Features razor-sharp typography, matched glyph highlighting,
 * horizontally deploying quick-action winglets when active, and
 * triggerLaunchFlash() photon streak for Afterburner Payload Fire.
 */
Item {
    id: root

    required property var theme
    property var entry: null
    property string query: ""
    property bool isCurrent: ListView.isCurrentItem

    signal activated()
    signal selectedRequested()
    signal actionTriggered(int idx)

    readonly property bool selected: isCurrent || rowHover.containsMouse
    property real launchScale: 1.0
    property real streakPos: -0.2

    function triggerLaunchFlash() {
        launchAnim.restart();
    }

    ParallelAnimation {
        id: launchAnim
        SequentialAnimation {
            NumberAnimation { target: root; property: "launchScale"; to: 0.94; duration: 48; easing.type: Easing.InQuad }
            NumberAnimation { target: root; property: "launchScale"; to: 1.0; duration: 80; easing.type: Easing.OutQuad }
        }
        NumberAnimation {
            target: root
            property: "streakPos"
            from: -0.15
            to: 1.15
            duration: 140
            easing.type: Easing.OutQuad
            onFinished: root.streakPos = -0.2
        }
    }

    function escapeHtml(s) {
        return StringUtils.escapeHtml(s || "");
    }

    function highlightName(content, q) {
        if (!content) return "";
        if (!q || q.length === 0 || entry?.fontType === LauncherSearchResult.FontType.Monospace) {
            return escapeHtml(content);
        }
        const cLow = content.toLowerCase();
        const qLow = q.toLowerCase();
        let out = "";
        let last = 0;
        let qi = 0;
        for (let i = 0; i < content.length && qi < qLow.length; i++) {
            if (cLow[i] === qLow[qi]) {
                if (i > last) out += escapeHtml(content.slice(last, i));
                out += `<u><font color="${root.theme.accentBright}">${escapeHtml(content[i])}</font></u>`;
                last = i + 1;
                qi++;
            }
        }
        if (last < content.length) out += escapeHtml(content.slice(last));
        return out;
    }

    implicitHeight: 62
    scale: root.launchScale

    // Chamfered Card Frame
    Rectangle {
        id: cardBg
        anchors.fill: parent
        anchors.margins: 2
        radius: 8
        color: root.selected ? root.theme.cardFocusBg : root.theme.cardBg
        border.width: 1.0
        border.color: root.isCurrent
            ? ColorUtils.applyAlpha(root.theme.borderBright, 0.35)
            : (rowHover.containsMouse ? root.theme.borderStrong : root.theme.borderSoft)
        clip: true

        Behavior on color { ColorAnimation { duration: 110 } }
        Behavior on border.color { ColorAnimation { duration: 110 } }

        // Amber photon streak across row on Enter payload fire
        Rectangle {
            visible: root.streakPos > -0.1 && root.streakPos < 1.1
            y: 0
            height: parent.height
            width: 110
            x: root.streakPos * parent.width - width * 0.5
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.5; color: ColorUtils.applyAlpha("#ffffff", 0.72) }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }

        // Row interaction background
        MouseArea {
            id: rowHover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.selectedRequested()
            onClicked: root.activated()
        }

        RowLayout {
            anchors {
                fill: parent
                leftMargin: 14
                rightMargin: 12
            }
            spacing: 12

            // Icon (System App Icon / Material Symbol / Emoji Text)
            Item {
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                Layout.alignment: Qt.AlignVCenter

                IconImage {
                    visible: root.entry?.iconType === LauncherSearchResult.IconType.System
                    anchors.centerIn: parent
                    width: 34
                    height: 34
                    source: root.entry?.iconType === LauncherSearchResult.IconType.System
                        ? Quickshell.iconPath(root.entry?.iconName || "", "application-x-executable")
                        : ""
                }

                MaterialSymbol {
                    visible: root.entry?.iconType === LauncherSearchResult.IconType.Material
                    anchors.centerIn: parent
                    text: root.entry?.iconName || "apps"
                    iconSize: 28
                    color: root.isCurrent ? root.theme.accentBright : root.theme.accent
                }

                Text {
                    visible: root.entry?.iconType === LauncherSearchResult.IconType.Text
                    anchors.centerIn: parent
                    text: root.entry?.iconName || ""
                    font.pixelSize: 26
                }
            }

            // Title + Comment
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    textFormat: Text.StyledText
                    elide: Text.ElideRight
                    text: root.highlightName(root.entry?.name || "", root.query)
                    font.family: root.entry?.fontType === LauncherSearchResult.FontType.Monospace
                        ? root.theme.monoFont
                        : root.theme.uiFont
                    font.pixelSize: 15
                    font.weight: root.isCurrent ? Font.Bold : Font.DemiBold
                    color: root.theme.textPrimary
                }

                Text {
                    Layout.fillWidth: true
                    visible: (root.entry?.comment || "").length > 0 || (root.entry?.type || "").length > 0
                    elide: Text.ElideRight
                    text: (root.entry?.comment || "").length > 0
                        ? root.entry.comment
                        : (root.entry?.type || "")
                    font.family: root.theme.uiFont
                    font.pixelSize: 12
                    color: root.isCurrent ? root.theme.textSecondary : root.theme.textMuted
                }
            }

            // Deploying Quick-Action Winglets on focused card (F1..F4 clickable)
            Item {
                id: wingletsRow
                Layout.alignment: Qt.AlignVCenter
                visible: root.isCurrent && (root.entry?.actions?.length ?? 0) > 0
                clip: true
                Layout.preferredWidth: visible ? wingletInner.implicitWidth : 0
                Layout.preferredHeight: wingletInner.implicitHeight

                Behavior on Layout.preferredWidth {
                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                }

                Row {
                    id: wingletInner
                    spacing: 5
                    Repeater {
                        model: root.isCurrent ? (root.entry?.actions ?? []).slice(0, 4) : []
                        delegate: Rectangle {
                            id: actionChip
                            required property var modelData
                            required property int index

                            implicitWidth: chipContent.implicitWidth + 12
                            implicitHeight: 26
                            radius: 5
                            color: actMouse.containsMouse ? root.theme.accent : root.theme.chipBg
                            border.width: 1
                            border.color: actMouse.containsMouse ? root.theme.borderBright : root.theme.borderSoft

                            Row {
                                id: chipContent
                                anchors.centerIn: parent
                                spacing: 4
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: `F${actionChip.index + 1}`
                                    font.family: root.theme.monoFont
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                    color: actMouse.containsMouse ? root.theme.accentFg : root.theme.accentBright
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: actionChip.modelData.name
                                    font.family: root.theme.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: actMouse.containsMouse ? root.theme.accentFg : root.theme.textPrimary
                                }
                            }

                            MouseArea {
                                id: actMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.actionTriggered(actionChip.index)
                            }
                        }
                    }
                }
            }

            // Simple verb pill when entry has no sub-actions (Math / Web / Emoji)
            Rectangle {
                visible: root.isCurrent && (root.entry?.actions?.length ?? 0) === 0 && (root.entry?.verb || "") !== ""
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: verbTxt.implicitWidth + 14
                implicitHeight: 24
                radius: 5
                color: root.theme.chipBg
                border.width: 1
                border.color: root.theme.borderSoft
                Text {
                    id: verbTxt
                    anchors.centerIn: parent
                    text: `[ Enter · ${root.entry?.verb || ""} ]`
                    font.family: root.theme.monoFont
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: root.theme.accentBright
                }
            }
        }
    }
}
