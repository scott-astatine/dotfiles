pragma ComponentBehavior: Bound

import "../../services"
import "../../components"
import "../../core"
import "../../core/models"
import "../../core/functions"
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets

Item {
    id: root

    property var screen: root.QsWindow?.window?.screen ?? null
    readonly property HyprlandMonitor monitor: root.screen ? Hyprland.monitorFor(root.screen) : null
    WorkspaceModel {
        id: wsModel
        monitor: root.monitor
    }
    BarTheme { id: theme }

    property bool superPressAndHeld: false
    property real widgetPadding: 4
    readonly property int slotW: 32
    readonly property int slotH: theme.capsuleHeight
    readonly property int slotGap: 5
    property int activeListIndex: 0

    function syncActiveIndex() {
        if (wsModel.specialWorkspaceActive) {
            activeListIndex = -1;
            return;
        }
        const ids = wsModel.visibleWorkspaceIds || [];
        activeListIndex = ids.indexOf(wsModel.activeWorkspace);
    }

    Component.onCompleted: syncActiveIndex()
    Connections {
        target: wsModel
        function onVisibleWorkspaceIdsChanged() { Qt.callLater(() => root.syncActiveIndex()); }
        function onActiveWorkspaceChanged() {
            Qt.callLater(() => {
                root.syncActiveIndex();
                activePlate.triggerSweep();
            });
        }
        function onSpecialWorkspaceActiveChanged() { Qt.callLater(() => root.syncActiveIndex()); }
    }

    implicitWidth: rowLayout.implicitWidth
    implicitHeight: slotH

    function switchWorkspace(wsId) {
        Hyprland.dispatch(`hl.dsp.focus({workspace = ${wsId}})`);
    }

    function toggleSpecial() {
        Hyprland.dispatch(`hl.dsp.workspace.toggle_special("special")`);
    }

    function placeholderGlyph(wsId) {
        if (wsId === 1 || wsId === 2) return "terminal";
        if (wsId === 3) return "public";
        if (wsId === 4) return "forum";
        return "grid_view";
    }

    function glyphForWindow(win, wsId) {
        const cls = String(win?.class || win?.initialClass || "").toLowerCase();
        if (!cls) return "";
        if (cls.includes("kitty") || cls.includes("alacritty") || cls.includes("foot") || cls.includes("wezterm") || cls.includes("konsole") || cls.includes("terminal"))
            return "terminal";
        if (cls.includes("zen") || cls.includes("firefox") || cls.includes("chromium") || cls.includes("brave") || cls.includes("chrome") || cls.includes("vivaldi"))
            return "public";
        if (cls.includes("discord") || cls.includes("vesktop") || cls.includes("telegram") || cls.includes("slack"))
            return "forum";
        if (cls.includes("code") || cls.includes("zed") || cls.includes("neovide") || cls.includes("cursor"))
            return "code";
        if (cls.includes("mpv") || cls.includes("vlc"))
            return "smart_display";
        if (cls.includes("spotify"))
            return "music_note";
        if (cls.includes("dolphin") || cls.includes("thunar") || cls.includes("nautilus"))
            return "folder";
        if (cls.includes("steam"))
            return "stadia_controller";
        if (cls.includes("obs"))
            return "videocam";
        return "";
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton | Qt.BackButton
        onPressed: mouse => {
            if (mouse.button === Qt.RightButton) {
                GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
            } else if (mouse.button === Qt.BackButton) {
                root.toggleSpecial();
            }
        }
        onWheel: event => {
            if (event.angleDelta.y < 0)
                Hyprland.dispatch(`hl.dsp.focus({workspace = "r+1"})`);
            else if (event.angleDelta.y > 0)
                Hyprland.dispatch(`hl.dsp.focus({workspace = "r-1"})`);
        }
    }

    // Sliding chamfered active highlight pill behind slots
    Item {
        id: activeSlider
        visible: root.activeListIndex >= 0
        x: Math.max(0, root.activeListIndex) * (root.slotW + root.slotGap)
        y: 0
        width: root.slotW
        height: root.slotH
        z: 1

        Behavior on x {
            NumberAnimation {
                duration: 300
                easing.type: Easing.OutBack
                easing.overshoot: 1.15
            }
        }

        // Outer soft accent aura
        HudPillCanvas {
            anchors.fill: parent
            anchors.margins: -2
            chamfer: 5.5
            fillColor: ColorUtils.applyAlpha(theme.accent, 0.22)
            borderColor: ColorUtils.applyAlpha(theme.accent, 0.55)
            sheenOpacity: 0.0
        }

        // Main chamfered bright accent plate
        HudPillCanvas {
            id: activePlate
            anchors.fill: parent
            chamfer: 4.5
            fillColor: theme.accent
            borderColor: ColorUtils.mix("#ffffff", theme.accent, 0.22)
            sheenOpacity: 0.22
        }

        // Crisp HUD target reticle corners around active slot
        Canvas {
            anchors.fill: parent
            anchors.margins: -3
            readonly property color retCol: ColorUtils.mix("#ffffff", theme.accent, 0.35)
            onRetColChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                const w = width;
                const h = height;
                ctx.clearRect(0, 0, w, h);
                ctx.strokeStyle = retCol;
                ctx.lineWidth = 1.2;
                const len = 4.5;
                // TL
                ctx.beginPath(); ctx.moveTo(0, len); ctx.lineTo(0, 0); ctx.lineTo(len, 0); ctx.stroke();
                // TR
                ctx.beginPath(); ctx.moveTo(w - len, 0); ctx.lineTo(w, 0); ctx.lineTo(w, len); ctx.stroke();
                // BL
                ctx.beginPath(); ctx.moveTo(0, h - len); ctx.lineTo(0, h); ctx.lineTo(len, h); ctx.stroke();
                // BR
                ctx.beginPath(); ctx.moveTo(w - len, h); ctx.lineTo(w, h); ctx.lineTo(w, h - len); ctx.stroke();
            }
        }
    }

    RowLayout {
        id: rowLayout
        anchors.centerIn: parent
        spacing: root.slotGap
        z: 2

        Repeater {
            model: wsModel.visibleWorkspaceIds

            delegate: Item {
                id: wsSlot
                required property int modelData
                readonly property int wsId: modelData
                readonly property bool isActive: wsId === wsModel.activeWorkspace && !wsModel.specialWorkspaceActive
                readonly property var win: wsModel.windowByWorkspace[wsId] ?? null
                readonly property bool hasWindow: win !== null && win !== undefined
                readonly property string mappedGlyph: hasWindow ? root.glyphForWindow(win, wsId) : ""
                readonly property string iconSource: (hasWindow && mappedGlyph === "")
                    ? Quickshell.iconPath(AppSearch.guessIcon(win?.class), "application-x-executable")
                    : ""
                readonly property bool showNumber: root.superPressAndHeld

                Layout.alignment: Qt.AlignVCenter
                implicitWidth: root.slotW
                implicitHeight: root.slotH

                HudPillCanvas {
                    anchors.fill: parent
                    visible: !wsSlot.isActive
                    chamfer: 4.5
                    fillColor: wsMouse.containsMouse
                        ? theme.hoverBg
                        : (wsSlot.hasWindow ? theme.pillBg : ColorUtils.applyAlpha(theme.pillBg, 0.36))
                    borderColor: wsMouse.containsMouse
                        ? theme.pillBorderStrong
                        : (wsSlot.hasWindow ? theme.pillBorderStrong : theme.pillBorder)
                    sheenOpacity: wsSlot.hasWindow ? 0.12 : 0.05
                }

                // Clean vector glyph for mapped apps or standby slots 1-4
                MaterialSymbol {
                    visible: !wsSlot.showNumber && (wsSlot.mappedGlyph !== "" || !wsSlot.hasWindow)
                    anchors.centerIn: parent
                    text: wsSlot.hasWindow ? wsSlot.mappedGlyph : root.placeholderGlyph(wsSlot.wsId)
                    iconSize: theme.iconMain
                    fill: (wsSlot.hasWindow || wsSlot.isActive) ? 1 : 0
                    color: wsSlot.isActive
                        ? theme.accentFg
                        : (wsSlot.hasWindow ? theme.textPrimary : theme.textMuted)
                }

                // Desaturated compact icon fallback for unmapped apps
                Item {
                    visible: !wsSlot.showNumber && wsSlot.hasWindow && wsSlot.mappedGlyph === "" && wsSlot.iconSource !== ""
                    anchors.centerIn: parent
                    width: 19
                    height: 19

                    IconImage {
                        id: rawIcon
                        anchors.fill: parent
                        source: wsSlot.iconSource
                        implicitSize: 19
                        visible: false
                    }

                    Desaturate {
                        anchors.fill: parent
                        source: rawIcon
                        desaturation: 0.72
                        opacity: wsSlot.isActive ? 0.96 : 0.88
                    }
                }

                StyledText {
                    visible: wsSlot.showNumber
                    anchors.centerIn: parent
                    text: Config.options?.bar.workspaces.numberMap[wsSlot.wsId - 1] || wsSlot.wsId.toString()
                    font.family: theme.monoFont
                    font.pixelSize: theme.fsMain
                    font.weight: Font.Bold
                    color: wsSlot.isActive ? theme.accentFg : theme.textPrimary
                }

                MouseArea {
                    id: wsMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onPressed: mouse => {
                        if (mouse.button === Qt.LeftButton) {
                            root.switchWorkspace(wsSlot.wsId);
                        } else if (mouse.button === Qt.RightButton) {
                            GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
                        }
                    }
                }
            }
        }

        // Special workspace pill when active
        Item {
            visible: wsModel.specialWorkspaceActive
            Layout.alignment: Qt.AlignVCenter
            implicitHeight: root.slotH
            implicitWidth: specText.implicitWidth + 16

            HudPillCanvas {
                anchors.fill: parent
                chamfer: 4.5
                fillColor: theme.accent
                borderColor: ColorUtils.mix("#ffffff", theme.accent, 0.22)
                sheenOpacity: 0.20
            }

            StyledText {
                id: specText
                anchors.centerIn: parent
                text: wsModel.specialWorkspaceName.toUpperCase()
                font.family: theme.monoFont
                font.pixelSize: theme.fsSmall
                font.weight: Font.Bold
                color: theme.accentFg
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleSpecial()
            }
        }
    }

    Timer {
        id: superPressAndHeldTimer
        interval: (Config?.options.bar.autoHide.showWhenPressingSuper.delay ?? 100)
        repeat: false
        onTriggered: root.superPressAndHeld = true
    }

    Connections {
        target: GlobalStates
        function onSuperDownChanged() {
            if (!Config?.options.bar.autoHide.showWhenPressingSuper.enable) return;
            if (GlobalStates.superDown) superPressAndHeldTimer.restart();
            else {
                superPressAndHeldTimer.stop();
                root.superPressAndHeld = false;
            }
        }
        function onSuperReleaseMightTriggerChanged() {
            superPressAndHeldTimer.stop();
        }
    }
}
