pragma ComponentBehavior: Bound

import "../../../core"
import "../../../core/functions"
import "../../../components"
import "../../../services"
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell

/**
 * Top command strip: Larger hollowed Arch emblem, Nanum Brush Script username,
 * stopwatch uptime, and compact action pills.
 */
Item {
    id: root
    required property var theme
    property bool cheatsheetOpen: false

    signal requestClose()
    signal toggleCheatsheet()

    implicitHeight: 72

    // Delay hyprpicker until sidebar slide-out finishes so cursor grab succeeds cleanly.
    Timer {
        id: colorPickerDelayTimer
        interval: 260
        repeat: false
        onTriggered: Quickshell.execDetached(["hyprpicker", "-a"])
    }

    RowLayout {
        anchors.fill: parent
        spacing: 14

        // Hero Identity + Uptime cluster
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            // Hollowed vector Arch emblem scaled 1.5x
            Item {
                Layout.preferredWidth: 64
                Layout.preferredHeight: 64

                readonly property string archPath: "m 143.91698,140.65081 c -8.45709,20.73453 -13.55799,34.29734 -22.97385,54.41552 5.7731,6.11948 12.85931,13.24593 24.36729,21.29458 -12.37221,-5.09109 -20.81157,-10.20242 -27.11844,-15.50646 -12.0505,25.14523 -30.930177,60.96349 -69.243121,129.80406 30.112687,-17.38458 53.455511,-28.10236 75.209891,-32.19198 -0.93414,-4.01773 -1.46524,-8.36369 -1.42916,-12.89823 l 0.0357,-0.96469 c 0.47781,-19.2924 10.51371,-34.12825 22.40218,-33.12093 11.88848,1.00732 21.12927,17.4729 20.65146,36.76531 -0.0899,3.63022 -0.49934,7.12245 -1.21479,10.36146 21.51819,4.20934 44.61141,14.89968 74.31666,32.04906 -5.85729,-10.78369 -11.08544,-20.5044 -16.07812,-29.7624 -7.86429,-6.09535 -16.06714,-14.02847 -32.79938,-22.61656 11.50078,2.98839 19.73519,6.43619 26.15375,10.29 -50.76203,-94.51003 -54.87267,-107.06846 -72.2801,-147.91874 z"

                Shape {
                    width: 214
                    height: 214
                    transformOrigin: Item.TopLeft
                    scale: 64 / 214
                    preferredRendererType: Shape.CurveRenderer

                    // Outer soft neon glow trace
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: ColorUtils.applyAlpha(root.theme.accentPrimary, 0.28)
                        strokeWidth: 16
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        PathSvg {
                            path: {
                                // Shift raw SVG coordinates into [12..202] box with padding
                                "M 106.917,11.651 "
                                + "C 98.46,32.385 93.359,45.948 83.943,66.066 "
                                + "C 89.716,72.186 96.802,79.312 108.31,87.361 "
                                + "C 95.938,82.27 87.499,77.158 81.192,71.854 "
                                + "C 69.141,97 50.262,132.818 11.949,201.659 "
                                + "C 42.062,184.274 65.404,173.556 87.159,169.467 "
                                + "C 86.225,165.449 85.694,161.103 85.73,156.568 "
                                + "L 85.765,155.604 "
                                + "C 86.243,136.311 96.279,121.475 108.168,122.483 "
                                + "C 120.056,123.49 129.297,139.956 128.819,159.248 "
                                + "C 128.729,162.878 128.32,166.371 127.604,169.61 "
                                + "C 149.123,173.819 172.216,184.509 201.921,201.659 "
                                + "C 196.064,190.875 190.836,181.154 185.843,171.896 "
                                + "C 177.979,165.801 169.776,157.868 153.043,149.28 "
                                + "C 164.544,152.268 172.779,155.716 179.197,159.57 "
                                + "C 128.435,65.06 124.325,52.501 106.917,11.651 Z"
                            }
                        }
                    }

                    // Crisp hollowed primary stroke + subtle inner tint
                    ShapePath {
                        fillColor: ColorUtils.applyAlpha(root.theme.accentPrimary, 0.08)
                        strokeColor: root.theme.accentPrimary
                        strokeWidth: 7.5
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        PathSvg {
                            path: "M 106.917,11.651 C 98.46,32.385 93.359,45.948 83.943,66.066 C 89.716,72.186 96.802,79.312 108.31,87.361 C 95.938,82.27 87.499,77.158 81.192,71.854 C 69.141,97 50.262,132.818 11.949,201.659 C 42.062,184.274 65.404,173.556 87.159,169.467 C 86.225,165.449 85.694,161.103 85.73,156.568 L 85.765,155.604 C 86.243,136.311 96.279,121.475 108.168,122.483 C 120.056,123.49 129.297,139.956 128.819,159.248 C 128.729,162.878 128.32,166.371 127.604,169.61 C 149.123,173.819 172.216,184.509 201.921,201.659 C 196.064,190.875 190.836,181.154 185.843,171.896 C 177.979,165.801 169.776,157.868 153.043,149.28 C 164.544,152.268 172.779,155.716 179.197,159.57 C 128.435,65.06 124.325,52.501 106.917,11.651 Z"
                        }
                    }
                }
            }

            // Configurable display username (falls back to OS username)
            Text {
                text: (Config.options?.sidebar?.displayName || "").trim() || SystemInfo.username
                font.family: "Noto Serif CJK KR"
                font.pixelSize: 44
                font.weight: Font.Bold
                color: root.theme.textPrimary
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: "·"
                font.family: root.theme.monoFont
                font.pixelSize: 20
                font.weight: Font.Bold
                color: root.theme.textMuted
            }

            Row {
                spacing: 6
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "timer"
                    iconSize: 18
                    color: root.theme.accentPrimary
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: DateTime.uptime
                    font.family: root.theme.monoFont
                    font.pixelSize: 16
                    font.weight: Font.Bold
                    color: root.theme.textPrimary
                }
            }

            Item { Layout.fillWidth: true }
        }

        // Larger crisp action buttons container
        Rectangle {
            Layout.preferredWidth: actionsRow.implicitWidth + 12
            Layout.preferredHeight: 42
            radius: 9
            color: root.theme.cardBg
            border.width: 1
            border.color: root.theme.cardBorder

            RowLayout {
                id: actionsRow
                anchors.centerIn: parent
                spacing: 6

                HeaderActionButton {
                    theme: root.theme
                    iconText: "colorize"
                    tooltip: Translation.tr("Color Picker (hyprpicker)")
                    onTriggered: {
                        root.requestClose();
                        colorPickerDelayTimer.restart();
                    }
                }

                HeaderActionButton {
                    theme: root.theme
                    iconText: "restart_alt"
                    tooltip: Translation.tr("Reload Hyprland & Quickshell")
                    onTriggered: {
                        Quickshell.execDetached(["hyprctl", "reload"]);
                        Quickshell.reload(true);
                    }
                }

                HeaderActionButton {
                    theme: root.theme
                    iconText: "lock"
                    tooltip: Translation.tr("Lock Screen")
                    onTriggered: {
                        root.requestClose();
                        GlobalStates.screenLocked = true;
                    }
                }

                HeaderActionButton {
                    theme: root.theme
                    iconText: "settings"
                    tooltip: Translation.tr("Settings")
                    onTriggered: {
                        root.requestClose();
                        GlobalStates.settingsOpen = true;
                    }
                }

                HeaderActionButton {
                    theme: root.theme
                    iconText: "help"
                    active: root.cheatsheetOpen
                    tooltip: Translation.tr("Keybindings (?)")
                    onTriggered: root.toggleCheatsheet()
                }

                HeaderActionButton {
                    theme: root.theme
                    iconText: "power_settings_new"
                    dangerAccent: true
                    tooltip: Translation.tr("Session / Power")
                    onTriggered: {
                        root.requestClose();
                        GlobalStates.sessionOpen = true;
                    }
                }
            }
        }
    }

    component HeaderActionButton: Rectangle {
        id: btn
        required property var theme
        required property string iconText
        property string tooltip: ""
        property bool active: false
        property bool dangerAccent: false
        signal triggered()

        Layout.preferredWidth: 32
        Layout.preferredHeight: 32
        radius: 7

        readonly property color activeAccent: dangerAccent ? theme.dangerColor : theme.accentPrimary

        color: active
            ? ColorUtils.applyAlpha(activeAccent, 0.24)
            : btnMouse.containsMouse
                ? ColorUtils.applyAlpha(activeAccent, 0.16)
                : theme.floatingBg
        border.width: 1
        border.color: (active || btnMouse.containsMouse)
            ? ColorUtils.applyAlpha(activeAccent, 0.72)
            : ColorUtils.applyAlpha(theme.cardBorder, 0.85)

        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on border.color { ColorAnimation { duration: 120 } }

        MaterialSymbol {
            anchors.centerIn: parent
            text: btn.iconText
            iconSize: 18
            color: (btn.active || btnMouse.containsMouse)
                ? (btn.dangerAccent ? btn.theme.dangerColor : btn.theme.accentPrimary)
                : btn.theme.textSecondary
        }

        MouseArea {
            id: btnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.triggered()
        }

        StyledToolTip {
            text: btn.tooltip
            visible: btn.tooltip.length > 0 && btnMouse.containsMouse
        }
    }
}
