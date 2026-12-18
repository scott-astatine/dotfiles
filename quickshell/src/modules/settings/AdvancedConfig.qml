import QtQuick
import "../../components"
import "../../services"
import "../../core"

ContentPage {
    forceWidth: true

    ContentSection {
        icon: "colors"
        title: Translation.tr("Color generation")

        ConfigSwitch {
            buttonIcon: "terminal"
            text: Translation.tr("Theme terminal from wallpaper")
            checked: Config.options.appearance.wallpaperTheming.enableTerminal
            onCheckedChanged: {
                Config.options.appearance.wallpaperTheming.enableTerminal = checked;
            }
        }
    }

    ContentSection {
        icon: "mouse"
        title: Translation.tr("Input & Scrolling")

        ConfigRow {
            uniform: true
            ConfigSwitch {
                buttonIcon: "touchpad"
                text: Translation.tr("Faster touchpad scroll")
                checked: Config.options.interactions.scrolling.fasterTouchpadScroll
                onCheckedChanged: {
                    Config.options.interactions.scrolling.fasterTouchpadScroll = checked;
                }
            }
            ConfigSwitch {
                buttonIcon: "grid_off"
                text: Translation.tr("Dead pixel workaround")
                checked: Config.options.interactions.deadPixelWorkaround.enable
                onCheckedChanged: {
                    Config.options.interactions.deadPixelWorkaround.enable = checked;
                }
            }
        }

        ConfigRow {
            uniform: true
            ConfigSpinBox {
                icon: "swipe"
                text: Translation.tr("Touchpad scroll factor")
                value: Config.options.interactions.scrolling.touchpadScrollFactor
                from: 50
                to: 1000
                stepSize: 25
                onValueChanged: {
                    Config.options.interactions.scrolling.touchpadScrollFactor = value;
                }
            }
            ConfigSpinBox {
                icon: "mouse"
                text: Translation.tr("Mouse scroll factor")
                value: Config.options.interactions.scrolling.mouseScrollFactor
                from: 10
                to: 500
                stepSize: 10
                onValueChanged: {
                    Config.options.interactions.scrolling.mouseScrollFactor = value;
                }
            }
        }

        ConfigSpinBox {
            icon: "tune"
            text: Translation.tr("Mouse scroll delta threshold")
            value: Config.options.interactions.scrolling.mouseScrollDeltaThreshold
            from: 10
            to: 500
            stepSize: 10
            onValueChanged: {
                Config.options.interactions.scrolling.mouseScrollDeltaThreshold = value;
            }
        }
    }
}
