pragma Singleton
pragma ComponentBehavior: Bound

import "../core"
import "../components"
import "../core/functions"
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string cliphistBinary: "cliphist"
    property real pasteDelay: 0.05
    property string pressPasteCommand: "ydotool key -d 1 29:1 47:1 47:0 29:0"
    property bool sloppySearch: Config.options?.search?.sloppy ?? false
    property real scoreThreshold: 0.2

    property list<string> entries: []
    property var decodedImages: ({})   // id -> "file:///.../id.ext"
    property var metaMap: ({})         // id -> { copiedAt: ms }
    property string activeDecodedTextId: ""
    property string activeDecodedTextLoadedId: ""
    property string activeDecodedText: ""

    property bool _metaLoaded: false
    property bool _initialListLoaded: false
    property bool _clipboardTriggeredRefresh: false
    property bool _refreshPending: false
    property int _lastKnownMaxId: 0
    property var _imageQueue: []
    property string _decodingId: ""
    property string _decodingPath: ""
    property string _runningTextDecodeId: ""
    property string _lastDecodedTextOutput: ""
    property string _queuedTextEntry: ""
    property string _pendingSaveText: ""
    property string _pendingSaveOldEntry: ""

    signal entrySaved(string newText)

    function shouldBlurEntry(entriesList, index) {
        return false;
    }

    readonly property var preparedEntries: entries.map(a => ({
        name: Fuzzy.prepare(`${a.replace(/^\s*\S+\s+/, "")}`),
        entry: a
    }))

    function entryId(entry) {
        if (!entry) return "";
        const m = String(entry).match(/^\s*(\d+)\t/);
        if (m) return m[1];
        return String(entry).split(/\s+/)[0] || "";
    }

    function entryBody(entry) {
        if (!entry) return "";
        return String(entry).replace(/^\s*\d+\t/, "");
    }

    function entryIsImage(entry) {
        return !!(/^\d+\t\[\[.*binary data.*\d+x\d+.*\]\]$/.test(String(entry || "")));
    }

    function parseColorInfo(text) {
        const s = text.trim();
        let m = s.match(/^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/);
        if (m) {
            let hex = m[1];
            if (hex.length === 3)
                hex = hex[0] + hex[0] + hex[1] + hex[1] + hex[2] + hex[2];
            const r = parseInt(hex.slice(0, 2), 16);
            const g = parseInt(hex.slice(2, 4), 16);
            const b = parseInt(hex.slice(4, 6), 16);
            return {
                css: `#${hex.slice(0, 6)}`,
                hex: `#${hex.toLowerCase()}`,
                rgbLabel: `RGB(${r}, ${g}, ${b})`
            };
        }
        m = s.match(/^rgba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})(?:\s*,\s*[\d.]+)?\s*\)$/i);
        if (m) {
            const r = Math.min(255, parseInt(m[1], 10));
            const g = Math.min(255, parseInt(m[2], 10));
            const b = Math.min(255, parseInt(m[3], 10));
            const toHex = n => n.toString(16).padStart(2, "0");
            const hex = `#${toHex(r)}${toHex(g)}${toHex(b)}`;
            return {
                css: hex,
                hex: hex,
                rgbLabel: `RGB(${r}, ${g}, ${b})`
            };
        }
        return null;
    }

    function looksLikeCode(text) {
        const t = text.trim();
        if (t.length < 4) return false;
        if (/^(https?:\/\/|#|rgba?\()/i.test(t)) return false;
        const patterns = [
            /\b(func|function|const|let|var|import|export|class|struct|interface|return|async|await|def|fn|pub|impl)\b/,
            /=>|\{\s*$|\}\s*$|#include|#!/,
            /^<[a-zA-Z!/?][^>]*>/,
            /\b(SELECT|INSERT|UPDATE|DELETE|CREATE|DROP)\b.*\b(FROM|INTO|TABLE)\b/i,
            /^[a-zA-Z0-9_.-]+\([^)]*\)\s*[{;]?/,
            /;\s*$/
        ];
        return patterns.some(re => re.test(t));
    }

    function classifyEntry(rawEntry) {
        const id = entryId(rawEntry);
        const body = entryBody(rawEntry);
        const trimmed = body.trim();

        if (entryIsImage(rawEntry)) {
            const dimMatch = body.match(/(\d+x\d+)/i);
            const sizeMatch = body.match(/(\d+(?:\.\d+)?\s*[KMGT]?i?B)/i);
            const fmtMatch = body.match(/\b(png|jpe?g|webp|gif|bmp|tiff|svg|ico)\b/i);
            const fmt = fmtMatch ? fmtMatch[1].toUpperCase() : "IMG";
            const dims = dimMatch ? dimMatch[1].replace(/x/i, "×") : "";
            const size = sizeMatch ? sizeMatch[1].toUpperCase() : "";
            return {
                id: id,
                rawEntry: rawEntry,
                type: "image",
                badge: "IMAGE",
                title: body,
                subtitle: [dims, fmt, id ? `cliphist-decode/${id}` : size].filter(Boolean).join(" · "),
                dimensions: dims,
                format: fmt,
                sizeLabel: size,
                colorInfo: null,
                urlHost: ""
            };
        }

        const colorInfo = parseColorInfo(trimmed);
        if (colorInfo) {
            return {
                id: id,
                rawEntry: rawEntry,
                type: "color",
                badge: "COLOR",
                title: colorInfo.hex,
                subtitle: colorInfo.rgbLabel,
                dimensions: "",
                format: "COLOR",
                sizeLabel: `${trimmed.length} chars`,
                colorInfo: colorInfo,
                urlHost: ""
            };
        }

        if (/^https?:\/\/\S+$/i.test(trimmed)) {
            const hostMatch = trimmed.match(/^https?:\/\/([^/?#]+)/i);
            return {
                id: id,
                rawEntry: rawEntry,
                type: "url",
                badge: "URL",
                title: trimmed,
                subtitle: hostMatch ? hostMatch[1] : trimmed,
                dimensions: "",
                format: "URI",
                sizeLabel: `${trimmed.length} chars`,
                colorInfo: null,
                urlHost: hostMatch ? hostMatch[1] : ""
            };
        }

        if (looksLikeCode(body)) {
            const lines = body.split("\n").length;
            return {
                id: id,
                rawEntry: rawEntry,
                type: "code",
                badge: "CODE",
                title: body,
                subtitle: `Lines: ${lines} · ${body.length} chars`,
                dimensions: "",
                format: "CODE",
                sizeLabel: `${lines}L · ${body.length} chars`,
                colorInfo: null,
                urlHost: ""
            };
        }

        const lines = body.split("\n").length;
        return {
            id: id,
            rawEntry: rawEntry,
            type: "text",
            badge: "TEXT",
            title: body,
            subtitle: lines > 1 ? `Lines: ${lines} · #${id}` : `Entry #${id} · UTF-8`,
            dimensions: "",
            format: "UTF-8",
            sizeLabel: `${body.length} chars`,
            colorInfo: null,
            urlHost: ""
        };
    }

    function formatRelativeTime(ms) {
        const diffSec = Math.max(0, Math.floor((Date.now() - ms) / 1000));
        if (diffSec < 10) return "just now";
        if (diffSec < 60) return `${diffSec}s ago`;
        const mins = Math.floor(diffSec / 60);
        if (mins < 60) return `${mins} min${mins === 1 ? "" : "s"} ago`;
        const hrs = Math.floor(mins / 60);
        if (hrs < 24) return `${hrs} hr${hrs === 1 ? "" : "s"} ago`;
        const days = Math.floor(hrs / 24);
        return `${days}d ago`;
    }

    function formatCopiedTimestamp(entryIdStr) {
        const rec = root.metaMap ? root.metaMap[entryIdStr] : null;
        if (!rec || !rec.copiedAt) return "";
        const d = new Date(rec.copiedAt);
        const pad = n => String(n).padStart(2, "0");
        const time = `${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}`;
        const date = `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
        return `COPIED: ${time} · ${date} (${formatRelativeTime(rec.copiedAt)})`;
    }

    function fuzzyQuery(search: string): var {
        if (search.trim() === "")
            return entries;
        if (root.sloppySearch) {
            const results = entries.slice(0, 120).map(str => ({
                entry: str,
                score: Levendist.computeTextMatchScore(str.toLowerCase(), search.toLowerCase())
            })).filter(item => item.score > root.scoreThreshold)
                .sort((a, b) => b.score - a.score);
            return results.map(item => item.entry);
        }
        return Fuzzy.go(search, preparedEntries, {
            all: true,
            key: "name"
        }).map(r => r.obj.entry);
    }

    function filterEntries(search: string, typeFilter: string): var {
        const base = fuzzyQuery(search);
        if (!typeFilter || typeFilter === "all")
            return base;
        return base.filter(e => classifyEntry(e).type === typeFilter);
    }

    function requestImageDecode(rawEntry) {
        if (!entryIsImage(rawEntry)) return;
        const id = entryId(rawEntry);
        if (!id || root.decodedImages[id]) return;
        if (root._decodingId === id) return;
        if (root._imageQueue.some(item => item.id === id)) return;

        const fmtMatch = entryBody(rawEntry).match(/\b(png|jpe?g|webp|gif|bmp)\b/i);
        const ext = fmtMatch ? fmtMatch[1].toLowerCase().replace("jpeg", "jpg") : "png";
        root._imageQueue.push({ id: id, entry: rawEntry, ext: ext });
        _pumpImageQueue();
    }

    function _pumpImageQueue() {
        if (imgDecodeProc.running || root._imageQueue.length === 0)
            return;
        const next = root._imageQueue.shift();
        if (!next || root.decodedImages[next.id]) {
            _pumpImageQueue();
            return;
        }
        const outPath = `${Directories.cliphistDecode}/${next.id}.${next.ext}`;
        root._decodingId = next.id;
        root._decodingPath = outPath;
        if (root.cliphistBinary.includes("cliphist")) {
            imgDecodeProc.command = ["bash", "-c", `mkdir -p "$1" && printf '%s' "$2" | "${root.cliphistBinary}" decode > "$3"`, "decode-img", Directories.cliphistDecode, next.entry, outPath];
        } else {
            imgDecodeProc.command = ["bash", "-c", `mkdir -p "$1" && "${root.cliphistBinary}" decode "$2" > "$3"`, "decode-img", Directories.cliphistDecode, next.id, outPath];
        }
        imgDecodeProc.running = true;
    }

    function requestTextDecode(rawEntry) {
        const id = entryId(rawEntry);
        if (!id || entryIsImage(rawEntry)) {
            root.activeDecodedTextId = id;
            root.activeDecodedTextLoadedId = "";
            root.activeDecodedText = "";
            root._queuedTextEntry = "";
            return;
        }
        if (root.activeDecodedTextId === id && root.activeDecodedTextLoadedId === id)
            return;

        root.activeDecodedTextId = id;
        root.activeDecodedTextLoadedId = "";
        root.activeDecodedText = entryBody(rawEntry);

        if (textDecodeProc.running) {
            root._queuedTextEntry = rawEntry;
            return;
        }

        root._startTextDecode(rawEntry);
    }

    function _startTextDecode(rawEntry) {
        const id = entryId(rawEntry);
        if (!id || entryIsImage(rawEntry))
            return;
        root._queuedTextEntry = "";
        root._runningTextDecodeId = id;
        root._lastDecodedTextOutput = "";
        if (root.cliphistBinary.includes("cliphist")) {
            textDecodeProc.command = ["bash", "-c", 'printf \'%s\' "$1" | "$2" decode', "decode-txt", rawEntry, root.cliphistBinary];
        } else {
            textDecodeProc.command = [root.cliphistBinary, "decode", id];
        }
        textDecodeProc.running = true;
    }

    function refresh() {
        if (readProc.running) {
            root._refreshPending = true;
            return;
        }
        root._refreshPending = false;
        readProc.buffer = [];
        readProc.running = true;
    }

    function copy(entry) {
        if (!entry) return;
        if (root.cliphistBinary.includes("cliphist")) {
            Quickshell.execDetached(["bash", "-c", `printf '%s' '${StringUtils.shellSingleQuoteEscape(entry)}' | ${root.cliphistBinary} decode | wl-copy`]);
        } else {
            const entryNumber = entry.split("\t")[0];
            Quickshell.execDetached(["bash", "-c", `${root.cliphistBinary} decode ${entryNumber} | wl-copy`]);
        }
    }

    function paste(entry) {
        if (!entry) return;
        if (root.cliphistBinary.includes("cliphist")) {
            Quickshell.execDetached(["bash", "-c", `printf '%s' '${StringUtils.shellSingleQuoteEscape(entry)}' | ${root.cliphistBinary} decode | wl-copy && wl-paste`]);
        } else {
            const entryNumber = entry.split("\t")[0];
            Quickshell.execDetached(["bash", "-c", `${root.cliphistBinary} decode ${entryNumber} | wl-copy; ${root.pressPasteCommand}`]);
        }
    }

    function superpaste(count, isImage = false) {
        const targetEntries = entries.filter(entry => !isImage || entryIsImage(entry)).slice(0, count);
        const pasteCommands = [...targetEntries].reverse().map(entry =>
            `printf '%s' '${StringUtils.shellSingleQuoteEscape(entry)}' | ${root.cliphistBinary} decode | wl-copy && sleep ${root.pasteDelay} && ${root.pressPasteCommand}`
        );
        Quickshell.execDetached(["bash", "-c", pasteCommands.join(` && sleep ${root.pasteDelay} && `)]);
    }

    function deleteEntry(entry) {
        if (!entry) return;
        const id = entryId(entry);
        if (id && root.decodedImages[id]) {
            const nextMap = Object.assign({}, root.decodedImages);
            delete nextMap[id];
            root.decodedImages = nextMap;
        }
        if (id && root.activeDecodedTextId === id) {
            root.activeDecodedTextId = "";
            root.activeDecodedTextLoadedId = "";
            root.activeDecodedText = "";
        }
        deleteProc.deleteEntry(entry);
    }

    function updateTextEntry(rawEntry, newText, replaceOriginal = true) {
        if (!rawEntry || editSaveProc.running)
            return false;
        const payload = String(newText ?? "");
        root._pendingSaveText = payload;
        root._pendingSaveOldEntry = replaceOriginal ? rawEntry : "";
        editSaveProc.command = ["wl-copy"];
        editSaveProc.stdinEnabled = true;
        editSaveProc.running = true;
        return true;
    }

    function wipe() {
        root.decodedImages = ({});
        root.metaMap = ({});
        root._imageQueue = [];
        metaFileView.setText("{}");
        Quickshell.execDetached(["bash", "-c", 'rm -rf -- "$1" && mkdir -p -- "$1"', "wipe-clip-cache", Directories.cliphistDecode]);
        wipeProc.running = true;
    }

    function _recordTimestamps(listEntries) {
        if (!listEntries || listEntries.length === 0) return;
        const nextMeta = Object.assign({}, root.metaMap || {});
        const now = Date.now();
        let changed = false;

        // Track current max id seen (listEntries is already sorted descending)
        let maxId = 0;
        const activeIds = {};
        for (let i = 0; i < listEntries.length; i++) {
            const idStr = entryId(listEntries[i]);
            if (!idStr) continue;
            activeIds[idStr] = true;
            const numId = parseInt(idStr, 10) || 0;
            if (numId > maxId) maxId = numId;
        }

        if (!root._initialListLoaded) {
            // Establish baseline without bulk-stamping old history entries
            root._lastKnownMaxId = maxId;
            root._initialListLoaded = true;
            root._clipboardTriggeredRefresh = false;
        } else {
            const idJump = maxId - root._lastKnownMaxId;
            if (idJump > 0) {
                for (let i = 0; i < listEntries.length; i++) {
                    const idStr = entryId(listEntries[i]);
                    if (!idStr) continue;
                    const numId = parseInt(idStr, 10) || 0;
                    if (numId <= root._lastKnownMaxId) break;
                    // Guard against bulk-stamping a huge gap of pre-existing history
                    if (idJump > 10 && i > 0) break;
                    if (!nextMeta[idStr]) {
                        nextMeta[idStr] = { copiedAt: now };
                        changed = true;
                    }
                }
                root._lastKnownMaxId = maxId;
            }
            root._clipboardTriggeredRefresh = false;
        }

        // Prune meta entries no longer present in cliphist
        const keys = Object.keys(nextMeta);
        for (let k = 0; k < keys.length; k++) {
            if (!activeIds[keys[k]]) {
                delete nextMeta[keys[k]];
                changed = true;
            }
        }

        if (changed) {
            root.metaMap = nextMeta;
            metaFileView.setText(JSON.stringify(nextMeta));
        }
    }

    Process {
        id: imgDecodeProc
        onExited: (exitCode, exitStatus) => {
            const doneId = root._decodingId;
            const donePath = root._decodingPath;
            root._decodingId = "";
            root._decodingPath = "";
            if (exitCode === 0 && doneId && donePath) {
                const next = Object.assign({}, root.decodedImages);
                next[doneId] = `file://${donePath}`;
                root.decodedImages = next;
            }
            root._pumpImageQueue();
        }
    }

    Process {
        id: textDecodeProc
        stdout: StdioCollector {
            onStreamFinished: {
                root._lastDecodedTextOutput = text;
            }
        }
        onExited: (exitCode, exitStatus) => {
            const doneId = root._runningTextDecodeId;
            root._runningTextDecodeId = "";
            if (exitCode === 0 && doneId && doneId === root.activeDecodedTextId) {
                root.activeDecodedText = root._lastDecodedTextOutput;
                root.activeDecodedTextLoadedId = doneId;
            }
            if (root._queuedTextEntry) {
                const nextEntry = root._queuedTextEntry;
                root._queuedTextEntry = "";
                if (root.entryId(nextEntry) !== doneId || exitCode !== 0)
                    root._startTextDecode(nextEntry);
            }
        }
    }

    Process {
        id: editSaveProc
        command: ["wl-copy"]
        onRunningChanged: {
            if (editSaveProc.running) {
                editSaveProc.write(root._pendingSaveText);
                editSaveProc.stdinEnabled = false;
            }
        }
        onExited: (exitCode, exitStatus) => {
            const savedText = root._pendingSaveText;
            const oldEntry = root._pendingSaveOldEntry;
            root._pendingSaveText = "";
            root._pendingSaveOldEntry = "";
            editSaveProc.stdinEnabled = false;
            if (exitCode === 0) {
                root.activeDecodedTextId = "";
                root.activeDecodedTextLoadedId = "";
                root.activeDecodedText = "";
                root._clipboardTriggeredRefresh = true;
                editSaveFinishTimer.oldEntryToDelete = oldEntry;
                editSaveFinishTimer.savedText = savedText;
                editSaveFinishTimer.restart();
            } else {
                console.error("[Cliphist] Failed to save edited entry via wl-copy, code", exitCode, exitStatus);
            }
        }
    }

    Timer {
        id: editSaveFinishTimer
        property string oldEntryToDelete: ""
        property string savedText: ""
        interval: 120
        repeat: false
        onTriggered: {
            const oldEntry = oldEntryToDelete;
            const txt = savedText;
            oldEntryToDelete = "";
            savedText = "";
            if (oldEntry) {
                root.deleteEntry(oldEntry);
            } else {
                root.refresh();
            }
            root.entrySaved(txt);
        }
    }

    Process {
        id: deleteProc
        property list<string> queue: []
        function deleteEntry(entry) {
            if (!entry) return;
            if (deleteProc.running) {
                deleteProc.queue.push(entry);
                return;
            }
            deleteProc.command = ["bash", "-c", 'printf \'%s\' "$1" | "$2" delete', "del-clip", entry, root.cliphistBinary];
            deleteProc.running = true;
        }
        onExited: (exitCode, exitStatus) => {
            if (deleteProc.queue.length > 0) {
                const next = deleteProc.queue.shift();
                deleteProc.command = ["bash", "-c", 'printf \'%s\' "$1" | "$2" delete', "del-clip", next, root.cliphistBinary];
                deleteProc.running = true;
            } else {
                root.refresh();
            }
        }
    }

    Process {
        id: wipeProc
        command: [root.cliphistBinary, "wipe"]
        onExited: (exitCode, exitStatus) => root.refresh()
    }

    Connections {
        target: Quickshell
        function onClipboardTextChanged() {
            root._clipboardTriggeredRefresh = true;
            delayedUpdateTimer.restart();
        }
    }

    Timer {
        id: delayedUpdateTimer
        interval: Config.options?.hacks?.arbitraryRaceConditionDelay ?? 60
        repeat: false
        onTriggered: root.refresh()
    }

    Process {
        id: readProc
        property list<string> buffer: []
        command: [root.cliphistBinary, "list"]
        stdout: SplitParser {
            onRead: line => readProc.buffer.push(line)
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                const sorted = [];
                for (let i = 0; i < readProc.buffer.length; i++) {
                    const line = readProc.buffer[i];
                    if (line && line.length > 0)
                        sorted.push(line);
                }
                sorted.sort((a, b) => (parseInt(root.entryId(b), 10) || 0) - (parseInt(root.entryId(a), 10) || 0));
                root.entries = sorted;
                root._recordTimestamps(sorted);
            } else {
                console.error("[Cliphist] Failed to refresh with code", exitCode, "and status", exitStatus);
            }
            if (root._refreshPending) {
                root._refreshPending = false;
                Qt.callLater(() => root.refresh());
            }
        }
    }

    FileView {
        id: metaFileView
        path: Qt.resolvedUrl(Directories.clipboardMetaPath)
        onLoaded: {
            try {
                const parsed = JSON.parse(metaFileView.text());
                if (parsed && typeof parsed === "object")
                    root.metaMap = parsed;
            } catch (e) {
                root.metaMap = ({});
            }
            root._metaLoaded = true;
            root.refresh();
        }
        onLoadFailed: error => {
            root.metaMap = ({});
            root._metaLoaded = true;
            if (error === FileViewError.FileNotFound)
                metaFileView.setText("{}");
            root.refresh();
        }
    }

    Component.onCompleted: {
        metaFileView.reload();
    }

    IpcHandler {
        target: "cliphistService"
        function update(): void {
            root.refresh();
        }
    }
}
