pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import "../../components"
import "../../services"
import QtQuick
import QtQuick.Layouts

/**
 * Right-column Clipboard Inspector Pane (~42%):
 * Renders high-resolution image previews, syntax-monospace code blocks, URL details,
 * live color swatches, plus copied timestamp & format telemetry at bottom.
 */
Item {
    id: root

    required property var theme
    property string rawEntry: ""
    property bool blurImage: false

    signal copyRequested()
    signal deleteRequested()

    readonly property var meta: rawEntry ? Cliphist.classifyEntry(rawEntry) : null
    readonly property string itemType: meta?.type ?? ""
    readonly property string entryId: meta?.id ?? ""
    readonly property string decodedImgUrl: (itemType === "image" && entryId)
        ? (Cliphist.decodedImages[entryId] ?? "")
        : ""
    readonly property string fullTextBody: {
        if (!rawEntry || itemType === "image") return "";
        if (Cliphist.activeDecodedTextId === entryId && Cliphist.activeDecodedText.length > 0)
            return Cliphist.activeDecodedText;
        return Cliphist.entryBody(rawEntry);
    }
    readonly property string timestampLine: entryId ? Cliphist.formatCopiedTimestamp(entryId) : ""

    onRawEntryChanged: {
        if (!rawEntry) return;
        if (itemType === "image") {
            Cliphist.requestImageDecode(rawEntry);
        } else {
            Cliphist.requestTextDecode(rawEntry);
        }
    }

    ColumnLayout {
        anchors {
            fill: parent
            margins: 16
        }
        spacing: 12

        // Empty state
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !root.rawEntry

            Column {
                anchors.centerIn: parent
                spacing: 8
                MaterialSymbol {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "content_paste_off"
                    iconSize: 34
                    color: root.theme.textMuted
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Translation.tr("NO ENTRY SELECTED")
                    font.family: root.theme.monoFont
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: root.theme.textSecondary
                }
            }
        }

        // 1. IMAGE Inspector
        Rectangle {
            visible: root.rawEntry !== "" && root.itemType === "image"
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 8
            color: "#3605070a"
            border.width: 1
            border.color: root.theme.borderSoft
            clip: true

            Image {
                id: fullImg
                anchors.fill: parent
                anchors.margins: 8
                source: root.blurImage ? "" : root.decodedImgUrl
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: true
                smooth: true
            }

            Column {
                anchors.centerIn: parent
                spacing: 6
                visible: root.blurImage || fullImg.status !== Image.Ready
                MaterialSymbol {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.blurImage ? "visibility_off" : "hourglass_top"
                    iconSize: 32
                    color: root.theme.accentBright
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.blurImage
                        ? Translation.tr("WORK SAFETY BLUR ACTIVE")
                        : Translation.tr("DECODING IMAGE...")
                    font.family: root.theme.monoFont
                    font.pixelSize: 11
                    color: root.theme.textMuted
                }
            }
        }

        // 2. COLOR Inspector
        Item {
            visible: root.rawEntry !== "" && root.itemType === "color" && root.meta?.colorInfo !== null
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                anchors.centerIn: parent
                width: Math.min(parent.width, 320)
                spacing: 14

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 140
                    radius: 10
                    color: root.meta?.colorInfo?.css ?? "transparent"
                    border.width: 1.5
                    border.color: ColorUtils.applyAlpha("#ffffff", 0.35)
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: colorInfoCol.implicitHeight + 20
                    radius: 8
                    color: root.theme.cardBg
                    border.width: 1
                    border.color: root.theme.borderSoft

                    ColumnLayout {
                        id: colorInfoCol
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: (root.meta?.colorInfo?.hex ?? "").toUpperCase()
                            font.family: root.theme.monoFont
                            font.pixelSize: 18
                            font.weight: Font.Bold
                            color: root.theme.textPrimary
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: root.meta?.colorInfo?.rgbLabel ?? ""
                            font.family: root.theme.monoFont
                            font.pixelSize: 12
                            color: root.theme.textSecondary
                        }
                    }
                }
            }
        }

        // 3. URL Inspector
        Item {
            visible: root.rawEntry !== "" && root.itemType === "url"
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                anchors.centerIn: parent
                width: parent.width
                spacing: 12

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: 54
                    implicitHeight: 54
                    radius: 12
                    color: ColorUtils.applyAlpha("#9bb4ff", 0.14)
                    border.width: 1
                    border.color: ColorUtils.applyAlpha("#9bb4ff", 0.45)

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "public"
                        iconSize: 28
                        color: "#9bb4ff"
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: (root.meta?.urlHost ?? "").toUpperCase()
                    font.family: root.theme.monoFont
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: root.theme.accentBright
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: Math.min(180, urlTextPreview.implicitHeight + 24)
                    radius: 8
                    color: root.theme.cardBg
                    border.width: 1
                    border.color: root.theme.borderSoft
                    clip: true

                    Text {
                        id: urlTextPreview
                        anchors {
                            fill: parent
                            margins: 12
                        }
                        textFormat: Text.PlainText
                        text: root.fullTextBody.trim()
                        wrapMode: Text.WrapAnywhere
                        font.family: root.theme.monoFont
                        font.pixelSize: 12
                        color: root.theme.textPrimary
                    }
                }

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: openUrlRow.implicitWidth + 24
                    implicitHeight: 30
                    radius: 6
                    color: openUrlMouse.containsMouse ? root.theme.accent : root.theme.chipBg
                    border.width: 1
                    border.color: openUrlMouse.containsMouse ? root.theme.borderBright : root.theme.borderSoft

                    Row {
                        id: openUrlRow
                        anchors.centerIn: parent
                        spacing: 6
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "open_in_new"
                            iconSize: 14
                            color: openUrlMouse.containsMouse ? root.theme.accentFg : root.theme.accentBright
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Translation.tr("OPEN URL")
                            font.family: root.theme.monoFont
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: openUrlMouse.containsMouse ? root.theme.accentFg : root.theme.textPrimary
                        }
                    }

                    MouseArea {
                        id: openUrlMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Qt.openUrlExternally(root.fullTextBody.trim())
                    }
                }
            }
        }

        // 4. CODE & TEXT Inspector (scrollable full decoded preview)
        Rectangle {
            visible: root.rawEntry !== "" && (root.itemType === "code" || root.itemType === "text")
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 8
            color: "#3605070a"
            border.width: 1
            border.color: root.theme.borderSoft
            clip: true

            Flickable {
                anchors {
                    fill: parent
                    margins: 12
                }
                contentWidth: width
                contentHeight: previewBodyTxt.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                TextEdit {
                    id: previewBodyTxt
                    width: parent.width
                    readOnly: true
                    selectByMouse: true
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                    text: root.fullTextBody
                    font.family: root.itemType === "code" ? root.theme.monoFont : root.theme.uiFont
                    font.pixelSize: root.itemType === "code" ? 12 : 13
                    color: root.itemType === "code" ? "#bce3ff" : root.theme.textPrimary
                    selectionColor: root.theme.accent
                    selectedTextColor: root.theme.accentFg
                }
            }
        }

        // Bottom Telemetry & Timestamp Metadata Readout
        ColumnLayout {
            visible: root.rawEntry !== ""
            Layout.fillWidth: true
            spacing: 3

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: root.theme.dividerColor
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: 4
                elide: Text.ElideRight
                text: root.timestampLine !== ""
                    ? root.timestampLine
                    : `ENTRY #${root.entryId} · ${Translation.tr("PRE-SESSION HISTORY")}`
                font.family: root.theme.monoFont
                font.pixelSize: 11
                color: root.timestampLine !== "" ? root.theme.accentBright : root.theme.textMuted
            }

            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: {
                    if (!root.meta) return "";
                    if (root.itemType === "image") {
                        return [
                            root.meta.dimensions,
                            root.meta.format,
                            root.meta.sizeLabel,
                            `cliphist-decode/${root.entryId}`
                        ].filter(Boolean).join(" · ");
                    }
                    const lines = root.fullTextBody ? root.fullTextBody.split("\n").length : 1;
                    const chars = root.fullTextBody ? root.fullTextBody.length : 0;
                    return `${lines} line${lines === 1 ? "" : "s"} · ${chars} chars · ${root.meta.format}`;
                }
                font.family: root.theme.monoFont
                font.pixelSize: 11
                color: root.theme.textSecondary
            }
        }
    }
}
