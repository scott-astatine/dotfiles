pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import "../../components"
import "../../services"
import QtQuick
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
    readonly property var filterOrder: ["all", "image", "code", "url", "color", "text"]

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

    function focusSearch() {
        searchInput.forceActiveFocus();
        searchInput.selectAll();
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
        Qt.callLater(() => root.focusSearch());
    }

    Item {
        id: hudStage
        anchors {
            fill: parent
            margins: 28
        }
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                root.dismiss();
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
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.copyAndClose(root.selectedEntry);
                event.accepted = true;
            } else if ((event.modifiers & Qt.ShiftModifier) && event.key === Qt.Key_Delete) {
                Cliphist.wipe();
                event.accepted = true;
            } else if (event.key === Qt.Key_Delete || ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_D)) {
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
                            anchors.fill: parent
                            vendorExtensionsEnabled: false
                            ShapePath {
                                strokeWidth: 1.6
                                strokeColor: root.clipTheme.accentBright
                                fillColor: ColorUtils.applyAlpha(root.clipTheme.accent, 0.14)
                                joinStyle: ShapePath.MiterJoin
                                startX: 13; startY: 2
                                PathLine { x: 18.2; y: 12.2 }
                                PathLine { x: 14.8; y: 10.6 }
                                PathLine { x: 17.5; y: 16.0 }
                                PathLine { x: 24.0; y: 24.2 }
                                PathLine { x: 17.6; y: 21.8 }
                                PathQuad { x: 13.0; y: 16.2; controlX: 16.2; controlY: 16.4 }
                                PathQuad { x: 8.4; y: 21.8; controlX: 9.8; controlY: 16.4 }
                                PathLine { x: 2.0; y: 24.2 }
                                PathLine { x: 8.5; y: 16.0 }
                                PathLine { x: 10.8; y: 11.4 }
                                PathLine { x: 13.0; y: 2.0 }
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 22
                        color: root.clipTheme.dividerColor
                        Layout.alignment: Qt.AlignVCenter
                    }

                    MaterialSymbol {
                        text: "search"
                        iconSize: 18
                        color: root.clipTheme.textSecondary
                        Layout.alignment: Qt.AlignVCenter
                    }

                    Text {
                        text: ">"
                        font.family: root.clipTheme.monoFont
                        font.pixelSize: 16
                        font.weight: Font.Bold
                        color: root.clipTheme.accentBright
                        Layout.alignment: Qt.AlignVCenter
                    }

                    // Search text field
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
                        focus: true

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: searchInput.text.length === 0
                            text: Translation.tr("Search clipboard...")
                            font: searchInput.font
                            color: root.clipTheme.textMuted
                        }

                        onTextEdited: root.searchQuery = text

                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Escape) {
                                root.dismiss();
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
                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                root.copyAndClose(root.selectedEntry);
                                event.accepted = true;
                            } else if ((event.modifiers & Qt.ShiftModifier) && event.key === Qt.Key_Delete) {
                                Cliphist.wipe();
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Delete || ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_D)) {
                                root.deleteSelected();
                                event.accepted = true;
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
                            clip: true
                            spacing: 8
                            reuseItems: true
                            boundsBehavior: Flickable.StopAtBounds
                            model: root.filteredEntries
                            currentIndex: 0

                            delegate: ClipboardItemRow {
                                id: clipRow
                                required property string modelData
                                required property int index

                                width: entriesList.width
                                theme: root.clipTheme
                                rawEntry: modelData
                                isCurrent: ListView.isCurrentItem
                                isLatest: modelData === root.topHistoryEntry && root.searchQuery === "" && root.activeFilter === "all"
                                blurImage: Cliphist.shouldBlurEntry(root.filteredEntries, index)

                                onSelectedRequested: entriesList.currentIndex = index
                                onActivated: root.copyAndClose(modelData)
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
                        anchors.fill: parent
                        theme: root.clipTheme
                        rawEntry: root.selectedEntry
                        blurImage: Cliphist.shouldBlurEntry(
                            root.filteredEntries,
                            entriesList.currentIndex
                        )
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

                    Repeater {
                        model: [
                            "[ Ctrl+N / Ctrl+P Navigate ]",
                            "[ Tab Filter ]",
                            "[ Enter Copy ]",
                            "[ Ctrl+D / Del Delete ]",
                            "[ Shift+Del Wipe ]",
                            "[ Esc Close ]"
                        ]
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
                                visible: fDelegate.index < 5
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
