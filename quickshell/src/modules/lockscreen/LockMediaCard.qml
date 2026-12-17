pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import "../../components"
import "../../services"
import "../fileExplorer"
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

/**
 * Lock Screen Bottom-Right Now Playing HUD Card:
 *   - Auto-hides completely when no MPRIS player is active
 *   - Rounded OpacityMask cover art, track title & Artist // Album
 *   - 52-bar bi-directional Cava visualizer running strictly while locked & playing
 *   - Bracketed dashed seekbar + 7 transport/shuffle/repeat controls
 */
Item {
    id: root
    required property var theme
    required property bool lockActive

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
        : Translation.tr("Unknown Track")
    readonly property string trackSub: {
        const artist = player?.trackArtist || "";
        const album = player?.trackAlbum || "";
        if (artist && album) return `${artist} // ${album}`;
        if (artist) return artist;
        if (album) return album;
        return player?.identity || Translation.tr("MPRIS Stream");
    }
    readonly property string artUrl: MprisController.activeTrack?.artUrl ?? player?.trackArtUrl ?? ""

    property real currentPos: player?.position ?? 0
    readonly property real totalLen: Math.max(0, player?.length ?? 0)
    property var visualizerPoints: []
    property real _lastCavaMs: 0
    property real _idlePhase: 0

    visible: hasMedia
    implicitWidth: 918
    implicitHeight: 364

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
        running: root.lockActive && root.hasMedia && root.isPlaying
        onTriggered: {
            if (root.player && !seekMouse.pressed) {
                root.player.positionChanged();
                root.currentPos = root.player.position ?? root.currentPos;
            }
        }
    }

    Timer {
        interval: 60
        repeat: true
        running: root.lockActive && root.hasMedia && root.isPlaying
        onTriggered: {
            root._idlePhase += 0.24;
            specCanvas.requestPaint();
        }
    }

    Process {
        id: cavaProc
        running: root.lockActive && root.hasMedia && root.isPlaying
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

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 22
            spacing: 14

            // Top Card Bar: Equalizer glyph + NOW PLAYING // MPRIS PLAYER
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                MaterialSymbol {
                    text: "graphic_eq"
                    iconSize: 18
                    color: root.theme.accentPrimary
                }

                Text {
                    text: "NOW PLAYING // MPRIS PLAYER"
                    font.family: root.theme.monoFont
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    font.letterSpacing: 0.9
                    color: root.theme.textSecondary
                }

                Item { Layout.fillWidth: true }

                Text {
                    visible: Boolean(root.player?.identity)
                    text: (root.player?.identity ?? "").toUpperCase()
                    font.family: root.theme.monoFont
                    font.pixelSize: 12
                    color: root.theme.textMuted
                }
            }

            // Main Media Row: Cover Art Left | Metadata + Spectrum + Seekbar + Controls Right
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 20

                // Clipped Square Album Art Container (scaled cleanly for 1.7x card)
                Rectangle {
                    id: artBox
                    Layout.preferredWidth: 262
                    Layout.preferredHeight: 262
                    radius: 10
                    color: root.theme.floatingBg

                    Image {
                        id: coverImg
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
                                width: coverImg.width
                                height: coverImg.height
                                radius: 9
                            }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: "transparent"
                        border.width: 1.2
                        border.color: ColorUtils.applyAlpha(root.theme.accentPrimary, 0.44)
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: root.artUrl === "" || coverImg.status !== Image.Ready
                        text: "music_note"
                        iconSize: 64
                        color: root.theme.accentPrimary
                    }
                }

                // Right Track Controls Stack
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignLeft
                        horizontalAlignment: Text.AlignLeft
                        text: root.trackTitle
                        font.family: root.theme.uiFont
                        font.pixelSize: 21
                        font.weight: Font.Bold
                        color: root.theme.textPrimary
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignLeft
                        Layout.topMargin: -2
                        horizontalAlignment: Text.AlignLeft
                        text: root.trackSub
                        font.family: root.theme.monoFont
                        font.pixelSize: 13
                        color: root.theme.textSecondary
                        elide: Text.ElideRight
                    }

                    // 64-bar Symmetrical Bi-Directional Equalizer
                    Canvas {
                        id: specCanvas
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: 112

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
                            const bars = 64;
                            const gap = 3.5;
                            const bw = Math.max(2, (w - gap * (bars - 1)) / bars);
                            const midY = h * 0.5;

                            ctx.fillStyle = Qt.rgba(colPri.r, colPri.g, colPri.b, 0.16);
                            ctx.fillRect(0, midY - 0.5, w, 1);

                            let hasSignal = false;
                            if (pts && pts.length > 0) {
                                for (let k = 0; k < pts.length; k++) {
                                    if (pts[k] > 8) { hasSignal = true; break; }
                                }
                            }

                            for (let i = 0; i < bars; i++) {
                                let val = 0.06;
                                if (hasSignal && pts.length > 0) {
                                    const idx = Math.floor(i * (pts.length / bars));
                                    const norm = Math.min(1.0, Math.max(0.0, (pts[idx] || 0) / 1000.0));
                                    val = Math.max(0.06, Math.pow(norm, 0.58));
                                } else if (root.isPlaying) {
                                    const env = 0.38 + 0.62 * Math.sin((i / bars) * Math.PI);
                                    val = (0.18 + 0.36 * Math.abs(Math.sin(root._idlePhase + i * 0.42))) * env;
                                } else {
                                    const env = 0.38 + 0.62 * Math.sin((i / bars) * Math.PI);
                                    val = 0.08 * env;
                                }

                                const barH = Math.max(3, val * h * 0.88);
                                const topY = midY - barH * 0.5;
                                const x = i * (bw + gap);

                                const grad = ctx.createLinearGradient(x, topY, x, topY + barH);
                                grad.addColorStop(0.0, Qt.rgba(colSec.r, colSec.g, colSec.b, 0.72));
                                grad.addColorStop(0.5, Qt.rgba(colPri.r, colPri.g, colPri.b, 0.95));
                                grad.addColorStop(1.0, Qt.rgba(colSec.r, colSec.g, colSec.b, 0.62));
                                ctx.fillStyle = grad;
                                ctx.fillRect(x, topY, bw, barH);
                            }
                        }
                    }

                    // Seekbar Row: MM:SS [ ━━━━● - - - ] MM:SS
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: root.formatTime(root.currentPos)
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                            color: root.theme.textSecondary
                        }

                        Text {
                            text: "["
                            font.family: root.theme.monoFont
                            font.pixelSize: 12
                            color: root.theme.textMuted
                        }

                        Item {
                            id: seekTrack
                            Layout.fillWidth: true
                            Layout.preferredHeight: 14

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

                                    ctx.strokeStyle = root.theme.accentPrimary;
                                    ctx.lineWidth = 2.2;
                                    ctx.beginPath();
                                    ctx.moveTo(0, cy);
                                    ctx.lineTo(thumbX, cy);
                                    ctx.stroke();

                                    ctx.strokeStyle = Qt.rgba(root.theme.textMuted.r, root.theme.textMuted.g, root.theme.textMuted.b, 0.55);
                                    ctx.lineWidth = 1.8;
                                    ctx.setLineDash([4, 4]);
                                    ctx.beginPath();
                                    ctx.moveTo(thumbX + 4, cy);
                                    ctx.lineTo(w, cy);
                                    ctx.stroke();
                                    ctx.setLineDash([]);
                                }
                            }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                x: Math.max(0, Math.min(parent.width - width, parent.width * parent.progress - width / 2))
                                width: 10
                                height: 10
                                radius: 5
                                color: root.theme.accentPrimary
                                border.width: 1.5
                                border.color: root.theme.accentForeground
                            }

                            MouseArea {
                                id: seekMouse
                                anchors.fill: parent
                                enabled: Boolean(root.player?.canSeek) && root.totalLen > 0
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                function seekTo(mx) {
                                    if (!root.player || root.totalLen <= 0) return;
                                    const r = Math.max(0, Math.min(1, mx / width));
                                    root.currentPos = r * root.totalLen;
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
                            font.pixelSize: 12
                            color: root.theme.textMuted
                        }

                        Text {
                            text: root.formatTime(root.totalLen)
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                            color: root.theme.textSecondary
                        }
                    }

                    // 7 Transport & Mode Controls matching reference mockup
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        MediaMiniBtn {
                            theme: root.theme
                            iconName: root.player?.loopStatus === 2 ? "repeat_one" : "repeat"
                            active: (root.player?.loopStatus ?? 0) !== 0
                            enabled: Boolean(root.player?.canControl)
                            onTriggered: {
                                if (root.player)
                                    root.player.loopStatus = (root.player.loopStatus + 1) % 3;
                            }
                        }

                        MediaBtn {
                            theme: root.theme
                            iconName: "skip_previous"
                            enabled: Boolean(root.player?.canGoPrevious)
                            onTriggered: root.player?.previous()
                        }

                        MediaBtn {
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

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36
                            radius: 6
                            color: playHover.containsMouse
                                ? Qt.lighter(root.theme.accentPrimary, 1.08)
                                : root.theme.accentPrimary

                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: root.isPlaying ? "pause" : "play_arrow"
                                fill: 1
                                iconSize: 22
                                color: root.theme.accentForeground
                            }

                            MouseArea {
                                id: playHover
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: Boolean(root.player?.canControl)
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.player?.togglePlaying()
                            }
                        }

                        MediaBtn {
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

                        MediaBtn {
                            theme: root.theme
                            iconName: "skip_next"
                            enabled: Boolean(root.player?.canGoNext)
                            onTriggered: root.player?.next()
                        }

                        MediaMiniBtn {
                            theme: root.theme
                            iconName: "shuffle"
                            active: Boolean(root.player?.shuffle)
                            enabled: Boolean(root.player?.canControl)
                            onTriggered: {
                                if (root.player)
                                    root.player.shuffle = !root.player.shuffle;
                            }
                        }
                    }
                }
            }
        }
    }

    component MediaBtn: Rectangle {
        id: mb
        required property var theme
        required property string iconName
        signal triggered()

        Layout.fillWidth: true
        Layout.preferredHeight: 36
        radius: 6
        opacity: enabled ? 1.0 : 0.42
        color: mbMouse.containsMouse ? mb.theme.hoverRowBg : mb.theme.floatingBg
        border.width: 1
        border.color: mbMouse.containsMouse
            ? ColorUtils.applyAlpha(mb.theme.accentPrimary, 0.58)
            : ColorUtils.applyAlpha(mb.theme.accentPrimary, 0.28)

        MaterialSymbol {
            anchors.centerIn: parent
            text: mb.iconName
            fill: 1
            iconSize: 19
            color: mbMouse.containsMouse ? mb.theme.accentPrimary : mb.theme.textPrimary
        }

        MouseArea {
            id: mbMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: mb.enabled
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: mb.triggered()
        }
    }

    component MediaMiniBtn: Rectangle {
        id: mmb
        required property var theme
        required property string iconName
        property bool active: false
        signal triggered()

        Layout.preferredWidth: 34
        Layout.preferredHeight: 36
        radius: 6
        opacity: enabled ? 1.0 : 0.42
        color: active ? ColorUtils.applyAlpha(mmb.theme.accentPrimary, 0.22) : "transparent"
        border.width: active ? 1 : 0
        border.color: ColorUtils.applyAlpha(mmb.theme.accentPrimary, 0.48)

        MaterialSymbol {
            anchors.centerIn: parent
            text: mmb.iconName
            fill: 1
            iconSize: 15
            color: mmb.active ? mmb.theme.accentPrimary : mmb.theme.textMuted
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            enabled: mmb.enabled
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: mmb.triggered()
        }
    }
}
