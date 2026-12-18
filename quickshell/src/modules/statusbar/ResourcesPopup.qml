pragma ComponentBehavior: Bound

import "../../core"
import "../../components"
import "../../services"
import "../../core/functions"
import QtQuick
import QtQuick.Layouts

StyledPopup {
    id: root
    readonly property var theme: hudTheme
    chamfer: 12
    topGap: 2
    panelColor: theme.bayBg

    function formatGiB(kb) {
        return (Math.max(0, Number(kb) || 0) / (1024 * 1024)).toFixed(1);
    }

    function formatMbToGiB(mb) {
        return (Math.max(0, Number(mb) || 0) / 1024.0).toFixed(1);
    }

    ColumnLayout {
        id: deckCol
        width: 604
        spacing: 8

        // Header status strip
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            MaterialSymbol {
                text: "monitoring"
                iconSize: 16
                fill: 1
                color: theme.accent
            }
            StyledText {
                text: "SYSTEM TELEMETRY DECK"
                font.family: theme.monoFont
                font.pixelSize: 11
                font.weight: Font.Bold
                color: theme.textPrimary
            }
            StyledText {
                text: `UP ${DateTime.uptime}  //  ${SystemInfo.kernelVersion || "LINUX"}`
                font.family: theme.monoFont
                font.pixelSize: 10
                color: theme.textSecondary
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: theme.dividerColor
        }

        // 2x3 Multi-Metric Telemetry Grid
        GridLayout {
            Layout.fillWidth: true
            columns: 3
            rowSpacing: 8
            columnSpacing: 8

            TelemetryGraphCard {
                title: "CPU LOAD"
                subtitle: "PKG AVG"
                headline: `${Math.round((ResourceUsage.cpuUsage || 0) * 100)}%`
                footline: "UTIL"
                history: ResourceUsage.cpuUsageHistory
                accentCol: (ResourceUsage.cpuUsage >= 0.85) ? theme.error : theme.accent
            }

            TelemetryGraphCard {
                title: "CPU TEMP"
                subtitle: "x86_pkg"
                headline: `${ResourceUsage.cpuTemp}°C`
                footline: Number(ResourceUsage.cpuTemp) >= 85 ? "HOT" : "NOMINAL"
                history: ResourceUsage.cpuTempHistory
                accentCol: Number(ResourceUsage.cpuTemp) >= 85 ? theme.error : theme.warning
            }

            TelemetryGraphCard {
                visible: ResourceUsage.gpuAvailable
                title: "GPU LOAD"
                subtitle: ResourceUsage.gpuName || "GPU"
                headline: `${Math.round((ResourceUsage.gpuUsage || 0) * 100)}%`
                footline: "CORE"
                history: ResourceUsage.gpuUsageHistory
                accentCol: theme.secondary
            }

            TelemetryGraphCard {
                visible: ResourceUsage.gpuAvailable
                title: "GPU TEMP"
                subtitle: ResourceUsage.gpuName ? "NVIDIA" : "GPU"
                headline: `${ResourceUsage.gpuTemp}°C`
                footline: Number(ResourceUsage.gpuTemp) >= 85 ? "HOT" : "THERMAL"
                history: ResourceUsage.gpuTempHistory
                accentCol: Number(ResourceUsage.gpuTemp) >= 85 ? theme.error : theme.tertiary
            }

            TelemetryGraphCard {
                title: "RAM USAGE"
                subtitle: ResourceUsage.swapTotal > 1 ? `SWP ${root.formatGiB(ResourceUsage.swapUsed)}G` : "PHYS"
                headline: `${root.formatGiB(ResourceUsage.memoryUsed)} GiB`
                footline: `/ ${root.formatGiB(ResourceUsage.memoryTotal)} GiB`
                history: ResourceUsage.memoryUsageHistory
                accentCol: (ResourceUsage.memoryUsedPercentage >= 0.90) ? theme.warning : theme.secondary
            }

            TelemetryGraphCard {
                visible: ResourceUsage.gpuAvailable
                title: "VRAM USAGE"
                subtitle: "GPU MEM"
                headline: `${root.formatMbToGiB(ResourceUsage.vramUsedMb)} GiB`
                footline: `/ ${root.formatMbToGiB(ResourceUsage.vramTotalMb)} GiB`
                history: ResourceUsage.vramUsageHistory
                accentCol: theme.accent
            }
        }

        // Full-width Dual-Trace Network I/O Card
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 74
            radius: 6
            color: theme.cardBg
            border.width: 1
            border.color: theme.pillBorder

            Connections {
                target: ResourceUsage
                function onNetRxHistoryChanged() {
                    netCanvas.requestPaint();
                }
            }

            ColumnLayout {
                anchors {
                    fill: parent
                    margins: 8
                }
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    StyledText {
                        text: "NETWORK I/O"
                        font.family: theme.monoFont
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: theme.textSecondary
                    }

                    RowLayout {
                        spacing: 4
                        StyledText {
                            text: "↓ RX"
                            font.family: theme.monoFont
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: theme.secondary
                        }
                        StyledText {
                            text: ResourceUsage.formatRate(ResourceUsage.netRxBytesPerSec)
                            font.family: theme.monoFont
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: theme.textPrimary
                        }
                    }

                    RowLayout {
                        spacing: 4
                        StyledText {
                            text: "↑ TX"
                            font.family: theme.monoFont
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: theme.accent
                        }
                        StyledText {
                            text: ResourceUsage.formatRate(ResourceUsage.netTxBytesPerSec)
                            font.family: theme.monoFont
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: theme.textPrimary
                        }
                    }

                    StyledText {
                        text: `TOTAL ${ResourceUsage.formatRate(ResourceUsage.netTotalBytesPerSec)}`
                        font.family: theme.monoFont
                        font.pixelSize: 10
                        color: theme.textMuted
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                    }
                }

                Canvas {
                    id: netCanvas
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d");
                        const w = width;
                        const h = height;
                        ctx.clearRect(0, 0, w, h);
                        if (w <= 4 || h <= 4) return;

                        const rx = ResourceUsage.netRxHistory || [];
                        const tx = ResourceUsage.netTxHistory || [];

                        function drawSeries(arr, col, fillAlpha) {
                            const count = arr.length;
                            if (count < 2) return;
                            ctx.beginPath();
                            let lastX = 0;
                            for (let i = 0; i < count; i++) {
                                const x = (i / (count - 1)) * (w - 3) + 1.5;
                                const norm = Math.max(0, Math.min(1, Number(arr[i]) || 0));
                                const y = (h - 2) - norm * Math.max(4, h - 5);
                                if (i === 0) ctx.moveTo(x, y);
                                else ctx.lineTo(x, y);
                                lastX = x;
                            }
                            ctx.lineWidth = 1.4;
                            ctx.strokeStyle = col;
                            ctx.stroke();

                            ctx.lineTo(lastX, h);
                            ctx.lineTo(1.5, h);
                            ctx.closePath();
                            ctx.fillStyle = ColorUtils.applyAlpha(col, fillAlpha);
                            ctx.fill();
                        }

                        drawSeries(rx, theme.secondary, 0.22);
                        drawSeries(tx, theme.accent, 0.16);
                    }
                }
            }
        }
    }
}
