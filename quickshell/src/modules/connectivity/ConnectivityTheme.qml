pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import QtQuick

/**
 * Clipboard-matched smoked obsidian glass theme adapter for standalone
 * Wi-Fi (`quickshell:wifi`) and Bluetooth (`quickshell:bluetooth`) chamfered HUDs.
 */
QtObject {
    id: root

    // Smoked dark obsidian base matching ClipboardTheme.qml
    readonly property color _darkBase: ColorUtils.mix("#090b0f", Appearance.semantic.background, 0.48)

    readonly property color paneBg: ColorUtils.applyAlpha(
        ColorUtils.mix(_darkBase, Appearance.glass.panelBg, 0.58),
        Math.max(0.68, Math.min(0.84, Appearance.glassPanelOpacity + 0.24))
    )
    readonly property color frameBg: paneBg
    readonly property color expandedFrameBg: ColorUtils.applyAlpha(
        ColorUtils.mix(_darkBase, Appearance.glass.expandedPanelBg, 0.60),
        Math.max(0.76, Math.min(0.90, Appearance.glassPanelOpacity + 0.30))
    )
    readonly property color expandedViewportBg: ColorUtils.applyAlpha("#090b10", 0.72)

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
    readonly property color centerBg: chipBg
    readonly property color floatingBg: paneBg
    readonly property color inputBg: ColorUtils.applyAlpha("#0a0d12", 0.64)
    readonly property color keycapBg: chipBg
    readonly property color keycapBorder: borderSoft
    readonly property color tooltipBg: ColorUtils.applyAlpha("#0b0e14", 0.92)
    readonly property color tooltipBorder: borderStrong

    // Chamfered frame borders matching ClipboardTheme.qml
    readonly property color accentBright: ColorUtils.mix("#ffffff", Appearance.semantic.primary, 0.42)
    readonly property color borderSoft: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.34)
    readonly property color borderStrong: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.78)
    readonly property color borderBright: ColorUtils.mix("#ffffff", Appearance.semantic.primary, 0.36)
    readonly property color innerGlow: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.16)

    readonly property color borderCyan: Appearance.semantic.primary
    readonly property color borderViolet: Appearance.semantic.secondary
    readonly property color borderMagenta: Appearance.semantic.tertiary
    readonly property color cornerGlow: Appearance.semantic.focusIndicator
    readonly property color dividerColor: Appearance.glass.divider

    // Highlights & interactive states
    readonly property color activeRowStart: cardFocusBg
    readonly property color activeRowEnd: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.12)
    readonly property color activeRowBorder: borderBright
    readonly property color hoverRowBg: ColorUtils.applyAlpha(Appearance.semantic.primary, 0.12)

    // Typography & accents
    readonly property color textPrimary: Appearance.semantic.textPrimary
    readonly property color textSecondary: Appearance.semantic.textSecondary
    readonly property color textMuted: Appearance.semantic.textMuted
    readonly property color accentPrimary: Appearance.semantic.primary
    readonly property color accentSecondary: Appearance.semantic.secondary
    readonly property color accentTertiary: Appearance.semantic.tertiary
    readonly property color accentForeground: Appearance.semantic.accentForeground

    readonly property string uiFont: Appearance.font.family.main
    readonly property string monoFont: Appearance.font.family.monospace
    readonly property string iconFont: Appearance.font.family.iconMaterial

    // Semantic statuses
    readonly property color badgeNormal: Appearance.semantic.primary
    readonly property color badgeSearch: Appearance.semantic.info
    readonly property color badgePassword: Appearance.semantic.secondary
    readonly property color warningColor: Appearance.semantic.warning
    readonly property color successColor: Appearance.semantic.success
    readonly property color dangerColor: Appearance.semantic.destructive
    readonly property color dangerBg: Appearance.semantic.destructiveContainer
}
