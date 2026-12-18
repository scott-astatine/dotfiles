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

    implicitWidth: 48
    implicitHeight: 20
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

            const termW = 3;
            const bodyW = w - termW - 1;
            const c = 3;
            const off = 0.75;

            function bodyPath() {
                ctx.beginPath();
                ctx.moveTo(off + c, off);
                ctx.lineTo(bodyW - c, off);
                ctx.lineTo(bodyW, off + c);
                ctx.lineTo(bodyW, h - off - c);
                ctx.lineTo(bodyW - c, h - off);
                ctx.lineTo(off + c, h - off);
                ctx.lineTo(off, h - off - c);
                ctx.lineTo(off, off + c);
                ctx.closePath();
            }

            // Shell dark backing
            ctx.save();
            bodyPath();
            ctx.fillStyle = ColorUtils.applyAlpha(Appearance.semantic.background, 0.84);
            ctx.fill();
            ctx.clip();

            // Inner charge level bar
            const pad = 2;
            const maxFillW = Math.max(2, bodyW - pad * 2);
            const fw = Math.max(2, maxFillW * batCanvas.frac);
            ctx.fillStyle = ColorUtils.applyAlpha(batCanvas.fCol, 0.82);
            ctx.fillRect(pad, pad, fw, h - pad * 2);

            // Animated charging wave sweep across charge level
            if (batCanvas.chg && batCanvas.sweep > -0.1 && batCanvas.sweep < 1.2) {
                const sx = pad + fw * batCanvas.sweep;
                const g = ctx.createLinearGradient(sx - 18, 0, sx + 18, 0);
                g.addColorStop(0.0, "transparent");
                g.addColorStop(0.5, Qt.rgba(1.0, 1.0, 1.0, 0.85));
                g.addColorStop(1.0, "transparent");
                ctx.fillStyle = g;
                ctx.fillRect(pad, pad, fw, h - pad * 2);
            }
            ctx.restore();

            // Crisp chamfered outer shell stroke
            bodyPath();
            ctx.lineWidth = 1.1;
            ctx.strokeStyle = batCanvas.bCol;
            ctx.stroke();

            // Positive terminal nub on right end
            ctx.fillStyle = batCanvas.bCol;
            ctx.fillRect(bodyW + 0.5, h * 0.5 - 3, 2.2, 6);
        }
    }

    // Contrasting percentage readout centered directly on top of battery body
    Item {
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
            anchors.horizontalCenterOffset: 0.6
            anchors.verticalCenterOffset: 0.6
            text: root.isCharging ? `⚡${root.pctInt}` : `${root.pctInt}%`
            font.family: theme.monoFont
            font.pixelSize: 12
            font.weight: Font.Black
            color: Qt.rgba(0, 0, 0, 0.88)
        }
        StyledText {
            anchors.centerIn: parent
            text: root.isCharging ? `⚡${root.pctInt}` : `${root.pctInt}%`
            font.family: theme.monoFont
            font.pixelSize: 12
            font.weight: Font.Black
            color: "#ffffff"
        }
    }

    BatteryPopup {
        id: batteryPopup
        hoverTarget: root
    }
}
