pragma Singleton
pragma ComponentBehavior: Bound

import "../core"
import "../components"
import "../core/models"
import "../core/functions"
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io

/**
 * Authoritative wallpaper catalog, strict non-mutating live preview controller
 * (static + two-slot mpvpaper video preview/promotion), and atomic commit service.
 */
Singleton {
    id: root

    property string thumbgenScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/thumbgen-venv.sh`
    property string generateThumbnailsMagickScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/generate-thumbnails-magick.sh`
    readonly property string catalogScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/wallpaper/wallpaper_catalog.py`

    property alias directory: folderModel.folder
    readonly property string effectiveDirectory: FileUtils.trimFileProtocol(folderModel.folder.toString())
    property url defaultFolder: Qt.resolvedUrl(`${Directories.pictures}/Wallpapers`)
    property alias folderModel: folderModel
    property string searchQuery: ""
    readonly property list<string> extensions: [
        "jpg", "jpeg", "png", "webp", "avif", "bmp", "svg", "mp4", "webm", "mkv", "avi", "mov"
    ]
    property list<string> wallpapers: []
    readonly property bool thumbnailGenerationRunning: thumbgenProc.running
    property real thumbnailGenerationProgress: 0

    // Catalog & incremental dual-size thumbnail state
    property var catalogItems: []
    property bool catalogLoading: false
    property string catalogError: ""
    property bool _pendingScan: false
    property var _thumbCacheById: ({})
    property var _inFlightThumbIds: ({})
    property var _thumbQueue: []

    // Online Random tab state (strictly isolated web-fetched retro anime images)
    property var randomOnlineItems: []
    property bool randomFetching: false
    property string randomFetchError: ""
    property int _randomFetchSeq: 0

    // Committed desktop state (mirrored read-only from Config; preview never modifies this)
    readonly property string committedWallpaperPath: (Config.options?.background?.wallpaperPath || "").trim()

    // Strict isolated preview state
    property bool previewActive: false
    property string previewWallpaperPath: ""
    property string previewThumbnailPath: ""
    property bool previewIsVideo: false
    property bool previewVideoPlaying: false
    property string previewError: ""

    // Two-slot foreground-tracked mpvpaper lifecycle (-1 = none)
    property int activeVideoSlot: -1
    property int previewVideoSlot: -1
    readonly property bool activeVideoPlaying: activeVideoSlot >= 0 && Boolean(_slotProc(activeVideoSlot)?.running)
    property string activeVideoPath: ""
    property string previewVideoPath: ""
    property string _pendingPreviewVideoPath: ""
    property int _pendingHealthSlot: -1
    property bool _stoppingSlots: false

    // Atomic commit state
    property bool applying: false
    property string applyError: ""
    property bool _pendingCommitVideo: false
    property string _pendingCommitPath: ""

    signal changed()
    signal applied(string path)
    signal catalogUpdated()
    signal randomOnlineUpdated()
    signal thumbnailUpdated(string itemId, string thumb320, string thumb960)
    signal thumbnailGenerated(directory: string)
    signal thumbnailGeneratedFile(filePath: string)

    function load() {}

    function isVideoPath(path) {
        return /\.(mp4|webm|mkv|avi|mov)$/i.test(String(path || "").trim());
    }

    function openFallbackPicker(darkMode = true) {
        GlobalStates.wallpaperSelectorOpen = !GlobalStates.wallpaperSelectorOpen;
    }

    function _slotProc(slotIdx) {
        return slotIdx === 0 ? videoSlot0 : (slotIdx === 1 ? videoSlot1 : null);
    }

    function _freeSlot() {
        return root.activeVideoSlot === 0 ? 1 : 0;
    }

    function _stopSlot(slotIdx) {
        const proc = _slotProc(slotIdx);
        if (!proc) return;
        proc.expectedStop = true;
        proc.videoPath = "";
        proc.running = false;
    }

    function _startSlot(slotIdx, videoPath) {
        const proc = _slotProc(slotIdx);
        if (!proc || !videoPath) return;
        proc.expectedStop = true;
        proc.running = false;
        proc.expectedStop = false;
        proc.videoPath = videoPath;
        proc.command = ["mpvpaper", "-p", "-l", "background", "-o", "no-audio loop-file=inf", "*", videoPath];
        proc.running = true;
    }

    function refreshCatalog(forceClean) {
        if (scanProc.running) {
            _pendingScan = true;
            return;
        }
        catalogLoading = true;
        catalogError = "";
        const args = ["python3", "-B", catalogScriptPath, "scan"];
        const cdirs = Config.options?.wallpaperSelector?.customDirs ?? [];
        for (let i = 0; i < cdirs.length; i++) {
            const d = String(cdirs[i] || "").trim();
            if (d) args.push("--custom-dir", d);
        }
        scanProc.command = args;
        scanProc.running = true;
    }

    function requestThumbnails(itemsList) {
        if (!Array.isArray(itemsList) || itemsList.length === 0) return;
        const nextBatch = [];
        for (let i = 0; i < itemsList.length; i++) {
            const it = itemsList[i];
            if (!it || !it.id || !it.path || !it.thumbKey) continue;
            const cached = _thumbCacheById[it.id];
            if (cached && cached.thumb320 && cached.thumb960) continue;
            if (it.thumb320 && it.thumb960) {
                _thumbCacheById[it.id] = { thumb320: it.thumb320, thumb960: it.thumb960 };
                continue;
            }
            if (_inFlightThumbIds[it.id]) continue;
            _inFlightThumbIds[it.id] = true;
            nextBatch.push({
                id: it.id,
                thumbKey: it.thumbKey,
                path: it.path,
                isVideo: Boolean(it.isVideo)
            });
        }
        if (nextBatch.length === 0) return;
        _thumbQueue = _thumbQueue.concat(nextBatch);
        _drainThumbQueue();
    }

    function _drainThumbQueue() {
        if (thumbWorkerProc.running || _thumbQueue.length === 0) return;
        const batch = _thumbQueue.splice(0, 12);
        thumbWorkerProc.pendingPayload = JSON.stringify(batch);
        thumbWorkerProc.stdinEnabled = true;
        thumbWorkerProc.running = true;
    }

    function thumb320For(item) {
        if (!item) return "";
        return _thumbCacheById[item.id]?.thumb320 || item.thumb320 || "";
    }

    function thumb960For(item) {
        if (!item) return "";
        return _thumbCacheById[item.id]?.thumb960 || item.thumb960 || "";
    }

    function preview(item) {
        if (!item || !item.path) return;
        previewError = "";
        const target = String(item.path).trim();
        const isVid = Boolean(item.isVideo || isVideoPath(target));
        const thumb = isVid ? (thumb960For(item) || thumb320For(item)) : "";

        previewActive = true;
        previewWallpaperPath = target;
        previewThumbnailPath = thumb;
        previewIsVideo = isVid;
        videoPreviewDebounce.stop();
        videoHealthTimer.stop();

        // If the selected video is already the active running video wallpaper, reuse active slot
        if (isVid && target === activeVideoPath && activeVideoSlot >= 0 && _slotProc(activeVideoSlot)?.running) {
            if (previewVideoSlot >= 0 && previewVideoSlot !== activeVideoSlot) {
                _stopSlot(previewVideoSlot);
                previewVideoSlot = -1;
            }
            previewVideoPath = target;
            previewVideoPlaying = true;
            return;
        }

        if (isVid) {
            previewVideoPlaying = false;
            if (previewVideoSlot >= 0 && previewVideoSlot !== activeVideoSlot && previewVideoPath !== target) {
                _stopSlot(previewVideoSlot);
                previewVideoSlot = -1;
                previewVideoPath = "";
            }
            _pendingPreviewVideoPath = target;
            videoPreviewDebounce.restart();
        } else {
            _pendingPreviewVideoPath = "";
            previewVideoPlaying = false;
            if (previewVideoSlot >= 0 && previewVideoSlot !== activeVideoSlot) {
                _stopSlot(previewVideoSlot);
                previewVideoSlot = -1;
                previewVideoPath = "";
            }
        }
    }

    function revertPreview() {
        videoPreviewDebounce.stop();
        videoHealthTimer.stop();
        _pendingPreviewVideoPath = "";
        _pendingHealthSlot = -1;
        if (previewVideoSlot >= 0 && previewVideoSlot !== activeVideoSlot) {
            _stopSlot(previewVideoSlot);
        }
        previewVideoSlot = -1;
        previewVideoPath = "";
        previewVideoPlaying = false;
        previewActive = false;
        previewWallpaperPath = "";
        previewThumbnailPath = "";
        previewIsVideo = false;
        previewError = "";
    }

    function apply(itemOrPath, darkMode = true) {
        const isObj = (itemOrPath && typeof itemOrPath === "object");
        const targetPath = String(isObj ? itemOrPath.path : (itemOrPath || "")).trim();
        if (!targetPath || applying) return;

        applying = true;
        applyError = "";
        _pendingCommitPath = targetPath;
        _pendingCommitVideo = isObj ? Boolean(itemOrPath.isVideo || isVideoPath(targetPath)) : isVideoPath(targetPath);

        commitProc.targetPath = targetPath;
        commitProc.errorOut = "";
        commitProc.command = [Directories.wallpaperSetScriptPath, targetPath];
        commitProc.running = false;
        commitProc.running = true;
    }

    function shuffle() {
        Quickshell.execDetached([Directories.wallpaperShuffleScriptPath]);
    }

    function fetchOnlineRandom(append = false) {
        root._randomFetchSeq += 1;
        const mySeq = root._randomFetchSeq;
        if (randomFetchProc.running) {
            randomFetchProc.running = false;
        }
        if (!append) {
            root.randomOnlineItems = [];
        }
        root.randomFetchError = "";
        root.randomFetching = true;
        randomFetchProc.seq = mySeq;
        randomFetchProc.receivedCount = 0;
        randomFetchProc.lastError = "";
        randomFetchProc.command = [
            "python3", "-B",
            Directories.wallpaperFetchScriptPath,
            "--batch-dir", `${Directories.homePath}/.cache/wallpaper_picker_random`,
            "--count", "6"
        ];
        randomFetchProc.running = true;
    }

    function select(filePath, darkMode = true) {
        selectProc.select(filePath, true);
    }

    function randomFromCurrentFolder(darkMode = true) {
        const candidates = [];
        for (let i = 0; i < folderModel.count; i++) {
            if (folderModel.get(i, "fileIsDir")) continue;
            const path = folderModel.get(i, "filePath") || FileUtils.trimFileProtocol(folderModel.get(i, "fileURL"));
            if (path) candidates.push(path);
        }
        if (candidates.length === 0) return;
        const randomIndex = Math.floor(Math.random() * candidates.length);
        root.select(candidates[randomIndex], true);
    }

    function ensureActiveVideoRunning() {
        if (!Config.ready) return;
        const committed = root.committedWallpaperPath;
        if (!isVideoPath(committed)) {
            if (activeVideoSlot >= 0 && !previewActive) {
                _stopSlot(activeVideoSlot);
                activeVideoSlot = -1;
                activeVideoPath = "";
            }
            return;
        }
        if (activeVideoSlot >= 0 && activeVideoPath === committed && _slotProc(activeVideoSlot)?.running) {
            return;
        }
        const slot = _freeSlot();
        const oldActive = activeVideoSlot;
        _startSlot(slot, committed);
        activeVideoSlot = slot;
        activeVideoPath = committed;
        if (oldActive >= 0 && oldActive !== slot) {
            _stopSlot(oldActive);
        }
    }

    Component.onCompleted: {
        Qt.callLater(() => root.ensureActiveVideoRunning());
    }

    Connections {
        target: Config
        function onReadyChanged() {
            if (Config.ready) root.ensureActiveVideoRunning();
        }
    }

    Connections {
        target: Config.options?.background ?? null
        function onWallpaperPathChanged() {
            if (!root.applying && !root.previewActive) {
                root.ensureActiveVideoRunning();
            }
        }
    }

    Timer {
        id: videoPreviewDebounce
        interval: 220
        repeat: false
        onTriggered: {
            const path = root._pendingPreviewVideoPath;
            if (!root.previewActive || !root.previewIsVideo || !path || path !== root.previewWallpaperPath) return;
            const slot = root._freeSlot();
            root.previewVideoSlot = slot;
            root.previewVideoPath = path;
            root.previewVideoPlaying = false;
            root._startSlot(slot, path);
            root._pendingHealthSlot = slot;
            videoHealthTimer.restart();
        }
    }

    Timer {
        id: videoHealthTimer
        interval: 260
        repeat: false
        onTriggered: {
            const slot = root._pendingHealthSlot;
            const proc = root._slotProc(slot);
            if (root.previewActive && root.previewIsVideo && root.previewVideoSlot === slot && proc && proc.running) {
                root.previewVideoPlaying = true;
            }
        }
    }

    Process {
        id: videoSlot0
        property string videoPath: ""
        property bool expectedStop: false
        onExited: (exitCode, exitStatus) => {
            if (expectedStop) {
                expectedStop = false;
                return;
            }
            if (root.previewVideoSlot === 0) {
                root.previewVideoSlot = -1;
                root.previewVideoPlaying = false;
                root.previewVideoPath = "";
                if (exitCode !== 0) root.previewError = `Video preview exited (${exitCode})`;
            }
            if (root.activeVideoSlot === 0) {
                root.activeVideoSlot = -1;
                root.activeVideoPath = "";
            }
        }
    }

    Process {
        id: videoSlot1
        property string videoPath: ""
        property bool expectedStop: false
        onExited: (exitCode, exitStatus) => {
            if (expectedStop) {
                expectedStop = false;
                return;
            }
            if (root.previewVideoSlot === 1) {
                root.previewVideoSlot = -1;
                root.previewVideoPlaying = false;
                root.previewVideoPath = "";
                if (exitCode !== 0) root.previewError = `Video preview exited (${exitCode})`;
            }
            if (root.activeVideoSlot === 1) {
                root.activeVideoSlot = -1;
                root.activeVideoPath = "";
            }
        }
    }

    Process {
        id: commitProc
        property string targetPath: ""
        property string errorOut: ""
        stderr: StdioCollector {
            onStreamFinished: commitProc.errorOut = text.trim()
        }
        onExited: (exitCode, exitStatus) => {
            const committed = root._pendingCommitPath;
            const wasVideo = root._pendingCommitVideo;
            root.applying = false;
            root._pendingCommitPath = "";
            root._pendingCommitVideo = false;

            if (exitCode !== 0) {
                root.applyError = commitProc.errorOut || `Failed to apply wallpaper (exit ${exitCode})`;
                // Abort preview safely without touching committed active wallpaper
                if (root.previewActive) root.revertPreview();
                return;
            }

            if (wasVideo) {
                const pSlot = root.previewVideoSlot;
                const pProc = root._slotProc(pSlot);
                if (pSlot >= 0 && root.previewVideoPath === committed && pProc && pProc.running) {
                    const oldActive = root.activeVideoSlot;
                    root.activeVideoSlot = pSlot;
                    root.activeVideoPath = committed;
                    root.previewVideoSlot = -1;
                    root.previewVideoPath = "";
                    if (oldActive >= 0 && oldActive !== pSlot) {
                        root._stopSlot(oldActive);
                    }
                } else if (root.activeVideoPath !== committed || root.activeVideoSlot < 0 || !root._slotProc(root.activeVideoSlot)?.running) {
                    if (pSlot >= 0 && pSlot !== root.activeVideoSlot) {
                        root._stopSlot(pSlot);
                    }
                    root.previewVideoSlot = -1;
                    root.previewVideoPath = "";
                    const nextSlot = root._freeSlot();
                    const oldActive2 = root.activeVideoSlot;
                    root._startSlot(nextSlot, committed);
                    root.activeVideoSlot = nextSlot;
                    root.activeVideoPath = committed;
                    if (oldActive2 >= 0 && oldActive2 !== nextSlot) {
                        root._stopSlot(oldActive2);
                    }
                }
            } else {
                if (root.previewVideoSlot >= 0) root._stopSlot(root.previewVideoSlot);
                if (root.activeVideoSlot >= 0) root._stopSlot(root.activeVideoSlot);
                root.previewVideoSlot = -1;
                root.activeVideoSlot = -1;
                root.previewVideoPath = "";
                root.activeVideoPath = "";
            }

            videoPreviewDebounce.stop();
            videoHealthTimer.stop();
            root._pendingPreviewVideoPath = "";
            root._pendingHealthSlot = -1;
            root.previewVideoPlaying = false;
            root.previewActive = false;
            root.previewWallpaperPath = "";
            root.previewThumbnailPath = "";
            root.previewIsVideo = false;
            root.previewError = "";

            root.changed();
            root.applied(committed);
        }
    }

    Process {
        id: scanProc
        property string rawOut: ""
        property string rawErr: ""
        stdout: StdioCollector {
            onStreamFinished: scanProc.rawOut = text
        }
        stderr: StdioCollector {
            onStreamFinished: scanProc.rawErr = text.trim()
        }
        onExited: (exitCode, exitStatus) => {
            root.catalogLoading = false;
            let parsed = null;
            try {
                parsed = JSON.parse(scanProc.rawOut);
            } catch (e) {
                parsed = null;
            }
            if (exitCode === 0 && parsed && parsed.ok && Array.isArray(parsed.items)) {
                const items = parsed.items;
                for (let i = 0; i < items.length; i++) {
                    const it = items[i];
                    if (it.thumb320 && it.thumb960) {
                        root._thumbCacheById[it.id] = { thumb320: it.thumb320, thumb960: it.thumb960 };
                    } else if (root._thumbCacheById[it.id]) {
                        it.thumb320 = root._thumbCacheById[it.id].thumb320;
                        it.thumb960 = root._thumbCacheById[it.id].thumb960;
                    }
                }
                root.catalogItems = items;
                root.catalogError = "";
                root.catalogUpdated();
            } else {
                // Keep previously valid catalogItems intact on failure
                root.catalogError = (parsed && parsed.error) || scanProc.rawErr || "Catalog scan failed";
            }
            scanProc.rawOut = "";
            scanProc.rawErr = "";
            if (root._pendingScan) {
                root._pendingScan = false;
                root.refreshCatalog(false);
            }
        }
    }

    Process {
        id: thumbWorkerProc
        property string pendingPayload: "[]"
        command: ["python3", "-B", root.catalogScriptPath, "thumbs"]
        onRunningChanged: {
            if (thumbWorkerProc.running) {
                thumbWorkerProc.write(thumbWorkerProc.pendingPayload);
                thumbWorkerProc.stdinEnabled = false;
            }
        }
        stdout: SplitParser {
            onRead: line => {
                if (!line || !line.trim()) return;
                try {
                    const res = JSON.parse(line);
                    if (res && res.id) {
                        delete root._inFlightThumbIds[res.id];
                        if (res.ok && (res.thumb320 || res.thumb960)) {
                            root._thumbCacheById[res.id] = {
                                thumb320: res.thumb320 || "",
                                thumb960: res.thumb960 || ""
                            };
                            root.thumbnailUpdated(res.id, res.thumb320 || "", res.thumb960 || "");
                        }
                    }
                } catch (e) {}
            }
        }
        onExited: (exitCode, exitStatus) => {
            root._drainThumbQueue();
        }
    }

    Process {
        id: randomFetchProc
        property int seq: 0
        property int receivedCount: 0
        property string lastError: ""
        stdout: SplitParser {
            onRead: line => {
                if (randomFetchProc.seq !== root._randomFetchSeq) return;
                if (!line || !line.trim()) return;
                try {
                    const msg = JSON.parse(line);
                    if (msg && msg.ok && msg.item) {
                        const it = msg.item;
                        const list = root.randomOnlineItems ? root.randomOnlineItems.slice() : [];
                        if (list.findIndex(x => x && x.id === it.id) === -1) {
                            list.push(it);
                            root.randomOnlineItems = list;
                            randomFetchProc.receivedCount += 1;
                            root.requestThumbnails([it]);
                            root.randomOnlineUpdated();
                        }
                    } else if (msg && msg.error) {
                        randomFetchProc.lastError = String(msg.error);
                    }
                } catch (e) {}
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const txt = text.trim();
                if (txt && !randomFetchProc.lastError) {
                    randomFetchProc.lastError = txt.split("\n").pop() || "";
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (randomFetchProc.seq !== root._randomFetchSeq) return;
            root.randomFetching = false;
            if (exitCode !== 0 && randomFetchProc.receivedCount === 0 && (root.randomOnlineItems?.length ?? 0) === 0) {
                root.randomFetchError = randomFetchProc.lastError || "Could not fetch online anime wallpapers (check network connection).";
            }
            root.randomOnlineUpdated();
        }
    }

    Process {
        id: selectProc
        property string filePath: ""
        function select(filePath, darkMode = true) {
            selectProc.filePath = filePath;
            selectProc.exec(["test", "-d", FileUtils.trimFileProtocol(filePath)]);
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                setDirectory(selectProc.filePath);
                return;
            }
            root.apply(selectProc.filePath, true);
        }
    }

    Process {
        id: validateDirProc
        property string nicePath: ""
        function setDirectoryIfValid(path) {
            let clean = FileUtils.trimFileProtocol(path).replace(/\/+$/, "");
            if (/^\/*$/.test(clean) && path) clean = "/";
            validateDirProc.nicePath = clean;
            if (!clean) return;
            validateDirProc.exec([
                "bash", "-c",
                "if [ -d \"$1\" ]; then echo dir; elif [ -f \"$1\" ]; then echo file; else echo invalid; fi",
                "_", clean
            ]);
        }
        stdout: StdioCollector {
            onStreamFinished: {
                const result = text.trim();
                if (result === "dir") {
                    root.directory = Qt.resolvedUrl(validateDirProc.nicePath);
                } else if (result === "file") {
                    root.directory = Qt.resolvedUrl(FileUtils.parentDirectory(validateDirProc.nicePath));
                }
            }
        }
    }
    function setDirectory(path) {
        validateDirProc.setDirectoryIfValid(path);
    }
    function navigateUp() {
        folderModel.navigateUp();
    }
    function navigateBack() {
        folderModel.navigateBack();
    }
    function navigateForward() {
        folderModel.navigateForward();
    }

    FolderListModelWithHistory {
        id: folderModel
        folder: Qt.resolvedUrl(root.defaultFolder)
        caseSensitive: false
        nameFilters: {
            const parts = searchQuery.trim().split(/\s+/).filter(s => s.length > 0);
            const middle = parts.length > 0 ? `*${parts.join("*")}*` : "*";
            return root.extensions.map(ext => `${middle}.${ext}`);
        }
        showDirs: true
        showDotAndDotDot: false
        showOnlyReadable: true
        sortField: FolderListModel.Time
        sortReversed: false
        onCountChanged: {
            root.wallpapers = [];
            for (let i = 0; i < folderModel.count; i++) {
                const path = folderModel.get(i, "filePath") || FileUtils.trimFileProtocol(folderModel.get(i, "fileURL"));
                if (path && path.length) root.wallpapers.push(path);
            }
        }
    }

    function generateThumbnail(size: string) {
        if (!["normal", "large", "x-large", "xx-large"].includes(size)) throw new Error("Invalid thumbnail size");
        const targetDir = FileUtils.trimFileProtocol(root.directory);
        thumbgenProc.directory = root.directory;
        thumbgenProc.running = false;
        thumbgenProc.command = [
            "bash", "-c",
            "\"$1\" --size \"$2\" --machine_progress -d \"$3\" || \"$4\" --size \"$2\" -d \"$3\"",
            "_", thumbgenScriptPath, size, targetDir, generateThumbnailsMagickScriptPath
        ];
        root.thumbnailGenerationProgress = 0;
        thumbgenProc.running = true;
    }
    Process {
        id: thumbgenProc
        property string directory
        stdout: SplitParser {
            onRead: data => {
                let match = data.match(/PROGRESS (\d+)\/(\d+)/);
                if (match) {
                    const completed = parseInt(match[1]);
                    const total = parseInt(match[2]);
                    root.thumbnailGenerationProgress = completed / total;
                }
                match = data.match(/FILE (.+)/);
                if (match) {
                    root.thumbnailGeneratedFile(match[1]);
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            root.thumbnailGenerated(thumbgenProc.directory);
        }
    }

    IpcHandler {
        target: "wallpapers"

        function apply(path: string): void {
            root.apply(path);
        }

        function update(): void {
            root.changed();
        }
    }
}
