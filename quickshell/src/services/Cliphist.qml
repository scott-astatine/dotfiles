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
    property string activeDecodedText: ""

    property bool _metaLoaded: false
    property bool _initialListLoaded: false
    property bool _clipboardTriggeredRefresh: false
    property int _lastKnownMaxId: 0
    property var _imageQueue: []
    property string _decodingId: ""
    property string _decodingPath: ""
    property string _pendingTextDecodeId: ""

    readonly property bool workSafetyActive: {
        const enabled = Config.options?.workSafety?.enable?.clipboard ?? false;
        const netName = (Network.networkName ?? "").toLowerCase();
        const keywords = Config.options?.workSafety?.triggerCondition?.networkNameKeywords ?? [];
        return enabled && StringUtils.stringListContainsSubstring(netName, keywords);
    }

    function containsUnsafeLink(entry) {
        if (!entry) return false;
        const unsafeKeywords = Config.options?.workSafety?.triggerCondition?.linkKeywords ?? [];
        return StringUtils.stringListContainsSubstring(String(entry).toLowerCase(), unsafeKeywords);
    }

    function shouldBlurEntry(entriesList, index) {
        if (!root.workSafetyActive || index < 0 || index >= entriesList.length)
            return false;
        const entry = entriesList[index];
        if (!entryIsImage(entry))
            return false;
        const prevUnsafe = index > 0 && containsUnsafeLink(entriesList[index - 1]);
        const nextUnsafe = index + 1 < entriesList.length && containsUnsafeLink(entriesList[index + 1]);
        return prevUnsafe || nextUnsafe;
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
            root.activeDecodedText = "";
            return;
        }
        if (root.activeDecodedTextId === id && root.activeDecodedText !== "")
            return;
        root._pendingTextDecodeId = id;
        root.activeDecodedTextId = id;
        root.activeDecodedText = entryBody(rawEntry);
        if (root.cliphistBinary.includes("cliphist")) {
            textDecodeProc.command = ["bash", "-c", `printf '%s' "$1" | "${root.cliphistBinary}" decode`, "decode-txt", rawEntry];
        } else {
            textDecodeProc.command = [root.cliphistBinary, "decode", id];
        }
        textDecodeProc.running = true;
    }

    function refresh() {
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
        deleteProc.deleteEntry(entry);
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

        // Track current max id seen
        let maxId = 0;
        const activeIds = {};
        for (let i = 0; i < listEntries.length; i++) {
            const idStr = entryId(listEntries[i]);
            if (!idStr) continue;
            activeIds[idStr] = true;
            const numId = parseInt(idStr, 10) || 0;
            if (numId > maxId) maxId = numId;

            if ((root._initialListLoaded || root._clipboardTriggeredRefresh) && numId > root._lastKnownMaxId && !nextMeta[idStr]) {
                nextMeta[idStr] = { copiedAt: now };
                changed = true;
            }
        }

        if (maxId > root._lastKnownMaxId)
            root._lastKnownMaxId = maxId;
        root._initialListLoaded = true;
        root._clipboardTriggeredRefresh = false;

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
                if (root.activeDecodedTextId === root._pendingTextDecodeId && text.length > 0)
                    root.activeDecodedText = text;
            }
        }
    }

    Process {
        id: deleteProc
        property string entry: ""
        command: ["bash", "-c", `printf '%s' '${StringUtils.shellSingleQuoteEscape(deleteProc.entry)}' | ${root.cliphistBinary} delete`]
        function deleteEntry(entry) {
            deleteProc.entry = entry;
            deleteProc.running = true;
            deleteProc.entry = "";
        }
        onExited: (exitCode, exitStatus) => root.refresh()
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
                root.entries = readProc.buffer;
                root._recordTimestamps(root.entries);
            } else {
                console.error("[Cliphist] Failed to refresh with code", exitCode, "and status", exitStatus);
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
