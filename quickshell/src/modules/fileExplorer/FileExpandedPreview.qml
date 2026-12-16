pragma ComponentBehavior: Bound

import "../../components"
import "../../core"
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root

    required property var theme
    required property var inspected
    required property int currentIndex
    required property int totalCount

    property bool zoomFull: false

    signal collapse()
    signal prevItem()
    signal nextItem()
    signal openInNvim()
    signal openExternal()
    signal copyPath()

    readonly property bool hasItem: Boolean(inspected && inspected.exists && !inspected.isDir)
    readonly property string category: inspected?.category ?? ""
    readonly property bool hasImagePreview: hasItem && (category === "image" || Boolean(inspected?.previewImage))
    readonly property string previewImageSource: !hasImagePreview ? "" : ("file://" + (category === "image" ? inspected.path : inspected.previewImage))
    readonly property var textLines: {
        if (category !== "text" || !inspected) return [];
        if (Array.isArray(inspected.textHtmlLines) && inspected.textHtmlLines.length > 0) {
            return inspected.textHtmlLines;
        }
        return inspected.textPreview ? inspected.textPreview.split("\n") : [];
    }
    readonly property bool hasRichLines: Boolean(category === "text" && Array.isArray(inspected?.textHtmlLines) && inspected.textHtmlLines.length > 0)

    onInspectedChanged: {
        zoomFull = false;
        if (textListView.count > 0) textListView.positionViewAtBeginning();
        if (archExpandedList.count > 0) archExpandedList.positionViewAtBeginning();
    }

    function scrollStep(linesDelta) {
        if (category === "text") {
            const targetY = Math.max(0, Math.min(textListView.contentHeight - textListView.height, textListView.contentY + linesDelta * 20));
            textListView.contentY = targetY;
        } else if (category === "archive") {
            const targetY = Math.max(0, Math.min(archExpandedList.contentHeight - archExpandedList.height, archExpandedList.contentY + linesDelta * 24));
            archExpandedList.contentY = targetY;
        } else if (root.hasImagePreview && zoomFull) {
            const targetY = Math.max(0, Math.min(imgFlickable.contentHeight - imgFlickable.height, imgFlickable.contentY + linesDelta * 32));
            imgFlickable.contentY = targetY;
        }
    }

    function scrollTop() {
        if (category === "text") textListView.contentY = 0;
        else if (category === "archive") archExpandedList.contentY = 0;
    }

    function scrollBottom() {
        if (category === "text") textListView.contentY = Math.max(0, textListView.contentHeight - textListView.height);
        else if (category === "archive") archExpandedList.contentY = Math.max(0, archExpandedList.contentHeight - archExpandedList.height);
    }

    function iconForCategory() {
        switch (category) {
            case "image": return "image";
            case "text": return "description";
            case "archive": return "folder_zip";
            case "audio": return "music_note";
            case "video": return "movie";
            case "pdf": return "picture_as_pdf";
            default: return "draft";
        }
    }

    // Extra-glassy translucent fill relative to main explorer panes
    color: root.theme.expandedCardBg
    radius: 12
    border.width: 1
    border.color: root.theme.dividerColor

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: {}
    }

    ColumnLayout {
        anchors {
            fill: parent
            margins: 12
        }
        spacing: 10

        // 1. Expanded Header Toolbar
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 46
            radius: 9
            color: root.theme.expandedViewportBg
            border.width: 1
            border.color: root.theme.dividerColor

            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: 12
                    rightMargin: 10
                }
                spacing: 8

                MaterialSymbol {
                    text: root.iconForCategory()
                    iconSize: 22
                    color: root.theme.accentPrimary
                }

                StyledText {
                    text: root.inspected?.name ?? ""
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: root.theme.textPrimary
                    elide: Text.ElideMiddle
                    Layout.maximumWidth: 380
                }

                Rectangle {
                    Layout.preferredHeight: 24
                    Layout.preferredWidth: metaPillText.implicitWidth + 16
                    radius: 6
                    color: root.theme.expandedCardBg
                    border.width: 1
                    border.color: root.theme.dividerColor

                    StyledText {
                        id: metaPillText
                        anchors.centerIn: parent
                        text: {
                            const item = root.inspected;
                            if (!item || !item.exists) return "";
                            if (root.category === "image") {
                                return `${item.dimensions || "Image"} • ${item.sizeHuman ?? ""}`;
                            }
                            if (root.category === "video" || root.category === "audio") {
                                return [item.mediaDuration, item.mediaMeta, item.sizeHuman].filter(Boolean).join(" • ");
                            }
                            if (root.category === "pdf") {
                                return [item.pageCount ? `${item.pageCount} pages` : "PDF", item.sizeHuman].filter(Boolean).join(" • ");
                            }
                            if (root.category === "text") {
                                return `${item.ext || "TEXT"} • ${item.lineCount ?? 0} lines • ${item.sizeHuman ?? ""}`;
                            }
                            return `${item.mime ?? ""} • ${item.sizeHuman ?? ""}`;
                        }
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 12
                        color: root.theme.accentSecondary
                    }
                }

                Item { Layout.fillWidth: true }

                StyledText {
                    visible: root.totalCount > 0
                    text: `${root.currentIndex + 1} / ${root.totalCount}`
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: 12
                    color: root.theme.textMuted
                }

                // Prev / Next file buttons
                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 7
                    color: prevItemMouse.containsMouse ? root.theme.hoverRowBg : "transparent"

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "chevron_left"
                        iconSize: 18
                        color: root.theme.textPrimary
                    }
                    CyberToolTip {
                        theme: root.theme
                        shown: prevItemMouse.containsMouse
                        text: "Previous file (Left / N)"
                    }
                    MouseArea {
                        id: prevItemMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.prevItem()
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 7
                    color: nextItemMouse.containsMouse ? root.theme.hoverRowBg : "transparent"

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "chevron_right"
                        iconSize: 18
                        color: root.theme.textPrimary
                    }
                    CyberToolTip {
                        theme: root.theme
                        shown: nextItemMouse.containsMouse
                        text: "Next file (Right / n)"
                    }
                    MouseArea {
                        id: nextItemMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.nextItem()
                    }
                }

                // Image / Media Thumbnail Fit / 100% Zoom Toggle
                Rectangle {
                    visible: root.hasImagePreview
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: zoomPillRow.implicitWidth + 12
                    radius: 7
                    color: root.zoomFull || zoomMouse.containsMouse ? root.theme.hoverRowBg : root.theme.expandedCardBg
                    border.width: 1
                    border.color: root.zoomFull ? root.theme.accentSecondary : root.theme.dividerColor

                    RowLayout {
                        id: zoomPillRow
                        anchors.centerIn: parent
                        spacing: 4

                        MaterialSymbol {
                            text: root.zoomFull ? "zoom_out_map" : "fit_screen"
                            iconSize: 15
                            color: root.zoomFull ? root.theme.accentSecondary : root.theme.textPrimary
                        }
                        StyledText {
                            text: root.zoomFull ? "100%" : "FIT"
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: root.theme.textPrimary
                        }
                    }

                    CyberToolTip {
                        theme: root.theme
                        shown: zoomMouse.containsMouse
                        text: "Toggle Fit / 100% zoom (z)"
                    }
                    MouseArea {
                        id: zoomMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.zoomFull = !root.zoomFull
                    }
                }

                // Edit in nvim
                Rectangle {
                    visible: root.category === "text"
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 7
                    color: nvimBtnMouse.containsMouse ? root.theme.hoverRowBg : "transparent"

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "edit_note"
                        iconSize: 18
                        color: root.theme.textPrimary
                    }
                    CyberToolTip {
                        theme: root.theme
                        shown: nvimBtnMouse.containsMouse
                        text: "Open in nvim (e)"
                    }
                    MouseArea {
                        id: nvimBtnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openInNvim()
                    }
                }

                // Copy path
                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 7
                    color: copyBtnMouse.containsMouse ? root.theme.hoverRowBg : "transparent"

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "content_copy"
                        iconSize: 16
                        color: root.theme.textPrimary
                    }
                    CyberToolTip {
                        theme: root.theme
                        shown: copyBtnMouse.containsMouse
                        text: "Copy path (Y)"
                    }
                    MouseArea {
                        id: copyBtnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.copyPath()
                    }
                }

                // Open externally
                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 7
                    color: extBtnMouse.containsMouse ? root.theme.hoverRowBg : "transparent"

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "open_in_new"
                        iconSize: 17
                        color: root.theme.textPrimary
                    }
                    CyberToolTip {
                        theme: root.theme
                        shown: extBtnMouse.containsMouse
                        text: "Open externally (o)"
                    }
                    MouseArea {
                        id: extBtnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openExternal()
                    }
                }

                // Collapse
                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 7
                    color: collapseBtnMouse.containsMouse ? root.theme.dangerBg : "transparent"

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "close_fullscreen"
                        iconSize: 17
                        color: collapseBtnMouse.containsMouse ? root.theme.dangerColor : root.theme.textSecondary
                    }
                    CyberToolTip {
                        theme: root.theme
                        shown: collapseBtnMouse.containsMouse
                        text: "Collapse preview (Tab / Esc)"
                    }
                    MouseArea {
                        id: collapseBtnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.collapse()
                    }
                }
            }
        }

        // 2. Main Expanded Preview Viewport (airy glass)
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 10
            clip: true
            color: root.theme.expandedViewportBg
            border.width: 1
            border.color: root.theme.dividerColor

            // IMAGE / PDF PAGE 1 / VIDEO FRAME / COVER ART VIEWER
            Item {
                visible: root.hasImagePreview
                anchors.fill: parent

                Image {
                    visible: !root.zoomFull
                    anchors {
                        fill: parent
                        margins: 12
                    }
                    asynchronous: true
                    cache: false
                    sourceSize.width: 1920
                    sourceSize.height: 1080
                    fillMode: Image.PreserveAspectFit
                    source: root.previewImageSource

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.zoomFull = true
                    }
                }

                Flickable {
                    id: imgFlickable
                    visible: root.zoomFull
                    anchors.fill: parent
                    clip: true
                    contentWidth: Math.max(width, fullImg.implicitWidth)
                    contentHeight: Math.max(height, fullImg.implicitHeight)
                    boundsBehavior: Flickable.StopAtBounds

                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }

                    Image {
                        id: fullImg
                        anchors.centerIn: parent
                        asynchronous: true
                        cache: false
                        fillMode: Image.PreserveAspectFit
                        source: (root.hasImagePreview && root.zoomFull) ? root.previewImageSource : ""

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.zoomFull = false
                        }
                    }
                }
            }

            // TEXT / CODE VIEWER (virtualized numbered lines)
            ColumnLayout {
                visible: root.hasItem && root.category === "text"
                anchors.fill: parent
                spacing: 0

                ListView {
                    id: textListView
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    topMargin: 8
                    bottomMargin: 8
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.textLines

                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    delegate: Row {
                        id: lineRow
                        required property string modelData
                        required property int index
                        width: ListView.view.width - 14
                        height: Math.max(22, codeText.implicitHeight + 3)
                        spacing: 12

                        Text {
                            width: 48
                            horizontalAlignment: Text.AlignRight
                            text: String(lineRow.index + 1)
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: 13
                            color: root.theme.textMuted
                            opacity: 0.78
                        }

                        TextEdit {
                            id: codeText
                            width: Math.max(100, lineRow.width - 70)
                            readOnly: true
                            selectByMouse: true
                            textFormat: root.hasRichLines ? TextEdit.RichText : TextEdit.PlainText
                            text: root.hasRichLines ? (`<p style="margin:0;white-space:pre-wrap;">${lineRow.modelData}</p>`) : lineRow.modelData
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: 13
                            color: root.theme.textPrimary
                            selectionColor: root.theme.activeRowStart
                            wrapMode: TextEdit.WrapAnywhere
                        }
                    }
                }

                Rectangle {
                    visible: Boolean(root.inspected?.textTruncated)
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    color: root.theme.expandedCardBg
                    border.width: 1
                    border.color: root.theme.dividerColor

                    StyledText {
                        anchors.centerIn: parent
                        text: `Showing first 400 of ${root.inspected?.lineCount ?? 0} lines — press 'e' to open full file in nvim`
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 11
                        color: root.theme.accentSecondary
                    }
                }
            }

            // ARCHIVE EXPANDED LIST
            ListView {
                id: archExpandedList
                visible: root.hasItem && root.category === "archive"
                anchors {
                    fill: parent
                    margins: 12
                }
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                model: root.inspected?.archiveEntries ?? []

                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                delegate: RowLayout {
                    id: expArchRow
                    required property var modelData
                    width: ListView.view.width - 10
                    height: 24
                    spacing: 10

                    MaterialSymbol {
                        text: expArchRow.modelData.isDir ? "folder" : "inventory_2"
                        iconSize: 15
                        color: expArchRow.modelData.isDir ? root.theme.folderIconColor : root.theme.textSecondary
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: expArchRow.modelData.name
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 11
                        color: root.theme.textPrimary
                        elide: Text.ElideMiddle
                    }

                    StyledText {
                        text: expArchRow.modelData.size || ""
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 11
                        color: root.theme.textMuted
                    }
                }
            }

            // FALLBACK FOR AUDIO (NO ART) / BINARY
            ColumnLayout {
                visible: !root.hasItem || (!root.hasImagePreview && root.category !== "text" && root.category !== "archive")
                anchors.centerIn: parent
                spacing: 10

                MaterialSymbol {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.hasItem ? root.iconForCategory() : "draft"
                    iconSize: 64
                    color: root.theme.accentPrimary
                }

                StyledText {
                    visible: Boolean(root.inspected?.mediaTitle)
                    Layout.alignment: Qt.AlignHCenter
                    text: [root.inspected?.mediaArtist, root.inspected?.mediaTitle].filter(Boolean).join(" — ")
                    font.pixelSize: 15
                    font.weight: Font.Medium
                    color: root.theme.textPrimary
                }

                StyledText {
                    visible: Boolean(root.inspected?.mediaAlbum)
                    Layout.alignment: Qt.AlignHCenter
                    text: root.inspected?.mediaAlbum ?? ""
                    font.pixelSize: 13
                    color: root.theme.textSecondary
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: {
                        if (!root.hasItem) return "No preview available";
                        if (root.category === "audio" && (root.inspected?.mediaDuration || root.inspected?.mediaMeta)) {
                            return [root.inspected?.mediaDuration, root.inspected?.mediaMeta].filter(Boolean).join(" • ");
                        }
                        return root.inspected?.mime ?? "";
                    }
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: 12
                    color: root.theme.textSecondary
                }
            }
        }

        // 3. Expanded Preview Keybind Hint Strip
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 22
            spacing: 12

            StyledText {
                text: root.hasImagePreview
                    ? "Click or 'z': Fit / 100%   •   Left/Right or N/n: Prev/Next file   •   o: Open externally   •   Tab / Esc: Collapse"
                    : "j/k: Scroll   •   Ctrl+d/u: Page   •   gg/G: Top/End   •   Left/Right or N/n: Prev/Next file   •   e: Open in nvim   •   Tab / Esc: Collapse"
                font.family: Appearance.font.family.monospace
                font.pixelSize: 12
                color: root.theme.textSecondary
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
    }
}
