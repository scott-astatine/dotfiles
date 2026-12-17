pragma ComponentBehavior: Bound

import "../../services"
import "../../components"
import "../../core"
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell

Item {
    id: root

    signal dismissStarted()
    signal closed()

    // Independent filtering dimensions (Source x Category x Search)
    property string sourceFilter: "all"       // "all" (IMAGES) | "videos" | "random" | "custom"
    property string categoryFilter: "all"     // "all" | "anime" | "nature" | "architecture" | "cyberpunk" | "abstract" | "minimal"
    property string searchQuery: ""
    property int randomSeed: 1

    readonly property var sourceSpecs: [
        { id: "all", icon: "image", label: "IMAGES" },
        { id: "videos", icon: "movie", label: "VIDEOS" },
        { id: "random", icon: "shuffle", label: "RANDOM" },
        { id: "custom", icon: "folder", label: "CUSTOM" }
    ]

    readonly property var categorySpecs: [
        { id: "all", label: "ALL" },
        { id: "anime", label: "ANIME" },
        { id: "nature", label: "NATURE" },
        { id: "architecture", label: "ARCHITECTURE" },
        { id: "cyberpunk", label: "CYBERPUNK" },
        { id: "abstract", label: "ABSTRACT" },
        { id: "minimal", label: "MINIMAL" }
    ]

    readonly property alias isDismissing: stageRoot.isDismissing
    readonly property alias vaporProgress: stageRoot.vaporProgress
    readonly property alias rippleProgress: stageRoot.rippleProgress
    property real deckSpread: 0.0
    property real hudSlide: 0.0
    property real sweepProgress: 1.0
    property real focusPulse: 1.0
    property real haloSurge: 0.74
    property real _wheelAccum: 0
    property bool _committedClose: false
    property bool folderPopoverOpen: false
    property string customDirDraft: ""
    property int thumbEpoch: 0
    property int currentIndex: 0
    property var filteredItems: []
    property bool _initialPositioned: false
    property bool _carouselReady: false

    readonly property var selectedItem: (filteredItems.length > 0 && currentIndex >= 0 && currentIndex < filteredItems.length)
        ? filteredItems[currentIndex]
        : null
    readonly property bool selectedIsActive: Boolean(selectedItem && selectedItem.path === Wallpapers.committedWallpaperPath)

    // True homogeneous 3D coverflow projection matrix (T2 * P(focal) * Ry(angle) * S(scale) * T1)
    function coverflowMatrix(w, h, angleDeg, scaleVal, focalPx) {
        const u = w * 0.5;
        const v = h * 0.5;
        const th = angleDeg * Math.PI / 180.0;
        const c = Math.cos(th);
        const s = Math.sin(th);
        const sc = scaleVal;
        const k = 1.0 / Math.max(240.0, focalPx);
        const a = sc * (c + u * k * s);
        const b = v * k * sc * s;
        return Qt.matrix4x4(
            a,         0.0,  0.0,       u * (1.0 - a),
            b,         sc,   0.0,       v * (1.0 - sc * (1.0 + u * k * s)),
            0.0,       0.0,  1.0,       0.0,
            k * sc * s, 0.0, 0.0,       1.0 - u * k * sc * s
        );
    }

    function thumbUrlFor(item, preferLarge, _epoch) {
        if (!item) return "";
        const large = Wallpapers.thumb960For(item);
        const small = Wallpapers.thumb320For(item);
        const chosen = preferLarge ? (large || small) : (small || large);
        if (chosen) return "file://" + chosen;
        if (!item.isVideo && item.path) return "file://" + item.path;
        return "";
    }

    function triggerSweep() {
        sweepAnim.restart();
    }

    function rebuildFiltered(preserveSelectedId, jumpRandom) {
        const isRandomSrc = (sourceFilter === "random");
        const catalogRaw = Wallpapers.catalogItems || [];
        if (!root._initialPositioned && sourceFilter === "all" && Wallpapers.committedWallpaperPath) {
            const committedItem = catalogRaw.find(x => x && x.path === Wallpapers.committedWallpaperPath);
            if (committedItem && committedItem.isVideo) {
                sourceFilter = "videos";
            }
        }
        const needle = searchQuery.trim().toLowerCase();
        const cat = categoryFilter;
        const src = sourceFilter;
        const raw = (src === "random") ? (Wallpapers.randomOnlineItems || []) : catalogRaw;
        const prevId = preserveSelectedId !== undefined ? preserveSelectedId : (selectedItem?.id || "");

        const next = [];
        for (let i = 0; i < raw.length; i++) {
            const it = raw[i];
            if (!it) continue;
            const isVid = Boolean(it.isVideo);
            if (src === "all" && isVid) continue;
            if (src === "videos" && !isVid) continue;
            if (src === "random" && isVid) continue;
            if (src === "custom") {
                const srcs = it.sources || [];
                if (srcs.indexOf("custom") === -1) continue;
            }
            if (cat !== "all" && it.category !== cat) continue;
            if (needle) {
                const hay = `${it.title || ""} ${it.fileName || ""} ${it.category || ""} ${it.displayPath || ""}`.toLowerCase();
                if (hay.indexOf(needle) === -1) continue;
            }
            next.push(it);
        }

        let targetIdx = 0;
        if (jumpRandom && next.length > 0) {
            targetIdx = Math.floor(Math.random() * next.length);
            if (next.length > 1 && prevId && next[targetIdx].id === prevId) {
                targetIdx = (targetIdx + 1) % next.length;
            }
        } else if (prevId) {
            const found = next.findIndex(x => x.id === prevId);
            if (found >= 0) targetIdx = found;
        } else if (!root._initialPositioned && !isRandomSrc) {
            const activeIdx = next.findIndex(x => x.path === Wallpapers.committedWallpaperPath);
            if (activeIdx >= 0) targetIdx = activeIdx;
            root._initialPositioned = true;
        }

        filteredItems = next;
        currentIndex = next.length > 0 ? Math.max(0, Math.min(targetIdx, next.length - 1)) : 0;
        if (carouselView.count > 0 && carouselView.currentIndex !== currentIndex) {
            carouselView.currentIndex = currentIndex;
        }
        if (!root._carouselReady && next.length > 0) {
            Qt.callLater(() => {
                if (carouselView.count > 0 && carouselView.currentIndex !== root.currentIndex) {
                    carouselView.positionViewAtIndex(root.currentIndex, PathView.Center);
                }
                root._carouselReady = true;
            });
        }
        requestWindowThumbs();
        previewDebounce.restart();
        triggerSweep();
    }

    function requestWindowThumbs() {
        const len = filteredItems.length;
        if (len === 0) return;
        const batch = [];
        const seen = {};
        const radius = Math.min(4, Math.floor((len - 1) / 2));
        for (let d = -radius; d <= radius; d++) {
            const idx = (currentIndex + d + len) % len;
            const it = filteredItems[idx];
            if (it && !seen[it.id]) {
                seen[it.id] = true;
                batch.push(it);
            }
        }
        if (batch.length > 0) {
            Wallpapers.requestThumbnails(batch);
        }
    }

    function stepCarousel(delta) {
        if (filteredItems.length <= 1) return;
        const nextIdx = (currentIndex + delta + filteredItems.length) % filteredItems.length;
        currentIndex = nextIdx;
        if (carouselView.currentIndex !== nextIdx) {
            carouselView.currentIndex = nextIdx;
        }
    }

    function activateRandomTab(forceFetch = false) {
        sourceFilter = "random";
        const count = (Wallpapers.randomOnlineItems?.length ?? 0);
        if (forceFetch || (count === 0 && !Wallpapers.randomFetching)) {
            Wallpapers.fetchOnlineRandom(false);
        }
        rebuildFiltered("", false);
    }

    function cycleSourceTab(delta) {
        const specs = root.sourceSpecs;
        if (!specs || specs.length === 0) return;
        let idx = specs.findIndex(s => s.id === root.sourceFilter);
        if (idx < 0) idx = 0;
        const nextIdx = (idx + delta + specs.length) % specs.length;
        const nextId = specs[nextIdx].id;
        if (nextId === "random") {
            activateRandomTab(false);
        } else {
            sourceFilter = nextId;
            rebuildFiltered("", false);
        }
    }

    function addCustomDir(rawDir) {
        const clean = String(rawDir || "").trim().replace(/\/+$/, "");
        if (!clean) return;
        const cur = Array.from(Config.options.wallpaperSelector?.customDirs ?? []);
        if (!cur.includes(clean)) {
            cur.push(clean);
            Config.options.wallpaperSelector.customDirs = cur;
        }
        customDirDraft = "";
        sourceFilter = "custom";
        Wallpapers.refreshCatalog(false);
    }

    function removeCustomDir(dirPath) {
        const cur = Array.from(Config.options.wallpaperSelector?.customDirs ?? []);
        const next = cur.filter(d => d !== dirPath);
        Config.options.wallpaperSelector.customDirs = next;
        Wallpapers.refreshCatalog(false);
    }

    function applySelected() {
        if (!selectedItem || Wallpapers.applying) return;
        Wallpapers.apply(selectedItem);
    }

    function dismiss() {
        if (root.isDismissing) return;
        previewDebounce.stop();
        if (!root._committedClose && Wallpapers.previewActive) {
            Wallpapers.revertPreview();
        }
        stageRoot.dismiss();
    }

    function reopen() {
        if (!root.isDismissing) return;
        stageRoot.reopen();
        Qt.callLater(() => root.forceActiveFocus());
    }

    focus: true

    Component.onCompleted: {
        if ((Wallpapers.catalogItems?.length ?? 0) > 0) {
            rebuildFiltered(undefined, false);
        }
        Wallpapers.refreshCatalog(false);
        root.deckSpread = 0.0;
        root.hudSlide = 0.0;
        Qt.callLater(() => root.forceActiveFocus());
    }

    Component.onDestruction: {
        previewDebounce.stop();
        if (!root._committedClose && Wallpapers.previewActive) {
            Wallpapers.revertPreview();
        }
    }

    onCurrentIndexChanged: {
        requestWindowThumbs();
        previewDebounce.restart();
        triggerSweep();
    }

    Connections {
        target: Wallpapers
        function onCatalogUpdated() {
            if (root.sourceFilter !== "random") {
                root.rebuildFiltered(root.selectedItem?.id, false);
            }
        }
        function onRandomOnlineUpdated() {
            if (root.sourceFilter === "random") {
                root.rebuildFiltered(root.selectedItem?.id, false);
            }
        }
        function onThumbnailUpdated(itemId, t320, t960) {
            thumbBatchTimer.restart();
        }
        function onApplied(path) {
            root._committedClose = true;
            root.dismiss();
        }
    }

    ParallelAnimation {
        id: sweepAnim
        NumberAnimation {
            target: root
            property: "sweepProgress"
            from: 0.0
            to: 1.0
            duration: 560
            easing.type: Easing.OutCubic
        }
        SequentialAnimation {
            NumberAnimation {
                target: root
                property: "focusPulse"
                from: 0.985
                to: 1.032
                duration: 180
                easing.type: Easing.OutQuad
            }
            NumberAnimation {
                target: root
                property: "focusPulse"
                to: 1.0
                duration: 300
                easing.type: Easing.OutBack
            }
        }
        SequentialAnimation {
            NumberAnimation {
                target: root
                property: "haloSurge"
                from: 0.48
                to: 0.98
                duration: 180
                easing.type: Easing.OutQuad
            }
            NumberAnimation {
                target: root
                property: "haloSurge"
                to: 0.74
                duration: 360
                easing.type: Easing.OutCubic
            }
        }
    }

    ParallelAnimation {
        id: deckOpenAnim
        NumberAnimation {
            target: root
            property: "deckSpread"
            from: 0.0
            to: 1.0
            duration: 1120
            easing.type: Easing.OutBack
            easing.overshoot: 0.80
        }
        NumberAnimation {
            target: root
            property: "hudSlide"
            from: 0.0
            to: 1.0
            duration: 920
            easing.type: Easing.OutCubic
        }
    }

    ParallelAnimation {
        id: deckCloseAnim
        NumberAnimation {
            target: root
            property: "hudSlide"
            to: 0.0
            duration: 780
            easing.type: Easing.InOutQuad
        }
        NumberAnimation {
            target: root
            property: "deckSpread"
            to: 0.0
            duration: 880
            easing.type: Easing.InOutCubic
        }
    }

    Timer {
        id: thumbBatchTimer
        interval: 45
        repeat: false
        onTriggered: root.thumbEpoch += 1
    }

    Timer {
        id: previewDebounce
        interval: 95
        repeat: false
        onTriggered: {
            if (root.isDismissing || root.vaporProgress <= 0.1 || root._committedClose) return;
            if (root.selectedItem) {
                Wallpapers.preview(root.selectedItem);
            }
        }
    }

    Keys.onTabPressed: event => {
        if (folderPopoverOpen) return;
        if (searchInput.activeFocus) root.forceActiveFocus();
        cycleSourceTab((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
        event.accepted = true;
    }

    Keys.onBacktabPressed: event => {
        if (folderPopoverOpen) return;
        if (searchInput.activeFocus) root.forceActiveFocus();
        cycleSourceTab(-1);
        event.accepted = true;
    }

    Keys.onPressed: event => {
        const key = event.key;
        const text = event.text || "";
        const ctrl = Boolean(event.modifiers & Qt.ControlModifier);

        if (folderPopoverOpen && key === Qt.Key_Escape) {
            folderPopoverOpen = false;
            root.forceActiveFocus();
            event.accepted = true;
            return;
        }

        if (searchInput.activeFocus) {
            if (key === Qt.Key_Escape) {
                if (searchQuery.length > 0) {
                    searchQuery = "";
                    searchInput.text = "";
                    rebuildFiltered("", false);
                } else {
                    root.forceActiveFocus();
                }
                event.accepted = true;
                return;
            }
            if (key === Qt.Key_Return || key === Qt.Key_Enter) {
                root.forceActiveFocus();
                event.accepted = true;
                return;
            }
            return;
        }

        if (key === Qt.Key_Escape || (!ctrl && text === "q")) {
            dismiss();
            event.accepted = true;
        } else if (key === Qt.Key_Left || (!ctrl && text === "h")) {
            stepCarousel(-1);
            event.accepted = true;
        } else if (key === Qt.Key_Right || (!ctrl && text === "l")) {
            stepCarousel(1);
            event.accepted = true;
        } else if (key === Qt.Key_Home || (!ctrl && text === "H")) {
            if (filteredItems.length > 0) {
                currentIndex = 0;
                carouselView.currentIndex = 0;
            }
            event.accepted = true;
        } else if (key === Qt.Key_End || (!ctrl && text === "G")) {
            if (filteredItems.length > 0) {
                currentIndex = filteredItems.length - 1;
                carouselView.currentIndex = filteredItems.length - 1;
            }
            event.accepted = true;
        } else if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            applySelected();
            event.accepted = true;
        } else if (text === "/") {
            searchInput.forceActiveFocus();
            event.accepted = true;
        } else if (!ctrl && (text === "r" || text === "R")) {
            activateRandomTab(true);
            event.accepted = true;
        } else if (key === Qt.Key_Tab || key === Qt.Key_Backtab) {
            const reverse = key === Qt.Key_Backtab || Boolean(event.modifiers & Qt.ShiftModifier);
            cycleSourceTab(reverse ? -1 : 1);
            event.accepted = true;
        } else if (!ctrl && text >= "1" && text <= "7") {
            const cIdx = parseInt(text, 10) - 1;
            if (cIdx >= 0 && cIdx < categorySpecs.length) {
                categoryFilter = categorySpecs[cIdx].id;
                rebuildFiltered("", false);
            }
            event.accepted = true;
        }
    }

    // Frameless Open Frosted Canvas wrapped in reusable GPU GLSL Vapor/Plasma Dissolve
    VaporTransitionContainer {
        id: stageRoot
        anchors.fill: parent
        openDuration: 1050
        closeDuration: 960
        rippleOpenDuration: 1120
        rippleCloseDuration: 920
        enableRipples: false
        onOpenStarted: {
            deckCloseAnim.stop();
            deckOpenAnim.restart();
        }
        onDismissStarted: {
            deckOpenAnim.stop();
            deckCloseAnim.restart();
            root.dismissStarted();
        }
        onClosed: root.closed()

        // Very light translucent desktop tint (strictly < 0.25 alpha so Hyprland skips heavy 4-pass blur)
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(Appearance.semantic.background.r, Appearance.semantic.background.g, Appearance.semantic.background.b, 0.21) }
                GradientStop { position: 0.48; color: Qt.rgba(Appearance.semantic.background.r, Appearance.semantic.background.g, Appearance.semantic.background.b, 0.14) }
                GradientStop { position: 1.0; color: Qt.rgba(Appearance.semantic.background.r, Appearance.semantic.background.g, Appearance.semantic.background.b, 0.22) }
            }
        }

        // Ultra-fine subtle cyberpunk scanlines across canvas
        Canvas {
            anchors.fill: parent
            opacity: 0.018
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                ctx.fillStyle = "#ffffff";
                for (let y = 0; y < height; y += 3) {
                    ctx.fillRect(0, y, width, 1);
                }
            }
        }

        // Clicking open empty backdrop closes & reverts preview cleanly
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onClicked: {
                if (root.folderPopoverOpen) {
                    root.folderPopoverOpen = false;
                    root.forceActiveFocus();
                } else {
                    root.dismiss();
                }
            }
        }

        ColumnLayout {
            anchors {
                fill: parent
                topMargin: Math.max(44, Math.round(parent.height * 0.042))
                bottomMargin: Math.max(22, Math.round(parent.height * 0.022))
                leftMargin: 28
                rightMargin: 28
            }
            spacing: 10

            // 1. CENTERED SEARCH PILL + COMPACT UTILITY ICONS
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                opacity: root.hudSlide
                transform: Translate { y: (1.0 - root.hudSlide) * -28 }

                Row {
                    anchors.centerIn: parent
                    spacing: 10

                    Rectangle {
                        id: searchPill
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(stageRoot.width * 0.42, 480)
                        height: 44
                        radius: 22
                        color: Qt.rgba(Appearance.glass.inputBg.r, Appearance.glass.inputBg.g, Appearance.glass.inputBg.b, 0.68)
                        border.width: searchInput.activeFocus ? 1.5 : 1
                        border.color: searchInput.activeFocus ? Appearance.semantic.primary : Appearance.glass.border

                        MouseArea {
                            anchors.fill: parent
                            onClicked: searchInput.forceActiveFocus()
                        }

                        RowLayout {
                            anchors {
                                fill: parent
                                leftMargin: 16
                                rightMargin: 12
                            }
                            spacing: 10

                            MaterialSymbol {
                                text: "search"
                                iconSize: 19
                                color: searchInput.activeFocus ? Appearance.semantic.primary : Appearance.semantic.textMuted
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                TextInput {
                                    id: searchInput
                                    anchors {
                                        left: parent.left
                                        right: parent.right
                                        verticalCenter: parent.verticalCenter
                                    }
                                    font.family: Appearance.font.family.main
                                    font.pixelSize: 14
                                    color: Appearance.semantic.textPrimary
                                    selectionColor: Appearance.semantic.selectionBg
                                    selectedTextColor: Appearance.semantic.selectionFg
                                    clip: true
                                    Keys.onTabPressed: event => {
                                        if (root.folderPopoverOpen) return;
                                        root.forceActiveFocus();
                                        root.cycleSourceTab((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
                                        event.accepted = true;
                                    }
                                    Keys.onBacktabPressed: event => {
                                        if (root.folderPopoverOpen) return;
                                        root.forceActiveFocus();
                                        root.cycleSourceTab(-1);
                                        event.accepted = true;
                                    }
                                    onTextChanged: {
                                        if (root.searchQuery !== text) {
                                            root.searchQuery = text;
                                            searchDebounce.restart();
                                        }
                                    }
                                }

                                StyledText {
                                    anchors {
                                        left: parent.left
                                        verticalCenter: parent.verticalCenter
                                    }
                                    visible: searchInput.text.length === 0
                                    text: "Search wallpapers..."
                                    font.pixelSize: 14
                                    color: Appearance.semantic.textMuted
                                }
                            }

                            Rectangle {
                                visible: searchInput.text.length > 0
                                Layout.preferredWidth: 22
                                Layout.preferredHeight: 22
                                radius: 11
                                color: Appearance.glass.cardBg
                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: "close"
                                    iconSize: 14
                                    color: Appearance.semantic.textSecondary
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        searchInput.text = "";
                                        root.searchQuery = "";
                                        root.rebuildFiltered("", false);
                                        root.forceActiveFocus();
                                    }
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 24
                                Layout.preferredHeight: 24
                                radius: 7
                                color: Appearance.glass.keycapBg
                                border.width: 1
                                border.color: Appearance.glass.keycapBorder

                                StyledText {
                                    anchors.centerIn: parent
                                    text: "/"
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                    color: Appearance.semantic.textSecondary
                                }
                            }
                        }
                    }

                    // Compact Online Random Hunt trigger (r)
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 36
                        height: 36
                        radius: 18
                        color: huntMouse.containsMouse ? Appearance.semantic.hoverBg : Appearance.glass.inputBg
                        border.width: 1
                        border.color: (huntMouse.containsMouse || Wallpapers.randomFetching) ? Appearance.semantic.secondary : Appearance.glass.divider
                        opacity: (huntMouse.containsMouse || Wallpapers.randomFetching) ? 1.0 : 0.78

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "travel_explore"
                            iconSize: 17
                            color: (huntMouse.containsMouse || Wallpapers.randomFetching) ? Appearance.semantic.secondary : Appearance.semantic.textSecondary
                            RotationAnimation on rotation {
                                running: Wallpapers.randomFetching
                                from: 0
                                to: 360
                                duration: 1100
                                loops: Animation.Infinite
                            }
                        }

                        StyledToolTip {
                            extraVisibleCondition: huntMouse.containsMouse
                            text: "Hunt Online Anime Wallpapers (r)"
                        }

                        MouseArea {
                            id: huntMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.activateRandomTab(true);
                                root.forceActiveFocus();
                            }
                        }
                    }

                    // Compact Catalog Refresh
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 36
                        height: 36
                        radius: 18
                        color: refreshMouse.containsMouse ? Appearance.semantic.hoverBg : Appearance.glass.inputBg
                        border.width: 1
                        border.color: refreshMouse.containsMouse ? Appearance.semantic.primary : Appearance.glass.divider
                        opacity: (refreshMouse.containsMouse || Wallpapers.catalogLoading) ? 1.0 : 0.78

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "refresh"
                            iconSize: 17
                            color: Wallpapers.catalogLoading ? Appearance.semantic.primary : Appearance.semantic.textSecondary
                            RotationAnimation on rotation {
                                running: Wallpapers.catalogLoading
                                from: 0
                                to: 360
                                duration: 900
                                loops: Animation.Infinite
                            }
                        }

                        StyledToolTip {
                            extraVisibleCondition: refreshMouse.containsMouse
                            text: "Rescan Wallpaper Folders"
                        }

                        MouseArea {
                            id: refreshMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Wallpapers.refreshCatalog(true);
                                root.forceActiveFocus();
                            }
                        }
                    }
                }
            }

            // 2. CATEGORY PILLS (ALL / ANIME / NATURE / ARCHITECTURE / CYBERPUNK / ABSTRACT / MINIMAL)
            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 10
                opacity: root.hudSlide
                transform: Translate { y: (1.0 - root.hudSlide) * -20 }

                Repeater {
                    model: root.categorySpecs

                    delegate: Rectangle {
                        id: catPill
                        required property var modelData
                        readonly property bool isSelected: root.categoryFilter === modelData.id

                        height: 34
                        width: catRow.implicitWidth + 28
                        radius: 17
                        color: isSelected
                            ? Appearance.semantic.primary
                            : (catMouse.containsMouse ? Appearance.semantic.hoverBg : Qt.rgba(Appearance.glass.inputBg.r, Appearance.glass.inputBg.g, Appearance.glass.inputBg.b, 0.70))
                        border.width: 1
                        border.color: isSelected ? Appearance.semantic.primary : Appearance.glass.border

                        Behavior on color { ColorAnimation { duration: 140 } }

                        Row {
                            id: catRow
                            anchors.centerIn: parent
                            spacing: 7

                            Rectangle {
                                visible: catPill.isSelected
                                anchors.verticalCenter: parent.verticalCenter
                                width: 6
                                height: 6
                                radius: 3
                                color: Appearance.semantic.accentForeground
                            }

                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: catPill.modelData.label
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: 12
                                font.weight: catPill.isSelected ? Font.Bold : Font.DemiBold
                                color: catPill.isSelected ? Appearance.semantic.accentForeground : Appearance.semantic.textPrimary
                            }
                        }

                        MouseArea {
                            id: catMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.categoryFilter = catPill.modelData.id;
                                root.rebuildFiltered("", false);
                                root.forceActiveFocus();
                            }
                        }
                    }
                }
            }

            // 3. DRAMATIC 3D PERSPECTIVE CYBERPUNK COVERFLOW CAROUSEL
            Item {
                id: carouselArea
                Layout.fillWidth: true
                Layout.fillHeight: true

                readonly property real cardWidth: Math.round(Math.min(width * 0.425, Math.max(420, height * 1.24)))
                readonly property real cardHeight: Math.round(cardWidth * 9 / 16)
                readonly property real cardCenterY: Math.max(cardHeight * 0.61 + 10, height * 0.45)

                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => {
                        const raw = Math.abs(event.pixelDelta.y) > 0 ? event.pixelDelta.y : (event.angleDelta.y / 2);
                        const horiz = Math.abs(event.pixelDelta.x) > 0 ? -event.pixelDelta.x : (-event.angleDelta.x / 2);
                        root._wheelAccum += (Math.abs(horiz) > Math.abs(raw) ? horiz : raw);
                        if (Math.abs(root._wheelAccum) >= 48) {
                            const dir = root._wheelAccum > 0 ? -1 : 1;
                            root._wheelAccum = 0;
                            root.stepCarousel(dir);
                        }
                    }
                }

                // Expanding Dual-Ring Neon Shockwave on Open
                Rectangle {
                    visible: root.rippleProgress > 0.005 && root.rippleProgress < 0.995
                    x: (carouselArea.width - width) * 0.5
                    y: carouselArea.cardCenterY - height * 0.5
                    z: 2
                    width: 160 + root.rippleProgress * stageRoot.width * 1.15
                    height: width * 0.54
                    radius: width * 0.5
                    color: "transparent"
                    border.width: Math.max(1, 3.5 * (1.0 - root.rippleProgress))
                    border.color: Appearance.semantic.primary
                    opacity: (1.0 - root.rippleProgress) * 0.68
                }

                Rectangle {
                    visible: root.rippleProgress > 0.08 && root.rippleProgress < 0.995
                    x: (carouselArea.width - width) * 0.5
                    y: carouselArea.cardCenterY - height * 0.5
                    z: 2
                    width: 110 + root.rippleProgress * stageRoot.width * 0.88
                    height: width * 0.54
                    radius: width * 0.5
                    color: "transparent"
                    border.width: Math.max(1, 2.5 * (1.0 - root.rippleProgress))
                    border.color: Appearance.semantic.tertiary
                    opacity: (1.0 - root.rippleProgress) * 0.52
                }

                // Glowing cyberpunk horizon laser + center impact flare
                Rectangle {
                    anchors {
                        left: parent.left
                        right: parent.right
                        leftMargin: parent.width * 0.08
                        rightMargin: parent.width * 0.08
                    }
                    y: carouselArea.cardCenterY + carouselArea.cardHeight * 0.60 + 8
                    height: 1.5
                    opacity: (0.28 + 0.34 * root.haloSurge) * root.deckSpread
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 0.32; color: Appearance.semantic.tertiary }
                        GradientStop { position: 0.50; color: Appearance.semantic.primary }
                        GradientStop { position: 0.68; color: Appearance.semantic.secondary }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }

                // Empty or Loading State
                Rectangle {
                    visible: root.filteredItems.length === 0
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 80, 480)
                    height: emptyCol.implicitHeight + 48
                    radius: 18
                    color: Appearance.glass.cardBg
                    border.width: 1
                    border.color: Appearance.glass.border

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.AllButtons
                        onClicked: {}
                    }

                    ColumnLayout {
                        id: emptyCol
                        anchors.centerIn: parent
                        width: parent.width - 48
                        spacing: 10

                        MaterialSymbol {
                            Layout.alignment: Qt.AlignHCenter
                            text: ((Wallpapers.catalogLoading && root.sourceFilter !== "random") || (root.sourceFilter === "random" && Wallpapers.randomFetching)) ? "hourglass_empty" : "wallpaper"
                            iconSize: 36
                            color: Appearance.semantic.primary
                        }

                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            text: {
                                if (root.sourceFilter === "random") {
                                    if (Wallpapers.randomFetching) return "Fetching random retro anime wallpapers from Wallhaven & Konachan…";
                                    if (Wallpapers.randomFetchError) return Wallpapers.randomFetchError;
                                    if ((Wallpapers.randomOnlineItems?.length ?? 0) > 0) return "No online random wallpapers match the current filters.";
                                    return "Press r or click Hunt to pull random dark anime wallpapers from the web.";
                                }
                                if (Wallpapers.catalogLoading) return "Scanning wallpaper collection…";
                                if (root.sourceFilter === "custom" && (Config.options.wallpaperSelector?.customDirs?.length ?? 0) === 0)
                                    return "No custom folders added yet. Click the folder icon below to add a custom wallpaper directory.";
                                if (root.sourceFilter === "videos")
                                    return (root.categoryFilter !== "all" || root.searchQuery.length > 0)
                                        ? "No video wallpapers match the current filters."
                                        : "No video wallpapers found.";
                                if (Wallpapers.catalogError) return Wallpapers.catalogError;
                                return "No wallpapers match the current filters.";
                            }
                            font.pixelSize: 13
                            color: Appearance.semantic.textSecondary
                        }

                        Rectangle {
                            visible: root.sourceFilter === "random" && !Wallpapers.randomFetching
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredHeight: 32
                            Layout.preferredWidth: retryRandomLbl.implicitWidth + 24
                            radius: 16
                            color: Appearance.semantic.selectionBg
                            border.width: 1
                            border.color: Appearance.semantic.primary

                            StyledText {
                                id: retryRandomLbl
                                anchors.centerIn: parent
                                text: "Fetch Online Wallpapers (r)"
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: Appearance.semantic.selectionFg
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.activateRandomTab(true);
                                    root.forceActiveFocus();
                                }
                            }
                        }

                        Rectangle {
                            visible: root.categoryFilter !== "all" || root.searchQuery.length > 0 || (root.sourceFilter === "custom" && (Config.options.wallpaperSelector?.customDirs?.length ?? 0) > 0)
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredHeight: 32
                            Layout.preferredWidth: resetLbl.implicitWidth + 24
                            radius: 16
                            color: Appearance.semantic.selectionBg
                            border.width: 1
                            border.color: Appearance.semantic.primary

                            StyledText {
                                id: resetLbl
                                anchors.centerIn: parent
                                text: "Clear Filters"
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: Appearance.semantic.selectionFg
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.categoryFilter = "all";
                                    root.sourceFilter = "all";
                                    root.searchQuery = "";
                                    searchInput.text = "";
                                    root.rebuildFiltered("", false);
                                    root.forceActiveFocus();
                                }
                            }
                        }
                    }
                }

                // Single-Item Centered Showcase
                Item {
                    id: singleShowcase
                    visible: root.filteredItems.length === 1
                    x: (carouselArea.width - width) * 0.5
                    y: carouselArea.cardCenterY - height * 0.5
                    width: Math.round(carouselArea.cardWidth * 1.20)
                    height: Math.round(carouselArea.cardHeight * 1.20)

                    Rectangle {
                        id: singleGlowSrc
                        visible: false
                        anchors.fill: parent
                        anchors.margins: -8
                        radius: 24
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Appearance.semantic.primary }
                            GradientStop { position: 1.0; color: Appearance.semantic.tertiary }
                        }
                    }

                    MultiEffect {
                        anchors.fill: singleGlowSrc
                        source: singleGlowSrc
                        blurEnabled: true
                        blur: 1.0
                        blurMax: 44
                        autoPaddingEnabled: true
                        opacity: 0.72
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 18
                        color: Appearance.glass.cardBg
                        border.width: 2
                        border.color: Appearance.semantic.primary
                        clip: true

                        Image {
                            anchors.fill: parent
                            anchors.margins: 2
                            asynchronous: true
                            cache: true
                            fillMode: Image.PreserveAspectCrop
                            sourceSize.width: 1600
                            source: root.thumbUrlFor(root.filteredItems[0], true, root.thumbEpoch)
                            layer.enabled: true
                            layer.effect: OpacityMask {
                                maskSource: Rectangle {
                                    width: singleShowcase.width - 4
                                    height: singleShowcase.height - 4
                                    radius: 16
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.applySelected()
                        }
                    }
                }

                // 3D Coverflow PathView (non-overlapping wings, true Matrix4x4 perspective, glow halo + floor reflection)
                PathView {
                    id: carouselView
                    visible: root.filteredItems.length >= 2
                    anchors.fill: parent
                    model: root.filteredItems
                    pathItemCount: Math.min(5, Math.max(2, root.filteredItems.length))
                    preferredHighlightBegin: 0.5
                    preferredHighlightEnd: 0.5
                    highlightRangeMode: PathView.StrictlyEnforceRange
                    highlightMoveDuration: root._carouselReady ? 500 : 0
                    snapMode: PathView.SnapToItem
                    interactive: true
                    flickDeceleration: 1400

                    onCurrentIndexChanged: {
                        if (root.filteredItems.length >= 2 && root.currentIndex !== currentIndex && currentIndex >= 0) {
                            root.currentIndex = currentIndex;
                        }
                    }

                    path: Path {
                        startX: carouselArea.width * 0.5 - carouselArea.cardWidth * (1.36 * root.deckSpread)
                        startY: carouselArea.cardCenterY - 22
                        PathAttribute { name: "itemScale"; value: 0.30 }
                        PathAttribute { name: "itemRotateY"; value: 45 }
                        PathAttribute { name: "itemOpacity"; value: 0.0 }
                        PathAttribute { name: "itemZ"; value: 0 }
                        PathAttribute { name: "itemDim"; value: 0.68 }

                        PathLine {
                            x: carouselArea.width * 0.5 - carouselArea.cardWidth * (1.04 * root.deckSpread)
                            y: carouselArea.cardCenterY - 14
                        }
                        PathPercent { value: 0.10 }
                        PathAttribute { name: "itemScale"; value: 0.44 }
                        PathAttribute { name: "itemRotateY"; value: 42 }
                        PathAttribute { name: "itemOpacity"; value: 0.48 }
                        PathAttribute { name: "itemZ"; value: 3 }
                        PathAttribute { name: "itemDim"; value: 0.54 }

                        PathLine {
                            x: carouselArea.width * 0.5 - carouselArea.cardWidth * (0.72 * root.deckSpread)
                            y: carouselArea.cardCenterY - 6
                        }
                        PathPercent { value: 0.30 }
                        PathAttribute { name: "itemScale"; value: 0.66 }
                        PathAttribute { name: "itemRotateY"; value: 30 }
                        PathAttribute { name: "itemOpacity"; value: 0.90 }
                        PathAttribute { name: "itemZ"; value: 12 }
                        PathAttribute { name: "itemDim"; value: 0.28 }

                        PathLine {
                            x: carouselArea.width * 0.5
                            y: carouselArea.cardCenterY + (1.0 - root.deckSpread) * 26
                        }
                        PathPercent { value: 0.50 }
                        PathAttribute { name: "itemScale"; value: 1.20 }
                        PathAttribute { name: "itemRotateY"; value: 0 }
                        PathAttribute { name: "itemOpacity"; value: 1.0 }
                        PathAttribute { name: "itemZ"; value: 30 }
                        PathAttribute { name: "itemDim"; value: 0.0 }

                        PathLine {
                            x: carouselArea.width * 0.5 + carouselArea.cardWidth * (0.72 * root.deckSpread)
                            y: carouselArea.cardCenterY - 6
                        }
                        PathPercent { value: 0.70 }
                        PathAttribute { name: "itemScale"; value: 0.66 }
                        PathAttribute { name: "itemRotateY"; value: -30 }
                        PathAttribute { name: "itemOpacity"; value: 0.90 }
                        PathAttribute { name: "itemZ"; value: 12 }
                        PathAttribute { name: "itemDim"; value: 0.28 }

                        PathLine {
                            x: carouselArea.width * 0.5 + carouselArea.cardWidth * (1.04 * root.deckSpread)
                            y: carouselArea.cardCenterY - 14
                        }
                        PathPercent { value: 0.90 }
                        PathAttribute { name: "itemScale"; value: 0.44 }
                        PathAttribute { name: "itemRotateY"; value: -42 }
                        PathAttribute { name: "itemOpacity"; value: 0.48 }
                        PathAttribute { name: "itemZ"; value: 3 }
                        PathAttribute { name: "itemDim"; value: 0.54 }

                        PathLine {
                            x: carouselArea.width * 0.5 + carouselArea.cardWidth * (1.36 * root.deckSpread)
                            y: carouselArea.cardCenterY - 22
                        }
                        PathPercent { value: 1.0 }
                        PathAttribute { name: "itemScale"; value: 0.30 }
                        PathAttribute { name: "itemRotateY"; value: -45 }
                        PathAttribute { name: "itemOpacity"; value: 0.0 }
                        PathAttribute { name: "itemZ"; value: 0 }
                        PathAttribute { name: "itemDim"; value: 0.68 }
                    }

                    delegate: Item {
                        id: cardItem
                        required property var modelData
                        required property int index
                        readonly property bool isCenter: PathView.isCurrentItem
                        readonly property real pScale: (PathView.itemScale ?? 1.0) * (isCenter ? (root.focusPulse * (0.58 + 0.42 * root.deckSpread)) : (0.72 + 0.28 * root.deckSpread))
                        readonly property real pRotateY: (PathView.itemRotateY ?? 0.0) * (0.20 + 0.80 * root.deckSpread)
                        readonly property real pOpacity: (PathView.itemOpacity ?? 1.0) * (isCenter ? 1.0 : (0.50 + 0.50 * root.deckSpread))
                        readonly property real pDim: PathView.itemDim ?? 0.0

                        width: carouselArea.cardWidth
                        height: carouselArea.cardHeight
                        z: PathView.itemZ ?? 1
                        opacity: pOpacity

                        transform: Matrix4x4 {
                            matrix: root.coverflowMatrix(cardItem.width, cardItem.height, cardItem.pRotateY, cardItem.pScale, cardItem.width * 1.48)
                        }

                        // Soft diffused MultiEffect dual-neon halo behind center card
                        Rectangle {
                            id: haloShape
                            visible: false
                            anchors.fill: parent
                            anchors.margins: -10
                            radius: 26
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: Appearance.semantic.tertiary }
                                GradientStop { position: 0.5; color: Appearance.semantic.primary }
                                GradientStop { position: 1.0; color: Appearance.semantic.secondary }
                            }
                        }

                        MultiEffect {
                            anchors.fill: haloShape
                            source: haloShape
                            blurEnabled: true
                            blur: 1.0
                            blurMax: 48
                            autoPaddingEnabled: true
                            opacity: cardItem.isCenter ? root.haloSurge : 0.0
                            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            id: cardSurface
                            anchors.fill: parent
                            radius: 17
                            color: Appearance.glass.cardBg
                            border.width: cardItem.isCenter ? 2 : 1
                            border.color: cardItem.isCenter ? Appearance.semantic.primary : Appearance.glass.border
                            clip: true

                            Image {
                                id: cardThumb
                                anchors.fill: parent
                                anchors.margins: cardItem.isCenter ? 2 : 1
                                asynchronous: true
                                cache: true
                                fillMode: Image.PreserveAspectCrop
                                sourceSize.width: Math.abs(cardItem.pRotateY) <= 8 ? 1600 : 400
                                source: root.thumbUrlFor(cardItem.modelData, Math.abs(cardItem.pRotateY) <= 8, root.thumbEpoch)
                                layer.enabled: true
                                layer.effect: OpacityMask {
                                    maskSource: Rectangle {
                                        width: cardThumb.width
                                        height: cardThumb.height
                                        radius: cardItem.isCenter ? 15 : 16
                                    }
                                }
                            }

                            // Placeholder while async thumbnail renders
                            Rectangle {
                                anchors.fill: cardThumb
                                radius: 15
                                visible: cardThumb.status !== Image.Ready
                                color: Appearance.glass.panelBg

                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: cardItem.modelData.isVideo ? "movie" : "image"
                                    iconSize: 32
                                    color: Appearance.semantic.textMuted
                                }
                            }

                            // Cyber glint sweep across newly settled center card
                            Rectangle {
                                visible: cardItem.isCenter && root.sweepProgress < 0.99
                                x: (root.sweepProgress * (cardSurface.width + 260)) - 180
                                y: -60
                                width: 120
                                height: cardSurface.height + 120
                                rotation: 22
                                opacity: (1.0 - root.sweepProgress) * 0.42
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: "transparent" }
                                    GradientStop { position: 0.5; color: Qt.rgba(Appearance.semantic.tertiary.r, Appearance.semantic.tertiary.g, Appearance.semantic.tertiary.b, 0.55) }
                                    GradientStop { position: 1.0; color: "transparent" }
                                }
                            }

                            // Depth shading overlay on angled side/outer cards
                            Rectangle {
                                anchors.fill: parent
                                radius: 17
                                visible: cardItem.pDim > 0.01
                                color: "#000000"
                                opacity: cardItem.pDim
                            }

                            // Video badge on live wallpapers
                            Rectangle {
                                visible: Boolean(cardItem.modelData.isVideo)
                                anchors {
                                    top: parent.top
                                    left: parent.left
                                    margins: 12
                                }
                                height: 22
                                width: vidTagRow.implicitWidth + 12
                                radius: 7
                                color: Appearance.glass.popoverBg
                                border.width: 1
                                border.color: Appearance.glass.border

                                Row {
                                    id: vidTagRow
                                    anchors.centerIn: parent
                                    spacing: 4
                                    MaterialSymbol {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "play_circle"
                                        iconSize: 13
                                        color: Appearance.semantic.primary
                                    }
                                    StyledText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: cardItem.modelData.durationSec > 0 ? `MP4 · ${Math.round(cardItem.modelData.durationSec)}s` : "VIDEO"
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                        color: Appearance.semantic.textPrimary
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (cardItem.isCenter) {
                                        root.applySelected();
                                    } else {
                                        root.currentIndex = cardItem.index;
                                        carouselView.currentIndex = cardItem.index;
                                    }
                                    root.forceActiveFocus();
                                }
                            }
                        }

                        // Glossy 3D floor reflection inheriting cardItem's exact perspective matrix
                        Item {
                            id: reflectionBox
                            visible: cardThumb.status === Image.Ready
                            x: 0
                            y: cardSurface.height + 8
                            width: cardSurface.width
                            height: Math.min(48, Math.round(cardSurface.height * 0.14))
                            opacity: cardItem.isCenter ? 0.34 : 0.20

                            ShaderEffectSource {
                                id: reflSource
                                anchors.fill: parent
                                sourceItem: cardThumb
                                sourceRect: Qt.rect(0, Math.round(cardThumb.height * 0.72), cardThumb.width, Math.round(cardThumb.height * 0.28))
                                transform: Scale {
                                    origin.y: reflSource.height * 0.5
                                    yScale: -1
                                }
                                layer.enabled: true
                                layer.effect: OpacityMask {
                                    maskSource: Rectangle {
                                        width: reflectionBox.width
                                        height: reflectionBox.height
                                        radius: 14
                                        gradient: Gradient {
                                            GradientStop { position: 0.0; color: "#aaffffff" }
                                            GradientStop { position: 0.75; color: "#22ffffff" }
                                            GradientStop { position: 1.0; color: "transparent" }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Bare Cyber Chevrons centered right over visible outer left & right wing cards
                Rectangle {
                    visible: root.filteredItems.length >= 2
                    opacity: root.deckSpread
                    x: Math.max(16, carouselArea.width * 0.5 - carouselArea.cardWidth * 1.04 - width * 0.5)
                    y: carouselArea.cardCenterY - height * 0.5
                    z: 40
                    width: 44
                    height: 44
                    radius: 22
                    color: prevMouse.containsMouse ? Qt.rgba(Appearance.semantic.primary.r, Appearance.semantic.primary.g, Appearance.semantic.primary.b, 0.22) : "transparent"
                    border.width: prevMouse.containsMouse ? 1 : 0
                    border.color: Appearance.semantic.primary

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "chevron_left"
                        iconSize: 28
                        color: prevMouse.containsMouse ? Appearance.semantic.primary : Qt.rgba(1, 1, 1, 0.76)
                    }

                    MouseArea {
                        id: prevMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.stepCarousel(-1);
                            root.forceActiveFocus();
                        }
                    }
                }

                Rectangle {
                    visible: root.filteredItems.length >= 2
                    opacity: root.deckSpread
                    x: Math.min(carouselArea.width - width - 16, carouselArea.width * 0.5 + carouselArea.cardWidth * 1.04 - width * 0.5)
                    y: carouselArea.cardCenterY - height * 0.5
                    z: 40
                    width: 44
                    height: 44
                    radius: 22
                    color: nextMouse.containsMouse ? Qt.rgba(Appearance.semantic.primary.r, Appearance.semantic.primary.g, Appearance.semantic.primary.b, 0.22) : "transparent"
                    border.width: nextMouse.containsMouse ? 1 : 0
                    border.color: Appearance.semantic.primary

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "chevron_right"
                        iconSize: 28
                        color: nextMouse.containsMouse ? Appearance.semantic.primary : Qt.rgba(1, 1, 1, 0.76)
                    }

                    MouseArea {
                        id: nextMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.stepCarousel(1);
                            root.forceActiveFocus();
                        }
                    }
                }
            }

            // 4. CIRCULAR PAGINATION DOTS + NEON DISPLAY TITLE + TECHNICAL LINE
            Column {
                id: metaColumn
                Layout.fillWidth: true
                spacing: 8
                opacity: root.hudSlide
                transform: Translate { y: (1.0 - root.hudSlide) * 24 }

                // Uniform Circular Pagination Dots
                Row {
                    id: dotsRow
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    visible: root.filteredItems.length > 1

                    readonly property int totalCount: root.filteredItems.length
                    readonly property int maxDots: 9
                    readonly property int dotCount: Math.min(totalCount, maxDots)
                    readonly property int windowStart: totalCount <= maxDots
                        ? 0
                        : Math.max(0, Math.min(totalCount - maxDots, root.currentIndex - Math.floor(maxDots / 2)))

                    Repeater {
                        model: dotsRow.dotCount
                        delegate: Rectangle {
                            id: dotRect
                            required property int index
                            readonly property int itemIdx: dotsRow.windowStart + dotRect.index
                            readonly property bool active: dotRect.itemIdx === root.currentIndex
                            width: dotRect.active ? 8 : 6
                            height: dotRect.active ? 8 : 6
                            anchors.verticalCenter: parent.verticalCenter
                            radius: width * 0.5
                            color: dotRect.active ? Appearance.semantic.primary : Qt.rgba(1, 1, 1, 0.28)
                            Behavior on color { ColorAnimation { duration: 160 } }

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.currentIndex = dotRect.itemIdx;
                                    carouselView.currentIndex = dotRect.itemIdx;
                                    root.forceActiveFocus();
                                }
                            }
                        }
                    }
                }

                // Title + Technical Metadata Pill (keeps readability crisp even over light underlying windows)
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: root.selectedItem !== null
                    width: Math.max(titleRow.implicitWidth, metaSubText.implicitWidth) + 38
                    height: metaInnerCol.implicitHeight + 16
                    radius: 14
                    color: Qt.rgba(Appearance.semantic.background.r, Appearance.semantic.background.g, Appearance.semantic.background.b, 0.58)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.12)

                    Column {
                        id: metaInnerCol
                        anchors.centerIn: parent
                        spacing: 4

                        Row {
                            id: titleRow
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 12

                            StyledText {
                                id: titleText
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.selectedItem?.title ?? ""
                                font.family: Appearance.font.family.expressive
                                font.pixelSize: 27
                                font.weight: Font.Bold
                                color: Appearance.semantic.textPrimary
                                elide: Text.ElideRight
                                width: Math.min(implicitWidth, 620)
                                layer.enabled: true
                                layer.effect: DropShadow {
                                    color: Qt.rgba(Appearance.semantic.primary.r, Appearance.semantic.primary.g, Appearance.semantic.primary.b, 0.45)
                                    radius: 14
                                    samples: 17
                                    horizontalOffset: 0
                                    verticalOffset: 0
                                }
                            }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                height: 24
                                width: statusBadgeRow.implicitWidth + 16
                                radius: 12
                                color: root.selectedIsActive
                                    ? Qt.rgba(Appearance.semantic.success.r, Appearance.semantic.success.g, Appearance.semantic.success.b, 0.18)
                                    : Qt.rgba(Appearance.glass.inputBg.r, Appearance.glass.inputBg.g, Appearance.glass.inputBg.b, 0.72)
                                border.width: 1
                                border.color: root.selectedIsActive ? Appearance.semantic.success : Appearance.glass.border

                                Row {
                                    id: statusBadgeRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 6
                                        height: 6
                                        radius: 3
                                        color: root.selectedIsActive ? Appearance.semantic.success : Appearance.semantic.primary
                                    }
                                    StyledText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.selectedIsActive ? "ACTIVE" : "PREVIEWING"
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                        color: root.selectedIsActive ? Appearance.semantic.success : Appearance.semantic.textSecondary
                                    }
                                }
                            }
                        }

                        StyledText {
                            id: metaSubText
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: {
                                const it = root.selectedItem;
                                if (!it) return "";
                                const dims = (it.width > 0 && it.height > 0) ? `${it.width} × ${it.height}` : "—";
                                const fmt = it.isVideo && it.durationSec > 0 ? `${it.format} (${Math.round(it.durationSec)}s)` : it.format;
                                return `${dims}  ·  ${it.aspect}  ·  ${fmt}  ·  ${it.displayPath}`;
                            }
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: 12
                            color: Appearance.semantic.textSecondary
                            elide: Text.ElideMiddle
                            width: Math.min(implicitWidth, Math.max(240, stageRoot.width - 130))
                        }
                    }
                }

                // Error toast line when preview, apply, or web random fetch fails
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: Wallpapers.applyError !== "" || Wallpapers.previewError !== "" || (root.sourceFilter === "random" && Wallpapers.randomFetchError !== "")
                    text: Wallpapers.applyError || Wallpapers.previewError || Wallpapers.randomFetchError
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: 11
                    color: Appearance.semantic.error
                }
            }

            // 5. SYMMETRIC BOTTOM DOCK ([IMAGES | VIDEOS | RANDOM | CUSTOM] <-> [📁] [✓ APPLY WALLPAPER])
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                opacity: root.hudSlide
                transform: Translate { y: (1.0 - root.hudSlide) * 28 }

                // Left 4-Tab Segmented Dock
                Rectangle {
                    id: sourceDock
                    anchors {
                        left: parent.left
                        verticalCenter: parent.verticalCenter
                    }
                    height: 44
                    width: sourceRow.implicitWidth + 10
                    radius: 13
                    color: Qt.rgba(Appearance.glass.cardBg.r, Appearance.glass.cardBg.g, Appearance.glass.cardBg.b, 0.72)
                    border.width: 1
                    border.color: Appearance.glass.border

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.AllButtons
                        onClicked: {}
                    }

                    Row {
                        id: sourceRow
                        anchors.centerIn: parent
                        spacing: 4

                        Repeater {
                            model: root.sourceSpecs

                            delegate: Rectangle {
                                id: srcTab
                                required property var modelData
                                readonly property bool active: root.sourceFilter === modelData.id

                                width: srcInner.implicitWidth + 24
                                height: 36
                                radius: 10
                                color: srcTab.active
                                    ? Qt.rgba(Appearance.glass.inputBg.r, Appearance.glass.inputBg.g, Appearance.glass.inputBg.b, 0.85)
                                    : (srcMouse.containsMouse ? Appearance.semantic.hoverBg : "transparent")

                                Row {
                                    id: srcInner
                                    anchors.centerIn: parent
                                    spacing: 7
                                    MaterialSymbol {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: srcTab.modelData.icon
                                        iconSize: 16
                                        color: srcTab.active ? Appearance.semantic.primary : Appearance.semantic.textMuted
                                    }
                                    StyledText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: srcTab.modelData.label
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: 12
                                        font.weight: srcTab.active ? Font.Bold : Font.DemiBold
                                        color: srcTab.active ? Appearance.semantic.textPrimary : Appearance.semantic.textSecondary
                                    }
                                }

                                // Glowing bottom underline indicator
                                Rectangle {
                                    visible: srcTab.active
                                    anchors {
                                        bottom: parent.bottom
                                        horizontalCenter: parent.horizontalCenter
                                        bottomMargin: 2
                                    }
                                    width: parent.width - 20
                                    height: 2.5
                                    radius: 1.5
                                    color: Appearance.semantic.primary
                                }

                                MouseArea {
                                    id: srcMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (srcTab.modelData.id === "random") {
                                            root.activateRandomTab(false);
                                        } else {
                                            root.sourceFilter = srcTab.modelData.id;
                                            root.rebuildFiltered("", false);
                                        }
                                        root.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }
                }

                // Right Folder Button + Prominent Apply CTA
                RowLayout {
                    anchors {
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 12

                    Rectangle {
                        id: folderBtn
                        Layout.preferredWidth: 44
                        Layout.preferredHeight: 44
                        radius: 12
                        color: root.folderPopoverOpen || folderMouse.containsMouse
                            ? Appearance.semantic.selectionBg
                            : Qt.rgba(Appearance.glass.cardBg.r, Appearance.glass.cardBg.g, Appearance.glass.cardBg.b, 0.72)
                        border.width: 1
                        border.color: root.folderPopoverOpen || folderMouse.containsMouse
                            ? Appearance.semantic.primary
                            : Appearance.glass.border

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "folder"
                            iconSize: 20
                            color: root.folderPopoverOpen ? Appearance.semantic.primary : Appearance.semantic.textPrimary
                        }

                        MouseArea {
                            id: folderMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.folderPopoverOpen = !root.folderPopoverOpen;
                                if (root.folderPopoverOpen) customDirInput.forceActiveFocus();
                                else root.forceActiveFocus();
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredHeight: 44
                        Layout.preferredWidth: Math.max(198, applyRow.implicitWidth + 38)
                        radius: 13
                        opacity: root.selectedItem !== null && !Wallpapers.applying ? 1.0 : 0.45
                        color: applyMouse.containsMouse && root.selectedItem !== null
                            ? Appearance.colors.colPrimaryHover
                            : Appearance.semantic.primary
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.28)

                        Row {
                            id: applyRow
                            anchors.centerIn: parent
                            spacing: 8
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "check"
                                iconSize: 19
                                color: Appearance.semantic.accentForeground
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Wallpapers.applying ? "APPLYING…" : "APPLY WALLPAPER"
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: 12
                                font.weight: Font.Bold
                                color: Appearance.semantic.accentForeground
                            }
                        }

                        MouseArea {
                            id: applyMouse
                            anchors.fill: parent
                            enabled: root.selectedItem !== null && !Wallpapers.applying
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.applySelected()
                        }
                    }
                }
            }
        }

        // Custom Folders Popover (anchored above bottom-right folder button)
        Rectangle {
            id: folderPopover
            visible: root.folderPopoverOpen
            z: 50
            anchors {
                right: parent.right
                bottom: parent.bottom
                rightMargin: 36
                bottomMargin: 86
            }
            width: 400
            height: popCol.implicitHeight + 28
            radius: 14
            color: Appearance.glass.popoverBg
            border.width: 1
            border.color: Appearance.glass.border

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onClicked: {}
            }

            ColumnLayout {
                id: popCol
                anchors {
                    fill: parent
                    margins: 14
                }
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    StyledText {
                        Layout.fillWidth: true
                        text: "CUSTOM WALLPAPER FOLDERS"
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: Appearance.semantic.secondary
                    }
                    StyledText {
                        text: "Open Explorer"
                        font.pixelSize: 11
                        color: Appearance.semantic.primary
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.folderPopoverOpen = false;
                                root.dismiss();
                                GlobalStates.fileExplorerOpen = true;
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: 8
                        color: Appearance.glass.inputBg
                        border.width: 1
                        border.color: customDirInput.activeFocus ? Appearance.semantic.primary : Appearance.glass.divider

                        TextInput {
                            id: customDirInput
                            anchors {
                                fill: parent
                                leftMargin: 10
                                rightMargin: 10
                            }
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: 12
                            color: Appearance.semantic.textPrimary
                            clip: true
                            text: root.customDirDraft
                            onTextChanged: root.customDirDraft = text
                            Keys.onPressed: event => {
                                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    root.addCustomDir(customDirInput.text);
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Escape) {
                                    root.folderPopoverOpen = false;
                                    root.forceActiveFocus();
                                    event.accepted = true;
                                }
                            }
                        }

                        StyledText {
                            anchors {
                                left: parent.left
                                leftMargin: 10
                                verticalCenter: parent.verticalCenter
                            }
                            visible: customDirInput.text.length === 0
                            text: "~/Pictures/CustomWallpapers"
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: 11
                            color: Appearance.semantic.textMuted
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 54
                        Layout.preferredHeight: 32
                        radius: 8
                        color: Appearance.semantic.primary
                        StyledText {
                            anchors.centerIn: parent
                            text: "Add"
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            color: Appearance.semantic.accentForeground
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.addCustomDir(customDirInput.text)
                        }
                    }
                }

                Repeater {
                    model: Config.options.wallpaperSelector?.customDirs ?? []

                    delegate: Rectangle {
                        id: dirRow
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        radius: 7
                        color: Appearance.glass.cardBg
                        border.width: 1
                        border.color: Appearance.glass.divider

                        RowLayout {
                            anchors {
                                fill: parent
                                leftMargin: 10
                                rightMargin: 8
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: dirRow.modelData
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: 11
                                color: Appearance.semantic.textPrimary
                                elide: Text.ElideMiddle
                            }
                            MaterialSymbol {
                                text: "delete"
                                iconSize: 15
                                color: Appearance.semantic.destructive
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.removeCustomDir(dirRow.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Timer {
        id: searchDebounce
        interval: 120
        repeat: false
        onTriggered: root.rebuildFiltered("", false)
    }
}
