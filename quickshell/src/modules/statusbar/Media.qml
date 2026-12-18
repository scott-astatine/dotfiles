pragma ComponentBehavior: Bound

import "../../core"
import "../../components"
import "../../services"
import "../../core/functions"
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

MouseArea {
    id: root

    BarTheme { id: theme }

    // Same ghost Electron/Wispr MPRIS filter as SidebarRight MediaCard
    readonly property MprisPlayer activePlayer: {
        const act = MprisController.activePlayer;
        if (act && act.trackTitle && act.trackTitle.trim().length > 0) return act;
        const list = MprisController.players;
        if (list) {
            for (let i = 0; i < list.length; i++) {
                const p = list[i];
                if (p && p.trackTitle && p.trackTitle.trim().length > 0) return p;
            }
        }
        return null;
    }
    readonly property bool hasMedia: activePlayer !== null
    readonly property bool isPlaying: activePlayer?.playbackState === MprisPlaybackState.Playing || activePlayer?.isPlaying === true

    property real trackPos: activePlayer?.position ?? 0
    readonly property real trackLen: Math.max(0, activePlayer?.length ?? 0)
    readonly property real trackProgress: trackLen > 0 ? Math.max(0, Math.min(1, trackPos / trackLen)) : -1.0

    property var visualizerPoints: []
    property real _lastCavaMs: 0
    property real _idlePhase: 0
    property bool popupPinned: false

    function triggerSweep() {
        pillBg.triggerSweep();
    }

    visible: hasMedia
    implicitWidth: hasMedia ? pillItem.implicitWidth : 0
    implicitHeight: theme.capsuleHeight
    hoverEnabled: hasMedia
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

    scale: containsMouse ? 1.06 : 1.0
    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack } }

    onEntered: pillBg.triggerSweep()

    onActivePlayerChanged: {
        trackPos = activePlayer?.position ?? 0;
        if (hasMedia) pillBg.triggerSweep();
    }

    onHasMediaChanged: {
        if (!hasMedia) {
            popupPinned = false;
            visualizerPoints = [];
        }
    }

    onPressed: mouse => {
        if (!root.activePlayer) return;
        pillBg.triggerSweep();
        if (mouse.button === Qt.LeftButton) {
            root.activePlayer.togglePlaying();
        } else if (mouse.button === Qt.RightButton) {
            root.activePlayer.next();
        } else if (mouse.button === Qt.MiddleButton) {
            root.activePlayer.previous();
        }
        mouse.accepted = true;
    }

    onWheel: event => {
        if (!root.activePlayer) return;
        pillBg.triggerSweep();
        if (event.angleDelta.y > 0) root.activePlayer.previous();
        else if (event.angleDelta.y < 0) root.activePlayer.next();
    }

    Timer {
        running: root.hasMedia && root.isPlaying && GlobalStates.barOpen
        interval: 900
        repeat: true
        onTriggered: {
            if (root.activePlayer) {
                root.activePlayer.positionChanged();
                root.trackPos = root.activePlayer.position ?? root.trackPos;
            }
        }
    }

    Timer {
        running: root.hasMedia && root.isPlaying && GlobalStates.barOpen
        interval: 55
        repeat: true
        onTriggered: {
            root._idlePhase += 0.28;
            miniSpecCanvas.requestPaint();
        }
    }

    Process {
        id: cavaProc
        running: root.hasMedia && root.isPlaying && GlobalStates.barOpen
        command: ["cava", "-p", `${FileUtils.trimFileProtocol(Directories.scriptPath)}/media/raw_output_config.txt`]
        onRunningChanged: {
            if (!running) {
                root.visualizerPoints = [];
                miniSpecCanvas.requestPaint();
            }
        }
        stdout: SplitParser {
            onRead: data => {
                if (!cavaProc.running) return;
                const now = Date.now();
                if (now - root._lastCavaMs < 33) return;
                root._lastCavaMs = now;
                root.visualizerPoints = data
                    .split(";")
                    .map(p => parseFloat(p.trim()))
                    .filter(p => !isNaN(p));
                miniSpecCanvas.requestPaint();
            }
        }
    }

    Item {
        id: pillItem
        anchors.fill: parent
        implicitWidth: rowLayout.implicitWidth + 14
        implicitHeight: theme.capsuleHeight

        HudPillCanvas {
            id: pillBg
            anchors.fill: parent
            chamfer: 4.5
            fillColor: (root.containsMouse || root.popupPinned) ? theme.hoverBg : theme.pillBg
            borderColor: (root.containsMouse || root.popupPinned || root.isPlaying) ? theme.accent : theme.pillBorder
            sheenOpacity: root.isPlaying ? 0.16 : 0.10
            progress: root.trackProgress
            progressColor: theme.accent
        }

        RowLayout {
            id: rowLayout
            anchors.centerIn: parent
            spacing: 5

            MaterialSymbol {
                text: "music_note"
                iconSize: theme.iconSmall
                fill: 1
                color: root.isPlaying ? theme.accent : theme.textSecondary
                Layout.alignment: Qt.AlignVCenter
                SequentialAnimation on scale {
                    running: root.isPlaying && GlobalStates.barOpen && !GlobalStates.screenLocked
                    loops: Animation.Infinite
                    NumberAnimation { from: 1.0; to: 1.32; duration: 380; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 1.32; to: 1.0; duration: 380; easing.type: Easing.InOutSine }
                }
            }

            // Compact 14-bar bi-directional gradient Cava equalizer (no title clutter)
            Canvas {
                id: miniSpecCanvas
                implicitWidth: 48
                implicitHeight: 18
                Layout.alignment: Qt.AlignVCenter

                readonly property color pri: theme.accent
                readonly property color sec: theme.secondary
                onPriChanged: requestPaint()
                onSecChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d");
                    const w = width;
                    const h = height;
                    ctx.clearRect(0, 0, w, h);
                    if (w <= 0 || h <= 0) return;

                    const pts = root.visualizerPoints || [];
                    const bars = 14;
                    const gap = 1.4;
                    const bw = Math.max(1.5, (w - gap * (bars - 1)) / bars);
                    const midY = h * 0.5;
                    const restProfile = [0.24, 0.50, 0.34, 0.72, 0.88, 0.52, 0.94, 0.64, 0.42, 0.82, 0.56, 0.38, 0.52, 0.26];

                    let hasSignal = false;
                    for (let k = 0; k < pts.length; k++) {
                        if (pts[k] > 8) { hasSignal = true; break; }
                    }

                    for (let i = 0; i < bars; i++) {
                        let val = restProfile[i] * 0.58;
                        if (hasSignal && pts.length > 0) {
                            const idx = Math.floor(i * (pts.length / bars));
                            const norm = Math.min(1.0, Math.max(0.0, (pts[idx] || 0) / 1000.0));
                            val = Math.max(0.22, Math.pow(norm, 0.45));
                        } else if (root.isPlaying) {
                            const env = 0.42 + 0.58 * Math.sin((i / bars) * Math.PI);
                            val = (0.30 + 0.68 * Math.abs(Math.sin(root._idlePhase + i * 0.55))) * env;
                        }

                        const bh = Math.max(2, val * h * 0.96);
                        const y = midY - bh * 0.5;
                        const x = i * (bw + gap);
                        if (root.isPlaying) {
                            const g = ctx.createLinearGradient(x, y, x, y + bh);
                            g.addColorStop(0.0, sec);
                            g.addColorStop(0.5, ColorUtils.mix("#ffffff", pri, 0.28));
                            g.addColorStop(1.0, sec);
                            ctx.fillStyle = g;
                        } else {
                            ctx.fillStyle = ColorUtils.applyAlpha(pri, 0.58);
                        }
                        ctx.fillRect(x, y, bw, bh);
                    }
                }
            }
        }
    }

    BarMediaPopup {
        id: mediaPopup
        hoverTarget: root
        player: root.activePlayer
        visualizerPoints: root.visualizerPoints
        idlePhase: root._idlePhase
        isPlaying: root.isPlaying
        active: root.popupPinned
    }
}
