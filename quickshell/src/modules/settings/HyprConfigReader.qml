pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Live parser for ~/.config/hypr/keybindings.lua and ~/.config/hypr/hyprland.lua
 * so the Settings Keybindings & Autostart tabs always reflect actual user configs.
 */
Item {
    id: root

    property var keybindings: []      // [{ category, keys, action, flags }]
    property var autostartApps: []    // [{ command, source, optional, workspace, installed }]
    property var _binaryStatus: ({})  // binName -> bool

    readonly property string keybindsPath: FileUtils.trimFileProtocol(`${Directories.config}/hypr/keybindings.lua`)
    readonly property string hyprlandPath: FileUtils.trimFileProtocol(`${Directories.config}/hypr/hyprland.lua`)

    function reload() {
        keybindsView.reload();
        hyprlandView.reload();
    }

    function _resolveLuaVars(expr, vars) {
        let out = expr.trim();
        // Expand simple concatenations like mainMod .. " + Q" or hyprbrightctl .. " +"
        const parts = out.split(/\s*\.\.\s*/);
        const resolved = parts.map(p => {
            const s = p.trim();
            if ((s.startsWith('"') && s.endsWith('"')) || (s.startsWith("'") && s.endsWith("'")))
                return s.slice(1, -1);
            if (s.startsWith("[[") && s.endsWith("]]"))
                return s.slice(2, -2);
            if (vars[s] !== undefined)
                return vars[s];
            return s;
        });
        return resolved.join("");
    }

    function _parseKeybindings(rawText) {
        const lines = (rawText || "").split("\n");
        const vars = {};
        const parsed = [];
        let currentCat = "General";

        // Strip block whitespace & normalize multiline hl.bind(...) calls
        const statements = [];
        let accum = "";
        let parenDepth = 0;
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];
            const trimmed = line.trim();
            if (parenDepth === 0) {
                const catMatch = trimmed.match(/^--\s+(.+)$/);
                if (catMatch && !trimmed.startsWith("----")) {
                    currentCat = catMatch[1].replace(/:.*$/, "").trim();
                    continue;
                }
                const varMatch = trimmed.match(/^local\s+([A-Za-z_]\w*)\s*=\s*(.+)$/);
                if (varMatch) {
                    let val = varMatch[2].trim();
                    if (val.includes('os.getenv("HOME")'))
                        val = val.replace(/os\.getenv\("HOME"\)/g, "~");
                    vars[varMatch[1]] = _resolveLuaVars(val, vars);
                    continue;
                }
                if (trimmed.startsWith("hl.bind(")) {
                    accum = trimmed;
                } else if (trimmed.startsWith("for i = 1, 10 do")) {
                    statements.push({
                        preParsed: {
                            category: "Workspaces",
                            keys: `${vars.mainMod || "MOD"} + 1..0`,
                            action: "Focus workspace 1..10",
                            flags: "loop"
                        }
                    });
                    statements.push({
                        preParsed: {
                            category: "Workspaces",
                            keys: `${vars.mainMod || "MOD"} + SHIFT + 1..0`,
                            action: "Move active window to workspace 1..10",
                            flags: "loop"
                        }
                    });
                    // Skip until `end`
                    while (i + 1 < lines.length && lines[i + 1].trim() !== "end") i++;
                    continue;
                } else {
                    continue;
                }
            } else {
                accum += " " + trimmed;
            }

            // Count parens outside quotes
            let depth = 0;
            for (let c = 0; c < accum.length; c++) {
                if (accum[c] === "(") depth++;
                else if (accum[c] === ")") depth--;
            }
            parenDepth = depth;
            if (parenDepth <= 0 && accum) {
                statements.push({ cat: currentCat, stmt: accum });
                accum = "";
                parenDepth = 0;
            }
        }

        for (let s = 0; s < statements.length; s++) {
            if (statements[s].preParsed) {
                parsed.push(statements[s].preParsed);
                continue;
            }
            const st = statements[s].stmt;
            const innerMatch = st.match(/^hl\.bind\((.*)\)$/);
            if (!innerMatch) continue;
            const inner = innerMatch[1];

            // Split top-level comma args cleanly
            const args = [];
            let cur = "";
            let d = 0;
            let inQuote = "";
            for (let i = 0; i < inner.length; i++) {
                const ch = inner[i];
                if (inQuote) {
                    cur += ch;
                    if (ch === inQuote && inner[i - 1] !== "\\") inQuote = "";
                } else {
                    if (ch === '"' || ch === "'") inQuote = ch;
                    else if (ch === "(" || ch === "{") d++;
                    else if (ch === ")" || ch === "}") d--;
                    else if (ch === "," && d === 0) {
                        args.push(cur.trim());
                        cur = "";
                        continue;
                    }
                    cur += ch;
                }
            }
            if (cur.trim()) args.push(cur.trim());

            const keyLabel = _resolveLuaVars(args[0] || "", vars);
            let actRaw = (args[1] || "").trim();
            let actDesc = actRaw;
            const execM = actRaw.match(/^hl\.dsp\.exec_cmd\((.+)\)$/);
            if (execM) {
                actDesc = _resolveLuaVars(execM[1], vars);
            } else {
                actDesc = actRaw
                    .replace(/^hl\.dsp\./, "")
                    .replace(/\(\s*\{\s*([^}]*)\s*\}\s*\)/, " ($1)")
                    .replace(/\(\s*\)/g, "");
            }

            const flags = (args[2] || "").replace(/[{}]/g, "").trim();
            parsed.push({
                category: statements[s].cat,
                keys: keyLabel,
                action: actDesc,
                flags: flags
            });
        }
        root.keybindings = parsed;
    }

    function _extractBinary(cmd) {
        let s = cmd.trim().replace(/^env\s+([A-Za-z0-9_]+=[^\s]+\s+)*/, "");
        if (s.startsWith("systemctl") || s.startsWith("gsettings") || s.startsWith("if "))
            return "";
        const tok = s.split(/\s+/)[0] || "";
        return tok.replace(/^["']|["']$/g, "");
    }

    function _parseAutostart(rawText) {
        const lines = (rawText || "").split("\n");
        const items = [];
        let inStartBlock = false;
        let braceDepth = 0;

        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            if (line.startsWith("--")) continue;

            if (line.match(/hl\.on\(\s*["']hyprland\.start["']/)) {
                inStartBlock = true;
                braceDepth = 1;
                continue;
            }
            if (inStartBlock) {
                if (line === "end)") {
                    inStartBlock = false;
                    continue;
                }
                const execMatch = line.match(/hl\.exec_cmd\(\s*(.+)\s*\)$/);
                if (execMatch) {
                    let arg = execMatch[1].trim();
                    let workspace = "";
                    const wsMatch = arg.match(/,\s*\{\s*workspace\s*=\s*["']([^"']+)["']\s*\}\s*$/);
                    if (wsMatch) {
                        workspace = wsMatch[1];
                        arg = arg.slice(0, wsMatch.index).trim();
                    }
                    let cmd = arg.replace(/^["']|["']$/g, "");
                    const optional = cmd.includes("if [") || cmd.includes("wispr-flow") || cmd.includes(".. wf ..");
                    if (cmd.includes("wispr-flow") || cmd.includes(".. wf .."))
                        cmd = "~/.config/wispr-flow/hyprland-autostart";
                    const bin = _extractBinary(cmd);
                    items.push({
                        command: cmd,
                        workspace: workspace,
                        optional: optional,
                        binary: bin
                    });
                }
            }
        }
        root.autostartApps = items;
        _probeBinaries(items);
    }

    function _probeBinaries(items) {
        const bins = [];
        for (let i = 0; i < items.length; i++) {
            const b = items[i].binary;
            if (b && !bins.includes(b))
                bins.push(b);
        }
        if (bins.length === 0) return;
        const script = bins.map(b => {
            const esc = b.replace(/'/g, "'\\''");
            return `b='${esc}'; p=\"\${b/#\\~/$HOME}\"; if command -v \"$p\" >/dev/null 2>&1 || [ -x \"$p\" ]; then echo \"1:$b\"; else echo \"0:$b\"; fi`;
        }).join("; ");
        binProbeProc.command = ["bash", "-c", script];
        binProbeProc.running = true;
    }

    Process {
        id: binProbeProc
        stdout: StdioCollector {
            onStreamFinished: {
                const map = {};
                const rows = text.trim().split("\n");
                for (let i = 0; i < rows.length; i++) {
                    const idx = rows[i].indexOf(":");
                    if (idx > 0)
                        map[rows[i].slice(idx + 1)] = rows[i].slice(0, idx) === "1";
                }
                root._binaryStatus = map;
            }
        }
    }

    FileView {
        id: keybindsView
        path: Qt.resolvedUrl(root.keybindsPath)
        onLoaded: root._parseKeybindings(keybindsView.text())
    }

    FileView {
        id: hyprlandView
        path: Qt.resolvedUrl(root.hyprlandPath)
        onLoaded: root._parseAutostart(hyprlandView.text())
    }

    Component.onCompleted: reload()
}
