pragma ComponentBehavior: Bound

import "../core/functions"
import QtQuick
import QtQuick.Shapes

/**
 * Tactical chamfered optical search reticle icon (`Shape.CurveRenderer`).
 * Matches the desktop's chamfered HUD panes and hollowed glowing Arch crest.
 */
Item {
    id: root

    property color accentColor: "#e88d40"
    property color glowColor: accentColor
    property bool active: true
    property real size: 20

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    Shape {
        width: 24
        height: 24
        transformOrigin: Item.TopLeft
        scale: root.size / 24
        preferredRendererType: Shape.CurveRenderer

        // Soft outer neon halo behind the lens and handle
        ShapePath {
            fillColor: "transparent"
            strokeColor: ColorUtils.applyAlpha(root.glowColor, root.active ? 0.34 : 0.16)
            strokeWidth: 4.2
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg {
                // Chamfered 8-sided tactical optic ring
                path: "M 7.2,3.4 L 13.6,3.4 L 17.4,7.2 L 17.4,13.6 L 13.6,17.4 L 7.2,17.4 L 3.4,13.6 L 3.4,7.2 Z M 16.0,16.0 L 21.0,21.0"
            }
        }

        // Crisp chamfered optic ring + subtle smoked glass tint
        ShapePath {
            fillColor: ColorUtils.applyAlpha(root.accentColor, root.active ? 0.15 : 0.06)
            strokeColor: root.active ? root.accentColor : ColorUtils.applyAlpha(root.accentColor, 0.72)
            strokeWidth: 1.85
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg {
                path: "M 7.2,3.4 L 13.6,3.4 L 17.4,7.2 L 17.4,13.6 L 13.6,17.4 L 7.2,17.4 L 3.4,13.6 L 3.4,7.2 Z"
            }
        }

        // Angled bevel handle
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.active ? root.accentColor : ColorUtils.applyAlpha(root.accentColor, 0.72)
            strokeWidth: 2.0
            capStyle: ShapePath.RoundCap
            PathSvg {
                path: "M 15.8,15.8 L 17.9,17.9"
            }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: ColorUtils.mix("#ffffff", root.accentColor, root.active ? 0.45 : 0.25)
            strokeWidth: 2.7
            capStyle: ShapePath.RoundCap
            PathSvg {
                path: "M 18.2,18.2 L 21.0,21.0"
            }
        }

        // Inner cardinal reticle ticks + upper-left glass glint
        ShapePath {
            fillColor: "transparent"
            strokeColor: ColorUtils.applyAlpha(ColorUtils.mix("#ffffff", root.accentColor, 0.55), root.active ? 0.85 : 0.45)
            strokeWidth: 1.15
            capStyle: ShapePath.RoundCap
            PathSvg {
                path: "M 10.4,5.4 L 10.4,6.7 M 10.4,14.1 L 10.4,15.4 M 5.4,10.4 L 6.7,10.4 M 14.1,10.4 L 15.4,10.4 M 6.8,6.9 L 8.2,5.6"
            }
        }
    }

    // Center targeting core pip
    Rectangle {
        anchors.centerIn: undefined
        x: Math.round(root.size * (10.4 / 24) - width / 2)
        y: Math.round(root.size * (10.4 / 24) - height / 2)
        width: Math.max(2, Math.round(root.size * 0.13))
        height: width
        radius: width / 2
        color: ColorUtils.mix("#ffffff", root.accentColor, root.active ? 0.62 : 0.30)
        opacity: root.active ? 0.95 : 0.55

        Behavior on opacity { NumberAnimation { duration: 150 } }
    }
}
