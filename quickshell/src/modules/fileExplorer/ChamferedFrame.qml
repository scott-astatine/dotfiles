pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root
    required property var theme
    property bool expandedGlass: false
    property real chamfer: 18
    property real borderWidth: 1.5
    default property alias contentData: innerContent.data

    Canvas {
        id: frameCanvas
        anchors.fill: parent
        antialiasing: true

        readonly property real c: root.chamfer
        readonly property color bg: root.expandedGlass ? root.theme.expandedFrameBg : root.theme.frameBg
        readonly property color cCyan: root.theme.borderCyan
        readonly property color cViolet: root.theme.borderViolet
        readonly property color cMagenta: root.theme.borderMagenta
        readonly property color cGlow: root.theme.cornerGlow

        onBgChanged: requestPaint()
        onCCyanChanged: requestPaint()
        onCVioletChanged: requestPaint()
        onCMagentaChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            if (w <= 0 || h <= 0) return;

            ctx.clearRect(0, 0, w, h);
            const c = root.chamfer;
            const pad = 4;

            function buildChamferPath() {
                ctx.beginPath();
                ctx.moveTo(pad + c, pad);
                ctx.lineTo(w - pad - c, pad);
                ctx.lineTo(w - pad, pad + c);
                ctx.lineTo(w - pad, h - pad - c);
                ctx.lineTo(w - pad - c, h - pad);
                ctx.lineTo(pad + c, h - pad);
                ctx.lineTo(pad, h - pad - c);
                ctx.lineTo(pad, pad + c);
                ctx.closePath();
            }

            // Outer soft glow ring
            ctx.save();
            buildChamferPath();
            const outerGlow = ctx.createLinearGradient(0, 0, w, h);
            outerGlow.addColorStop(0.0, Qt.rgba(cCyan.r, cCyan.g, cCyan.b, 0.25));
            outerGlow.addColorStop(0.5, Qt.rgba(cViolet.r, cViolet.g, cViolet.b, 0.22));
            outerGlow.addColorStop(1.0, Qt.rgba(cCyan.r, cCyan.g, cCyan.b, 0.28));
            ctx.strokeStyle = outerGlow;
            ctx.lineWidth = 6;
            ctx.stroke();
            ctx.restore();

            // Main translucent frosted glass fill
            ctx.save();
            buildChamferPath();
            ctx.fillStyle = bg;
            ctx.fill();

            // macOS-style top-left frosted specular sheen + subtle frosted micro-grain
            const glassSheen = ctx.createLinearGradient(0, 0, w * 0.45, h * 0.7);
            glassSheen.addColorStop(0.0, Qt.rgba(1.0, 1.0, 1.0, 0.17));
            glassSheen.addColorStop(0.35, Qt.rgba(cCyan.r, cCyan.g, cCyan.b, 0.05));
            glassSheen.addColorStop(1.0, Qt.rgba(cMagenta.r, cMagenta.g, cMagenta.b, 0.04));
            ctx.fillStyle = glassSheen;
            ctx.fill();

            // Deterministic fine frosted film grain clipped to chamfered glass
            ctx.save();
            buildChamferPath();
            ctx.clip();
            let seed = 1337;
            const step = 5;
            for (let gx = pad + 2; gx < w - pad - 2; gx += step) {
                for (let gy = pad + 2; gy < h - pad - 2; gy += step) {
                    seed = (seed * 1664525 + 1013904223) >>> 0;
                    const jx = (seed % 5) - 2;
                    const jy = ((seed >> 3) % 5) - 2;
                    const bright = ((seed >> 6) & 1) === 0;
                    ctx.fillStyle = bright ? "rgba(255,255,255,0.022)" : "rgba(0,0,0,0.032)";
                    ctx.fillRect(gx + jx, gy + jy, 1, 1);
                }
            }
            ctx.restore();
            ctx.restore();

            // Subtle inner white glass rim highlight (macOS vibrancy bevel)
            ctx.save();
            const rimPad = pad + 1.5;
            const rc = Math.max(4, c - 1);
            ctx.beginPath();
            ctx.moveTo(rimPad + rc, rimPad);
            ctx.lineTo(w - rimPad - rc, rimPad);
            ctx.lineTo(w - rimPad, rimPad + rc);
            ctx.lineTo(w - rimPad, h - rimPad - rc);
            ctx.lineTo(w - rimPad - rc, h - rimPad);
            ctx.lineTo(rimPad + rc, h - rimPad);
            ctx.lineTo(rimPad, h - rimPad - rc);
            ctx.lineTo(rimPad, rimPad + rc);
            ctx.closePath();
            const rimGrad = ctx.createLinearGradient(0, 0, 0, h);
            rimGrad.addColorStop(0.0, Qt.rgba(1.0, 1.0, 1.0, 0.24));
            rimGrad.addColorStop(0.5, Qt.rgba(1.0, 1.0, 1.0, 0.07));
            rimGrad.addColorStop(1.0, Qt.rgba(1.0, 1.0, 1.0, 0.12));
            ctx.strokeStyle = rimGrad;
            ctx.lineWidth = 1;
            ctx.stroke();
            ctx.restore();

            // Crisp neon border gradient
            ctx.save();
            buildChamferPath();
            const borderGrad = ctx.createLinearGradient(0, 0, w, h);
            borderGrad.addColorStop(0.0, cCyan);
            borderGrad.addColorStop(0.28, cViolet);
            borderGrad.addColorStop(0.72, cMagenta);
            borderGrad.addColorStop(1.0, cCyan);
            ctx.strokeStyle = borderGrad;
            ctx.lineWidth = root.borderWidth;
            ctx.stroke();
            ctx.restore();

            // Corner bracket accents (matching reference image)
            const bLen = 28;
            ctx.save();
            ctx.lineWidth = 2.6;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";

            // Top-left cyan bracket
            ctx.strokeStyle = cGlow;
            ctx.beginPath();
            ctx.moveTo(pad, pad + c + bLen * 0.6);
            ctx.lineTo(pad, pad + c);
            ctx.lineTo(pad + c, pad);
            ctx.lineTo(pad + c + bLen, pad);
            ctx.stroke();

            // Top-right cyan bracket
            ctx.beginPath();
            ctx.moveTo(w - pad - c - bLen, pad);
            ctx.lineTo(w - pad - c, pad);
            ctx.lineTo(w - pad, pad + c);
            ctx.lineTo(w - pad, pad + c + bLen * 0.6);
            ctx.stroke();

            // Bottom-left cyan bracket
            ctx.beginPath();
            ctx.moveTo(pad, h - pad - c - bLen * 0.6);
            ctx.lineTo(pad, h - pad - c);
            ctx.lineTo(pad + c, h - pad);
            ctx.lineTo(pad + c + bLen, h - pad);
            ctx.stroke();

            // Bottom-right cyan bracket
            ctx.beginPath();
            ctx.moveTo(w - pad - c - bLen, h - pad);
            ctx.lineTo(w - pad - c, h - pad);
            ctx.lineTo(w - pad, h - pad - c);
            ctx.lineTo(w - pad, h - pad - c - bLen * 0.6);
            ctx.stroke();
            ctx.restore();

            // Decorative glowing diagonal slashes in bottom-right footer
            ctx.save();
            const slashCount = 5;
            const slashBaseX = w - pad - c - 56;
            const slashY1 = h - 22;
            const slashY2 = h - 10;
            for (let i = 0; i < slashCount; i++) {
                const sx = slashBaseX + i * 10;
                const alpha = 0.35 + (i / slashCount) * 0.55;
                ctx.strokeStyle = i >= 3
                    ? Qt.rgba(cCyan.r, cCyan.g, cCyan.b, alpha)
                    : Qt.rgba(cMagenta.r, cMagenta.g, cMagenta.b, alpha);
                ctx.lineWidth = 3.2;
                ctx.lineCap = "round";
                ctx.beginPath();
                ctx.moveTo(sx + 6, slashY1);
                ctx.lineTo(sx, slashY2);
                ctx.stroke();
            }
            ctx.restore();
        }
    }

    Item {
        id: innerContent
        anchors {
            fill: parent
            margins: 5
        }
        clip: true
    }
}
