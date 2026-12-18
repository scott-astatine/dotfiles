import QtQuick
import "../../components"
import QtQuick.Layouts
import "../../services"
import "../../core"

ContentPage {
    forceWidth: true

    ContentSection {
        icon: "visibility_off"
        title: Translation.tr("Background Behavior")

        ConfigSwitch {
            buttonIcon: "fullscreen"
            text: Translation.tr("Hide wallpaper when app is fullscreen")
            checked: Config.options.background.hideWhenFullscreen
            onCheckedChanged: {
                Config.options.background.hideWhenFullscreen = checked;
            }
            StyledToolTip {
                text: Translation.tr("When enabled, hides Quickshell wallpaper when a window goes fullscreen.\nKeep OFF if you use transparent windows like Kitty in fullscreen!")
            }
        }
    }

    ContentSection {
        icon: "sync_alt"
        title: Translation.tr("Parallax")

        ConfigRow {
            uniform: true
            ConfigSwitch {
                buttonIcon: "unfold_more_double"
                text: Translation.tr("Vertical")
                checked: Config.options.background.parallax.vertical
                onCheckedChanged: {
                    Config.options.background.parallax.vertical = checked;
                }
            }
            ConfigSwitch {
                buttonIcon: "swap_vert"
                text: Translation.tr("Auto vertical orientation")
                checked: Config.options.background.parallax.autoVertical
                onCheckedChanged: {
                    Config.options.background.parallax.autoVertical = checked;
                }
            }
        }

        ConfigRow {
            uniform: true
            ConfigSwitch {
                buttonIcon: "counter_1"
                text: Translation.tr("Depends on workspace")
                checked: Config.options.background.parallax.enableWorkspace
                onCheckedChanged: {
                    Config.options.background.parallax.enableWorkspace = checked;
                }
            }
            ConfigSwitch {
                buttonIcon: "side_navigation"
                text: Translation.tr("Depends on sidebars")
                checked: Config.options.background.parallax.enableSidebar
                onCheckedChanged: {
                    Config.options.background.parallax.enableSidebar = checked;
                }
            }
        }

        ConfigRow {
            uniform: true
            ConfigSpinBox {
                icon: "loupe"
                text: Translation.tr("Preferred wallpaper zoom (%)")
                value: Config.options.background.parallax.workspaceZoom * 100
                from: 10
                to: 200
                stepSize: 1
                onValueChanged: {
                    Config.options.background.parallax.workspaceZoom = value / 100;
                }
            }
            ConfigSpinBox {
                icon: "widgets"
                text: Translation.tr("Widgets parallax factor (%)")
                value: Config.options.background.parallax.widgetsFactor * 100
                from: 10
                to: 300
                stepSize: 5
                onValueChanged: {
                    Config.options.background.parallax.widgetsFactor = value / 100;
                }
            }
        }
    }

    ContentSection {
        icon: "weather_mix"
        title: Translation.tr("Desktop Widget: Weather")

        ConfigSwitch {
            buttonIcon: "check"
            text: Translation.tr("Enable desktop weather widget")
            checked: Config.options.background.widgets.weather.enable
            onCheckedChanged: {
                Config.options.background.widgets.weather.enable = checked;
            }
        }
    }
}
