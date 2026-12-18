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
    required property real textZoom
    required property real imageZoom
    required property bool imageFit

    signal collapse()
    signal prevItem()
    signal nextItem()
    signal openInNvim()
    signal openExternal()
    signal copyItem()
    signal copyPath()
    signal zoomInRequested()
    signal zoomOutRequested()
    signal zoomResetRequested()
    signal toggleFitRequested()

    readonly property int computedTextSize: Math.max(10, Math.min(36, Math.round(15 * root.textZoom)))
    readonly property int computedLineHeight: Math.max(computedTextSize + 9, 24)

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
        if (textListView.count > 0) textListView.positionViewAtBeginning();
        if (archExpandedList.count > 0) archExpandedList.positionViewAtBeginning();
        if (imgFlickable.contentWidth > 0) {
            imgFlickable.contentX = 0;
            imgFlickable.contentY = 0;
        }
    }

    function panHorizontal(stepCount) {
        if (root.hasImagePreview && !root.imageFit) {
            imgFlickable.contentX = Math.max(0, Math.min(Math.max(0, imgFlickable.contentWidth - imgFlickable.width), imgFlickable.contentX + stepCount * 48));
        }
    }

    function scrollStep(linesDelta) {
        if (category === "text") {
            const targetY = Math.max(0, Math.min(Math.max(0, textListView.contentHeight - textListView.height), textListView.contentY + linesDelta * root.computedLineHeight));
            textListView.contentY = targetY;
        } else if (category === "archive") {
            const targetY = Math.max(0, Math.min(Math.max(0, archExpandedList.contentHeight - archExpandedList.height), archExpandedList.contentY + linesDelta * 26));
            archExpandedList.contentY = targetY;
        } else if (root.hasImagePreview && !root.imageFit) {
            const targetY = Math.max(0, Math.min(Math.max(0, imgFlickable.contentHeight - imgFlickable.height), imgFlickable.contentY + linesDelta * 48));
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
            Layout.preferredHeight: 50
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
                    iconSize: 24
                    color: root.theme.accentPrimary
                }

                StyledText {
                    text: root.inspected?.name ?? ""
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                    color: root.theme.textPrimary
                    elide: Text.ElideMiddle
                    Layout.maximumWidth: 380
                }

                Rectangle {
                    Layout.preferredHeight: 26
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
                        font.pixelSize: 13
                        color: root.theme.accentSecondary
                    }
                }

                Item { Layout.fillWidth: true }

                StyledText {
                    visible: root.totalCount > 0
                    text: `${root.currentIndex + 1} / ${root.totalCount}`
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: 13
                    color: root.theme.textMuted
                }

                // Prev / Next file buttons
                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 7
                    color: prevItemMouse.containsMouse ? root.theme.hoverRowBg : "transparent"

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "chevron_left"
                        iconSize: 20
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
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 7
                    color: nextItemMouse.containsMouse ? root.theme.hoverRowBg : "transparent"

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "chevron_right"
                        iconSize: 20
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

                // Zoom Controls (- / FIT or % / +) for Images, Text & Archive preview
                RowLayout {
                    visible: root.hasImagePreview || root.category === "text"
                    spacing: 4

                    Rectangle {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 30
                        radius: 7
                        color: zoomOutMouse.containsMouse ? root.theme.hoverRowBg : root.theme.expandedCardBg
                        border.width: 1
                        border.color: zoomOutMouse.containsMouse ? root.theme.accentSecondary : root.theme.dividerColor

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "remove"
                            iconSize: 16
                            color: root.theme.textPrimary
                        }
                        CyberToolTip {
                            theme: root.theme
                            shown: zoomOutMouse.containsMouse
                            text: "Zoom out (-)"
                        }
                        MouseArea {
                            id: zoomOutMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.zoomOutRequested()
                        }
                    }

                    Rectangle {
                        Layout.preferredHeight: 30
                        Layout.preferredWidth: zoomPillRow.implicitWidth + 14
                        radius: 7
                        color: (!root.hasImagePreview && Math.abs(root.textZoom - 1.0) > 0.01) || (root.hasImagePreview && !root.imageFit) || zoomMouse.containsMouse
                            ? root.theme.hoverRowBg
                            : root.theme.expandedCardBg
                        border.width: 1
                        border.color: (!root.hasImagePreview && Math.abs(root.textZoom - 1.0) > 0.01) || (root.hasImagePreview && !root.imageFit)
                            ? root.theme.accentSecondary
                            : root.theme.dividerColor

                        RowLayout {
                            id: zoomPillRow
                            anchors.centerIn: parent
                            spacing: 5

                            MaterialSymbol {
                                text: root.hasImagePreview ? (root.imageFit ? "fit_screen" : "zoom_in") : "format_size"
                                iconSize: 16
                                color: root.theme.accentSecondary
                            }
                            StyledText {
                                text: root.hasImagePreview
                                    ? (root.imageFit ? "FIT" : `${Math.round(root.imageZoom * 100)}%`)
                                    : `${Math.round(root.textZoom * 100)}%`
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: root.theme.textPrimary
                            }
                        }

                        CyberToolTip {
                            theme: root.theme
                            shown: zoomMouse.containsMouse
                            text: root.hasImagePreview ? "Toggle Fit / Zoom (z) • Reset (0)" : "Reset text zoom (0)"
                        }
                        MouseArea {
                            id: zoomMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.hasImagePreview ? root.toggleFitRequested() : root.zoomResetRequested()
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 30
                        radius: 7
                        color: zoomInMouse.containsMouse ? root.theme.hoverRowBg : root.theme.expandedCardBg
                        border.width: 1
                        border.color: zoomInMouse.containsMouse ? root.theme.accentSecondary : root.theme.dividerColor

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "add"
                            iconSize: 16
                            color: root.theme.textPrimary
                        }
                        CyberToolTip {
                            theme: root.theme
                            shown: zoomInMouse.containsMouse
                            text: "Zoom in (+ / =)"
                        }
                        MouseArea {
                            id: zoomInMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.zoomInRequested()
                        }
                    }
                }

                // Edit in nvim
                Rectangle {
                    visible: root.category === "text"
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 7
                    color: nvimBtnMouse.containsMouse ? root.theme.hoverRowBg : "transparent"

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "edit_note"
                        iconSize: 20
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

                // Copy file / image to system clipboard
                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 7
                    color: copyItemBtnMouse.containsMouse ? root.theme.hoverRowBg : "transparent"

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "content_copy"
                        iconSize: 18
                        color: root.theme.textPrimary
                    }
                    CyberToolTip {
                        theme: root.theme
                        shown: copyItemBtnMouse.containsMouse
                        text: root.category === "image" ? "Copy image (Ctrl+C)" : "Copy file (Ctrl+C)"
                    }
                    MouseArea {
                        id: copyItemBtnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.copyItem()
                    }
                }

                // Copy path
                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 7
                    color: copyBtnMouse.containsMouse ? root.theme.hoverRowBg : "transparent"

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "link"
                        iconSize: 18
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
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 7
                    color: extBtnMouse.containsMouse ? root.theme.hoverRowBg : "transparent"

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "open_in_new"
                        iconSize: 19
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
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 7
                    color: collapseBtnMouse.containsMouse ? root.theme.dangerBg : "transparent"

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "close_fullscreen"
                        iconSize: 19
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
                    visible: root.imageFit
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
                        onClicked: root.toggleFitRequested()
                    }
                }

                Flickable {
                    id: imgFlickable
                    visible: !root.imageFit
                    anchors.fill: parent
                    clip: true
                    readonly property real fitRatio: {
                        const iw = Math.max(1, fullImg.implicitWidth);
                        const ih = Math.max(1, fullImg.implicitHeight);
                        return Math.min(
                            Math.max(1, imgFlickable.width - 24) / iw,
                            Math.max(1, imgFlickable.height - 24) / ih
                        );
                    }
                    readonly property int zoomedW: Math.max(64, Math.round(Math.max(1, fullImg.implicitWidth) * fitRatio * root.imageZoom))
                    readonly property int zoomedH: Math.max(64, Math.round(Math.max(1, fullImg.implicitHeight) * fitRatio * root.imageZoom))
                    contentWidth: Math.max(width, zoomedW + 24)
                    contentHeight: Math.max(height, zoomedH + 24)
                    boundsBehavior: Flickable.StopAtBounds

                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }

                    Image {
                        id: fullImg
                        x: Math.round((imgFlickable.contentWidth - width) * 0.5)
                        y: Math.round((imgFlickable.contentHeight - height) * 0.5)
                        width: imgFlickable.zoomedW
                        height: imgFlickable.zoomedH
                        asynchronous: true
                        cache: false
                        sourceSize.width: Math.min(3840, Math.max(1920, imgFlickable.zoomedW))
                        sourceSize.height: Math.min(2160, Math.max(1080, imgFlickable.zoomedH))
                        fillMode: Image.PreserveAspectFit
                        source: (root.hasImagePreview && !root.imageFit) ? root.previewImageSource : ""

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleFitRequested()
                        }
                    }
                }
            }

            // TEXT / CODE VIEWER (virtualized numbered lines, zoomable)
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
                        readonly property int numWidth: Math.max(48, Math.round(root.computedTextSize * 3.4))
                        width: ListView.view.width - 14
                        height: Math.max(root.computedLineHeight, codeText.implicitHeight + 4)
                        spacing: 12

                        Text {
                            width: lineRow.numWidth
                            horizontalAlignment: Text.AlignRight
                            text: String(lineRow.index + 1)
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: root.computedTextSize
                            color: root.theme.textMuted
                            opacity: 0.78
                        }

                        TextEdit {
                            id: codeText
                            width: Math.max(100, lineRow.width - lineRow.numWidth - 22)
                            readOnly: true
                            selectByMouse: true
                            textFormat: root.hasRichLines ? TextEdit.RichText : TextEdit.PlainText
                            text: root.hasRichLines ? (`<p style="margin:0;white-space:pre-wrap;">${lineRow.modelData}</p>`) : lineRow.modelData
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: root.computedTextSize
                            color: root.theme.textPrimary
                            selectionColor: root.theme.activeRowStart
                            wrapMode: TextEdit.WrapAnywhere
                        }
                    }
                }

                Rectangle {
                    visible: Boolean(root.inspected?.textTruncated)
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    color: root.theme.expandedCardBg
                    border.width: 1
                    border.color: root.theme.dividerColor

                    StyledText {
                        anchors.centerIn: parent
                        text: `Showing first 400 of ${root.inspected?.lineCount ?? 0} lines — press 'e' to open full file in nvim`
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 12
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
                    height: 26
                    spacing: 10

                    MaterialSymbol {
                        text: expArchRow.modelData.isDir ? "folder" : "inventory_2"
                        iconSize: 17
                        color: expArchRow.modelData.isDir ? root.theme.folderIconColor : root.theme.textSecondary
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: expArchRow.modelData.name
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 13
                        color: root.theme.textPrimary
                        elide: Text.ElideMiddle
                    }

                    StyledText {
                        text: expArchRow.modelData.size || ""
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 12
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
                    iconSize: 70
                    color: root.theme.accentPrimary
                }

                StyledText {
                    visible: Boolean(root.inspected?.mediaTitle)
                    Layout.alignment: Qt.AlignHCenter
                    text: [root.inspected?.mediaArtist, root.inspected?.mediaTitle].filter(Boolean).join(" — ")
                    font.pixelSize: 16
                    font.weight: Font.Medium
                    color: root.theme.textPrimary
                }

                StyledText {
                    visible: Boolean(root.inspected?.mediaAlbum)
                    Layout.alignment: Qt.AlignHCenter
                    text: root.inspected?.mediaAlbum ?? ""
                    font.pixelSize: 14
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
                    font.pixelSize: 13
                    color: root.theme.textSecondary
                }
            }
        }

        // 3. Expanded Preview Keybind Hint Strip
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 24
            spacing: 12

            StyledText {
                text: root.hasImagePreview
                    ? "- / +=: Zoom   •   0: Reset   •   Click or 'z': Fit/200%   •   h/j/k/l: Pan   •   Left/Right or N/n: Prev/Next   •   Tab/Esc: Collapse"
                    : "- / +=: Font Size   •   0: Reset   •   j/k: Scroll   •   Ctrl+d/u: Page   •   gg/G: Top/End   •   Left/Right or N/n: Prev/Next   •   e: nvim   •   Tab/Esc: Collapse"
                font.family: Appearance.font.family.monospace
                font.pixelSize: 13
                color: root.theme.textSecondary
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
    }
}
