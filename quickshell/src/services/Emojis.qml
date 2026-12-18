pragma Singleton
pragma ComponentBehavior: Bound

import "../core"
import "../core/functions"
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Curated offline emoji search service loaded from defaults/emojis.json.
 */
Singleton {
    id: root

    property string emojiDataPath: Quickshell.shellPath("defaults/emojis.json")
    property bool sloppySearch: Config.options?.search?.sloppy ?? false
    property real scoreThreshold: 0.2
    property list<var> list: []

    readonly property var preparedEntries: list.map(a => ({
        name: Fuzzy.prepare(`${a}`),
        entry: a
    }))

    function fuzzyQuery(search: string): var {
        const q = (search ?? "").trim();
        if (q === "") {
            return root.list.slice(0, 60);
        }
        if (root.sloppySearch) {
            return root.list.slice(0, 180).map(str => ({
                entry: str,
                score: Levendist.computeTextMatchScore(str.toLowerCase(), q.toLowerCase())
            }))
                .filter(item => item.score > root.scoreThreshold)
                .sort((a, b) => b.score - a.score)
                .map(item => item.entry);
        }

        return Fuzzy.go(q, preparedEntries, {
            all: true,
            key: "name"
        }).map(r => r.obj.entry);
    }

    function load() {
        emojiFileView.reload();
    }

    function updateEmojis(fileContent) {
        try {
            const parsed = JSON.parse(fileContent);
            if (Array.isArray(parsed)) {
                root.list = parsed.map(x => String(x).trim()).filter(Boolean);
            }
        } catch (err) {
            console.warn("[Emojis] Failed to parse emojis.json:", err);
        }
    }

    Component.onCompleted: load()

    FileView {
        id: emojiFileView
        path: Qt.resolvedUrl(root.emojiDataPath)
        onLoaded: {
            root.updateEmojis(emojiFileView.text());
        }
    }
}
