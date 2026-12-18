pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import QtQuick

QtObject {
    id: root

    readonly property color accent: Appearance.semantic.primary
    readonly property color accentBright: ColorUtils.mix("#ffffff", Appearance.semantic.primary, 0.42)
    readonly property color accentFg: Appearance.semantic.accentForeground
    readonly property color secondary: Appearance.semantic.secondary
    readonly property color success: "#5ce08a"
    readonly property color warning: "#f2b84b"
    readonly property color error: "#f26b6b"

    readonly property color _darkBase: ColorUtils.mix("#090b0f", Appearance.semantic.background, 0.50)

    readonly property color paneBg: ColorUtils.applyAlpha(
        ColorUtils.mix(_darkBase, Appearance.glass.panelBg, 0.62),
        Math.max(0.70, Math.min(0.86, Appearance.glassPanelOpacity + 0.24))
    )
    readonly property color railBg: ColorUtils.applyAlpha(
        ColorUtils.mix("#07090d", Appearance.semantic.background, 0.46),
        Math.max(0.74, Math.min(0.88, Appearance.glassPanelOpacity + 0.28))
    )
    readonly property color cardBg: ColorUtils.applyAlpha(
        ColorUtils.mix("#0e1017", Appearance.semantic.surface, 0.52),
        Math.max(0.56, Math.min(0.72, Appearance.glassCardOpacity + 0.28))
    )
    readonly property color cardFocusBg: ColorUtils.applyAlpha(
        ColorUtils.mix(Appearance.semantic.primary, "#14161e", 0.20),
        Math.max(0.68, Math.min(0.84, Appearance.glassCardOpacity + 0.40))
    )
    readonly property color chipBg: ColorUtils.applyAlpha(
        ColorUtils.mix(_darkBase, Appearance.glass.cardBg, 0.50),
        Math.max(0.54, Math.min(0.70, Appearance.glassCardOpacity + 0.24))
    )

    readonly property color borderSoft: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.30)
    readonly property color borderStrong: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.78)
    readonly property color borderBright: ColorUtils.mix("#ffffff", Appearance.semantic.primary, 0.38)
    readonly property color dividerColor: Appearance.glass.divider

    readonly property color textPrimary: Appearance.semantic.textPrimary
    readonly property color textSecondary: Appearance.semantic.textSecondary
    readonly property color textMuted: Appearance.semantic.textMuted

    readonly property string uiFont: Appearance.font.family.main
    readonly property string monoFont: Appearance.font.family.monospace
    readonly property string iconFont: Appearance.font.family.iconMaterial
}
