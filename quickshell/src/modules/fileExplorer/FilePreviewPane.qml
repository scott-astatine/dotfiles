pragma ComponentBehavior: Bound

import "../../components"
import "../../core"
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    required property var theme
    required property var inspected
    required property bool inspectLoading
    required property real textZoom
    required property real imageZoom
    required property bool imageFit

    property bool fitContain: false
    readonly property int sideCodePixelSize: Math.max(10, Math.min(28, Math.round(13 * root.textZoom)))

    signal openPrimary()
    signal copyItem()
    signal copyPath()
    signal prepareDrag(var paths)
    signal dragItem(var paths)
    signal openExternal()
    signal setWallpaper()
    signal trashCurrent()
    signal expandRequested()

    readonly property bool hasItem: Boolean(inspected && inspected.exists)
    readonly property string category: inspected?.category ?? ""
    readonly property bool canExpand: hasItem && category !== "dir"
    readonly property bool compactDirPreview: hasItem && category === "dir" && (inspected?.dirCount ?? 0) <= 4
    readonly property bool hasImagePreview: hasItem && (category === "image" || Boolean(inspected?.previewImage))
    readonly property string previewImageSource: !hasImagePreview ? "" : ("file://" + (category === "image" ? inspected.path : inspected.previewImage))

    function categoryLabel() {
        if (!inspected || !inspected.exists) return "";
        const ext = inspected.ext ? (inspected.ext + " ") : "";
        switch (category) {
            case "dir": return "Folder";
            case "image": return ext + "Image";
            case "text": return ext + "Text";
            case "archive": return ext + "Archive";
            case "audio": return ext + "Audio";
            case "video": return ext + "Video";
            case "pdf": return "PDF Document";
            default: return ext + "File";
        }
    }

    function iconForCategory() {
        switch (category) {
            case "dir": return "folder";
            case "image": return "image";
            case "text": return "description";
            case "archive": return "folder_zip";
            case "audio": return "music_note";
            case "video": return "movie";
            case "pdf": return "picture_as_pdf";
            default: return "draft";
        }
    }

    color: root.theme.cardBg
    radius: 10
    border.width: 1
    border.color: root.theme.dividerColor

    ColumnLayout {
        anchors {
            fill: parent
            margins: 12
        }
        spacing: 12

        // Top Preview Card (flush top; compact for tiny dirs, fills remaining height otherwise)
        Rectangle {
            id: previewFrame
            Layout.fillWidth: true
            Layout.fillHeight: !root.compactDirPreview
            Layout.preferredHeight: root.compactDirPreview ? 160 : 260
            Layout.minimumHeight: root.compactDirPreview ? 120 : 220
            radius: 10
            clip: true
            color: root.theme.inputBg
            border.width: 1
            border.color: root.theme.dividerColor

            // Image / PDF / Video / Cover Art preview
            Image {
                id: imagePreview
                visible: root.hasImagePreview
                anchors.centerIn: parent
                width: root.imageFit ? parent.width : Math.round(parent.width * root.imageZoom)
                height: root.imageFit ? parent.height : Math.round(parent.height * root.imageZoom)
                asynchronous: true
                cache: false
                sourceSize.width: Math.min(1440, Math.round(720 * (root.imageFit ? 1.0 : root.imageZoom)))
                sourceSize.height: Math.min(1080, Math.round(540 * (root.imageFit ? 1.0 : root.imageZoom)))
                fillMode: (root.fitContain || root.category === "pdf") ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                source: root.previewImageSource

                MouseArea {
                    id: previewImgMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    preventStealing: true
                    cursorShape: Qt.PointingHandCursor
                    property real pressX: 0
                    property real pressY: 0
                    property bool dragTriggered: false
                    onPressed: mouse => {
                        pressX = mouse.x;
                        pressY = mouse.y;
                        dragTriggered = false;
                        if (mouse.button === Qt.LeftButton && root.inspected?.path) {
                            root.prepareDrag([root.inspected.path]);
                        }
                    }
                    onPositionChanged: mouse => {
                        if ((mouse.buttons & Qt.LeftButton) && !dragTriggered && root.inspected?.path) {
                            if (Math.hypot(mouse.x - pressX, mouse.y - pressY) >= 8) {
                                dragTriggered = true;
                                root.dragItem([root.inspected.path]);
                            }
                        }
                    }
                    onReleased: dragTriggered = false
                    onCanceled: dragTriggered = false
                    onClicked: {
                        if (!dragTriggered) root.expandRequested();
                    }
                }
            }

            // Live Zoom Badge when preview image or text is zoomed
            Rectangle {
                visible: (root.hasImagePreview && !root.imageFit) || (root.category === "text" && Math.abs(root.textZoom - 1.0) > 0.01)
                anchors {
                    left: parent.left
                    top: parent.top
                    margins: 8
                }
                z: 4
                radius: 6
                color: Appearance.glass.popoverBg
                border.width: 1
                border.color: root.theme.accentSecondary
                width: sideZoomText.implicitWidth + 12
                height: sideZoomText.implicitHeight + 6

                StyledText {
                    id: sideZoomText
                    anchors.centerIn: parent
                    text: root.hasImagePreview ? `${Math.round(root.imageZoom * 100)}%` : `${Math.round(root.textZoom * 100)}%`
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: root.theme.accentSecondary
                }
            }

            // Media / Dimensions / PDF Pages pill overlay
            Rectangle {
                visible: imagePreview.visible && (Boolean(root.inspected?.dimensions) || Boolean(root.inspected?.mediaDuration) || (root.inspected?.pageCount ?? 0) > 0)
                anchors {
                    right: parent.right
                    bottom: parent.bottom
                    margins: 8
                }
                radius: 6
                color: Appearance.glass.popoverBg
                border.width: 1
                border.color: root.theme.dividerColor
                width: dimBadgeText.implicitWidth + 14
                height: dimBadgeText.implicitHeight + 6

                StyledText {
                    id: dimBadgeText
                    anchors.centerIn: parent
                    text: {
                        if (root.category === "pdf") return `${root.inspected?.pageCount ?? 0} pages`;
                        if (root.category === "video" || root.category === "audio") {
                            return [root.inspected?.mediaDuration, root.inspected?.dimensions].filter(Boolean).join(" • ");
                        }
                        return root.inspected?.dimensions ?? "";
                    }
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: 12
                    color: root.theme.accentSecondary
                }
            }

            // Text / code preview
            Item {
                visible: root.hasItem && root.category === "text"
                anchors {
                    fill: parent
                    margins: 10
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true

                        Rectangle {
                            radius: 4
                            color: root.theme.hoverRowBg
                            border.width: 1
                            border.color: root.theme.dividerColor
                            Layout.preferredWidth: codeBadge.implicitWidth + 10
                            Layout.preferredHeight: codeBadge.implicitHeight + 4

                            StyledText {
                                id: codeBadge
                                anchors.centerIn: parent
                                text: root.inspected?.ext || "TEXT"
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: root.theme.accentSecondary
                            }
                        }

                        Item { Layout.fillWidth: true }

                        StyledText {
                            text: `${root.inspected?.lineCount ?? 0} lines`
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: 12
                            color: root.theme.textMuted
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        textFormat: root.inspected?.textPreviewHtml ? Text.RichText : Text.PlainText
                        text: root.inspected?.textPreviewHtml || root.inspected?.textPreview || "(empty file)"
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: root.sideCodePixelSize
                        lineHeight: 1.28
                        color: root.theme.textPrimary
                        wrapMode: Text.NoWrap
                        clip: true

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.expandRequested()
                        }
                    }
                }
            }

            // Directory contents preview
            ColumnLayout {
                visible: root.hasItem && root.category === "dir"
                anchors {
                    fill: parent
                    margins: 10
                }
                spacing: 4

                StyledText {
                    text: "Contents"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: root.theme.accentSecondary
                }

                ListView {
                    id: dirPreviewList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    interactive: false
                    readonly property int maxVisibleRows: Math.max(1, Math.floor(height / 26))
                    readonly property var allItems: root.inspected?.dirItems ?? []
                    model: allItems.slice(0, maxVisibleRows)

                    delegate: RowLayout {
                        id: dirItemRow
                        required property var modelData
                        width: ListView.view.width
                        height: 26
                        spacing: 8

                        MaterialSymbol {
                            Layout.preferredWidth: 20
                            horizontalAlignment: Text.AlignHCenter
                            text: dirItemRow.modelData.isDir ? "folder" : "draft"
                            iconSize: 18
                            fill: dirItemRow.modelData.isDir ? 1 : 0
                            color: dirItemRow.modelData.isDir ? root.theme.folderIconColor : root.theme.fileIconColor
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: dirItemRow.modelData.name
                            font.pixelSize: 14
                            color: dirItemRow.modelData.isDir ? root.theme.textPrimary : root.theme.textSecondary
                            elide: Text.ElideRight
                        }
                    }
                }

                StyledText {
                    visible: (root.inspected?.dirCount ?? 0) > dirPreviewList.maxVisibleRows
                    text: `+ ${(root.inspected?.dirCount ?? 0) - dirPreviewList.maxVisibleRows} more items`
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: 12
                    color: root.theme.textMuted
                }

                StyledText {
                    visible: (root.inspected?.dirCount ?? 0) === 0
                    Layout.alignment: Qt.AlignCenter
                    text: "Empty directory"
                    font.pixelSize: 13
                    color: root.theme.textMuted
                }
            }

            // Archive contents preview
            ColumnLayout {
                visible: root.hasItem && root.category === "archive"
                anchors {
                    fill: parent
                    margins: 10
                }
                spacing: 4

                StyledText {
                    text: "Archive Preview"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: root.theme.accentSecondary
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    interactive: false
                    model: root.inspected?.archiveEntries ?? []

                    delegate: RowLayout {
                        id: archItemRow
                        required property var modelData
                        width: ListView.view.width
                        height: 24
                        spacing: 8

                        MaterialSymbol {
                            Layout.preferredWidth: 20
                            horizontalAlignment: Text.AlignHCenter
                            text: archItemRow.modelData.isDir ? "folder" : "inventory_2"
                            iconSize: 17
                            color: archItemRow.modelData.isDir ? root.theme.folderIconColor : root.theme.textSecondary
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: archItemRow.modelData.name
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: 13
                            color: root.theme.textPrimary
                            elide: Text.ElideMiddle
                        }

                        StyledText {
                            text: archItemRow.modelData.size || ""
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: 12
                            color: root.theme.textMuted
                        }
                    }
                }
            }

            // Fallback / Audio without cover art / Binary icon card
            ColumnLayout {
                visible: !root.hasItem || (!root.hasImagePreview && root.category !== "text" && root.category !== "dir" && root.category !== "archive")
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    margins: 14
                }
                spacing: 8

                MaterialSymbol {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.hasItem ? root.iconForCategory() : "folder_open"
                    iconSize: 54
                    fill: root.category === "dir" ? 1 : 0
                    color: root.theme.accentPrimary
                }

                StyledText {
                    visible: Boolean(root.inspected?.mediaTitle)
                    Layout.alignment: Qt.AlignHCenter
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: [root.inspected?.mediaArtist, root.inspected?.mediaTitle].filter(Boolean).join(" — ")
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    color: root.theme.textPrimary
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: {
                        if (!root.hasItem) return "No item selected";
                        if (root.category === "audio" && (root.inspected?.mediaDuration || root.inspected?.mediaMeta)) {
                            return [root.inspected?.mediaDuration, root.inspected?.mediaMeta].filter(Boolean).join(" • ");
                        }
                        return root.inspected?.mime ?? "";
                    }
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: 12
                    color: root.theme.textMuted
                }
            }

            // Expand Preview button (files & images only, not dirs)
            Rectangle {
                visible: root.canExpand
                anchors {
                    top: parent.top
                    right: parent.right
                    margins: 8
                }
                z: 5
                width: 34
                height: 34
                radius: 8
                color: expandMouse.containsMouse ? root.theme.hoverRowBg : Appearance.glass.popoverBg
                border.width: 1
                border.color: expandMouse.containsMouse ? root.theme.accentSecondary : root.theme.dividerColor

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "open_in_full"
                    iconSize: 20
                    color: expandMouse.containsMouse ? root.theme.accentSecondary : root.theme.textPrimary
                }

                CyberToolTip {
                    theme: root.theme
                    shown: expandMouse.containsMouse
                    text: "Expand preview (Tab)"
                }

                MouseArea {
                    id: expandMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.expandRequested()
                }
            }
        }

        // File Title & Type Subtitle
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            visible: root.hasItem

            Rectangle {
                Layout.preferredWidth: 44
                Layout.preferredHeight: 44
                radius: 9
                color: root.theme.hoverRowBg
                border.width: 1
                border.color: root.theme.dividerColor

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.iconForCategory()
                    iconSize: 25
                    fill: root.category === "dir" ? 1 : 0
                    color: root.category === "dir" ? root.theme.folderIconColor : root.theme.accentPrimary
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3

                StyledText {
                    Layout.fillWidth: true
                    text: root.inspected?.name ?? ""
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                    color: root.theme.textPrimary
                    elide: Text.ElideMiddle
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.category === "dir"
                        ? `${root.categoryLabel()} • ${root.inspected?.dirCount ?? 0} items${root.inspected?.dirSizeHuman ? " • " + root.inspected.dirSizeHuman : ""}`
                        : `${root.categoryLabel()} • ${root.inspected?.sizeHuman ?? ""}`
                    font.pixelSize: 14
                    color: root.theme.textSecondary
                    elide: Text.ElideRight
                }
            }
        }

        Rectangle {
            visible: root.hasItem
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: root.theme.dividerColor
        }

        // Metadata Grid (unified 14px typography, no duplicate item count)
        GridLayout {
            visible: root.hasItem
            Layout.fillWidth: true
            columns: 2
            rowSpacing: 7
            columnSpacing: 16

            StyledText {
                text: "Modified"
                font.pixelSize: 14
                color: root.theme.textMuted
            }
            StyledText {
                Layout.fillWidth: true
                text: root.inspected?.modified ?? "—"
                font.pixelSize: 14
                color: root.theme.textPrimary
                elide: Text.ElideRight
            }

            StyledText {
                text: "Created"
                font.pixelSize: 14
                color: root.theme.textMuted
            }
            StyledText {
                Layout.fillWidth: true
                text: root.inspected?.created ?? "—"
                font.pixelSize: 14
                color: root.theme.textPrimary
                elide: Text.ElideRight
            }

            StyledText {
                text: {
                    if (root.category === "image" && root.inspected?.dimensions) return "Dimensions";
                    if (root.category === "video" || root.category === "audio") return "Media";
                    if (root.category === "pdf") return "Pages";
                    if (root.category === "text") return "Lines";
                    return "Perms";
                }
                font.pixelSize: 14
                color: root.theme.textMuted
            }
            StyledText {
                Layout.fillWidth: true
                text: {
                    if (root.category === "image" && root.inspected?.dimensions) return root.inspected.dimensions;
                    if (root.category === "video" || root.category === "audio") {
                        return [root.inspected?.mediaDuration, root.inspected?.mediaMeta].filter(Boolean).join(" • ") || `mode ${root.inspected?.permissions ?? ""}`;
                    }
                    if (root.category === "pdf") {
                        return [root.inspected?.pageCount ? `${root.inspected.pageCount} pages` : "", root.inspected?.mediaMeta].filter(Boolean).join(" • ") || `mode ${root.inspected?.permissions ?? ""}`;
                    }
                    if (root.category === "text") return `${root.inspected?.lineCount ?? 0} • mode ${root.inspected?.permissions ?? ""}`;
                    return `mode ${root.inspected?.permissions ?? ""}`;
                }
                font.family: Appearance.font.family.monospace
                font.pixelSize: 14
                color: root.theme.textPrimary
                elide: Text.ElideRight
            }

            StyledText {
                text: root.category === "dir" ? "Total Size" : "Size"
                font.pixelSize: 14
                color: root.theme.textMuted
            }
            StyledText {
                Layout.fillWidth: true
                text: root.category === "dir"
                    ? (root.inspected?.dirSizeHuman || "—")
                    : (root.inspected?.sizeHuman || "—")
                font.family: Appearance.font.family.monospace
                font.pixelSize: 14
                color: root.theme.textPrimary
                elide: Text.ElideRight
            }

            StyledText {
                visible: Boolean(root.inspected?.isSymlink && root.inspected?.symlinkTarget)
                text: "Target"
                font.pixelSize: 14
                color: root.theme.textMuted
            }
            StyledText {
                visible: Boolean(root.inspected?.isSymlink && root.inspected?.symlinkTarget)
                Layout.fillWidth: true
                text: root.inspected?.symlinkTarget ?? ""
                font.family: Appearance.font.family.monospace
                font.pixelSize: 14
                color: root.theme.accentSecondary
                elide: Text.ElideMiddle
            }
        }

        Item {
            visible: root.compactDirPreview
            Layout.fillHeight: true
        }

        // Circular Action Buttons
        RowLayout {
            id: actionButtonsRow
            visible: root.hasItem
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignHCenter
            readonly property var actionList: {
                const list = [
                    { icon: root.category === "text" ? "edit_note" : "visibility", tip: root.category === "text" ? "Open in nvim (e)" : "Open (Enter)", action: "primary", danger: false },
                    { icon: "content_copy", tip: root.category === "image" ? "Copy image (Ctrl+C)" : "Copy item (Ctrl+C)", action: "copyItem", danger: false },
                    { icon: "link", tip: "Copy path (Y)", action: "copyPath", danger: false },
                    { icon: "open_in_new", tip: "Open externally (o)", action: "external", danger: false }
                ];
                if (root.category === "image") {
                    list.push({ icon: "wallpaper", tip: "Set as wallpaper (W)", action: "wallpaper", danger: false });
                }
                list.push({ icon: "delete", tip: "Move to Trash (D)", action: "trash", danger: true });
                return list;
            }
            spacing: Math.max(6, Math.min(14, Math.floor((root.width - 24 - actionList.length * 40) / Math.max(1, actionList.length - 1))))

            Repeater {
                model: actionButtonsRow.actionList

                delegate: Rectangle {
                    id: actionBtn
                    required property var modelData
                    readonly property int btnSize: Math.max(32, Math.min(44, Math.floor((root.width - 24 - actionButtonsRow.spacing * (actionButtonsRow.actionList.length - 1)) / actionButtonsRow.actionList.length)))
                    Layout.preferredWidth: btnSize
                    Layout.preferredHeight: btnSize
                    radius: btnSize / 2
                    color: btnMouse.containsMouse
                        ? (actionBtn.modelData.danger ? root.theme.dangerBg : root.theme.hoverRowBg)
                        : root.theme.inputBg
                    border.width: 1
                    border.color: btnMouse.containsMouse
                        ? (actionBtn.modelData.danger ? root.theme.dangerColor : root.theme.accentSecondary)
                        : root.theme.dividerColor

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: actionBtn.modelData.icon
                        iconSize: 22
                        color: actionBtn.modelData.danger && btnMouse.containsMouse
                            ? root.theme.dangerColor
                            : root.theme.textPrimary
                    }

                    CyberToolTip {
                        theme: root.theme
                        shown: btnMouse.containsMouse
                        text: actionBtn.modelData.tip
                    }

                    MouseArea {
                        id: btnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (actionBtn.modelData.action === "primary") root.openPrimary();
                            else if (actionBtn.modelData.action === "copyItem") root.copyItem();
                            else if (actionBtn.modelData.action === "copyPath") root.copyPath();
                            else if (actionBtn.modelData.action === "external") root.openExternal();
                            else if (actionBtn.modelData.action === "wallpaper") root.setWallpaper();
                            else if (actionBtn.modelData.action === "trash") root.trashCurrent();
                        }
                    }
                }
            }
        }
    }
}
