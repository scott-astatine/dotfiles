pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import "../components"
import Quickshell
import Quickshell.Hyprland

import "../core"
import "../core/functions"

/**
 * Configs Hyprland
 */
Singleton {
    id: root
    
    signal reloaded()

    readonly property string configuratorScriptPath: Quickshell.shellPath("src/scripts/hyprland/hyprconfigurator.py")
    readonly property string pythonRunnerPath: Quickshell.shellPath("src/scripts/run-python.sh")
    readonly property string shellOverridesPath: FileUtils.trimFileProtocol(`${Directories.config}/hypr/hyprland/shellOverrides/main.lua`)

    function set(key: string, value: var) {
        Quickshell.execDetached(["bash", root.pythonRunnerPath, root.configuratorScriptPath, "--file", root.shellOverridesPath, "--set", key, String(value)])
    }
    
    function setMany(entries: var) {
        let args = ["--file", root.shellOverridesPath]
        for (let key in entries) {
            args.push("--set", key, String(entries[key]))
        }
        Quickshell.execDetached(["bash", root.pythonRunnerPath, root.configuratorScriptPath, ...args])
    }
    
    function reset(key: string) {
        Quickshell.execDetached(["bash", root.pythonRunnerPath, root.configuratorScriptPath, "--file", root.shellOverridesPath, "--reset", key])
    }
    
    function resetMany(keys: list<string>) {
        let args = ["--file", root.shellOverridesPath]
        for (let i = 0; i < keys.length; i++) {
            args.push("--reset", keys[i])
        }
        Quickshell.execDetached(["bash", root.pythonRunnerPath, root.configuratorScriptPath, ...args])
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name == "configreloaded") {
                root.reloaded()
            }
        }
    }
}
