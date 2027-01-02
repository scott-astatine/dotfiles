pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import "../components"
import Quickshell.Services.Pipewire
import Quickshell.Bluetooth
import Quickshell.Io
import QtQuick
import "../core"
import "../core/functions"

/**
 * HardwareService: Unified domain service managing Audio, Network, Bluetooth, Brightness, and Battery.
 */
Singleton {
    id: root

    // ==========================================
    // 1. AUDIO (Pipewire Sink/Source & Volume)
    // ==========================================
    property bool audioReady: Pipewire.defaultAudioSink?.ready ?? false
    property PwNode sink: Pipewire.defaultAudioSink
    property PwNode source: Pipewire.defaultAudioSource
    readonly property real hardMaxValue: 2.00
    property string audioTheme: Config.options.sounds.theme
    readonly property real audioValue: sink?.audio?.volume ?? 0

    function friendlyDeviceName(node) {
        return (node?.nickname || node?.description || Translation.tr("Unknown"))
    }
    function appNodeDisplayName(node) {
        return (node?.properties?.["application.name"] || node?.description || node?.name || Translation.tr("Unknown"))
    }
    function correctType(node, isSink) {
        return (node?.isSink === isSink) && node?.audio
    }
    function appNodes(isSink) {
        return Pipewire.nodes.values.filter((node) => {
            return root.correctType(node, isSink) && node.isStream
        })
    }
    function devices(isSink) {
        return Pipewire.nodes.values.filter(node => {
            return root.correctType(node, isSink) && !node.isStream
        })
    }
    readonly property list<var> outputAppNodes: root.appNodes(true)
    readonly property list<var> inputAppNodes: root.appNodes(false)
    readonly property list<var> outputDevices: root.devices(true)
    readonly property list<var> inputDevices: root.devices(false)

    signal sinkProtectionTriggered(string reason)

    function toggleAudioMute() {
        if (sink?.audio) sink.audio.muted = !sink.audio.muted
    }
    function toggleMicMute() {
        if (source?.audio) source.audio.muted = !source.audio.muted
    }
    function incrementVolume() {
        if (!sink?.audio) return
        const currentVolume = sink.audio.volume
        const step = currentVolume < 0.1 ? 0.01 : 0.02
        sink.audio.volume = Math.min(1, sink.audio.volume + step)
    }
    function decrementVolume() {
        if (!sink?.audio) return
        const currentVolume = sink.audio.volume
        const step = currentVolume < 0.1 ? 0.01 : 0.02
        sink.audio.volume = Math.max(0, sink.audio.volume - step)
    }
    function setDefaultSink(node) {
        Pipewire.preferredDefaultAudioSink = node
    }
    function setDefaultSource(node) {
        Pipewire.preferredDefaultAudioSource = node
    }

    PwObjectTracker {
        objects: [sink, source]
    }

    // Protection against sudden volume spikes
    Connections {
        target: sink?.audio ?? null
        property bool lastReady: false
        property real lastVolume: 0
        function onVolumeChanged() {
            if (!Config.options.audio.protection.enable) return
            const newVolume = sink.audio.volume
            if (isNaN(newVolume) || newVolume === undefined || newVolume === null) {
                lastReady = false
                lastVolume = 0
                return
            }
            if (!lastReady) {
                lastVolume = newVolume
                lastReady = true
                return
            }
            const volumeDiff = newVolume - lastVolume
            const maxJump = (Config.options.audio.protection.maxAllowedIncrease ?? 10) / 100
            const maxLimit = (Config.options.audio.protection.maxAllowed ?? 99) / 100
            if (volumeDiff > maxJump) {
                sink.audio.volume = lastVolume
                root.sinkProtectionTriggered(Translation.tr("Prevented sudden volume spike (%1%)").arg(Math.round(volumeDiff * 100)))
            } else if (newVolume > maxLimit) {
                sink.audio.volume = maxLimit
                lastVolume = maxLimit
                root.sinkProtectionTriggered(Translation.tr("Capped volume at %1%").arg(Math.round(maxLimit * 100)))
            } else {
                lastVolume = newVolume
            }
        }
    }

    // ==========================================
    // 2. BLUETOOTH (BlueZ Adapter & Devices)
    // ==========================================
    readonly property bool bluetoothAvailable: Bluetooth.adapters.values.length > 0
    readonly property bool bluetoothEnabled: Bluetooth.defaultAdapter?.enabled ?? false
    readonly property BluetoothDevice bluetoothFirstActiveDevice: Bluetooth.defaultAdapter?.devices.values.find(device => device.connected) ?? null
    readonly property int bluetoothActiveDeviceCount: Bluetooth.defaultAdapter?.devices.values.filter(device => device.connected).length ?? 0
    readonly property bool bluetoothConnected: Bluetooth.devices.values.some(d => d.connected)

    function bluetoothSortFunction(a, b) {
        const macRegex = /^([0-9A-Fa-f]{2}-){5}[0-9A-Fa-f]{2}$/
        const aIsMac = macRegex.test(a.name)
        const bIsMac = macRegex.test(b.name)
        if (aIsMac !== bIsMac) return aIsMac ? 1 : -1
        return a.name.localeCompare(b.name)
    }
    property list<var> bluetoothConnectedDevices: Bluetooth.devices.values.filter(d => d.connected).sort(bluetoothSortFunction)
    property list<var> bluetoothPairedButNotConnectedDevices: Bluetooth.devices.values.filter(d => d.paired && !d.connected).sort(bluetoothSortFunction)
    property list<var> bluetoothUnpairedDevices: Bluetooth.devices.values.filter(d => !d.paired && !d.connected).sort(bluetoothSortFunction)
    property list<var> bluetoothFriendlyDeviceList: [
        ...bluetoothConnectedDevices,
        ...bluetoothPairedButNotConnectedDevices,
        ...bluetoothUnpairedDevices
    ]
    property string _inspectedBtMac: ""
    property var bluetoothDeviceMeta: ({})
    property bool bluetoothAgentReady: false
    property var bluetoothPairingPrompt: null
    property string bluetoothPairingError: ""
    property var _pendingBtPairDevice: null
    property string _pendingBtPairAddress: ""

    function _ensureBluetoothPairable() {
        if (Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled) {
            if (typeof Bluetooth.defaultAdapter.pairable === "boolean") {
                Bluetooth.defaultAdapter.pairable = true;
            } else {
                btCmdProc.exec(["bluetoothctl", "pairable", "on"]);
            }
        }
    }

    function _sendBtAgentCommand(obj) {
        if (!btAgentProc.running) return;
        btAgentProc.write(JSON.stringify(obj) + "\n");
    }

    function respondBluetoothPairing(accept, value = "") {
        const prompt = root.bluetoothPairingPrompt;
        if (!prompt) return;
        if (prompt.event === "display_passkey" || prompt.event === "display_pin") {
            root.bluetoothPairingPrompt = null;
            return;
        }
        if (accept && (prompt.event === "pin" || prompt.event === "passkey")) {
            root._sendBtAgentCommand({ id: prompt.id, action: "submit", value: String(value || "").trim() });
        } else {
            root._sendBtAgentCommand({ id: prompt.id, action: accept ? "accept" : "reject" });
        }
        root.bluetoothPairingPrompt = null;
    }

    function cancelBluetoothPairing() {
        if (root.bluetoothPairingPrompt) {
            root._sendBtAgentCommand({ action: "cancel_all" });
            root.bluetoothPairingPrompt = null;
        }
        if (root._pendingBtPairDevice && typeof root._pendingBtPairDevice.cancelPair === "function") {
            root._pendingBtPairDevice.cancelPair();
        }
        root._pendingBtPairDevice = null;
        root._pendingBtPairAddress = "";
    }

    function setBluetoothEnabled(enabled) {
        if (Bluetooth.defaultAdapter) {
            Bluetooth.defaultAdapter.enabled = Boolean(enabled);
            if (enabled && typeof Bluetooth.defaultAdapter.pairable === "boolean") {
                Bluetooth.defaultAdapter.pairable = true;
            }
        }
        btCmdProc.exec(["bluetoothctl", "power", enabled ? "on" : "off"]);
        if (enabled) Qt.callLater(() => root._ensureBluetoothPairable());
    }

    function setBluetoothDiscovering(enabled) {
        if (Bluetooth.defaultAdapter) {
            if (enabled && !Bluetooth.defaultAdapter.enabled) {
                Bluetooth.defaultAdapter.enabled = true;
            }
            if (enabled) root._ensureBluetoothPairable();
            Bluetooth.defaultAdapter.discovering = Boolean(enabled);
        }
    }

    function toggleBluetoothDevice(dev) {
        if (!dev) return;
        root.bluetoothPairingError = "";
        if (dev.connected) {
            dev.disconnect();
        } else if (!dev.paired && typeof dev.pair === "function") {
            root._ensureBluetoothPairable();
            root._pendingBtPairDevice = dev;
            root._pendingBtPairAddress = dev.address || "";
            dev.pair();
        } else {
            if (typeof dev.trusted === "boolean") {
                dev.trusted = true;
            } else if (dev.address) {
                btCmdProc.exec(["bluetoothctl", "trust", dev.address]);
            }
            dev.connect();
        }
        if (dev.address) inspectBluetoothDevice(dev.address);
    }

    Connections {
        target: root._pendingBtPairDevice
        ignoreUnknownSignals: true
        function onPairedChanged() {
            const dev = root._pendingBtPairDevice;
            if (!dev || !dev.paired) return;
            root._pendingBtPairDevice = null;
            root._pendingBtPairAddress = "";
            root.bluetoothPairingError = "";
            root.bluetoothPairingPrompt = null;
            if (typeof dev.trusted === "boolean") {
                dev.trusted = true;
            } else if (dev.address) {
                btCmdProc.exec(["bluetoothctl", "trust", dev.address]);
            }
            btPostPairTimer.targetDevice = dev;
            btPostPairTimer.restart();
        }
        function onPairingChanged() {
            const dev = root._pendingBtPairDevice;
            if (!dev || dev.pairing || dev.paired) return;
            // Pairing stopped without establishing a bond
            btPairFailGraceTimer.restart();
        }
    }

    Timer {
        id: btPairFailGraceTimer
        interval: 450
        repeat: false
        onTriggered: {
            const dev = root._pendingBtPairDevice;
            if (dev && !dev.paired && !dev.pairing) {
                root._pendingBtPairDevice = null;
                root._pendingBtPairAddress = "";
                root.bluetoothPairingPrompt = null;
            }
        }
    }

    Timer {
        id: btPostPairTimer
        property var targetDevice: null
        interval: 200
        repeat: false
        onTriggered: {
            const dev = targetDevice;
            targetDevice = null;
            if (!dev) return;
            dev.connect();
            if (dev.address) root.inspectBluetoothDevice(dev.address);
        }
    }

    Timer {
        id: btAgentRestartTimer
        interval: 4000
        repeat: false
        onTriggered: {
            if (!Directories.isGreeterMode && root.bluetoothAvailable && !btAgentProc.running) {
                btAgentProc.running = true;
            }
        }
    }

    Process {
        id: btAgentProc
        stdinEnabled: true
        command: ["python3", `${FileUtils.trimFileProtocol(Directories.scriptPath)}/bluetooth/bt_agent.py`]
        running: !Directories.isGreeterMode && root.bluetoothAvailable
        stdout: SplitParser {
            onRead: line => {
                const raw = (line || "").trim();
                if (!raw) return;
                try {
                    const msg = JSON.parse(raw);
                    if (msg.event === "registered") {
                        root.bluetoothAgentReady = true;
                    } else if (msg.event === "cancel") {
                        root.bluetoothPairingPrompt = null;
                    } else if (msg.event === "error") {
                        root.bluetoothPairingError = String(msg.message || "Bluetooth agent error");
                    } else if (msg.event === "confirm" || msg.event === "authorize" || msg.event === "authorize_service"
                        || msg.event === "pin" || msg.event === "passkey"
                        || msg.event === "display_passkey" || msg.event === "display_pin") {
                        root.bluetoothPairingError = "";
                        root.bluetoothPairingPrompt = msg;
                        if (!GlobalStates.bluetoothPopupOpen) {
                            GlobalStates.wifiPopupOpen = false;
                            GlobalStates.bluetoothPopupOpen = true;
                        }
                    }
                } catch (e) {}
            }
        }
        onExited: {
            root.bluetoothAgentReady = false;
            root.bluetoothPairingPrompt = null;
            btAgentRestartTimer.restart();
        }
    }

    function setBluetoothTrusted(dev, trusted) {
        if (!dev || !dev.address) return;
        if (typeof dev.trusted === "boolean") {
            dev.trusted = Boolean(trusted);
        }
        btCmdProc.exec(["bluetoothctl", trusted ? "trust" : "untrust", dev.address]);
        Qt.callLater(() => inspectBluetoothDevice(dev.address));
    }

    function forgetBluetoothDevice(dev) {
        if (!dev) return;
        const mac = dev.address || "";
        if (typeof dev.forget === "function") {
            dev.forget();
        } else if (mac) {
            btCmdProc.exec(["bluetoothctl", "remove", mac]);
        }
    }

    function inspectBluetoothDevice(mac) {
        const clean = (mac || "").trim();
        _inspectedBtMac = clean;
        if (!clean) {
            bluetoothDeviceMeta = ({});
            return;
        }
        btInfoProc.exec(["bash", "-c", `LC_ALL=C bluetoothctl info '${clean.replace(/'/g, "'\\''")}' 2>/dev/null || true`]);
    }

    // ==========================================
    // 3. NETWORK (NetworkManager & Wi-Fi)
    // ==========================================
    property bool wifi: true
    property bool ethernet: false
    property bool wifiEnabled: true
    property bool wifiScanning: false
    property bool wifiConnecting: netConnectProc.running
    property var wifiConnectTarget: null
    property list<var> wifiNetworks: []
    property var savedSsids: []
    property string wifiInterface: ""
    property string wifiIpv4: ""
    property string wifiGateway: ""
    property bool wifiAutoconnect: true
    property string _inspectedWifiSsid: ""
    property string wifiActionError: ""
    readonly property var activeWifi: wifiNetworks.find(n => n.active) ?? null
    readonly property list<var> friendlyWifiNetworks: [...wifiNetworks].sort((a, b) => {
        if (a.active && !b.active) return -1
        if (!a.active && b.active) return 1
        return b.strength - a.strength
    })
    property string wifiStatus: "disconnected"
    readonly property string networkName: activeWifi?.ssid ?? (ethernet ? Translation.tr("Ethernet") : "")
    readonly property int networkStrength: activeWifi?.strength ?? 0
    readonly property string networkMaterialSymbol: root.ethernet
        ? "lan"
        : (root.wifiEnabled && root.wifiStatus === "connected")
            ? (
                root.networkStrength > 83 ? "signal_wifi_4_bar" :
                root.networkStrength > 67 ? "network_wifi" :
                root.networkStrength > 50 ? "network_wifi_3_bar" :
                root.networkStrength > 33 ? "network_wifi_2_bar" :
                root.networkStrength > 17 ? "network_wifi_1_bar" :
                "signal_wifi_0_bar"
            )
            : (root.wifiStatus === "connecting")
                ? "signal_wifi_statusbar_not_connected"
                : (root.wifiStatus === "disconnected")
                    ? "wifi_find"
                    : (root.wifiStatus === "disabled")
                        ? "signal_wifi_off"
                        : "signal_wifi_bad"

    readonly property var _wifiListCmd: ["bash", "-c", "LC_ALL=C nmcli -t -f ACTIVE,SSID,BSSID,SIGNAL,SECURITY,CHAN,FREQ,RATE dev wifi list --rescan no 2>/dev/null || true"]
    property real _liveLinkRxMbps: 0
    property real _liveLinkTxMbps: 0
    property int _liveLinkDbm: 0
    property string _liveLinkStandard: ""
    property string _liveLinkSsid: ""
    property var _rawWifiListText: ""

    function _pollWifiList() {
        if (!root.wifiEnabled || wifiListProc.running) return
        wifiListProc.exec(root._wifiListCmd)
    }

    function _refreshWifiStatus() {
        if (!wifiRadioProc.running)
            wifiRadioProc.exec(["bash", "-c", "LC_ALL=C nmcli radio wifi"])
        if (!netStatusProc.running)
            netStatusProc.exec(["bash", "-c", "LC_ALL=C nmcli -t -f TYPE,STATE dev"])
        if (!savedConnProc.running)
            savedConnProc.exec(["bash", "-c", "LC_ALL=C nmcli -t -f NAME connection show"])
        if (root.wifiEnabled) {
            root._pollWifiList()
        }
    }

    function _refreshLiveLink() {
        if (iwLinkProc.running) return
        iwLinkProc.exec(["bash", "-c", "DEV=$(LC_ALL=C nmcli -t -f DEVICE,TYPE,STATE dev | awk -F: '$2==\"wifi\" && $3==\"connected\"{print $1; exit}'); [ -n \"$DEV\" ] && command -v iw >/dev/null 2>&1 && LC_ALL=C iw dev \"$DEV\" link 2>/dev/null || true"])
    }

    function enableWifi(enabled = true) {
        const cmd = enabled ? "on" : "off"
        enableWifiProc.exec(["nmcli", "radio", "wifi", cmd])
    }
    function toggleWifi() {
        enableWifi(!wifiEnabled)
    }
    function rescanWifi() {
        if (!root.wifiEnabled || rescanProc.running) return
        wifiScanning = true
        rescanProc.exec(["bash", "-c", "LC_ALL=C nmcli dev wifi rescan 2>/dev/null || true"])
    }
    function connectToWifiNetwork(accessPoint) {
        if (!accessPoint || !accessPoint.ssid || accessPoint.active) return
        root.wifiActionError = ""
        root.wifiConnectTarget = accessPoint
        if (accessPoint.isSaved) {
            const ssidEscaped = accessPoint.ssid.replace(/'/g, "'\\''")
            netConnectProc.exec(["bash", "-c", `LC_ALL=C nmcli dev wifi connect '${ssidEscaped}'`])
        } else if (accessPoint.isSecure) {
            accessPoint.askingPassword = true
        } else {
            const ssidEscaped = accessPoint.ssid.replace(/'/g, "'\\''")
            netConnectProc.exec(["bash", "-c", `LC_ALL=C nmcli dev wifi connect '${ssidEscaped}'`])
        }
    }
    function disconnectWifiNetwork() {
        if (activeWifi && activeWifi.ssid) {
            root.wifiActionError = ""
            const ssidEscaped = activeWifi.ssid.replace(/'/g, "'\\''")
            disconnectProc.exec(["bash", "-c", `LC_ALL=C nmcli connection down '${ssidEscaped}'`])
        }
    }
    function forgetWifiNetwork(accessPoint) {
        if (!accessPoint || !accessPoint.ssid) return
        root.wifiActionError = ""
        const ssidEscaped = accessPoint.ssid.replace(/'/g, "'\\''")
        forgetProc.exec(["bash", "-c", `LC_ALL=C nmcli connection delete '${ssidEscaped}'`])
    }
    function changeWifiPassword(network, password) {
        if (!network || !network.ssid) return
        network.askingPassword = false
        root.wifiActionError = ""
        root.wifiConnectTarget = network
        const ssidEscaped = network.ssid.replace(/'/g, "'\\''")
        const passwordEscaped = password.replace(/'/g, "'\\''")
        netConnectProc.exec(["bash", "-c", `LC_ALL=C nmcli dev wifi connect '${ssidEscaped}' password '${passwordEscaped}'`])
    }
    function inspectWifiConnection(ssid) {
        const clean = (ssid || "").trim()
        root._inspectedWifiSsid = clean
        if (!clean || !(root.savedSsids || []).includes(clean)) {
            root.wifiAutoconnect = false
            return
        }
        const ssidEscaped = clean.replace(/'/g, "'\\''")
        wifiAutoconnectProc.exec(["bash", "-c", `LC_ALL=C nmcli -g connection.autoconnect connection show '${ssidEscaped}' 2>/dev/null || echo yes`])
    }
    function setWifiAutoconnect(ssid, enabled) {
        const clean = (ssid || "").trim()
        if (!clean) return
        const ssidEscaped = clean.replace(/'/g, "'\\''")
        const val = enabled ? "yes" : "no"
        root.wifiAutoconnect = Boolean(enabled)
        wifiAutoconnectSetProc.exec(["bash", "-c", `LC_ALL=C nmcli connection modify '${ssidEscaped}' connection.autoconnect ${val}`])
    }
    function refreshActiveTelemetry() {
        if (!netIpProc.running) {
            netIpProc.exec(["bash", "-c", "DEV=$(LC_ALL=C nmcli -t -f DEVICE,TYPE dev | awk -F: '$2==\"wifi\"{print $1; exit}'); [ -n \"$DEV\" ] && LC_ALL=C nmcli -t -f GENERAL.DEVICE,IP4.ADDRESS,IP4.GATEWAY dev show \"$DEV\" || true"])
        }
        if (root.wifiEnabled && root.wifiStatus === "connected") {
            root._refreshLiveLink()
        }
        if (root._inspectedWifiSsid) inspectWifiConnection(root._inspectedWifiSsid)
        else if (root.activeWifi?.ssid) inspectWifiConnection(root.activeWifi.ssid)
        if (root._inspectedBtMac) inspectBluetoothDevice(root._inspectedBtMac)
    }

    Timer {
        id: telemetryTimer
        interval: 2500
        running: GlobalStates.wifiPopupOpen || GlobalStates.bluetoothPopupOpen
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.refreshActiveTelemetry()
            if (GlobalStates.wifiPopupOpen && root.wifiEnabled) {
                root._pollWifiList()
            }
        }
    }

    Timer {
        id: rescanTimer
        interval: GlobalStates.wifiPopupOpen ? 3000 : 8000
        running: true
        repeat: true
        triggeredOnStart: false
        onTriggered: {
            root._refreshWifiStatus()
        }
    }

    Component.onCompleted: {
        root._ensureBluetoothPairable()
        root._refreshWifiStatus()
        root._refreshLiveLink()
    }

    Process {
        id: wifiRadioProc
        stdout: StdioCollector {
            onStreamFinished: {
                const status = text.trim()
                root.wifiEnabled = (status === "enabled")
                if (!root.wifiEnabled) root.wifiStatus = "disabled"
            }
        }
    }

    Process {
        id: netStatusProc
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n")
                let ethActive = false
                let wifiState = "disconnected"
                for (const line of lines) {
                    const parts = line.trim().split(":")
                    if (parts.length >= 2) {
                        if (parts[0] === "ethernet" && parts[1] === "connected") ethActive = true
                        if (parts[0] === "wifi") wifiState = parts[1]
                    }
                }
                root.ethernet = ethActive
                if (!root.wifiEnabled) {
                    root.wifiStatus = "disabled"
                } else if (wifiState === "connected") {
                    root.wifiStatus = "connected"
                } else if (wifiState.startsWith("connect")) {
                    root.wifiStatus = "connecting"
                } else {
                    root.wifiStatus = "disconnected"
                }
            }
        }
    }

    Process {
        id: savedConnProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.savedSsids = text.trim().split("\n").map(s => s.trim()).filter(s => s.length > 0)
            }
        }
    }

    function _parseWifiListText(rawText) {
        const lines = rawText.trim().split("\n")
        const bySsid = new Map()
        const saved = root.savedSsids || []
        for (const line of lines) {
            if (!line.trim()) continue
            const cleanLine = line.replace(/\\:/g, "__COLON__")
            const parts = cleanLine.split(":")
            if (parts.length >= 5) {
                const active = (parts[0].trim() === "yes")
                const ssid = parts[1].trim()
                const bssid = parts[2].replace(/__COLON__/g, ":").trim()
                const strength = parseInt(parts[3].trim()) || 0
                const security = parts[4].replace(/__COLON__/g, ":").trim()
                const channel = parts.length >= 6 ? (parseInt(parts[5].trim()) || 0) : 0
                const frequency = parts.length >= 7 ? (parseInt(parts[6].replace(/[^0-9]/g, "")) || 2400) : 2400
                const nmRateMbps = parts.length >= 8 ? (parseInt(parts[7].replace(/[^0-9]/g, "")) || 0) : 0
                if (!ssid) continue

                const existing = bySsid.get(ssid)
                if (existing) {
                    if (existing.active) continue
                    if (!active && (strength < existing.strength || (strength === existing.strength && frequency <= existing.frequency))) {
                        continue
                    }
                }

                const secUpper = security.toUpperCase()
                const isSecure = security.length > 0 && security !== "--"
                let securityBadge = security
                if (!secUpper || secUpper === "--") securityBadge = "OPEN"
                else if (secUpper.includes("SAE") || secUpper.includes("WPA3")) securityBadge = "WPA3"
                else if (secUpper.includes("WPA2")) securityBadge = "WPA2"
                else if (secUpper.includes("WPA")) securityBadge = "WPA"

                const bandLabel = frequency >= 5900 ? "6 GHz" : (frequency >= 4900 ? "5 GHz" : (frequency > 0 ? "2.4 GHz" : "—"))
                const freqDisplay = frequency > 0
                    ? `${(frequency / 1000).toFixed(3)} GHz${channel > 0 ? " · Ch " + channel : ""}`
                    : (channel > 0 ? `Ch ${channel}` : "—")

                const useLiveLink = active && root._liveLinkSsid === ssid
                const rateMbps = (useLiveLink && root._liveLinkRxMbps > 0) ? Math.round(root._liveLinkRxMbps) : nmRateMbps
                const approxDbm = (useLiveLink && root._liveLinkDbm < 0)
                    ? root._liveLinkDbm
                    : Math.round(-100 + Math.max(0, Math.min(100, strength)) * 0.55)

                bySsid.set(ssid, {
                    active: active,
                    ssid: ssid,
                    bssid: bssid,
                    strength: strength,
                    frequency: frequency,
                    channel: channel,
                    rateMbps: rateMbps,
                    security: security,
                    isSecure: isSecure,
                    isSaved: saved.includes(ssid),
                    bandLabel: bandLabel,
                    freqDisplay: freqDisplay,
                    rateDisplay: rateMbps > 0 ? `${rateMbps} Mbps` : "—",
                    approxDbm: approxDbm,
                    securityBadge: securityBadge,
                    linkStandard: useLiveLink ? root._liveLinkStandard : ""
                })
            }
        }
        root.wifiNetworks = Array.from(bySsid.values())
    }

    Process {
        id: iwLinkProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim()
                if (!raw || raw.startsWith("Not connected")) {
                    root._liveLinkRxMbps = 0
                    root._liveLinkTxMbps = 0
                    root._liveLinkDbm = 0
                    root._liveLinkStandard = ""
                    root._liveLinkSsid = ""
                    return
                }
                let ssid = ""
                let rx = 0
                let tx = 0
                let dbm = 0
                let std = ""
                for (const line of raw.split("\n")) {
                    const t = line.trim()
                    if (t.startsWith("SSID:")) ssid = t.slice(5).trim()
                    else if (t.startsWith("signal:")) {
                        const m = t.match(/(-?\d+)\s*dBm/)
                        if (m) dbm = parseInt(m[1])
                    } else if (t.startsWith("rx bitrate:")) {
                        const m = t.match(/rx bitrate:\s*([\d.]+)/)
                        if (m) rx = parseFloat(m[1])
                        if (t.includes("EHT-")) std = "Wi-Fi 7"
                        else if (t.includes("HE-")) std = "Wi-Fi 6"
                        else if (t.includes("VHT-")) std = "Wi-Fi 5"
                        else if (t.includes("HT-")) std = "Wi-Fi 4"
                    } else if (t.startsWith("tx bitrate:")) {
                        const m = t.match(/tx bitrate:\s*([\d.]+)/)
                        if (m) tx = parseFloat(m[1])
                    }
                }
                root._liveLinkSsid = ssid
                root._liveLinkRxMbps = rx
                root._liveLinkTxMbps = tx
                root._liveLinkDbm = dbm
                root._liveLinkStandard = std
                if (root._rawWifiListText) {
                    root._parseWifiListText(root._rawWifiListText)
                }
            }
        }
    }

    Process {
        id: wifiListProc
        stdout: StdioCollector {
            onStreamFinished: {
                root.wifiScanning = false
                root._rawWifiListText = text
                root._parseWifiListText(text)
            }
        }
    }

    Process {
        id: netIpProc
        stdout: StdioCollector {
            onStreamFinished: {
                let dev = ""
                let ip4 = ""
                let gw = ""
                for (const line of text.trim().split("\n")) {
                    const idx = line.indexOf(":")
                    if (idx < 0) continue
                    const k = line.slice(0, idx).trim()
                    const v = line.slice(idx + 1).trim()
                    if (k === "GENERAL.DEVICE") dev = v
                    else if (k.startsWith("IP4.ADDRESS") && !ip4) ip4 = v.split("/")[0]
                    else if (k === "IP4.GATEWAY" && v !== "--") gw = v
                }
                root.wifiInterface = dev
                root.wifiIpv4 = ip4
                root.wifiGateway = gw
            }
        }
    }

    Process {
        id: wifiAutoconnectProc
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.trim().toLowerCase()
                root.wifiAutoconnect = (v === "yes" || v === "true")
            }
        }
    }

    Process {
        id: wifiAutoconnectSetProc
    }

    Process {
        id: btCmdProc
    }

    Process {
        id: btInfoProc
        stdout: StdioCollector {
            onStreamFinished: {
                const info = {
                    rssi: null,
                    batteryPct: -1,
                    trusted: false,
                    paired: false,
                    connected: false,
                    profile: "",
                    protocol: "",
                    typeHint: ""
                }
                const profiles = []
                let hasBredr = false
                let hasLe = false
                for (const raw of text.split("\n")) {
                    const line = raw.trim()
                    if (line.startsWith("Trusted:")) info.trusted = line.endsWith("yes")
                    else if (line.startsWith("Paired:")) info.paired = line.endsWith("yes")
                    else if (line.startsWith("Connected:")) info.connected = line.endsWith("yes")
                    else if (line.startsWith("RSSI:")) {
                        const m = line.match(/-?\d+/)
                        if (m) info.rssi = parseInt(m[0], 10)
                    } else if (line.startsWith("Battery Percentage:")) {
                        const m = line.match(/\((\d+)\)/)
                        if (m) info.batteryPct = parseInt(m[1], 10)
                    } else if (line.startsWith("Icon:")) {
                        info.typeHint = line.slice(5).trim()
                    } else if (line.startsWith("UUID:")) {
                        const u = line.toLowerCase()
                        if (u.includes("human interface") || u.includes("00001124") || u.includes("00001812")) {
                            if (!profiles.includes("HID")) profiles.push("HID")
                        } else if (u.includes("audio sink") || u.includes("advanced audio") || u.includes("0000110b") || u.includes("0000110d")) {
                            if (!profiles.includes("A2DP")) profiles.push("A2DP")
                        } else if (u.includes("handsfree") || u.includes("headset") || u.includes("0000111e")) {
                            if (!profiles.includes("HFP")) profiles.push("HFP")
                        }
                    } else if (line.startsWith("BREDR.Paired:") && line.endsWith("yes")) {
                        hasBredr = true
                    } else if (line.startsWith("LE.Paired:") && line.endsWith("yes")) {
                        hasLe = true
                    }
                }
                info.profile = profiles.length > 0 ? profiles.join(" / ") : (info.typeHint || "Standard")
                info.protocol = (hasLe && !hasBredr) ? "Bluetooth LE" : (hasBredr && hasLe ? "Dual Mode (LE / BR-EDR)" : (hasBredr ? "Bluetooth BR/EDR" : "Bluetooth"))
                root.bluetoothDeviceMeta = info
            }
        }
    }

    Process {
        id: enableWifiProc
        onExited: root._refreshWifiStatus()
    }
    Process {
        id: disconnectProc
        onExited: {
            root._refreshWifiStatus()
            root.refreshActiveTelemetry()
        }
    }
    Process {
        id: forgetProc
        onExited: {
            root._refreshWifiStatus()
            root.refreshActiveTelemetry()
        }
    }
    Process {
        id: netConnectProc
        stderr: StdioCollector {
            onStreamFinished: {
                const msg = text.trim()
                if (msg) root.wifiActionError = msg.replace(/^Error:\s*/i, "")
            }
        }
        onExited: exitCode => {
            if (exitCode === 0) root.wifiActionError = ""
            root.wifiConnectTarget = null
            root._refreshWifiStatus()
            root.refreshActiveTelemetry()
        }
    }
    Process {
        id: rescanProc
        onExited: {
            root.wifiScanning = false
            root._pollWifiList()
        }
    }

    // ==========================================
    // 4. BRIGHTNESS — Moved to Brightness.qml (per-monitor DDC/CI + backlight)
    // ==========================================
    // Legacy property kept for any remaining direct references
    property real brightness: Brightness.brightness
    function setBrightness(val) { Brightness.getMonitorForFocused()?.setBrightness(val); }

    // ==========================================
    // 5. BATTERY (Power & Status)
    // ==========================================
    property int batteryPercentage: 100
    property string batteryState: "discharging"
    property bool isCharging: false
    property bool isPluggedIn: true
}
