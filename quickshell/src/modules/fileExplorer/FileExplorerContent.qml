pragma ComponentBehavior: Bound

import "../../components"
import "../../core"
import "../../core/functions"
import "../../core/models"
import "../../services"
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io

Item {
    id: root

    signal dismissStarted()
    signal closed()

    readonly property alias isDismissing: vaporFx.isDismissing

    // Core UI & Modal State
    property string mode: "NORMAL" // NORMAL | VISUAL | SEARCH | COMMAND | RENAME | CONFIRM
    property string pendingKey: ""
    property string filterText: ""
    property string sortMode: "name" // name | date | size
    property bool sortReversed: false
    property bool showHidden: Config.options.fileExplorer?.showHidden ?? false
    property bool addressEditing: false
    property bool showHelp: false
    property bool previewExpanded: false
    property real previewTextScale: 1.0
    property real previewImageZoom: 1.0
    property bool previewImageFit: true
    property bool fuzzyFinderOpen: false

    // Selection, Clipboard & Navigation State
    property int currentIndex: 0
    property int visualAnchor: -1
    property var selectedPaths: []
    property var clipboardPaths: []
    property string clipboardOp: "" // "copy" | "cut"
    property bool externalDragActive: false
    property var externalDragPaths: []
    property int _dragGen: 0
    property string _lastGhostFile: ""
    property string _ghostTitle: ""
    property string _ghostIcon: "draft"
    property bool _ghostIsDir: false
    property int _ghostCount: 1
    property string _ghostImageSource: ""
    property string pendingFocusPath: ""
    property var visibleEntries: []
    property bool keyboardNavigating: false
    property real lastMouseRootX: -1
    property real lastMouseRootY: -1

    // Multi-Tab State
    property var tabs: []
    property int activeTabIndex: 0
    property string lastVisitedPath: Config.options.fileExplorer?.lastVisitedPath ?? ""
    property string lastObservedPath: ""
    property string previousVisitedPath: ""
    property string _bootstrapDir: ""

    // Undo Stack
    property var undoStack: []

    // Git Status State
    property string gitBranch: ""
    property int gitDirtyCount: 0
    property var gitStatuses: ({})

    // Confirmation & Toast State
    property string confirmPrompt: ""
    property string confirmAction: "" // "trash" | "delete"
    property var confirmPaths: []
    property string statusMessage: ""
    property bool statusIsError: false

    // Tab Completion State (for : command mode and Ctrl+l address bar)
    property var completionCandidates: []
    property int completionIndex: -1
    property string completionTarget: "" // "command" | "address"
    property bool completionApplying: false

    readonly property var commandSpecs: [
        { verb: "cd", needsArg: true },
        { verb: "mkdir", needsArg: true },
        { verb: "touch", needsArg: true },
        { verb: "sort", needsArg: true },
        { verb: "sort!", needsArg: true },
        { verb: "hidden", needsArg: false },
        { verb: "nvim", needsArg: false },
        { verb: "open", needsArg: false },
        { verb: "term", needsArg: false },
        { verb: "trash", needsArg: false },
        { verb: "restore", needsArg: false },
        { verb: "undo", needsArg: false },
        { verb: "delete", needsArg: false },
        { verb: "tabnew", needsArg: true },
        { verb: "tabclose", needsArg: false },
        { verb: "pin", needsArg: true },
        { verb: "unpin", needsArg: false },
        { verb: "marks", needsArg: false },
        { verb: "delmarks", needsArg: true },
        { verb: "extract", needsArg: false },
        { verb: "zip", needsArg: true },
        { verb: "chmod", needsArg: true },
        { verb: "wallpaper", needsArg: false },
        { verb: "help", needsArg: false },
        { verb: "quit", needsArg: false }
    ]

    // Preview & Telemetry State
    property var inspectedItem: null
    property bool inspectLoading: false
    property var devicesList: []
    property real lastIoSectors: -1
    property var ioLevels: [0.18, 0.28, 0.22, 0.42, 0.55, 0.36, 0.68, 0.48, 0.32, 0.58, 0.44, 0.26, 0.38, 0.22, 0.16, 0.12]
    property var basePlacesList: [
        { label: "Home", icon: "home", path: Directories.homePath, shortcut: "gh" },
        { label: "Trash", icon: "delete", path: Directories.homePath + "/.local/share/Trash/files", shortcut: "gt" }
    ]
    readonly property var placesList: {
        const merged = basePlacesList.slice();
        const seen = {};
        for (let i = 0; i < merged.length; i++) {
            seen[merged[i].path.replace(/\/$/, "") || "/"] = true;
        }
        const pinned = Config.options.fileExplorer?.pinnedPlaces ?? [];
        for (let j = 0; j < pinned.length; j++) {
            const item = pinned[j];
            if (!item || !item.path) continue;
            const clean = String(item.path).replace(/\/$/, "") || "/";
            if (seen[clean]) continue;
            seen[clean] = true;
            merged.push({
                label: item.label || FileUtils.folderNameForPath(clean) || clean,
                icon: "push_pin",
                path: clean,
                shortcut: "",
                pinned: true
            });
        }
        return merged;
    }

    readonly property string helperScript: FileUtils.trimFileProtocol(Directories.scriptPath) + "/files/file_helper.py"
    readonly property string trashPath: Directories.homePath + "/.local/share/Trash/files"
    readonly property string currentPath: {
        const p = FileUtils.trimFileProtocol(folderModel.folder.toString());
        return p.length > 0 ? p : Directories.homePath;
    }
    readonly property bool inHomeSubtree: {
        const cleanCur = currentPath.replace(/\/$/, "") || "/";
        const cleanHome = Directories.homePath.replace(/\/$/, "");
        return cleanCur === cleanHome || cleanCur.startsWith(cleanHome + "/");
    }
    readonly property var currentEntry: (currentIndex >= 0 && currentIndex < visibleEntries.length) ? visibleEntries[currentIndex] : null

    FileExplorerTheme {
        id: explorerTheme
    }

    focus: true

    Component.onCompleted: {
        const startDir = Config.options.fileExplorer?.defaultPath || Directories.homePath;
        const cleanStart = startDir.replace(/\/$/, "") || "/";
        const savedLast = (Config.options.fileExplorer?.lastVisitedPath ?? "").trim();
        const cleanSaved = savedLast ? (savedLast.replace(/\/$/, "") || "/") : "";
        _bootstrapDir = cleanStart;
        lastObservedPath = startDir;
        previousVisitedPath = (cleanSaved && cleanSaved !== cleanStart) ? savedLast : "";
        if (!savedLast) {
            lastVisitedPath = startDir;
            Config.options.fileExplorer.lastVisitedPath = startDir;
        }
        tabs = [{ path: startDir, focusPath: "", label: tabLabelForPath(startDir) }];
        activeTabIndex = 0;
        navigateTo(startDir);
        placesProc.running = true;
        devicesProc.running = true;
        Qt.callLater(() => root.forceActiveFocus());
    }

    function goLastVisitedDir() {
        const target = (previousVisitedPath || lastVisitedPath || "").trim();
        if (!target) {
            showStatus("No previous directory saved", true);
            return;
        }
        const current = currentPath.replace(/\/$/, "") || "/";
        const previous = target.replace(/\/$/, "") || "/";
        if (current === previous) {
            showStatus("Already in the last visited directory");
            return;
        }
        navigateTo(target);
    }

    function dismiss() {
        vaporFx.dismiss();
    }

    function reopen() {
        vaporFx.reopen();
        Qt.callLater(() => root.forceActiveFocus());
    }

    // Folder model with back/forward history
    FolderListModelWithHistory {
        id: folderModel
        showDotAndDotDot: false
        showHidden: root.showHidden
        showDirsFirst: true
        sortReversed: root.sortReversed
        sortField: {
            if (root.sortMode === "date") return FolderListModel.Time;
            if (root.sortMode === "size") return FolderListModel.Size;
            return FolderListModel.Name;
        }

        onStatusChanged: rebuildTimer.restart()
        onCountChanged: rebuildTimer.restart()
        onDataChanged: rebuildTimer.restart()
        onRowsInserted: rebuildTimer.restart()
        onRowsRemoved: rebuildTimer.restart()
        onModelReset: rebuildTimer.restart()
        onFolderChanged: {
            root.selectedPaths = [];
            root.visualAnchor = -1;
            if (root.mode === "VISUAL") root.mode = "NORMAL";
            const p = FileUtils.trimFileProtocol(folderModel.folder.toString());
            if (p) {
                const cleanP = p.replace(/\/$/, "") || "/";
                if (root._bootstrapDir && cleanP === root._bootstrapDir) {
                    root._bootstrapDir = "";
                    root.lastObservedPath = p;
                } else {
                    root._bootstrapDir = "";
                    if (root.lastObservedPath && (root.lastObservedPath.replace(/\/$/, "") || "/") !== cleanP) {
                        root.previousVisitedPath = root.lastObservedPath;
                    }
                    root.lastObservedPath = p;
                    root.lastVisitedPath = p;
                    Config.options.fileExplorer.lastVisitedPath = p;
                }
                root.syncActiveTab(p, undefined);
            }
            gitDebounce.restart();
            rebuildTimer.restart();
        }
    }

    Timer {
        id: rebuildTimer
        interval: 15
        onTriggered: root.rebuildEntries()
    }

    Timer {
        id: pendingKeyTimer
        interval: 750
        onTriggered: root.pendingKey = ""
    }

    Timer {
        id: statusTimer
        interval: 2800
        onTriggered: root.statusMessage = ""
    }

    Timer {
        id: inspectDebounce
        interval: 45
        onTriggered: {
            if (!root.currentEntry) {
                root.inspectedItem = null;
                return;
            }
            inspectProc.targetPath = root.currentEntry.path;
            inspectProc.running = false;
            inspectProc.running = true;
        }
    }

    Timer {
        id: devicesTimer
        interval: 1000
        repeat: true
        running: true
        onTriggered: {
            if (!devicesProc.running) devicesProc.running = true;
        }
    }

    Timer {
        id: gitDebounce
        interval: 60
        onTriggered: {
            gitProc.running = false;
            gitProc.targetDir = root.currentPath;
            gitProc.running = true;
        }
    }

    Process {
        id: gitProc
        property string targetDir: ""
        command: ["python3", root.helperScript, "git", targetDir]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    if (data.inRepo) {
                        root.gitBranch = data.branch || "";
                        root.gitDirtyCount = Number(data.dirtyCount ?? 0);
                        root.gitStatuses = data.statuses || {};
                    } else {
                        root.gitBranch = "";
                        root.gitDirtyCount = 0;
                        root.gitStatuses = {};
                    }
                } catch (e) {
                    root.gitBranch = "";
                    root.gitDirtyCount = 0;
                    root.gitStatuses = {};
                }
            }
        }
    }

    // Processes
    Process {
        id: placesProc
        command: ["python3", root.helperScript, "places"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    if (Array.isArray(data.places) && data.places.length > 0) {
                        root.basePlacesList = data.places;
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: inspectProc
        property string targetPath: ""
        command: ["python3", root.helperScript, "inspect", targetPath]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.inspectedItem = JSON.parse(text);
                } catch (e) {
                    root.inspectedItem = null;
                }
                root.inspectLoading = false;
            }
        }
    }

    Process {
        id: devicesProc
        command: ["python3", root.helperScript, "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    if (Array.isArray(data.devices)) {
                        root.devicesList = data.devices;
                    }
                    const sectors = Number(data.ioSectors ?? 0);
                    let activity = 0.08 + Math.min(0.45, (EnvironmentService.cpuUsage ?? 0) * 0.65);
                    if (root.lastIoSectors >= 0 && sectors >= root.lastIoSectors) {
                        const delta = sectors - root.lastIoSectors;
                        if (delta > 0) {
                            activity = Math.min(1.0, Math.max(activity, 0.22 + Math.log10(delta + 1) * 0.22));
                        }
                    }
                    root.lastIoSectors = sectors;

                    const nextLevels = root.ioLevels.slice(1);
                    const jitter = 0.72 + Math.random() * 0.56;
                    nextLevels.push(Math.max(0.08, Math.min(1.0, activity * jitter)));
                    root.ioLevels = nextLevels;
                } catch (e) {}
            }
        }
    }

    Process {
        id: completeProc
        property string targetKind: "command"
        property string prefixHead: ""
        property string partialArg: ""
        property string dirsOnly: "1"
        command: ["python3", root.helperScript, "complete", root.currentPath, partialArg, dirsOnly, root.showHidden ? "1" : "0"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    const matches = Array.isArray(data.matches) ? data.matches : [];
                    const list = matches.map(m => ({
                        display: m.display,
                        fillText: completeProc.prefixHead + m.completed
                    }));
                    root.applyCompletionResult(
                        completeProc.targetKind,
                        completeProc.prefixHead + (data.common || completeProc.partialArg),
                        completeProc.prefixHead + completeProc.partialArg,
                        list
                    );
                } catch (e) {
                    root.clearCompletion();
                }
            }
        }
    }

    Process {
        id: opProc
        property string payload: "{}"
        property bool isUndo: false
        command: ["python3", root.helperScript, "op", payload]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const res = JSON.parse(text);
                    root.showStatus(res.message || (res.ok ? "Done" : "Operation failed"), !res.ok);
                    if (res.ok) {
                        if (!opProc.isUndo && res.undo) {
                            const nextStack = root.undoStack.slice(-24);
                            nextStack.push(res.undo);
                            root.undoStack = nextStack;
                        }
                        if (res.newPath) root.pendingFocusPath = res.newPath;
                        root.selectedPaths = [];
                        if (root.mode === "VISUAL") root.mode = "NORMAL";
                        gitDebounce.restart();
                        inspectDebounce.restart();
                    }
                } catch (e) {
                    root.showStatus("Operation failed", true);
                }
            }
        }
    }

    Process {
        id: clipboardProc
        property string payload: "{}"
        property string modeLabel: "copy" // "copy" | "yank"
        command: ["python3", root.helperScript, "clipboard", payload]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const res = JSON.parse(text);
                    if (clipboardProc.modeLabel === "yank" && res.ok) {
                        const kindNote = res.kind === "image" ? "image -> clipboard" : "clipboard";
                        root.showStatus(`Yanked ${res.count} item(s) (+ ${kindNote})`);
                    } else {
                        root.showStatus(res.message || (res.ok ? "Copied to clipboard" : "Clipboard copy failed"), !res.ok);
                    }
                } catch (e) {
                    root.showStatus("Clipboard copy failed", true);
                }
            }
        }
    }

    // Helper Functions
    function showStatus(msg, isError) {
        statusMessage = msg;
        statusIsError = Boolean(isError);
        statusTimer.restart();
    }

    function expandUserPath(rawPath) {
        let p = (rawPath || "").trim();
        if (p === "~" || p.startsWith("~/")) {
            p = Directories.homePath + p.slice(1);
        }
        return p;
    }

    function navigateTo(rawPath) {
        const clean = expandUserPath(rawPath);
        if (!clean) return;
        const url = clean.startsWith("file://") ? clean : ("file://" + clean);
        if (folderModel.folder.toString() === url) return;
        filterText = "";
        searchInput.text = "";
        folderModel.folder = url;
        syncActiveTab(clean, "");
    }

    function tabLabelForPath(p) {
        const clean = (p || "").replace(/\/$/, "") || "/";
        if (clean === Directories.homePath.replace(/\/$/, "")) return "~";
        if (clean === "/") return "/";
        return FileUtils.folderNameForPath(clean) || clean;
    }

    function syncActiveTab(pathVal, focusVal) {
        if (tabs.length === 0 || activeTabIndex < 0 || activeTabIndex >= tabs.length) return;
        const next = tabs.slice();
        const cur = next[activeTabIndex];
        const nextPath = pathVal || cur.path;
        next[activeTabIndex] = {
            path: nextPath,
            focusPath: focusVal !== undefined ? focusVal : (currentEntry ? currentEntry.path : cur.focusPath),
            label: tabLabelForPath(nextPath)
        };
        tabs = next;
    }

    function openNewTab(targetPath) {
        syncActiveTab(currentPath, currentEntry ? currentEntry.path : "");
        const dir = expandUserPath(targetPath || currentPath) || currentPath;
        const next = tabs.slice();
        next.push({ path: dir, focusPath: "", label: tabLabelForPath(dir) });
        tabs = next;
        activeTabIndex = next.length - 1;
        navigateTo(dir);
        showStatus(`Tab ${activeTabIndex + 1}: ${tabLabelForPath(dir)}`);
    }

    function switchToTab(idx) {
        if (idx < 0 || idx >= tabs.length || idx === activeTabIndex) return;
        syncActiveTab(currentPath, currentEntry ? currentEntry.path : "");
        activeTabIndex = idx;
        const tab = tabs[idx];
        pendingFocusPath = tab.focusPath || "";
        const url = tab.path.startsWith("file://") ? tab.path : ("file://" + tab.path);
        filterText = "";
        searchInput.text = "";
        if (folderModel.folder.toString() === url) {
            rebuildEntries();
        } else {
            folderModel.folder = url;
        }
    }

    function cycleTab(delta) {
        if (tabs.length <= 1) return;
        switchToTab((activeTabIndex + delta + tabs.length) % tabs.length);
    }

    function closeTab(idx) {
        if (tabs.length <= 1) {
            showStatus("Last tab");
            return;
        }
        const target = idx === undefined ? activeTabIndex : idx;
        const next = tabs.slice();
        next.splice(target, 1);
        let nextActive = activeTabIndex;
        if (target < activeTabIndex) nextActive--;
        else if (nextActive >= next.length) nextActive = next.length - 1;
        tabs = next;
        activeTabIndex = nextActive;
        const tab = next[nextActive];
        pendingFocusPath = tab.focusPath || "";
        const url = tab.path.startsWith("file://") ? tab.path : ("file://" + tab.path);
        filterText = "";
        searchInput.text = "";
        if (folderModel.folder.toString() !== url) {
            folderModel.folder = url;
        }
    }

    function navigateShortcut(chord) {
        const match = placesList.find(p => p.shortcut === chord);
        if (match) {
            navigateTo(match.path);
            return;
        }
        if (chord === "gh") navigateTo(Directories.homePath);
        else if (chord === "gc") navigateTo(FileUtils.trimFileProtocol(Directories.config));
        else if (chord === "gt") navigateTo(trashPath);
        else if (chord === "g/") navigateTo("/");
    }

    function goParent() {
        const cur = currentPath.replace(/\/$/, "") || "/";
        if (cur === "/") return;
        pendingFocusPath = cur;
        filterText = "";
        searchInput.text = "";
        folderModel.navigateUp();
    }

    function formatDate(d) {
        if (!d || isNaN(d.getTime())) return "—";
        const now = new Date();
        const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
        const target = new Date(d.getFullYear(), d.getMonth(), d.getDate());
        const diffDays = Math.round((today - target) / 86400000);
        const hh = String(d.getHours()).padStart(2, "0");
        const mm = String(d.getMinutes()).padStart(2, "0");
        if (diffDays === 0) return `Today, ${hh}:${mm}`;
        if (diffDays === 1) return `Yesterday, ${hh}:${mm}`;
        const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
        return `${months[d.getMonth()]} ${String(d.getDate()).padStart(2, "0")}, ${hh}:${mm}`;
    }

    function formatBytes(bytes) {
        const n = Number(bytes) || 0;
        if (n < 1024) return `${n} B`;
        if (n < 1024 * 1024) return `${Math.round(n / 1024)} KB`;
        if (n < 1024 * 1024 * 1024) return `${(n / (1024 * 1024)).toFixed(1)} MB`;
        return `${(n / (1024 * 1024 * 1024)).toFixed(1)} GB`;
    }

    function iconForFile(name, isDir) {
        if (isDir) return "folder";
        const lower = name.toLowerCase();
        if (/\.(png|jpe?g|webp|gif|bmp|svg|avif|ico)$/.test(lower)) return "image";
        if (/\.(zip|tar|gz|tgz|bz2|xz|zst|7z|rar)$/.test(lower)) return "folder_zip";
        if (/\.(mp3|flac|ogg|opus|wav|m4a|aac)$/.test(lower)) return "music_note";
        if (/\.(mp4|mkv|webm|mov|avi|m4v)$/.test(lower)) return "movie";
        if (/\.(pdf)$/.test(lower)) return "picture_as_pdf";
        if (/\.(qml|js|ts|jsx|tsx|py|lua|rs|go|c|cpp|h|hpp|sh|bash|fish|json|yaml|yml|toml|conf|nix|css|html|xml)$/.test(lower)) return "code";
        if (/\.(md|txt|log|rst)$/.test(lower)) return "description";
        return "draft";
    }

    function rebuildEntries() {
        const needle = filterText.trim().toLowerCase();
        const dirs = [];
        const files = [];
        const count = folderModel.count;

        for (let i = 0; i < count; i++) {
            const name = folderModel.get(i, "fileName");
            if (!name) continue;
            if (needle && !name.toLowerCase().includes(needle)) continue;
            const path = folderModel.get(i, "filePath") || FileUtils.trimFileProtocol(folderModel.get(i, "fileURL"));
            const isDir = Boolean(folderModel.get(i, "fileIsDir"));
            const size = folderModel.get(i, "fileSize");
            const mod = folderModel.get(i, "fileModified");
            const entry = {
                name: name,
                path: path,
                isDir: isDir,
                sizeText: isDir ? "—" : formatBytes(size),
                modifiedText: formatDate(mod),
                icon: iconForFile(name, isDir),
                dividerBefore: false
            };
            if (isDir) dirs.push(entry);
            else files.push(entry);
        }

        if (dirs.length > 0 && files.length > 0) {
            files[0].dividerBefore = true;
        }

        const combined = dirs.concat(files);
        visibleEntries = combined;

        if (combined.length === 0) {
            currentIndex = -1;
            inspectedItem = null;
            return;
        }

        let targetIdx = Math.max(0, Math.min(currentIndex, combined.length - 1));
        if (pendingFocusPath) {
            const foundIdx = combined.findIndex(e => e.path === pendingFocusPath);
            if (foundIdx >= 0) targetIdx = foundIdx;
            pendingFocusPath = "";
        }
        setCurrentIndex(targetIdx);
    }

    function setCurrentIndex(idx, fromMouse) {
        if (visibleEntries.length === 0) {
            currentIndex = -1;
            inspectedItem = null;
            return;
        }
        if (!fromMouse) keyboardNavigating = true;
        const clamped = Math.max(0, Math.min(idx, visibleEntries.length - 1));
        currentIndex = clamped;
        fileListView.positionViewAtIndex(clamped, ListView.Contain);

        if (mode === "VISUAL" && visualAnchor >= 0) {
            const lo = Math.min(visualAnchor, clamped);
            const hi = Math.max(visualAnchor, clamped);
            const sel = [];
            for (let i = lo; i <= hi; i++) {
                sel.push(visibleEntries[i].path);
            }
            selectedPaths = sel;
        }

        inspectLoading = true;
        inspectDebounce.restart();
        if (tabs.length > 0 && activeTabIndex >= 0 && activeTabIndex < tabs.length) {
            const cur = tabs[activeTabIndex];
            if (cur.focusPath !== visibleEntries[clamped].path) {
                const next = tabs.slice();
                next[activeTabIndex] = {
                    path: cur.path,
                    focusPath: visibleEntries[clamped].path,
                    label: cur.label
                };
                tabs = next;
            }
        }
    }

    function isEntrySelected(path) {
        return selectedPaths.indexOf(path) !== -1;
    }

    function isEntryCut(path) {
        return clipboardOp === "cut" && clipboardPaths.indexOf(path) !== -1;
    }

    function isEntryYanked(path) {
        return clipboardOp === "copy" && clipboardPaths.indexOf(path) !== -1;
    }

    function targetPaths() {
        if (selectedPaths.length > 0) return selectedPaths.slice();
        if (currentEntry) return [currentEntry.path];
        return [];
    }

    function isEditableTextEntry(entry) {
        if (!entry || entry.isDir) return false;
        return (inspectedItem?.path === entry.path && inspectedItem?.isEditableText)
            || /\.(txt|md|json|jsonc|yaml|yml|toml|ini|conf|cfg|qml|js|ts|py|lua|sh|bash|fish|zsh|c|cpp|h|rs|go|css|html|xml|nix|service)$/i.test(entry.name);
    }

    function openEntry(entry, forceExternal) {
        if (selectedPaths.length > 1) {
            if (forceExternal) {
                for (let i = 0; i < selectedPaths.length; i++) {
                    Quickshell.execDetached(["xdg-open", selectedPaths[i]]);
                }
                showStatus(`Opened ${selectedPaths.length} items`);
                selectedPaths = [];
                visualAnchor = -1;
                mode = "NORMAL";
                dismiss();
                return;
            }
            const entriesByPath = {};
            for (let i = 0; i < visibleEntries.length; i++) {
                entriesByPath[visibleEntries[i].path] = visibleEntries[i];
            }
            const selectedFiles = [];
            let allEditable = true;
            for (let j = 0; j < selectedPaths.length; j++) {
                const p = selectedPaths[j];
                const item = entriesByPath[p];
                if (!item || item.isDir) {
                    allEditable = false;
                    continue;
                }
                selectedFiles.push(p);
                if (!isEditableTextEntry(item)) allEditable = false;
            }
            if (selectedFiles.length > 1 && allEditable) {
                openPathsInNvim(selectedFiles);
                return;
            }
        }
        if (!entry) return;
        if (entry.isDir && !forceExternal) {
            navigateTo(entry.path);
            return;
        }
        if (forceExternal) {
            Quickshell.execDetached(["xdg-open", entry.path]);
            showStatus(`Opened ${entry.name}`);
            dismiss();
            return;
        }
        if (isEditableTextEntry(entry)) {
            Quickshell.execDetached(["kitty", "-e", "nvim", entry.path]);
            showStatus(`Opened ${entry.name} in nvim`);
            dismiss();
        } else {
            Quickshell.execDetached(["xdg-open", entry.path]);
            showStatus(`Opened ${entry.name}`);
            dismiss();
        }
    }

    function applyWallpaperForEntry(entry) {
        if (!entry || entry.isDir || !/\.(png|jpe?g|webp|bmp|avif)$/i.test(entry.name)) {
            showStatus("Select an image file to set as wallpaper", true);
            return;
        }
        Wallpapers.apply(entry.path);
        showStatus(`Wallpaper applied: ${entry.name}`);
    }

    function openPathsInNvim(paths) {
        if (!paths || paths.length === 0) return;
        const entriesByPath = {};
        for (let i = 0; i < visibleEntries.length; i++) {
            entriesByPath[visibleEntries[i].path] = visibleEntries[i];
        }
        const filePaths = [];
        let firstDir = "";
        for (let j = 0; j < paths.length; j++) {
            const p = paths[j];
            const item = entriesByPath[p];
            if (item && item.isDir) {
                if (!firstDir) firstDir = p;
            } else {
                filePaths.push(p);
            }
        }
        if (filePaths.length > 1) {
            Quickshell.execDetached(["kitty", "-e", "nvim", "-p"].concat(filePaths));
            showStatus(`Opened ${filePaths.length} files in nvim tabs`);
        } else if (filePaths.length === 1) {
            Quickshell.execDetached(["kitty", "-e", "nvim", filePaths[0]]);
            showStatus(`Opened ${FileUtils.fileNameForPath(filePaths[0])} in nvim`);
        } else if (firstDir) {
            Quickshell.execDetached(["kitty", "--directory", firstDir, "-e", "nvim", "."]);
        } else {
            return;
        }
        selectedPaths = [];
        visualAnchor = -1;
        mode = "NORMAL";
        dismiss();
    }

    function openInNvim(entry) {
        if (!entry) return;
        openPathsInNvim([entry.path]);
    }

    function openInTerminal(dirPath) {
        Quickshell.execDetached(["kitty", "--directory", dirPath || currentPath]);
        dismiss();
    }

    function copyCurrentPath() {
        const paths = targetPaths();
        if (paths.length === 0) return;
        const joined = paths.join("\n");
        Quickshell.clipboardText = joined;
        Quickshell.execDetached(["wl-copy", joined]);
        showStatus(`Copied path: ${paths.length === 1 ? FileUtils.fileNameForPath(paths[0]) : paths.length + " paths"}`);
    }

    function copyPathsToSystemClipboard(paths, modeLabel) {
        const list = Array.isArray(paths) && paths.length > 0 ? paths : targetPaths();
        if (list.length === 0) return;
        clipboardProc.modeLabel = modeLabel || "copy";
        clipboardProc.payload = JSON.stringify({ paths: list });
        clipboardProc.running = false;
        clipboardProc.running = true;
    }

    function copySelectionToSystemClipboard() {
        const paths = targetPaths();
        if (paths.length === 0) return;
        copyPathsToSystemClipboard(paths, "copy");
    }

    function pathToFileUri(filePath) {
        const normalized = String(filePath || "").replace(/\\/g, "/");
        const encoded = normalized.split("/").map((seg, idx) => (idx === 0 && seg === "") ? "" : encodeURIComponent(seg)).join("/");
        return "file://" + encoded;
    }

    function isDragPreviewImagePath(p) {
        return /\.(png|jpe?g|webp|gif|bmp|ico|svg|avif)$/i.test(String(p || ""));
    }

    function resolveDragPaths(entry, entrySelected) {
        if (entrySelected && selectedPaths.length > 0) {
            return selectedPaths.slice();
        }
        if (entry && entry.path) {
            return [entry.path];
        }
        return [];
    }

    function prepareDragGhost(paths, primaryEntry) {
        const list = Array.isArray(paths) ? paths.filter(Boolean) : [];
        if (list.length === 0) return;
        const firstPath = list[0];
        const firstName = primaryEntry?.name || FileUtils.fileNameForPath(firstPath) || firstPath;
        _ghostCount = list.length;
        _ghostTitle = list.length > 1 ? `${firstName} (+${list.length - 1} more)` : firstName;
        _ghostIsDir = Boolean(primaryEntry?.isDir && list.length === 1);
        _ghostIcon = list.length > 1 ? "file_copy" : (primaryEntry?.icon || (isDragPreviewImagePath(firstPath) ? "image" : "draft"));

        let thumb = "";
        if (list.length === 1 && isDragPreviewImagePath(firstPath)) {
            thumb = pathToFileUri(firstPath);
        } else if (list.length === 1 && inspectedItem && inspectedItem.path === firstPath && inspectedItem.previewImage) {
            thumb = pathToFileUri(inspectedItem.previewImage);
        }
        _ghostImageSource = thumb;

        _dragGen += 1;
        const gen = _dragGen;
        dragProxy.Drag.imageSource = "";
        dragGhostCard.grabToImage(res => {
            if (gen !== root._dragGen) return;
            const outPath = "/tmp/qs-fe-drag-" + gen + ".png";
            if (res.saveToFile(outPath)) {
                if (root._lastGhostFile && root._lastGhostFile !== outPath) {
                    Quickshell.execDetached(["rm", "-f", root._lastGhostFile]);
                }
                root._lastGhostFile = outPath;
                dragProxy.Drag.imageSource = Qt.resolvedUrl("file://" + outPath);
            }
        }, Qt.size(296, 64));
    }

    function beginExternalDrag(paths, primaryEntry) {
        const valid = (Array.isArray(paths) ? paths : []).filter(Boolean);
        if (valid.length === 0) return;

        if (_ghostTitle === "" || _ghostCount !== valid.length) {
            prepareDragGhost(valid, primaryEntry);
        }

        const uriPayload = valid.map(p => pathToFileUri(p)).join("\r\n") + "\r\n";
        externalDragPaths = valid;
        externalDragActive = true;

        dragProxy.Drag.mimeData = {
            "text/uri-list": uriPayload,
            "text/plain": valid.join("\n")
        };
        dragProxy.Drag.supportedActions = Qt.CopyAction;
        dragProxy.Drag.hotSpot = Qt.point(28, 32);
        dragProxy.Drag.startDrag(Qt.CopyAction);
    }

    function yankSelection(isCut) {
        const paths = targetPaths();
        if (paths.length === 0) return;
        clipboardPaths = paths;
        clipboardOp = isCut ? "cut" : "copy";
        selectedPaths = [];
        visualAnchor = -1;
        mode = "NORMAL";
        if (isCut) {
            showStatus(`Cut ${paths.length} item(s)`);
        } else {
            copyPathsToSystemClipboard(paths, "yank");
        }
    }

    function pasteClipboard() {
        if (clipboardPaths.length === 0) {
            showStatus("Clipboard register is empty", true);
            return;
        }
        runFileOp({
            op: clipboardOp === "cut" ? "move" : "copy",
            sources: clipboardPaths,
            destDir: currentPath
        });
        if (clipboardOp === "cut") {
            clipboardPaths = [];
            clipboardOp = "";
        }
    }

    function runFileOp(payloadObj, isUndoOp) {
        opProc.isUndo = Boolean(isUndoOp);
        opProc.payload = JSON.stringify(payloadObj);
        opProc.running = false;
        opProc.running = true;
    }

    function restoreSelected() {
        const paths = targetPaths();
        if (paths.length === 0) {
            showStatus("Select item(s) in Trash to restore", true);
            return;
        }
        runFileOp({ op: "restore", paths: paths }, true);
    }

    function popUndo() {
        if (undoStack.length === 0) {
            showStatus("Nothing to undo", true);
            return;
        }
        const nextStack = undoStack.slice();
        const action = nextStack.pop();
        undoStack = nextStack;
        runFileOp(action, true);
    }

    function undoLastAction() {
        const cleanCur = currentPath.replace(/\/$/, "");
        if (cleanCur === trashPath && targetPaths().length > 0) {
            restoreSelected();
            return;
        }
        popUndo();
    }

    function clearCompletion() {
        completionCandidates = [];
        completionIndex = -1;
        completionTarget = "";
    }

    function setCompletionInputText(target, val) {
        completionApplying = true;
        if (target === "address") {
            addressInput.text = val;
            addressInput.cursorPosition = val.length;
        } else {
            modalInput.text = val;
            modalInput.cursorPosition = val.length;
        }
        completionApplying = false;
    }

    function applyCompletionResult(target, commonFill, currentFill, list) {
        if (list.length === 0) {
            clearCompletion();
            return;
        }
        completionTarget = target;
        if (list.length === 1) {
            setCompletionInputText(target, list[0].fillText);
            completionCandidates = [];
            completionIndex = -1;
            return;
        }
        completionCandidates = list;
        if (commonFill.length > currentFill.length) {
            completionIndex = -1;
            setCompletionInputText(target, commonFill);
        } else {
            completionIndex = 0;
            setCompletionInputText(target, list[0].fillText);
        }
    }

    function runStaticCompletion(target, prefixHead, typed, options) {
        const needle = (typed || "").toLowerCase();
        const filtered = options.filter(o => o.display.toLowerCase().startsWith(needle));
        if (filtered.length === 0) {
            clearCompletion();
            return;
        }
        let common = filtered[0].fillText;
        for (let i = 1; i < filtered.length; i++) {
            const s = filtered[i].fillText;
            let len = Math.min(common.length, s.length);
            for (let k = 0; k < len; k++) {
                if (common[k].toLowerCase() !== s[k].toLowerCase()) {
                    len = k;
                    break;
                }
            }
            common = common.slice(0, len);
        }
        applyCompletionResult(target, common, prefixHead + typed, filtered);
    }

    function triggerCompletion(target, reverse) {
        const step = reverse ? -1 : 1;
        if (completionCandidates.length > 0 && completionTarget === target) {
            const nextIdx = completionIndex < 0
                ? (reverse ? completionCandidates.length - 1 : 0)
                : (completionIndex + step + completionCandidates.length) % completionCandidates.length;
            completionIndex = nextIdx;
            setCompletionInputText(target, completionCandidates[nextIdx].fillText);
            return;
        }

        if (target === "address") {
            completeProc.running = false;
            completeProc.targetKind = "address";
            completeProc.prefixHead = "";
            completeProc.partialArg = addressInput.text;
            completeProc.dirsOnly = "1";
            completeProc.running = true;
            return;
        }

        // Command mode (:)
        const raw = modalInput.text;
        const spaceIdx = raw.indexOf(" ");
        if (spaceIdx < 0) {
            const opts = commandSpecs.map(c => ({
                display: c.verb,
                fillText: c.needsArg ? (c.verb + " ") : c.verb
            }));
            runStaticCompletion("command", "", raw, opts);
            return;
        }

        const verb = raw.slice(0, spaceIdx).toLowerCase();
        const prefixHead = raw.slice(0, spaceIdx + 1);
        const arg = raw.slice(spaceIdx + 1);

        if (verb === "sort" || verb === "sort!") {
            const opts = ["name", "date", "size"].map(s => ({
                display: s,
                fillText: prefixHead + s
            }));
            runStaticCompletion("command", prefixHead, arg, opts);
            return;
        }

        if (verb === "chmod") {
            const opts = ["+x", "-x", "755", "644"].map(s => ({
                display: s,
                fillText: prefixHead + s
            }));
            runStaticCompletion("command", prefixHead, arg, opts);
            return;
        }

        if (verb === "cd" || verb === "mkdir" || verb === "mk" || verb === "touch" || verb === "new") {
            completeProc.running = false;
            completeProc.targetKind = "command";
            completeProc.prefixHead = prefixHead;
            completeProc.partialArg = arg;
            completeProc.dirsOnly = (verb === "cd") ? "1" : "0";
            completeProc.running = true;
        }
    }

    function startRename() {
        if (!currentEntry) return;
        const entry = currentEntry;
        mode = "RENAME";
        modalInput.text = entry.name;
        Qt.callLater(() => {
            modalInput.forceActiveFocus();
            const dot = entry.isDir ? -1 : entry.name.lastIndexOf(".");
            if (dot > 0) modalInput.select(0, dot);
            else modalInput.selectAll();
        });
    }

    function startCommand(prefix) {
        clearCompletion();
        mode = "COMMAND";
        modalInput.text = prefix || "";
        Qt.callLater(() => {
            modalInput.forceActiveFocus();
            modalInput.cursorPosition = modalInput.text.length;
        });
    }

    function startAddressEdit() {
        clearCompletion();
        addressEditing = true;
        addressInput.text = currentPath;
        Qt.callLater(() => {
            addressInput.forceActiveFocus();
            addressInput.selectAll();
        });
    }

    function startConfirm(actionName) {
        const paths = targetPaths();
        if (paths.length === 0) return;
        confirmAction = actionName;
        confirmPaths = paths;
        const label = paths.length === 1 ? `"${FileUtils.fileNameForPath(paths[0])}"` : `${paths.length} items`;
        confirmPrompt = actionName === "delete"
            ? `Permanently DELETE ${label}? [y/Enter] Confirm  [n/Esc] Cancel`
            : `Move ${label} to Trash? [y/Enter] Confirm  [n/Esc] Cancel`;
        mode = "CONFIRM";
        root.forceActiveFocus();
    }

    function executeCommand(rawCmd) {
        const cmd = rawCmd.trim();
        if (!cmd) return;
        const spaceIdx = cmd.indexOf(" ");
        const verb = (spaceIdx >= 0 ? cmd.slice(0, spaceIdx) : cmd).toLowerCase();
        const arg = spaceIdx >= 0 ? cmd.slice(spaceIdx + 1).trim() : "";

        if (verb === "q" || verb === "quit") {
            dismiss();
        } else if (verb === "h" || verb === "help") {
            showHelp = !showHelp;
        } else if (verb === "hidden" || verb === "zh") {
            toggleHidden();
        } else if (verb === "cd") {
            navigateTo(arg || Directories.homePath);
        } else if (verb === "mkdir" || verb === "mk") {
            if (!arg) { showStatus("Usage: :mkdir <name>", true); return; }
            const target = arg.startsWith("/") ? arg : `${currentPath.replace(/\/$/, "")}/${arg}`;
            runFileOp({ op: "mkdir", path: target });
        } else if (verb === "touch" || verb === "new") {
            if (!arg) { showStatus("Usage: :touch <filename>", true); return; }
            const target = arg.startsWith("/") ? arg : `${currentPath.replace(/\/$/, "")}/${arg}`;
            runFileOp({ op: "touch", path: target });
        } else if (verb === "sort" || verb === "sort!") {
            const rev = verb.endsWith("!");
            const s = arg.toLowerCase();
            if (s === "name" || s === "date" || s === "size") {
                sortMode = s;
                sortReversed = rev;
                showStatus(`Sorted by ${s}${rev ? " (desc)" : ""}`);
            } else {
                showStatus("Usage: :sort[!] name|date|size", true);
            }
        } else if (verb === "nvim" || verb === "e") {
            openPathsInNvim(targetPaths());
        } else if (verb === "chmod") {
            const paths = targetPaths();
            if (paths.length === 0) {
                showStatus("No item selected for chmod", true);
                return;
            }
            if (!arg) {
                showStatus("Usage: :chmod <+x|-x|755>", true);
                return;
            }
            runFileOp({ op: "chmod", paths: paths, mode: arg });
        } else if (verb === "open") {
            openEntry(currentEntry, true);
        } else if (verb === "term") {
            openInTerminal(currentPath);
        } else if (verb === "trash") {
            startConfirm("trash");
        } else if (verb === "restore") {
            restoreSelected();
        } else if (verb === "undo") {
            popUndo();
        } else if (verb === "delete") {
            startConfirm("delete");
        } else if (verb === "tabnew") {
            openNewTab(arg || currentPath);
        } else if (verb === "tabclose") {
            closeTab(activeTabIndex);
        } else if (verb === "pin") {
            const targetDir = (currentEntry && currentEntry.isDir) ? currentEntry.path : currentPath;
            pinPlace(targetDir, arg);
        } else if (verb === "unpin") {
            const targetDir = (currentEntry && currentEntry.isDir) ? currentEntry.path : currentPath;
            unpinPlace(targetDir);
        } else if (verb === "marks") {
            showMarksSummary();
        } else if (verb === "delmarks") {
            clearMarks(arg);
        } else if (verb === "extract") {
            if (!currentEntry || currentEntry.isDir) {
                showStatus("Select an archive file to extract", true);
                return;
            }
            runFileOp({ op: "extract", path: currentEntry.path, destDir: currentPath });
        } else if (verb === "zip" || verb === "compress") {
            const srcs = targetPaths();
            if (srcs.length === 0) {
                showStatus("Nothing selected to compress", true);
                return;
            }
            runFileOp({ op: "zip", sources: srcs, destDir: currentPath, name: arg });
        } else if (verb === "wallpaper") {
            applyWallpaperForEntry(currentEntry);
        } else {
            showStatus(`Unknown command: :${verb}`, true);
        }
    }

    function toggleHidden() {
        showHidden = !showHidden;
        Config.options.fileExplorer.showHidden = showHidden;
        showStatus(showHidden ? "Hidden files visible" : "Hidden files hidden");
    }

    function openThemeInspector() {
        GlobalStates.themeInspectorOpen = true;
        dismiss();
    }

    function pinPlace(rawPath, customLabel) {
        const clean = expandUserPath(rawPath).replace(/\/$/, "") || "/";
        if (basePlacesList.some(p => (p.path.replace(/\/$/, "") || "/") === clean)) {
            showStatus("Already in default Places");
            return;
        }
        const pinned = Array.from(Config.options.fileExplorer?.pinnedPlaces ?? []);
        if (pinned.some(p => (String(p.path).replace(/\/$/, "") || "/") === clean)) {
            showStatus("Already pinned");
            return;
        }
        const label = (customLabel && customLabel.trim()) ? customLabel.trim() : (FileUtils.folderNameForPath(clean) || clean);
        pinned.push({ label: label, path: clean });
        Config.options.fileExplorer.pinnedPlaces = pinned;
        showStatus(`Pinned '${label}' to Places`);
    }

    function unpinPlace(rawPath) {
        const clean = String(rawPath || "").replace(/\/$/, "") || "/";
        const pinned = Array.from(Config.options.fileExplorer?.pinnedPlaces ?? []);
        const filtered = pinned.filter(p => (String(p.path).replace(/\/$/, "") || "/") !== clean);
        if (filtered.length === pinned.length) {
            showStatus("Folder is not pinned", true);
            return;
        }
        Config.options.fileExplorer.pinnedPlaces = filtered;
        showStatus(`Unpinned '${FileUtils.folderNameForPath(clean) || clean}'`);
    }

    function togglePinCurrent() {
        const targetDir = ((currentEntry && currentEntry.isDir) ? currentEntry.path : currentPath).replace(/\/$/, "") || "/";
        const pinned = Array.from(Config.options.fileExplorer?.pinnedPlaces ?? []);
        if (pinned.some(p => (String(p.path).replace(/\/$/, "") || "/") === targetDir)) {
            unpinPlace(targetDir);
        } else {
            pinPlace(targetDir, "");
        }
    }

    function setMark(keyChar) {
        if (!/^[a-zA-Z0-9]$/.test(keyChar)) return;
        const list = Array.from(Config.options.fileExplorer?.marks ?? []).filter(m => m && m.key !== keyChar);
        list.push({
            key: keyChar,
            path: currentPath,
            focusPath: currentEntry ? currentEntry.path : ""
        });
        Config.options.fileExplorer.marks = list;
        showStatus(`Mark '${keyChar}' → ${tabLabelForPath(currentPath)}`);
    }

    function jumpMark(keyChar) {
        const list = Config.options.fileExplorer?.marks ?? [];
        const match = list.find(m => m && m.key === keyChar);
        if (!match || !match.path) {
            showStatus(`Mark '${keyChar}' not set`, true);
            return;
        }
        pendingFocusPath = match.focusPath || "";
        const cleanTarget = String(match.path).replace(/\/$/, "") || "/";
        const cleanCur = currentPath.replace(/\/$/, "") || "/";
        if (cleanTarget === cleanCur) {
            rebuildEntries();
        } else {
            navigateTo(match.path);
        }
        showStatus(`Jumped to '${keyChar}' (${tabLabelForPath(match.path)})`);
    }

    function showMarksSummary() {
        const list = Config.options.fileExplorer?.marks ?? [];
        if (list.length === 0) {
            showStatus("No marks set (press m<key> to mark)");
            return;
        }
        const summary = list.map(m => `'${m.key}:${tabLabelForPath(m.path)}`).join("  ");
        showStatus(`Marks: ${summary}`);
    }

    function clearMarks(arg) {
        const k = (arg || "").trim();
        if (!k || k === "!") {
            Config.options.fileExplorer.marks = [];
            showStatus("Cleared all marks");
            return;
        }
        const list = Array.from(Config.options.fileExplorer?.marks ?? []).filter(m => m && m.key !== k);
        Config.options.fileExplorer.marks = list;
        showStatus(`Removed mark '${k}'`);
    }

    function setSort(field) {
        if (sortMode === field) {
            sortReversed = !sortReversed;
        } else {
            sortMode = field;
            sortReversed = false;
        }
        const label = field === "date" ? "modified date" : field;
        showStatus(`Sorted by ${label} (${sortReversed ? "desc" : "asc"})`);
    }

    function adjustSizeScale(delta, reset) {
        const current = Config.options.fileExplorer?.sizeScale ?? 1.0;
        const next = reset ? 1.0 : Math.round(Math.max(0.65, Math.min(1.45, current + delta)) * 100) / 100;
        Config.options.fileExplorer.sizeScale = next;
        Qt.callLater(() => showStatus(`Window size: ${Math.round(next * 100)}% (${Math.round(root.width)}×${Math.round(root.height)})`));
    }

    function adjustPreviewZoom(delta, reset) {
        const cat = root.inspectedItem?.category ?? "";
        const hasImg = Boolean(root.inspectedItem && (cat === "image" || root.inspectedItem?.previewImage));
        if (reset) {
            root.previewTextScale = 1.0;
            root.previewImageZoom = 1.0;
            root.previewImageFit = true;
            showStatus("Preview zoom reset");
            return;
        }
        if (hasImg) {
            const base = root.previewImageFit ? 1.0 : root.previewImageZoom;
            const next = Math.round(Math.max(0.4, Math.min(4.0, base + delta)) * 100) / 100;
            root.previewImageFit = false;
            root.previewImageZoom = next;
            showStatus(`Image zoom: ${Math.round(next * 100)}%`);
        } else {
            const nextTxt = Math.round(Math.max(0.65, Math.min(2.6, root.previewTextScale + delta)) * 100) / 100;
            root.previewTextScale = nextTxt;
            const basePx = root.previewExpanded ? 15 : 13;
            showStatus(`Preview font: ${Math.round(nextTxt * 100)}% (${Math.round(basePx * nextTxt)}px)`);
        }
    }

    function toggleExpandedFitZoom() {
        root.previewImageFit = !root.previewImageFit;
        if (!root.previewImageFit && Math.abs(root.previewImageZoom - 1.0) < 0.01) {
            root.previewImageZoom = 2.0;
        }
        showStatus(root.previewImageFit ? "Image zoom: FIT" : `Image zoom: ${Math.round(root.previewImageZoom * 100)}%`);
    }

    function toggleVisualMode() {
        if (visibleEntries.length === 0) return;
        if (mode === "VISUAL") {
            mode = "NORMAL";
            visualAnchor = -1;
            selectedPaths = [];
        } else {
            mode = "VISUAL";
            visualAnchor = currentIndex;
            selectedPaths = currentEntry ? [currentEntry.path] : [];
        }
    }

    function toggleSingleSelection() {
        if (!currentEntry) return;
        const p = currentEntry.path;
        const idx = selectedPaths.indexOf(p);
        const next = selectedPaths.slice();
        if (idx >= 0) next.splice(idx, 1);
        else next.push(p);
        selectedPaths = next;
        if (currentIndex < visibleEntries.length - 1) setCurrentIndex(currentIndex + 1);
    }

    function stepFileInExpanded(dir) {
        if (visibleEntries.length === 0) return;
        for (let i = currentIndex + dir; i >= 0 && i < visibleEntries.length; i += dir) {
            if (!visibleEntries[i].isDir) {
                setCurrentIndex(i);
                return;
            }
        }
    }

    function openExpandedPreview() {
        if (!currentEntry || currentEntry.isDir) {
            showStatus("Expanded preview is for files & images", false);
            return;
        }
        previewExpanded = true;
    }

    function openFuzzyFinder() {
        fuzzyFinderOpen = true;
        fuzzyFinder.open();
    }

    function handleFuzzyJump(item, openDirectly) {
        fuzzyFinderOpen = false;
        if (!item) {
            root.forceActiveFocus();
            return;
        }
        if (openDirectly && !item.isDir) {
            openEntry({ name: item.name, path: item.path, isDir: false }, false);
            return;
        }
        if (item.isDir) {
            navigateTo(item.path);
            root.forceActiveFocus();
            return;
        }
        const parentDir = FileUtils.parentDirectory(item.path).replace(/\/$/, "") || "/";
        const cleanCur = currentPath.replace(/\/$/, "") || "/";
        if (parentDir === cleanCur) {
            const idx = visibleEntries.findIndex(e => e.path === item.path);
            if (idx >= 0) setCurrentIndex(idx);
        } else {
            pendingFocusPath = item.path;
            navigateTo(parentDir);
        }
        root.forceActiveFocus();
    }

    // Neovim / Yazi Modal Key Engine
    Keys.onPressed: event => {
        const key = event.key;
        const text = event.text || "";
        const ctrl = Boolean(event.modifiers & Qt.ControlModifier);

        if (ctrl) {
            if (key === Qt.Key_Equal || key === Qt.Key_Plus) {
                adjustSizeScale(0.05, false);
                event.accepted = true;
                return;
            }
            if (key === Qt.Key_Minus || key === Qt.Key_Underscore) {
                adjustSizeScale(-0.05, false);
                event.accepted = true;
                return;
            }
            if (key === Qt.Key_0) {
                adjustSizeScale(0, true);
                event.accepted = true;
                return;
            }
        }

        if (addressEditing || fuzzyFinderOpen || mode === "SEARCH" || mode === "COMMAND" || mode === "RENAME") {
            return;
        }

        if (showHelp) {
            if (key === Qt.Key_Escape || text === "?" || text === "q") {
                showHelp = false;
                event.accepted = true;
            }
            return;
        }

        if (previewExpanded) {
            if (key === Qt.Key_Escape || key === Qt.Key_Tab || text === "q" || text === "P") {
                previewExpanded = false;
                pendingKey = "";
                event.accepted = true;
                return;
            }
            if (pendingKey === "g" && text === "g") {
                pendingKey = "";
                pendingKeyTimer.stop();
                expandedPreview.scrollTop();
                event.accepted = true;
                return;
            }
            if (ctrl && key === Qt.Key_D) {
                expandedPreview.scrollStep(12);
                event.accepted = true;
                return;
            }
            if (ctrl && key === Qt.Key_U) {
                expandedPreview.scrollStep(-12);
                event.accepted = true;
                return;
            }
            if (ctrl && key === Qt.Key_C) {
                copySelectionToSystemClipboard();
                event.accepted = true;
                return;
            }
            if (key === Qt.Key_Down || (!ctrl && text === "j")) {
                expandedPreview.scrollStep(3);
            } else if (key === Qt.Key_Up || (!ctrl && text === "k")) {
                expandedPreview.scrollStep(-3);
            } else if (!ctrl && text === "h") {
                expandedPreview.panHorizontal(-1);
            } else if (!ctrl && text === "l") {
                expandedPreview.panHorizontal(1);
            } else if (text === "G") {
                expandedPreview.scrollBottom();
            } else if (text === "g") {
                pendingKey = "g";
                pendingKeyTimer.restart();
            } else if (key === Qt.Key_Right || text === "n") {
                stepFileInExpanded(1);
            } else if (key === Qt.Key_Left || text === "N") {
                stepFileInExpanded(-1);
            } else if (text === "z") {
                root.toggleExpandedFitZoom();
            } else if (!ctrl && (key === Qt.Key_Equal || key === Qt.Key_Plus || text === "+" || text === "=")) {
                root.adjustPreviewZoom(0.15, false);
            } else if (!ctrl && (key === Qt.Key_Minus || key === Qt.Key_Underscore || text === "-")) {
                root.adjustPreviewZoom(-0.15, false);
            } else if (!ctrl && (key === Qt.Key_0 || text === "0")) {
                root.adjustPreviewZoom(0, true);
            } else if (text === "e") {
                openInNvim(currentEntry);
            } else if (text === "o") {
                openEntry(currentEntry, true);
            } else if (text === "W") {
                applyWallpaperForEntry(currentEntry);
            } else if (text === "Y") {
                copyCurrentPath();
            }
            event.accepted = true;
            return;
        }

        if (mode === "CONFIRM") {
            if (key === Qt.Key_Return || key === Qt.Key_Enter || text === "y" || text === "Y") {
                runFileOp({ op: confirmAction, paths: confirmPaths });
                mode = "NORMAL";
                confirmPaths = [];
            } else if (key === Qt.Key_Escape || text === "n" || text === "N" || text === "q") {
                mode = "NORMAL";
                confirmPaths = [];
                showStatus("Cancelled");
            }
            event.accepted = true;
            return;
        }

        if (key === Qt.Key_Escape) {
            if (pendingKey !== "") {
                pendingKey = "";
            } else if (mode === "VISUAL") {
                mode = "NORMAL";
                visualAnchor = -1;
                selectedPaths = [];
            } else if (selectedPaths.length > 0) {
                selectedPaths = [];
            } else if (filterText !== "") {
                filterText = "";
                searchInput.text = "";
            } else {
                dismiss();
            }
            event.accepted = true;
            return;
        }

        if (pendingKey !== "") {
            if (key === Qt.Key_Shift || key === Qt.Key_Control || key === Qt.Key_Alt
                || key === Qt.Key_Meta || key === Qt.Key_Super_L || key === Qt.Key_Super_R
                || key === Qt.Key_AltGr || key === Qt.Key_CapsLock) {
                return;
            }
            const prefix = pendingKey;
            pendingKey = "";
            pendingKeyTimer.stop();

            if (prefix === "g") {
                if (text === "g") setCurrentIndex(0);
                else if (text === "o") goLastVisitedDir();
                else navigateShortcut("g" + text);
                event.accepted = true;
                return;
            }
            if (prefix === "y" && text === "y") {
                yankSelection(false);
                event.accepted = true;
                return;
            }
            if (prefix === "d" && text === "d") {
                yankSelection(true);
                event.accepted = true;
                return;
            }
            if (prefix === "z" && text === "h") {
                toggleHidden();
                event.accepted = true;
                return;
            }
            if (prefix === ",") {
                if (text === "n") setSort("name");
                else if (text === "d" || text === "m") setSort("date");
                else if (text === "s") setSort("size");
                else if (text === "r") {
                    sortReversed = !sortReversed;
                    showStatus(`Sort order: ${sortReversed ? "descending" : "ascending"}`);
                }
                event.accepted = true;
                return;
            }
            if (prefix === "m") {
                setMark(text);
                event.accepted = true;
                return;
            }
            if (prefix === "'" || prefix === "`") {
                jumpMark(text);
                event.accepted = true;
                return;
            }
        }

        if (ctrl) {
            if (key === Qt.Key_C) { copySelectionToSystemClipboard(); event.accepted = true; return; }
            if (key === Qt.Key_D) { setCurrentIndex(currentIndex + 10); event.accepted = true; return; }
            if (key === Qt.Key_U) { setCurrentIndex(currentIndex - 10); event.accepted = true; return; }
            if (key === Qt.Key_H) { goParent(); event.accepted = true; return; }
            if (key === Qt.Key_L) { startAddressEdit(); event.accepted = true; return; }
            if (key === Qt.Key_P) { openFuzzyFinder(); event.accepted = true; return; }
            if (key === Qt.Key_T) { openNewTab(currentPath); event.accepted = true; return; }
            if (key === Qt.Key_W) { closeTab(activeTabIndex); event.accepted = true; return; }
            if (key === Qt.Key_Tab) { cycleTab(1); event.accepted = true; return; }
            if (key === Qt.Key_Backtab) { cycleTab(-1); event.accepted = true; return; }
            if (key >= Qt.Key_1 && key <= Qt.Key_9) {
                const tabIdx = key - Qt.Key_1;
                if (tabIdx < tabs.length) switchToTab(tabIdx);
                event.accepted = true;
                return;
            }
        }

        if (key === Qt.Key_Down || (!ctrl && text === "j")) {
            setCurrentIndex(currentIndex + 1);
            event.accepted = true;
        } else if (key === Qt.Key_Up || (!ctrl && text === "k")) {
            setCurrentIndex(currentIndex - 1);
            event.accepted = true;
        } else if (key === Qt.Key_Left || key === Qt.Key_Backspace || (!ctrl && text === "h")) {
            goParent();
            event.accepted = true;
        } else if (key === Qt.Key_Right || key === Qt.Key_Return || key === Qt.Key_Enter || (!ctrl && text === "l")) {
            openEntry(currentEntry, false);
            event.accepted = true;
        } else if (text === "H") {
            folderModel.navigateBack();
            event.accepted = true;
        } else if (text === "L") {
            folderModel.navigateForward();
            event.accepted = true;
        } else if (text === "G") {
            setCurrentIndex(visibleEntries.length - 1);
            event.accepted = true;
        } else if (text === "g") {
            pendingKey = "g";
            pendingKeyTimer.restart();
            event.accepted = true;
        } else if (text === "v") {
            toggleVisualMode();
            event.accepted = true;
        } else if (key === Qt.Key_Space && mode === "NORMAL") {
            toggleSingleSelection();
            event.accepted = true;
        } else if (text === "y") {
            if (mode === "VISUAL" || selectedPaths.length > 0) {
                yankSelection(false);
            } else {
                pendingKey = "y";
                pendingKeyTimer.restart();
            }
            event.accepted = true;
        } else if (text === "d") {
            if (mode === "VISUAL" || selectedPaths.length > 0) {
                yankSelection(true);
            } else {
                pendingKey = "d";
                pendingKeyTimer.restart();
            }
            event.accepted = true;
        } else if (text === "p" && mode === "NORMAL") {
            pasteClipboard();
            event.accepted = true;
        } else if (text === "R" && mode === "NORMAL") {
            startRename();
            event.accepted = true;
        } else if (text === "D" || text === "x") {
            startConfirm("trash");
            event.accepted = true;
        } else if (text === "X") {
            startConfirm("delete");
            event.accepted = true;
        } else if (text === "u" && mode === "NORMAL") {
            undoLastAction();
            event.accepted = true;
        } else if (text === ".") {
            toggleHidden();
            event.accepted = true;
        } else if (text === "z") {
            pendingKey = "z";
            pendingKeyTimer.restart();
            event.accepted = true;
        } else if (text === ",") {
            pendingKey = ",";
            pendingKeyTimer.restart();
            event.accepted = true;
        } else if (text === "m") {
            pendingKey = "m";
            pendingKeyTimer.restart();
            event.accepted = true;
        } else if (text === "'" || text === "`") {
            pendingKey = text;
            pendingKeyTimer.restart();
            event.accepted = true;
        } else if (text === "B" && mode === "NORMAL") {
            togglePinCurrent();
            event.accepted = true;
        } else if (text === "a" && mode === "NORMAL") {
            if (currentEntry && !currentEntry.isDir && selectedPaths.length === 0 && /\.(zip|tar|gz|tgz|bz2|xz|zst|7z|rar)$/i.test(currentEntry.name)) {
                runFileOp({ op: "extract", path: currentEntry.path, destDir: currentPath });
            } else {
                const srcs = targetPaths();
                if (srcs.length > 0) {
                    const defaultName = srcs.length === 1 ? `${FileUtils.trimFileExt(FileUtils.fileNameForPath(srcs[0]))}.zip` : "archive.zip";
                    startCommand(`zip ${defaultName}`);
                }
            }
            event.accepted = true;
        } else if (text === "/") {
            mode = "SEARCH";
            Qt.callLater(() => searchInput.forceActiveFocus());
            event.accepted = true;
        } else if (text === "f") {
            openFuzzyFinder();
            event.accepted = true;
        } else if (text === ":") {
            startCommand("");
            event.accepted = true;
        } else if (text === "o") {
            openEntry(currentEntry, true);
            event.accepted = true;
        } else if (text === "e") {
            openPathsInNvim(targetPaths());
            event.accepted = true;
        } else if (text === "t") {
            openInTerminal(currentPath);
            event.accepted = true;
        } else if (text === "T") {
            openNewTab(currentEntry && currentEntry.isDir ? currentEntry.path : currentPath);
            event.accepted = true;
        } else if (text === "]") {
            cycleTab(1);
            event.accepted = true;
        } else if (text === "[") {
            cycleTab(-1);
            event.accepted = true;
        } else if (text === "Y") {
            copyCurrentPath();
            event.accepted = true;
        } else if (text === "W" && mode === "NORMAL") {
            applyWallpaperForEntry(currentEntry);
            event.accepted = true;
        } else if (text === "r") {
            rebuildEntries();
            gitDebounce.restart();
            showStatus("Refreshed");
            event.accepted = true;
        } else if (key === Qt.Key_Tab || text === "P") {
            openExpandedPreview();
            event.accepted = true;
        } else if (!ctrl && (key === Qt.Key_Equal || key === Qt.Key_Plus || text === "+" || text === "=")) {
            adjustPreviewZoom(0.15, false);
            event.accepted = true;
        } else if (!ctrl && (key === Qt.Key_Minus || key === Qt.Key_Underscore || text === "-")) {
            adjustPreviewZoom(-0.15, false);
            event.accepted = true;
        } else if (!ctrl && (key === Qt.Key_0 || text === "0")) {
            adjustPreviewZoom(0, true);
            event.accepted = true;
        } else if (text === "?") {
            showHelp = !showHelp;
            event.accepted = true;
        }
    }

    // Native Wayland external drag-and-drop source + offscreen HUD drag ghost snapshot
    Item {
        id: dragProxy
        width: 1
        height: 1
        visible: false
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction
        Drag.hotSpot: Qt.point(28, 32)
        Drag.onDragFinished: dropAction => {
            root.externalDragActive = false;
            root.externalDragPaths = [];
            Qt.callLater(() => root.forceActiveFocus());
        }
    }

    Item {
        id: dragGhostClipHost
        width: 0
        height: 0
        clip: true

        Rectangle {
            id: dragGhostCard
            width: 296
            height: 64
            radius: 10
            color: Appearance.glass.popoverBg
            border.width: 1.5
            border.color: explorerTheme.accentSecondary

            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: 10
                    rightMargin: 10
                }
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 42
                    radius: 8
                    clip: true
                    color: explorerTheme.inputBg
                    border.width: 1
                    border.color: explorerTheme.activeRowBorder

                    Image {
                        anchors.fill: parent
                        visible: root._ghostImageSource !== ""
                        asynchronous: false
                        cache: false
                        sourceSize.width: 96
                        sourceSize.height: 96
                        fillMode: Image.PreserveAspectCrop
                        source: root._ghostImageSource
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: root._ghostImageSource === ""
                        text: root._ghostIcon
                        iconSize: 24
                        fill: root._ghostIsDir ? 1 : 0
                        color: root._ghostIsDir ? explorerTheme.folderIconColor : explorerTheme.accentSecondary
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        Layout.fillWidth: true
                        text: root._ghostCount > 1 ? `DRAG PAYLOAD // ${root._ghostCount} ITEMS` : "DRAG PAYLOAD // FILE"
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: explorerTheme.accentSecondary
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: root._ghostTitle
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: explorerTheme.textPrimary
                        elide: Text.ElideMiddle
                    }
                }
            }
        }
    }

    // Reusable Vapor Plasma Dissolve + Dual Shockwave Wrapper
    VaporTransitionContainer {
        id: vaporFx
        anchors.fill: parent
        openDuration: Math.round((Config.options?.appearance?.animations?.panelOpenDuration ?? 680) * (Config.options?.appearance?.animations?.speedScale ?? 1.0))
        closeDuration: Math.round((Config.options?.appearance?.animations?.panelCloseDuration ?? 560) * (Config.options?.appearance?.animations?.speedScale ?? 1.0))
        enableRipples: (Config.options?.appearance?.animations?.enabled ?? true) && (Config.options?.appearance?.animations?.panelRipplesEnabled ?? true)
        glowCoreColor: explorerTheme.borderCyan
        glowEdgeColor: explorerTheme.borderViolet
        onDismissStarted: root.dismissStarted()
        onClosed: {
            if (root._lastGhostFile) {
                Quickshell.execDetached(["rm", "-f", root._lastGhostFile]);
                root._lastGhostFile = "";
            }
            root.closed();
        }

        // Floating Chamfered Frame (dims cleanly during external drag so targets behind remain visible)
        ChamferedFrame {
            id: explorerFrame
            theme: explorerTheme
            expandedGlass: root.previewExpanded || root.showHelp
            anchors.fill: parent
            opacity: root.externalDragActive ? 0.30 : 1.0
            scale: (0.94 + 0.06 * vaporFx.settleProgress) * (root.externalDragActive ? 0.985 : 1.0)
            Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

        WheelHandler {
            acceptedModifiers: Qt.ControlModifier
            onWheel: event => {
                if (event.angleDelta.y > 0) root.adjustSizeScale(0.05, false);
                else if (event.angleDelta.y < 0) root.adjustSizeScale(-0.05, false);
            }
        }

        ColumnLayout {
            id: mainColumn
            visible: !root.previewExpanded
            anchors {
                fill: parent
                margins: 12
            }
            spacing: 10

            // 1. TOP HEADER BAR
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 50
                radius: 10
                color: explorerTheme.headerBg
                border.width: 1
                border.color: explorerTheme.dividerColor

                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: 10
                        rightMargin: 10
                    }
                    spacing: 7

                    // Back / Forward buttons
                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: 7
                        color: backMouse.containsMouse ? explorerTheme.hoverRowBg : "transparent"
                        opacity: folderModel.currentFolderHistoryIndex > 0 ? 1.0 : 0.35

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "chevron_left"
                            iconSize: 22
                            color: explorerTheme.textPrimary
                        }
                        MouseArea {
                            id: backMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                folderModel.navigateBack();
                                root.forceActiveFocus();
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: 7
                        color: fwdMouse.containsMouse ? explorerTheme.hoverRowBg : "transparent"
                        opacity: folderModel.currentFolderHistoryIndex < folderModel.folderHistory.length - 1 ? 1.0 : 0.35

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "chevron_right"
                            iconSize: 22
                            color: explorerTheme.textPrimary
                        }
                        MouseArea {
                            id: fwdMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                folderModel.navigateForward();
                                root.forceActiveFocus();
                            }
                        }
                    }

                    // Breadcrumb or Direct Path Editor (Ctrl+L)
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Row {
                            visible: !root.addressEditing
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            // Home / Root anchor chip
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: rootCrumbRow.implicitWidth + 10
                                height: 28
                                radius: 6
                                color: rootCrumbMouse.containsMouse ? explorerTheme.hoverRowBg : "transparent"

                                Row {
                                    id: rootCrumbRow
                                    anchors.centerIn: parent
                                    spacing: 5

                                    MaterialSymbol {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.inHomeSubtree ? "home" : "hard_drive"
                                        iconSize: 20
                                        fill: 1
                                        color: explorerTheme.accentPrimary
                                    }
                                    StyledText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.inHomeSubtree ? "~" : "/"
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: 15
                                        font.weight: Font.DemiBold
                                        color: explorerTheme.textPrimary
                                    }
                                }

                                MouseArea {
                                    id: rootCrumbMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.navigateTo(root.inHomeSubtree ? Directories.homePath : "/");
                                        root.forceActiveFocus();
                                    }
                                }
                            }

                            Repeater {
                                model: {
                                    const clean = root.currentPath.replace(/\/$/, "");
                                    const cleanHome = Directories.homePath.replace(/\/$/, "");
                                    let rel = clean;
                                    let base = "";
                                    if (root.inHomeSubtree) {
                                        rel = clean.slice(cleanHome.length);
                                        base = cleanHome;
                                    }
                                    const parts = rel ? rel.split("/").filter(Boolean) : [];
                                    const crumbs = [];
                                    let acc = base;
                                    for (let i = 0; i < parts.length; i++) {
                                        acc += "/" + parts[i];
                                        crumbs.push({ name: parts[i], fullPath: acc });
                                    }
                                    return crumbs.slice(-5);
                                }

                                delegate: Row {
                                    id: crumbItem
                                    required property var modelData
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 4

                                    StyledText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "/"
                                        font.pixelSize: 15
                                        color: explorerTheme.textMuted
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        radius: 6
                                        color: crumbMouse.containsMouse ? explorerTheme.hoverRowBg : "transparent"
                                        width: crumbLabel.implicitWidth + 12
                                        height: 28

                                        StyledText {
                                            id: crumbLabel
                                            anchors.centerIn: parent
                                            text: crumbItem.modelData.name
                                            font.pixelSize: 15
                                            font.weight: crumbItem.modelData.fullPath === root.currentPath.replace(/\/$/, "") ? Font.DemiBold : Font.Normal
                                            color: crumbItem.modelData.fullPath === root.currentPath.replace(/\/$/, "") ? explorerTheme.textPrimary : explorerTheme.textSecondary
                                        }

                                        MouseArea {
                                            id: crumbMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.navigateTo(crumbItem.modelData.fullPath);
                                                root.forceActiveFocus();
                                            }
                                        }
                                    }
                                }
                            }

                            // Click empty breadcrumb space to edit path
                            MouseArea {
                                width: 64
                                height: 26
                                cursorShape: Qt.IBeamCursor
                                onClicked: root.startAddressEdit()
                            }
                        }

                        Rectangle {
                            visible: root.addressEditing
                            anchors {
                                fill: parent
                                topMargin: 5
                                bottomMargin: 5
                            }
                            radius: 7
                            color: explorerTheme.inputBg
                            border.width: 1
                            border.color: explorerTheme.accentSecondary

                            TextInput {
                                id: addressInput
                                anchors {
                                    fill: parent
                                    leftMargin: 10
                                    rightMargin: 10
                                }
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: 14
                                color: explorerTheme.textPrimary
                                selectionColor: explorerTheme.activeRowStart
                                clip: true

                                onTextChanged: {
                                    if (!root.completionApplying) root.clearCompletion();
                                }

                                Keys.onPressed: event => {
                                    if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                                        root.triggerCompletion("address", event.key === Qt.Key_Backtab || Boolean(event.modifiers & Qt.ShiftModifier));
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                        root.clearCompletion();
                                        root.navigateTo(text);
                                        root.addressEditing = false;
                                        root.forceActiveFocus();
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_Escape) {
                                        root.clearCompletion();
                                        root.addressEditing = false;
                                        root.forceActiveFocus();
                                        event.accepted = true;
                                    }
                                }
                            }
                        }
                    }

                    // Git Branch Status Pill
                    Rectangle {
                        visible: root.gitBranch !== ""
                        Layout.preferredHeight: 28
                        Layout.preferredWidth: gitPillRow.implicitWidth + 14
                        radius: 8
                        color: explorerTheme.inputBg
                        border.width: 1
                        border.color: root.gitDirtyCount > 0 ? explorerTheme.cutTint : explorerTheme.yankTint

                        RowLayout {
                            id: gitPillRow
                            anchors.centerIn: parent
                            spacing: 5

                            MaterialSymbol {
                                text: "account_tree"
                                iconSize: 16
                                color: root.gitDirtyCount > 0 ? explorerTheme.cutTint : explorerTheme.yankTint
                            }
                            StyledText {
                                text: root.gitDirtyCount > 0 ? `${root.gitBranch} *${root.gitDirtyCount}` : root.gitBranch
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: explorerTheme.textPrimary
                            }
                        }
                    }

                    // Search Pill (/)
                    Rectangle {
                        Layout.preferredWidth: 276
                        Layout.preferredHeight: 35
                        radius: 17
                        color: explorerTheme.inputBg
                        border.width: 1
                        border.color: root.mode === "SEARCH" ? explorerTheme.accentSecondary : explorerTheme.dividerColor

                        RowLayout {
                            anchors {
                                fill: parent
                                leftMargin: 12
                                rightMargin: 12
                            }
                            spacing: 8

                            MaterialSymbol {
                                text: "search"
                                iconSize: 20
                                color: root.mode === "SEARCH" ? explorerTheme.accentSecondary : explorerTheme.textMuted
                            }

                            TextInput {
                                id: searchInput
                                Layout.fillWidth: true
                                verticalAlignment: TextInput.AlignVCenter
                                font.pixelSize: 14
                                color: explorerTheme.textPrimary
                                selectionColor: explorerTheme.activeRowStart
                                clip: true

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: searchInput.text.length === 0
                                    text: "Search files... (/)"
                                    font.pixelSize: 14
                                    color: explorerTheme.textMuted
                                }

                                onActiveFocusChanged: {
                                    if (activeFocus) root.mode = "SEARCH";
                                    else if (root.mode === "SEARCH") root.mode = "NORMAL";
                                }

                                onTextChanged: {
                                    root.filterText = text;
                                    rebuildTimer.restart();
                                }

                                Keys.onPressed: event => {
                                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                        root.mode = "NORMAL";
                                        root.forceActiveFocus();
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_Escape) {
                                        searchInput.text = "";
                                        root.filterText = "";
                                        root.mode = "NORMAL";
                                        root.forceActiveFocus();
                                        event.accepted = true;
                                    }
                                }
                            }

                            MaterialSymbol {
                                visible: searchInput.text.length > 0
                                text: "close"
                                iconSize: 16
                                color: explorerTheme.textMuted

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        searchInput.text = "";
                                        root.filterText = "";
                                        root.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }

                    // Hidden files toggle button (.)
                    Rectangle {
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                        radius: 8
                        color: root.showHidden || hiddenMouse.containsMouse ? explorerTheme.hoverRowBg : "transparent"
                        border.width: 1
                        border.color: root.showHidden ? explorerTheme.accentPrimary : "transparent"

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: root.showHidden ? "visibility" : "visibility_off"
                            iconSize: 20
                            color: root.showHidden ? explorerTheme.accentPrimary : explorerTheme.textSecondary
                        }
                        CyberToolTip {
                            theme: explorerTheme
                            shown: hiddenMouse.containsMouse
                            text: "Toggle hidden files (.)"
                        }
                        MouseArea {
                            id: hiddenMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.toggleHidden();
                                root.forceActiveFocus();
                            }
                        }
                    }

                    // Global Dark <-> Light Theme toggle pill
                    Rectangle {
                        Layout.preferredHeight: 32
                        Layout.preferredWidth: themePillRow.implicitWidth + 18
                        radius: 8
                        color: themeToggleMouse.containsMouse ? explorerTheme.hoverRowBg : explorerTheme.inputBg
                        border.width: 1
                        border.color: themeToggleMouse.containsMouse
                            ? explorerTheme.accentPrimary
                            : explorerTheme.dividerColor

                        RowLayout {
                            id: themePillRow
                            anchors.centerIn: parent
                            spacing: 6

                            MaterialSymbol {
                                text: "dark_mode"
                                iconSize: 18
                                color: explorerTheme.accentPrimary
                            }
                            StyledText {
                                text: Appearance.m3colors.darkmode ? "DARK" : "LIGHT"
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: explorerTheme.textSecondary
                            }
                        }

                        CyberToolTip {
                            theme: explorerTheme
                            shown: themeToggleMouse.containsMouse
                            text: "Dark appearance is always enabled"
                        }
                        MouseArea {
                            id: themeToggleMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.openThemeInspector();
                                root.forceActiveFocus();
                            }
                        }
                    }

                    // Global Theme Diagnostic Inspector trigger
                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: 8
                        color: inspectorBtnMouse.containsMouse ? explorerTheme.hoverRowBg : "transparent"

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "palette"
                            iconSize: 20
                            color: inspectorBtnMouse.containsMouse ? explorerTheme.accentSecondary : explorerTheme.textSecondary
                        }

                        CyberToolTip {
                            theme: explorerTheme
                            shown: inspectorBtnMouse.containsMouse
                            text: "Global Theme Diagnostic Inspector"
                        }

                        MouseArea {
                            id: inspectorBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openThemeInspector()
                        }
                    }

                    // Help (?) & Close (×)
                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: 7
                        color: helpMouse.containsMouse ? explorerTheme.hoverRowBg : "transparent"

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "help_outline"
                            iconSize: 20
                            color: root.showHelp || helpMouse.containsMouse ? explorerTheme.accentSecondary : explorerTheme.textSecondary
                        }
                        CyberToolTip {
                            theme: explorerTheme
                            shown: helpMouse.containsMouse
                            text: "Neovim Keybindings (?)"
                        }
                        MouseArea {
                            id: helpMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.showHelp = !root.showHelp;
                                root.forceActiveFocus();
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: 7
                        color: closeMouse.containsMouse ? explorerTheme.dangerBg : "transparent"

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "close"
                            iconSize: 21
                            color: closeMouse.containsMouse ? explorerTheme.dangerColor : explorerTheme.textSecondary
                        }
                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.dismiss()
                        }
                    }
                }
            }

            // 1.5 MULTI-TAB STRIP (visible when > 1 tab open)
            Rectangle {
                visible: root.tabs.length > 1
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                radius: 9
                color: explorerTheme.headerBg
                border.width: 1
                border.color: explorerTheme.dividerColor

                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: 8
                        rightMargin: 8
                    }
                    spacing: 6

                    Row {
                        Layout.fillWidth: true
                        spacing: 6
                        clip: true

                        Repeater {
                            model: root.tabs

                            delegate: Rectangle {
                                id: tabPill
                                required property var modelData
                                required property int index
                                readonly property bool isActive: index === root.activeTabIndex
                                height: 26
                                width: tabRow.implicitWidth + 16
                                radius: 7
                                border.width: 1
                                border.color: isActive ? explorerTheme.activeRowBorder : explorerTheme.dividerColor

                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop {
                                        position: 0.0
                                        color: tabPill.isActive
                                            ? explorerTheme.activeRowStart
                                            : (tabMouse.containsMouse ? explorerTheme.hoverRowBg : explorerTheme.inputBg)
                                    }
                                    GradientStop {
                                        position: 1.0
                                        color: tabPill.isActive
                                            ? explorerTheme.activeRowEnd
                                            : (tabMouse.containsMouse ? explorerTheme.hoverRowBg : explorerTheme.inputBg)
                                    }
                                }

                                Row {
                                    id: tabRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    StyledText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: String(tabPill.index + 1)
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: 12
                                        font.weight: Font.Bold
                                        color: tabPill.isActive ? explorerTheme.accentSecondary : explorerTheme.textMuted
                                    }

                                    StyledText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: tabPill.modelData.label
                                        font.pixelSize: 13
                                        font.weight: tabPill.isActive ? Font.DemiBold : Font.Normal
                                        color: tabPill.isActive ? explorerTheme.textPrimary : explorerTheme.textSecondary
                                    }

                                    MaterialSymbol {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "close"
                                        iconSize: 15
                                        color: tabCloseMouse.containsMouse ? explorerTheme.dangerColor : explorerTheme.textMuted

                                        MouseArea {
                                            id: tabCloseMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.closeTab(tabPill.index);
                                                root.forceActiveFocus();
                                            }
                                        }
                                    }
                                }

                                MouseArea {
                                    id: tabMouse
                                    anchors {
                                        top: parent.top
                                        bottom: parent.bottom
                                        left: parent.left
                                        right: parent.right
                                        rightMargin: 22
                                    }
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.switchToTab(tabPill.index);
                                        root.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        radius: 7
                        color: addTabMouse.containsMouse ? explorerTheme.hoverRowBg : "transparent"

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "add"
                            iconSize: 17
                            color: explorerTheme.textSecondary
                        }
                        CyberToolTip {
                            theme: explorerTheme
                            shown: addTabMouse.containsMouse
                            text: "New tab (Ctrl+t)"
                        }
                        MouseArea {
                            id: addTabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.openNewTab(root.currentPath);
                                root.forceActiveFocus();
                            }
                        }
                    }
                }
            }

            // 2. THREE-PANE MAIN BODY
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                // Left Sidebar
                FileSidebarPane {
                    Layout.preferredWidth: 224
                    Layout.fillHeight: true
                    theme: explorerTheme
                    places: root.placesList
                    currentPath: root.currentPath
                    devices: root.devicesList
                    ioLevels: root.ioLevels
                    onNavigateTo: path => {
                        root.navigateTo(path);
                        root.forceActiveFocus();
                    }
                    onUnpinPlace: path => {
                        root.unpinPlace(path);
                        root.forceActiveFocus();
                    }
                }

                // Center File List Pane (framed to match side panes)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 10
                    color: explorerTheme.centerBg
                    border.width: 1
                    border.color: explorerTheme.dividerColor

                    ColumnLayout {
                        anchors {
                            fill: parent
                            margins: 8
                        }
                        spacing: 4

                        // Column Headers (Name / Modified / Size aligned with row columns)
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 48
                            Layout.rightMargin: fileListView.contentHeight > fileListView.height ? 20 : 12
                            Layout.preferredHeight: 28
                            spacing: 10

                            StyledText {
                                Layout.fillWidth: true
                                text: root.sortMode === "name" ? (root.sortReversed ? "Name ↓" : "Name ↑") : "Name"
                                font.pixelSize: 13
                                font.weight: root.sortMode === "name" ? Font.DemiBold : Font.Normal
                                color: root.sortMode === "name" ? explorerTheme.accentSecondary : explorerTheme.textMuted

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.setSort("name");
                                        root.forceActiveFocus();
                                    }
                                }
                            }

                            StyledText {
                                Layout.preferredWidth: 144
                                text: root.sortMode === "date" ? (root.sortReversed ? "Modified ↓" : "Modified ↑") : "Modified"
                                font.pixelSize: 13
                                font.weight: root.sortMode === "date" ? Font.DemiBold : Font.Normal
                                color: root.sortMode === "date" ? explorerTheme.accentSecondary : explorerTheme.textMuted

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.setSort("date");
                                        root.forceActiveFocus();
                                    }
                                }
                            }

                            StyledText {
                                Layout.preferredWidth: 82
                                horizontalAlignment: Text.AlignRight
                                text: root.sortMode === "size" ? (root.sortReversed ? "Size ↓" : "Size ↑") : "Size"
                                font.pixelSize: 13
                                font.weight: root.sortMode === "size" ? Font.DemiBold : Font.Normal
                                color: root.sortMode === "size" ? explorerTheme.accentSecondary : explorerTheme.textMuted

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.setSort("size");
                                        root.forceActiveFocus();
                                    }
                                }
                            }
                        }

                        // Directory List
                        ListView {
                            id: fileListView
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 2
                            boundsBehavior: Flickable.StopAtBounds
                            model: root.visibleEntries

                            ScrollBar.vertical: ScrollBar {
                                policy: ScrollBar.AsNeeded
                            }

                            delegate: Item {
                                id: rowWrap
                                required property var modelData
                                required property int index

                                readonly property bool isCursor: index === root.currentIndex
                                readonly property bool isSelected: root.isEntrySelected(modelData.path)
                                readonly property bool isCut: root.isEntryCut(modelData.path)
                                readonly property bool isYanked: root.isEntryYanked(modelData.path)
                                readonly property bool isDraggingRow: root.externalDragActive && root.externalDragPaths.indexOf(modelData.path) >= 0

                                width: ListView.view.width
                                height: (modelData.dividerBefore ? 50 : 42)

                                Rectangle {
                                    visible: rowWrap.modelData.dividerBefore
                                    anchors {
                                        top: parent.top
                                        left: parent.left
                                        right: parent.right
                                        topMargin: 3
                                        leftMargin: 10
                                        rightMargin: fileListView.contentHeight > fileListView.height ? 14 : 10
                                    }
                                    height: 1
                                    color: explorerTheme.dividerColor
                                }

                                Rectangle {
                                    id: rowCard
                                    readonly property bool showHover: rowMouse.containsMouse && !root.keyboardNavigating
                                    anchors {
                                        left: parent.left
                                        right: parent.right
                                        bottom: parent.bottom
                                        leftMargin: rowWrap.isDraggingRow ? 8 : 2
                                        rightMargin: (fileListView.contentHeight > fileListView.height ? 10 : 2) + (rowWrap.isDraggingRow ? 6 : 0)
                                    }
                                    height: 42
                                    radius: 8
                                    scale: rowWrap.isDraggingRow ? 1.015 : 1.0
                                    opacity: rowWrap.isDraggingRow ? 0.95 : (rowWrap.isCut ? 0.52 : 1.0)
                                    border.width: rowWrap.isDraggingRow ? 1.5 : ((rowWrap.isCursor || rowWrap.isSelected) ? 1 : 0)
                                    border.color: rowWrap.isDraggingRow
                                        ? explorerTheme.accentSecondary
                                        : (rowWrap.isCursor
                                            ? explorerTheme.activeRowBorder
                                            : (rowWrap.isSelected ? explorerTheme.visualRowBorder : "transparent"))
                                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                                    Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                    Behavior on anchors.leftMargin { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop {
                                            position: 0.0
                                            color: rowWrap.isCursor
                                                ? explorerTheme.activeRowStart
                                                : (rowWrap.isSelected
                                                    ? explorerTheme.visualRowBg
                                                    : (rowCard.showHover ? explorerTheme.hoverRowBg : "transparent"))
                                        }
                                        GradientStop {
                                            position: 1.0
                                            color: rowWrap.isCursor
                                                ? explorerTheme.activeRowEnd
                                                : (rowWrap.isSelected
                                                    ? explorerTheme.visualRowBg
                                                    : (rowCard.showHover ? explorerTheme.hoverRowBg : "transparent"))
                                        }
                                    }

                                    RowLayout {
                                        anchors {
                                            fill: parent
                                            leftMargin: 10
                                            rightMargin: 10
                                        }
                                        spacing: 10

                                        Rectangle {
                                            visible: rowWrap.isSelected || rowWrap.isCut || rowWrap.isYanked
                                            Layout.preferredWidth: 4
                                            Layout.preferredHeight: 18
                                            radius: 2
                                            color: rowWrap.isCut
                                                ? explorerTheme.cutTint
                                                : (rowWrap.isYanked ? explorerTheme.yankTint : explorerTheme.accentSecondary)
                                        }

                                        MaterialSymbol {
                                            Layout.preferredWidth: 26
                                            horizontalAlignment: Text.AlignHCenter
                                            text: rowWrap.modelData.icon
                                            iconSize: 24
                                            fill: rowWrap.modelData.isDir ? 1 : 0
                                            color: rowWrap.modelData.isDir
                                                ? (rowWrap.isCursor ? explorerTheme.textPrimary : explorerTheme.folderIconColor)
                                                : (rowWrap.isCursor ? explorerTheme.accentSecondary : explorerTheme.fileIconColor)
                                        }

                                        StyledText {
                                            Layout.fillWidth: true
                                            text: rowWrap.modelData.name
                                            font.pixelSize: 15
                                            font.weight: rowWrap.isCursor ? Font.DemiBold : Font.Normal
                                            color: explorerTheme.textPrimary
                                            elide: Text.ElideMiddle
                                        }

                                        // Git status indicator badge
                                        Rectangle {
                                            id: gitBadge
                                            readonly property string gitCode: root.gitStatuses[rowWrap.modelData.name] ?? ""
                                            visible: gitCode !== ""
                                            Layout.preferredWidth: 22
                                            Layout.preferredHeight: 22
                                            radius: 5
                                            color: explorerTheme.inputBg
                                            border.width: 1
                                            border.color: {
                                                if (gitCode === "M" || gitCode === "R") return explorerTheme.cutTint;
                                                if (gitCode === "A") return explorerTheme.yankTint;
                                                if (gitCode === "?") return explorerTheme.accentSecondary;
                                                return explorerTheme.dangerColor;
                                            }

                                            StyledText {
                                                anchors.centerIn: parent
                                                text: gitBadge.gitCode
                                                font.family: Appearance.font.family.monospace
                                                font.pixelSize: 12
                                                font.weight: Font.Bold
                                                color: gitBadge.border.color
                                            }
                                        }

                                        StyledText {
                                            Layout.preferredWidth: 144
                                            text: rowWrap.modelData.modifiedText
                                            font.pixelSize: 14
                                            color: rowWrap.isCursor ? explorerTheme.textPrimary : explorerTheme.textSecondary
                                            elide: Text.ElideRight
                                        }

                                        StyledText {
                                            Layout.preferredWidth: 82
                                            horizontalAlignment: Text.AlignRight
                                            text: rowWrap.modelData.sizeText
                                            font.family: Appearance.font.family.monospace
                                            font.pixelSize: 14
                                            color: rowWrap.isCursor ? explorerTheme.textPrimary : explorerTheme.textSecondary
                                        }
                                    }

                                    MouseArea {
                                        id: rowMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton
                                        preventStealing: true
                                        cursorShape: root.externalDragActive
                                            ? Qt.DragCopyCursor
                                            : (root.keyboardNavigating ? Qt.ArrowCursor : Qt.PointingHandCursor)
                                        property real pressX: 0
                                        property real pressY: 0
                                        property bool dragTriggered: false
                                        onPressed: mouse => {
                                            if (mouse.button !== Qt.LeftButton) return;
                                            pressX = mouse.x;
                                            pressY = mouse.y;
                                            dragTriggered = false;
                                            const dragPaths = root.resolveDragPaths(rowWrap.modelData, rowWrap.isSelected);
                                            root.prepareDragGhost(dragPaths, rowWrap.modelData);
                                        }
                                        onPositionChanged: mouse => {
                                            const pt = rowMouse.mapToItem(root, mouse.x, mouse.y);
                                            if (Math.abs(pt.x - root.lastMouseRootX) > 1.5 || Math.abs(pt.y - root.lastMouseRootY) > 1.5) {
                                                root.lastMouseRootX = pt.x;
                                                root.lastMouseRootY = pt.y;
                                                root.keyboardNavigating = false;
                                            }
                                            if ((mouse.buttons & Qt.LeftButton) && !dragTriggered) {
                                                if (Math.hypot(mouse.x - pressX, mouse.y - pressY) >= 8) {
                                                    dragTriggered = true;
                                                    const dragPaths = root.resolveDragPaths(rowWrap.modelData, rowWrap.isSelected);
                                                    root.beginExternalDrag(dragPaths, rowWrap.modelData);
                                                }
                                            }
                                        }
                                        onReleased: dragTriggered = false
                                        onCanceled: dragTriggered = false
                                        onClicked: {
                                            if (dragTriggered) return;
                                            root.keyboardNavigating = false;
                                            root.setCurrentIndex(rowWrap.index, true);
                                            root.forceActiveFocus();
                                        }
                                        onDoubleClicked: {
                                            dragTriggered = false;
                                            root.keyboardNavigating = false;
                                            root.setCurrentIndex(rowWrap.index, true);
                                            root.openEntry(rowWrap.modelData, false);
                                        }
                                    }
                                }
                            }
                        }

                        // Empty directory / zero search match placeholder
                        ColumnLayout {
                            visible: root.visibleEntries.length === 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 8

                            Item { Layout.fillHeight: true }
                            MaterialSymbol {
                                Layout.alignment: Qt.AlignHCenter
                                text: root.filterText ? "search_off" : (root.currentPath.replace(/\/$/, "") === root.trashPath ? "delete_outline" : "folder_off")
                                iconSize: 44
                                color: explorerTheme.textMuted
                            }
                            StyledText {
                                Layout.alignment: Qt.AlignHCenter
                                text: root.filterText
                                    ? `No matches for "${root.filterText}"`
                                    : (root.currentPath.replace(/\/$/, "") === root.trashPath ? "Trash is empty" : "Empty directory")
                                font.pixelSize: 14
                                color: explorerTheme.textMuted
                            }
                            Item { Layout.fillHeight: true }
                        }
                    }
                }

                // Right Preview & Inspector Pane (30% of widget width)
                FilePreviewPane {
                    Layout.preferredWidth: Math.round(root.width * 0.30)
                    Layout.fillHeight: true
                    theme: explorerTheme
                    inspected: root.inspectedItem
                    inspectLoading: root.inspectLoading
                    textZoom: root.previewTextScale
                    imageZoom: root.previewImageZoom
                    imageFit: root.previewImageFit
                    onOpenPrimary: root.openEntry(root.currentEntry, false)
                    onCopyItem: root.copySelectionToSystemClipboard()
                    onCopyPath: root.copyCurrentPath()
                    onPrepareDrag: paths => root.prepareDragGhost(paths, root.currentEntry)
                    onDragItem: paths => root.beginExternalDrag(paths, root.currentEntry)
                    onOpenExternal: root.openEntry(root.currentEntry, true)
                    onSetWallpaper: root.applyWallpaperForEntry(root.currentEntry)
                    onTrashCurrent: root.startConfirm("trash")
                    onExpandRequested: {
                        root.openExpandedPreview();
                        root.forceActiveFocus();
                    }
                }
            }

            // 2.5 TAB COMPLETION CANDIDATE STRIP
            Rectangle {
                visible: root.completionCandidates.length > 0 && (root.mode === "COMMAND" || root.addressEditing)
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                radius: 8
                color: explorerTheme.headerBg
                border.width: 1
                border.color: explorerTheme.dividerColor

                Row {
                    anchors {
                        verticalCenter: parent.verticalCenter
                        left: parent.left
                        right: parent.right
                        leftMargin: 10
                        rightMargin: 10
                    }
                    spacing: 6
                    clip: true

                    Repeater {
                        model: root.completionCandidates.slice(0, 10)

                        delegate: Rectangle {
                            id: compChip
                            required property var modelData
                            required property int index
                            readonly property bool isSelected: index === root.completionIndex
                            height: 22
                            width: compText.implicitWidth + 14
                            radius: 5
                            color: isSelected ? explorerTheme.activeRowStart : explorerTheme.inputBg
                            border.width: 1
                            border.color: isSelected ? explorerTheme.accentSecondary : explorerTheme.dividerColor

                            StyledText {
                                id: compText
                                anchors.centerIn: parent
                                text: compChip.modelData.display
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: 11
                                color: compChip.isSelected ? explorerTheme.textPrimary : explorerTheme.textSecondary
                            }
                        }
                    }
                }
            }

            // 3. MODAL COMMAND / RENAME / CONFIRM / STATUS STRIP
            Rectangle {
                visible: root.mode === "COMMAND" || root.mode === "RENAME" || root.mode === "CONFIRM" || root.statusMessage !== ""
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: 8
                color: root.mode === "CONFIRM" ? explorerTheme.dangerBg : explorerTheme.inputBg
                border.width: 1
                border.color: {
                    if (root.mode === "CONFIRM") return explorerTheme.dangerColor;
                    if (root.mode === "COMMAND" || root.mode === "RENAME") return explorerTheme.accentSecondary;
                    return root.statusIsError ? explorerTheme.dangerColor : explorerTheme.dividerColor;
                }

                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: 12
                        rightMargin: 12
                    }
                    spacing: 8

                    StyledText {
                        visible: root.mode === "COMMAND" || root.mode === "RENAME"
                        text: root.mode === "COMMAND" ? ":" : "RENAME:"
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: explorerTheme.accentSecondary
                    }

                    TextInput {
                        id: modalInput
                        visible: root.mode === "COMMAND" || root.mode === "RENAME"
                        Layout.fillWidth: true
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 13
                        color: explorerTheme.textPrimary
                        selectionColor: explorerTheme.activeRowStart
                        clip: true

                        onTextChanged: {
                            if (!root.completionApplying && root.mode === "COMMAND") root.clearCompletion();
                        }

                        Keys.onPressed: event => {
                            if ((event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) && root.mode === "COMMAND") {
                                root.triggerCompletion("command", event.key === Qt.Key_Backtab || Boolean(event.modifiers & Qt.ShiftModifier));
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                root.clearCompletion();
                                if (root.mode === "COMMAND") {
                                    const cmd = text;
                                    root.mode = "NORMAL";
                                    root.forceActiveFocus();
                                    root.executeCommand(cmd);
                                } else if (root.mode === "RENAME" && root.currentEntry) {
                                    const nextName = text;
                                    const srcPath = root.currentEntry.path;
                                    root.mode = "NORMAL";
                                    root.forceActiveFocus();
                                    root.runFileOp({ op: "rename", path: srcPath, newName: nextName });
                                }
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Escape) {
                                root.clearCompletion();
                                root.mode = "NORMAL";
                                root.forceActiveFocus();
                                event.accepted = true;
                            }
                        }
                    }

                    StyledText {
                        visible: root.mode === "CONFIRM"
                        Layout.fillWidth: true
                        text: root.confirmPrompt
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: explorerTheme.textPrimary
                    }

                    StyledText {
                        visible: root.mode !== "COMMAND" && root.mode !== "RENAME" && root.mode !== "CONFIRM" && root.statusMessage !== ""
                        Layout.fillWidth: true
                        text: root.statusMessage
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 12
                        color: root.statusIsError ? explorerTheme.dangerColor : explorerTheme.accentSecondary
                    }
                }
            }

            // 4. BOTTOM NEOVIM STATUS & KEYCAP FOOTER
            RowLayout {
                Layout.fillWidth: true
                Layout.rightMargin: 74 // clean gap before bottom-right //// cyber slashes
                Layout.preferredHeight: 36
                spacing: 10

                // Mode Badge
                Rectangle {
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: modeBadgeText.implicitWidth + 18
                    radius: 6
                    color: {
                        if (root.mode === "VISUAL") return explorerTheme.badgeVisual;
                        if (root.mode === "COMMAND" || root.mode === "RENAME") return explorerTheme.badgeCommand;
                        if (root.mode === "SEARCH") return explorerTheme.badgeSearch;
                        if (root.mode === "CONFIRM") return explorerTheme.dangerColor;
                        return explorerTheme.badgeNormal;
                    }

                    StyledText {
                        id: modeBadgeText
                        anchors.centerIn: parent
                        text: root.pendingKey ? `${root.mode} (${root.pendingKey}…)` : root.mode
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        color: root.mode === "CONFIRM" ? Appearance.semantic.destructiveFg : Appearance.semantic.accentForeground
                    }
                }

                // Index Counter
                StyledText {
                    text: root.visibleEntries.length > 0 ? `${root.currentIndex + 1} / ${root.visibleEntries.length}` : "0 / 0"
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: 14
                    color: explorerTheme.textSecondary
                }

                // Clipboard / Selection counter pill
                Rectangle {
                    visible: root.clipboardPaths.length > 0 || root.selectedPaths.length > 0
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: regText.implicitWidth + 14
                    radius: 6
                    color: explorerTheme.inputBg
                    border.width: 1
                    border.color: root.clipboardOp === "cut" ? explorerTheme.cutTint : explorerTheme.yankTint

                    StyledText {
                        id: regText
                        anchors.centerIn: parent
                        text: root.selectedPaths.length > 0
                            ? `${root.selectedPaths.length} marked`
                            : `${root.clipboardPaths.length} ${root.clipboardOp === "cut" ? "cut" : "yanked"}`
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 13
                        color: root.clipboardOp === "cut" ? explorerTheme.cutTint : explorerTheme.yankTint
                    }
                }

                Item { Layout.fillWidth: true }

                // Streamlined Neovim Keycap Hint Pills (never clipped)
                Row {
                    spacing: 10

                    Repeater {
                        model: [
                            { key: "Enter", label: "Open" },
                            { key: "h/l", label: "Nav" },
                            { key: "j/k", label: "Move" },
                            { key: "v", label: "Select" },
                            { key: "Ctrl+c", label: "Copy" },
                            { key: "yy/dd", label: "Yank/Cut" },
                            { key: "p", label: "Paste" },
                            { key: "R", label: "Rename" },
                            { key: ":", label: "Cmd" },
                            { key: "Esc", label: "Close" }
                        ]

                        delegate: Row {
                            id: keyPillItem
                            required property var modelData
                            spacing: 5
                            anchors.verticalCenter: parent.verticalCenter

                            Rectangle {
                                height: 26
                                width: keyCapLabel.implicitWidth + 12
                                radius: 5
                                color: explorerTheme.keycapBg
                                border.width: 1
                                border.color: explorerTheme.keycapBorder
                                anchors.verticalCenter: parent.verticalCenter

                                StyledText {
                                    id: keyCapLabel
                                    anchors.centerIn: parent
                                    text: keyPillItem.modelData.key
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 13
                                    color: explorerTheme.textPrimary
                                }
                            }

                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: keyPillItem.modelData.label
                                font.pixelSize: 13
                                color: explorerTheme.textSecondary
                            }
                        }
                    }
                }
            }
        }

        // Blurred backdrop of main workspace when Keybindings Helper is active
        ShaderEffectSource {
            id: mainBackdropSource
            anchors.fill: mainColumn
            sourceItem: mainColumn
            hideSource: root.showHelp && !root.previewExpanded
            live: root.showHelp && !root.previewExpanded
            visible: false
        }

        MultiEffect {
            anchors.fill: mainColumn
            source: mainBackdropSource
            visible: root.showHelp && !root.previewExpanded
            z: 18
            blurEnabled: true
            blur: 1.0
            blurMax: 38
            saturation: -0.10
            opacity: 0.52
        }

        // Expanded QuickLook Preview Overlay (Tab / P)
        FileExpandedPreview {
            id: expandedPreview
            visible: root.previewExpanded
            anchors {
                fill: parent
                margins: 14
            }
            z: 20
            theme: explorerTheme
            inspected: root.inspectedItem
            currentIndex: root.currentIndex
            totalCount: root.visibleEntries.length
            textZoom: root.previewTextScale
            imageZoom: root.previewImageZoom
            imageFit: root.previewImageFit
            onCollapse: {
                root.previewExpanded = false;
                root.forceActiveFocus();
            }
            onPrevItem: {
                root.stepFileInExpanded(-1);
                root.forceActiveFocus();
            }
            onNextItem: {
                root.stepFileInExpanded(1);
                root.forceActiveFocus();
            }
            onOpenInNvim: root.openInNvim(root.currentEntry)
            onOpenExternal: root.openEntry(root.currentEntry, true)
            onCopyItem: root.copySelectionToSystemClipboard()
            onCopyPath: root.copyCurrentPath()
            onZoomInRequested: root.adjustPreviewZoom(0.15, false)
            onZoomOutRequested: root.adjustPreviewZoom(-0.15, false)
            onZoomResetRequested: root.adjustPreviewZoom(0, true)
            onToggleFitRequested: root.toggleExpandedFitZoom()
        }

        // Recursive Fuzzy Finder Modal (Ctrl+p / f)
        FileFuzzyFinder {
            id: fuzzyFinder
            visible: root.fuzzyFinderOpen
            anchors.fill: parent
            z: 25
            theme: explorerTheme
            helperScript: root.helperScript
            rootDir: root.currentPath
            includeHidden: root.showHidden
            onJumpToEntry: (item, openDirectly) => root.handleFuzzyJump(item, openDirectly)
            onCancelled: {
                root.fuzzyFinderOpen = false;
                root.forceActiveFocus();
            }
        }

        // Keybinding Cheatsheet Overlay (?)
        FileKeybindingsOverlay {
            visible: root.showHelp
            anchors {
                fill: parent
                margins: 6
            }
            z: 30
            theme: explorerTheme
            onClosed: {
                root.showHelp = false;
                root.forceActiveFocus();
            }
        }
    }
    }
}
