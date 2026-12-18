pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import "../../components"
import "../../services"
import QtQuick
import QtQuick.Layouts

/**
 * Reusable typed Clipboard History Row (`ListView` `reuseItems`-safe).
 * Renders specialized layouts for `image`, `code`, `url`, `color`, and `text`.
 */
Item {
    id: root

    required property var theme
    property string rawEntry: ""
    property bool isCurrent: ListView.isCurrentItem
    property bool isLatest: false
    property bool blurImage: false

    signal activated()
    signal selectedRequested()
    signal deleteRequested()

    readonly property var meta: Cliphist.classifyEntry(rawEntry)
    readonly property string itemType: meta?.type ?? "text"
    readonly property string entryId: meta?.id ?? ""
    readonly property string decodedImgUrl: (itemType === "image" && entryId)
        ? (Cliphist.decodedImages[entryId] ?? "")
        : ""
    readonly property bool selected: isCurrent || rowMouse.containsMouse

    onRawEntryChanged: {
        if (itemType === "image" && rawEntry)
            Cliphist.requestImageDecode(rawEntry);
    }

    implicitHeight: {
        if (itemType === "image") return 88;
        if (itemType === "code") return 92;
        if (itemType === "color") return 76;
        return 80;
    }

    Rectangle {
        id: cardBg
        anchors.fill: parent
        anchors.margins: 2
        radius: 8
        color: root.selected ? root.theme.cardFocusBg : root.theme.cardBg
        border.width: root.isCurrent ? 1.5 : 1.0
        border.color: root.isCurrent
            ? root.theme.accentBright
            : (rowMouse.containsMouse ? root.theme.borderStrong : root.theme.borderSoft)
        clip: true

        Behavior on color { ColorAnimation { duration: 100 } }
        Behavior on border.color { ColorAnimation { duration: 100 } }

        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.selectedRequested()
            onClicked: root.activated()
        }

        RowLayout {
            anchors {
                fill: parent
                leftMargin: 12
                rightMargin: 12
                topMargin: 8
                bottomMargin: 8
            }
            spacing: 12

            // Left Column: Type badge strip + content body + subtitle
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 4

                // Top badges row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    // Typed category badge (`IMAGE`, `</> CODE`, `URL`, `COLOR`, `TEXT`)
                    Rectangle {
                        implicitWidth: badgeRow.implicitWidth + 12
                        implicitHeight: 20
                        radius: 4
                        readonly property color badgeTone: {
                            switch (root.itemType) {
                            case "image": return root.theme.accentBright;
                            case "code": return "#7cc4fa";
                            case "url": return "#9bb4ff";
                            case "color": return "#6fe3c1";
                            default: return root.theme.textSecondary;
                            }
                        }
                        color: ColorUtils.applyAlpha(badgeTone, 0.16)
                        border.width: 1
                        border.color: ColorUtils.applyAlpha(badgeTone, 0.48)

                        Row {
                            id: badgeRow
                            anchors.centerIn: parent
                            spacing: 4
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: {
                                    switch (root.itemType) {
                                    case "image": return "image";
                                    case "code": return "code";
                                    case "url": return "link";
                                    case "color": return "palette";
                                    default: return "notes";
                                    }
                                }
                                iconSize: 12
                                color: parent.parent.badgeTone
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.meta?.badge ?? "TEXT"
                                font.family: root.theme.monoFont
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: parent.parent.badgeTone
                            }
                        }
                    }

                    // `[ ✓ CURRENT ]` pill on newest entry
                    Rectangle {
                        visible: root.isLatest
                        implicitWidth: currLbl.implicitWidth + 12
                        implicitHeight: 20
                        radius: 4
                        color: ColorUtils.applyAlpha("#4cd97b", 0.16)
                        border.width: 1
                        border.color: ColorUtils.applyAlpha("#4cd97b", 0.55)
                        Text {
                            id: currLbl
                            anchors.centerIn: parent
                            text: "✓ CURRENT"
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: "#7ff0a4"
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Right-aligned format / WL-COPY tag
                    Rectangle {
                        visible: root.itemType === "image" || (root.meta?.format ?? "") !== ""
                        implicitWidth: fmtLbl.implicitWidth + 10
                        implicitHeight: 18
                        radius: 4
                        color: root.theme.chipBg
                        border.width: 1
                        border.color: root.theme.borderSoft
                        Text {
                            id: fmtLbl
                            anchors.centerIn: parent
                            text: root.itemType === "image" && root.isLatest
                                ? "WL-COPY"
                                : (root.meta?.format ?? "UTF-8")
                            font.family: root.theme.monoFont
                            font.pixelSize: 9
                            font.weight: Font.Medium
                            color: root.theme.textSecondary
                        }
                    }
                }

                // Primary content display
                Text {
                    Layout.fillWidth: true
                    Layout.fillHeight: root.itemType === "code"
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    maximumLineCount: root.itemType === "code" ? 2 : 1
                    wrapMode: root.itemType === "code" ? Text.WrapAnywhere : Text.NoWrap
                    text: root.itemType === "color" && root.meta?.colorInfo
                        ? `${root.meta.colorInfo.hex}  ·  ${root.meta.colorInfo.rgbLabel}`
                        : (root.meta?.title ?? "").replace(/\s+/g, " ")
                    font.family: (root.itemType === "code" || root.itemType === "color" || root.itemType === "url")
                        ? root.theme.monoFont
                        : root.theme.uiFont
                    font.pixelSize: root.itemType === "code" ? 12 : 13
                    font.weight: Font.DemiBold
                    color: root.itemType === "code" ? "#9dd8ff" : root.theme.textPrimary
                }

                // Metadata subtitle (`1920x1080 · PNG · cliphist-decode/...` or `Lines: 4 · 128 chars`)
                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    text: root.meta?.subtitle ?? ""
                    font.family: root.theme.monoFont
                    font.pixelSize: 11
                    color: root.theme.textMuted
                }
            }

            // Right Visual Preview (Image Thumbnail or Live Color Swatch)
            Rectangle {
                visible: root.itemType === "image"
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 96
                implicitHeight: 58
                radius: 6
                color: "#22000000"
                border.width: 1
                border.color: root.isCurrent ? root.theme.borderBright : root.theme.borderSoft
                clip: true

                Image {
                    id: thumbImg
                    anchors.fill: parent
                    anchors.margins: 1
                    source: root.blurImage ? "" : root.decodedImgUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    smooth: true
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    visible: root.blurImage || thumbImg.status !== Image.Ready
                    text: root.blurImage ? "visibility_off" : "image"
                    iconSize: 20
                    color: root.theme.textMuted
                }
            }

            Rectangle {
                visible: root.itemType === "color" && root.meta?.colorInfo !== null
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 78
                implicitHeight: 30
                radius: 6
                color: root.meta?.colorInfo?.css ?? "transparent"
                border.width: 1
                border.color: ColorUtils.applyAlpha("#ffffff", 0.35)
            }

            // Copy target glyph button
            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 26
                implicitHeight: 26
                radius: 5
                color: copyBtnMouse.containsMouse ? root.theme.accent : "transparent"
                border.width: 1
                border.color: copyBtnMouse.containsMouse ? root.theme.borderBright : root.theme.borderSoft

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "content_copy"
                    iconSize: 14
                    color: copyBtnMouse.containsMouse ? root.theme.accentFg : root.theme.textSecondary
                }

                MouseArea {
                    id: copyBtnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.activated()
                }
            }
        }
    }
}
