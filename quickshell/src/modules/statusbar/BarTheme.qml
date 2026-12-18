pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import QtQuick

/**
 * Centralized HUD theme adapter for the top status bar and its popups.
 * Binds exclusively to Appearance.semantic and Appearance.glass tokens.
 */
QtObject {
    id: root

    // Translucent frosted smoked-glass surfaces driven by Appearance.glassPanelOpacity / glassCardOpacity
    // Blended toward deep obsidian dark backing so bar wings stay sleek even over bright wallpapers
    readonly property color _smokedBase: ColorUtils.mix("#090a0e", Appearance.semantic.background, 0.55)
    readonly property color barBg: ColorUtils.applyAlpha(
        ColorUtils.mix(_smokedBase, Appearance.glass.panelBg, 0.65),
        Math.min(0.88, Appearance.glassPanelOpacity + 0.16)
    )
    readonly property color bayBg: ColorUtils.applyAlpha(
        ColorUtils.mix("#07080c", Appearance.glass.expandedPanelBg, 0.70),
        Math.min(0.92, Appearance.glassPanelOpacity + 0.26)
    )
    readonly property color popoverBg: ColorUtils.applyAlpha(
        ColorUtils.mix(_smokedBase, Appearance.glass.popoverBg, 0.62),
        Math.min(0.92, Appearance.glassPanelOpacity + 0.28)
    )
    readonly property color cardBg: ColorUtils.applyAlpha(
        ColorUtils.mix(Appearance.semantic.surface, Appearance.glass.cardBg, 0.55),
        Math.min(0.72, Appearance.glassCardOpacity + 0.14)
    )
    readonly property color pillBg: ColorUtils.applyAlpha(
        ColorUtils.mix(_smokedBase, Appearance.glass.cardBg, 0.58),
        Math.min(0.68, Appearance.glassCardOpacity + 0.20)
    )
    readonly property color floatingBg: ColorUtils.applyAlpha(
        Appearance.semantic.surfaceSecondary,
        Math.min(0.75, Appearance.glassCardOpacity + 0.22)
    )

    // Borders & hairline glows
    readonly property color pillBorder: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.24)
    readonly property color pillBorderStrong: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.62)
    readonly property color subtleBorder: Appearance.glass.border
    readonly property color dividerColor: Appearance.glass.divider
    // Specular & gradient accents
    readonly property color specularTop: Qt.rgba(1.0, 1.0, 1.0, 0.11)
    readonly property color hairlineGlow: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.48)
    readonly property color hairlinePulse: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.92)

    // Interactive highlights
    readonly property color hoverBg: ColorUtils.applyAlpha(Appearance.semantic.hoverBg, 0.65)
    readonly property color selectionBg: Appearance.semantic.selectionBg

    // Accents & typography
    readonly property color accent: Appearance.semantic.primary
    readonly property color accentFg: Appearance.semantic.accentForeground
    readonly property color secondary: Appearance.semantic.secondary
    readonly property color tertiary: Appearance.semantic.tertiary
    readonly property color textPrimary: Appearance.semantic.textPrimary
    readonly property color textSecondary: Appearance.semantic.textSecondary
    readonly property color textMuted: Appearance.semantic.textMuted

    // Semantic statuses
    readonly property color warning: Appearance.semantic.warning
    readonly property color error: Appearance.semantic.error
    readonly property color danger: Appearance.semantic.destructive
    readonly property color success: Appearance.semantic.success
    readonly property color info: Appearance.semantic.info

    // Fonts & Bar Scale Tokens (+4px bar typography/icon bump)
    readonly property string uiFont: Appearance.font.family.main
    readonly property string monoFont: Appearance.font.family.monospace
    readonly property string iconFont: Appearance.font.family.iconMaterial

    readonly property int fsMicro: 13
    readonly property int fsSmall: 14
    readonly property int fsMain: 15
    readonly property int iconSmall: 17
    readonly property int iconMain: 18
    readonly property int capsuleHeight: 28
}
