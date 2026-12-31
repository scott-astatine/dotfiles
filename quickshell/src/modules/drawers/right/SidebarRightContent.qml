pragma ComponentBehavior: Bound

import "../../../services"
import "../../../components"
import "../../../core"
import "../../../core/functions"
import "../../fileExplorer"
import "./volumeMixer"
import QtQuick
import QtQuick.Layouts
import Quickshell

/**
 * Redesigned Cyberpunk Command Center Right Sidebar Content:
 * Four independent floating chamfered glass cards, each wrapped in SidebarBlockStage:
 *   - Staggered 3D perspective unfold + smoky dissolve on open/close
 *   - Lightweight idle Kinetic Signal Sync / RGB Tear glitch bursts when open & un-hovered
 */
Item {
    id: root
    property int sidebarWidth: Appearance.sizes.sidebarWidth
    property bool panelOpen: true
    property bool closing: false

    property bool audioDialogOpen: false
    property bool audioDialogIsSink: true
    property bool cheatsheetOpen: false
    property int focusedLowerPane: 1 // 0 = WorkspaceCard, 1 = AlertsCard
    property int _glitchCycleIdx: 0

    readonly property bool hasMedia: mediaCard.hasMedia
    readonly property int desiredPanelHeight: hasMedia ? 942 : 632
    readonly property bool isInteractiveOverlayActive: audioDialogOpen || cheatsheetOpen || GlobalStates.sessionOpen
    readonly property bool glitchEligible: panelOpen && !closing && !panelHover.hovered && !isInteractiveOverlayActive

    SidebarRightTheme {
        id: theme
    }

    // Track pointer presence across entire sidebar without stealing child mouse/wheel events
    HoverHandler {
        id: panelHover
        onHoveredChanged: {
            if (hovered) {
                root.haltAllGlitches();
            }
        }
    }

    function haltAllGlitches() {
        stageTop.stopGlitch();
        stageMedia.stopGlitch();
        stageWorkspace.stopGlitch();
        stageAlerts.stopGlitch();
    }

    // Frequent ambient RGB tear + scanline sync across blocks strictly while un-hovered
    Timer {
        id: idleGlitchTimer
        interval: Math.max(250, Config.options?.appearance?.animations?.sidebarGlitchInterval ?? 850)
        repeat: true
        running: root.glitchEligible
            && (Config.options?.appearance?.animations?.enabled ?? true)
            && (Config.options?.appearance?.animations?.sidebarGlitchEnabled ?? true)
        onTriggered: {
            const candidates = root.hasMedia
                ? [stageTop, stageMedia, stageWorkspace, stageAlerts]
                : [stageTop, stageWorkspace, stageAlerts];
            const idx = root._glitchCycleIdx % candidates.length;
            root._glitchCycleIdx = (root._glitchCycleIdx + 1) % 1000;
            candidates[idx].triggerGlitch(1.0 + Math.random() * 40.0);
            if (candidates.length > 1 && Math.random() < 0.30) {
                const pairIdx = (idx + 2) % candidates.length;
                candidates[pairIdx].triggerGlitch(41.0 + Math.random() * 40.0);
            }
        }
    }

    function openAudioDialog(isSink) {
        haltAllGlitches();
        audioDialogIsSink = isSink;
        audioDialogOpen = true;
    }

    function openConnectivity(tab) {
        haltAllGlitches();
        GlobalStates.sidebarRightOpen = false;
        if (tab === "bluetooth") {
            GlobalStates.wifiPopupOpen = false;
            GlobalStates.bluetoothPopupOpen = true;
        } else {
            GlobalStates.bluetoothPopupOpen = false;
            GlobalStates.wifiPopupOpen = true;
        }
    }

    function ensureFocus() {
        if (!audioDialogOpen && !GlobalStates.sessionOpen) {
            keyScope.forceActiveFocus();
        }
    }

    Connections {
        target: GlobalStates
        function onSidebarRightOpenChanged() {
            if (GlobalStates.sidebarRightOpen) {
                root.audioDialogOpen = false;
                root.cheatsheetOpen = false;
                Qt.callLater(() => root.ensureFocus());
            } else {
                root.haltAllGlitches();
                root.audioDialogOpen = false;
                root.cheatsheetOpen = false;
            }
        }

        function onSessionOpenChanged() {
            if (GlobalStates.sessionOpen) {
                root.haltAllGlitches();
                root.audioDialogOpen = false;
                root.cheatsheetOpen = false;
                Qt.callLater(() => sessionPowerPopup.focusFirstAction());
            } else {
                Qt.callLater(() => root.ensureFocus());
            }
        }
    }

    Component.onCompleted: Qt.callLater(() => {
        if (GlobalStates.sessionOpen)
            sessionPowerPopup.focusFirstAction();
        else
            root.ensureFocus();
    })

    implicitWidth: sidebarWidth
    implicitHeight: desiredPanelHeight

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: !root.audioDialogOpen

        Keys.onPressed: (event) => {
            if (root.audioDialogOpen) return;

            if (GlobalStates.sessionOpen) {
                if (event.key === Qt.Key_Escape) {
                    GlobalStates.sessionOpen = false;
                    event.accepted = true;
                }
                return;
            }

            const shift = Boolean(event.modifiers & Qt.ShiftModifier);

            if (event.key === Qt.Key_Escape) {
                if (root.cheatsheetOpen) root.cheatsheetOpen = false;
                else GlobalStates.sidebarRightOpen = false;
                event.accepted = true;
            } else if (event.key === Qt.Key_Question || (shift && event.key === Qt.Key_Slash)) {
                root.cheatsheetOpen = !root.cheatsheetOpen;
                event.accepted = true;
            } else if (root.cheatsheetOpen) {
                if (event.key === Qt.Key_Q) {
                    root.cheatsheetOpen = false;
                    event.accepted = true;
                }
            } else if (event.key === Qt.Key_Q && !shift) {
                GlobalStates.sidebarRightOpen = false;
                event.accepted = true;
            } else if (event.key === Qt.Key_W && !shift) {
                root.openConnectivity("wifi");
                event.accepted = true;
            } else if (event.key === Qt.Key_F8 || (event.key === Qt.Key_B && !shift)) {
                root.openConnectivity("bluetooth");
                event.accepted = true;
            } else if (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal) {
                if (Audio.sink?.audio) {
                    Audio.sink.audio.muted = false;
                    Audio.sink.audio.volume = Math.min(1, Audio.sink.audio.volume + 0.05);
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_Minus) {
                if (Audio.sink?.audio) {
                    Audio.sink.audio.volume = Math.max(0, Audio.sink.audio.volume - 0.05);
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_M && shift) {
                Audio.toggleMute();
                event.accepted = true;
            } else if (event.key === Qt.Key_M && !shift) {
                Audio.toggleMicMute();
                event.accepted = true;
            } else if (event.key === Qt.Key_N && !shift) {
                Hyprsunset.toggleTemperature();
                event.accepted = true;
            } else if (event.key === Qt.Key_D && !shift) {
                Notifications.silent = !Notifications.silent;
                event.accepted = true;
            } else if (event.key === Qt.Key_Space && mediaCard.hasMedia) {
                mediaCard.player?.togglePlaying();
                event.accepted = true;
            } else if (event.key === Qt.Key_Comma && mediaCard.hasMedia) {
                mediaCard.player?.previous();
                event.accepted = true;
            } else if (event.key === Qt.Key_Period && mediaCard.hasMedia) {
                mediaCard.player?.next();
                event.accepted = true;
            } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                workspaceCard.cycleTab();
                event.accepted = true;
            } else if (event.key === Qt.Key_1) {
                workspaceCard.currentTab = 0;
                root.focusedLowerPane = 0;
                event.accepted = true;
            } else if (event.key === Qt.Key_2) {
                workspaceCard.currentTab = 1;
                root.focusedLowerPane = 0;
                event.accepted = true;
            } else if (event.key === Qt.Key_3) {
                workspaceCard.currentTab = 2;
                root.focusedLowerPane = 0;
                event.accepted = true;
            } else if (event.key === Qt.Key_H) {
                root.focusedLowerPane = 0;
                event.accepted = true;
            } else if (event.key === Qt.Key_L) {
                root.focusedLowerPane = 1;
                event.accepted = true;
            } else if (event.key === Qt.Key_J || event.key === Qt.Key_Down) {
                if (root.focusedLowerPane === 0) workspaceCard.moveSelection(1);
                else alertsCard.moveSelection(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_K || event.key === Qt.Key_Up) {
                if (root.focusedLowerPane === 0) workspaceCard.moveSelection(-1);
                else alertsCard.moveSelection(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (root.focusedLowerPane === 0) workspaceCard.triggerSelected();
                else alertsCard.invokeSelectedAction();
                event.accepted = true;
            } else if (event.key === Qt.Key_X && shift) {
                alertsCard.clearAll();
                event.accepted = true;
            } else if (event.key === Qt.Key_X && !shift) {
                if (root.focusedLowerPane === 0) workspaceCard.deleteSelected();
                else alertsCard.dismissSelected();
                event.accepted = true;
            } else if (event.key === Qt.Key_A && !shift) {
                root.focusedLowerPane = 0;
                workspaceCard.focusAddTask();
                event.accepted = true;
            }
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // =================================================================
            // BLOCK #1: FLOATING TOP HEADER + TELEMETRY BENTO GRID
            // =================================================================
            SidebarBlockStage {
                id: stageTop
                Layout.fillWidth: true
                Layout.preferredHeight: 276
                Layout.maximumHeight: 280
                theme: theme
                panelOpen: root.panelOpen
                closing: root.closing
                openDelayMs: 0
                closeDelayMs: 135
                tiltYDeg: 22
                tiltXDeg: 8

                ChamferedFrame {
                    id: topDeckFrame
                    anchors.fill: parent
                    theme: theme
                    chamfer: 16
                    borderWidth: 1.4

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        anchors.topMargin: 13
                        anchors.bottomMargin: 14
                        spacing: 10

                        SidebarHeader {
                            Layout.fillWidth: true
                            theme: theme
                            cheatsheetOpen: root.cheatsheetOpen
                            onRequestClose: GlobalStates.sidebarRightOpen = false
                            onToggleCheatsheet: root.cheatsheetOpen = !root.cheatsheetOpen
                        }

                        TelemetryGrid {
                            Layout.fillWidth: true
                            Layout.fillHeight: false
                            theme: theme
                            panelActive: root.panelOpen && !root.closing
                            onOpenConnectivity: (tab) => root.openConnectivity(tab)
                            onOpenAudioDialog: (isSink) => root.openAudioDialog(isSink)
                        }
                    }
                }
            }

            // =================================================================
            // BLOCK #2: FLOATING AUTO-HIDING MEDIA PLAYER (300px)
            // =================================================================
            SidebarBlockStage {
                id: stageMedia
                Layout.fillWidth: true
                Layout.fillHeight: false
                Layout.topMargin: mediaCard.hasMedia ? 10 : 0
                Layout.preferredHeight: mediaCard.hasMedia ? 300 : 0
                Layout.maximumHeight: mediaCard.hasMedia ? 300 : 0
                visible: mediaCard.hasMedia || opacity > 0.01
                theme: theme
                panelOpen: root.panelOpen
                closing: root.closing
                openDelayMs: 55
                closeDelayMs: 90
                tiltYDeg: 26
                tiltXDeg: 4

                MediaCard {
                    id: mediaCard
                    anchors.fill: parent
                    theme: theme
                    sidebarOpen: root.panelOpen && !root.closing
                }
            }

            // =================================================================
            // BLOCKS #3 & #4: FLOATING WORKSPACE & ALERTS SPLIT ROW
            // =================================================================
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.topMargin: 10
                Layout.minimumHeight: 300
                spacing: 10

                SidebarBlockStage {
                    id: stageWorkspace
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    Layout.preferredWidth: 46
                    theme: theme
                    panelOpen: root.panelOpen
                    closing: root.closing
                    openDelayMs: 105
                    closeDelayMs: 45
                    tiltYDeg: 28
                    tiltXDeg: -6

                    WorkspaceCard {
                        id: workspaceCard
                        anchors.fill: parent
                        theme: theme
                        focusedPane: root.focusedLowerPane === 0
                    }
                }

                SidebarBlockStage {
                    id: stageAlerts
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    Layout.preferredWidth: 54
                    theme: theme
                    panelOpen: root.panelOpen
                    closing: root.closing
                    openDelayMs: 155
                    closeDelayMs: 0
                    tiltYDeg: 30
                    tiltXDeg: -8

                    AlertsCard {
                        id: alertsCard
                        anchors.fill: parent
                        theme: theme
                        focusedPane: root.focusedLowerPane === 1
                    }
                }
            }
        }
    }

    // Keybindings Cheatsheet Overlay (? key)
    Rectangle {
        anchors.fill: parent
        radius: 16
        visible: root.cheatsheetOpen
        color: ColorUtils.applyAlpha("#000000", 0.48)

        MouseArea {
            anchors.fill: parent
            onClicked: root.cheatsheetOpen = false
        }

        Item {
            anchors.centerIn: parent
            width: Math.min(parent.width - 64, 520)
            height: Math.min(parent.height - 64, 420)

            MouseArea { anchors.fill: parent }

            ChamferedFrame {
                anchors.fill: parent
                theme: theme
                expandedGlass: true
                chamfer: 14

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        MaterialSymbol {
                            text: "keyboard"
                            iconSize: 18
                            color: theme.accentPrimary
                        }
                        Text {
                            text: "KEYBINDINGS // COMMAND DECK"
                            font.family: theme.monoFont
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            color: theme.textPrimary
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: "Esc / ? Close"
                            font.family: theme.monoFont
                            font.pixelSize: 11
                            color: theme.textMuted
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: theme.dividerColor
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        columns: 2
                        columnSpacing: 16
                        rowSpacing: 8

                        Repeater {
                            model: [
                                { k: "w / Alt+Shift+O", d: "Open Wi-Fi HUD" },
                                { k: "b / F8", d: "Open Bluetooth HUD" },
                                { k: "+ / -", d: "Adjust Audio Volume" },
                                { k: "M / m", d: "Mute Output / Mic" },
                                { k: "n", d: "Toggle Night Light" },
                                { k: "d", d: "Toggle Do Not Disturb" },
                                { k: "Space", d: "Play / Pause Media" },
                                { k: ", / .", d: "Prev / Next Track" },
                                { k: "Tab / 1-3", d: "Switch CAL/TODO/TIMER" },
                                { k: "h / l", d: "Focus Workspace / Alerts" },
                                { k: "j / k", d: "Navigate List / Month" },
                                { k: "Enter", d: "Invoke Alert / Toggle Task" },
                                { k: "x / X", d: "Dismiss Item / Clear All" },
                                { k: "a", d: "Add New Task in TODO" },
                                { k: "RMB Audio", d: "Output / Input Devices" },
                                { k: "Esc / q", d: "Close Right Command Deck" }
                            ]

                            delegate: RowLayout {
                                id: kh
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 8

                                Rectangle {
                                    Layout.preferredWidth: Math.max(66, kLbl.implicitWidth + 12)
                                    Layout.preferredHeight: 22
                                    radius: 4
                                    color: theme.keycapBg
                                    border.width: 1
                                    border.color: theme.keycapBorder
                                    Text {
                                        id: kLbl
                                        anchors.centerIn: parent
                                        text: kh.modelData.k
                                        font.family: theme.monoFont
                                        font.pixelSize: 11
                                        font.weight: Font.Bold
                                        color: theme.accentPrimary
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: kh.modelData.d
                                    font.family: theme.uiFont
                                    font.pixelSize: 12
                                    color: theme.textSecondary
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    PowerDialog {
        id: sessionPowerPopup
        anchors.fill: parent
        theme: theme
        shown: root.panelOpen && GlobalStates.sessionOpen
        backdropSource: keyScope
        onDismiss: {
            GlobalStates.sessionOpen = false;
            root.ensureFocus();
        }
    }

    // Audio Output / Input Device & Stream Mixer Dialog (RMB on AUDIO/MIC, no vapor anim)
    AudioDevicePopup {
        id: audioPopup
        anchors.fill: parent
        theme: theme
        shown: root.audioDialogOpen
        isSink: root.audioDialogIsSink
        onDismiss: {
            root.audioDialogOpen = false;
            root.ensureFocus();
        }
    }
}
