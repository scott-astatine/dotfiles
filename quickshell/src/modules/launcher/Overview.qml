pragma ComponentBehavior: Bound

import "../../core"
import "../../core/models"
import "../../core/functions"
import "../../services"
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

/**
 * Cockpit Visor HUD App Launcher (`Overview.qml`).
 * Replaces the legacy stacked launcher with an avionics two-column HUD:
 *   - Top: Toggleable auto-hiding curved Workspace Arc (`WorkspaceArcStrip`)
 *   - Center: Chamfered Search Command Ribbon + Tumbler Mode Strip (`LauncherCommandBar`)
 *   - Lower Left (~60%): Virtualized crisp Result Cards (`ListView` + `LauncherResultRow`)
 *   - Lower Right (~40%): Live Contextual Telemetry & Quick Helper Deck (`LauncherContextDeck`)
 *   - GPU Effects: `HudVisorCanvas` (`hud_arc_wipe.frag.qsb`), `hud_visor_fx.frag.qsb`
 *     (ignition shockwave, telemetry scanline, payload trajectory), `hud_glitch.frag.qsb` (frequency hop).
 */
Scope {
    id: root

    property bool _visorVisible: false
    property bool _closing: false
    property bool _payloadClosing: false
    property string _pendingPrefix: ""
    property var _activeScreen: null

    signal requestBootSignal()
    signal requestDisengageSignal()
    signal requestPayloadFireSignal(var targetRow, var executeCallback)

    function resolveFocusedScreen() {
        const mon = Hyprland.focusedMonitor;
        if (mon) {
            const match = Quickshell.screens.find(s => s.name === mon.name);
            if (match)
                return match;
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    function openWithPrefix(prefix) {
        _pendingPrefix = prefix ?? "";
        _closing = false;
        _payloadClosing = false;
        if (!GlobalStates.overviewOpen) {
            GlobalStates.overviewOpen = true;
        } else {
            // Already open: apply new mode prefix immediately
            LauncherSearch.query = _pendingPrefix;
            _pendingPrefix = "";
        }
    }

    function requestClose() {
        _pendingPrefix = "";
        if (GlobalStates.overviewOpen)
            GlobalStates.overviewOpen = false;
    }

    function toggleLauncher(prefix) {
        if (GlobalStates.overviewOpen && !_closing && !_payloadClosing) {
            requestClose();
        } else {
            openWithPrefix(prefix);
        }
    }

    function toggleWorkspaces() {
        if (GlobalStates.overviewOpen && !_closing && !_payloadClosing) {
            requestClose();
        } else {
            if (Config.options?.overview)
                Config.options.overview.enable = true;
            openWithPrefix("");
        }
    }

    function toggleModePrefix(prefix) {
        const target = prefix ?? "";
        if (GlobalStates.overviewOpen && !_closing && !_payloadClosing) {
            if (LauncherSearch.query.startsWith(target)) {
                requestClose();
            } else {
                LauncherSearch.query = target;
            }
        } else {
            openWithPrefix(target);
        }
    }

    function _completeClose() {
        safetyCloseTimer.stop();
        _closing = false;
        _payloadClosing = false;
        if (!GlobalStates.overviewOpen) {
            _visorVisible = false;
            LauncherSearch.query = "";
        }
    }

    Timer {
        id: safetyCloseTimer
        interval: 340
        repeat: false
        onTriggered: root._completeClose()
    }

    Connections {
        target: GlobalStates

        function onOverviewOpenChanged() {
            if (GlobalStates.overviewOpen) {
                safetyCloseTimer.stop();
                root._closing = false;
                root._payloadClosing = false;
                if (!root._visorVisible || !root._activeScreen)
                    root._activeScreen = root.resolveFocusedScreen();
                LauncherSearch.query = root._pendingPrefix;
                root._pendingPrefix = "";
                root._visorVisible = true;
                root.requestBootSignal();
            } else if (root._visorVisible && !root._closing && !root._payloadClosing) {
                root._closing = true;
                safetyCloseTimer.restart();
                root.requestDisengageSignal();
            }
        }

        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked && GlobalStates.overviewOpen)
                root.requestClose();
        }
    }

    Loader {
        id: visorLoader
        active: root._visorVisible && root._activeScreen !== null
        sourceComponent: visorWindowComponent
    }

    Component {
        id: visorWindowComponent

        PanelWindow {
            id: visorWin

            screen: root._activeScreen
            WlrLayershell.namespace: "quickshell:overview"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            // Animation channels
            property real shockwaveProgress: 0.0
            property real scanProgress: -0.1
            property real launchProgress: 0.0
            property vector2d originUv: Qt.vector2d(0.5, 0.48)
            property vector2d launchFromUv: Qt.vector2d(0.40, 0.56)
            property vector2d launchToUv: Qt.vector2d(0.50, 0.16)

            property real unfurlProgress: 0.0
            property real bracketSpread: 36.0
            property real visorExpand: 0.08
            property real tumblerOpen: 0.0
            property real bladeOpen: 0.0
            property real cardsOffsetY: 20.0
            property real cardsOpacity: 0.0
            property real deckOffsetX: 0.0
            property real collapseScaleY: 1.0
            property real collapseScaleX: 1.0

            property real glitchProgress: 0.0
            property int glitchSeed: 1

            property string _liveTypedText: LauncherSearch.query
            property var _pendingExecuteFn: null
            readonly property bool _isTyping: _liveTypedText.trim().length > 0

            readonly property LauncherTheme hudTheme: LauncherTheme {
                id: launcherTheme
            }

            HyprlandFocusGrab {
                id: focusGrab
                active: root._visorVisible && !root._closing && !root._payloadClosing
                windows: [visorWin]
                onCleared: root.requestClose()
            }

            // Debounces fast typing while switching modes/prefixes immediately
            Timer {
                id: queryDebounceTimer
                interval: 120
                repeat: false
                onTriggered: {
                    if (LauncherSearch.query !== visorWin._liveTypedText)
                        LauncherSearch.query = visorWin._liveTypedText;
                }
            }

            function handleQueryEdited(newText) {
                visorWin._liveTypedText = newText;
                const p = Config.options?.search?.prefix;
                const trimmed = newText.trim();
                const isPrefixBoundary = trimmed.length <= 1 || (p && (
                    newText.startsWith(p.math)
                    || newText.startsWith(p.shellCommand)
                    || newText.startsWith(p.emojis)
                    || newText.startsWith(p.action)
                    || newText.startsWith(p.webSearch)
                ));
                if (isPrefixBoundary) {
                    queryDebounceTimer.stop();
                    LauncherSearch.query = newText;
                } else {
                    queryDebounceTimer.restart();
                }
            }

            function syncInputFromService() {
                if (visorWin._liveTypedText !== LauncherSearch.query) {
                    visorWin._liveTypedText = LauncherSearch.query;
                    commandBar.setInputText(LauncherSearch.query);
                }
            }

            function triggerFrequencyHop() {
                visorWin.glitchSeed = (visorWin.glitchSeed * 19 + 7) % 97 + 1;
                frequencyHopAnim.restart();
            }

            function moveCurrentIndex(delta) {
                const total = resultsList.count;
                if (total <= 0)
                    return;
                let nextIdx = resultsList.currentIndex + delta;
                if (nextIdx < 0)
                    nextIdx = total - 1;
                else if (nextIdx >= total)
                    nextIdx = 0;
                resultsList.currentIndex = nextIdx;
                resultsList.positionViewAtIndex(nextIdx, ListView.Contain);
            }

            function fireEntryPayload(entryObj, sourceRow, directFn) {
                if (root._closing || root._payloadClosing)
                    return;

                let fn = directFn ?? null;
                if (!fn && entryObj) {
                    if (typeof entryObj.execute === "function")
                        fn = entryObj.execute;
                }
                if (!fn)
                    return;

                queryDebounceTimer.stop();
                visorWin._pendingExecuteFn = fn;

                // Map launch trajectory vector from selected row -> targeted workspace blade
                const rowItem = sourceRow ?? resultsList.currentItem;
                const w = Math.max(1, hudStageRoot.width);
                const h = Math.max(1, hudStageRoot.height);

                if (rowItem && typeof rowItem.mapToItem === "function") {
                    const pt = rowItem.mapToItem(hudStageRoot, rowItem.width * 0.45, rowItem.height * 0.5);
                    visorWin.launchFromUv = Qt.vector2d(
                        Math.max(0.05, Math.min(0.95, pt.x / w)),
                        Math.max(0.05, Math.min(0.95, pt.y / h))
                    );
                    if (typeof rowItem.triggerLaunchFlash === "function")
                        rowItem.triggerLaunchFlash();
                } else {
                    visorWin.launchFromUv = Qt.vector2d(0.40, 0.56);
                }

                if (workspaceArc.shouldShow) {
                    const ids = workspaceArc.workspaceIds || [1, 2, 3, 4];
                    const activeWs = workspaceArc.activeWorkspaceId;
                    const wsIdx = Math.max(0, ids.indexOf(activeWs));
                    const frac = ids.length > 1 ? wsIdx / (ids.length - 1) : 0.5;
                    const targetPt = workspaceArc.mapToItem(
                        hudStageRoot,
                        workspaceArc.width * (0.10 + frac * 0.80),
                        workspaceArc.height * 0.48
                    );
                    visorWin.launchToUv = Qt.vector2d(
                        Math.max(0.05, Math.min(0.95, targetPt.x / w)),
                        Math.max(0.05, Math.min(0.95, targetPt.y / h))
                    );
                    workspaceArc.flashWorkspaceLock(activeWs);
                } else {
                    visorWin.launchToUv = Qt.vector2d(0.50, 0.14);
                }

                visorWin.originUv = visorWin.launchFromUv;
                root._payloadClosing = true;
                safetyCloseTimer.restart();
                if (GlobalStates.overviewOpen)
                    GlobalStates.overviewOpen = false;
                payloadFireAnim.restart();
            }

            function triggerCurrentAction(actionIdx) {
                const entry = LauncherSearch.results[resultsList.currentIndex];
                if (!entry)
                    return;
                const actions = entry.actions || [];
                if (actionIdx === 0) {
                    fireEntryPayload(entry, resultsList.currentItem, null);
                } else if (actionIdx > 0 && actionIdx - 1 < actions.length) {
                    const sub = actions[actionIdx - 1];
                    if (sub && typeof sub.execute === "function")
                        fireEntryPayload(sub, resultsList.currentItem, sub.execute);
                }
            }

            // Observe LauncherSearch mode & query changes cleanly
            Connections {
                target: LauncherSearch

                function onActiveModeChanged() {
                    if (root._visorVisible && !root._closing && !root._payloadClosing)
                        visorWin.triggerFrequencyHop();
                }

                function onQueryChanged() {
                    visorWin.syncInputFromService();
                }

                function onResultsChanged() {
                    if (resultsList.count > 0) {
                        resultsList.currentIndex = 0;
                        resultsList.positionViewAtBeginning();
                    }
                }
            }

            Connections {
                target: root

                function onRequestBootSignal() {
                    disengageAnim.stop();
                    payloadFireAnim.stop();
                    visorWin.syncInputFromService();
                    canopyBootAnim.restart();
                    Qt.callLater(() => commandBar.focusInput());
                }

                function onRequestDisengageSignal() {
                    canopyBootAnim.stop();
                    payloadFireAnim.stop();
                    disengageAnim.restart();
                }
            }

            Component.onCompleted: {
                syncInputFromService();
                canopyBootAnim.restart();
                Qt.callLater(() => commandBar.focusInput());
            }

            // ============================================================
            // AVIONICS ANIMATION CHOREOGRAPHY
            // ============================================================

            // 1. Opening Sequence: "Canopy Boot & Horizon Lock-On" (~320ms)
            ParallelAnimation {
                id: canopyBootAnim

                onStarted: {
                    visorWin.originUv = Qt.vector2d(0.5, 0.48);
                    visorWin.collapseScaleX = 1.0;
                    visorWin.collapseScaleY = 1.0;
                    visorWin.launchProgress = 0.0;
                    visorWin.unfurlProgress = 0.0;
                    visorWin.bracketSpread = 36.0;
                    visorWin.visorExpand = 0.08;
                    visorWin.tumblerOpen = 0.0;
                    visorWin.bladeOpen = 0.0;
                    visorWin.cardsOffsetY = 20.0;
                    visorWin.cardsOpacity = 0.0;
                    visorWin.scanProgress = -0.1;
                }

                NumberAnimation { target: visorWin; property: "shockwaveProgress"; from: 0.0; to: 1.0; duration: 240; easing.type: Easing.OutCubic }

                SequentialAnimation {
                    PauseAnimation { duration: 40 }
                    ParallelAnimation {
                        NumberAnimation { target: visorWin; property: "unfurlProgress"; from: 0.0; to: 1.0; duration: 200; easing.type: Easing.OutCubic }
                        NumberAnimation { target: visorWin; property: "bladeOpen"; from: 0.0; to: 1.0; duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.12 }
                    }
                }

                SequentialAnimation {
                    PauseAnimation { duration: 90 }
                    ParallelAnimation {
                        NumberAnimation { target: visorWin; property: "bracketSpread"; from: 36.0; to: 0.0; duration: 180; easing.type: Easing.OutCubic }
                        NumberAnimation { target: visorWin; property: "visorExpand"; from: 0.08; to: 1.0; duration: 190; easing.type: Easing.OutExpo }
                        NumberAnimation { target: visorWin; property: "tumblerOpen"; from: 0.0; to: 1.0; duration: 200; easing.type: Easing.OutBack }
                    }
                }

                SequentialAnimation {
                    PauseAnimation { duration: 140 }
                    ParallelAnimation {
                        NumberAnimation { target: visorWin; property: "scanProgress"; from: 0.0; to: 1.0; duration: 200; easing.type: Easing.OutQuad }
                        NumberAnimation { target: visorWin; property: "cardsOffsetY"; from: 20.0; to: 0.0; duration: 180; easing.type: Easing.OutQuad }
                        NumberAnimation { target: visorWin; property: "cardsOpacity"; from: 0.0; to: 1.0; duration: 170; easing.type: Easing.OutQuad }
                    }
                }
            }

            // 2. Mode Switching: "Frequency Hop" (~220ms)
            ParallelAnimation {
                id: frequencyHopAnim

                NumberAnimation { target: visorWin; property: "glitchProgress"; from: 0.0; to: 1.0; duration: 110; easing.type: Easing.Linear }
                NumberAnimation { target: visorWin; property: "deckOffsetX"; from: 34.0; to: 0.0; duration: 210; easing.type: Easing.OutBack; easing.overshoot: 1.05 }

                onStopped: visorWin.glitchProgress = 0.0
            }

            // 3. Launch Sequence: "Afterburner Payload Fire" (240ms)
            SequentialAnimation {
                id: payloadFireAnim

                ParallelAnimation {
                    NumberAnimation { target: visorWin; property: "shockwaveProgress"; from: 0.0; to: 0.9; duration: 170; easing.type: Easing.OutCubic }
                    NumberAnimation { target: visorWin; property: "launchProgress"; from: 0.0; to: 1.0; duration: 160; easing.type: Easing.OutQuad }

                    SequentialAnimation {
                        PauseAnimation { duration: 35 }
                        ScriptAction {
                            script: {
                                const fn = visorWin._pendingExecuteFn;
                                visorWin._pendingExecuteFn = null;
                                if (typeof fn === "function")
                                    fn();
                            }
                        }
                    }
                }

                // Horizon beam implosion collapse
                ParallelAnimation {
                    NumberAnimation { target: visorWin; property: "collapseScaleY"; from: 1.0; to: 0.015; duration: 65; easing.type: Easing.InCubic }
                    SequentialAnimation {
                        PauseAnimation { duration: 35 }
                        NumberAnimation { target: visorWin; property: "collapseScaleX"; from: 1.0; to: 0.0; duration: 65; easing.type: Easing.InExpo }
                    }
                }

                ScriptAction {
                    script: root._completeClose()
                }
            }

            // 4. Closing Sequence: "Emergency Disengage" (180ms)
            SequentialAnimation {
                id: disengageAnim

                ParallelAnimation {
                    NumberAnimation { target: visorWin; property: "bracketSpread"; to: 44.0; duration: 150; easing.type: Easing.InCubic }
                    NumberAnimation { target: visorWin; property: "bladeOpen"; to: 0.0; duration: 140; easing.type: Easing.InCubic }
                    NumberAnimation { target: visorWin; property: "cardsOffsetY"; to: -20.0; duration: 150; easing.type: Easing.InCubic }
                    NumberAnimation { target: visorWin; property: "cardsOpacity"; to: 0.0; duration: 140; easing.type: Easing.InQuad }
                    NumberAnimation { target: visorWin; property: "visorExpand"; to: 0.15; duration: 160; easing.type: Easing.InCubic }
                    NumberAnimation { target: visorWin; property: "tumblerOpen"; to: 0.0; duration: 120; easing.type: Easing.InQuad }
                    NumberAnimation { target: visorWin; property: "unfurlProgress"; to: 0.0; duration: 160; easing.type: Easing.InCubic }
                }

                ScriptAction {
                    script: root._completeClose()
                }
            }

            // ============================================================
            // FULL-SCREEN HUD STAGE
            // ============================================================
            Item {
                id: hudStageRoot
                anchors.fill: parent
                focus: true

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) {
                        root.requestClose();
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_Tab) {
                        LauncherSearch.cycleMode(1);
                        commandBar.focusInput();
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_Backtab) {
                        LauncherSearch.cycleMode(-1);
                        commandBar.focusInput();
                        event.accepted = true;
                        return;
                    }
                    if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_N) {
                        visorWin.moveCurrentIndex(1);
                        event.accepted = true;
                        return;
                    }
                    if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_P) {
                        visorWin.moveCurrentIndex(-1);
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_Down) {
                        visorWin.moveCurrentIndex(1);
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_Up) {
                        visorWin.moveCurrentIndex(-1);
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        visorWin.fireEntryPayload(LauncherSearch.results[resultsList.currentIndex], resultsList.currentItem, null);
                        event.accepted = true;
                        return;
                    }
                    // Route printable text straight back to the search input if focus slipped
                    if (event.text && event.text.length > 0 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                        commandBar.focusInput();
                    }
                }

                // Transparent click-to-dismiss backdrop (only HUD shapes & content render)
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.requestClose()
                }

                // Central scaled cockpit visor frame (collapses to horizon line on launch)
                Item {
                    id: hudFrame
                    anchors.centerIn: parent
                    width: Math.min(parent.width * 0.94, 1480)
                    height: Math.min(parent.height * 0.94, 1020)
                    transformOrigin: Item.Center

                    readonly property real targetCardsH: Math.min(
                        height * (workspaceArc.shouldShow ? 0.41 : 0.54),
                        460
                    )
                    readonly property real discreteContentH: (workspaceArc.shouldShow
                        ? (Math.min(182, height * 0.215) + 12)
                        : 0) + commandBar.height + 12 + targetCardsH + 12 + footerPill.height

                    transform: Scale {
                        origin.x: hudFrame.width / 2
                        origin.y: hudFrame.height / 2
                        xScale: visorWin.collapseScaleX
                        yScale: visorWin.collapseScaleY
                    }

                    // Absorb clicks inside cockpit frame so backdrop doesn't dismiss while interacting inside HUD chrome
                    MouseArea {
                        anchors.fill: parent
                        onClicked: event => {
                            event.accepted = true;
                            commandBar.focusInput();
                        }
                    }

                    // Background compass arc, telemetry crosshairs & clamping corner brackets
                    HudVisorCanvas {
                        id: hudCanvas
                        anchors.fill: parent
                        theme: visorWin.hudTheme
                        unfurlProgress: visorWin.unfurlProgress
                        bracketSpread: visorWin.bracketSpread
                        contentWidth: mainHudColumn.width
                        contentHeight: hudFrame.discreteContentH
                        liveContentHeight: mainHudColumn.height
                    }

                    // Primary centered vertical HUD stack
                    ColumnLayout {
                        id: mainHudColumn
                        anchors.centerIn: parent
                        width: Math.min(parent.width * 0.90, 1080)
                        spacing: 12

                        // 1. Auto-hiding & toggleable Workspace Arc Strip
                        Item {
                            id: workspaceArcSlot
                            Layout.fillWidth: true
                            Layout.preferredHeight: workspaceArc.shouldShow
                                ? Math.min(182, hudFrame.height * 0.215)
                                : 0
                            clip: true
                            visible: Layout.preferredHeight > 2

                            Behavior on Layout.preferredHeight {
                                NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                            }

                            WorkspaceArcStrip {
                                id: workspaceArc
                                anchors.fill: parent
                                screen: visorWin.screen
                                theme: visorWin.hudTheme
                                enabled: Config.options?.overview?.enable ?? false
                                typing: visorWin._isTyping
                                bladeOpen: visorWin.bladeOpen
                            }
                        }

                        // 2. Command Ribbon + Mode Tumblers
                        LauncherCommandBar {
                            id: commandBar
                            Layout.fillWidth: true
                            Layout.maximumWidth: 1020
                            Layout.alignment: Qt.AlignHCenter
                            theme: visorWin.hudTheme
                            searchingText: visorWin._liveTypedText
                            visorExpand: visorWin.visorExpand
                            tumblerOpen: visorWin.tumblerOpen

                            onQueryEdited: text => visorWin.handleQueryEdited(text)
                            onMoveSelection: delta => visorWin.moveCurrentIndex(delta)
                            onCycleMode: step => LauncherSearch.cycleMode(step)
                            onSelectMode: mode => {
                                LauncherSearch.switchMode(mode);
                                commandBar.focusInput();
                            }
                            onSubmitCurrent: {
                                visorWin.fireEntryPayload(
                                    LauncherSearch.results[resultsList.currentIndex],
                                    resultsList.currentItem,
                                    null
                                );
                            }
                            onTriggerSelectedAction: idx => visorWin.triggerCurrentAction(idx)
                            onCloseRequested: root.requestClose()
                            onRegionSearchRequested: {
                                root.requestClose();
                                Quickshell.execDetached(["qs", "-p", Quickshell.shellPath(""), "ipc", "call", "region", "search"]);
                            }
                            onFrequencyHop: visorWin.triggerFrequencyHop()
                        }

                        // 3. Lower Two-Column Stage: Left Result Cards (~60%) + Right Helper Deck (~40%)
                        Item {
                            id: cardsStage
                            Layout.fillWidth: true
                            Layout.maximumWidth: 1040
                            Layout.preferredHeight: hudFrame.targetCardsH
                            Layout.alignment: Qt.AlignHCenter

                            opacity: visorWin.cardsOpacity
                            transform: Translate {
                                y: visorWin.cardsOffsetY
                            }

                            Behavior on Layout.preferredHeight {
                                NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                            }

                            // Frequency-Hop Shader Wrapper
                            layer.enabled: visorWin.glitchProgress > 0.001 && visorWin.glitchProgress < 0.999
                            layer.smooth: true
                            layer.effect: ShaderEffect {
                                readonly property real progress: visorWin.glitchProgress
                                readonly property real seed: visorWin.glitchSeed
                                readonly property vector2d resolution: Qt.vector2d(Math.max(1, cardsStage.width), Math.max(1, cardsStage.height))
                                readonly property color accentColor: visorWin.hudTheme.accent
                                fragmentShader: Qt.resolvedUrl("../../components/shaders/hud_glitch.frag.qsb")
                            }

                            RowLayout {
                                anchors.fill: parent
                                spacing: 14

                                // LEFT COLUMN (~60%): Active Search Result Cards
                                Item {
                                    Layout.fillHeight: true
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 60

                                    // Elastic sliding reticle frame tracking current row
                                    Rectangle {
                                        id: slidingReticle
                                        z: 10
                                        visible: resultsList.count > 0 && resultsList.currentItem !== null
                                        x: 2
                                        y: resultsList.currentItem
                                            ? (resultsList.currentItem.y - resultsList.contentY + 2)
                                            : 2
                                        width: Math.max(0, resultsList.width - 4)
                                        height: resultsList.currentItem ? Math.max(0, resultsList.currentItem.height - 4) : 58
                                        radius: 8
                                        color: "transparent"
                                        border.width: 1.6
                                        border.color: visorWin.hudTheme.accentBright

                                        Behavior on y {
                                            NumberAnimation { duration: 140; easing.type: Easing.OutQuint }
                                        }
                                        Behavior on height {
                                            NumberAnimation { duration: 110; easing.type: Easing.OutQuad }
                                        }
                                    }

                                    ListView {
                                        id: resultsList
                                        anchors.fill: parent
                                        clip: true
                                        spacing: 8
                                        reuseItems: true
                                        boundsBehavior: Flickable.StopAtBounds
                                        highlightFollowsCurrentItem: false
                                        model: LauncherSearch.results
                                        currentIndex: 0

                                        delegate: LauncherResultRow {
                                            id: rowDelegate
                                            required property var modelData
                                            required property int index

                                            width: resultsList.width
                                            theme: visorWin.hudTheme
                                            entry: modelData
                                            query: LauncherSearch.cleanQuery
                                            isCurrent: ListView.isCurrentItem

                                            onActivated: {
                                                resultsList.currentIndex = index;
                                                visorWin.fireEntryPayload(entry, rowDelegate, null);
                                            }
                                            onSelectedRequested: {
                                                resultsList.currentIndex = index;
                                            }
                                            onActionTriggered: idx => {
                                                resultsList.currentIndex = index;
                                                visorWin.triggerCurrentAction(idx);
                                            }
                                        }
                                    }

                                    // Empty state telemetry readout
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: Math.min(parent.width, 420)
                                        height: 92
                                        radius: 10
                                        visible: resultsList.count === 0
                                        color: visorWin.hudTheme.cardBg
                                        border.width: 1
                                        border.color: visorWin.hudTheme.borderSoft

                                        Column {
                                            anchors.centerIn: parent
                                            spacing: 4
                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: visorWin._isTyping
                                                    ? Translation.tr("NO TARGETS LOCKED")
                                                    : (Config.options?.overview?.enable
                                                        ? Translation.tr("COCKPIT VISOR ARMED · TYPE TO SEARCH")
                                                        : Translation.tr("TYPE QUERY OR PRESS TAB FOR MODES"))
                                                font.family: visorWin.hudTheme.monoFont
                                                font.pixelSize: 12
                                                font.weight: Font.Bold
                                                color: visorWin.hudTheme.accentBright
                                            }
                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: Translation.tr("Prefixes: = Math  ·  $ Shell  ·  : Emoji  ·  / Actions  ·  ? Web")
                                                font.family: visorWin.hudTheme.uiFont
                                                font.pixelSize: 11
                                                color: visorWin.hudTheme.textMuted
                                            }
                                        }
                                    }
                                }

                                // RIGHT COLUMN (~40%): Live Contextual Helper Cards
                                LauncherContextDeck {
                                    id: contextDeck
                                    Layout.fillHeight: true
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 40
                                    theme: visorWin.hudTheme
                                    deckOffsetX: visorWin.deckOffsetX

                                    onExecuteTriggered: fn => visorWin.fireEntryPayload(null, null, fn)
                                }
                            }
                        }

                        // 4. Bottom Tactical Keybind Footer
                        LauncherFooter {
                            id: footerPill
                            Layout.alignment: Qt.AlignHCenter
                            theme: visorWin.hudTheme
                            opacity: visorWin.cardsOpacity
                        }
                    }
                }

                // ============================================================
                // FULL-SCREEN GPU AVIONICS SHADER OVERLAY
                // (Ignition Ping, Chromatic Shockwave, Telemetry Scanline, Launch Beam)
                // ============================================================
                ShaderEffect {
                    id: visorFxOverlay
                    anchors.fill: parent
                    z: 100
                    blending: true
                    visible: visorWin.shockwaveProgress > 0.001 && visorWin.shockwaveProgress < 0.999
                        || (visorWin.scanProgress > 0.001 && visorWin.scanProgress < 0.999)
                        || (visorWin.launchProgress > 0.001 && visorWin.launchProgress < 0.999)

                    readonly property vector2d resolution: Qt.vector2d(Math.max(1, visorWin.width), Math.max(1, visorWin.height))
                    readonly property real shockwaveProgress: visorWin.shockwaveProgress
                    readonly property real scanProgress: visorWin.scanProgress
                    readonly property real launchProgress: visorWin.launchProgress
                    readonly property vector2d originUv: visorWin.originUv
                    readonly property vector2d launchFromUv: visorWin.launchFromUv
                    readonly property vector2d launchToUv: visorWin.launchToUv
                    readonly property color accentColor: visorWin.hudTheme.accentBright
                    readonly property color secondaryColor: visorWin.hudTheme.secondary

                    fragmentShader: Qt.resolvedUrl("../../components/shaders/hud_visor_fx.frag.qsb")
                }
            }
        }
    }

    // ============================================================
    // IPC & GLOBAL SHORTCUT BINDINGS (preserved API)
    // ============================================================
    IpcHandler {
        target: "search"

        function toggle() {
            root.toggleLauncher("");
        }

        function workspacesToggle() {
            root.toggleWorkspaces();
        }

        function close() {
            root.requestClose();
        }

        function open() {
            root.openWithPrefix("");
        }

        function toggleReleaseInterrupt() {
            GlobalStates.superReleaseMightTrigger = false;
        }

        function clipboardToggle() {
            root.requestClose();
            GlobalStates.clipboardOpen = !GlobalStates.clipboardOpen;
        }
    }

    GlobalShortcut {
        name: "searchToggle"
        description: "Toggles search on press"
        onPressed: root.toggleLauncher("")
    }

    GlobalShortcut {
        name: "overviewWorkspacesClose"
        description: "Closes overview"
        onPressed: root.requestClose()
    }

    GlobalShortcut {
        name: "overviewWorkspacesToggle"
        description: "Toggles workspace overview"
        onPressed: root.toggleWorkspaces()
    }

    GlobalShortcut {
        name: "searchToggleRelease"
        description: "Toggles search on release"
        onPressed: {}
        onReleased: {
            if (!GlobalStates.superReleaseMightTrigger) {
                GlobalStates.superReleaseMightTrigger = true;
                return;
            }
            root.toggleLauncher("");
        }
    }

    GlobalShortcut {
        name: "searchToggleReleaseInterrupt"
        description: "Interrupts search hotkey release"
        onPressed: GlobalStates.superReleaseMightTrigger = false
    }

    GlobalShortcut {
        name: "overviewClipboardToggle"
        description: "Toggle standalone clipboard HUD"
        onPressed: {
            root.requestClose();
            GlobalStates.clipboardOpen = !GlobalStates.clipboardOpen;
        }
    }

    GlobalShortcut {
        name: "overviewEmojiToggle"
        description: "Toggle emoji search mode"
        onPressed: root.toggleModePrefix(Config.options?.search?.prefix?.emojis ?? ":")
    }
}
