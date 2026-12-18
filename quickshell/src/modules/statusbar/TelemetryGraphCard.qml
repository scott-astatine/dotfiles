pragma ComponentBehavior: Bound

import "../../core"
import "../../components"
import "../../core/functions"
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: card
    required property string title
    required property string subtitle
    required property string headline
    required property string footline
    required property var history
    property color accentCol: theme.accent

    BarTheme { id: theme }

    Layout.fillWidth: true
    Layout.preferredWidth: 192
    Layout.preferredHeight: 92
    radius: 6
    color: theme.cardBg
    border.width: 1
    border.color: theme.pillBorder

    onHistoryChanged: graphCanvas.requestPaint()

    ColumnLayout {
        anchors {
            fill: parent
            margins: 8
        }
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            StyledText {
                text: card.title
                font.family: theme.monoFont
                font.pixelSize: 10
                font.weight: Font.Bold
                color: theme.textSecondary
            }
            StyledText {
                text: card.subtitle
                font.family: theme.monoFont
                font.pixelSize: 9
                color: theme.textMuted
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
            }
        }

        RowLayout {
            Layout.fillWidth: true
            StyledText {
                text: card.headline
                font.family: theme.monoFont
                font.pixelSize: 15
                font.weight: Font.Bold
                color: theme.textPrimary
            }
            StyledText {
                text: card.footline
                font.family: theme.monoFont
                font.pixelSize: 10
                color: theme.textSecondary
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
            }
        }

        Canvas {
            id: graphCanvas
            Layout.fillWidth: true
            Layout.fillHeight: true
            readonly property var pts: card.history || []
            readonly property color strokeCol: card.accentCol
            onPtsChanged: requestPaint()
            onStrokeColChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d");
                const w = width;
                const h = height;
                ctx.clearRect(0, 0, w, h);
                if (w <= 4 || h <= 4) return;

                // Horizontal grid rules
                ctx.strokeStyle = ColorUtils.applyAlpha(theme.dividerColor, 0.7);
                ctx.lineWidth = 1;
                for (let g = 1; g <= 2; g++) {
                    const gy = Math.round((h * g) / 3) + 0.5;
                    ctx.beginPath();
                    ctx.moveTo(0, gy);
                    ctx.lineTo(w, gy);
                    ctx.stroke();
                }

                const data = graphCanvas.pts;
                const count = data.length;
                if (count < 2) return;

                const padY = 4;
                const spanH = Math.max(4, h - padY * 2);

                let peak = 0.0;
                for (let i = 0; i < count; i++) {
                    const v = Math.max(0, Number(data[i]) || 0);
                    if (v > peak) peak = v;
                }
                const scaleTop = peak < 0.25 ? 0.30 : (peak < 0.55 ? 0.65 : 1.0);

                ctx.beginPath();
                let lastX = 0;
                let lastY = h - padY;
                for (let i = 0; i < count; i++) {
                    const x = (i / (count - 1)) * (w - 3) + 1.5;
                    const norm = Math.max(0, Math.min(1, (Number(data[i]) || 0) / scaleTop));
                    const y = (h - padY) - norm * spanH;
                    if (i === 0) ctx.moveTo(x, y);
                    else ctx.lineTo(x, y);
                    lastX = x;
                    lastY = y;
                }

                ctx.lineWidth = 1.6;
                ctx.strokeStyle = strokeCol;
                ctx.stroke();

                ctx.lineTo(lastX, h);
                ctx.lineTo(1.5, h);
                ctx.closePath();
                const grad = ctx.createLinearGradient(0, padY, 0, h);
                grad.addColorStop(0.0, ColorUtils.applyAlpha(strokeCol, 0.34));
                grad.addColorStop(1.0, ColorUtils.applyAlpha(strokeCol, 0.02));
                ctx.fillStyle = grad;
                ctx.fill();

                ctx.beginPath();
                ctx.arc(lastX, lastY, 2.5, 0, Math.PI * 2);
                ctx.fillStyle = strokeCol;
                ctx.fill();
            }
        }
    }
}
