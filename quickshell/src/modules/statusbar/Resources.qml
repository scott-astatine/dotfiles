pragma ComponentBehavior: Bound

import "../../core"
import "../../components"
import "../../services"
import "../../core/functions"
import QtQuick
import QtQuick.Layouts

MouseArea {
    id: root

    property real notchStartY: Appearance.sizes.baseBarHeight - 7

    BarTheme { id: theme }

    readonly property int cpuPct: Math.round((ResourceUsage.cpuUsage || 0) * 100)
    readonly property int cpuTempNum: Number(ResourceUsage.cpuTemp)
    readonly property int gpuTempNum: Number(ResourceUsage.gpuTemp)
    readonly property bool hasGpuTemp: ResourceUsage.gpuTemp !== "--" && !isNaN(gpuTempNum)
    readonly property real memFrac: Math.max(0, Math.min(1, ResourceUsage.memoryUsedPercentage || 0))
    readonly property string ramUsedStr: (ResourceUsage.memoryUsed / (1024 * 1024)).toFixed(1)
    readonly property real netTotalBps: ResourceUsage.netTotalBytesPerSec || 0
    readonly property bool netActive: netTotalBps >= 4096
    readonly property string netRateStr: ResourceUsage.formatRate(netTotalBps)

    property real glintPos: -0.2
    property real hoverFlare: containsMouse ? 1.0 : 0.0
    Behavior on hoverFlare { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    function triggerShockwave() {
        glintAnim.restart();
    }

    implicitWidth: Math.max(520, rowLayout.implicitWidth + 72)
    implicitHeight: Appearance.sizes.baseBarHeight
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.NoButton

    NumberAnimation {
        id: glintAnim
        target: root
        property: "glintPos"
        from: 0.0
        to: 1.12
        duration: 420
        easing.type: Easing.OutCubic
        onFinished: root.glintPos = -0.2
    }

    Connections {
        target: ResourceUsage
        function onCpuUsageHistoryChanged() {
            miniSpark.requestPaint();
        }
    }

    // Continuous HUD cockpit drop-bay with glass sheen, shoulder reticles, and traveling glint
    Canvas {
        id: bayCanvas
        anchors.fill: parent
        readonly property color bg: root.containsMouse ? ColorUtils.mix(theme.hoverBg, theme.bayBg, 0.30) : theme.bayBg
        readonly property color bd: root.containsMouse
            ? ColorUtils.mix("#ffffff", theme.accent, 0.35)
            : ColorUtils.mix(theme.accent, theme.pillBorderStrong, 0.55)
        readonly property color glow: theme.hairlineGlow
        readonly property real shoulderY: root.notchStartY
        readonly property real gp: root.glintPos
        readonly property real flare: root.hoverFlare

        onBgChanged: requestPaint()
        onBdChanged: requestPaint()
        onShoulderYChanged: requestPaint()
        onGpChanged: requestPaint()
        onFlareChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            ctx.clearRect(0, 0, w, h);
            if (w <= 8 || h <= 8) return;

            const slope = 24;
            const padX = 2.0;
            const topY = 2.0;
            const botY = h - 2.0;
            const cr = 4.0;

            function traceBay() {
                const p0x = padX + slope, p0y = topY;
                const p1x = w - padX - slope, p1y = topY;
                const p2x = w - padX, p2y = botY;
                const p3x = padX, p3y = botY;

                ctx.beginPath();
                ctx.moveTo((p0x + p1x) * 0.5, p0y);
                ctx.arcTo(p1x, p1y, p2x, p2y, cr);
                ctx.arcTo(p2x, p2y, p3x, p3y, cr);
                ctx.arcTo(p3x, p3y, p0x, p0y, cr);
                ctx.arcTo(p0x, p0y, p1x, p1y, cr);
                ctx.closePath();
            }

            // Outer soft accent aura surrounding the closed /_____________\ island
            ctx.save();
            traceBay();
            ctx.lineWidth = 5.0;
            ctx.lineJoin = "round";
            ctx.strokeStyle = ColorUtils.applyAlpha(theme.accent, 0.22 + 0.16 * bayCanvas.flare);
            ctx.stroke();
            ctx.restore();

            // Rich smoked-glass fill + warm bottom-up accent glow clipped cleanly inside trapezoid
            ctx.save();
            traceBay();
            ctx.fillStyle = bayCanvas.bg;
            ctx.fill();
            ctx.clip();

            const grad = ctx.createLinearGradient(0, topY, 0, botY);
            grad.addColorStop(0.0, Qt.rgba(1.0, 1.0, 1.0, 0.05));
            grad.addColorStop(0.35, ColorUtils.applyAlpha(theme.accent, 0.05));
            grad.addColorStop(0.72, ColorUtils.applyAlpha(theme.accent, 0.22));
            grad.addColorStop(1.0, ColorUtils.applyAlpha(theme.accent, 0.46));
            ctx.fillStyle = grad;
            ctx.fillRect(0, 0, w, h);

            // Inner perimeter floor & bevel bloom
            traceBay();
            ctx.lineWidth = 6.0;
            ctx.lineJoin = "round";
            ctx.strokeStyle = ColorUtils.applyAlpha(theme.accent, 0.18 + 0.18 * bayCanvas.flare);
            ctx.stroke();
            ctx.restore();

            // Full 4-sided crisp glowing accent trapezoid outline with center-outward corner flare
            const wavePhase = (bayCanvas.gp >= 0.0 && bayCanvas.gp <= 1.05) ? Math.sin(Math.min(1.0, bayCanvas.gp) * Math.PI) : 0.0;
            traceBay();
            ctx.lineWidth = 1.5;
            ctx.lineJoin = "round";
            ctx.strokeStyle = wavePhase > 0.02
                ? ColorUtils.mix(ColorUtils.mix("#ffffff", theme.accent, 0.35), bayCanvas.bd, wavePhase * 0.55)
                : bayCanvas.bd;
            ctx.stroke();

            // Bidirectional center-outward laser shockwave splitting across trapezoid floor (<- • ->)
            if (bayCanvas.gp >= 0.0 && bayCanvas.gp <= 1.08) {
                const prog = Math.min(1.0, bayCanvas.gp);
                const fade = 1.0 - Math.pow(prog, 2.2) * 0.45;
                const midX = w * 0.5;
                const leftCorner = padX + cr;
                const rightCorner = w - padX - cr;
                const halfSpan = Math.max(10, rightCorner - midX);
                const lx = midX - halfSpan * prog;
                const rx = midX + halfSpan * prog;

                // Leftward comet head
                const lGrad = ctx.createLinearGradient(lx - 26, botY, lx + 42, botY);
                lGrad.addColorStop(0.0, "transparent");
                lGrad.addColorStop(0.28, ColorUtils.applyAlpha(ColorUtils.mix("#ffffff", theme.accent, 0.52), 0.92 * fade));
                lGrad.addColorStop(0.55, ColorUtils.applyAlpha(theme.accent, 0.78 * fade));
                lGrad.addColorStop(0.82, ColorUtils.applyAlpha(theme.secondary, 0.42 * fade));
                lGrad.addColorStop(1.0, "transparent");
                ctx.beginPath();
                ctx.moveTo(leftCorner, botY);
                ctx.lineTo(midX, botY);
                ctx.lineWidth = 2.8;
                ctx.strokeStyle = lGrad;
                ctx.stroke();

                // Rightward comet head
                const rGrad = ctx.createLinearGradient(rx - 42, botY, rx + 26, botY);
                rGrad.addColorStop(0.0, "transparent");
                rGrad.addColorStop(0.18, ColorUtils.applyAlpha(theme.secondary, 0.42 * fade));
                rGrad.addColorStop(0.45, ColorUtils.applyAlpha(theme.accent, 0.78 * fade));
                rGrad.addColorStop(0.72, ColorUtils.applyAlpha(ColorUtils.mix("#ffffff", theme.accent, 0.52), 0.92 * fade));
                rGrad.addColorStop(1.0, "transparent");
                ctx.beginPath();
                ctx.moveTo(midX, botY);
                ctx.lineTo(rightCorner, botY);
                ctx.lineWidth = 2.8;
                ctx.strokeStyle = rGrad;
                ctx.stroke();
            }

            // Hover-expanding reticle brackets along angled corners
            if (bayCanvas.flare > 0.02) {
                const col = ColorUtils.applyAlpha(theme.accent, 0.85 * bayCanvas.flare);
                ctx.strokeStyle = col;
                ctx.lineWidth = 1.5;
                const off = 2.0 * bayCanvas.flare;
                // Bottom-left bracket
                ctx.beginPath();
                ctx.moveTo(padX - off, botY - 6);
                ctx.lineTo(padX - off, botY);
                ctx.lineTo(padX + 12, botY);
                ctx.stroke();
                // Bottom-right bracket
                ctx.beginPath();
                ctx.moveTo(w - padX + off, botY - 6);
                ctx.lineTo(w - padX + off, botY);
                ctx.lineTo(w - padX - 12, botY);
                ctx.stroke();
            }
        }
    }

    RowLayout {
        id: rowLayout
        anchors {
            verticalCenter: parent.verticalCenter
            verticalCenterOffset: 0
            horizontalCenter: parent.horizontalCenter
        }
        spacing: 11

        // CPU % + micro fill bar + live bi-tonal gradient sparkline
        RowLayout {
            spacing: 6

            ColumnLayout {
                spacing: 1
                Layout.alignment: Qt.AlignVCenter
                RowLayout {
                    spacing: 4
                    StyledText {
                        text: "▲"
                        font.family: theme.monoFont
                        font.pixelSize: theme.fsMicro
                        color: root.cpuPct >= 85 ? theme.error : theme.accent
                        Layout.alignment: Qt.AlignVCenter
                    }
                    StyledText {
                        text: `${root.cpuPct}%`
                        font.family: theme.monoFont
                        font.pixelSize: theme.fsMain
                        font.weight: Font.Bold
                        color: root.cpuPct >= 85 ? theme.error : theme.textPrimary
                        Layout.alignment: Qt.AlignVCenter
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitWidth: 38
                    height: 1.5
                    color: ColorUtils.applyAlpha(theme.dividerColor, 0.5)
                    Rectangle {
                        height: parent.height
                        width: Math.max(2, parent.width * Math.max(0, Math.min(1, ResourceUsage.cpuUsage || 0)))
                        color: root.cpuPct >= 85 ? theme.error : theme.accent
                        Behavior on width { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                    }
                }
            }

            Canvas {
                id: miniSpark
                implicitWidth: 52
                implicitHeight: 18
                Layout.alignment: Qt.AlignVCenter
                readonly property color pri: root.cpuPct >= 85 ? theme.error : theme.accent
                readonly property color sec: theme.secondary
                onPriChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d");
                    const w = width;
                    const h = height;
                    ctx.clearRect(0, 0, w, h);
                    const pts = ResourceUsage.cpuUsageHistory || [];
                    const count = Math.min(24, pts.length);
                    if (count < 2) return;

                    const slice = pts.slice(pts.length - count);
                    let peak = 0;
                    for (let i = 0; i < count; i++) {
                        if (slice[i] > peak) peak = slice[i];
                    }
                    const ceiling = peak < 0.25 ? 0.30 : (peak < 0.55 ? 0.65 : 1.0);

                    ctx.beginPath();
                    let lastX = 0;
                    let lastY = h - 2;
                    for (let i = 0; i < count; i++) {
                        const x = (i / (count - 1)) * (w - 2) + 1;
                        const norm = Math.max(0, Math.min(1, slice[i] / ceiling));
                        const y = h - 2 - norm * (h - 4);
                        if (i === 0) ctx.moveTo(x, y);
                        else ctx.lineTo(x, y);
                        lastX = x;
                        lastY = y;
                    }

                    const lineGrad = ctx.createLinearGradient(0, 0, w, 0);
                    lineGrad.addColorStop(0.0, sec);
                    lineGrad.addColorStop(1.0, pri);
                    ctx.lineWidth = 1.4;
                    ctx.strokeStyle = lineGrad;
                    ctx.stroke();

                    ctx.lineTo(lastX, h);
                    ctx.lineTo(1, h);
                    ctx.closePath();
                    const fillGrad = ctx.createLinearGradient(0, 2, 0, h);
                    fillGrad.addColorStop(0.0, ColorUtils.applyAlpha(pri, 0.28));
                    fillGrad.addColorStop(1.0, ColorUtils.applyAlpha(sec, 0.03));
                    ctx.fillStyle = fillGrad;
                    ctx.fill();

                    // Live cursor tip with soft telemetry halo
                    ctx.beginPath();
                    ctx.arc(lastX, lastY, 4.0, 0, Math.PI * 2);
                    ctx.fillStyle = ColorUtils.applyAlpha(pri, 0.28);
                    ctx.fill();
                    ctx.beginPath();
                    ctx.arc(lastX, lastY, 2.0, 0, Math.PI * 2);
                    ctx.fillStyle = pri;
                    ctx.fill();
                }
            }
        }

        StyledText {
            text: "•"
            font.family: theme.monoFont
            font.pixelSize: theme.fsMicro
            color: ColorUtils.applyAlpha(theme.accent, 0.55)
            Layout.alignment: Qt.AlignVCenter
        }

        // Explicitly labeled CPU & GPU temperatures
        RowLayout {
            spacing: 8
            RowLayout {
                spacing: 3
                MaterialSymbol {
                    text: "device_thermostat"
                    iconSize: theme.iconSmall
                    fill: 1
                    color: root.cpuTempNum >= 85 ? theme.error : (root.cpuTempNum >= 70 ? theme.warning : theme.accent)
                    Layout.alignment: Qt.AlignVCenter
                }
                StyledText {
                    text: "CPU"
                    font.family: theme.monoFont
                    font.pixelSize: theme.fsMicro
                    font.weight: Font.Bold
                    color: theme.textMuted
                    Layout.alignment: Qt.AlignVCenter
                }
                StyledText {
                    text: `${ResourceUsage.cpuTemp}°C`
                    font.family: theme.monoFont
                    font.pixelSize: theme.fsMain
                    font.weight: Font.DemiBold
                    color: root.cpuTempNum >= 85 ? theme.error : theme.textPrimary
                    Layout.alignment: Qt.AlignVCenter
                }
            }

            RowLayout {
                visible: root.hasGpuTemp
                spacing: 3
                StyledText {
                    text: "GPU"
                    font.family: theme.monoFont
                    font.pixelSize: theme.fsMicro
                    font.weight: Font.Bold
                    color: theme.textMuted
                    Layout.alignment: Qt.AlignVCenter
                }
                StyledText {
                    text: `${ResourceUsage.gpuTemp}°C`
                    font.family: theme.monoFont
                    font.pixelSize: theme.fsMain
                    font.weight: Font.DemiBold
                    color: root.gpuTempNum >= 85 ? theme.error : theme.textPrimary
                    Layout.alignment: Qt.AlignVCenter
                }
            }
        }

        StyledText {
            text: "•"
            font.family: theme.monoFont
            font.pixelSize: theme.fsMicro
            color: ColorUtils.applyAlpha(theme.accent, 0.55)
            Layout.alignment: Qt.AlignVCenter
        }

        // RAM Used + fullness micro-bar
        ColumnLayout {
            spacing: 1
            Layout.alignment: Qt.AlignVCenter
            RowLayout {
                spacing: 4
                MaterialSymbol {
                    text: "memory"
                    iconSize: theme.iconSmall
                    fill: 1
                    color: theme.secondary
                    Layout.alignment: Qt.AlignVCenter
                }
                StyledText {
                    text: `${root.ramUsedStr} GiB`
                    font.family: theme.monoFont
                    font.pixelSize: theme.fsMain
                    font.weight: Font.DemiBold
                    color: theme.textPrimary
                    Layout.alignment: Qt.AlignVCenter
                }
            }
            Rectangle {
                Layout.fillWidth: true
                implicitWidth: 56
                height: 1.5
                color: ColorUtils.applyAlpha(theme.dividerColor, 0.5)
                Rectangle {
                    height: parent.height
                    width: Math.max(2, parent.width * root.memFrac)
                    color: root.memFrac >= 0.88 ? theme.warning : theme.secondary
                    Behavior on width { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                }
            }
        }

        StyledText {
            text: "•"
            font.family: theme.monoFont
            font.pixelSize: theme.fsMicro
            color: ColorUtils.applyAlpha(theme.accent, 0.55)
            Layout.alignment: Qt.AlignVCenter
        }

        // Reactive Network Throughput with live activity pulse
        RowLayout {
            spacing: 4
            StyledText {
                id: netArrows
                text: "⇅"
                font.family: theme.monoFont
                font.pixelSize: theme.fsMain
                font.weight: Font.Bold
                color: root.netActive ? theme.secondary : theme.accent
                Behavior on color { ColorAnimation { duration: 220 } }
                SequentialAnimation on opacity {
                    running: root.netActive && GlobalStates.barOpen && !GlobalStates.screenLocked
                    loops: Animation.Infinite
                    NumberAnimation { from: 1.0; to: 0.40; duration: 420; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.40; to: 1.0; duration: 420; easing.type: Easing.InOutSine }
                }
                Layout.alignment: Qt.AlignVCenter
            }
            StyledText {
                text: root.netRateStr
                font.family: theme.monoFont
                font.pixelSize: theme.fsMain
                font.weight: Font.DemiBold
                color: root.netActive ? theme.textPrimary : theme.textSecondary
                Layout.alignment: Qt.AlignVCenter
            }
        }
    }

    ResourcesPopup {
        hoverTarget: root
    }
}
