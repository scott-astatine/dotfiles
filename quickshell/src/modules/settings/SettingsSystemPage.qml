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

        // 1. Audio Protection
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Audio")
            icon: "volume_up"
            visible: root.matches("audio volume earbang protection limit")

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Earbang protection")
                description: Translation.tr("Caps maximum volume and prevents sudden volume spikes")
                checked: Config.options?.audio?.protection?.enable ?? true
                onToggled: v => Config.options.audio.protection.enable = v
            }

            SettingsHudPrimitives.HudSliderRow {
                theme: root.theme
                visible: Config.options?.audio?.protection?.enable ?? true
                label: Translation.tr("Volume ceiling")
                from: 50; to: 150; stepSize: 5; suffix: "%"
                value: Config.options?.audio?.protection?.maxAllowed ?? 100
                onMoved: v => Config.options.audio.protection.maxAllowed = v
            }

            SettingsHudPrimitives.HudSliderRow {
                theme: root.theme
                visible: Config.options?.audio?.protection?.enable ?? true
                label: Translation.tr("Max single-step increase")
                from: 2; to: 40; stepSize: 2; suffix: "%"
                value: Config.options?.audio?.protection?.maxAllowedIncrease ?? 10
                onMoved: v => Config.options.audio.protection.maxAllowedIncrease = v
            }
        }

        // 2. Battery & Power Thresholds
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Battery & Power")
            icon: "battery_charging_full"
            visible: root.matches("battery power low critical suspend sound")

            SettingsHudPrimitives.HudSpinRow {
                theme: root.theme
                label: Translation.tr("Low battery warning")
                from: 5; to: 50; stepSize: 5; suffix: "%"
                value: Config.options?.battery?.low ?? 20
                onModified: v => Config.options.battery.low = v
            }

            SettingsHudPrimitives.HudSpinRow {
                theme: root.theme
                label: Translation.tr("Critical battery warning")
                from: 2; to: 20; stepSize: 1; suffix: "%"
                value: Config.options?.battery?.critical ?? 5
                onModified: v => Config.options.battery.critical = v
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Automatic suspend on critical charge")
                checked: Config.options?.battery?.automaticSuspend ?? true
                onToggled: v => Config.options.battery.automaticSuspend = v
            }

            SettingsHudPrimitives.HudSpinRow {
                theme: root.theme
                visible: Config.options?.battery?.automaticSuspend ?? true
                label: Translation.tr("Suspend threshold")
                from: 1; to: 15; stepSize: 1; suffix: "%"
                value: Config.options?.battery?.suspend ?? 3
                onModified: v => Config.options.battery.suspend = v
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Play battery alert sound")
                checked: Config.options?.sounds?.battery ?? false
                onToggled: v => Config.options.sounds.battery = v
            }
        }

        // 3. Search Prefixes & Engine
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Launcher Search")
            icon: "manage_search"
            visible: root.matches("search fuzzy sloppy prefix math shell emoji actions web engine")

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Use Levenshtein typo-tolerant matching")
                checked: Config.options?.search?.sloppy ?? false
                onToggled: v => Config.options.search.sloppy = v
            }

            SettingsHudPrimitives.HudTextInputRow {
                theme: root.theme
                label: Translation.tr("Web search URL")
                monospace: true
                placeholder: "https://www.google.com/search?q="
                textValue: Config.options?.search?.engineBaseUrl ?? ""
                onCommitted: t => {
                    if (Config.options?.search && t.trim() !== "")
                        Config.options.search.engineBaseUrl = t.trim();
                }
            }
        }

        // 4. Weather, Time, Telemetry & Daemons
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Clock, Weather & Telemetry")
            icon: "schedule"
            visible: root.matches("time clock seconds format weather gps fahrenheit polling telemetry resources conflict killer")

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Clock seconds precision")
                checked: Config.options?.time?.secondPrecision ?? false
                onToggled: v => Config.options.time.secondPrecision = v
            }

            SettingsHudPrimitives.HudSegmentedRow {
                theme: root.theme
                label: Translation.tr("Clock format")
                options: [
                    { label: "24H", value: "hh:mm" },
                    { label: "12H AM/PM", value: "h:mm ap" }
                ]
                currentValue: Config.options?.time?.format ?? "hh:mm"
                onPicked: val => Config.options.time.format = val
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Weather GPS location")
                checked: Config.options?.bar?.weather?.enableGPS ?? true
                onToggled: v => Config.options.bar.weather.enableGPS = v
            }

            SettingsHudPrimitives.HudTextInputRow {
                theme: root.theme
                visible: !(Config.options?.bar?.weather?.enableGPS ?? true)
                label: Translation.tr("Manual weather city")
                placeholder: "Seoul"
                textValue: Config.options?.bar?.weather?.city ?? ""
                onCommitted: t => Config.options.bar.weather.city = t.trim()
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Use Fahrenheit (°F)")
                checked: Config.options?.bar?.weather?.useUSCS ?? false
                onToggled: v => Config.options.bar.weather.useUSCS = v
            }

            SettingsHudPrimitives.HudSpinRow {
                theme: root.theme
                label: Translation.tr("Telemetry polling interval")
                from: 500; to: 5000; stepSize: 250; suffix: " ms"
                value: Config.options?.resources?.updateInterval ?? 1500
                onModified: v => Config.options.resources.updateInterval = v
            }

            SettingsHudPrimitives.HudToggleRow {
                theme: root.theme
                label: Translation.tr("Auto-kill external notification daemons (Dunst/Mako)")
                checked: Config.options?.conflictKiller?.loadNotificationDaemons ?? false
                onToggled: v => Config.options.conflictKiller.loadNotificationDaemons = v
            }
        }
    }
}
