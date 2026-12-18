pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import QtQuick

/**
 * GPU-cached Avionics Horizon & Compass Reticle Backdrop.
 * Static arcs & degree ticks are painted once on resize/theme change cleanly,
 * while the open unfurl wipe is driven on GPU by hud_arc_wipe.frag.qsb.
 */
Item {
    id: root

    required property var theme
    property real unfurlProgress: 1.0 // 0..1 outward from 090deg center
    property real bracketSpread: 0.0  // >0 expands corner clasp brackets outward
    property real contentWidth: 1080
    property real contentHeight: 620
    property real liveContentHeight: 620
    property real hdgHeading: 90

    Item {
        id: arcLayerHost
        anchors.fill: parent
        layer.enabled: root.unfurlProgress > 0.001 && root.unfurlProgress < 0.999
        layer.smooth: true
        layer.effect: ShaderEffect {
            readonly property real unfurlProgress: root.unfurlProgress
            readonly property color accentColor: root.theme.accent
            fragmentShader: Qt.resolvedUrl("../../components/shaders/hud_arc_wipe.frag.qsb")
        }

        Canvas {
            id: compassCanvas
            anchors.fill: parent
            antialiasing: true
            renderStrategy: Canvas.Cooperative

            readonly property color acc: root.theme.accent
            readonly property color mut: root.theme.textMuted
            readonly property real cW: root.contentWidth
            readonly property real cH: root.contentHeight
            onAccChanged: requestPaint()
            onCWChanged: requestPaint()
            onCHChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d");
                const w = width;
                const h = height;
                ctx.clearRect(0, 0, w, h);
                if (w < 200 || h < 200) return;

                const cx = w * 0.5;
                const cy = h * 0.5;
                const acc = compassCanvas.acc;
                const halfStackW = Math.max(300, root.contentWidth * 0.5);
                const halfStackH = Math.max(160, root.contentHeight * 0.5);
                const stackTop = cy - halfStackH;
                const stackBottom = cy + halfStackH;

                // 0. Shaped Cockpit Visor Glass Housing (frosted symmetric chamfered canopy shield)
                const dipY = Math.max(58, stackTop - 16);
                const arcDrop = Math.min(30, Math.max(14, dipY - 38));
                const topArcY0 = dipY - arcDrop;
                const arcSpan = Math.min(w * 0.64, Math.max(halfStackW * 1.66, 860));

                const rx = Math.min(w * 0.47, Math.max(halfStackW + 84, 625));
                const ry = Math.min(h * 0.45, Math.max(halfStackH + 24, 340));
                const botY = Math.min(h - 38, stackBottom + 12);
                const botW = Math.min(w * 0.42, 560);

                const topBrowY = Math.max(14, topArcY0 - 28);
                const topCenterControlY = topBrowY + arcDrop * 1.15;
                const flankOutX = Math.min(w * 0.49, rx + 26);
                const shoulderHalfW = Math.min(flankOutX * 0.88, Math.max(arcSpan * 0.5 + 48, halfStackW + 30));
                const flankTopY = cy - Math.min(ry * 0.44, halfStackH * 0.54);
                const flankBotY = cy + Math.min(ry * 0.44, halfStackH * 0.54);
                const chinEdgeY = Math.min(h - 10, botY + 26);
                const chinHalfW = Math.min(flankOutX * 0.88, Math.max(botW * 0.5 + 140, halfStackW + 26));

                ctx.save();
                ctx.beginPath();
                ctx.moveTo(cx - shoulderHalfW, topBrowY);
                ctx.quadraticCurveTo(cx, topCenterControlY, cx + shoulderHalfW, topBrowY);
                ctx.lineTo(cx + flankOutX * 0.95, flankTopY);
                ctx.bezierCurveTo(
                    cx + flankOutX + 18, cy - (cy - flankTopY) * 0.35,
                    cx + flankOutX + 18, cy + (flankBotY - cy) * 0.35,
                    cx + flankOutX * 0.95, flankBotY
                );
                ctx.lineTo(cx + chinHalfW, chinEdgeY);
                ctx.lineTo(cx - chinHalfW, chinEdgeY);
                ctx.lineTo(cx - flankOutX * 0.95, flankBotY);
                ctx.bezierCurveTo(
                    cx - flankOutX - 18, cy + (flankBotY - cy) * 0.35,
                    cx - flankOutX - 18, cy - (cy - flankTopY) * 0.35,
                    cx - flankOutX * 0.95, flankTopY
                );
                ctx.closePath();

                const visorFill = ctx.createRadialGradient(cx, cy, Math.min(w, h) * 0.12, cx, cy, flankOutX);
                visorFill.addColorStop(0.0, root.theme.visorShellBg);
                visorFill.addColorStop(1.0, root.theme.visorShellEdgeBg);
                ctx.fillStyle = visorFill;
                ctx.fill();

                ctx.strokeStyle = root.theme.visorShellBorder;
                ctx.lineWidth = 1.6;
                ctx.stroke();
                ctx.restore();

                // 1. Upper curved azimuth compass arc (030° .. 150°), kept cleanly above stackTop
                function arcYAt(t) {
                    // t in [-1, 1] -> subtle upward-concave fighter canopy arc
                    return topArcY0 + (1.0 - t * t) * arcDrop;
                }

                ctx.strokeStyle = ColorUtils.applyAlpha(acc, 0.34);
                ctx.lineWidth = 1.2;
                ctx.beginPath();
                for (let i = -40; i <= 40; i++) {
                    const t = i / 40.0;
                    const px = cx + t * (arcSpan * 0.5);
                    const py = arcYAt(t);
                    if (i === -40) ctx.moveTo(px, py);
                    else ctx.lineTo(px, py);
                }
                ctx.stroke();

                // Azimuth degree ticks & labels (030°, 060°, 090°, 120°, 150°)
                ctx.font = "600 12px monospace";
                ctx.textAlign = "center";
                ctx.textBaseline = "bottom";
                const degrees = [
                    { t: -0.78, label: "030°" },
                    { t: -0.39, label: "060°" },
                    { t:  0.00, label: "090°" },
                    { t:  0.39, label: "120°" },
                    { t:  0.78, label: "150°" }
                ];
                for (let step = -32; step <= 32; step++) {
                    const t = step / 36.0;
                    const px = cx + t * (arcSpan * 0.5);
                    const py = arcYAt(t);
                    const isMajor = (step % 4 === 0);
                    ctx.strokeStyle = ColorUtils.applyAlpha(acc, isMajor ? 0.55 : 0.24);
                    ctx.lineWidth = isMajor ? 1.4 : 1.0;
                    ctx.beginPath();
                    ctx.moveTo(px, py);
                    ctx.lineTo(px, py - (isMajor ? 9 : 4.5));
                    ctx.stroke();
                }
                ctx.fillStyle = ColorUtils.applyAlpha(root.theme.textSecondary, 0.85);
                for (let d = 0; d < degrees.length; d++) {
                    const deg = degrees[d];
                    const px = cx + deg.t * (arcSpan * 0.5);
                    const py = arcYAt(deg.t);
                    ctx.fillText(deg.label, px, py - 12);
                }

                // 2. Outer elliptical visor radar flanks & perimeter ticks (inside canopy shell)
                ctx.strokeStyle = ColorUtils.applyAlpha(acc, 0.28);
                ctx.lineWidth = 1.2;

                // Left & right flank arcs
                for (let side = -1; side <= 1; side += 2) {
                    ctx.beginPath();
                    for (let k = -22; k <= 22; k++) {
                        const ang = (side < 0 ? Math.PI : 0) + (k / 22.0) * (Math.PI * 0.25);
                        const px = cx + Math.cos(ang) * rx;
                        const py = cy + Math.sin(ang) * ry;
                        if (k === -22) ctx.moveTo(px, py);
                        else ctx.lineTo(px, py);
                    }
                    ctx.stroke();

                    // Perimeter tick marks along the flank arcs
                    for (let k = -18; k <= 18; k += 2) {
                        const ang = (side < 0 ? Math.PI : 0) + (k / 22.0) * (Math.PI * 0.25);
                        const major = (k % 6 === 0);
                        const r0x = rx + (major ? 12 : 6);
                        const r0y = ry + (major ? 10 : 5);
                        ctx.strokeStyle = ColorUtils.applyAlpha(acc, major ? 0.52 : 0.25);
                        ctx.lineWidth = major ? 1.5 : 1.0;
                        ctx.beginPath();
                        ctx.moveTo(cx + Math.cos(ang) * rx, cy + Math.sin(ang) * ry);
                        ctx.lineTo(cx + Math.cos(ang) * r0x, cy + Math.sin(ang) * r0y);
                        ctx.stroke();
                    }

                    // Crosshair horizontal horizon markers
                    const hx = cx + side * (rx + 18);
                    ctx.strokeStyle = ColorUtils.applyAlpha(acc, 0.48);
                    ctx.lineWidth = 1.4;
                    ctx.beginPath();
                    ctx.moveTo(hx - side * 26, cy);
                    ctx.lineTo(hx + side * 14, cy);
                    ctx.stroke();
                }

                // HDG 090° telemetry readout cleanly outside the left cards margin
                ctx.fillStyle = ColorUtils.applyAlpha(root.theme.textSecondary, 0.80);
                ctx.textAlign = "right";
                ctx.textBaseline = "middle";
                const hdgX = Math.max(54, Math.min(cx - halfStackW - 18, cx - rx + 46));
                ctx.fillText("HDG", hdgX, cy - 9);
                ctx.fillText("090°", hdgX, cy + 8);

                // 3. Bottom pitch/heading scale & center caret (below LauncherFooter)
                for (let i = -24; i <= 24; i++) {
                    const px = cx + (i / 24.0) * (botW * 0.5);
                    const major = (i % 6 === 0);
                    ctx.strokeStyle = ColorUtils.applyAlpha(acc, major ? 0.58 : 0.26);
                    ctx.lineWidth = major ? 1.5 : 1.0;
                    ctx.beginPath();
                    ctx.moveTo(px, botY);
                    ctx.lineTo(px, botY + (major ? 9 : 5));
                    ctx.stroke();
                }

                // Center pointer triangle
                ctx.fillStyle = acc;
                ctx.beginPath();
                ctx.moveTo(cx, botY + 11);
                ctx.lineTo(cx - 5, botY + 18);
                ctx.lineTo(cx + 5, botY + 18);
                ctx.closePath();
                ctx.fill();
            }
        }
    }

    // Clamping Visor Corner Brackets [ ┌ ┐ └ ┘ ] hugging neatly inside visor bevel
    Item {
        id: bracketStage
        anchors.centerIn: parent
        width: Math.max(580, root.contentWidth + 14) + root.bracketSpread * 2
        height: Math.max(300, root.liveContentHeight + 16) + root.bracketSpread * 1.4

        Repeater {
            model: 4
            delegate: Canvas {
                required property int index
                readonly property bool isRight: (index === 1 || index === 3)
                readonly property bool isBottom: (index === 2 || index === 3)
                width: 24
                height: 24
                x: isRight ? (parent.width - width) : 0
                y: isBottom ? (parent.height - height) : 0
                onWidthChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    ctx.strokeStyle = ColorUtils.applyAlpha(root.theme.accentBright, 0.72);
                    ctx.lineWidth = 2.0;
                    ctx.lineCap = "round";
                    ctx.beginPath();
                    const xEdge = isRight ? width - 2 : 2;
                    const yEdge = isBottom ? height - 2 : 2;
                    const xArm = isRight ? 4 : width - 4;
                    const yArm = isBottom ? 4 : height - 4;
                    ctx.moveTo(xArm, yEdge);
                    ctx.lineTo(xEdge, yEdge);
                    ctx.lineTo(xEdge, yArm);
                    ctx.stroke();
                }
            }
        }
    }
}
