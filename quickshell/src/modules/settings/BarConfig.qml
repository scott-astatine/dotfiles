import QtQuick
import "../../components"
import QtQuick.Layouts
import "../../services"
import "../../core"

ContentPage {
    forceWidth: true

    ContentSection {
        icon: "spoke"
        title: Translation.tr("Positioning & Style")

        ConfigRow {
            ContentSubsection {
                title: Translation.tr("Bar position")
                Layout.fillWidth: true

                ConfigSelectionArray {
                    currentValue: Config.options.bar.bottom ? 1 : 0
                    onSelected: newValue => {
                        Config.options.bar.bottom = (newValue === 1);
                        Config.options.bar.vertical = false;
                    }
                    options: [
                        {
                            displayName: Translation.tr("Top"),
                            icon: "arrow_upward",
                            value: 0
                        },
                        {
                            displayName: Translation.tr("Bottom"),
                            icon: "arrow_downward",
                            value: 1
                        }
                    ]
                }
            }
            ContentSubsection {
                title: Translation.tr("Automatically hide")
                Layout.fillWidth: false

                ConfigSelectionArray {
                    currentValue: Config.options.bar.autoHide.enable
                    onSelected: newValue => {
                        Config.options.bar.autoHide.enable = newValue;
                    }
                    options: [
                        {
                            displayName: Translation.tr("No"),
                            icon: "close",
                            value: false
                        },
                        {
                            displayName: Translation.tr("Yes"),
                            icon: "check",
                            value: true
                        }
                    ]
                }
            }
        }

        ConfigRow {
            visible: Config.options.bar.autoHide.enable
            uniform: true
            ConfigSwitch {
                buttonIcon: "push_pin"
                text: Translation.tr("Push windows when shown")
                checked: Config.options.bar.autoHide.pushWindows
                onCheckedChanged: {
                    Config.options.bar.autoHide.pushWindows = checked;
                }
            }
            ConfigSwitch {
                buttonIcon: "keyboard"
                text: Translation.tr("Show when holding Super")
                checked: Config.options.bar.autoHide.showWhenPressingSuper.enable
                onCheckedChanged: {
                    Config.options.bar.autoHide.showWhenPressingSuper.enable = checked;
                }
            }
        }

        ConfigRow {
            visible: Config.options.bar.autoHide.enable
            uniform: true
            ConfigSpinBox {
                icon: "arrow_range"
                text: Translation.tr("Hover region width (px)")
                value: Config.options.bar.autoHide.hoverRegionWidth
                from: 1
                to: 50
                stepSize: 1
                onValueChanged: {
                    Config.options.bar.autoHide.hoverRegionWidth = value;
                }
            }
            ConfigSpinBox {
                enabled: Config.options.bar.autoHide.showWhenPressingSuper.enable
                icon: "av_timer"
                text: Translation.tr("Super press delay (ms)")
                value: Config.options.bar.autoHide.showWhenPressingSuper.delay
                from: 0
                to: 1000
                stepSize: 20
                onValueChanged: {
                    Config.options.bar.autoHide.showWhenPressingSuper.delay = value;
                }
            }
        }

        ConfigRow {
            ContentSubsection {
                title: Translation.tr("Corner style")
                Layout.fillWidth: true

                ConfigSelectionArray {
                    currentValue: Config.options.bar.cornerStyle
                    onSelected: newValue => {
                        Config.options.bar.cornerStyle = newValue;
                    }
                    options: [
                        {
                            displayName: Translation.tr("Hug"),
                            icon: "line_curve",
                            value: 0
                        },
                        {
                            displayName: Translation.tr("Float"),
                            icon: "page_header",
                            value: 1
                        },
                        {
                            displayName: Translation.tr("Rect"),
                            icon: "toolbar",
                            value: 2
                        }
                    ]
                }
            }

            ContentSubsection {
                title: Translation.tr("Group style")
                Layout.fillWidth: false

                ConfigSelectionArray {
                    currentValue: Config.options.bar.borderless
                    onSelected: newValue => {
                        Config.options.bar.borderless = newValue;
                    }
                    options: [
                        {
                            displayName: Translation.tr("Pills"),
                            icon: "location_chip",
                            value: false
                        },
                        {
                            displayName: Translation.tr("Borderless"),
                            icon: "split_scene",
                            value: true
                        }
                    ]
                }
            }
        }

        ConfigRow {
            uniform: true
            ConfigSwitch {
                buttonIcon: "visibility"
                text: Translation.tr("Show bar background")
                checked: Config.options.bar.showBackground
                onCheckedChanged: {
                    Config.options.bar.showBackground = checked;
                }
            }
            ConfigSwitch {
                buttonIcon: "wb_twilight"
                text: Translation.tr("Float style shadow")
                checked: Config.options.bar.floatStyleShadow
                onCheckedChanged: {
                    Config.options.bar.floatStyleShadow = checked;
                }
            }
        }
    }

    ContentSection {
        icon: "shelf_auto_hide"
        title: Translation.tr("Tray")

        ConfigRow {
            uniform: true
            ConfigSwitch {
                buttonIcon: "keep"
                text: Translation.tr("Make icons pinned by default")
                checked: Config.options.tray.invertPinnedItems
                onCheckedChanged: {
                    Config.options.tray.invertPinnedItems = checked;
                }
            }

            ConfigSwitch {
                buttonIcon: "colors"
                text: Translation.tr("Tint icons")
                checked: Config.options.tray.monochromeIcons
                onCheckedChanged: {
                    Config.options.tray.monochromeIcons = checked;
                }
            }
        }

        ConfigSwitch {
            buttonIcon: "filter_alt"
            text: Translation.tr("Filter passive tray items")
            checked: Config.options.tray.filterPassive
            onCheckedChanged: {
                Config.options.tray.filterPassive = checked;
            }
        }
    }

    ContentSection {
        icon: "cloud"
        title: Translation.tr("Weather Pill")
        ConfigSwitch {
            buttonIcon: "check"
            text: Translation.tr("Show weather pill on bar")
            checked: Config.options.bar.weather.enable
            onCheckedChanged: {
                Config.options.bar.weather.enable = checked;
            }
        }
    }

    ContentSection {
        icon: "workspaces"
        title: Translation.tr("Workspaces")

        ConfigSpinBox {
            icon: "view_column"
            text: Translation.tr("Workspaces shown")
            value: Config.options.bar.workspaces.shown
            from: 1
            to: 30
            stepSize: 1
            onValueChanged: {
                Config.options.bar.workspaces.shown = value;
            }
        }

        ContentSubsection {
            title: Translation.tr("Super-hold number style")

            ConfigSelectionArray {
                currentValue: JSON.stringify(Config.options.bar.workspaces.numberMap)
                onSelected: newValue => {
                    Config.options.bar.workspaces.numberMap = JSON.parse(newValue);
                }
                options: [
                    {
                        displayName: Translation.tr("Normal"),
                        icon: "timer_10",
                        value: '[]'
                    },
                    {
                        displayName: Translation.tr("Han chars"),
                        icon: "square_dot",
                        value: '["一","二","三","四","五","六","七","八","九","十","十一","十二","十三","十四","十五","十六","十七","十八","十九","二十"]'
                    },
                    {
                        displayName: Translation.tr("Roman"),
                        icon: "account_balance",
                        value: '["I","II","III","IV","V","VI","VII","VIII","IX","X","XI","XII","XIII","XIV","XV","XVI","XVII","XVIII","XIX","XX"]'
                    }
                ]
            }
        }
    }
}
