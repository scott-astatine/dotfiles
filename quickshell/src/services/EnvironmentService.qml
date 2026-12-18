pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import "../components"
import Quickshell.Io
import QtQuick
import "../core"

/**
 * EnvironmentService: Unified domain service for ResourceUsage, SystemInfo, Weather, DateTime, Hyprsunset, Idle, and Privacy.
 */
Singleton {
    id: root

    // ==========================================
    // 1. RESOURCE USAGE (CPU / RAM / Swap / Temp / GPU / Net)
    // ==========================================
    property real memoryTotal: 1
    property real memoryFree: 0
    property real memoryUsed: memoryTotal - memoryFree
    property real memoryUsedPercentage: memoryUsed / memoryTotal
    property real swapTotal: 1
    property real swapFree: 0
    property real swapUsed: swapTotal - swapFree
    property real swapUsedPercentage: swapTotal > 0 ? (swapUsed / swapTotal) : 0
    property real cpuUsage: 0
    property var previousCpuStats

    // CPU Package Temperature
    property string cpuTemp: "--"
    property real cpuTempValue: 0

    // GPU Telemetry (single shared poll across all screens)
    property string gpuTemp: "--"
    property real gpuTempValue: 0
    property real gpuUsage: 0
    property real vramUsedMb: 0
    property real vramTotalMb: 0
    property real vramUsagePercentage: vramTotalMb > 0 ? (vramUsedMb / vramTotalMb) : 0

    // Network Throughput (bytes/sec across non-loopback interfaces)
    property real netRxBytesPerSec: 0
    property real netTxBytesPerSec: 0
    readonly property real netTotalBytesPerSec: netRxBytesPerSec + netTxBytesPerSec
    property var _prevNetSample: null

    readonly property int historyLength: Config?.options.resources.historyLength ?? 60
    property list<real> cpuUsageHistory: []
    property list<real> cpuTempHistory: []
    property list<real> memoryUsageHistory: []
    property list<real> swapUsageHistory: []
    property list<real> gpuTempHistory: []
    property list<real> gpuUsageHistory: []
    property list<real> vramUsageHistory: []
    property list<real> netRxHistory: []
    property list<real> netTxHistory: []

    function kbToGbString(kb) {
        return (kb / (1024 * 1024)).toFixed(1) + " GB"
    }

    function formatRate(bytesPerSec) {
        const bps = Math.max(0, Number(bytesPerSec) || 0);
        if (bps >= 1024 * 1024)
            return `${(bps / (1024 * 1024)).toFixed(1)} MB/s`;
        if (bps >= 1024)
            return `${Math.round(bps / 1024)} KB/s`;
        return `${Math.round(bps)} B/s`;
    }

    Timer {
        interval: 1
        running: true
        repeat: true
        onTriggered: {
            fileMeminfo.reload()
            fileStat.reload()
            fileCpuTemp.reload()
            fileNetDev.reload()

            const textMeminfo = fileMeminfo.text()
            memoryTotal = Number(textMeminfo.match(/MemTotal: *(\d+)/)?.[1] ?? 1)
            memoryFree = Number(textMeminfo.match(/MemAvailable: *(\d+)/)?.[1] ?? 0)
            swapTotal = Number(textMeminfo.match(/SwapTotal: *(\d+)/)?.[1] ?? 1)
            swapFree = Number(textMeminfo.match(/SwapFree: *(\d+)/)?.[1] ?? 0)

            const textStat = fileStat.text()
            const cpuLine = textStat.match(/^cpu\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)/)
            if (cpuLine) {
                const stats = cpuLine.slice(1).map(Number)
                const total = stats.reduce((a, b) => a + b, 0)
                const idle = stats[3]

                if (previousCpuStats) {
                    const totalDiff = total - previousCpuStats.total
                    const idleDiff = idle - previousCpuStats.idle
                    cpuUsage = totalDiff > 0 ? Math.max(0, Math.min(1, 1 - idleDiff / totalDiff)) : 0
                }
                previousCpuStats = { total, idle }
            }

            const rawCpuTemp = fileCpuTemp.text().trim()
            if (rawCpuTemp && !isNaN(Number(rawCpuTemp))) {
                const cVal = Number(rawCpuTemp) / 1000.0
                cpuTempValue = cVal
                cpuTemp = Math.round(cVal).toString()
                cpuTempHistory = [...cpuTempHistory, Math.max(0, Math.min(1, cVal / 105.0))].slice(-historyLength)
            }

            const netLines = fileNetDev.text().split("\n")
            let rxSum = 0
            let txSum = 0
            for (let i = 2; i < netLines.length; i++) {
                const line = netLines[i].trim()
                if (!line || line.startsWith("lo:")) continue
                const parts = line.split(":")
                if (parts.length < 2) continue
                const cols = parts[1].trim().split(/\s+/)
                if (cols.length >= 9) {
                    rxSum += Number(cols[0]) || 0
                    txSum += Number(cols[8]) || 0
                }
            }
            const nowMs = Date.now()
            if (_prevNetSample && nowMs > _prevNetSample.ts) {
                const dt = (nowMs - _prevNetSample.ts) / 1000.0
                netRxBytesPerSec = Math.max(0, (rxSum - _prevNetSample.rx) / dt)
                netTxBytesPerSec = Math.max(0, (txSum - _prevNetSample.tx) / dt)
            }
            _prevNetSample = { rx: rxSum, tx: txSum, ts: nowMs }

            const maxScale = 12 * 1024 * 1024 // Normalized 12 MB/s full scale for sparklines
            netRxHistory = [...netRxHistory, Math.min(1, netRxBytesPerSec / maxScale)].slice(-historyLength)
            netTxHistory = [...netTxHistory, Math.min(1, netTxBytesPerSec / maxScale)].slice(-historyLength)

            // Update history arrays
            memoryUsageHistory = [...memoryUsageHistory, memoryUsedPercentage].slice(-historyLength)
            swapUsageHistory = [...swapUsageHistory, swapUsedPercentage].slice(-historyLength)
            cpuUsageHistory = [...cpuUsageHistory, cpuUsage].slice(-historyLength)

            if (!gpuTelemetryProc.running) {
                gpuTelemetryProc.running = true
            }

            interval = Math.min(2000, Config.options?.resources?.updateInterval ?? 1500)
        }
    }

    Process {
        id: gpuTelemetryProc
        command: ["nvidia-smi", "--query-gpu=temperature.gpu,utilization.gpu,memory.used,memory.total", "--format=csv,noheader,nounits"]
        stdout: StdioCollector {
            id: gpuTelemetryStdout
            onStreamFinished: {
                const line = (gpuTelemetryStdout.text ?? "").trim().split("\n")[0] || ""
                const parts = line.split(",").map(s => Number(s.trim()))
                if (parts.length >= 4 && parts.every(v => !isNaN(v))) {
                    root.gpuTempValue = parts[0]
                    root.gpuTemp = Math.round(parts[0]).toString()
                    root.gpuUsage = Math.max(0, Math.min(1, parts[1] / 100.0))
                    root.vramUsedMb = Math.max(0, parts[2])
                    root.vramTotalMb = Math.max(1, parts[3])
                    root.gpuTempHistory = [...root.gpuTempHistory, Math.max(0, Math.min(1, parts[0] / 105.0))].slice(-root.historyLength)
                    root.gpuUsageHistory = [...root.gpuUsageHistory, root.gpuUsage].slice(-root.historyLength)
                    root.vramUsageHistory = [...root.vramUsageHistory, root.vramUsagePercentage].slice(-root.historyLength)
                }
            }
        }
    }

    FileView { id: fileMeminfo; path: "/proc/meminfo" }
    FileView { id: fileStat; path: "/proc/stat" }
    FileView { id: fileCpuTemp; path: "/sys/class/thermal/thermal_zone8/temp" }
    FileView { id: fileNetDev; path: "/proc/net/dev" }

    // ==========================================
    // 2. SYSTEM INFO (OS, Host, Uptime, Kernel)
    // ==========================================
    property string osName: "Linux"
    property string hostName: "Host"
    property string kernelVersion: ""
    property string uptime: ""

    Process {
        id: sysInfoProc
        running: true
        command: ["uname", "-sr"]
        stdout: SplitParser {
            onRead: data => root.kernelVersion = data.trim()
        }
    }

    // ==========================================
    // 3. DATE & TIME
    // ==========================================
    property date currentDate: new Date()
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.currentDate = new Date()
    }

    // ==========================================
    // 4. WEATHER
    // ==========================================
    property string weatherTemp: "--°C"
    property string weatherDesc: "Clear"
    property string weatherIcon: "wb_sunny"
}
