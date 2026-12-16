pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import QtQuick

QtObject {
    id: root

    property bool cyberpunk: Config.options.fileExplorer?.cyberpunkTheme ?? true

    // Floating macOS-like frosted glass surfaces (paired with Hyprland ^quickshell:.*$ blur)
    readonly property color frameBg: cyberpunk ? "#640C091A" : ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainerLowest, 0.58)
    readonly property color expandedFrameBg: cyberpunk ? "#480C091A" : ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainerLowest, 0.68)
    readonly property color expandedCardBg: cyberpunk ? "#26141028" : ColorUtils.transparentize(Appearance.colors.colLayer1, 0.78)
    readonly property color expandedViewportBg: cyberpunk ? "#20120E24" : ColorUtils.transparentize(Appearance.colors.colLayer1, 0.84)
    readonly property color sidebarBg: cyberpunk ? "#2C15112B" : ColorUtils.transparentize(Appearance.colors.colLayer1, 0.76)
    readonly property color centerBg: cyberpunk ? "#1E110D24" : ColorUtils.transparentize(Appearance.colors.colLayer1, 0.84)
    readonly property color headerBg: cyberpunk ? "#3317122E" : ColorUtils.transparentize(Appearance.colors.colLayer1, 0.72)
    readonly property color cardBg: cyberpunk ? "#3816122C" : ColorUtils.transparentize(Appearance.colors.colLayer2, 0.74)
    readonly property color inputBg: cyberpunk ? "#42141029" : ColorUtils.transparentize(Appearance.colors.colLayer1, 0.65)
    readonly property color keycapBg: cyberpunk ? "#661B1536" : ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainerLow, 0.45)
    readonly property color keycapBorder: cyberpunk ? "#66A78BFA" : ColorUtils.transparentize(Appearance.colors.colOutlineVariant, 0.45)
    readonly property color tooltipBg: cyberpunk ? "#D8151029" : ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainerHigh, 0.15)
    readonly property color tooltipBorder: cyberpunk ? "#9938BDF8" : Appearance.colors.colOutlineVariant

    // Neon frame gradients & glass hairlines
    readonly property color borderCyan: cyberpunk ? "#38BDF8" : Appearance.m3colors.m3tertiary
    readonly property color borderViolet: cyberpunk ? "#7C3AED" : Appearance.m3colors.m3primary
    readonly property color borderMagenta: cyberpunk ? "#C084FC" : Appearance.m3colors.m3secondary
    readonly property color cornerGlow: cyberpunk ? "#67E8F9" : Appearance.m3colors.m3primary
    readonly property color dividerColor: cyberpunk ? "#2EFFFFFF" : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.84)

    // Interactive highlights
    readonly property color activeRowStart: cyberpunk ? "#B87E22CE" : ColorUtils.transparentize(Appearance.m3colors.m3primary, 0.54)
    readonly property color activeRowEnd: cyberpunk ? "#945B21B6" : ColorUtils.transparentize(Appearance.m3colors.m3primary, 0.72)
    readonly property color activeRowBorder: cyberpunk ? "#D8B4FE" : Appearance.m3colors.m3primary
    readonly property color hoverRowBg: cyberpunk ? "#2EFFFFFF" : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.88)
    readonly property color visualRowBg: cyberpunk ? "#4422D3EE" : ColorUtils.transparentize(Appearance.m3colors.m3tertiary, 0.72)
    readonly property color visualRowBorder: cyberpunk ? "#8838BDF8" : Appearance.m3colors.m3tertiary

    // Typography & icons (crisp over frosted glass in both CYBER and SHELL modes)
    readonly property color textPrimary: cyberpunk ? "#F7F4FF" : Appearance.colors.colOnLayer0
    readonly property color textSecondary: cyberpunk ? "#D6CEF2" : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.18)
    readonly property color textMuted: cyberpunk ? "#B2A7D6" : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.40)
    readonly property color accentPrimary: cyberpunk ? "#C084FC" : Appearance.m3colors.m3primary
    readonly property color accentSecondary: cyberpunk ? "#38BDF8" : Appearance.m3colors.m3tertiary
    readonly property color folderIconColor: cyberpunk ? "#C084FC" : Appearance.m3colors.m3primary
    readonly property color fileIconColor: cyberpunk ? "#A696DC" : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.30)

    // Semantic status colors
    readonly property color badgeNormal: cyberpunk ? "#7C3AED" : Appearance.m3colors.m3primary
    readonly property color badgeVisual: cyberpunk ? "#06B6D4" : Appearance.m3colors.m3tertiary
    readonly property color badgeCommand: cyberpunk ? "#A855F7" : Appearance.m3colors.m3secondary
    readonly property color badgeSearch: cyberpunk ? "#38BDF8" : Appearance.m3colors.m3tertiary
    readonly property color cutTint: cyberpunk ? "#FBBF24" : "#F59E0B"
    readonly property color yankTint: cyberpunk ? "#34D399" : Appearance.m3colors.m3success
    readonly property color dangerColor: cyberpunk ? "#FB7185" : Appearance.colors.colError
    readonly property color dangerBg: cyberpunk ? "#33FB7185" : Appearance.colors.colErrorContainer
}
