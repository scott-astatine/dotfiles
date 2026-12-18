pragma ComponentBehavior: Bound

import ".."
import "../../../services"
import "../../../components"
import "../../../core"
import QtQuick
import QtQuick.Layouts

StyledPopup {
    id: root
    readonly property var theme: hudTheme

    ColumnLayout {
        id: columnLayout
        width: Math.max(header.implicitWidth, gridLayout.implicitWidth, 290)
        spacing: 8

        RowLayout {
            id: header
            Layout.fillWidth: true
            spacing: 8

            MaterialSymbol {
                fill: 1
                text: Icons.getWeatherIcon(Weather.data.wCode) ?? "cloud"
                iconSize: 20
                color: theme.accent
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                StyledText {
                    text: String(Weather.data.city || "LOCAL").toUpperCase()
                    font.family: theme.monoFont
                    font.weight: Font.Bold
                    font.pixelSize: 11
                    color: theme.textPrimary
                }
                StyledText {
                    font.family: theme.monoFont
                    font.pixelSize: 10
                    color: theme.textSecondary
                    text: `${Weather.data.temp}  ·  ${Translation.tr("Feels like %1").arg(Weather.data.tempFeelsLike)}`
                }
            }

            StyledText {
                text: Weather.data.lastRefresh
                font.family: theme.monoFont
                font.pixelSize: 10
                color: theme.textMuted
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: theme.dividerColor
        }

        GridLayout {
            id: gridLayout
            Layout.fillWidth: true
            columns: 2
            rowSpacing: 6
            columnSpacing: 6
            uniformCellWidths: true

            WeatherCard {
                title: Translation.tr("UV Index")
                symbol: "wb_sunny"
                value: Weather.data.uv
            }
            WeatherCard {
                title: Translation.tr("Wind")
                symbol: "air"
                value: `(${Weather.data.windDir}) ${Weather.data.wind}`
            }
            WeatherCard {
                title: Translation.tr("Precipitation")
                symbol: "rainy_light"
                value: Weather.data.precip
            }
            WeatherCard {
                title: Translation.tr("Humidity")
                symbol: "humidity_low"
                value: Weather.data.humidity
            }
            WeatherCard {
                title: Translation.tr("Visibility")
                symbol: "visibility"
                value: Weather.data.visib
            }
            WeatherCard {
                title: Translation.tr("Pressure")
                symbol: "readiness_score"
                value: Weather.data.press
            }
            WeatherCard {
                title: Translation.tr("Sunrise")
                symbol: "wb_twilight"
                value: Weather.data.sunrise
            }
            WeatherCard {
                title: Translation.tr("Sunset")
                symbol: "bedtime"
                value: Weather.data.sunset
            }
        }
    }
}
