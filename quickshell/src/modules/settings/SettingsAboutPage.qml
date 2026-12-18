pragma ComponentBehavior: Bound

import "../../core"
import "../../services"
import QtQuick
import QtQuick.Layouts

Flickable {
    id: root

    required property var theme

    contentWidth: width
    contentHeight: col.implicitHeight + 8
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    ColumnLayout {
        id: col
        width: root.width
        spacing: 12

        SettingsHudPrimitives { id: ui }

        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("System Telemetry & Hardware")
            icon: "memory"

            Repeater {
                model: [
                    { k: "OS / Host", v: `${EnvironmentService.osName || "Arch Linux"} · ${EnvironmentService.hostName || "host"}` },
                    { k: "Kernel", v: EnvironmentService.kernelVersion || "-" },
                    { k: "Uptime", v: EnvironmentService.uptime || "-" },
                    { k: "User Session", v: `${SystemInfo.username} (${(Config.options?.sidebar?.displayName || "").trim() || SystemInfo.username})` },
                    { k: "Desktop Stack", v: "Hyprland (Lua >= 0.55) + Quickshell Cockpit HUD" },
                    { k: "GPU Telemetry", v: ResourceUsage.gpuAvailable ? `${ResourceUsage.gpuName} (NVIDIA)` : "Integrated / Non-NVIDIA fallback active" },
                    { k: "CPU Sensor", v: EnvironmentService.cpuTempPath || "Auto-detecting" }
                ]
                delegate: RowLayout {
                    id: infoRow
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 12
                    Text {
                        Layout.preferredWidth: 160
                        text: infoRow.modelData.k
                        font.family: root.theme.uiFont
                        font.pixelSize: 13
                        color: root.theme.textMuted
                    }
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: infoRow.modelData.v
                        font.family: root.theme.monoFont
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: root.theme.textPrimary
                    }
                }
            }
        }

        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Configuration Paths")
            icon: "folder_open"

            SettingsHudPrimitives.HudActionRow {
                theme: root.theme
                label: Translation.tr("Quickshell Config Directory")
                description: Directories.shellConfig
                buttonText: Translation.tr("OPEN")
                icon: "folder"
                onTriggered: Qt.openUrlExternally(`file://${Directories.shellConfig}`)
            }

            SettingsHudPrimitives.HudActionRow {
                theme: root.theme
                label: Translation.tr("Hyprland Config Directory")
                description: Directories.config.replace("file://", "") + "/hypr"
                buttonText: Translation.tr("OPEN")
                icon: "folder"
                onTriggered: Qt.openUrlExternally(`${Directories.config}/hypr`)
            }
        }
    }
}
