pragma ComponentBehavior: Bound

import QtQuick
import "../../components"
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../services"
import ".." as C

NestableObject {
    id: root

    required property HyprlandMonitor monitor
    readonly property var liveMonitorData: HyprlandData.monitors.find(m => m.id === monitor?.id)
    readonly property Toplevel activeWindow: ToplevelManager.activeToplevel
    readonly property int activeWorkspace: monitor?.activeWorkspace?.id ?? 1
    readonly property bool currentWorkspaceNotFake: activeWindow?.activated ?? false
    readonly property int fakeWorkspace: currentWorkspaceNotFake ? -9999 : activeWorkspace
    readonly property int shownCount: C.Config.options.bar.workspaces.shown
    readonly property int group: Math.floor((activeWorkspace - 1) / shownCount)
    readonly property var specialWorkspace: liveMonitorData?.specialWorkspace
    readonly property string specialWorkspaceName: specialWorkspace?.name.replace("special:", "") ?? ""
    readonly property bool specialWorkspaceActive: specialWorkspaceName !== ""

    property list<bool> occupied: []
    property var visibleWorkspaceIds: [1, 2, 3, 4]
    property var windowByWorkspace: ({})
    property var occupiedByWorkspace: ({})

    function getWorkspaceId(group, index) {
        return group * root.shownCount + index + 1;
    }
    function getWorkspaceIdAt(index) {
        return root.getWorkspaceId(root.group, index);
    }

    function updateWorkspaceOccupied() {
        const occArr = Array.from({ length: root.shownCount }, (_, i) => {
            const wsId = getWorkspaceId(root.group, i);
            return Hyprland.workspaces.values.some(ws => ws.id === wsId);
        });
        root.occupied = occArr;

        const occMap = {};
        const winMap = {};
        const idsSet = { 1: true, 2: true, 3: true, 4: true };

        const wsList = Hyprland.workspaces.values || [];
        for (let i = 0; i < wsList.length; i++) {
            const ws = wsList[i];
            if (!ws || ws.id <= 0) continue;
            occMap[ws.id] = true;
            idsSet[ws.id] = true;
        }
        if (root.activeWorkspace > 0) {
            idsSet[root.activeWorkspace] = true;
        }

        const sortedIds = Object.keys(idsSet).map(k => parseInt(k, 10)).filter(n => !isNaN(n) && n > 0).sort((a, b) => a - b);
        for (let i = 0; i < sortedIds.length; i++) {
            const id = sortedIds[i];
            const big = HyprlandData.biggestWindowForWorkspace(id);
            winMap[id] = big || null;
        }

        root.occupiedByWorkspace = occMap;
        root.windowByWorkspace = winMap;
        root.visibleWorkspaceIds = sortedIds;
    }

    Component.onCompleted: updateWorkspaceOccupied()
    Connections {
        target: Hyprland.workspaces
        function onValuesChanged() { root.updateWorkspaceOccupied(); }
    }
    Connections {
        target: HyprlandData
        function onWindowListChanged() { root.updateWorkspaceOccupied(); }
    }
    Connections {
        target: Hyprland
        function onFocusedWorkspaceChanged() { root.updateWorkspaceOccupied(); }
    }
    onActiveWorkspaceChanged: updateWorkspaceOccupied()
    onGroupChanged: updateWorkspaceOccupied()
}
