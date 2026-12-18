pragma ComponentBehavior: Bound

import "../../../core"
import "../../../core/functions"
import QtQuick

/**
 * Centralized theme adapter binding the right sidebar command center
 * exclusively to Appearance.semantic and Appearance.glass tokens,
 * using deeper smoked-glass backing so underlying windows stay readable.
 */
QtObject {
    id: root

    // Frosted smoked-glass surfaces driven cleanly by Appearance.glassPanelOpacity / glassCardOpacity
    readonly property color frameBg: ColorUtils.applyAlpha(
        ColorUtils.mix(Appearance.semantic.background, Appearance.glass.panelBg, 0.48),
        Appearance.glassPanelOpacity
    )
    readonly property color expandedFrameBg: ColorUtils.applyAlpha(
        ColorUtils.mix(Appearance.semantic.background, Appearance.glass.expandedPanelBg, 0.50),
        Math.min(0.92, Appearance.glassPanelOpacity + 0.16)
    )
    readonly property color expandedViewportBg: Appearance.glass.expandedViewportBg
    readonly property color cardBg: ColorUtils.applyAlpha(
        ColorUtils.mix(Appearance.semantic.surface, Appearance.glass.cardBg, 0.48),
        Appearance.glassCardOpacity
    )
    readonly property color centerBg: Appearance.glass.centerBg
    readonly property color floatingBg: ColorUtils.applyAlpha(
        Appearance.semantic.surfaceSecondary,
        Math.min(0.75, Appearance.glassCardOpacity + 0.12)
    )
    readonly property color inputBg: ColorUtils.applyAlpha(
        Appearance.semantic.surfaceSecondary,
        Math.min(0.82, Appearance.glassCardOpacity + 0.18)
    )
    readonly property color keycapBg: Appearance.glass.keycapBg
    readonly property color keycapBorder: Appearance.glass.keycapBorder
    readonly property color tooltipBg: Appearance.glass.popoverBg
    readonly property color tooltipBorder: Appearance.glass.border

    // Chamfered frame gradients & card borders
    readonly property color borderCyan: Appearance.semantic.primary
    readonly property color borderViolet: Appearance.semantic.secondary
    readonly property color borderMagenta: Appearance.semantic.tertiary
    readonly property color cornerGlow: Appearance.semantic.focusIndicator
    readonly property color cardBorder: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.24)
    readonly property color dividerColor: Appearance.glass.divider

    // Highlights & active states
    readonly property color activeRowStart: Appearance.semantic.selectionBg
    readonly property color activeRowBorder: Appearance.semantic.primary
    readonly property color hoverRowBg: ColorUtils.applyAlpha(Appearance.semantic.hoverBg, 0.52)
    readonly property color pillBg: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.18)
    readonly property color pillBorder: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.52)

    // Typography & accents
    readonly property color textPrimary: Appearance.semantic.textPrimary
    readonly property color textSecondary: Appearance.semantic.textSecondary
    readonly property color textMuted: Appearance.semantic.textMuted
    readonly property color accentPrimary: Appearance.semantic.primary
    readonly property color accentSecondary: Appearance.semantic.secondary
    readonly property color accentTertiary: Appearance.semantic.tertiary
    readonly property color accentForeground: Appearance.semantic.accentForeground

    // Semantic statuses
    readonly property color warningColor: Appearance.semantic.warning
    readonly property color successColor: Appearance.semantic.success
    readonly property color infoColor: Appearance.semantic.info
    readonly property color dangerColor: Appearance.semantic.destructive
    readonly property color dangerBg: Appearance.semantic.destructiveContainer

    // Typography family & sizing helpers
    readonly property string uiFont: Appearance.font.family.main
    readonly property string monoFont: Appearance.font.family.monospace
    readonly property string iconFont: Appearance.font.family.iconMaterial
}
