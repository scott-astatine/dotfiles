pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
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

    property bool _cursorPreviewReloading: false
    readonly property string cursorPreviewBase: `${Directories.state}/user/generated/cursor_previews`
    readonly property var cursorStyles: [
        {
            id: "valkyrie",
            name: "VALKYRIE APEX",
            tag: "CYBERPUNK // MECHA",
            desc: "Faceted stealth fighter, rail-caliper beam & orbital radar spinner",
            spec: "15 Shapes · Exhaust Pulse · 20-FPS Orbit"
        },
        {
            id: "reaper",
            name: "ONI REAPER",
            tag: "ASSASSIN // DARK NEON",
            desc: "Curved runic cyber-katana, halo kunai & 4-blade shuriken spinner",
            spec: "15 Shapes · Blade Flow · 20-FPS Halo"
        },
        {
            id: "gremlin",
            name: "GREMLIN GLITCH",
            tag: "SINISTER // DARK-FUNNY",
            desc: "Unhinged horned imp grin, clawed hand, pitchfork & fiery vortex",
            spec: "15 Shapes · Eye & Tail Fire · 20-FPS Vortex"
        },
        {
            id: "nitro",
            name: "NITRO FURY",
            tag: "STREET // AFTERBURNER",
            desc: "Rocket dart, sparking plug, exhaust muffler & flaming turbocharger",
            spec: "15 Shapes · Rocket Flame · 20-FPS Turbo"
        }
    ]
    readonly property string activeCursorStyle: {
        const raw = (Config.options?.appearance?.cursor?.style ?? "valkyrie").toString().toLowerCase();
        const map = { cockpit: "valkyrie", katana: "reaper", demon: "gremlin", cheeky: "nitro" };
        return map[raw] || (["valkyrie", "reaper", "gremlin", "nitro"].includes(raw) ? raw : "valkyrie");
    }

    function reloadCursorPreviews() {
        root._cursorPreviewReloading = true;
        cursorPreviewRestoreTimer.restart();
    }

    Connections {
        target: PaletteManager
        function onExtractionInfoChanged() {
            cursorPreviewRefreshTimer.restart();
        }
    }

    Timer {
        id: cursorPreviewRefreshTimer
        interval: 900
        repeat: false
        onTriggered: root.reloadCursorPreviews()
    }

    Timer {
        id: cursorPreviewRestoreTimer
        interval: 40
        repeat: false
        onTriggered: root._cursorPreviewReloading = false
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

        // 5. Dynamic Theme-Synced Illustrated Cursor Suite Picker
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Dynamic HUD Cursor")
            icon: "arrow_selector_tool"
            badge: `ACTIVE: ${root.activeCursorStyle.toUpperCase()}`
            visible: root.matches("cursor pointer theme cockpit hud size style valkyrie apex reaper oni gremlin glitch nitro fury")

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 12
                rowSpacing: 12

                Repeater {
                    model: root.cursorStyles
                    delegate: Rectangle {
                        id: styleCard
                        required property var modelData
                        readonly property bool selected: root.activeCursorStyle === modelData.id

                        Layout.fillWidth: true
                        implicitHeight: styleCardCol.implicitHeight + 24
                        radius: 9
                        color: selected
                            ? root.theme.cardFocusBg
                            : (styleMouse.containsMouse ? ColorUtils.applyAlpha(root.theme.accent, 0.08) : root.theme.chipBg)
                        border.width: selected ? 1.6 : 1.0
                        border.color: selected
                            ? root.theme.accentBright
                            : (styleMouse.containsMouse ? root.theme.borderStrong : root.theme.borderSoft)

                        Behavior on color { ColorAnimation { duration: 140 } }
                        Behavior on border.color { ColorAnimation { duration: 140 } }

                        MouseArea {
                            id: styleMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Config.options.appearance.cursor.style = styleCard.modelData.id;
                                cursorPreviewRefreshTimer.restart();
                            }
                        }

                        ColumnLayout {
                            id: styleCardCol
                            anchors {
                                fill: parent
                                margins: 12
                            }
                            spacing: 9

                            // Header: Suite Title + Vibe Tag Badge
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Text {
                                    Layout.fillWidth: true
                                    text: styleCard.modelData.name
                                    elide: Text.ElideRight
                                    font.family: root.theme.monoFont
                                    font.pixelSize: 13
                                    font.weight: Font.Bold
                                    color: styleCard.selected ? root.theme.accentBright : root.theme.textPrimary
                                }

                                Rectangle {
                                    implicitWidth: tagTxt.implicitWidth + 12
                                    implicitHeight: 19
                                    radius: 4
                                    color: styleCard.selected
                                        ? ColorUtils.applyAlpha(root.theme.accent, 0.28)
                                        : root.theme.cardBg
                                    border.width: 1
                                    border.color: styleCard.selected ? root.theme.accentBright : root.theme.borderSoft

                                    Text {
                                        id: tagTxt
                                        anchors.centerIn: parent
                                        text: styleCard.modelData.tag
                                        font.family: root.theme.monoFont
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                        color: styleCard.selected ? root.theme.accentBright : root.theme.textSecondary
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: styleCard.modelData.desc
                                elide: Text.ElideRight
                                font.family: root.theme.uiFont
                                font.pixelSize: 11
                                color: root.theme.textMuted
                            }

                            // 4 Crosshair-Framed Live Preview Tiles (default, link, text, wait)
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Repeater {
                                    model: [
                                        { key: "default", label: "default" },
                                        { key: "pointer", label: "link" },
                                        { key: "text",    label: "text" },
                                        { key: "wait",    label: "wait" }
                                    ]
                                    delegate: Rectangle {
                                        id: tile
                                        required property var modelData
                                        Layout.fillWidth: true
                                        implicitHeight: 82
                                        radius: 6
                                        color: "#0b0e14"
                                        border.width: 1
                                        border.color: styleCard.selected
                                            ? ColorUtils.applyAlpha(root.theme.accent, 0.45)
                                            : root.theme.dividerColor

                                        // Subtle corner crosshair brackets
                                        Rectangle { x: 4; y: 4; width: 7; height: 1; color: root.theme.borderSoft }
                                        Rectangle { x: 4; y: 4; width: 1; height: 7; color: root.theme.borderSoft }
                                        Rectangle { x: parent.width - 11; y: 4; width: 7; height: 1; color: root.theme.borderSoft }
                                        Rectangle { x: parent.width - 5; y: 4; width: 1; height: 7; color: root.theme.borderSoft }
                                        Rectangle { x: 4; y: parent.height - 5; width: 7; height: 1; color: root.theme.borderSoft }
                                        Rectangle { x: 4; y: parent.height - 11; width: 1; height: 7; color: root.theme.borderSoft }
                                        Rectangle { x: parent.width - 11; y: parent.height - 5; width: 7; height: 1; color: root.theme.borderSoft }
                                        Rectangle { x: parent.width - 5; y: parent.height - 11; width: 1; height: 7; color: root.theme.borderSoft }

                                        // Crosshair hairline center guides
                                        Rectangle {
                                            anchors.centerIn: prevImg
                                            width: parent.width - 16
                                            height: 1
                                            color: Qt.rgba(1, 1, 1, 0.05)
                                        }
                                        Rectangle {
                                            anchors.centerIn: prevImg
                                            width: 1
                                            height: parent.height - 26
                                            color: Qt.rgba(1, 1, 1, 0.05)
                                        }

                                        AnimatedImage {
                                            id: prevImg
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.top: parent.top
                                            anchors.topMargin: 8
                                            width: 50
                                            height: 50
                                            sourceSize: Qt.size(112, 112)
                                            fillMode: Image.PreserveAspectFit
                                            cache: false
                                            smooth: true
                                            playing: true
                                            source: root._cursorPreviewReloading
                                                ? ""
                                                : `${root.cursorPreviewBase}/${styleCard.modelData.id}_${tile.modelData.key}.gif`
                                        }

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.bottom: parent.bottom
                                            anchors.bottomMargin: 5
                                            text: tile.modelData.label
                                            font.family: root.theme.monoFont
                                            font.pixelSize: 10
                                            color: styleCard.selected ? root.theme.textSecondary : root.theme.textMuted
                                        }
                                    }
                                }
                            }

                            // Footer: Spec summary + APPLY THEME / ACTIVE pill button
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Text {
                                    Layout.fillWidth: true
                                    text: styleCard.modelData.spec
                                    elide: Text.ElideRight
                                    font.family: root.theme.monoFont
                                    font.pixelSize: 10
                                    color: root.theme.textMuted
                                }

                                Rectangle {
                                    implicitWidth: btnTxt.implicitWidth + 18
                                    implicitHeight: 24
                                    radius: 5
                                    color: styleCard.selected
                                        ? root.theme.accent
                                        : root.theme.cardBg
                                    border.width: 1
                                    border.color: styleCard.selected ? root.theme.accentBright : root.theme.borderStrong

                                    Text {
                                        id: btnTxt
                                        anchors.centerIn: parent
                                        text: styleCard.selected ? Translation.tr("ACTIVE") : Translation.tr("APPLY THEME")
                                        font.family: root.theme.monoFont
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                        color: styleCard.selected ? root.theme.accentFg : root.theme.textPrimary
                                    }
                                }
                            }
                        }
                    }
                }
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Sync cursor colors with wallpaper palette")
                description: Translation.tr("Recolors glowing accents dynamically on every wallpaper update (off = native suite colors)")
                checked: Config.options?.appearance?.cursor?.themeSync ?? true
                onToggled: v => {
                    Config.options.appearance.cursor.themeSync = v;
                    PaletteManager.regenerateCursor();
                    cursorPreviewRefreshTimer.restart();
                }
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
                description: Translation.tr("Compiles Hyprcursor + Xcursor + 12-frame spinners with active wallpaper accents")
                buttonText: Translation.tr("REBUILD")
                icon: "refresh"
                onTriggered: {
                    PaletteManager.regenerateCursor();
                    cursorPreviewRefreshTimer.restart();
                }
            }
        }
    }
}
