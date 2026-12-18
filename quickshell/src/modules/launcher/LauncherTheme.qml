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
    readonly property color tertiary: Appearance.semantic.tertiary

    readonly property color _darkBase: ColorUtils.mix("#080a0e", Appearance.semantic.background, 0.55)

    // Cockpit Visor Shield glass shape (translucent smoked canopy over compositor blur)
    readonly property color visorShellBg: ColorUtils.applyAlpha(
        ColorUtils.mix("#07090d", Appearance.semantic.background, 0.45),
        Math.max(0.32, Math.min(0.46, Appearance.glassPanelOpacity * 0.55 + 0.14))
    )
    readonly property color visorShellEdgeBg: ColorUtils.applyAlpha(
        ColorUtils.mix("#040508", Appearance.semantic.background, 0.35),
        Math.max(0.42, Math.min(0.58, Appearance.glassPanelOpacity * 0.65 + 0.20))
    )
    readonly property color visorShellBorder: ColorUtils.applyAlpha(accentBright, 0.44)

    readonly property color panelBg: ColorUtils.applyAlpha(
        ColorUtils.mix(_darkBase, Appearance.glass.panelBg, 0.65),
        Math.max(0.54, Math.min(0.68, Appearance.glassPanelOpacity + 0.14))
    )
    readonly property color cardBg: ColorUtils.applyAlpha(
        ColorUtils.mix("#0c0e13", Appearance.semantic.surface, 0.52),
        Math.max(0.46, Math.min(0.60, Appearance.glassCardOpacity + 0.20))
    )
    readonly property color cardFocusBg: ColorUtils.applyAlpha(
        ColorUtils.mix(Appearance.semantic.primary, "#11131a", 0.22),
        Math.max(0.62, Math.min(0.76, Appearance.glassCardOpacity + 0.34))
    )
    readonly property color chipBg: ColorUtils.applyAlpha(
        ColorUtils.mix(_darkBase, Appearance.glass.cardBg, 0.50),
        Math.max(0.42, Math.min(0.56, Appearance.glassCardOpacity + 0.16))
    )
    readonly property color chipHoverBg: ColorUtils.applyAlpha(
        ColorUtils.mix(Appearance.semantic.primary, "#151720", 0.28),
        0.68
    )

    readonly property color borderSoft: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.28)
    readonly property color borderStrong: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.72)
    readonly property color borderBright: ColorUtils.mix("#ffffff", Appearance.semantic.primary, 0.36)
    readonly property color dividerColor: Appearance.glass.divider

    readonly property color textPrimary: Appearance.semantic.textPrimary
    readonly property color textSecondary: Appearance.semantic.textSecondary
    readonly property color textMuted: Appearance.semantic.textMuted
    readonly property color danger: Appearance.semantic.destructive

    readonly property string uiFont: Appearance.font.family.main
    readonly property string monoFont: Appearance.font.family.monospace
    readonly property string iconFont: Appearance.font.family.iconMaterial
}
