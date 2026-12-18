pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import QtQuick

/**
 * Reusable 45-degree chamfered HUD capsule backdrop with smoked glass sheen,
 * inner bevel rim, optional bottom progress bar, diagonal HUD ticks, and sweep glint.
 */
Item {
    id: root

    BarTheme { id: theme }

    property real chamfer: 5
    property color fillColor: theme.pillBg
    property color borderColor: theme.pillBorder
    property real borderWidth: 1.0
    property real sheenOpacity: 0.10
    property real progress: -1.0       // >= 0 draws a glowing progress bar along bottom bevel
    property color progressColor: theme.accent
    property bool showTicks: false     // Subtle /// tactical marks on right side
    property real sweepProgress: 0.0   // 0..1 diagonal light glint pass

    function triggerSweep() {
        sweepAnim.restart();
    }

    NumberAnimation {
        id: sweepAnim
        target: root
        property: "sweepProgress"
        from: 0.0
        to: 1.0
        duration: 580
        easing.type: Easing.OutCubic
        onFinished: root.sweepProgress = 0.0
    }

    Canvas {
        id: pillCanvas
        anchors.fill: parent
        antialiasing: true

        readonly property real c: root.chamfer
        readonly property color bg: root.fillColor
        readonly property color bd: root.borderColor
        readonly property real bw: root.borderWidth
        readonly property real sheen: root.sheenOpacity
        readonly property real prog: root.progress
        readonly property color progCol: root.progressColor
        readonly property bool ticks: root.showTicks
        readonly property real sweep: root.sweepProgress

        onCChanged: requestPaint()
        onBgChanged: requestPaint()
        onBdChanged: requestPaint()
        onBwChanged: requestPaint()
        onSheenChanged: requestPaint()
        onProgChanged: requestPaint()
        onProgColChanged: requestPaint()
        onTicksChanged: requestPaint()
        onSweepChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            ctx.clearRect(0, 0, w, h);
            if (w <= 4 || h <= 4) return;

            const c = Math.min(pillCanvas.c, w * 0.25, h * 0.42);
            const off = 0.65;

            function buildPath(p) {
                ctx.beginPath();
                ctx.moveTo(p + c, p);
                ctx.lineTo(w - p - c, p);
                ctx.lineTo(w - p, p + c);
                ctx.lineTo(w - p, h - p - c);
                ctx.lineTo(w - p - c, h - p);
                ctx.lineTo(p + c, h - p);
                ctx.lineTo(p, h - p - c);
                ctx.lineTo(p, p + c);
                ctx.closePath();
            }

            // Glass base fill + top specular sheen clipped inside chamfer path
            ctx.save();
            buildPath(off);
            ctx.fillStyle = pillCanvas.bg;
            ctx.fill();
            ctx.clip();

            if (pillCanvas.sheen > 0.001) {
                const topGrad = ctx.createLinearGradient(0, 0, 0, h);
                topGrad.addColorStop(0.0, Qt.rgba(1.0, 1.0, 1.0, pillCanvas.sheen));
                topGrad.addColorStop(0.45, Qt.rgba(1.0, 1.0, 1.0, pillCanvas.sheen * 0.18));
                topGrad.addColorStop(1.0, "rgba(0, 0, 0, 0.14)");
                ctx.fillStyle = topGrad;
                ctx.fillRect(0, 0, w, h);
            }

            // Diagonal focus / update sweep glint
            if (pillCanvas.sweep > 0.005 && pillCanvas.sweep < 0.995) {
                const sx = -48 + pillCanvas.sweep * (w + 96);
                const sGrad = ctx.createLinearGradient(sx - 40, 0, sx + 40, 0);
                sGrad.addColorStop(0.0, "transparent");
                sGrad.addColorStop(0.32, ColorUtils.applyAlpha(theme.accent, 0.58));
                sGrad.addColorStop(0.5, Qt.rgba(1.0, 1.0, 1.0, 0.72));
                sGrad.addColorStop(0.68, ColorUtils.applyAlpha(theme.accent, 0.58));
                sGrad.addColorStop(1.0, "transparent");
                ctx.fillStyle = sGrad;
                ctx.beginPath();
                ctx.moveTo(sx - 28, 0);
                ctx.lineTo(sx + 40, 0);
                ctx.lineTo(sx + 24, h);
                ctx.lineTo(sx - 44, h);
                ctx.closePath();
                ctx.fill();
            }

            // Bottom progress hairline inside clip
            if (pillCanvas.prog >= 0.0) {
                const clamped = Math.max(0.0, Math.min(1.0, pillCanvas.prog));
                const pw = Math.max(2, (w - c * 1.4) * clamped);
                const px = c * 0.7;
                ctx.fillStyle = ColorUtils.applyAlpha(theme.dividerColor, 0.45);
                ctx.fillRect(px, h - 2.2, w - c * 1.4, 1.5);
                ctx.fillStyle = pillCanvas.progCol;
                ctx.fillRect(px, h - 2.2, pw, 1.5);
            }

            // Tactical /// slashes on right edge
            if (pillCanvas.ticks && w > 28) {
                ctx.strokeStyle = ColorUtils.applyAlpha(theme.accent, 0.38);
                ctx.lineWidth = 1.2;
                const tx = w - c - 5;
                for (let t = 0; t < 3; t++) {
                    const x0 = tx - t * 4.5;
                    ctx.beginPath();
                    ctx.moveTo(x0, h - 4);
                    ctx.lineTo(x0 + 3, 4);
                    ctx.stroke();
                }
            }

            ctx.restore();

            // Outer bevel border with brief kinetic flare during sweep
            if (pillCanvas.bw > 0) {
                buildPath(off);
                ctx.lineWidth = pillCanvas.bw;
                const sw = (pillCanvas.sweep > 0.005 && pillCanvas.sweep < 0.995)
                    ? Math.sin(pillCanvas.sweep * Math.PI)
                    : 0.0;
                ctx.strokeStyle = sw > 0.01
                    ? ColorUtils.mix(ColorUtils.mix("#ffffff", theme.accent, 0.35), pillCanvas.bd, sw * 0.85)
                    : pillCanvas.bd;
                ctx.stroke();
            }

            // Crisp faint inner top bevel highlight
            ctx.beginPath();
            ctx.moveTo(c + 2, 1.4);
            ctx.lineTo(w - c - 2, 1.4);
            ctx.lineWidth = 1.0;
            ctx.strokeStyle = Qt.rgba(1.0, 1.0, 1.0, 0.14);
            ctx.stroke();
        }
    }
}
