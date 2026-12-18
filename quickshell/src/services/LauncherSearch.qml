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

Singleton {
    id: root

    property string query: ""

    readonly property var modeOrder: ["apps", "math", "shell", "emojis", "actions", "web"]

    readonly property string activeMode: {
        const p = Config.options?.search?.prefix;
        if (!p) return "apps";
        if (root.query.startsWith(p.math)) return "math";
        if (root.query.startsWith(p.shellCommand)) return "shell";
        if (root.query.startsWith(p.emojis)) return "emojis";
        if (root.query.startsWith(p.action)) return "actions";
        if (root.query.startsWith(p.webSearch)) return "web";
        return "apps";
    }

    readonly property string cleanQuery: {
        const p = Config.options?.search?.prefix;
        if (!p) return root.query.trim();
        return StringUtils.cleanOnePrefix(root.query, [
            p.action, p.app, p.emojis, p.math, p.shellCommand, p.webSearch
        ]).trim();
    }

    function prefixForMode(mode) {
        const p = Config.options?.search?.prefix;
        if (!p) return "";
        switch (mode) {
        case "math": return p.math;
        case "shell": return p.shellCommand;
        case "emojis": return p.emojis;
        case "actions": return p.action;
        case "web": return p.webSearch;
        default: return "";
        }
    }

    function switchMode(mode) {
        const p = Config.options?.search?.prefix;
        if (!p) return;
        const body = StringUtils.cleanOnePrefix(root.query, [
            p.action, p.app, p.emojis, p.math, p.shellCommand, p.webSearch
        ]);
        root.query = prefixForMode(mode) + body;
    }

    function cycleMode(step) {
        const currentIdx = root.modeOrder.indexOf(root.activeMode);
        const safeIdx = currentIdx >= 0 ? currentIdx : 0;
        const nextIdx = (safeIdx + step + root.modeOrder.length) % root.modeOrder.length;
        switchMode(root.modeOrder[nextIdx]);
    }

    function ensurePrefix(prefix) {
        const p = Config.options?.search?.prefix;
        if (!p) return;
        if ([p.action, p.app, p.emojis, p.math, p.shellCommand, p.webSearch].some(i => root.query.startsWith(i))) {
            root.query = prefix + root.query.slice(1);
        } else {
            root.query = prefix + root.query;
        }
    }

    // Custom user actions under ~/.config/quickshell/actions/
    property var userActionScripts: {
        const actions = [];
        for (let i = 0; i < userActionsFolder.count; i++) {
            const fileName = userActionsFolder.get(i, "fileName");
            const filePath = userActionsFolder.get(i, "filePath");
            if (fileName && filePath) {
                const actionName = fileName.replace(/\.[^/.]+$/, "");
                actions.push({
                    action: actionName,
                    description: Translation.tr("User action script"),
                    execute: ((path) => (args) => {
                        Quickshell.execDetached([path, ...(args ? args.split(" ") : [])]);
                    })(FileUtils.trimFileProtocol(filePath.toString()))
                });
            }
        }
        return actions;
    }

    FolderListModel {
        id: userActionsFolder
        folder: Qt.resolvedUrl(Directories.userActions)
        showDirs: false
        showHidden: false
        sortField: FolderListModel.Name
    }

    property var searchActions: [
        {
            action: "accentcolor",
            description: Translation.tr("Set shell accent color (#hex)"),
            execute: args => {
                if (!PaletteManager.setAccentColor(args)) {
                    Quickshell.execDetached(["notify-send", "Invalid accent color", "Use a six digit hex color such as #aabbcc"]);
                }
            }
        },
        {
            action: "todo",
            description: Translation.tr("Add task to sidebar checklist"),
            execute: args => {
                if (args.trim().length > 0) Todo.addTask(args.trim());
            }
        },
        {
            action: "wallpaper",
            description: Translation.tr("Open wallpaper selector HUD"),
            execute: () => {
                GlobalStates.wallpaperSelectorOpen = true;
            }
        },
        {
            action: "settings",
            description: Translation.tr("Open Quickshell settings"),
            execute: () => {
                Quickshell.execDetached(["qs", "-p", Quickshell.shellPath("settings.qml")]);
            }
        },
        {
            action: "wipeclipboard",
            description: Translation.tr("Action script: clear cliphist clipboard history"),
            execute: () => {
                Cliphist.wipe();
            }
        },
    ]

    property var allActions: searchActions.concat(userActionScripts)

    property string mathResult: ""

    readonly property bool queryLooksMath: {
        const q = root.cleanQuery;
        if (!q) return false;
        if (root.activeMode === "math") return true;
        return /^[\d(.-]/.test(q) && /[0-9]/.test(q);
    }

    Timer {
        id: nonAppResultsTimer
        interval: Config.options.search.nonAppResultDelay
        onTriggered: {
            const expr = root.cleanQuery;
            if (!expr || !root.queryLooksMath) {
                root.mathResult = "";
                return;
            }
            mathProc.calculateExpression(expr);
        }
    }

    Process {
        id: mathProc
        property list<string> baseCommand: ["qalc", "-t"]
        function calculateExpression(expression) {
            mathProc.running = false;
            mathProc.command = baseCommand.concat(expression);
            mathProc.running = true;
        }
        stdout: SplitParser {
            onRead: data => {
                const line = data.trim();
                if (line.length > 0 && !line.toLowerCase().startsWith("error")) {
                    root.mathResult = line;
                }
            }
        }
    }

    onQueryChanged: {
        if (root.cleanQuery === "") {
            root.mathResult = "";
        } else if (root.queryLooksMath) {
            nonAppResultsTimer.restart();
        } else {
            root.mathResult = "";
        }
    }

    function makeShellCommand(cmdStr) {
        let cleaned = (cmdStr || "").replace("file://", "").trim();
        const p = Config.options.search.prefix.shellCommand;
        if (cleaned.startsWith(p)) cleaned = cleaned.slice(p.length).trim();
        return cleaned;
    }

    function runShellCommand(cmdStr, asSudo = false) {
        const cleaned = makeShellCommand(cmdStr);
        if (!cleaned) return;
        const cmd = asSudo ? `sudo ${cleaned}` : cleaned;
        if (asSudo || cleaned.startsWith("sudo ")) {
            Quickshell.execDetached(["bash", "-c", `${Config.options.apps.terminal} fish -C '${StringUtils.shellSingleQuoteEscape(cmd)}'`]);
        } else {
            Quickshell.execDetached(["bash", "-c", cmd]);
        }
    }

    function openWebSearch(qStr) {
        const q = (qStr || "").trim();
        if (!q) return;
        let url = Config.options.search.engineBaseUrl + encodeURIComponent(q);
        for (let site of Config.options.search.excludedSites) {
            url += ` -site:${site}`;
        }
        Qt.openUrlExternally(url);
    }

    function buildAppResult(entry) {
        const execCmd = Array.isArray(entry.command) ? entry.command.join(" ") : (entry.id || "");
        const subActions = [
            resultComp.createObject(null, {
                name: Translation.tr("Run"),
                iconName: "terminal",
                iconType: LauncherSearchResult.IconType.Material,
                execute: () => {
                    if (!entry.runInTerminal) entry.execute();
                    else Quickshell.execDetached(["bash", "-c", `${Config.options.apps.terminal} -e '${StringUtils.shellSingleQuoteEscape(execCmd)}'`]);
                }
            })
        ];

        for (let i = 0; i < (entry.actions?.length ?? 0) && subActions.length < 4; i++) {
            const action = entry.actions[i];
            subActions.push(resultComp.createObject(null, {
                name: action.name,
                iconName: action.icon || "settings",
                iconType: action.icon ? LauncherSearchResult.IconType.System : LauncherSearchResult.IconType.Material,
                execute: () => {
                    if (!action.runInTerminal) action.execute();
                    else Quickshell.execDetached(["bash", "-c", `${Config.options.apps.terminal} -e '${StringUtils.shellSingleQuoteEscape((action.command || []).join(" "))}'`]);
                }
            }));
        }

        if (subActions.length < 4 && execCmd) {
            subActions.push(resultComp.createObject(null, {
                name: Translation.tr("As Sudo"),
                iconName: "admin_panel_settings",
                iconType: LauncherSearchResult.IconType.Material,
                execute: () => {
                    Quickshell.execDetached(["bash", "-c", `${Config.options.apps.terminal} -e 'sudo ${StringUtils.shellSingleQuoteEscape(execCmd)}'`]);
                }
            }));
        }

        if (subActions.length < 4 && !entry.runInTerminal && execCmd) {
            subActions.push(resultComp.createObject(null, {
                name: Translation.tr("Terminal"),
                iconName: "terminal",
                iconType: LauncherSearchResult.IconType.Material,
                execute: () => {
                    Quickshell.execDetached(["bash", "-c", `${Config.options.apps.terminal} -e '${StringUtils.shellSingleQuoteEscape(execCmd)}'`]);
                }
            }));
        }

        return resultComp.createObject(null, {
            type: Translation.tr("App"),
            id: entry.id,
            name: entry.name,
            iconName: entry.icon,
            iconType: LauncherSearchResult.IconType.System,
            verb: Translation.tr("Launch"),
            execute: () => {
                if (!entry.runInTerminal) entry.execute();
                else Quickshell.execDetached(["bash", "-c", `${Config.options.apps.terminal} -e '${StringUtils.shellSingleQuoteEscape(execCmd)}'`]);
            },
            comment: entry.comment || entry.genericName || "",
            runInTerminal: entry.runInTerminal,
            genericName: entry.genericName || "",
            keywords: entry.keywords || [],
            actions: subActions
        });
    }

    // Contextual helper objects for right-hand HUD Context Deck
    readonly property var contextMath: {
        if (!root.cleanQuery || !root.queryLooksMath || root.mathResult === "") return null;
        return {
            expression: root.cleanQuery,
            result: root.mathResult,
            execute: () => { Quickshell.clipboardText = root.mathResult; }
        };
    }

    readonly property var contextActions: {
        const q = root.cleanQuery.toLowerCase();
        const matches = root.allActions.filter(a => {
            if (root.activeMode === "actions") return q === "" || a.action.toLowerCase().includes(q);
            return q.length >= 2 && a.action.toLowerCase().includes(q);
        });
        return matches.slice(0, 2).map(a => ({
            action: `${Config.options.search.prefix.action}${a.action}`,
            description: a.description || Translation.tr("Action script"),
            execute: () => {
                const args = root.activeMode === "actions"
                    ? root.cleanQuery.split(" ").slice(1).join(" ")
                    : "";
                a.execute(args);
            }
        }));
    }

    readonly property var contextCommand: {
        if (!root.cleanQuery) return null;
        if (root.activeMode === "shell" || root.activeMode === "apps") {
            return {
                command: root.cleanQuery,
                execute: () => root.runShellCommand(root.cleanQuery, false),
                executeSudo: () => root.runShellCommand(root.cleanQuery, true)
            };
        }
        return null;
    }

    readonly property var contextWeb: {
        if (!root.cleanQuery) return null;
        if (root.activeMode === "web" || root.activeMode === "apps") {
            return {
                query: root.cleanQuery,
                execute: () => root.openWebSearch(root.cleanQuery)
            };
        }
        return null;
    }

    // Primary left-column results list
    property list<var> results: {
        const mode = root.activeMode;
        const q = root.cleanQuery;

        if (mode === "emojis") {
            return Emojis.fuzzyQuery(q).map(entry => {
                const emoji = entry.match(/^\s*(\S+)/)?.[1] || "";
                return resultComp.createObject(null, {
                    rawValue: entry,
                    name: entry.replace(/^\s*\S+\s+/, ""),
                    comment: Translation.tr("Copy emoji to clipboard"),
                    iconName: emoji,
                    iconType: LauncherSearchResult.IconType.Text,
                    verb: Translation.tr("Copy"),
                    type: Translation.tr("Emoji"),
                    execute: () => { Quickshell.clipboardText = emoji; }
                });
            }).filter(Boolean);
        }

        if (mode === "actions") {
            return root.allActions.map(action => {
                const actionString = `${Config.options.search.prefix.action}${action.action}`;
                const typedAction = root.query.split(" ")[0].toLowerCase();
                if (q === "" || actionString.toLowerCase().includes(typedAction) || root.query.toLowerCase().startsWith(actionString.toLowerCase())) {
                    return resultComp.createObject(null, {
                        name: root.query.startsWith(actionString) ? root.query : actionString,
                        comment: action.description || Translation.tr("Launcher action"),
                        verb: Translation.tr("Execute"),
                        type: Translation.tr("Action"),
                        fontType: LauncherSearchResult.FontType.Monospace,
                        iconName: "settings_suggest",
                        iconType: LauncherSearchResult.IconType.Material,
                        execute: () => {
                            action.execute(root.query.split(" ").slice(1).join(" "));
                        }
                    });
                }
                return null;
            }).filter(Boolean);
        }

        if (mode === "math") {
            if (!q) return [];
            return [resultComp.createObject(null, {
                name: root.mathResult || `${q} = ...`,
                comment: Translation.tr("qalc evaluation"),
                verb: Translation.tr("Copy"),
                type: Translation.tr("Math"),
                fontType: LauncherSearchResult.FontType.Monospace,
                iconName: "calculate",
                iconType: LauncherSearchResult.IconType.Material,
                execute: () => {
                    if (root.mathResult) Quickshell.clipboardText = root.mathResult;
                }
            })];
        }

        if (mode === "shell") {
            if (!q) return [];
            return [resultComp.createObject(null, {
                name: root.makeShellCommand(root.query),
                comment: Translation.tr("Execute shell command via bash"),
                verb: Translation.tr("Run"),
                type: Translation.tr("Command"),
                fontType: LauncherSearchResult.FontType.Monospace,
                iconName: "terminal",
                iconType: LauncherSearchResult.IconType.Material,
                execute: () => root.runShellCommand(root.query, false),
                actions: [
                    resultComp.createObject(null, {
                        name: Translation.tr("Run"),
                        iconName: "play_arrow",
                        iconType: LauncherSearchResult.IconType.Material,
                        execute: () => root.runShellCommand(root.query, false)
                    }),
                    resultComp.createObject(null, {
                        name: Translation.tr("As Sudo"),
                        iconName: "admin_panel_settings",
                        iconType: LauncherSearchResult.IconType.Material,
                        execute: () => root.runShellCommand(root.query, true)
                    })
                ]
            })];
        }

        if (mode === "web") {
            if (!q) return [];
            return [resultComp.createObject(null, {
                name: q,
                comment: Config.options.search.engineBaseUrl,
                verb: Translation.tr("Search"),
                type: Translation.tr("Web search"),
                iconName: "travel_explore",
                iconType: LauncherSearchResult.IconType.Material,
                execute: () => root.openWebSearch(q)
            })];
        }

        // Default APPS mode: show top apps on empty query, or fuzzy matches while typing
        const appSource = q === ""
            ? AppSearch.list.slice(0, 8)
            : AppSearch.fuzzyQuery(q);
        return appSource.map(entry => root.buildAppResult(entry));
    }

    Component {
        id: resultComp
        LauncherSearchResult {}
    }
}
