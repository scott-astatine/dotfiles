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

    readonly property color _darkBase: ColorUtils.mix("#090b0f", Appearance.semantic.background, 0.48)

    // Chamfered pane glass fill (fits the mockup's smoked dark glass panels cleanly)
    readonly property color paneBg: ColorUtils.applyAlpha(
        ColorUtils.mix(_darkBase, Appearance.glass.panelBg, 0.58),
        Math.max(0.68, Math.min(0.84, Appearance.glassPanelOpacity + 0.24))
    )
    readonly property color cardBg: ColorUtils.applyAlpha(
        ColorUtils.mix("#0e1016", Appearance.semantic.surface, 0.50),
        Math.max(0.54, Math.min(0.70, Appearance.glassCardOpacity + 0.28))
    )
    readonly property color cardFocusBg: ColorUtils.applyAlpha(
        ColorUtils.mix(Appearance.semantic.primary, "#14161e", 0.22),
        Math.max(0.68, Math.min(0.82, Appearance.glassCardOpacity + 0.40))
    )
    readonly property color chipBg: ColorUtils.applyAlpha(
        ColorUtils.mix(_darkBase, Appearance.glass.cardBg, 0.48),
        Math.max(0.56, Math.min(0.72, Appearance.glassCardOpacity + 0.28))
    )

    readonly property color borderSoft: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.34)
    readonly property color borderStrong: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.78)
    readonly property color borderBright: ColorUtils.mix("#ffffff", Appearance.semantic.primary, 0.36)
    readonly property color innerGlow: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.16)
    readonly property color dividerColor: Appearance.glass.divider

    readonly property color textPrimary: Appearance.semantic.textPrimary
    readonly property color textSecondary: Appearance.semantic.textSecondary
    readonly property color textMuted: Appearance.semantic.textMuted

    readonly property string uiFont: Appearance.font.family.main
    readonly property string monoFont: Appearance.font.family.monospace
    readonly property string iconFont: Appearance.font.family.iconMaterial
}
