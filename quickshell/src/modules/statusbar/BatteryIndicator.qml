pragma ComponentBehavior: Bound

import "../../core"
import "../../components"
import "../../services"
import "../../core/functions"
import QtQuick

MouseArea {
    id: root
    readonly property bool isCharging: Battery.isCharging
    readonly property real percentage: Math.max(0, Math.min(1, Battery.percentage || 0))
    readonly property int pctInt: Math.round(percentage * 100)
    readonly property bool isLow: percentage <= Config.options.battery.low / 100

    BarTheme { id: theme }

    property real chargeSweep: -0.2
    property real animFill: percentage
    Behavior on animFill { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }

    implicitWidth: 38
    implicitHeight: 16
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    scale: containsMouse ? 1.08 : 1.0
    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack } }

    Timer {
        interval: 1100
        running: root.isCharging && GlobalStates.barOpen && !GlobalStates.screenLocked
        repeat: true
        onTriggered: chargeSweepAnim.restart()
    }
    NumberAnimation {
        id: chargeSweepAnim
        target: root
        property: "chargeSweep"
        from: -0.2
        to: 1.25
        duration: 680
        easing.type: Easing.InOutCubic
    }

    readonly property color fillAccent: {
        if (isLow && !isCharging) return theme.error;
        if (isCharging) return theme.accent;
        return ColorUtils.mix(theme.accent, theme.secondary, 0.55);
    }

    Canvas {
        id: batCanvas
        anchors.fill: parent
        antialiasing: true
        readonly property real frac: root.animFill
        readonly property real sweep: root.chargeSweep
        readonly property color fCol: root.fillAccent
        readonly property color bCol: (root.containsMouse || root.isCharging) ? theme.pillBorderStrong : theme.pillBorder
        readonly property bool chg: root.isCharging

        onFracChanged: requestPaint()
        onSweepChanged: requestPaint()
        onFColChanged: requestPaint()
        onBColChanged: requestPaint()
        onChgChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            ctx.clearRect(0, 0, w, h);

            const termW = 2.5;
            const bodyW = w - termW - 1.5;
            const off = 0.75;
            const outerR = Math.min(4.5, (h - off * 2) * 0.34);

            function traceRoundedRect(rx, ry, rw, rh, rad) {
                const rr = Math.max(0.5, Math.min(rad, Math.min(rw, rh) * 0.5));
                ctx.beginPath();
                ctx.moveTo(rx + rr, ry);
                ctx.lineTo(rx + rw - rr, ry);
                ctx.arcTo(rx + rw, ry, rx + rw, ry + rr, rr);
                ctx.lineTo(rx + rw, ry + rh - rr);
                ctx.arcTo(rx + rw, ry + rh, rx + rw - rr, ry + rh, rr);
                ctx.lineTo(rx + rr, ry + rh);
                ctx.arcTo(rx, ry + rh, rx, ry + rh - rr, rr);
                ctx.lineTo(rx, ry + rr);
                ctx.arcTo(rx, ry, rx + rr, ry, rr);
                ctx.closePath();
            }

            // Rounded shell dark backing
            ctx.save();
            traceRoundedRect(off, off, bodyW - off, h - off * 2, outerR);
            ctx.fillStyle = ColorUtils.applyAlpha(Appearance.semantic.background, 0.84);
            ctx.fill();
            ctx.clip();

            // Rounded inner charge level bar
            const pad = 2.2;
            const maxFillW = Math.max(3, (bodyW - off) - pad * 1.4);
            const fw = Math.max(3, maxFillW * batCanvas.frac);
            const fh = Math.max(2, h - pad * 2);
            traceRoundedRect(pad, pad, fw, fh, Math.min(3.0, fh * 0.34));
            ctx.fillStyle = ColorUtils.applyAlpha(batCanvas.fCol, 0.84);
            ctx.fill();

            // Animated charging wave sweep across charge level
            if (batCanvas.chg && batCanvas.sweep > -0.1 && batCanvas.sweep < 1.2) {
                const sx = pad + fw * batCanvas.sweep;
                const g = ctx.createLinearGradient(sx - 16, 0, sx + 16, 0);
                g.addColorStop(0.0, "transparent");
                g.addColorStop(0.5, Qt.rgba(1.0, 1.0, 1.0, 0.85));
                g.addColorStop(1.0, "transparent");
                ctx.fillStyle = g;
                traceRoundedRect(pad, pad, fw, fh, Math.min(3.0, fh * 0.34));
                ctx.fill();
            }
            ctx.restore();

            // Crisp rounded outer shell stroke
            traceRoundedRect(off, off, bodyW - off, h - off * 2, outerR);
            ctx.lineWidth = 1.1;
            ctx.strokeStyle = batCanvas.bCol;
            ctx.stroke();

            // Rounded positive terminal nub on right end
            traceRoundedRect(bodyW + 0.6, h * 0.5 - 2.6, 2.0, 5.2, 1.0);
            ctx.fillStyle = batCanvas.bCol;
            ctx.fill();
        }
    }

    // Contrasting percentage readout centered directly on top of battery body
    Item {
        visible: Config.options?.bar?.showBatteryPercentage ?? true
        anchors {
            left: parent.left
            top: parent.top
            bottom: parent.bottom
            right: parent.right
            rightMargin: 3
        }

        // Subtle dark text-halo behind digits for universal readability across empty & full levels
        StyledText {
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: 0.5
            anchors.verticalCenterOffset: 0.5
            text: root.isCharging ? `⚡${root.pctInt}` : `${root.pctInt}%`
            font.family: theme.monoFont
            font.pixelSize: 9
            font.weight: Font.Bold
            color: Qt.rgba(0, 0, 0, 0.88)
        }
        StyledText {
            anchors.centerIn: parent
            text: root.isCharging ? `⚡${root.pctInt}` : `${root.pctInt}%`
            font.family: theme.monoFont
            font.pixelSize: 9
            font.weight: Font.Bold
            color: "#ffffff"
        }
    }

    BatteryPopup {
        id: batteryPopup
        hoverTarget: root
    }
}
