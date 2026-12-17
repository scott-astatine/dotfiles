pragma ComponentBehavior: Bound

import "../../../core"
import "../../../core/functions"
import "../../../components"
import "../../../services"
import "../../fileExplorer"
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

/**
 * Auto-hiding Media Control Card:
 * Collapses cleanly when no MPRIS player is available.
 * Fixes metadata flush-left alignment, renders 52 symmetrical cava equalizer bars,
 * dashed seekbar remainder, and solid accent center Play/Pause button.
 */
Item {
    id: root
    required property var theme
    required property bool sidebarOpen

    // Ignore ghost Electron/Wispr MPRIS handles without an actual trackTitle
    readonly property var player: {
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
    readonly property bool hasMedia: player !== null
    readonly property bool isPlaying: player?.playbackState === MprisPlaybackState.Playing || player?.isPlaying === true

    readonly property string trackTitle: (player?.trackTitle && player.trackTitle.length > 0)
        ? player.trackTitle
        : Translation.tr("Unknown Title")
    readonly property string trackSub: {
        const artist = player?.trackArtist || "";
        const album = player?.trackAlbum || "";
        if (artist && album) return `${artist} // ${album}`;
        if (artist) return artist;
        if (album) return album;
        return Translation.tr("Active Media");
    }
    readonly property string artUrl: MprisController.activeTrack?.artUrl ?? player?.trackArtUrl ?? ""

    property real currentPos: player?.position ?? 0
    readonly property real totalLen: Math.max(0, player?.length ?? 0)
    property var visualizerPoints: []
    property real _lastCavaMs: 0
    property real _idlePhase: 0

    visible: hasMedia || opacity > 0.01
    opacity: hasMedia ? 1.0 : 0.0
    Layout.preferredHeight: hasMedia ? 300 : 0
    Layout.maximumHeight: hasMedia ? 300 : 0
    clip: true

    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    Behavior on Layout.preferredHeight { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    onPlayerChanged: currentPos = player?.position ?? 0
    onCurrentPosChanged: seekCanvas.requestPaint()
    onTotalLenChanged: seekCanvas.requestPaint()

    onIsPlayingChanged: {
        if (!isPlaying) {
            visualizerPoints = [];
            specCanvas.requestPaint();
        }
    }

    function formatTime(secs) {
        const s = Math.max(0, Math.floor(secs || 0));
        const h = Math.floor(s / 3600);
        const m = Math.floor((s % 3600) / 60);
        const rem = s % 60;
        const mm = m < 10 ? "0" + m : "" + m;
        const ss = rem < 10 ? "0" + rem : "" + rem;
        return h > 0 ? `${h}:${mm}:${ss}` : `${mm}:${ss}`;
    }

    Timer {
        interval: 500
        repeat: true
        running: root.sidebarOpen && root.hasMedia && root.isPlaying
        onTriggered: {
            if (root.player && !seekMouse.pressed) {
                root.player.positionChanged();
                root.currentPos = root.player.position ?? root.currentPos;
            }
        }
    }

    // Subtle organic wave tick only while playing + sidebar open if cava hasn't emitted loud sound
    Timer {
        interval: 60
        repeat: true
        running: root.sidebarOpen && root.hasMedia && root.isPlaying
        onTriggered: {
            root._idlePhase += 0.24;
            specCanvas.requestPaint();
        }
    }

    // Lazy Cava spectrum process
    Process {
        id: cavaProc
        running: root.sidebarOpen && root.hasMedia && root.isPlaying
        command: ["cava", "-p", `${FileUtils.trimFileProtocol(Directories.scriptPath)}/media/raw_output_config.txt`]
        onRunningChanged: {
            if (!running) {
                root.visualizerPoints = [];
                specCanvas.requestPaint();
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
                specCanvas.requestPaint();
            }
        }
    }

    ChamferedFrame {
        anchors.fill: parent
        theme: root.theme
        chamfer: 14
        borderWidth: 1.4

        RowLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 16

            // Square Album Artwork Tile (+1.5x scaled with true rounded-corner OpacityMask)
            Rectangle {
                id: artCard
                Layout.preferredWidth: 248
                Layout.preferredHeight: 248
                radius: 10
                color: root.theme.floatingBg

                Image {
                    id: coverImage
                    anchors.fill: parent
                    anchors.margins: 1
                    source: root.artUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                    visible: status === Image.Ready && root.artUrl !== ""

                    layer.enabled: true
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: coverImage.width
                            height: coverImage.height
                            radius: 9
                        }
                    }
                }

                // Crisp top border ring over masked image corners
                Rectangle {
                    anchors.fill: parent
                    radius: 10
                    color: "transparent"
                    border.width: 1
                    border.color: artHover.containsMouse
                        ? root.theme.accentPrimary
                        : ColorUtils.applyAlpha(root.theme.accentPrimary, 0.45)
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    visible: root.artUrl === "" || coverImage.status !== Image.Ready
                    text: "music_note"
                    iconSize: 54
                    color: root.theme.accentPrimary
                }

                MouseArea {
                    id: artHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { if (root.player?.raise) root.player.raise(); }
                }
            }

            // Right Side: Title, Artist (flush-left), Equalizer, Dotted Seekbar, Transport
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 6

                // Directly placed left-aligned metadata labels
                Text {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignLeft
                    horizontalAlignment: Text.AlignLeft
                    text: root.trackTitle
                    font.family: root.theme.uiFont
                    font.pixelSize: 16
                    font.weight: Font.Bold
                    color: root.theme.textPrimary
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignLeft
                    Layout.topMargin: -4
                    horizontalAlignment: Text.AlignLeft
                    text: root.trackSub
                    font.family: root.theme.monoFont
                    font.pixelSize: 12
                    color: root.theme.textSecondary
                    elide: Text.ElideRight
                }

                // Symmetrical Bi-Directional Spectrum Equalizer
                Canvas {
                    id: specCanvas
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 108

                    readonly property color colPri: root.theme.accentPrimary
                    readonly property color colSec: root.theme.accentSecondary
                    onColPriChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()

                    onPaint: {
                        const ctx = getContext("2d");
                        const w = width;
                        const h = height;
                        ctx.clearRect(0, 0, w, h);
                        if (w <= 0 || h <= 0) return;

                        const pts = root.visualizerPoints;
                        const bars = 52;
                        const gap = 3.0;
                        const bw = Math.max(2, (w - gap * (bars - 1)) / bars);
                        const midY = h * 0.5;

                        // Faint midline rule
                        ctx.fillStyle = Qt.rgba(colPri.r, colPri.g, colPri.b, 0.16);
                        ctx.fillRect(0, midY - 0.5, w, 1);

                        let hasSignal = false;
                        if (pts && pts.length > 0) {
                            for (let k = 0; k < pts.length; k++) {
                                if (pts[k] > 8) { hasSignal = true; break; }
                            }
                        }

                        for (let i = 0; i < bars; i++) {
                            let val = 0.05;
                            if (hasSignal && pts.length > 0) {
                                const idx = Math.floor(i * (pts.length / bars));
                                const norm = Math.min(1.0, Math.max(0.0, (pts[idx] || 0) / 1000.0));
                                val = Math.max(0.06, Math.pow(norm, 0.58));
                            } else if (root.isPlaying) {
                                // Gentle organic wave envelope if track is quiet/muted
                                const env = 0.38 + 0.62 * Math.sin((i / bars) * Math.PI);
                                val = (0.20 + 0.42 * Math.abs(Math.sin(root._idlePhase + i * 0.42))) * env;
                            } else {
                                const env = 0.4 + 0.6 * Math.sin((i / bars) * Math.PI);
                                val = 0.08 * env;
                            }

                            const barH = Math.max(3, val * h * 0.90);
                            const topY = midY - barH * 0.5;
                            const x = i * (bw + gap);

                            const grad = ctx.createLinearGradient(x, topY, x, topY + barH);
                            grad.addColorStop(0.0, Qt.rgba(colSec.r, colSec.g, colSec.b, 0.72));
                            grad.addColorStop(0.5, Qt.rgba(colPri.r, colPri.g, colPri.b, 0.96));
                            grad.addColorStop(1.0, Qt.rgba(colSec.r, colSec.g, colSec.b, 0.62));
                            ctx.fillStyle = grad;
                            ctx.fillRect(x, topY, bw, barH);
                        }
                    }
                }

                // Bracketed Dotted Seekbar: MM:SS [ ━━━━● - - - - ] MM:SS
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: root.formatTime(root.currentPos)
                        font.family: root.theme.monoFont
                        font.pixelSize: 11
                        color: root.theme.textSecondary
                    }

                    Text {
                        text: "["
                        font.family: root.theme.monoFont
                        font.pixelSize: 13
                        color: root.theme.textMuted
                    }

                    Item {
                        id: seekTrack
                        Layout.fillWidth: true
                        Layout.preferredHeight: 16

                        readonly property real progress: root.totalLen > 0
                            ? Math.max(0, Math.min(1, root.currentPos / root.totalLen))
                            : 0

                        Canvas {
                            id: seekCanvas
                            anchors.fill: parent
                            onWidthChanged: requestPaint()
                            onPaint: {
                                const ctx = getContext("2d");
                                const w = width;
                                const h = height;
                                ctx.clearRect(0, 0, w, h);
                                if (w <= 0) return;
                                const cy = h * 0.5;
                                const thumbX = Math.max(5, Math.min(w - 5, w * seekTrack.progress));

                                // Solid played segment left of thumb
                                ctx.strokeStyle = root.theme.accentPrimary;
                                ctx.lineWidth = 2.4;
                                ctx.beginPath();
                                ctx.moveTo(0, cy);
                                ctx.lineTo(thumbX, cy);
                                ctx.stroke();

                                // Dotted / dashed unplayed track right of thumb
                                ctx.strokeStyle = Qt.rgba(root.theme.textMuted.r, root.theme.textMuted.g, root.theme.textMuted.b, 0.55);
                                ctx.lineWidth = 2.0;
                                ctx.setLineDash([4, 4]);
                                ctx.beginPath();
                                ctx.moveTo(thumbX + 4, cy);
                                ctx.lineTo(w, cy);
                                ctx.stroke();
                                ctx.setLineDash([]);
                            }
                        }

                        // Glowing thumb handle
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.max(0, Math.min(parent.width - width, parent.width * parent.progress - width / 2))
                            width: 11
                            height: 11
                            radius: 5.5
                            color: root.theme.accentPrimary
                            border.width: 2
                            border.color: root.theme.accentForeground
                        }

                        MouseArea {
                            id: seekMouse
                            anchors.fill: parent
                            enabled: Boolean(root.player?.canSeek) && root.totalLen > 0
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            function seekTo(mx) {
                                if (!root.player || root.totalLen <= 0) return;
                                const ratio = Math.max(0, Math.min(1, mx / width));
                                root.currentPos = ratio * root.totalLen;
                                root.player.position = root.currentPos;
                                seekCanvas.requestPaint();
                            }
                            onPressed: (mouse) => seekTo(mouse.x)
                            onPositionChanged: (mouse) => { if (pressed) seekTo(mouse.x); }
                        }
                    }

                    Text {
                        text: "]"
                        font.family: root.theme.monoFont
                        font.pixelSize: 13
                        color: root.theme.textMuted
                    }

                    Text {
                        text: root.formatTime(root.totalLen)
                        font.family: root.theme.monoFont
                        font.pixelSize: 11
                        color: root.theme.textSecondary
                    }
                }

                // 5 Transport Controls with Solid Accent Center Button
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    TransportBtn {
                        theme: root.theme
                        iconName: "skip_previous"
                        enabled: Boolean(root.player?.canGoPrevious)
                        onTriggered: root.player?.previous()
                    }

                    TransportBtn {
                        theme: root.theme
                        iconName: "fast_rewind"
                        enabled: Boolean(root.player?.canSeek) && root.totalLen > 0
                        onTriggered: {
                            if (root.player) {
                                root.player.position = Math.max(0, (root.player.position || 0) - 10);
                                root.currentPos = root.player.position;
                            }
                        }
                    }

                    // Solid accent Play / Pause center button matching reference
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30
                        radius: 6
                        color: playMouse.containsMouse
                            ? Qt.lighter(root.theme.accentPrimary, 1.08)
                            : root.theme.accentPrimary
                        border.width: 1
                        border.color: root.theme.accentPrimary

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: root.isPlaying ? "pause" : "play_arrow"
                            fill: 1
                            iconSize: 20
                            color: root.theme.accentForeground
                        }

                        MouseArea {
                            id: playMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            enabled: Boolean(root.player?.canControl)
                            onClicked: root.player?.togglePlaying()
                        }
                    }

                    TransportBtn {
                        theme: root.theme
                        iconName: "fast_forward"
                        enabled: Boolean(root.player?.canSeek) && root.totalLen > 0
                        onTriggered: {
                            if (root.player) {
                                root.player.position = Math.min(root.totalLen, (root.player.position || 0) + 10);
                                root.currentPos = root.player.position;
                            }
                        }
                    }

                    TransportBtn {
                        theme: root.theme
                        iconName: "skip_next"
                        enabled: Boolean(root.player?.canGoNext)
                        onTriggered: root.player?.next()
                    }
                }
            }
        }
    }

    component TransportBtn: Rectangle {
        id: tBtn
        required property var theme
        required property string iconName
        signal triggered()

        Layout.fillWidth: true
        Layout.preferredHeight: 30
        radius: 6
        opacity: enabled ? 1.0 : 0.42
        color: tMouse.containsMouse ? root.theme.hoverRowBg : root.theme.floatingBg
        border.width: 1
        border.color: tMouse.containsMouse
            ? ColorUtils.applyAlpha(root.theme.accentPrimary, 0.58)
            : ColorUtils.applyAlpha(root.theme.accentPrimary, 0.25)

        MaterialSymbol {
            anchors.centerIn: parent
            text: tBtn.iconName
            fill: 1
            iconSize: 18
            color: tMouse.containsMouse ? root.theme.accentPrimary : root.theme.textPrimary
        }

        MouseArea {
            id: tMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: tBtn.enabled
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: tBtn.triggered()
        }
    }
}
