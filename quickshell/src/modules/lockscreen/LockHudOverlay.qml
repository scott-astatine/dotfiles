pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import "../../components"
import "../../services"
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes

/**
 * Full-screen HUD telemetry layer for the lock screen:
 *   - 4-corner targeting crosshairs + true per-monitor resolution tag
 *   - Top-center live HH:MM:SS clock & localized date badge
 *   - Top-left hollowed vector Arch crest, user session, uptime & weather
 *   - Top-right Wi-Fi, Battery, and single private Alerts count pills
 */
Item {
    id: root
    required property var theme
    required property int physicalWidth
    required property int physicalHeight
    property bool isGreeter: false
    property string greeterUser: ""

    readonly property string resLabel: `+45.2° / ${root.physicalWidth}x${root.physicalHeight} // QSH`

    readonly property string formattedClock: Qt.formatDateTime(DateTime.clock.date, "HH:mm:ss")
    readonly property string formattedDateBadge: {
        const d = DateTime.clock.date;
        const day = Qt.locale("en_US").toString(d, "dddd").toUpperCase();
        const monthDay = `${d.getMonth() + 1}월 ${d.getDate()}일`;
        const year = d.getFullYear();
        return `${day} · ${monthDay} · ${year}`;
    }

    readonly property var activeWifi: HardwareService.activeWifi
    readonly property string wifiLabel: {
        if (HardwareService.ethernet) return Translation.tr("Ethernet Connected");
        if (!HardwareService.wifiEnabled) return Translation.tr("Wi-Fi Off");
        if (HardwareService.wifiStatus === "connected") {
            const band = (activeWifi?.bandLabel ?? "").replace(" GHz", "G");
            const parts = [HardwareService.networkName || "Wi-Fi"];
            if (band) parts.push(band);
            if (activeWifi?.rateDisplay) parts.push(activeWifi.rateDisplay);
            return parts.join(" · ");
        }
        return Translation.tr("Disconnected");
    }

    readonly property string batteryLabel: {
        const pct = Math.round(Battery.percentage * 100);
        const state = Battery.isCharging
            ? "CHARGING"
            : (Battery.isFull && Battery.isPluggedIn ? "FULL" : "ON BATTERY");
        return `${pct}% · ${state}`;
    }

    readonly property int alertCount: Notifications.list.length
    readonly property string alertsLabel: alertCount === 1
        ? "1 ALERT PENDING"
        : `${alertCount} ALERTS PENDING`

    readonly property real cornerPad: 22

    // =========================================================================
    // 1. FOUR-CORNER CROSSHAIRS + REAL MONITOR RESOLUTION TAGS
    // =========================================================================
    CornerHudMark {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: root.cornerPad
        theme: root.theme
        label: root.resLabel
        alignRight: false
        alignBottom: false
    }

    CornerHudMark {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: root.cornerPad
        theme: root.theme
        label: root.resLabel
        alignRight: true
        alignBottom: false
    }

    CornerHudMark {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.margins: root.cornerPad
        theme: root.theme
        label: root.resLabel
        alignRight: false
        alignBottom: true
    }

    CornerHudMark {
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.margins: root.cornerPad
        theme: root.theme
        label: root.resLabel
        alignRight: true
        alignBottom: true
    }

    // =========================================================================
    // 2. TOP-CENTER HERO HH:MM:SS CLOCK + DATE PILL
    // =========================================================================
    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Math.max(48, parent.height * 0.068)
        spacing: 10

        Item {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: heroClock.implicitWidth
            implicitHeight: heroClock.implicitHeight

            // Soft drop-shadow + warm edge aura over crisp bright wallpapers
            Text {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: 2
                anchors.verticalCenterOffset: 3
                text: root.formattedClock
                font.family: root.theme.monoFont
                font.pixelSize: Math.max(72, Math.min(110, Math.round(root.height * 0.095)))
                font.weight: Font.Bold
                color: ColorUtils.applyAlpha("#000000", 0.72)
            }

            Text {
                id: heroClock
                anchors.centerIn: parent
                text: root.formattedClock
                font.family: root.theme.monoFont
                font.pixelSize: Math.max(72, Math.min(110, Math.round(root.height * 0.095)))
                font.weight: Font.Bold
                color: root.theme.textPrimary
            }
        }

        // Framed Date Badge (FRIDAY · 12월 18일 · 2026)
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: dateBadgeTxt.implicitWidth + 32
            implicitHeight: 30
            radius: 5
            color: root.theme.pillBg
            border.width: 1
            border.color: ColorUtils.applyAlpha(root.theme.accentPrimary, 0.45)

            Text {
                id: dateBadgeTxt
                anchors.centerIn: parent
                text: root.formattedDateBadge
                font.family: root.theme.monoFont
                font.pixelSize: 13
                font.weight: Font.Medium
                font.letterSpacing: 1.4
                color: root.theme.textPrimary
            }
        }
    }

    // =========================================================================
    // 3. TOP-LEFT IDENTITY HUD (HOLLOWED ARCH + 이영수 + UPTIME + WEATHER)
    // =========================================================================
    ColumnLayout {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.topMargin: Math.max(44, parent.height * 0.056)
        anchors.leftMargin: Math.max(46, parent.width * 0.048)
        spacing: 12

        // 2x Enlarged Hollowed Arch Emblem
        Item {
            implicitWidth: archGlowBox.width
            implicitHeight: archGlowBox.height

            Item {
                id: archGlowBox
                width: 196
                height: 196

                Shape {
                    width: 214
                    height: 214
                    transformOrigin: Item.TopLeft
                    scale: 196 / 214
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: ColorUtils.applyAlpha(root.theme.accentPrimary, 0.34)
                        strokeWidth: 16
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        PathSvg {
                            path: "M 106.917,11.651 C 98.46,32.385 93.359,45.948 83.943,66.066 C 89.716,72.186 96.802,79.312 108.31,87.361 C 95.938,82.27 87.499,77.158 81.192,71.854 C 69.141,97 50.262,132.818 11.949,201.659 C 42.062,184.274 65.404,173.556 87.159,169.467 C 86.225,165.449 85.694,161.103 85.73,156.568 L 85.765,155.604 C 86.243,136.311 96.279,121.475 108.168,122.483 C 120.056,123.49 129.297,139.956 128.819,159.248 C 128.729,162.878 128.32,166.371 127.604,169.61 C 149.123,173.819 172.216,184.509 201.921,201.659 C 196.064,190.875 190.836,181.154 185.843,171.896 C 177.979,165.801 169.776,157.868 153.043,149.28 C 164.544,152.268 172.779,155.716 179.197,159.57 C 128.435,65.06 124.325,52.501 106.917,11.651 Z"
                        }
                    }

                    ShapePath {
                        fillColor: ColorUtils.applyAlpha(root.theme.accentPrimary, 0.12)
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
        }

        // Session Identity Strip + Telemetry Rows
        Rectangle {
            implicitWidth: sessionCol.implicitWidth + 24
            implicitHeight: sessionCol.implicitHeight + 18
            radius: 8
            color: ColorUtils.applyAlpha("#0a0a0d", 0.56)
            border.width: 1
            border.color: ColorUtils.applyAlpha(root.theme.accentPrimary, 0.25)

            ColumnLayout {
                id: sessionCol
                anchors.centerIn: parent
                spacing: 7

                RowLayout {
                    spacing: 8
                    Text {
                        text: (Config.options?.sidebar?.displayName || "").trim() || root.greeterUser || SystemInfo.username
                        font.family: "Noto Serif CJK KR"
                        font.pixelSize: 22
                        font.weight: Font.Bold
                        color: root.theme.textPrimary
                    }
                    Text {
                        text: root.isGreeter ? "// GREETD LOGIN" : "// USER SESSION"
                        font.family: root.theme.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: root.theme.accentPrimary
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: ColorUtils.applyAlpha(root.theme.accentPrimary, 0.35)
                }

                RowLayout {
                    spacing: 7
                    MaterialSymbol {
                        text: "timer"
                        iconSize: 15
                        color: root.theme.accentPrimary
                    }
                    Text {
                        text: `${DateTime.uptime} · UPTIME`
                        font.family: root.theme.monoFont
                        font.pixelSize: 12
                        color: root.theme.textPrimary
                    }
                }

                RowLayout {
                    spacing: 7
                    MaterialSymbol {
                        text: Weather.currentIcon || "wb_sunny"
                        iconSize: 15
                        color: root.theme.accentPrimary
                    }
                    Text {
                        text: {
                            const temp = (Weather.currentTemp && Weather.currentTemp.length > 0) ? Weather.currentTemp : "--°C";
                            const cond = (Weather.currentCondition && Weather.currentCondition.length > 0)
                                ? Weather.currentCondition.toUpperCase()
                                : "CLEAR SKY";
                            return `${temp} · ${cond}`;
                        }
                        font.family: root.theme.monoFont
                        font.pixelSize: 12
                        color: root.theme.textPrimary
                    }
                }
            }
        }
    }

    // =========================================================================
    // 4. TOP-RIGHT TELEMETRY STACK (WIFI, BATTERY, SINGLE ALERTS COUNT)
    // =========================================================================
    ColumnLayout {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: Math.max(66, parent.height * 0.085)
        anchors.rightMargin: Math.max(46, parent.width * 0.048)
        spacing: 8

        TelemetryPill {
            Layout.alignment: Qt.AlignRight
            theme: root.theme
            iconText: HardwareService.networkMaterialSymbol
            labelText: root.wifiLabel
        }

        TelemetryPill {
            Layout.alignment: Qt.AlignRight
            visible: Battery.available
            theme: root.theme
            iconText: Battery.isCharging ? "battery_charging_full" : Icons.getBatteryIcon(Math.round(Battery.percentage * 100))
            labelText: root.batteryLabel
        }

        // Single private alerts badge (contents never leaked on lockscreen; hidden in greeter mode)
        TelemetryPill {
            Layout.alignment: Qt.AlignRight
            visible: !root.isGreeter
            theme: root.theme
            iconText: root.alertCount > 0 ? "notifications_active" : "notifications_none"
            labelText: root.alertsLabel
            accentBorder: root.alertCount > 0
        }
    }

    component TelemetryPill: Rectangle {
        id: tp
        required property var theme
        required property string iconText
        required property string labelText
        property bool accentBorder: false

        implicitWidth: pillRow.implicitWidth + 24
        implicitHeight: 30
        radius: 6
        color: tp.theme.pillBg
        border.width: 1
        border.color: tp.accentBorder
            ? ColorUtils.applyAlpha(tp.theme.accentPrimary, 0.56)
            : ColorUtils.applyAlpha(tp.theme.accentPrimary, 0.30)

        RowLayout {
            id: pillRow
            anchors.centerIn: parent
            spacing: 8

            MaterialSymbol {
                text: tp.iconText
                iconSize: 15
                color: tp.theme.accentPrimary
            }

            Text {
                text: tp.labelText
                font.family: tp.theme.monoFont
                font.pixelSize: 12
                font.weight: Font.Medium
                color: tp.theme.textPrimary
            }
        }
    }

    component CornerHudMark: Item {
        id: chm
        required property var theme
        required property string label
        required property bool alignRight
        required property bool alignBottom

        implicitWidth: 260
        implicitHeight: 32

        readonly property color lineCol: ColorUtils.applyAlpha(chm.theme.textSecondary, 0.58)

        // Small '+' crosshair anchor cleanly in outer corner
        Item {
            width: 14
            height: 14
            anchors.left: chm.alignRight ? undefined : parent.left
            anchors.right: chm.alignRight ? parent.right : undefined
            anchors.top: chm.alignBottom ? undefined : parent.top
            anchors.bottom: chm.alignBottom ? parent.bottom : undefined

            Rectangle {
                anchors.centerIn: parent
                width: 12
                height: 1
                color: chm.lineCol
            }
            Rectangle {
                anchors.centerIn: parent
                width: 1
                height: 12
                color: chm.lineCol
            }
            Rectangle {
                anchors.centerIn: parent
                width: 5
                height: 5
                radius: 2.5
                color: "transparent"
                border.width: 1
                border.color: ColorUtils.applyAlpha(chm.theme.accentPrimary, 0.72)
            }
        }

        Text {
            anchors.left: chm.alignRight ? undefined : parent.left
            anchors.leftMargin: chm.alignRight ? 0 : 20
            anchors.right: chm.alignRight ? parent.right : undefined
            anchors.rightMargin: chm.alignRight ? 20 : 0
            anchors.top: chm.alignBottom ? undefined : parent.top
            anchors.bottom: chm.alignBottom ? parent.bottom : undefined
            text: chm.label
            font.family: chm.theme.monoFont
            font.pixelSize: 11
            color: ColorUtils.applyAlpha(chm.theme.textPrimary, 0.85)
        }
    }
}
