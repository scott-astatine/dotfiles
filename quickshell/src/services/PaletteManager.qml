pragma Singleton
pragma ComponentBehavior: Bound

import "../core"
import "../components"
import "../core/functions"
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

/**
 * Centralized global theme lifecycle service:
 * - Watches atomically updated theme_state.json + last_valid / previous_valid disk states
 * - Single authoritative coordinator for off-UI-thread wallpaper/mode/scheme extraction
 * - Maintains diagnostic metadata, contrast audits, and safe previous/last-valid restore
 */
Singleton {
    id: root

    property string filePath: Directories.generatedThemeStatePath
    property string lastValidFilePath: Directories.generatedLastValidThemeStatePath
    property string prevValidFilePath: Directories.generatedPreviousValidThemeStatePath

    property var currentThemeState: ({})
    property var previousThemeState: null
    property var lastValidState: null

    readonly property var wallpaperInfo: currentThemeState?.wallpaper ?? ({})
    readonly property var extractionInfo: currentThemeState?.extraction ?? ({})
    readonly property var extractedCandidates: extractionInfo?.candidates ?? []
    readonly property var contrastDiagnostics: currentThemeState?.contrastDiagnostics ?? []
    readonly property bool extracting: extractProc.running
    readonly property string extractionStatus: extractionInfo?.status ?? (lastError ? "error" : "idle")
    readonly property bool isFallbackActive: Boolean(extractionInfo?.fallbackActivated)
    readonly property bool canRestoreLast: {
        if (isFallbackActive) {
            return _isValidNonFallback(previousThemeState) || _isValidNonFallback(lastValidState);
        }
        return _isValidNonFallback(previousThemeState) && !_statesEqual(previousThemeState, currentThemeState);
    }
    property string lastError: ""
    property int _extractSeq: 0
    property int _appliedSeq: 0
    property bool _restoring: false
    property bool _startupRecoveryPending: false
    property bool _lastValidResolved: false
    property bool _previousValidResolved: false
    property bool _rerunAfterCurrent: false
    property string _pendingScheme: ""
    property bool _pendingForce: false

    Component.onCompleted: {
        if (Directories.isGreeterMode) return;
        normalizePrefsProc.running = true;
    }

    function _isValidNonFallback(st) {
        return Boolean(st && st.schemaVersion === 2 && st.m3 && st.semantic
            && st.extraction?.mode === "dark" && !st.extraction?.fallbackActivated);
    }

    function _statesEqual(a, b) {
        if (!a || !b) return false;
        return (a.wallpaper?.sha256 ?? "") === (b.wallpaper?.sha256 ?? "")
            && (a.wallpaper?.resolvedPath ?? "") === (b.wallpaper?.resolvedPath ?? "")
            && (a.extraction?.mode ?? "") === (b.extraction?.mode ?? "")
            && (a.extraction?.resolvedScheme ?? "") === (b.extraction?.resolvedScheme ?? "")
            && (a.semantic?.accent?.primary ?? "") === (b.semantic?.accent?.primary ?? "");
    }

    function _snakeToM3Key(key) {
        const camel = key.replace(/_([a-z])/g, g => g[1].toUpperCase());
        return camel.startsWith("term") ? camel : `m3${camel}`;
    }

    function _assignColorGroup(targetObj, sourceObj) {
        if (!targetObj || !sourceObj) return;
        for (const key in sourceObj) {
            if (!Object.prototype.hasOwnProperty.call(sourceObj, key)) continue;
            if (!Object.prototype.hasOwnProperty.call(targetObj, key)) continue;
            try {
                targetObj[key] = Qt.color(sourceObj[key]);
            } catch (e) {
                // Keep existing valid token if malformed value arrives
            }
        }
    }

    function _assignM3Map(m3Obj) {
        if (!m3Obj) return;
        for (const key in m3Obj) {
            if (!Object.prototype.hasOwnProperty.call(m3Obj, key)) continue;
            const targetKey = _snakeToM3Key(key);
            if (!Object.prototype.hasOwnProperty.call(Appearance.m3colors, targetKey)) continue;
            try {
                Appearance.m3colors[targetKey] = Qt.color(m3Obj[key]);
            } catch (e) {
                // Ignore malformed color string
            }
        }
        // Dark is the only supported global appearance mode, including legacy state files.
    }

    function _applyParsedState(parsed) {
        currentThemeState = parsed;
        lastError = parsed.extraction?.fallbackActivated ? String(parsed.extraction?.fallbackReason || "Fallback active") : "";

        if (typeof parsed.vibrancy === "number" && Number.isFinite(parsed.vibrancy)) {
            Appearance.wallpaperVibrancy = parsed.vibrancy;
        }
        _assignM3Map(parsed.m3);

        const sem = parsed.semantic;
        _assignColorGroup(Appearance.semantic, sem.foundation);
        _assignColorGroup(Appearance.semantic, sem.accent);
        _assignColorGroup(Appearance.semantic, sem.typography);
        _assignColorGroup(Appearance.semantic, sem.status);
        _assignColorGroup(Appearance.glass, parsed.glass);
    }

    function applyThemeStateJson(fileContent) {
        if (!fileContent || !fileContent.trim()) {
            if (!currentThemeState?.schemaVersion) queueStartupRecovery();
            return;
        }
        try {
            const parsed = JSON.parse(fileContent);
            if (!parsed || typeof parsed !== "object" || parsed.schemaVersion !== 2 || !parsed.m3 || !parsed.semantic
                || parsed.extraction?.mode !== "dark") {
                lastError = "Invalid theme_state JSON object";
                if (!currentThemeState?.schemaVersion) queueStartupRecovery();
                return;
            }

            if (!_restoring && _isValidNonFallback(currentThemeState) && !_statesEqual(currentThemeState, parsed)) {
                previousThemeState = currentThemeState;
            }
            _restoring = false;

            _applyParsedState(parsed);

            _startupRecoveryPending = false;
            if (!Directories.isGreeterMode) greeterSyncTimer.restart();
        } catch (err) {
            _restoring = false;
            lastError = `Failed parsing theme state: ${err}`;
            if (!currentThemeState?.schemaVersion) queueStartupRecovery();
        }
    }

    function queueStartupRecovery() {
        if (Directories.isGreeterMode) return;
        _startupRecoveryPending = true;
        _lastValidResolved = false;
        _previousValidResolved = false;
        lastValidFileView.reload();
        prevValidFileView.reload();
        startupRecoveryTimer.restart();
    }

    function recoverStartupState() {
        if (!_startupRecoveryPending || currentThemeState?.schemaVersion) return;
        if (!_lastValidResolved || !_previousValidResolved) {
            startupRecoveryTimer.restart();
            return;
        }
        if (_isValidNonFallback(lastValidState) || _isValidNonFallback(previousThemeState)) {
            restoreStateProc.sourceTag = _isValidNonFallback(lastValidState) ? "last_valid" : "previous";
            restoreStateProc.running = false;
            restoreStateProc.running = true;
        } else {
            scheduleExtraction(false, "");
        }
    }

    function applyLastValidJson(fileContent) {
        if (!fileContent || !fileContent.trim()) {
            lastValidState = null;
            return;
        }
        try {
            const parsed = JSON.parse(fileContent);
            lastValidState = _isValidNonFallback(parsed) ? parsed : null;
        } catch (e) { lastValidState = null; }
    }

    function applyPreviousValidJson(fileContent) {
        if (!fileContent || !fileContent.trim()) {
            previousThemeState = null;
            return;
        }
        try {
            const parsed = JSON.parse(fileContent);
            if (_isValidNonFallback(parsed) && (!_isValidNonFallback(currentThemeState) || !_statesEqual(parsed, currentThemeState))) {
                previousThemeState = parsed;
            } else {
                previousThemeState = null;
            }
        } catch (e) { previousThemeState = null; }
    }

    function reapplyTheme() {
        lastValidFileView.reload();
        prevValidFileView.reload();
        themeStateFileView.reload();
        if (!currentThemeState || !currentThemeState.schemaVersion) {
            scheduleExtraction(false, "");
        }
    }

    function scheduleExtraction(force, schemeOverride) {
        if (Directories.isGreeterMode) return;
        if (force) _pendingForce = true;
        if (schemeOverride) _pendingScheme = schemeOverride;
        extractDebounce.restart();
    }

    function reprocessCurrentWallpaper() {
        scheduleExtraction(true, "");
    }

    function setDarkMode(dark) {
        scheduleExtraction(false, "");
    }

    function toggleLightDark() {
        setDarkMode(true);
    }

    function setAccentColor(color) {
        const value = String(color ?? "").trim();
        if (value && !/^#?[0-9A-Fa-f]{6}$/.test(value)) return false;
        Config.options.appearance.palette.accentColor = value ? (value.startsWith("#") ? value : `#${value}`) : "";
        scheduleExtraction(false, "");
        return true;
    }

    function restoreLastValid() {
        if (!canRestoreLast) return false;
        const useLastValid = isFallbackActive && _isValidNonFallback(lastValidState);
        const sourceTag = useLastValid ? "last_valid" : "previous";
        const targetState = (sourceTag === "last_valid" && useLastValid) ? lastValidState : (previousThemeState || lastValidState);
        if (!_isValidNonFallback(targetState)) return false;

        _restoring = true;
        previousThemeState = null;
        lastValidState = targetState;
        _applyParsedState(targetState);

        restoreStateProc.sourceTag = sourceTag;
        restoreStateProc.running = false;
        restoreStateProc.running = true;
        return true;
    }

    Timer {
        id: extractDebounce
        interval: 160
        repeat: false
        onTriggered: {
            if (extractProc.running) {
                root._rerunAfterCurrent = true;
                return;
            }
            const wall = (Config.options?.background?.wallpaperPath || "").trim();
            if (!wall) return;
            root._extractSeq += 1;
            const mySeq = root._extractSeq;
            const args = ["python3", Directories.wallpaperExtractColorsScriptPath, wall, "--mode", "dark"];
            const schemeVal = root._pendingScheme || (Config.options?.appearance?.palette?.type ?? "");
            if (schemeVal) args.push("--scheme", schemeVal);
            const accVal = (Config.options?.appearance?.palette?.accentColor ?? "").trim();
            if (/^#?[0-9A-Fa-f]{6}$/.test(accVal)) args.push("--accent", accVal.startsWith("#") ? accVal : ("#" + accVal));
            if (root._pendingForce) args.push("--force");

            root._pendingScheme = "";
            root._pendingForce = false;

            extractProc.seq = mySeq;
            extractProc.command = args;
            extractProc.running = false;
            extractProc.running = true;
        }
    }

    Process {
        id: normalizePrefsProc
        command: ["python3", Directories.wallpaperExtractColorsScriptPath, "--normalize-dark-preferences"]
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim()) root.lastError = text.trim();
            }
        }
    }

    Process {
        id: extractProc
        property int seq: 0
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim()) root.lastError = text.trim();
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (extractProc.seq >= root._appliedSeq) {
                root._appliedSeq = extractProc.seq;
                lastValidFileView.reload();
                prevValidFileView.reload();
                themeStateFileView.reload();
            }
            if (root._rerunAfterCurrent) {
                root._rerunAfterCurrent = false;
                extractDebounce.restart();
            }
        }
    }

    Timer {
        id: startupRecoveryTimer
        interval: 100
        repeat: false
        onTriggered: root.recoverStartupState()
    }

    Process {
        id: restoreStateProc
        property string sourceTag: "previous"
        command: ["python3", Directories.wallpaperExtractColorsScriptPath, "--restore-state", sourceTag]
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim()) root.lastError = text.trim();
            }
        }
        onExited: (exitCode, exitStatus) => {
            lastValidFileView.reload();
            prevValidFileView.reload();
            themeStateFileView.reload();
            if (exitCode !== 0 && root._startupRecoveryPending) {
                root._startupRecoveryPending = false;
                root.scheduleExtraction(false, "");
            }
        }
    }

    Connections {
        target: Config.options.background
        function onWallpaperPathChanged() {
            if (Directories.isGreeterMode || !Config.ready) return;
            const newPath = (Config.options.background.wallpaperPath || "").trim();
            if (!newPath) return;
            const curPath = (root.wallpaperInfo?.path || "").trim();
            const curReqScheme = (root.extractionInfo?.requestedScheme || "");
            const cfgScheme = (Config.options?.appearance?.palette?.type || "auto");
            // Skip duplicate extraction if external setter (setwallpaper.sh / shufflewallpaper) already wrote state for this exact path + scheme
            if (newPath === curPath && curReqScheme === cfgScheme && !root.isFallbackActive) {
                greeterSyncTimer.restart();
                return;
            }
            root.scheduleExtraction(false, "");
        }
    }

    Timer {
        id: greeterSyncTimer
        interval: 250
        repeat: false
        onTriggered: {
            if (Directories.isGreeterMode) return;
            const syncScript = `${FileUtils.trimFileProtocol(Directories.scriptPath)}/greetd/sync_greeter_state.sh`;
            Quickshell.execDetached(["bash", syncScript]);
        }
    }

    function regenerateCursor(styleOverride = ""): void {
        if (Directories.isGreeterMode) return;
        const script = `${FileUtils.trimFileProtocol(Directories.scriptPath)}/cursor/generate_cursor.py`;
        const style = (styleOverride || Config.options?.appearance?.cursor?.style || "valkyrie").toString();
        Quickshell.execDetached(["python3", script, "--force", "--style", style]);
    }

    function applyCursorSize(sizePx: int): void {
        if (Directories.isGreeterMode) return;
        const sz = Math.max(16, Math.min(96, Math.round(sizePx)));
        const script = `${FileUtils.trimFileProtocol(Directories.scriptPath)}/cursor/generate_cursor.py`;
        Quickshell.execDetached(["hyprctl", "setcursor", "Cockpit-HUD", `${sz}`]);
        Quickshell.execDetached(["python3", script, "--sync-only", "--size", `${sz}`]);
    }

    Connections {
        target: Config.options.appearance.cursor
        function onSizeChanged() {
            if (!Config.ready) return;
            root.applyCursorSize(Config.options.appearance.cursor.size);
        }
        function onThemeSyncChanged() {
            if (!Config.ready) return;
            if (Config.options.appearance.cursor.themeSync)
                root.regenerateCursor();
        }
        function onStyleChanged() {
            if (!Config.ready) return;
            root.regenerateCursor(Config.options.appearance.cursor.style);
        }
    }

    Connections {
        target: Config.options.appearance.palette
        function onTypeChanged() {
            if (!Config.ready) return;
            const nextScheme = Config.options.appearance.palette.type;
            if (nextScheme === root.extractionInfo?.requestedScheme) return;
            root.scheduleExtraction(false, nextScheme);
        }
        function onAccentColorChanged() {
            if (!Config.ready) return;
            root.scheduleExtraction(false, "");
        }
    }

    FileView {
        id: themeStateFileView
        path: Qt.resolvedUrl(root.filePath)
        watchChanges: true
        onFileChanged: {
            lastValidFileView.reload();
            prevValidFileView.reload();
            themeStateFileView.reload();
        }
        onLoaded: root.applyThemeStateJson(themeStateFileView.text())
        onLoadFailed: {
            if (!root.currentThemeState?.schemaVersion) root.queueStartupRecovery();
        }
    }

    FileView {
        id: lastValidFileView
        path: Qt.resolvedUrl(root.lastValidFilePath)
        watchChanges: true
        onFileChanged: lastValidFileView.reload()
        onLoaded: {
            root._lastValidResolved = true;
            root.applyLastValidJson(lastValidFileView.text());
        }
        onLoadFailed: {
            root._lastValidResolved = true;
            root.applyLastValidJson("");
        }
    }

    FileView {
        id: prevValidFileView
        path: Qt.resolvedUrl(root.prevValidFilePath)
        watchChanges: true
        onFileChanged: prevValidFileView.reload()
        onLoaded: {
            root._previousValidResolved = true;
            root.applyPreviousValidJson(prevValidFileView.text());
        }
        onLoadFailed: {
            root._previousValidResolved = true;
            root.applyPreviousValidJson("");
        }
    }

    GlobalShortcut {
        name: "themeInspectorToggle"
        description: "Toggle Global Theme Diagnostic Inspector"
        onPressed: GlobalStates.themeInspectorOpen = !GlobalStates.themeInspectorOpen
    }

    IpcHandler {
        target: "theme"

        function toggleLightDark(): void {
            root.setDarkMode(true);
        }

        function inspect(): void {
            GlobalStates.themeInspectorOpen = true;
        }

        function closeInspector(): void {
            GlobalStates.themeInspectorOpen = false;
        }

        function toggleInspector(): void {
            GlobalStates.themeInspectorOpen = !GlobalStates.themeInspectorOpen;
        }

        function refresh(): void {
            root.reprocessCurrentWallpaper();
        }

        function restoreLastValid(): void {
            root.restoreLastValid();
        }
    }
}
