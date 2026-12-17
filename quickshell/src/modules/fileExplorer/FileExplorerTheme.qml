pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import QtQuick

/**
 * Pure semantic token adapter binding FileExplorer directly to the centralized
 * global Appearance theme state (no component-specific palette overrides).
 */
QtObject {
    id: root

    // Frosted glass surfaces backed by Appearance.glass + Appearance.semantic
    readonly property color frameBg: Appearance.glass.panelBg
    readonly property color expandedFrameBg: Appearance.glass.expandedPanelBg
    readonly property color expandedCardBg: Appearance.glass.cardBg
    readonly property color expandedViewportBg: Appearance.glass.expandedViewportBg
    readonly property color sidebarBg: Appearance.glass.cardBg
    readonly property color centerBg: Appearance.glass.centerBg
    readonly property color headerBg: Appearance.glass.cardBg
    readonly property color cardBg: Appearance.glass.floatingBg
    readonly property color inputBg: Appearance.glass.inputBg
    readonly property color keycapBg: Appearance.glass.keycapBg
    readonly property color keycapBorder: Appearance.glass.keycapBorder
    readonly property color tooltipBg: Appearance.glass.popoverBg
    readonly property color tooltipBorder: Appearance.glass.border

    // Frame gradients & hairlines
    readonly property color borderCyan: Appearance.semantic.tertiary
    readonly property color borderViolet: Appearance.semantic.primary
    readonly property color borderMagenta: Appearance.semantic.secondary
    readonly property color cornerGlow: Appearance.semantic.focusIndicator
    readonly property color dividerColor: Appearance.glass.divider

    // Interactive highlights
    readonly property color activeRowStart: Appearance.semantic.selectionBg
    readonly property color activeRowEnd: ColorUtils.transparentize(Appearance.semantic.selectionBg, 0.25)
    readonly property color activeRowBorder: Appearance.semantic.primary
    readonly property color hoverRowBg: ColorUtils.transparentize(Appearance.semantic.hoverBg, 0.35)
    readonly property color visualRowBg: ColorUtils.transparentize(Appearance.semantic.tertiary, 0.72)
    readonly property color visualRowBorder: Appearance.semantic.tertiary

    // Typography & icons
    readonly property color textPrimary: Appearance.semantic.textPrimary
    readonly property color textSecondary: Appearance.semantic.textSecondary
    readonly property color textMuted: Appearance.semantic.textMuted
    readonly property color accentPrimary: Appearance.semantic.primary
    readonly property color accentSecondary: Appearance.semantic.secondary
    readonly property color folderIconColor: Appearance.semantic.primary
    readonly property color fileIconColor: Appearance.semantic.textSecondary

    // Semantic status colors (hue-guarded against accent collisions)
    readonly property color badgeNormal: Appearance.semantic.primary
    readonly property color badgeVisual: Appearance.semantic.tertiary
    readonly property color badgeCommand: Appearance.semantic.secondary
    readonly property color badgeSearch: Appearance.semantic.info
    readonly property color cutTint: Appearance.semantic.warning
    readonly property color yankTint: Appearance.semantic.success
    readonly property color dangerColor: Appearance.semantic.destructive
    readonly property color dangerBg: Appearance.semantic.destructiveContainer
}
