pragma ComponentBehavior: Bound

import "../../core"
import "../../services"
import QtQuick
import QtQuick.Layouts

Flickable {
    id: root

    required property var theme
    property string filterQuery: ""
    signal requestCloseForTool(string target)

    contentWidth: width
    contentHeight: col.implicitHeight + 8
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    function matches(text) {
        const q = filterQuery.trim().toLowerCase();
        return q === "" || text.toLowerCase().includes(q);
    }

    ColumnLayout {
        id: col
        width: root.width
        spacing: 12

        SettingsHudPrimitives { id: ui }

        // 1. User Identity
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("User Identity")
            icon: "badge"
            badge: (Config.options?.sidebar?.displayName || "").trim() !== "" ? "CUSTOM" : "OS AUTO"
            visible: root.matches("username identity profile sidebar lockscreen display name")

            SettingsHudPrimitives.HudTextInputRow {
                theme: root.theme
                label: Translation.tr("Display username")
                placeholder: `${SystemInfo.username} (OS fallback)`
                textValue: Config.options?.sidebar?.displayName ?? ""
                onCommitted: newText => {
                    if (Config.options?.sidebar)
                        Config.options.sidebar.displayName = newText.trim();
                }
            }
        }

        // 2. Quick Shortcuts (Wallpaper Picker, Theme Inspector, Config files)
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Appearance & Config Shortcuts")
            icon: "palette"
            visible: root.matches("wallpaper theme inspector palette colors config hyprland")

            SettingsHudPrimitives.HudActionRow {
                theme: root.theme
                label: Translation.tr("Wallpaper Picker")
                description: Translation.tr("Browse images, video wallpapers, and online anime feeds")
                buttonText: Translation.tr("LAUNCH")
                icon: "wallpaper"
                onTriggered: root.requestCloseForTool("wallpaper")
            }

            SettingsHudPrimitives.HudActionRow {
                theme: root.theme
                label: Translation.tr("Theme & Palette Inspector")
                description: Translation.tr("Preview OKLab Material tokens & accent overrides")
                buttonText: Translation.tr("LAUNCH")
                icon: "contrast"
                onTriggered: root.requestCloseForTool("theme")
            }

            SettingsHudPrimitives.HudActionRow {
                theme: root.theme
                label: Translation.tr("Shell Config File")
                description: Directories.shellConfigPath
                buttonText: Translation.tr("EDIT JSON")
                icon: "data_object"
                onTriggered: Qt.openUrlExternally(`file://${Directories.shellConfigPath}`)
            }

            SettingsHudPrimitives.HudActionRow {
                theme: root.theme
                label: Translation.tr("Hyprland Lua Config")
                description: `${Directories.config.replace("file://", "")}/hypr/hyprland.lua`
                buttonText: Translation.tr("EDIT LUA")
                icon: "code"
                onTriggered: Qt.openUrlExternally(`${Directories.config}/hypr/hyprland.lua`)
            }
        }

        // 3. Language
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Interface Language")
            icon: "translate"
            visible: root.matches("language locale translation korean english")

            SettingsHudPrimitives.HudSegmentedRow {
                theme: root.theme
                label: Translation.tr("Display language")
                options: [
                    { label: "AUTO", value: "auto" },
                    { label: "EN", value: "en_US" },
                    { label: "KO", value: "ko_KR" }
                ]
                currentValue: Config.options?.language?.ui ?? "auto"
                onPicked: val => {
                    if (Config.options?.language)
                        Config.options.language.ui = val;
                }
            }
        }

        // 4. Glass & Screen Corners
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Transparency, Blur & Screen Frame")
            icon: "blur_on"
            visible: root.matches("transparency blur glass corners round appearance")

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Enable frosted transparency & blur")
                description: Translation.tr("Translucent obsidian panels with compositor blur")
                checked: Config.options?.appearance?.transparency?.enable ?? true
                onToggled: v => Config.options.appearance.transparency.enable = v
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                visible: Config.options?.appearance?.transparency?.enable ?? true
                label: Translation.tr("Automatic adaptive transparency")
                description: Translation.tr("Adjusts panel glass dynamically from wallpaper vibrancy")
                checked: Config.options?.appearance?.transparency?.automatic ?? true
                onToggled: v => Config.options.appearance.transparency.automatic = v
            }

            SettingsHudPrimitives.HudSliderRow {
                theme: root.theme
                visible: (Config.options?.appearance?.transparency?.enable ?? true)
                    && !(Config.options?.appearance?.transparency?.automatic ?? true)
                label: Translation.tr("Background transparency")
                from: 0; to: 100; stepSize: 2; suffix: "%"
                value: Math.round((Config.options?.appearance?.transparency?.backgroundTransparency ?? 0.5) * 100)
                onMoved: v => Config.options.appearance.transparency.backgroundTransparency = v / 100.0
            }

            SettingsHudPrimitives.HudSliderRow {
                theme: root.theme
                visible: (Config.options?.appearance?.transparency?.enable ?? true)
                    && !(Config.options?.appearance?.transparency?.automatic ?? true)
                label: Translation.tr("Content transparency")
                from: 0; to: 100; stepSize: 2; suffix: "%"
                value: Math.round((Config.options?.appearance?.transparency?.contentTransparency ?? 0.7) * 100)
                onMoved: v => Config.options.appearance.transparency.contentTransparency = v / 100.0
            }

            SettingsHudPrimitives.HudSegmentedRow {
                theme: root.theme
                label: Translation.tr("Screen corner rounding")
                options: [
                    { label: "OFF", value: 0 },
                    { label: "ALWAYS", value: 1 },
                    { label: "MULTI-WIN", value: 2 }
                ]
                currentValue: Config.options?.appearance?.fakeScreenRounding ?? 2
                onPicked: val => Config.options.appearance.fakeScreenRounding = val
            }
        }

        // 5. Dynamic Theme-Synced HUD Cursor
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Dynamic HUD Cursor")
            icon: "arrow_selector_tool"
            badge: "COCKPIT-HUD"
            visible: root.matches("cursor pointer theme cockpit hud size")

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Sync cursor colors with wallpaper palette")
                description: Translation.tr("Rebuilds vector Hyprcursor + Xcursor pack on palette updates")
                checked: Config.options?.appearance?.cursor?.themeSync ?? true
                onToggled: v => Config.options.appearance.cursor.themeSync = v
            }

            SettingsHudPrimitives.HudSliderRow {
                theme: root.theme
                label: Translation.tr("Cursor size")
                from: 24; to: 64; stepSize: 4; suffix: " px"
                value: Config.options?.appearance?.cursor?.size ?? 48
                onMoved: v => Config.options.appearance.cursor.size = v
            }

            SettingsHudPrimitives.HudActionRow {
                theme: root.theme
                label: Translation.tr("Rebuild & reload Cockpit-HUD cursor")
                description: Translation.tr("Compiles SVG + animated progress/wait spinners with active accents")
                buttonText: Translation.tr("REBUILD")
                icon: "refresh"
                onTriggered: PaletteManager.regenerateCursor()
            }
        }
    }
}
