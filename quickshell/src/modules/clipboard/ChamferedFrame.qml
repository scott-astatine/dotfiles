pragma ComponentBehavior: Bound

import QtQuick

/**
 * Chamfered 8-sided tactical HUD container (`Canvas`-backed).
 * Pixels outside the chamfered polygon remain 0.0 alpha so compositor blur
 * stays strictly inside the geometric panel silhouette.
 */
Item {
    id: root

    property color fillColor: "#b00c0e13"
    property color borderColor: "#b0e88d40"
    property color innerGlowColor: "#28e88d40"
    property real borderWidth: 1.3
    property real chamfer: 12

    Canvas {
        id: frameCanvas
        anchors.fill: parent
        antialiasing: true
        renderStrategy: Canvas.Cooperative

        readonly property color fCol: root.fillColor
        readonly property color bCol: root.borderColor
        readonly property color gCol: root.innerGlowColor
        readonly property real bw: root.borderWidth
        readonly property real ch: root.chamfer

        onFColChanged: requestPaint()
        onBColChanged: requestPaint()
        onGColChanged: requestPaint()
        onBwChanged: requestPaint()
        onChChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            ctx.clearRect(0, 0, w, h);
            if (w < 8 || h < 8) return;

            const pad = Math.max(1.0, bw);
            const c = Math.max(2, Math.min(ch, Math.min(w, h) * 0.35));

            function traceChamfer(inset) {
                const l = pad + inset;
                const t = pad + inset;
                const r = w - pad - inset;
                const b = h - pad - inset;
                const ci = Math.max(2, c - inset * 0.45);
                ctx.beginPath();
                ctx.moveTo(l + ci, t);
                ctx.lineTo(r - ci, t);
                ctx.lineTo(r, t + ci);
                ctx.lineTo(r, b - ci);
                ctx.lineTo(r - ci, b);
                ctx.lineTo(l + ci, b);
                ctx.lineTo(l, b - ci);
                ctx.lineTo(l, t + ci);
                ctx.closePath();
            }

            // Frosted smoked fill
            traceChamfer(0);
            ctx.fillStyle = fCol;
            ctx.fill();

            // Crisp single outer chamfer border
            traceChamfer(0);
            ctx.strokeStyle = bCol;
            ctx.lineWidth = bw;
            ctx.stroke();
        }
    }
}
