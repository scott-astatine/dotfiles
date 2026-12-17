pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import QtQuick

/**
 * Semantic theme adapter binding LockScreen HUD strictly to Appearance.semantic and Appearance.glass.
 */
QtObject {
    id: root

    // Smoked dark glass surfaces for crisp legibility over unblurred wallpapers
    readonly property color frameBg: ColorUtils.applyAlpha(
        ColorUtils.mix(Appearance.semantic.background, Appearance.glass.panelBg, 0.70),
        0.80
    )
    readonly property color cardBg: ColorUtils.applyAlpha(
        ColorUtils.mix(Appearance.semantic.surface, Appearance.glass.cardBg, 0.65),
        0.68
    )
    readonly property color expandedFrameBg: ColorUtils.applyAlpha(Appearance.semantic.background, 0.90)
    readonly property color pillBg: ColorUtils.applyAlpha(Appearance.semantic.surface, 0.72)
    readonly property color inputBg: ColorUtils.applyAlpha(Appearance.semantic.background, 0.56)
    readonly property color keycapBg: Appearance.glass.keycapBg
    readonly property color keycapBorder: Appearance.glass.keycapBorder
    readonly property color floatingBg: ColorUtils.applyAlpha(Appearance.semantic.surfaceSecondary, 0.74)

    // Chamfered frame & crosshair colors
    readonly property color borderCyan: Appearance.semantic.primary
    readonly property color borderViolet: Appearance.semantic.secondary
    readonly property color borderMagenta: Appearance.semantic.tertiary
    readonly property color cornerGlow: Appearance.semantic.focusIndicator
    readonly property color cardBorder: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.34)
    readonly property color dividerColor: Appearance.glass.divider

    // Typography & accents
    readonly property color textPrimary: Appearance.semantic.textPrimary
    readonly property color textSecondary: Appearance.semantic.textSecondary
    readonly property color textMuted: Appearance.semantic.textMuted
    readonly property color accentPrimary: Appearance.semantic.primary
    readonly property color accentSecondary: Appearance.semantic.secondary
    readonly property color accentTertiary: Appearance.semantic.tertiary
    readonly property color accentForeground: Appearance.semantic.accentForeground
    readonly property color hoverRowBg: ColorUtils.applyAlpha(Appearance.semantic.hoverBg, 0.52)

    // Status indicators
    readonly property color warningColor: Appearance.semantic.warning
    readonly property color dangerColor: Appearance.semantic.destructive
    readonly property color dangerBg: Appearance.semantic.destructiveContainer
    readonly property color successColor: Appearance.semantic.success

    // Fonts
    readonly property string uiFont: Appearance.font.family.main
    readonly property string monoFont: Appearance.font.family.monospace
    readonly property string numbersFont: Appearance.font.family.numbers
}
