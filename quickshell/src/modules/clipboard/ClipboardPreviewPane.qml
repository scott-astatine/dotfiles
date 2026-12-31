pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import "../../components"
import "../../services"
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

/**
 * Right-column Clipboard Inspector Pane (~42%):
 * Renders high-resolution image previews, syntax-monospace code blocks, URL details,
 * live color swatches, inline edit/save mode for all text-based entries (`text`, `code`,
 * `url`, `color`), plus copied timestamp & format telemetry at bottom.
 */
Item {
    id: root

    required property var theme
    property string rawEntry: ""
    property bool blurImage: false

    property bool editing: false
    property bool _waitingForFullDecode: false
    property string _originalText: ""
    property string _editingRawEntry: ""
    property string _editingEntryId: ""
    property string draftText: ""

    signal copyRequested()
    signal deleteRequested()
    signal entrySaved(string newText)
    signal requestRestoreFocus()

    readonly property var meta: rawEntry ? Cliphist.classifyEntry(rawEntry) : null
    readonly property string itemType: meta?.type ?? ""
    readonly property string entryId: meta?.id ?? ""
    readonly property bool isEditableType: rawEntry !== "" && itemType !== "image"
    readonly property bool fullTextReady: isEditableType && entryId !== "" && Cliphist.activeDecodedTextLoadedId === entryId
    readonly property string decodedImgUrl: (itemType === "image" && entryId)
        ? (Cliphist.decodedImages[entryId] ?? "")
        : ""
    readonly property string fullTextBody: {
        if (!rawEntry || itemType === "image") return "";
        if (Cliphist.activeDecodedTextId === entryId && Cliphist.activeDecodedText.length > 0)
            return Cliphist.activeDecodedText;
        return Cliphist.entryBody(rawEntry);
    }
    readonly property string activeDisplayText: editing ? draftText : fullTextBody
    readonly property bool hasChanges: editing && draftText !== _originalText
    readonly property bool canSave: editing && hasChanges && draftText.length > 0
    readonly property var liveColorInfo: {
        if (itemType !== "color") return null;
        if (editing)
            return Cliphist.parseColorInfo(draftText) ?? meta?.colorInfo ?? null;
        return meta?.colorInfo ?? null;
    }
    readonly property string liveUrlHost: {
        if (itemType !== "url") return "";
        const src = (editing ? draftText : fullTextBody).trim();
        const m = src.match(/^https?:\/\/([^/?#]+)/i);
        return m ? m[1] : (meta?.urlHost ?? "");
    }
    readonly property string timestampLine: entryId ? Cliphist.formatCopiedTimestamp(entryId) : ""

    function handleEditorKey(editor, event, isMultiline) {
        const ctrl = Boolean(event.modifiers & Qt.ControlModifier);
        if (!ctrl) return false;

        if (event.key === Qt.Key_H) {
            editor.cursorPosition = Math.max(0, editor.cursorPosition - 1);
            event.accepted = true;
            return true;
        }
        if (event.key === Qt.Key_L) {
            editor.cursorPosition = Math.min(editor.length, editor.cursorPosition + 1);
            event.accepted = true;
            return true;
        }
        if (isMultiline && event.key === Qt.Key_N) {
            const cr = editor.cursorRectangle;
            editor.cursorPosition = editor.positionAt(cr.x, Math.min(Math.max(0, editor.height - 1), cr.y + cr.height * 1.5));
            event.accepted = true;
            return true;
        }
        if (isMultiline && event.key === Qt.Key_P) {
            const cr = editor.cursorRectangle;
            editor.cursorPosition = editor.positionAt(cr.x, Math.max(0, cr.y - cr.height * 0.5));
            event.accepted = true;
            return true;
        }
        if (event.key === Qt.Key_W) {
            if (editor.selectionStart !== editor.selectionEnd) {
                editor.remove(editor.selectionStart, editor.selectionEnd);
                root.draftText = editor.text;
            } else {
                const pos = editor.cursorPosition;
                if (pos > 0) {
                    const before = editor.text.slice(0, pos);
                    let i = pos;
                    while (i > 0 && /\s/.test(before[i - 1])) i--;
                    const isWord = ch => /[A-Za-z0-9_\uAC00-\uD7A3\u3131-\u318E]/.test(ch);
                    if (i > 0 && isWord(before[i - 1])) {
                        while (i > 0 && isWord(before[i - 1])) i--;
                    } else {
                        while (i > 0 && !/\s/.test(before[i - 1]) && !isWord(before[i - 1])) i--;
                    }
                    editor.remove(i, pos);
                    root.draftText = editor.text;
                }
            }
            event.accepted = true;
            return true;
        }
        return false;
    }

    function _focusActiveEditor() {
        Qt.callLater(() => {
            if (!root.editing) return;
            if (root.itemType === "color") {
                colorEditorInput.forceActiveFocus();
                colorEditorInput.cursorPosition = colorEditorInput.length;
            } else if (root.itemType === "url") {
                urlEditorInput.forceActiveFocus();
                urlEditorInput.cursorPosition = urlEditorInput.length;
            } else {
                previewEditTxt.forceActiveFocus();
                previewEditTxt.cursorPosition = previewEditTxt.length;
            }
        });
    }

    function _enterEditModeNow() {
        const sourceText = Cliphist.activeDecodedTextLoadedId === root.entryId
            ? Cliphist.activeDecodedText
            : root.fullTextBody;
        root._waitingForFullDecode = false;
        root._editingEntryId = root.entryId;
        root._editingRawEntry = root.rawEntry;
        root._originalText = sourceText;
        root.draftText = sourceText;
        root.editing = true;
        if (root.itemType === "color")
            colorEditorInput.text = sourceText;
        else if (root.itemType === "url")
            urlEditorInput.text = sourceText;
        else
            previewEditTxt.text = sourceText;
        root._focusActiveEditor();
    }

    function startEdit() {
        if (!root.isEditableType || root.editing)
            return;
        if (root.fullTextReady) {
            root._enterEditModeNow();
        } else {
            root._waitingForFullDecode = true;
            Cliphist.requestTextDecode(root.rawEntry);
        }
    }

    function cancelEdit(restoreFocus = true) {
        const wasEditing = root.editing || root._waitingForFullDecode;
        root._waitingForFullDecode = false;
        root.editing = false;
        root._editingEntryId = "";
        root._editingRawEntry = "";
        root._originalText = "";
        root.draftText = "";
        if (wasEditing && restoreFocus)
            root.requestRestoreFocus();
    }

    function saveEdit() {
        if (!root.editing)
            return;
        if (!root.hasChanges || root.draftText.length === 0) {
            root.cancelEdit(true);
            return;
        }
        const saved = root.draftText;
        const oldRaw = root._editingRawEntry || root.rawEntry;
        if (Cliphist.updateTextEntry(oldRaw, saved, true)) {
            root.editing = false;
            root._waitingForFullDecode = false;
            root._editingEntryId = "";
            root._editingRawEntry = "";
            root._originalText = "";
            root.draftText = "";
            root.entrySaved(saved);
            root.requestRestoreFocus();
        }
    }

    onRawEntryChanged: {
        if ((root.editing || root._waitingForFullDecode) && root.entryId !== root._editingEntryId)
            root.cancelEdit(false);
        if (!rawEntry) return;
        if (itemType === "image") {
            Cliphist.requestImageDecode(rawEntry);
        } else {
            Cliphist.requestTextDecode(rawEntry);
        }
    }

    onFullTextReadyChanged: {
        if (root._waitingForFullDecode && root.fullTextReady && !root.editing)
            root._enterEditModeNow();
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

        // Top Inspector Action Bar (type/edit badge + Edit / Cancel / Save controls)
        RowLayout {
            visible: root.rawEntry !== ""
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                implicitWidth: paneBadgeRow.implicitWidth + 14
                implicitHeight: 24
                radius: 5
                readonly property color badgeTone: {
                    if (root.editing)
                        return root.theme.accentBright;
                    switch (root.itemType) {
                    case "image": return root.theme.accentBright;
                    case "code": return "#7cc4fa";
                    case "url": return "#9bb4ff";
                    case "color": return "#6fe3c1";
                    default: return root.theme.textSecondary;
                    }
                }
                color: ColorUtils.applyAlpha(badgeTone, root.editing ? 0.22 : 0.14)
                border.width: 1
                border.color: ColorUtils.applyAlpha(badgeTone, root.editing ? 0.85 : 0.45)

                Row {
                    id: paneBadgeRow
                    anchors.centerIn: parent
                    spacing: 5
                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: {
                            if (root.editing) return "edit_note";
                            if (root._waitingForFullDecode) return "hourglass_top";
                            switch (root.itemType) {
                            case "image": return "image";
                            case "code": return "code";
                            case "url": return "link";
                            case "color": return "palette";
                            default: return "notes";
                            }
                        }
                        iconSize: 13
                        color: parent.parent.badgeTone
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.editing
                            ? Translation.tr("EDITING")
                            : (root._waitingForFullDecode
                                ? Translation.tr("LOADING...")
                                : (root.meta?.badge ?? "TEXT"))
                        font.family: root.theme.monoFont
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: parent.parent.badgeTone
                    }
                }
            }

            Text {
                visible: root.editing && root.hasChanges
                text: Translation.tr("UNSAVED")
                font.family: root.theme.monoFont
                font.pixelSize: 10
                font.weight: Font.Bold
                color: root.theme.accentBright
            }

            Item { Layout.fillWidth: true }

            // Edit Button (shown for text / code / url / color when not editing)
            Rectangle {
                visible: root.isEditableType && !root.editing
                implicitWidth: editBtnRow.implicitWidth + 18
                implicitHeight: 26
                radius: 5
                color: editBtnMouse.containsMouse
                    ? ColorUtils.applyAlpha(root.theme.accent, 0.28)
                    : root.theme.chipBg
                border.width: 1
                border.color: editBtnMouse.containsMouse
                    ? root.theme.accentBright
                    : root.theme.borderSoft

                Behavior on color { ColorAnimation { duration: 100 } }
                Behavior on border.color { ColorAnimation { duration: 100 } }

                Row {
                    id: editBtnRow
                    anchors.centerIn: parent
                    spacing: 5
                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "edit"
                        iconSize: 13
                        color: root.theme.accentBright
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Translation.tr("EDIT")
                        font.family: root.theme.monoFont
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: root.theme.textPrimary
                    }
                }

                MouseArea {
                    id: editBtnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.startEdit()
                }
            }

            // Cancel Button (edit mode)
            Rectangle {
                visible: root.editing
                implicitWidth: cancelBtnRow.implicitWidth + 16
                implicitHeight: 26
                radius: 5
                color: cancelBtnMouse.containsMouse
                    ? ColorUtils.applyAlpha("#ff6b6b", 0.18)
                    : root.theme.chipBg
                border.width: 1
                border.color: cancelBtnMouse.containsMouse
                    ? ColorUtils.applyAlpha("#ff6b6b", 0.65)
                    : root.theme.borderSoft

                Row {
                    id: cancelBtnRow
                    anchors.centerIn: parent
                    spacing: 4
                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "close"
                        iconSize: 13
                        color: cancelBtnMouse.containsMouse ? "#ff9e9e" : root.theme.textSecondary
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Translation.tr("CANCEL")
                        font.family: root.theme.monoFont
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: cancelBtnMouse.containsMouse ? "#ffdfdf" : root.theme.textSecondary
                    }
                }

                MouseArea {
                    id: cancelBtnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.cancelEdit(true)
                }
            }

            // Save Button (edit mode — replaces original entry)
            Rectangle {
                visible: root.editing
                implicitWidth: saveBtnRow.implicitWidth + 18
                implicitHeight: 26
                radius: 5
                opacity: root.canSave ? 1.0 : 0.45
                color: root.canSave
                    ? (saveBtnMouse.containsMouse ? root.theme.accentBright : root.theme.accent)
                    : root.theme.chipBg
                border.width: 1
                border.color: root.canSave ? root.theme.borderBright : root.theme.borderSoft

                Behavior on color { ColorAnimation { duration: 100 } }
                Behavior on opacity { NumberAnimation { duration: 120 } }

                Row {
                    id: saveBtnRow
                    anchors.centerIn: parent
                    spacing: 5
                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "save"
                        iconSize: 13
                        color: root.canSave ? root.theme.accentFg : root.theme.textMuted
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Translation.tr("SAVE")
                        font.family: root.theme.monoFont
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: root.canSave ? root.theme.accentFg : root.theme.textMuted
                    }
                }

                MouseArea {
                    id: saveBtnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.canSave
                    cursorShape: root.canSave ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.saveEdit()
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

        // 2. COLOR Inspector (live swatch + editable hex/rgb value)
        Item {
            visible: root.rawEntry !== "" && root.itemType === "color" && root.liveColorInfo !== null
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                anchors.centerIn: parent
                width: Math.min(parent.width, 340)
                spacing: 14

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 148
                    radius: 10
                    color: root.liveColorInfo?.css ?? "transparent"
                    border.width: 1.5
                    border.color: ColorUtils.applyAlpha("#ffffff", 0.35)

                    Behavior on color { ColorAnimation { duration: 120 } }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: colorInfoCol.implicitHeight + 22
                    radius: 8
                    color: root.editing ? "#3605070a" : root.theme.cardBg
                    border.width: root.editing ? 1.4 : 1
                    border.color: root.editing ? root.theme.accentBright : root.theme.borderSoft

                    ColumnLayout {
                        id: colorInfoCol
                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            margins: 14
                        }
                        spacing: 6

                        Text {
                            visible: !root.editing
                            Layout.alignment: Qt.AlignHCenter
                            text: (root.liveColorInfo?.hex ?? "").toUpperCase()
                            font.family: root.theme.monoFont
                            font.pixelSize: 18
                            font.weight: Font.Bold
                            color: root.theme.textPrimary
                        }

                        TextInput {
                            id: colorEditorInput
                            visible: root.editing
                            Layout.fillWidth: true
                            horizontalAlignment: TextInput.AlignHCenter
                            font.family: root.theme.monoFont
                            font.pixelSize: 17
                            font.weight: Font.Bold
                            color: root.theme.textPrimary
                            selectionColor: root.theme.accent
                            selectedTextColor: root.theme.accentFg
                            selectByMouse: true
                            onTextEdited: root.draftText = text
                            Keys.onPressed: event => {
                                if (root.handleEditorKey(colorEditorInput, event, false))
                                    return;
                                if (event.key === Qt.Key_Escape) {
                                    root.cancelEdit(true);
                                    event.accepted = true;
                                } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_S) {
                                    root.saveEdit();
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    root.saveEdit();
                                    event.accepted = true;
                                }
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: root.editing && !Cliphist.parseColorInfo(root.draftText)
                                ? Translation.tr("Enter #hex or rgb(r, g, b)")
                                : (root.liveColorInfo?.rgbLabel ?? "")
                            font.family: root.theme.monoFont
                            font.pixelSize: 11
                            color: root.editing && !Cliphist.parseColorInfo(root.draftText)
                                ? "#ff9e9e"
                                : root.theme.textSecondary
                        }
                    }
                }
            }
        }

        // 3. URL Inspector (live host badge + editable URL box)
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
                    text: root.liveUrlHost.toUpperCase()
                    font.family: root.theme.monoFont
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: root.theme.accentBright
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: Math.max(72, Math.min(220, (root.editing ? urlEditorInput.implicitHeight : urlTextPreview.implicitHeight) + 28))
                    radius: 8
                    color: root.editing ? "#3605070a" : root.theme.cardBg
                    border.width: root.editing ? 1.4 : 1
                    border.color: root.editing ? root.theme.accentBright : root.theme.borderSoft
                    clip: true

                    Flickable {
                        id: urlFlick
                        anchors {
                            fill: parent
                            margins: 12
                        }
                        contentWidth: width
                        contentHeight: root.editing ? urlEditorInput.implicitHeight : urlTextPreview.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        Text {
                            id: urlTextPreview
                            visible: !root.editing
                            width: urlFlick.width
                            textFormat: Text.PlainText
                            text: root.fullTextBody.trim()
                            wrapMode: Text.WrapAnywhere
                            font.family: root.theme.monoFont
                            font.pixelSize: 12
                            color: root.theme.textPrimary
                        }

                        TextEdit {
                            id: urlEditorInput
                            visible: root.editing
                            width: urlFlick.width
                            textFormat: TextEdit.PlainText
                            wrapMode: TextEdit.WrapAnywhere
                            selectByMouse: true
                            font.family: root.theme.monoFont
                            font.pixelSize: 12
                            color: root.theme.textPrimary
                            selectionColor: root.theme.accent
                            selectedTextColor: root.theme.accentFg
                            onTextChanged: {
                                if (root.editing && root.itemType === "url")
                                    root.draftText = text;
                            }
                            Keys.onPressed: event => {
                                if (root.handleEditorKey(urlEditorInput, event, true))
                                    return;
                                if (event.key === Qt.Key_Escape) {
                                    root.cancelEdit(true);
                                    event.accepted = true;
                                } else if ((event.modifiers & Qt.ControlModifier) && (event.key === Qt.Key_S || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                                    root.saveEdit();
                                    event.accepted = true;
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    visible: !root.editing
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

        // 4. CODE & TEXT Inspector (scrollable full decoded preview / inline editor)
        Rectangle {
            visible: root.rawEntry !== "" && (root.itemType === "code" || root.itemType === "text")
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 8
            color: root.editing ? "#4205080c" : "#3605070a"
            border.width: root.editing ? 1.4 : 1
            border.color: root.editing ? root.theme.accentBright : root.theme.borderSoft
            clip: true

            Behavior on border.color { ColorAnimation { duration: 120 } }

            Flickable {
                id: previewFlick
                anchors {
                    fill: parent
                    leftMargin: 12
                    topMargin: 12
                    bottomMargin: 12
                    rightMargin: 12
                }
                contentWidth: width
                contentHeight: Math.max(height, root.editing ? previewEditTxt.implicitHeight : previewReadTxt.implicitHeight)
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                property bool scrollBarVisible: false
                Timer {
                    id: previewScrollHold
                    interval: 950
                    repeat: false
                    onTriggered: previewFlick.scrollBarVisible = false
                }
                function _bumpScrollBar() {
                    if (previewFlick.contentHeight > previewFlick.height + 1) {
                        previewFlick.scrollBarVisible = true;
                        previewScrollHold.restart();
                    }
                }
                onContentYChanged: _bumpScrollBar()
                onMovingChanged: if (moving) _bumpScrollBar()

                ScrollBar.vertical: ScrollBar {
                    id: previewScrollBar
                    policy: ScrollBar.AlwaysOn
                    width: 6
                    x: previewFlick.width - width + 6
                    active: previewFlick.scrollBarVisible || hovered || pressed
                    visible: previewFlick.contentHeight > previewFlick.height + 1

                    background: Rectangle {
                        implicitWidth: 6
                        radius: 3
                        color: ColorUtils.applyAlpha("#ffffff", 0.06)
                        opacity: previewScrollBar.active ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 220 } }
                    }

                    contentItem: Rectangle {
                        implicitWidth: 6
                        radius: 3
                        color: (previewScrollBar.pressed || previewScrollBar.hovered)
                            ? root.theme.accentBright
                            : ColorUtils.applyAlpha(root.theme.accentBright, 0.78)
                        opacity: previewScrollBar.active ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 220 } }
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }
                }

                // Read-only preview (keeps declarative binding intact)
                TextEdit {
                    id: previewReadTxt
                    visible: !root.editing
                    width: previewFlick.width - (previewScrollBar.visible ? 10 : 0)
                    height: Math.max(previewFlick.height, implicitHeight)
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

                // Editable draft surface (unbound text preserves cursor, undo & Korean IME composition)
                TextEdit {
                    id: previewEditTxt
                    visible: root.editing
                    width: previewFlick.width - (previewScrollBar.visible ? 10 : 0)
                    height: Math.max(previewFlick.height, implicitHeight)
                    selectByMouse: true
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                    font.family: root.itemType === "code" ? root.theme.monoFont : root.theme.uiFont
                    font.pixelSize: root.itemType === "code" ? 12 : 13
                    color: root.itemType === "code" ? "#bce3ff" : root.theme.textPrimary
                    selectionColor: root.theme.accent
                    selectedTextColor: root.theme.accentFg
                    onTextChanged: {
                        if (root.editing && (root.itemType === "code" || root.itemType === "text"))
                            root.draftText = text;
                    }
                    onCursorRectangleChanged: {
                        if (!root.editing) return;
                        const cr = cursorRectangle;
                        if (cr.y < previewFlick.contentY)
                            previewFlick.contentY = Math.max(0, cr.y - 8);
                        else if (cr.y + cr.height > previewFlick.contentY + previewFlick.height)
                            previewFlick.contentY = Math.max(0, cr.y + cr.height - previewFlick.height + 8);
                    }
                    Keys.onPressed: event => {
                        if (!root.editing) return;
                        if (root.handleEditorKey(previewEditTxt, event, true))
                            return;
                        if (event.key === Qt.Key_Escape) {
                            root.cancelEdit(true);
                            event.accepted = true;
                        } else if ((event.modifiers & Qt.ControlModifier) && (event.key === Qt.Key_S || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                            root.saveEdit();
                            event.accepted = true;
                        }
                    }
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
                    const txt = root.activeDisplayText;
                    const lines = txt ? txt.split("\n").length : 1;
                    const chars = txt ? txt.length : 0;
                    const modeTag = root.editing ? " · EDIT MODE" : "";
                    return `${lines} line${lines === 1 ? "" : "s"} · ${chars} chars · ${root.meta.format}${modeTag}`;
                }
                font.family: root.theme.monoFont
                font.pixelSize: 11
                color: root.theme.textSecondary
            }
        }
    }
}
