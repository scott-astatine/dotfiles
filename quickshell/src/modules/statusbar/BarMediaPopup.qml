pragma ComponentBehavior: Bound

import "../../core"
import "../../components"
import "../../services"
import "../../core/functions"
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris

StyledPopup {
    id: root

    property MprisPlayer player: null
    property var visualizerPoints: []
    property real idlePhase: 0
    property bool isPlaying: false

    readonly property var theme: hudTheme
    chamfer: 12
    topGap: 4
    panelColor: theme.bayBg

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

    onVisualizerPointsChanged: popupSpecCanvas.requestPaint()
    onIdlePhaseChanged: popupSpecCanvas.requestPaint()
    onPlayerChanged: currentPos = player?.position ?? 0
    onCurrentPosChanged: seekCanvas.requestPaint()
    onTotalLenChanged: seekCanvas.requestPaint()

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
        interval: 450
        repeat: true
        running: root._shown && Boolean(root.player) && root.isPlaying
        onTriggered: {
            if (root.player && !seekMouse.pressed) {
                root.player.positionChanged();
                root.currentPos = root.player.position ?? root.currentPos;
            }
        }
    }

    RowLayout {
        width: 400
        height: 158
        spacing: 14

        // Masked Square Album Art Tile
        Rectangle {
            id: artCard
            Layout.preferredWidth: 138
            Layout.preferredHeight: 138
            Layout.alignment: Qt.AlignVCenter
            radius: 8
            color: theme.floatingBg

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
                        radius: 7
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: 8
                color: "transparent"
                border.width: 1
                border.color: artHover.containsMouse ? theme.accent : theme.pillBorderStrong
            }

            MaterialSymbol {
                anchors.centerIn: parent
                visible: root.artUrl === "" || coverImage.status !== Image.Ready
                text: "music_note"
                iconSize: 38
                color: theme.accent
            }

            MouseArea {
                id: artHover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.player?.raise) root.player.raise();
                }
            }
        }

        // Metadata + Equalizer + Dotted Seekbar + Transport
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 5

            StyledText {
                Layout.fillWidth: true
                text: root.trackTitle
                font.family: theme.uiFont
                font.pixelSize: 14
                font.weight: Font.Bold
                color: theme.textPrimary
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                Layout.topMargin: -3
                text: root.trackSub
                font.family: theme.monoFont
                font.pixelSize: 11
                color: theme.textSecondary
                elide: Text.ElideRight
            }

            Canvas {
                id: popupSpecCanvas
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 46

                readonly property color colPri: theme.accent
                readonly property color colSec: theme.secondary
                onColPriChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()

                onPaint: {
                    const ctx = getContext("2d");
                    const w = width;
                    const h = height;
                    ctx.clearRect(0, 0, w, h);
                    if (w <= 0 || h <= 0) return;

                    const pts = root.visualizerPoints || [];
                    const bars = 36;
                    const gap = 2.5;
                    const bw = Math.max(2, (w - gap * (bars - 1)) / bars);
                    const midY = h * 0.5;

                    ctx.fillStyle = ColorUtils.applyAlpha(colPri, 0.16);
                    ctx.fillRect(0, midY - 0.5, w, 1);

                    let hasSignal = false;
                    for (let k = 0; k < pts.length; k++) {
                        if (pts[k] > 8) { hasSignal = true; break; }
                    }

                    for (let i = 0; i < bars; i++) {
                        let val = 0.08;
                        if (hasSignal && pts.length > 0) {
                            const idx = Math.floor(i * (pts.length / bars));
                            const norm = Math.min(1.0, Math.max(0.0, (pts[idx] || 0) / 1000.0));
                            val = Math.max(0.08, Math.pow(norm, 0.58));
                        } else if (root.isPlaying) {
                            const env = 0.38 + 0.62 * Math.sin((i / bars) * Math.PI);
                            val = (0.20 + 0.44 * Math.abs(Math.sin(root.idlePhase + i * 0.42))) * env;
                        }

                        const bh = Math.max(2, val * h * 0.90);
                        const y = midY - bh * 0.5;
                        const x = i * (bw + gap);
                        const grad = ctx.createLinearGradient(x, y, x, y + bh);
                        grad.addColorStop(0.0, ColorUtils.applyAlpha(colSec, 0.72));
                        grad.addColorStop(0.5, ColorUtils.applyAlpha(colPri, 0.96));
                        grad.addColorStop(1.0, ColorUtils.applyAlpha(colSec, 0.62));
                        ctx.fillStyle = grad;
                        ctx.fillRect(x, y, bw, bh);
                    }
                }
            }

            // Seekbar
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                StyledText {
                    text: root.formatTime(root.currentPos)
                    font.family: theme.monoFont
                    font.pixelSize: 10
                    color: theme.textSecondary
                }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 16

                    Canvas {
                        id: seekCanvas
                        anchors.fill: parent
                        onWidthChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            const w = width;
                            const h = height;
                            ctx.clearRect(0, 0, w, h);
                            if (w <= 8) return;
                            const frac = root.totalLen > 0 ? Math.max(0, Math.min(1, root.currentPos / root.totalLen)) : 0;
                            const knobX = frac * (w - 8) + 4;
                            const midY = h * 0.5;

                            // Dashed remainder
                            ctx.beginPath();
                            ctx.setLineDash([4, 3]);
                            ctx.moveTo(knobX, midY);
                            ctx.lineTo(w - 4, midY);
                            ctx.lineWidth = 1.5;
                            ctx.strokeStyle = theme.dividerColor;
                            ctx.stroke();

                            // Played track
                            ctx.beginPath();
                            ctx.setLineDash([]);
                            ctx.moveTo(4, midY);
                            ctx.lineTo(knobX, midY);
                            ctx.lineWidth = 2.2;
                            ctx.strokeStyle = theme.accent;
                            ctx.stroke();

                            // Knob
                            ctx.beginPath();
                            ctx.arc(knobX, midY, 4, 0, Math.PI * 2);
                            ctx.fillStyle = theme.accent;
                            ctx.fill();
                        }
                    }

                    MouseArea {
                        id: seekMouse
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        enabled: root.totalLen > 0 && Boolean(root.player?.canSeek)
                        onPressed: mouse => seekToX(mouse.x)
                        onPositionChanged: mouse => { if (pressed) seekToX(mouse.x); }
                        function seekToX(mx) {
                            if (!root.player || root.totalLen <= 0) return;
                            const frac = Math.max(0, Math.min(1, (mx - 4) / Math.max(1, width - 8)));
                            const target = frac * root.totalLen;
                            root.player.position = target;
                            root.currentPos = target;
                        }
                    }
                }

                StyledText {
                    text: root.formatTime(root.totalLen)
                    font.family: theme.monoFont
                    font.pixelSize: 10
                    color: theme.textSecondary
                }
            }

            // Transport Controls
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item { Layout.fillWidth: true }

                Rectangle {
                    width: 28
                    height: 26
                    radius: 5
                    color: prevMouse.containsMouse ? theme.hoverBg : theme.cardBg
                    border.width: 1
                    border.color: prevMouse.containsMouse ? theme.pillBorderStrong : theme.pillBorder
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "skip_previous"
                        iconSize: 16
                        color: theme.textPrimary
                    }
                    MouseArea {
                        id: prevMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { if (root.player) root.player.previous(); }
                    }
                }

                Rectangle {
                    width: 44
                    height: 28
                    radius: 6
                    color: playMouse.containsMouse ? ColorUtils.mix("#ffffff", theme.accent, 0.14) : theme.accent
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: root.isPlaying ? "pause" : "play_arrow"
                        iconSize: 18
                        fill: 1
                        color: theme.accentFg
                    }
                    MouseArea {
                        id: playMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { if (root.player) root.player.togglePlaying(); }
                    }
                }

                Rectangle {
                    width: 28
                    height: 26
                    radius: 5
                    color: nextMouse.containsMouse ? theme.hoverBg : theme.cardBg
                    border.width: 1
                    border.color: nextMouse.containsMouse ? theme.pillBorderStrong : theme.pillBorder
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "skip_next"
                        iconSize: 16
                        color: theme.textPrimary
                    }
                    MouseArea {
                        id: nextMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { if (root.player) root.player.next(); }
                    }
                }

                Item { Layout.fillWidth: true }
            }
        }
    }
}
