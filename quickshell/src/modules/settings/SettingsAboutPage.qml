pragma ComponentBehavior: Bound

import "../../core"
import "../../services"
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland

Flickable {
    id: root

    required property var theme
    property string filterQuery: ""

    contentWidth: width
    contentHeight: col.implicitHeight + 12
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    property bool _copied: false

    onVisibleChanged: {
        if (visible)
            EnvironmentService.refreshSystemInfo();
    }

    function matches(text) {
        const q = filterQuery.trim().toLowerCase();
        return q === "" || text.toLowerCase().includes(q);
    }

    function formatMemGiB(kb) {
        return `${(Number(kb || 0) / (1024 * 1024)).toFixed(1)} GiB`;
    }

    function buildSummaryText() {
        const lines = [
            `OS: ${EnvironmentService.osName || SystemInfo.distroName || "Linux"}`,
            `Host: ${EnvironmentService.hostName || "host"}`,
            `Kernel: ${EnvironmentService.kernelVersion || "-"}`,
            `Uptime: ${EnvironmentService.uptime || "-"}`,
            `Shell: ${EnvironmentService.shellName || "-"}`,
            `Desktop: ${EnvironmentService.compositorVersion || "Hyprland"} · Quickshell`,
            `CPU: ${EnvironmentService.cpuModel || "Unknown"}${EnvironmentService.cpuCores > 0 ? ` (${EnvironmentService.cpuCores} threads)` : ""}`,
            `Memory: ${formatMemGiB(ResourceUsage.memoryUsed)} / ${formatMemGiB(ResourceUsage.memoryTotal)} (${Math.round((ResourceUsage.memoryUsedPercentage || 0) * 100)}%)`,
            `GPU: ${ResourceUsage.gpuAvailable ? ResourceUsage.gpuName : "Integrated / Non-NVIDIA fallback"}`
        ];
        if (EnvironmentService.rootDiskTotal !== "")
            lines.push(`Disk (/): ${EnvironmentService.rootDiskUsed} / ${EnvironmentService.rootDiskTotal} (${EnvironmentService.rootDiskPercent})`);
        if (Battery.available)
            lines.push(`Battery: ${Math.round((Battery.percentage || 0) * 100)}% (${Battery.isCharging ? "Charging" : (Battery.isPluggedIn ? "Plugged in" : "Discharging")})`);
        if (HardwareService.wifiInterface)
            lines.push(`Network: ${HardwareService.networkName || "Disconnected"} · ${HardwareService.wifiInterface}${HardwareService.wifiIpv4 ? ` · ${HardwareService.wifiIpv4}` : ""}`);
        return lines.join("\n");
    }

    function copySummary() {
        Quickshell.clipboardText = buildSummaryText();
        root._copied = true;
        copiedResetTimer.restart();
    }

    Timer {
        id: copiedResetTimer
        interval: 1600
        repeat: false
        onTriggered: root._copied = false
    }

    // Inline key/value row helper
    component InfoRow: RowLayout {
        id: rowRoot
        required property string label
        required property string value
        property color valueColor: root.theme.textPrimary
        Layout.fillWidth: true
        spacing: 12

        Text {
            Layout.preferredWidth: 165
            text: rowRoot.label
            font.family: root.theme.uiFont
            font.pixelSize: 13
            color: root.theme.textMuted
        }
        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: rowRoot.value
            font.family: root.theme.monoFont
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: rowRoot.valueColor
        }
    }

    readonly property var monitorLines: {
        const list = Hyprland.monitors?.values ?? [];
        if (list.length === 0)
            return ["No active monitors detected"];
        return list.map(m => {
            const hz = m.refreshRate ? `${Math.round(m.refreshRate)} Hz` : "";
            const sc = m.scale ? `${Number(m.scale).toFixed(2).replace(/\.?0+$/, "")}x` : "1x";
            const res = `${m.width ?? "?"}×${m.height ?? "?"}`;
            return `${m.name}: ${res}${hz ? ` @ ${hz}` : ""} · scale ${sc}${m.focused ? " [ACTIVE]" : ""}`;
        });
    }

    ColumnLayout {
        id: col
        width: root.width
        spacing: 12

        SettingsHudPrimitives { id: ui }

        // 1. System Overview
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("System Overview")
            icon: "computer"
            visible: root.matches("system overview os distro host hostname kernel arch uptime user session shell desktop hyprland quickshell")

            InfoRow {
                label: Translation.tr("OS / Host")
                value: `${EnvironmentService.osName || SystemInfo.distroName || "Linux"} · ${EnvironmentService.hostName || "host"}`
            }
            InfoRow {
                label: Translation.tr("Kernel & Arch")
                value: EnvironmentService.kernelVersion || "-"
            }
            InfoRow {
                label: Translation.tr("Uptime")
                value: EnvironmentService.uptime || "-"
                valueColor: root.theme.accentBright
            }
            InfoRow {
                label: Translation.tr("User Session")
                value: `${SystemInfo.username} (${(Config.options?.sidebar?.displayName || "").trim() || SystemInfo.username})`
            }
            InfoRow {
                label: Translation.tr("Shell")
                value: EnvironmentService.shellName || "-"
            }
            InfoRow {
                label: Translation.tr("Desktop Stack")
                value: `${EnvironmentService.compositorVersion || "Hyprland"} · Quickshell Cockpit HUD`
            }
            InfoRow {
                label: Translation.tr("Windowing")
                value: SystemInfo.windowingSystem || "Wayland"
            }
        }

        // 2. Hardware & Live Telemetry
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Hardware & Live Telemetry")
            icon: "memory"
            visible: root.matches("hardware cpu cores temp load memory ram swap gpu nvidia vram disk storage battery sensor")

            InfoRow {
                label: Translation.tr("CPU")
                value: `${EnvironmentService.cpuModel || "Unknown"}${EnvironmentService.cpuCores > 0 ? ` (${EnvironmentService.cpuCores}T)` : ""}`
            }
            InfoRow {
                label: Translation.tr("CPU Load / Temp")
                value: `${Math.round((ResourceUsage.cpuUsage || 0) * 100)}% · ${EnvironmentService.cpuTemp && EnvironmentService.cpuTemp !== "--" ? `${EnvironmentService.cpuTemp}°C` : "N/A"}`
                valueColor: (EnvironmentService.cpuTempValue || 0) >= 82 ? root.theme.warning : root.theme.textPrimary
            }
            InfoRow {
                label: Translation.tr("Memory (RAM)")
                value: `${root.formatMemGiB(ResourceUsage.memoryUsed)} / ${root.formatMemGiB(ResourceUsage.memoryTotal)} (${Math.round((ResourceUsage.memoryUsedPercentage || 0) * 100)}%)`
            }
            InfoRow {
                visible: (ResourceUsage.swapTotal || 0) > 1024
                label: Translation.tr("Swap")
                value: `${root.formatMemGiB(ResourceUsage.swapUsed)} / ${root.formatMemGiB(ResourceUsage.swapTotal)} (${Math.round((ResourceUsage.swapUsedPercentage || 0) * 100)}%)`
            }
            InfoRow {
                label: Translation.tr("GPU Telemetry")
                value: ResourceUsage.gpuAvailable
                    ? `${ResourceUsage.gpuName} · ${Math.round((ResourceUsage.gpuUsage || 0) * 100)}% · ${ResourceUsage.gpuTemp || "--"}°C`
                    : "Integrated / Non-NVIDIA fallback active"
            }
            InfoRow {
                visible: ResourceUsage.gpuAvailable && (ResourceUsage.vramTotalMb || 0) > 0
                label: Translation.tr("GPU VRAM")
                value: `${Math.round(ResourceUsage.vramUsedMb || 0)} / ${Math.round(ResourceUsage.vramTotalMb || 0)} MiB (${Math.round((ResourceUsage.vramUsagePercentage || 0) * 100)}%)`
            }
            InfoRow {
                label: Translation.tr("Root Disk (/)")
                value: EnvironmentService.rootDiskTotal !== ""
                    ? `${EnvironmentService.rootDiskUsed} / ${EnvironmentService.rootDiskTotal} (${EnvironmentService.rootDiskPercent})`
                    : "-"
            }
            InfoRow {
                visible: Battery.available
                label: Translation.tr("Battery")
                value: {
                    const pct = `${Math.round((Battery.percentage || 0) * 100)}%`;
                    const state = Battery.isCharging ? "Charging" : (Battery.isPluggedIn ? "Plugged in" : "Discharging");
                    const rate = (Battery.energyRate || 0) > 0.05 ? ` · ${Battery.energyRate.toFixed(1)} W` : "";
                    const hlth = (Battery.health || 0) > 0 ? ` · Health ${Math.round(Battery.health)}%` : "";
                    return `${pct} · ${state}${rate}${hlth}`;
                }
            }
            InfoRow {
                label: Translation.tr("CPU Sensor")
                value: EnvironmentService.cpuTempPath || "Auto-detecting"
                valueColor: root.theme.textSecondary
            }
        }

        // 3. Display & Network
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Display & Network")
            icon: "monitor"
            visible: root.matches("display monitor resolution refresh scale network wifi ethernet ip gateway ssid")

            Repeater {
                model: root.monitorLines
                delegate: InfoRow {
                    required property string modelData
                    required property int index
                    label: index === 0 ? Translation.tr("Displays") : ""
                    value: modelData
                }
            }
            InfoRow {
                label: Translation.tr("Network")
                value: {
                    if (HardwareService.ethernet)
                        return `Ethernet${HardwareService.wifiIpv4 ? ` · ${HardwareService.wifiIpv4}` : ""}`;
                    if (HardwareService.networkName)
                        return `${HardwareService.networkName} (${HardwareService.networkStrength}%)${HardwareService.wifiInterface ? ` · ${HardwareService.wifiInterface}` : ""}`;
                    return HardwareService.wifiInterface ? `Disconnected (${HardwareService.wifiInterface})` : "Disconnected";
                }
            }
            InfoRow {
                visible: HardwareService.wifiIpv4 !== ""
                label: Translation.tr("IPv4 / Gateway")
                value: `${HardwareService.wifiIpv4}${HardwareService.wifiGateway ? ` · gw ${HardwareService.wifiGateway}` : ""}`
            }
            InfoRow {
                label: Translation.tr("Bluetooth")
                value: !HardwareService.bluetoothAvailable
                    ? "Unavailable"
                    : (!HardwareService.bluetoothEnabled
                        ? "Disabled"
                        : (HardwareService.bluetoothActiveDeviceCount > 0
                            ? `Active (${HardwareService.bluetoothActiveDeviceCount} connected)`
                            : "Enabled · Idle"))
            }
        }

        // 4. Configuration Paths & Summary Export
        SettingsHudPrimitives.HudSectionCard {
            theme: root.theme
            title: Translation.tr("Configuration Paths & Export")
            icon: "folder_open"
            visible: root.matches("config paths directory copy summary export clipboard quickshell hyprland")

            SettingsHudPrimitives.HudActionRow {
                theme: root.theme
                label: Translation.tr("Copy System Summary")
                description: Translation.tr("Copy OS, kernel, uptime, CPU, RAM, GPU, disk, and network specs to clipboard")
                buttonText: root._copied ? Translation.tr("COPIED") : Translation.tr("COPY")
                icon: root._copied ? "check" : "content_copy"
                onTriggered: root.copySummary()
            }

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
