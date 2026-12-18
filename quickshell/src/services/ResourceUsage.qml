pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import "../components"
import Quickshell

/**
 * Legacy ResourceUsage singleton wrapper forwarding to consolidated EnvironmentService.
 */
Singleton {
    id: root

    readonly property real memoryTotal: EnvironmentService.memoryTotal
    readonly property real memoryFree: EnvironmentService.memoryFree
    readonly property real memoryUsed: EnvironmentService.memoryUsed
    readonly property real memoryUsedPercentage: EnvironmentService.memoryUsedPercentage
    readonly property real swapTotal: EnvironmentService.swapTotal
    readonly property real swapFree: EnvironmentService.swapFree
    readonly property real swapUsed: EnvironmentService.swapUsed
    readonly property real swapUsedPercentage: EnvironmentService.swapUsedPercentage
    readonly property real cpuUsage: EnvironmentService.cpuUsage
    readonly property string cpuTemp: EnvironmentService.cpuTemp
    readonly property real cpuTempValue: EnvironmentService.cpuTempValue
    readonly property bool gpuAvailable: EnvironmentService.gpuAvailable
    readonly property string gpuName: EnvironmentService.gpuName
    readonly property string gpuTemp: EnvironmentService.gpuTemp
    readonly property real gpuTempValue: EnvironmentService.gpuTempValue
    readonly property real gpuUsage: EnvironmentService.gpuUsage
    readonly property real vramUsedMb: EnvironmentService.vramUsedMb
    readonly property real vramTotalMb: EnvironmentService.vramTotalMb
    readonly property real vramUsagePercentage: EnvironmentService.vramUsagePercentage
    readonly property real netRxBytesPerSec: EnvironmentService.netRxBytesPerSec
    readonly property real netTxBytesPerSec: EnvironmentService.netTxBytesPerSec
    readonly property real netTotalBytesPerSec: EnvironmentService.netTotalBytesPerSec
    readonly property var cpuUsageHistory: EnvironmentService.cpuUsageHistory
    readonly property var cpuTempHistory: EnvironmentService.cpuTempHistory
    readonly property var memoryUsageHistory: EnvironmentService.memoryUsageHistory
    readonly property var swapUsageHistory: EnvironmentService.swapUsageHistory
    readonly property var gpuTempHistory: EnvironmentService.gpuTempHistory
    readonly property var gpuUsageHistory: EnvironmentService.gpuUsageHistory
    readonly property var vramUsageHistory: EnvironmentService.vramUsageHistory
    readonly property var netRxHistory: EnvironmentService.netRxHistory
    readonly property var netTxHistory: EnvironmentService.netTxHistory
    function kbToGbString(kb) { return EnvironmentService.kbToGbString(kb); }
    function formatRate(bps) { return EnvironmentService.formatRate(bps); }
}
