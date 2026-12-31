pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import "../../components"
import "../../services"
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes

/**
 * Cockpit Chamfered Clipboard HUD Content wrapped inside VaporTransitionContainer.
 * Exterior gaps remain 0.0 alpha for crisp see-through compositor blur strictly
 * inside the chamfered panes and footer pill.
 */
VaporTransitionContainer {
    id: root

    openDuration: Math.round((Config.options?.appearance?.animations?.panelOpenDuration ?? 680) * (Config.options?.appearance?.animations?.speedScale ?? 1.0))
    closeDuration: Math.round((Config.options?.appearance?.animations?.panelCloseDuration ?? 560) * (Config.options?.appearance?.animations?.speedScale ?? 1.0))
    startDelayMs: 30
    enableRipples: (Config.options?.appearance?.animations?.enabled ?? true) && (Config.options?.appearance?.animations?.panelRipplesEnabled ?? true)
    glowCoreColor: clipTheme.accent
    glowEdgeColor: clipTheme.secondary

    property string searchQuery: ""
    property string activeFilter: "all"
    property string mode: "NORMAL" // "NORMAL" | "SEARCH"
    property string pendingChord: "" // "" | "g" | "d"
    property bool _selectTopOnRefresh: false
    readonly property var filterOrder: ["all", "image", "code", "url", "color", "text"]
    readonly property bool isEditingPreview: previewPane.editing
    readonly property string activeModeLabel: isEditingPreview
        ? "EDIT"
        : (pendingChord !== "" ? `${pendingChord}_` : mode)

    readonly property ClipboardTheme clipTheme: ClipboardTheme {
        id: clipTheme
    }

    readonly property var filteredEntries: Cliphist.filterEntries(root.searchQuery, root.activeFilter)
    readonly property string topHistoryEntry: Cliphist.entries.length > 0 ? Cliphist.entries[0] : ""
    readonly property string selectedEntry: {
        if (filteredEntries.length === 0) return "";
        const idx = Math.max(0, Math.min(entriesList.currentIndex, filteredEntries.length - 1));
        return filteredEntries[idx] ?? "";
    }

    Timer {
        id: chordTimer
        interval: 500
        repeat: false
        onTriggered: root.pendingChord = ""
    }

    function clearChord() {
        chordTimer.stop();
        root.pendingChord = "";
    }

    function focusNormal() {
        root.clearChord();
        root.mode = "NORMAL";
        hudStage.forceActiveFocus();
    }

    function focusSearch() {
        root.clearChord();
        root.mode = "SEARCH";
        searchInput.forceActiveFocus();
        searchInput.selectAll();
    }

    function jumpToIndex(idx) {
        const total = entriesList.count;
        if (total <= 0) return;
        const clamped = Math.max(0, Math.min(total - 1, idx));
        entriesList.currentIndex = clamped;
        if (clamped === 0)
            entriesList.positionViewAtBeginning();
        else if (clamped === total - 1)
            entriesList.positionViewAtEnd();
        else
            entriesList.positionViewAtIndex(clamped, ListView.Contain);
    }

    function cycleFilter(step) {
        const idx = filterOrder.indexOf(root.activeFilter);
        const cur = idx >= 0 ? idx : 0;
        root.activeFilter = filterOrder[(cur + step + filterOrder.length) % filterOrder.length];
        entriesList.currentIndex = 0;
        entriesList.positionViewAtBeginning();
    }

    function moveSelection(delta) {
        const total = entriesList.count;
        if (total <= 0) return;
        let next = entriesList.currentIndex + delta;
        if (next < 0) next = total - 1;
        else if (next >= total) next = 0;
        entriesList.currentIndex = next;
        entriesList.positionViewAtIndex(next, ListView.Contain);
    }

    function copyAndClose(entryStr) {
        const target = entryStr || root.selectedEntry;
        if (!target) return;
        Cliphist.copy(target);
        root.dismiss();
    }

    function deleteSelected() {
        const target = root.selectedEntry;
        if (!target) return;
        const prevIdx = entriesList.currentIndex;
        Cliphist.deleteEntry(target);
        Qt.callLater(() => {
            if (entriesList.count > 0)
                entriesList.currentIndex = Math.max(0, Math.min(prevIdx, entriesList.count - 1));
        });
    }

    onFilteredEntriesChanged: {
        if (entriesList.count === 0) {
            entriesList.currentIndex = -1;
        } else if (entriesList.currentIndex < 0 || entriesList.currentIndex >= entriesList.count) {
            entriesList.currentIndex = 0;
        }
    }

    onOpenStarted: {
        Cliphist.refresh();
        Qt.callLater(() => root.focusNormal());
    }

    Connections {
        target: Cliphist
        function onEntriesChanged() {
            if (root._selectTopOnRefresh && entriesList.count > 0) {
                root._selectTopOnRefresh = false;
                entriesList.currentIndex = 0;
                entriesList.positionViewAtBeginning();
            }
        }
    }

    Item {
        id: hudStage
        anchors {
            fill: parent
            margins: 28
        }
        focus: true

        Keys.onPressed: event => {
            if (root.isEditingPreview) {
                root.clearChord();
                if (event.key === Qt.Key_Escape) {
                    previewPane.cancelEdit(true);
                    event.accepted = true;
                } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_S) {
                    previewPane.saveEdit();
                    event.accepted = true;
                }
                return;
            }

            const ctrl = Boolean(event.modifiers & Qt.ControlModifier);
            const shift = Boolean(event.modifiers & Qt.ShiftModifier);

            // Handle pending two-key Vim chords (`gg` top, `dd` delete)
            if (root.pendingChord === "g") {
                root.clearChord();
                if (!ctrl && !shift && event.key === Qt.Key_G) {
                    root.jumpToIndex(0);
                    event.accepted = true;
                    return;
                }
            } else if (root.pendingChord === "d") {
                root.clearChord();
                if (!ctrl && !shift && event.key === Qt.Key_D) {
                    root.deleteSelected();
                    event.accepted = true;
                    return;
                }
            }

            if (event.key === Qt.Key_Escape) {
                root.clearChord();
                root.dismiss();
                event.accepted = true;
            } else if (!ctrl && event.text === "/") {
                root.focusSearch();
                event.accepted = true;
            } else if (!ctrl && shift && event.key === Qt.Key_G) {
                root.jumpToIndex(entriesList.count - 1);
                event.accepted = true;
            } else if (!ctrl && !shift && event.key === Qt.Key_G) {
                root.pendingChord = "g";
                chordTimer.restart();
                event.accepted = true;
            } else if (!ctrl && !shift && event.key === Qt.Key_D) {
                root.pendingChord = "d";
                chordTimer.restart();
                event.accepted = true;
            } else if (!ctrl && !shift && event.key === Qt.Key_E) {
                if (previewPane.isEditableType)
                    previewPane.startEdit();
                event.accepted = true;
            } else if (event.key === Qt.Key_Tab) {
                root.cycleFilter(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Backtab) {
                root.cycleFilter(-1);
                event.accepted = true;
            } else if ((!ctrl && !shift && event.key === Qt.Key_J) || event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_N)) {
                root.moveSelection(1);
                event.accepted = true;
            } else if ((!ctrl && !shift && event.key === Qt.Key_K) || event.key === Qt.Key_Up || (ctrl && event.key === Qt.Key_P)) {
                root.moveSelection(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.copyAndClose(root.selectedEntry);
                event.accepted = true;
            } else if (shift && event.key === Qt.Key_Delete) {
                Cliphist.wipe();
                event.accepted = true;
            } else if (event.key === Qt.Key_Delete || (ctrl && event.key === Qt.Key_D)) {
                root.deleteSelected();
                event.accepted = true;
            }
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 12

            // 1. TOP CHAMFERED SEARCH RIBBON
            ChamferedFrame {
                id: searchRibbon
                Layout.fillWidth: true
                Layout.preferredHeight: 54
                fillColor: root.clipTheme.paneBg
                borderColor: root.clipTheme.borderStrong
                innerGlowColor: root.clipTheme.innerGlow
                borderWidth: 1.4
                chamfer: 9

                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: 16
                        rightMargin: 14
                    }
                    spacing: 12

                    // Hollowed Arch Crest Emblem
                    Item {
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: 26
                        implicitHeight: 26

                        Shape {
                            width: 214
                            height: 214
                            transformOrigin: Item.TopLeft
                            scale: 26 / 214
                            preferredRendererType: Shape.CurveRenderer

                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: ColorUtils.applyAlpha(root.clipTheme.accent, 0.30)
                                strokeWidth: 20
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin
                                PathSvg {
                                    path: "M 106.917,11.651 C 98.46,32.385 93.359,45.948 83.943,66.066 C 89.716,72.186 96.802,79.312 108.31,87.361 C 95.938,82.27 87.499,77.158 81.192,71.854 C 69.141,97 50.262,132.818 11.949,201.659 C 42.062,184.274 65.404,173.556 87.159,169.467 C 86.225,165.449 85.694,161.103 85.73,156.568 L 85.765,155.604 C 86.243,136.311 96.279,121.475 108.168,122.483 C 120.056,123.49 129.297,139.956 128.819,159.248 C 128.729,162.878 128.32,166.371 127.604,169.61 C 149.123,173.819 172.216,184.509 201.921,201.659 C 196.064,190.875 190.836,181.154 185.843,171.896 C 177.979,165.801 169.776,157.868 153.043,149.28 C 164.544,152.268 172.779,155.716 179.197,159.57 C 128.435,65.06 124.325,52.501 106.917,11.651 Z"
                                }
                            }

                            ShapePath {
                                fillColor: ColorUtils.applyAlpha(root.clipTheme.accent, 0.12)
                                strokeColor: root.clipTheme.accentBright
                                strokeWidth: 10
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin
                                PathSvg {
                                    path: "M 106.917,11.651 C 98.46,32.385 93.359,45.948 83.943,66.066 C 89.716,72.186 96.802,79.312 108.31,87.361 C 95.938,82.27 87.499,77.158 81.192,71.854 C 69.141,97 50.262,132.818 11.949,201.659 C 42.062,184.274 65.404,173.556 87.159,169.467 C 86.225,165.449 85.694,161.103 85.73,156.568 L 85.765,155.604 C 86.243,136.311 96.279,121.475 108.168,122.483 C 120.056,123.49 129.297,139.956 128.819,159.248 C 128.729,162.878 128.32,166.371 127.604,169.61 C 149.123,173.819 172.216,184.509 201.921,201.659 C 196.064,190.875 190.836,181.154 185.843,171.896 C 177.979,165.801 169.776,157.868 153.043,149.28 C 164.544,152.268 172.779,155.716 179.197,159.57 C 128.435,65.06 124.325,52.501 106.917,11.651 Z"
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 22
                        color: root.clipTheme.dividerColor
                        Layout.alignment: Qt.AlignVCenter
                    }

                    SearchReticleIcon {
                        size: 20
                        accentColor: root.clipTheme.accentBright
                        glowColor: root.clipTheme.accent
                        active: searchInput.activeFocus || root.searchQuery.length > 0
                        Layout.alignment: Qt.AlignVCenter
                    }

                    // Search text field (press `/` in NORMAL mode to focus)
                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        text: root.searchQuery
                        font.family: root.clipTheme.uiFont
                        font.pixelSize: 16
                        color: root.clipTheme.textPrimary
                        selectionColor: root.clipTheme.accent
                        selectedTextColor: root.clipTheme.accentFg
                        clip: true
                        focus: false

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: searchInput.text.length === 0
                            text: Translation.tr("Search clipboard...")
                            font: searchInput.font
                            color: root.clipTheme.textMuted
                        }

                        onActiveFocusChanged: {
                            if (activeFocus) {
                                root.clearChord();
                                root.mode = "SEARCH";
                            } else if (root.mode === "SEARCH") {
                                root.mode = "NORMAL";
                            }
                        }

                        onTextEdited: root.searchQuery = text

                        Keys.onPressed: event => {
                            if (root.isEditingPreview) {
                                if (event.key === Qt.Key_Escape) {
                                    previewPane.cancelEdit(true);
                                    event.accepted = true;
                                } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_S) {
                                    previewPane.saveEdit();
                                    event.accepted = true;
                                }
                                return;
                            }
                            if (event.key === Qt.Key_Escape) {
                                root.searchQuery = "";
                                searchInput.text = "";
                                root.focusNormal();
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                root.focusNormal();
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Tab) {
                                root.cycleFilter(1);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Backtab) {
                                root.cycleFilter(-1);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Down || ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_N)) {
                                root.moveSelection(1);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Up || ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_P)) {
                                root.moveSelection(-1);
                                event.accepted = true;
                            }
                        }
                    }

                    // `/` Search / `×` Clear keycap badge (matching Wi-Fi & Bluetooth)
                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: 26
                        implicitHeight: 26
                        radius: 5
                        color: root.mode === "SEARCH"
                            ? ColorUtils.applyAlpha(root.clipTheme.accent, 0.24)
                            : root.clipTheme.chipBg
                        border.width: 1
                        border.color: root.mode === "SEARCH"
                            ? root.clipTheme.accentBright
                            : root.clipTheme.borderSoft

                        Text {
                            anchors.centerIn: parent
                            text: root.searchQuery.length > 0 ? "×" : "/"
                            font.family: root.clipTheme.monoFont
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            color: root.mode === "SEARCH" ? root.clipTheme.accentBright : root.clipTheme.textSecondary
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.searchQuery.length > 0) {
                                    root.searchQuery = "";
                                    searchInput.text = "";
                                    root.focusNormal();
                                } else {
                                    root.focusSearch();
                                }
                            }
                        }
                    }

                    // Active Type Filter Chip (`ALL / IMAGE / CODE / URL / COLOR / TEXT`)
                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: filterChipRow.implicitWidth + 16
                        implicitHeight: 28
                        radius: 5
                        color: root.activeFilter !== "all"
                            ? ColorUtils.applyAlpha(root.clipTheme.accent, 0.22)
                            : root.clipTheme.chipBg
                        border.width: 1
                        border.color: root.activeFilter !== "all"
                            ? root.clipTheme.accentBright
                            : root.clipTheme.borderSoft

                        Row {
                            id: filterChipRow
                            anchors.centerIn: parent
                            spacing: 6
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "filter_list"
                                iconSize: 13
                                color: root.clipTheme.accentBright
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: `${root.activeFilter.toUpperCase()} (${root.filteredEntries.length})`
                                font.family: root.clipTheme.monoFont
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                color: root.clipTheme.textPrimary
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.cycleFilter(1)
                        }
                    }

                    // Tab keycap badge
                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: tabCapTxt.implicitWidth + 14
                        implicitHeight: 26
                        radius: 5
                        color: root.clipTheme.chipBg
                        border.width: 1
                        border.color: root.clipTheme.borderSoft
                        Text {
                            id: tabCapTxt
                            anchors.centerIn: parent
                            text: "Tab"
                            font.family: root.clipTheme.monoFont
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: root.clipTheme.textSecondary
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.cycleFilter(1)
                        }
                    }
                }
            }

            // 2. TWO-COLUMN CHAMFERED PANES (58% List / 42% Live Preview)
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 12

                // LEFT PANE: Typed Clipboard Entry Stack
                ChamferedFrame {
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    Layout.preferredWidth: 58
                    fillColor: root.clipTheme.paneBg
                    borderColor: root.clipTheme.borderStrong
                    innerGlowColor: root.clipTheme.innerGlow
                    borderWidth: 1.3
                    chamfer: 12

                    Item {
                        anchors {
                            fill: parent
                            margins: 14
                        }

                        ListView {
                            id: entriesList
                            anchors.fill: parent
                            rightMargin: listScrollBar.visible ? 10 : 0
                            clip: true
                            spacing: 8
                            reuseItems: false
                            boundsBehavior: Flickable.StopAtBounds
                            model: root.filteredEntries
                            currentIndex: 0

                            property bool scrollBarVisible: false
                            Timer {
                                id: listScrollHold
                                interval: 950
                                repeat: false
                                onTriggered: entriesList.scrollBarVisible = false
                            }
                            function _bumpScrollBar() {
                                if (entriesList.contentHeight > entriesList.height + 1) {
                                    entriesList.scrollBarVisible = true;
                                    listScrollHold.restart();
                                }
                            }
                            onContentYChanged: _bumpScrollBar()
                            onMovingChanged: if (moving) _bumpScrollBar()

                            ScrollBar.vertical: ScrollBar {
                                id: listScrollBar
                                policy: ScrollBar.AlwaysOn
                                width: 6
                                topPadding: 2
                                bottomPadding: 2
                                active: entriesList.scrollBarVisible || hovered || pressed
                                visible: entriesList.contentHeight > entriesList.height + 1

                                background: Rectangle {
                                    implicitWidth: 6
                                    radius: 3
                                    color: ColorUtils.applyAlpha("#ffffff", 0.06)
                                    opacity: listScrollBar.active ? 1.0 : 0.0
                                    Behavior on opacity { NumberAnimation { duration: 220 } }
                                }

                                contentItem: Rectangle {
                                    implicitWidth: 6
                                    radius: 3
                                    color: (listScrollBar.pressed || listScrollBar.hovered)
                                        ? root.clipTheme.accentBright
                                        : ColorUtils.applyAlpha(root.clipTheme.accentBright, 0.78)
                                    opacity: listScrollBar.active ? 1.0 : 0.0
                                    Behavior on opacity { NumberAnimation { duration: 220 } }
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                }
                            }

                            delegate: ClipboardItemRow {
                                id: clipRow
                                required property string modelData
                                required property int index

                                width: entriesList.width - entriesList.rightMargin
                                theme: root.clipTheme
                                rawEntry: modelData
                                isCurrent: ListView.isCurrentItem
                                isLatest: modelData === root.topHistoryEntry && root.searchQuery === "" && root.activeFilter === "all"
                                blurImage: Cliphist.shouldBlurEntry(root.filteredEntries, index)

                                onSelectedRequested: {
                                    if (!root.isEditingPreview)
                                        entriesList.currentIndex = index;
                                }
                                onActivated: {
                                    if (root.isEditingPreview) {
                                        previewPane.cancelEdit(false);
                                        entriesList.currentIndex = index;
                                    } else {
                                        root.copyAndClose(modelData);
                                    }
                                }
                                onDeleteRequested: {
                                    entriesList.currentIndex = index;
                                    root.deleteSelected();
                                }
                            }
                        }

                        // Empty state indicator
                        Column {
                            anchors.centerIn: parent
                            spacing: 8
                            visible: entriesList.count === 0
                            MaterialSymbol {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "content_paste_off"
                                iconSize: 32
                                color: root.clipTheme.textMuted
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.searchQuery !== "" || root.activeFilter !== "all"
                                    ? Translation.tr("NO MATCHING CLIPBOARD ITEMS")
                                    : Translation.tr("CLIPBOARD HISTORY EMPTY")
                                font.family: root.clipTheme.monoFont
                                font.pixelSize: 12
                                font.weight: Font.Bold
                                color: root.clipTheme.accentBright
                            }
                        }
                    }
                }

                // RIGHT PANE: Full Live Preview & Timestamp Telemetry
                ChamferedFrame {
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    Layout.preferredWidth: 42
                    fillColor: root.clipTheme.paneBg
                    borderColor: root.clipTheme.borderStrong
                    innerGlowColor: root.clipTheme.innerGlow
                    borderWidth: 1.3
                    chamfer: 12

                    ClipboardPreviewPane {
                        id: previewPane
                        anchors.fill: parent
                        theme: root.clipTheme
                        rawEntry: root.selectedEntry
                        blurImage: Cliphist.shouldBlurEntry(
                            root.filteredEntries,
                            entriesList.currentIndex
                        )
                        onEntrySaved: {
                            root._selectTopOnRefresh = true;
                        }
                        onRequestRestoreFocus: root.focusNormal()
                    }
                }
            }

            // 3. BOTTOM CHAMFERED TACTICAL FOOTER PILL
            ChamferedFrame {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: footerRow.implicitWidth + 32
                implicitHeight: 32
                fillColor: root.clipTheme.paneBg
                borderColor: root.clipTheme.borderSoft
                innerGlowColor: "transparent"
                borderWidth: 1.1
                chamfer: 7

                RowLayout {
                    id: footerRow
                    anchors.centerIn: parent
                    spacing: 10

                    // Active Vim mode badge (`NORMAL` / `SEARCH` / `EDIT` / chord)
                    Rectangle {
                        implicitWidth: modePillTxt.implicitWidth + 14
                        implicitHeight: 20
                        radius: 4
                        color: root.isEditingPreview || root.mode === "SEARCH" || root.pendingChord !== ""
                            ? ColorUtils.applyAlpha(root.clipTheme.accent, 0.24)
                            : root.clipTheme.chipBg
                        border.width: 1
                        border.color: root.isEditingPreview || root.mode === "SEARCH" || root.pendingChord !== ""
                            ? root.clipTheme.accentBright
                            : root.clipTheme.borderSoft
                        Text {
                            id: modePillTxt
                            anchors.centerIn: parent
                            text: root.activeModeLabel
                            font.family: root.clipTheme.monoFont
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: root.isEditingPreview || root.mode === "SEARCH" || root.pendingChord !== ""
                                ? root.clipTheme.accentBright
                                : root.clipTheme.textPrimary
                        }
                    }

                    Repeater {
                        readonly property var items: root.isEditingPreview
                            ? [
                                "[ Ctrl+N/P/H/L Move ]",
                                "[ Ctrl+W Del Word ]",
                                "[ Ctrl+S Save ]",
                                "[ Esc Cancel ]"
                            ]
                            : (root.mode === "SEARCH"
                                ? [
                                    "[ Enter Apply ]",
                                    "[ Up/Down Nav ]",
                                    "[ Tab Filter ]",
                                    "[ Esc Clear ]"
                                ]
                                : [
                                    "[ j/k Nav ]",
                                    "[ gg/G Top/Bot ]",
                                    "[ / Search ]",
                                    "[ e Edit ]",
                                    "[ dd Del ]",
                                    "[ Tab Filter ]",
                                    "[ Enter Copy ]",
                                    "[ Esc Close ]"
                                ])
                        model: items
                        delegate: Row {
                            id: fDelegate
                            required property string modelData
                            required property int index
                            spacing: 10
                            Text {
                                text: fDelegate.modelData
                                font.family: root.clipTheme.monoFont
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                color: root.clipTheme.textSecondary
                            }
                            Text {
                                visible: fDelegate.index < (root.isEditingPreview ? 3 : (root.mode === "SEARCH" ? 3 : 7))
                                text: "·"
                                font.family: root.clipTheme.monoFont
                                font.pixelSize: 11
                                color: root.clipTheme.accentBright
                            }
                        }
                    }

                    Row {
                        spacing: 3
                        Repeater {
                            model: 5
                            delegate: Rectangle {
                                required property int index
                                width: 2
                                height: 10
                                rotation: 20
                                radius: 1
                                color: index >= 3 ? root.clipTheme.accentBright : root.clipTheme.borderSoft
                            }
                        }
                    }
                }
            }
        }
    }
}
