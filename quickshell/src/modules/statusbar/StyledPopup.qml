pragma ComponentBehavior: Bound

import "../../core"
import "../../components"
import "../../core/functions"
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland

/**
 * Shared chamfered glass HUD hover popup with cursor-bridge grace period,
 * smooth center-top expanding reveal, and viewport edge clamping.
 */
Item {
    id: root

    property Item hoverTarget
    default property alias contentData: contentSlot.data
    property real popupBackgroundMargin: 0
    property bool active: false
    property bool keepOpen: false
    property bool bridgeHover: true
    property real chamfer: 11
    property real topGap: 4
    property color panelColor: theme.popoverBg
    property color borderColor: theme.pillBorderStrong

    readonly property bool targetHovered: Boolean(hoverTarget && hoverTarget.containsMouse)
    property bool _popupHovered: false
    property bool _shown: false

    BarTheme { id: theme }
    readonly property alias hudTheme: theme

    function _syncWantOpen() {
        const want = root.active || root.keepOpen || root.targetHovered || (root.bridgeHover && root._popupHovered);
        if (want) {
            closeGraceTimer.stop();
            closeAnimTimer.stop();
            root._shown = true;
        } else {
            closeGraceTimer.restart();
        }
    }

    onActiveChanged: _syncWantOpen()
    onKeepOpenChanged: _syncWantOpen()
    onTargetHoveredChanged: _syncWantOpen()
    on_PopupHoveredChanged: _syncWantOpen()

    Timer {
        id: closeGraceTimer
        interval: 150
        repeat: false
        onTriggered: {
            if (!root.active && !root.keepOpen && !root.targetHovered && !(root.bridgeHover && root._popupHovered)) {
                popupLoader.closing = true;
                closeAnimTimer.restart();
            }
        }
    }

    Timer {
        id: closeAnimTimer
        interval: 150
        repeat: false
        onTriggered: {
            popupLoader.closing = false;
            root._shown = false;
        }
    }

    // Invisible staging container for default property children until PanelWindow mounts
    Item {
        id: contentSlot
        visible: false
    }

    LazyLoader {
        id: popupLoader
        property bool closing: false
        active: root._shown && Boolean(root.hoverTarget)

        component: PanelWindow {
            id: popupWindow
            color: "transparent"

            readonly property ShellScreen targetScreen: root.QsWindow?.window?.screen ?? null
            readonly property real screenW: targetScreen?.width ?? 1920
            readonly property real pad: 10
            readonly property real contentW: Math.max(40, contentHost.childrenRect.width || contentHost.implicitWidth)
            readonly property real contentH: Math.max(24, contentHost.childrenRect.height || contentHost.implicitHeight)
            readonly property real panelW: contentW + pad * 2
            readonly property real panelH: contentH + pad * 2

            anchors {
                top: !Config.options.bar.bottom
                bottom: Config.options.bar.bottom
                left: true
            }

            implicitWidth: panelW + Appearance.sizes.elevationMargin * 2
            implicitHeight: panelH + Appearance.sizes.elevationMargin * 2

            mask: Region {
                item: popupFrame
            }

            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            margins {
                left: {
                    const win = root.QsWindow?.window;
                    if (!win || !root.hoverTarget) return 8;
                    const mapped = win.contentItem.mapFromItem(
                        root.hoverTarget,
                        (root.hoverTarget.width - panelW) / 2,
                        0
                    );
                    const rawX = mapped.x - Appearance.sizes.elevationMargin;
                    const maxX = Math.max(8, screenW - implicitWidth - 8);
                    return Math.max(8, Math.min(maxX, rawX));
                }
                top: Appearance.sizes.barHeight + root.topGap - Appearance.sizes.elevationMargin
                bottom: Appearance.sizes.barHeight + root.topGap - Appearance.sizes.elevationMargin
            }

            WlrLayershell.namespace: "quickshell:popup"
            WlrLayershell.layer: WlrLayer.Overlay

            property real reveal: 0.0
            Component.onCompleted: {
                // Reparent declared visual children cleanly into the popup card
                const kids = [];
                for (let i = 0; i < contentSlot.children.length; i++) kids.push(contentSlot.children[i]);
                for (let i = 0; i < kids.length; i++) kids[i].parent = contentHost;
                reveal = 1.0;
            }
            Component.onDestruction: {
                const kids = [];
                for (let i = 0; i < contentHost.children.length; i++) kids.push(contentHost.children[i]);
                for (let i = 0; i < kids.length; i++) kids[i].parent = contentSlot;
            }

            Connections {
                target: popupLoader
                function onClosingChanged() {
                    popupWindow.reveal = popupLoader.closing ? 0.0 : 1.0;
                }
            }

            Behavior on reveal {
                NumberAnimation {
                    duration: popupLoader.closing ? 140 : 210
                    easing.type: popupLoader.closing ? Easing.InCubic : Easing.OutCubic
                }
            }

            Item {
                id: popupFrame
                anchors {
                    fill: parent
                    margins: Appearance.sizes.elevationMargin
                }

                opacity: popupWindow.reveal
                transform: [
                    Scale {
                        origin.x: popupFrame.width * 0.5
                        origin.y: Config.options.bar.bottom ? popupFrame.height : 0
                        xScale: 0.90 + 0.10 * popupWindow.reveal
                        yScale: 0.72 + 0.28 * popupWindow.reveal
                    },
                    Translate {
                        y: (1.0 - popupWindow.reveal) * (Config.options.bar.bottom ? 10 : -10)
                    }
                ]

                HoverHandler {
                    onHoveredChanged: root._popupHovered = hovered
                }

                Canvas {
                    id: frameCanvas
                    anchors.fill: parent
                    readonly property color bg: root.panelColor
                    readonly property color bd: root.borderColor
                    readonly property real c: root.chamfer
                    onBgChanged: requestPaint()
                    onBdChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d");
                        const w = width;
                        const h = height;
                        const c = Math.min(frameCanvas.c, w * 0.22, h * 0.22);
                        ctx.clearRect(0, 0, w, h);
                        if (w <= 2 || h <= 2) return;

                        const off = 0.75;
                        ctx.beginPath();
                        ctx.moveTo(c, off);
                        ctx.lineTo(w - c, off);
                        ctx.lineTo(w - off, c);
                        ctx.lineTo(w - off, h - c);
                        ctx.lineTo(w - c, h - off);
                        ctx.lineTo(c, h - off);
                        ctx.lineTo(off, h - c);
                        ctx.lineTo(off, c);
                        ctx.closePath();

                        ctx.fillStyle = frameCanvas.bg;
                        ctx.fill();

                        ctx.lineWidth = 1.25;
                        ctx.strokeStyle = frameCanvas.bd;
                        ctx.stroke();

                        // Subtle top accent scan hairline
                        ctx.beginPath();
                        ctx.moveTo(c + 4, 1.5);
                        ctx.lineTo(w - c - 4, 1.5);
                        ctx.lineWidth = 1.5;
                        ctx.strokeStyle = ColorUtils.applyAlpha(theme.accent, 0.55);
                        ctx.stroke();
                    }
                }

                Item {
                    id: contentHost
                    anchors.centerIn: parent
                    width: popupWindow.contentW
                    height: popupWindow.contentH
                }
            }
        }
    }
}
