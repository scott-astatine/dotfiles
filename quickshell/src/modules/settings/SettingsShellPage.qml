pragma ComponentBehavior: Bound

import "../../core"
import "../../services"
import QtQuick
import QtQuick.Layouts

Flickable {
    id: root

    required property var theme
    property string filterQuery: ""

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

        // 1. Top Cockpit Bar
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Top Bar")
            icon: "web_asset"
            visible: root.matches("bar top float hug autohide battery percentage weather tray workspaces")

            SettingsHudPrimitives.HudSegmentedRow {
                theme: root.theme
                label: Translation.tr("Bar corner style")
                options: [
                    { label: "HUG", value: 0 },
                    { label: "FLOAT", value: 1 },
                    { label: "FLUSH", value: 2 }
                ]
                currentValue: Config.options?.bar?.cornerStyle ?? 1
                onPicked: val => Config.options.bar.cornerStyle = val
            }

            SettingsHudPrimitives.HudSliderRow {
                theme: root.theme
                label: Translation.tr("Top bar height (including trapezoid)")
                from: 36; to: 72; stepSize: 1; suffix: " px"
                value: Config.options?.bar?.height ?? 49
                onMoved: v => Config.options.bar.height = Math.round(v)
            }

            SettingsHudPrimitives.HudSliderRow {
                theme: root.theme
                label: Translation.tr("Center trapezoid dip")
                from: 0; to: 24; stepSize: 1; suffix: " px"
                value: Config.options?.bar?.notchDepth ?? 9
                onMoved: v => Config.options.bar.notchDepth = Math.round(v)
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Show battery percentage")
                description: Translation.tr("Display numeric charge percentage inside the top bar battery icon")
                checked: Config.options?.bar?.showBatteryPercentage ?? true
                onToggled: v => Config.options.bar.showBatteryPercentage = v
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Auto-hide top bar")
                description: Translation.tr("Hide bar cleanly when cursor leaves the top screen edge")
                checked: Config.options?.bar?.autoHide?.enable ?? false
                onToggled: v => Config.options.bar.autoHide.enable = v
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Show bar backdrop")
                checked: Config.options?.bar?.showBackground ?? true
                onToggled: v => Config.options.bar.showBackground = v
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Show weather pill")
                checked: Config.options?.bar?.weather?.enable ?? true
                onToggled: v => Config.options.bar.weather.enable = v
            }

            SettingsHudPrimitives.HudSpinRow {
                theme: root.theme
                label: Translation.tr("Workspaces displayed")
                from: 4; to: 10; stepSize: 1
                value: Config.options?.bar?.workspaces?.shown ?? 10
                onModified: v => Config.options.bar.workspaces.shown = v
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Monochrome system tray tint")
                checked: Config.options?.tray?.monochromeIcons ?? true
                onToggled: v => Config.options.tray.monochromeIcons = v
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Filter passive tray items")
                checked: Config.options?.tray?.filterPassive ?? true
                onToggled: v => Config.options.tray.filterPassive = v
            }
        }

        // 2. Cockpit Launcher, Lockscreen & Notifications
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Launcher, Lockscreen & Notifications")
            icon: "space_dashboard"
            visible: root.matches("launcher workspace arc search lockscreen keyring notifications")

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Launcher Workspace Arc on open")
                description: Translation.tr("Show live workspace thumbnails by default when opening the Visor HUD")
                checked: Config.options?.overview?.enable ?? false
                onToggled: v => Config.options.overview.enable = v
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Lock on shell startup")
                checked: Config.options?.lock?.launchOnStartup ?? false
                onToggled: v => Config.options.lock.launchOnStartup = v
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Unlock keyring on screen unlock")
                checked: Config.options?.lock?.security?.unlockKeyring ?? true
                onToggled: v => Config.options.lock.security.unlockKeyring = v
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Varying shapes for password glyphs")
                checked: Config.options?.lock?.materialShapeChars ?? true
                onToggled: v => Config.options.lock.materialShapeChars = v
            }

            SettingsHudPrimitives.HudSpinRow {
                theme: root.theme
                label: Translation.tr("Notification popup timeout")
                from: 1500; to: 15000; stepSize: 500; suffix: " ms"
                value: Config.options?.notifications?.timeout ?? 5000
                onModified: v => Config.options.notifications.timeout = v
            }
        }
    }
}
