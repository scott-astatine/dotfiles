pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import QtQuick

/**
 * Semantic theme adapter binding ConnectivityPanel directly to Appearance.semantic and Appearance.glass.
 */
QtObject {
    id: root

    // Frosted glass surfaces backed by Appearance.glass
    readonly property color frameBg: Appearance.glass.panelBg
    readonly property color expandedFrameBg: Appearance.glass.expandedPanelBg
    readonly property color expandedViewportBg: Appearance.glass.expandedViewportBg
    readonly property color cardBg: Appearance.glass.cardBg
    readonly property color centerBg: Appearance.glass.centerBg
    readonly property color floatingBg: Appearance.glass.floatingBg
    readonly property color inputBg: Appearance.glass.inputBg
    readonly property color keycapBg: Appearance.glass.keycapBg
    readonly property color keycapBorder: Appearance.glass.keycapBorder
    readonly property color tooltipBg: Appearance.glass.popoverBg
    readonly property color tooltipBorder: Appearance.glass.border

    // Chamfered frame gradients & hairlines
    readonly property color borderCyan: Appearance.semantic.primary
    readonly property color borderViolet: Appearance.semantic.secondary
    readonly property color borderMagenta: Appearance.semantic.tertiary
    readonly property color cornerGlow: Appearance.semantic.focusIndicator
    readonly property color dividerColor: Appearance.glass.divider

    // Highlights & interactive states
    readonly property color activeRowStart: Appearance.semantic.selectionBg
    readonly property color activeRowEnd: ColorUtils.transparentize(Appearance.semantic.selectionBg, 0.30)
    readonly property color activeRowBorder: Appearance.semantic.primary
    readonly property color hoverRowBg: ColorUtils.transparentize(Appearance.semantic.hoverBg, 0.35)

    // Typography & accents
    readonly property color textPrimary: Appearance.semantic.textPrimary
    readonly property color textSecondary: Appearance.semantic.textSecondary
    readonly property color textMuted: Appearance.semantic.textMuted
    readonly property color accentPrimary: Appearance.semantic.primary
    readonly property color accentSecondary: Appearance.semantic.secondary
    readonly property color accentTertiary: Appearance.semantic.tertiary
    readonly property color accentForeground: Appearance.semantic.accentForeground

    // Semantic statuses
    readonly property color badgeNormal: Appearance.semantic.primary
    readonly property color badgeSearch: Appearance.semantic.info
    readonly property color badgePassword: Appearance.semantic.secondary
    readonly property color warningColor: Appearance.semantic.warning
    readonly property color successColor: Appearance.semantic.success
    readonly property color dangerColor: Appearance.semantic.destructive
    readonly property color dangerBg: Appearance.semantic.destructiveContainer
}
