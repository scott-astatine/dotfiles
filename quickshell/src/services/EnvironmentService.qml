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

    // CPU Package Temperature (auto-discovered thermal zone)
    property string cpuTemp: "--"
    property real cpuTempValue: 0
    property string cpuTempPath: ""

    // GPU Telemetry (NVIDIA optional with clean fallback when absent)
    property bool gpuAvailable: false
    property string gpuName: ""
    property bool _gpuDisabled: false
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
            if (root.cpuTempPath !== "")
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

            const rawCpuTemp = root.cpuTempPath !== "" ? fileCpuTemp.text().trim() : ""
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

            if (!root._gpuDisabled && !gpuTelemetryProc.running) {
                gpuTelemetryProc.running = true
            }

            interval = Math.min(2000, Config.options?.resources?.updateInterval ?? 1500)
        }
    }

    Process {
        id: discoverCpuTempProc
        running: true
        command: [
            "bash", "-c",
            "for z in /sys/class/thermal/thermal_zone*; do t=$(cat \"$z/type\" 2>/dev/null); case \"$t\" in x86_pkg_temp|Tctl|k10temp|coretemp) echo \"$z/temp\"; exit 0;; esac; done; for h in /sys/class/hwmon/hwmon*; do n=$(cat \"$h/name\" 2>/dev/null); case \"$n\" in coretemp|k10temp|zenpower) [ -r \"$h/temp1_input\" ] && echo \"$h/temp1_input\" && exit 0;; esac; done; [ -r /sys/class/thermal/thermal_zone0/temp ] && echo /sys/class/thermal/thermal_zone0/temp || true"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const discovered = text.trim().split("\n")[0] || "";
                if (discovered)
                    root.cpuTempPath = discovered;
            }
        }
    }

    Process {
        id: gpuTelemetryProc
        command: ["nvidia-smi", "--query-gpu=temperature.gpu,utilization.gpu,memory.used,memory.total,name", "--format=csv,noheader,nounits"]
        stdout: StdioCollector {
            id: gpuTelemetryStdout
            onStreamFinished: {
                const line = (gpuTelemetryStdout.text ?? "").trim().split("\n")[0] || ""
                const rawParts = line.split(",")
                const numParts = rawParts.slice(0, 4).map(s => Number(s.trim()))
                if (rawParts.length >= 4 && numParts.every(v => !isNaN(v))) {
                    root.gpuAvailable = true
                    root.gpuName = (rawParts[4] ?? "NVIDIA").trim().replace(/^NVIDIA\s+/i, "")
                    root.gpuTempValue = numParts[0]
                    root.gpuTemp = Math.round(numParts[0]).toString()
                    root.gpuUsage = Math.max(0, Math.min(1, numParts[1] / 100.0))
                    root.vramUsedMb = Math.max(0, numParts[2])
                    root.vramTotalMb = Math.max(1, numParts[3])
                    root.gpuTempHistory = [...root.gpuTempHistory, Math.max(0, Math.min(1, numParts[0] / 105.0))].slice(-root.historyLength)
                    root.gpuUsageHistory = [...root.gpuUsageHistory, root.gpuUsage].slice(-root.historyLength)
                    root.vramUsageHistory = [...root.vramUsageHistory, root.vramUsagePercentage].slice(-root.historyLength)
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                root.gpuAvailable = false
                root._gpuDisabled = true
                root.gpuTemp = "--"
                root.gpuName = ""
            }
        }
    }

    FileView { id: fileMeminfo; path: "/proc/meminfo" }
    FileView { id: fileStat; path: "/proc/stat" }
    FileView { id: fileCpuTemp; path: root.cpuTempPath }
    FileView { id: fileNetDev; path: "/proc/net/dev" }

    // ==========================================
    // 2. SYSTEM INFO (OS, Host, Uptime, Kernel, CPU, Disk)
    // ==========================================
    property string osName: "Linux"
    property string hostName: "Host"
    property string kernelVersion: ""
    property string uptime: ""
    property int uptimeSeconds: 0
    property string cpuModel: ""
    property int cpuCores: 0
    property string shellName: ""
    property string compositorVersion: ""
    property string rootDiskUsed: ""
    property string rootDiskTotal: ""
    property string rootDiskPercent: ""

    function formatUptime(totalSec) {
        const s = Math.max(0, Math.floor(Number(totalSec) || 0));
        const days = Math.floor(s / 86400);
        const hours = Math.floor((s % 86400) / 3600);
        const mins = Math.floor((s % 3600) / 60);
        if (days > 0) return `${days}d ${hours}h ${mins}m`;
        if (hours > 0) return `${hours}h ${mins}m`;
        return `${mins}m`;
    }

    function refreshSystemInfo() {
        if (!uptimeProc.running)
            uptimeProc.running = true;
        if (!diskInfoProc.running)
            diskInfoProc.running = true;
    }

    Process {
        id: sysInfoProc
        running: true
        command: [
            "bash", "-c",
            "echo \"KERNEL=$(uname -srm)\"; "
            + "echo \"HOST=$(cat /proc/sys/kernel/hostname 2>/dev/null || hostname 2>/dev/null)\"; "
            + "echo \"OS=$(grep -m1 '^PRETTY_NAME=' /etc/os-release 2>/dev/null | cut -d= -f2- | tr -d '\"')\"; "
            + "echo \"CPU=$(grep -m1 '^model name' /proc/cpuinfo 2>/dev/null | cut -d: -f2- | sed 's/^ *//')\"; "
            + "echo \"CORES=$(nproc 2>/dev/null)\"; "
            + "echo \"SHELL=$(basename \"${SHELL:-sh}\")\"; "
            + "echo \"HYPR=$(hyprctl version 2>/dev/null | head -n1 | awk '{print $1\" \"$2}')\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                for (const line of lines) {
                    const eq = line.indexOf("=");
                    if (eq <= 0) continue;
                    const k = line.slice(0, eq).trim();
                    const v = line.slice(eq + 1).trim();
                    if (!v) continue;
                    if (k === "KERNEL") root.kernelVersion = v;
                    else if (k === "HOST") root.hostName = v;
                    else if (k === "OS") root.osName = v;
                    else if (k === "CPU") root.cpuModel = v;
                    else if (k === "CORES") root.cpuCores = parseInt(v, 10) || 0;
                    else if (k === "SHELL") root.shellName = v;
                    else if (k === "HYPR") root.compositorVersion = v;
                }
            }
        }
    }

    Process {
        id: uptimeProc
        running: true
        command: ["cat", "/proc/uptime"]
        stdout: StdioCollector {
            onStreamFinished: {
                const first = text.trim().split(/\s+/)[0];
                const secs = Number(first);
                if (!isNaN(secs) && secs >= 0) {
                    root.uptimeSeconds = Math.floor(secs);
                    root.uptime = root.formatUptime(secs);
                }
            }
        }
    }

    Process {
        id: diskInfoProc
        running: true
        command: ["bash", "-c", "LC_ALL=C df -h / 2>/dev/null | awk 'NR==2{print $3\"|\"$2\"|\"$5}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.trim().split("|");
                if (parts.length === 3) {
                    root.rootDiskUsed = parts[0];
                    root.rootDiskTotal = parts[1];
                    root.rootDiskPercent = parts[2];
                }
            }
        }
    }

    Timer {
        id: sysInfoRefreshTimer
        interval: 30000
        running: true
        repeat: true
        onTriggered: root.refreshSystemInfo()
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
