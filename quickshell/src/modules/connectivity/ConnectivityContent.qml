pragma ComponentBehavior: Bound

import "../../components"
import "../../core"
import "../../core/functions"
import "../../services"
import "../clipboard"
import "../fileExplorer" as FE
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Bluetooth

Item {
    id: root

    property string activeTab: "wifi" // "wifi" | "bluetooth"
    property bool standaloneMode: false
    signal dismissStarted()
    signal closed()

    readonly property alias isDismissing: vaporFx.isDismissing

    // Modal & Navigation State
    property string mode: "NORMAL" // NORMAL | SEARCH | PASSWORD | CONFIRM
    property string pendingKey: ""
    property string searchQuery: ""
    property bool showUnnamedBt: false
    property bool showHelp: false
    property bool showPasswordText: false
    property var passwordTargetAp: null
    property string confirmPrompt: ""
    property var confirmTarget: null
    property string statusMessage: ""
    property bool statusIsError: false

    property int wifiCursor: 0
    property int btCursor: 0
    property string selectedWifiKey: ""
    property string selectedBtKey: ""
    property bool keyboardNavigating: false
    property real lastMouseRootX: -1
    property real lastMouseRootY: -1
    property int _waveTick: 0

    ConnectivityTheme {
        id: theme
    }

    // Filtered Wi-Fi rows with section metadata
    readonly property var wifiRows: {
        const raw = Network.friendlyWifiNetworks || [];
        const needle = root.searchQuery.trim().toLowerCase();
        const conn = [];
        const avail = [];
        for (let i = 0; i < raw.length; i++) {
            const ap = raw[i];
            if (!ap || !ap.ssid) continue;
            if (needle && !ap.ssid.toLowerCase().includes(needle)) continue;
            if (ap.active) conn.push(ap);
            else avail.push(ap);
        }
        const rows = [];
        for (let i = 0; i < conn.length; i++) {
            rows.push({ section: i === 0 ? "CONNECTED" : "", item: conn[i], key: conn[i].ssid });
        }
        for (let i = 0; i < avail.length; i++) {
            rows.push({ section: i === 0 ? "AVAILABLE NETWORKS" : "", item: avail[i], key: avail[i].ssid });
        }
        return rows;
    }

    // Filtered Bluetooth rows with section metadata
    readonly property var btRows: {
        const raw = BluetoothStatus.friendlyDeviceList || [];
        const needle = root.searchQuery.trim().toLowerCase();
        const macRe = /^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$/;
        const conn = [];
        const paired = [];
        const unp = [];
        for (let i = 0; i < raw.length; i++) {
            const dev = raw[i];
            if (!dev) continue;
            const name = (dev.name || dev.address || "").trim();
            if (!name) continue;
            if (!root.showUnnamedBt && !dev.connected && !dev.paired && macRe.test(name)) continue;
            if (needle) {
                const hay = `${name} ${dev.address || ""} ${dev.icon || ""}`.toLowerCase();
                if (!hay.includes(needle)) continue;
            }
            if (dev.connected) conn.push(dev);
            else if (dev.paired) paired.push(dev);
            else unp.push(dev);
        }
        const rows = [];
        for (let i = 0; i < conn.length; i++) {
            rows.push({ section: i === 0 ? "CONNECTED" : "", item: conn[i], key: conn[i].address || conn[i].name });
        }
        for (let i = 0; i < paired.length; i++) {
            rows.push({ section: i === 0 ? "PAIRED & AVAILABLE" : "", item: paired[i], key: paired[i].address || paired[i].name });
        }
        for (let i = 0; i < unp.length; i++) {
            rows.push({ section: i === 0 ? "DISCOVERED" : "", item: unp[i], key: unp[i].address || unp[i].name });
        }
        return rows;
    }

    readonly property int wifiCount: (Network.friendlyWifiNetworks || []).length
    readonly property int btConnectedCount: (BluetoothStatus.connectedDevices || []).length
    readonly property int btVisibleCount: btRows.length
    readonly property var currentRows: activeTab === "wifi" ? wifiRows : btRows
    readonly property int currentCursor: activeTab === "wifi" ? wifiCursor : btCursor
    readonly property var selectedEntry: (currentCursor >= 0 && currentCursor < currentRows.length)
        ? currentRows[currentCursor].item
        : null
    readonly property bool hasSelection: Boolean(selectedEntry)

    readonly property bool isRadioOn: activeTab === "wifi" ? Network.wifiEnabled : BluetoothStatus.enabled
    readonly property bool isScanning: activeTab === "wifi"
        ? Network.wifiScanning
        : Boolean(Bluetooth.defaultAdapter?.discovering)

    function btTypeLabel(dev) {
        if (!dev) return "Bluetooth Device";
        const ic = (dev.icon || "").toLowerCase();
        if (ic.includes("mouse")) return "Mouse";
        if (ic.includes("headset") || ic.includes("ear")) return "Earbuds";
        if (ic.includes("headphone")) return "Headphones";
        if (ic.includes("keyboard")) return "Keyboard";
        if (ic.includes("phone")) return "Phone";
        if (ic.includes("audio-card") || ic.includes("speaker")) return "Speaker";
        if (ic.includes("audio")) return "Audio";
        if (ic.includes("gamepad") || ic.includes("joy")) return "Controller";
        return "Device";
    }

    function btFriendlyTypeDesc(dev) {
        if (!dev) return "Bluetooth Peripheral";
        const ic = (dev.icon || "").toLowerCase();
        if (ic.includes("mouse")) return "Wireless Ergonomic Mouse";
        if (ic.includes("headset") || ic.includes("ear")) return "True Wireless Audio Headset";
        if (ic.includes("headphone")) return "Wireless Headphones";
        if (ic.includes("keyboard")) return "Wireless Mechanical Keyboard";
        if (ic.includes("phone")) return "Mobile Smartphone";
        if (ic.includes("audio") || ic.includes("speaker")) return "Wireless Bluetooth Audio";
        return "Bluetooth Peripheral";
    }

    function wifiBarIcon(strength) {
        if (strength > 80) return "signal_wifi_4_bar";
        if (strength > 60) return "network_wifi";
        if (strength > 40) return "network_wifi_3_bar";
        if (strength > 20) return "network_wifi_2_bar";
        if (strength > 5) return "network_wifi_1_bar";
        return "signal_wifi_0_bar";
    }

    function showStatus(msg, isErr) {
        statusMessage = msg || "";
        statusIsError = Boolean(isErr);
        if (msg) statusClearTimer.restart();
    }

    function switchTab(tab) {
        if (activeTab === tab) return;
        mode = "NORMAL";
        pendingKey = "";
        activeTab = tab;
        if (tab === "wifi") {
            GlobalStates.bluetoothPopupOpen = false;
            GlobalStates.wifiPopupOpen = true;
            if (Network.wifiEnabled) Network.rescanWifi();
        } else {
            GlobalStates.wifiPopupOpen = false;
            GlobalStates.bluetoothPopupOpen = true;
        }
        syncSelectedTelemetry();
    }

    function setCursor(idx, fromMouse) {
        const len = currentRows.length;
        if (len === 0) {
            if (activeTab === "wifi") wifiCursor = -1;
            else btCursor = -1;
            return;
        }
        if (!fromMouse) keyboardNavigating = true;
        const clamped = Math.max(0, Math.min(idx, len - 1));
        if (activeTab === "wifi") {
            wifiCursor = clamped;
            selectedWifiKey = currentRows[clamped].key;
        } else {
            btCursor = clamped;
            selectedBtKey = currentRows[clamped].key;
        }
        deviceListView.positionViewAtIndex(clamped, ListView.Contain);
        syncSelectedTelemetry();
    }

    function syncSelectedTelemetry() {
        const entry = root.selectedEntry;
        if (!entry) return;
        if (activeTab === "wifi") {
            Network.inspectWifiConnection(entry.ssid);
        } else if (entry.address) {
            BluetoothStatus.inspectDevice(entry.address);
        }
    }

    function syncListCursors() {
        if (wifiRows.length === 0) {
            wifiCursor = -1;
        } else {
            let idx = root.selectedWifiKey ? wifiRows.findIndex(r => r.key === root.selectedWifiKey) : -1;
            if (idx < 0) idx = Math.max(0, Math.min(wifiCursor, wifiRows.length - 1));
            wifiCursor = idx;
            selectedWifiKey = wifiRows[idx].key;
        }
        if (btRows.length === 0) {
            btCursor = -1;
        } else {
            let idx = root.selectedBtKey ? btRows.findIndex(r => r.key === root.selectedBtKey) : -1;
            if (idx < 0) idx = Math.max(0, Math.min(btCursor, btRows.length - 1));
            btCursor = idx;
            selectedBtKey = btRows[idx].key;
        }
    }

    function toggleSelectedConnection() {
        const entry = root.selectedEntry;
        if (!entry) return;
        if (activeTab === "wifi") {
            Network.clearError();
            if (entry.active) {
                Network.disconnectWifiNetwork();
                showStatus(`Disconnecting from ${entry.ssid}...`, false);
            } else if (!entry.isSaved && entry.isSecure) {
                passwordTargetAp = entry;
                showPasswordText = false;
                passwordInput.text = "";
                mode = "PASSWORD";
                Qt.callLater(() => passwordInput.forceActiveFocus());
            } else {
                Network.connectToWifiNetwork(entry);
                showStatus(`Connecting to ${entry.ssid}...`, false);
            }
        } else {
            const wasConn = Boolean(entry.connected);
            BluetoothStatus.toggleDevice(entry);
            showStatus(wasConn ? `Disconnecting ${entry.name || entry.address}...` : `Connecting ${entry.name || entry.address}...`, false);
        }
    }

    function triggerForgetSelected() {
        const entry = root.selectedEntry;
        if (!entry) return;
        if (activeTab === "wifi") {
            if (!entry.isSaved) {
                showStatus("Network is not saved", true);
                return;
            }
            confirmTarget = entry;
            confirmPrompt = `Forget Wi-Fi network "${entry.ssid}"?`;
            mode = "CONFIRM";
        } else {
            if (!entry.paired && !entry.connected) {
                showStatus("Device is not paired", true);
                return;
            }
            confirmTarget = entry;
            confirmPrompt = `Forget Bluetooth device "${entry.name || entry.address}"?`;
            mode = "CONFIRM";
        }
    }

    function executeForgetConfirmed() {
        const target = confirmTarget;
        confirmTarget = null;
        mode = "NORMAL";
        if (!target) return;
        if (activeTab === "wifi") {
            Network.forgetWifiNetwork(target);
            showStatus(`Forgot ${target.ssid}`, false);
        } else {
            const label = target.name || target.address;
            BluetoothStatus.forgetDevice(target);
            showStatus(`Forgot ${label}`, false);
        }
    }

    function toggleRadioPower() {
        if (activeTab === "wifi") {
            const next = !Network.wifiEnabled;
            Network.enableWifi(next);
            showStatus(next ? "Wi-Fi radio enabled" : "Wi-Fi radio disabled", false);
        } else {
            const next = !BluetoothStatus.enabled;
            BluetoothStatus.setEnabled(next);
            showStatus(next ? "Bluetooth powered ON" : "Bluetooth powered OFF", false);
        }
    }

    function triggerRescan() {
        if (activeTab === "wifi") {
            if (!Network.wifiEnabled) Network.enableWifi(true);
            Network.rescanWifi();
            showStatus("Scanning Wi-Fi spectrum...", false);
        } else {
            const nextDisc = !(Bluetooth.defaultAdapter?.discovering ?? false);
            BluetoothStatus.setDiscovering(nextDisc);
            showStatus(nextDisc ? "Scanning for Bluetooth devices..." : "Bluetooth discovery paused", false);
        }
    }

    function toggleAutoConnect() {
        const entry = root.selectedEntry;
        if (!entry) return;
        if (activeTab === "wifi") {
            if (!entry.isSaved) {
                showStatus("Connect first before toggling auto-connect", true);
                return;
            }
            const next = !Network.wifiAutoconnect;
            Network.setWifiAutoconnect(entry.ssid, next);
            showStatus(`Auto-connect ${next ? "ON" : "OFF"} for ${entry.ssid}`, false);
        } else {
            const curTrusted = Boolean(entry.trusted ?? BluetoothStatus.deviceMeta?.trusted);
            const next = !curTrusted;
            BluetoothStatus.setTrusted(entry, next);
            showStatus(`Auto-reconnect ${next ? "ON" : "OFF"} for ${entry.name || entry.address}`, false);
        }
    }

    function dismiss() {
        BluetoothStatus.setDiscovering(false);
        vaporFx.dismiss();
    }

    function reopen() {
        vaporFx.reopen();
        Qt.callLater(() => root.forceActiveFocus());
    }

    onWifiRowsChanged: {
        syncListCursors();
        if (activeTab === "wifi") syncSelectedTelemetry();
    }
    onBtRowsChanged: {
        syncListCursors();
        if (activeTab === "bluetooth") syncSelectedTelemetry();
    }
    onActiveTabChanged: Qt.callLater(() => { syncListCursors(); syncSelectedTelemetry(); })

    focus: true

    Component.onCompleted: {
        syncListCursors();
        syncSelectedTelemetry();
        if (activeTab === "wifi" && Network.wifiEnabled) {
            Network.rescanWifi();
        }
        Qt.callLater(() => root.forceActiveFocus());
    }

    Component.onDestruction: {
        BluetoothStatus.setDiscovering(false);
    }

    Timer {
        id: statusClearTimer
        interval: 2800
        onTriggered: root.statusMessage = ""
    }

    Timer {
        id: pendingKeyTimer
        interval: 750
        onTriggered: root.pendingKey = ""
    }

    Timer {
        id: wavePulseTimer
        interval: 900
        running: !root.isDismissing
        repeat: true
        onTriggered: root._waveTick = (root._waveTick + 1) % 1000
    }

    Keys.onPressed: event => {
        const key = event.key;
        const text = event.text || "";
        const ctrl = Boolean(event.modifiers & Qt.ControlModifier);

        if (BluetoothStatus.pairingPrompt !== null) {
            const ev = BluetoothStatus.pairingPrompt.event;
            const needsInput = (ev === "pin" || ev === "passkey");
            if (needsInput) {
                return;
            }
            if (key === Qt.Key_Return || key === Qt.Key_Enter || text === "y" || text === "Y") {
                BluetoothStatus.respondPairing(true, "");
            } else if (key === Qt.Key_Escape || text === "n" || text === "N" || text === "q") {
                BluetoothStatus.respondPairing(false);
            }
            event.accepted = true;
            return;
        }

        if (root.mode === "SEARCH" || root.mode === "PASSWORD") {
            return;
        }

        if (root.showHelp) {
            if (key === Qt.Key_Escape || text === "?" || text === "q") {
                root.showHelp = false;
                event.accepted = true;
            }
            return;
        }

        if (root.mode === "CONFIRM") {
            if (key === Qt.Key_Return || key === Qt.Key_Enter || text === "y" || text === "Y") {
                executeForgetConfirmed();
            } else if (key === Qt.Key_Escape || text === "n" || text === "N" || text === "q") {
                confirmTarget = null;
                mode = "NORMAL";
                showStatus("Cancelled", false);
            }
            event.accepted = true;
            return;
        }

        if (key === Qt.Key_Escape || (!ctrl && text === "q")) {
            if (pendingKey !== "") {
                pendingKey = "";
            } else if (searchQuery !== "") {
                searchQuery = "";
                searchInput.text = "";
            } else {
                dismiss();
            }
            event.accepted = true;
            return;
        }

        if (pendingKey === "g") {
            pendingKey = "";
            pendingKeyTimer.stop();
            if (text === "g") {
                setCursor(0);
                event.accepted = true;
                return;
            }
        }

        if (!root.standaloneMode && (key === Qt.Key_Tab || key === Qt.Key_Backtab || (ctrl && (key === Qt.Key_Tab || key === Qt.Key_Backtab)))) {
            switchTab(activeTab === "wifi" ? "bluetooth" : "wifi");
            event.accepted = true;
        } else if (!root.standaloneMode && !ctrl && text === "1") {
            switchTab("wifi");
            event.accepted = true;
        } else if (!root.standaloneMode && !ctrl && text === "2") {
            switchTab("bluetooth");
            event.accepted = true;
        } else if (!root.standaloneMode && !ctrl && (text === "H" || text === "h" || key === Qt.Key_Left)) {
            switchTab("wifi");
            event.accepted = true;
        } else if (!root.standaloneMode && !ctrl && (text === "L" || text === "l" || key === Qt.Key_Right)) {
            switchTab("bluetooth");
            event.accepted = true;
        } else if (ctrl && key === Qt.Key_D) {
            setCursor(currentCursor + 6);
            event.accepted = true;
        } else if (ctrl && key === Qt.Key_U) {
            setCursor(currentCursor - 6);
            event.accepted = true;
        } else if (key === Qt.Key_Down || (!ctrl && text === "j")) {
            setCursor(currentCursor + 1);
            event.accepted = true;
        } else if (key === Qt.Key_Up || (!ctrl && text === "k")) {
            setCursor(currentCursor - 1);
            event.accepted = true;
        } else if (!ctrl && text === "g") {
            pendingKey = "g";
            pendingKeyTimer.restart();
            event.accepted = true;
        } else if (!ctrl && text === "G") {
            setCursor(currentRows.length - 1);
            event.accepted = true;
        } else if (text === "/") {
            mode = "SEARCH";
            Qt.callLater(() => searchInput.forceActiveFocus());
            event.accepted = true;
        } else if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            toggleSelectedConnection();
            event.accepted = true;
        } else if (!ctrl && text === "r") {
            triggerRescan();
            event.accepted = true;
        } else if (!ctrl && text === "f") {
            triggerForgetSelected();
            event.accepted = true;
        } else if (!ctrl && text === "p") {
            toggleRadioPower();
            event.accepted = true;
        } else if (!ctrl && text === "a") {
            toggleAutoConnect();
            event.accepted = true;
        } else if (!ctrl && text === "." && activeTab === "bluetooth") {
            showUnnamedBt = !showUnnamedBt;
            showStatus(showUnnamedBt ? "Showing unnamed MACs" : "Hiding unnamed MACs", false);
            event.accepted = true;
        } else if (text === "?") {
            showHelp = !showHelp;
            event.accepted = true;
        }
    }

    VaporTransitionContainer {
        id: vaporFx
        anchors.fill: parent
        openDuration: Math.round((Config.options?.appearance?.animations?.panelOpenDuration ?? 680) * (Config.options?.appearance?.animations?.speedScale ?? 1.0))
        closeDuration: Math.round((Config.options?.appearance?.animations?.panelCloseDuration ?? 560) * (Config.options?.appearance?.animations?.speedScale ?? 1.0))
        enableRipples: (Config.options?.appearance?.animations?.enabled ?? true) && (Config.options?.appearance?.animations?.panelRipplesEnabled ?? true)
        glowCoreColor: theme.accentPrimary
        glowEdgeColor: theme.accentTertiary
        onDismissStarted: root.dismissStarted()
        onClosed: root.closed()

        // Detached 4-pane Clipboard-style chamfered HUD stage (transparent 12px gaps)
        Item {
            id: hudStage
            anchors {
                fill: parent
                margins: 26
            }
            scale: 0.96 + 0.04 * vaporFx.settleProgress

            ColumnLayout {
                id: mainLayout
                anchors.fill: parent
                spacing: 12

                // 1. TOP CHAMFERED RIBBON (Arch emblem + single mode ICON + search + radio + scan + help + close)
                ChamferedFrame {
                    id: headerRibbon
                    Layout.fillWidth: true
                    Layout.preferredHeight: 54
                    fillColor: theme.paneBg
                    borderColor: theme.borderStrong
                    innerGlowColor: theme.innerGlow
                    borderWidth: 1.4
                    chamfer: 9

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: 16
                            rightMargin: 12
                        }
                        spacing: 10

                        // Hollowed Arch Crest Emblem (matching Clipboard)
                        Item {
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: 26
                            implicitHeight: 26

                            Shape {
                                width: 214
                                height: 214
                                transformOrigin: Item.TopLeft
                                scale: 26 / 214
                                preferredRendererType: Shape.CurveRenderer

                                ShapePath {
                                    fillColor: "transparent"
                                    strokeColor: ColorUtils.applyAlpha(theme.accentPrimary, 0.30)
                                    strokeWidth: 20
                                    capStyle: ShapePath.RoundCap
                                    joinStyle: ShapePath.RoundJoin
                                    PathSvg {
                                        path: "M 106.917,11.651 C 98.46,32.385 93.359,45.948 83.943,66.066 C 89.716,72.186 96.802,79.312 108.31,87.361 C 95.938,82.27 87.499,77.158 81.192,71.854 C 69.141,97 50.262,132.818 11.949,201.659 C 42.062,184.274 65.404,173.556 87.159,169.467 C 86.225,165.449 85.694,161.103 85.73,156.568 L 85.765,155.604 C 86.243,136.311 96.279,121.475 108.168,122.483 C 120.056,123.49 129.297,139.956 128.819,159.248 C 128.729,162.878 128.32,166.371 127.604,169.61 C 149.123,173.819 172.216,184.509 201.921,201.659 C 196.064,190.875 190.836,181.154 185.843,171.896 C 177.979,165.801 169.776,157.868 153.043,149.28 C 164.544,152.268 172.779,155.716 179.197,159.57 C 128.435,65.06 124.325,52.501 106.917,11.651 Z"
                                    }
                                }

                                ShapePath {
                                    fillColor: ColorUtils.applyAlpha(theme.accentPrimary, 0.12)
                                    strokeColor: theme.accentBright
                                    strokeWidth: 10
                                    capStyle: ShapePath.RoundCap
                                    joinStyle: ShapePath.RoundJoin
                                    PathSvg {
                                        path: "M 106.917,11.651 C 98.46,32.385 93.359,45.948 83.943,66.066 C 89.716,72.186 96.802,79.312 108.31,87.361 C 95.938,82.27 87.499,77.158 81.192,71.854 C 69.141,97 50.262,132.818 11.949,201.659 C 42.062,184.274 65.404,173.556 87.159,169.467 C 86.225,165.449 85.694,161.103 85.73,156.568 L 85.765,155.604 C 86.243,136.311 96.279,121.475 108.168,122.483 C 120.056,123.49 129.297,139.956 128.819,159.248 C 128.729,162.878 128.32,166.371 127.604,169.61 C 149.123,173.819 172.216,184.509 201.921,201.659 C 196.064,190.875 190.836,181.154 185.843,171.896 C 177.979,165.801 169.776,157.868 153.043,149.28 C 164.544,152.268 172.779,155.716 179.197,159.57 C 128.435,65.06 124.325,52.501 106.917,11.651 Z"
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 22
                            color: theme.dividerColor
                            Layout.alignment: Qt.AlignVCenter
                        }

                        // Single Active-Mode ICON Badge (no text label, no other mode shown)
                        Rectangle {
                            Layout.preferredHeight: 34
                            Layout.preferredWidth: activeIconRow.implicitWidth + 16
                            Layout.alignment: Qt.AlignVCenter
                            radius: 7
                            color: ColorUtils.applyAlpha(theme.accentPrimary, 0.18)
                            border.width: 1
                            border.color: theme.borderStrong

                            Row {
                                id: activeIconRow
                                anchors.centerIn: parent
                                spacing: 6

                                MaterialSymbol {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.activeTab === "wifi"
                                        ? (root.isRadioOn ? "wifi" : "wifi_off")
                                        : (root.isRadioOn ? "bluetooth" : "bluetooth_disabled")
                                    iconSize: 19
                                    color: theme.accentBright
                                }

                                Rectangle {
                                    readonly property int badgeCount: root.activeTab === "wifi"
                                        ? root.wifiCount
                                        : (root.btConnectedCount > 0 ? root.btConnectedCount : root.btVisibleCount)
                                    visible: badgeCount > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    height: 18
                                    width: Math.max(18, modeCountTxt.implicitWidth + 8)
                                    radius: 4
                                    color: theme.inputBg
                                    border.width: 1
                                    border.color: theme.borderSoft

                                    StyledText {
                                        id: modeCountTxt
                                        anchors.centerIn: parent
                                        text: String(parent.badgeCount)
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                        color: theme.textPrimary
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 22
                            color: theme.dividerColor
                            Layout.alignment: Qt.AlignVCenter
                        }

                        // Inline Search Prompt (matching Clipboard's `search >` ribbon)
                        MaterialSymbol {
                            text: "search"
                            iconSize: 18
                            color: root.mode === "SEARCH" ? theme.accentBright : theme.textSecondary
                            Layout.alignment: Qt.AlignVCenter
                        }

                        Text {
                            text: ">"
                            font.family: theme.monoFont
                            font.pixelSize: 16
                            font.weight: Font.Bold
                            color: theme.accentBright
                            Layout.alignment: Qt.AlignVCenter
                        }

                        TextInput {
                            id: searchInput
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: theme.uiFont
                            font.pixelSize: 15
                            color: theme.textPrimary
                            selectionColor: theme.accentPrimary
                            selectedTextColor: theme.accentForeground
                            clip: true

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: searchInput.text.length === 0
                                text: root.activeTab === "wifi" ? "Filter Wi-Fi networks..." : "Filter Bluetooth devices..."
                                font.family: theme.uiFont
                                font.pixelSize: 15
                                color: theme.textMuted
                            }

                            onActiveFocusChanged: {
                                if (activeFocus) root.mode = "SEARCH";
                                else if (root.mode === "SEARCH") root.mode = "NORMAL";
                            }

                            onTextChanged: root.searchQuery = text

                            Keys.onPressed: event => {
                                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    root.mode = "NORMAL";
                                    root.forceActiveFocus();
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Escape) {
                                    searchInput.text = "";
                                    root.searchQuery = "";
                                    root.mode = "NORMAL";
                                    root.forceActiveFocus();
                                    event.accepted = true;
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            Layout.alignment: Qt.AlignVCenter
                            radius: 5
                            color: theme.keycapBg
                            border.width: 1
                            border.color: theme.keycapBorder

                            StyledText {
                                anchors.centerIn: parent
                                text: searchInput.text.length > 0 ? "×" : "/"
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: 12
                                font.weight: Font.Bold
                                color: theme.textSecondary
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (searchInput.text.length > 0) {
                                        searchInput.text = "";
                                        root.searchQuery = "";
                                        root.forceActiveFocus();
                                    } else {
                                        searchInput.forceActiveFocus();
                                    }
                                }
                            }
                        }

                        // Radio Power Switch Pill (p)
                        Rectangle {
                            Layout.preferredHeight: 34
                            Layout.preferredWidth: radioPillRow.implicitWidth + 16
                            Layout.alignment: Qt.AlignVCenter
                            radius: 7
                            color: root.isRadioOn ? theme.cardFocusBg : theme.chipBg
                            border.width: 1
                            border.color: radioPillMouse.containsMouse ? theme.borderBright : (root.isRadioOn ? theme.borderStrong : theme.borderSoft)

                            Row {
                                id: radioPillRow
                                anchors.centerIn: parent
                                spacing: 7

                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.isRadioOn ? "ON" : "OFF"
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                    color: root.isRadioOn ? theme.accentBright : theme.textMuted
                                }

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 30
                                    height: 16
                                    radius: 8
                                    color: root.isRadioOn ? theme.accentPrimary : theme.inputBg
                                    border.width: 1
                                    border.color: root.isRadioOn ? theme.borderBright : theme.borderSoft

                                    Rectangle {
                                        width: 10
                                        height: 10
                                        radius: 5
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: root.isRadioOn ? parent.width - width - 3 : 3
                                        color: root.isRadioOn ? theme.accentForeground : theme.textMuted
                                        Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                    }
                                }
                            }

                            FE.CyberToolTip {
                                theme: theme
                                shown: radioPillMouse.containsMouse
                                text: "Toggle Radio Power (p)"
                            }
                            MouseArea {
                                id: radioPillMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.toggleRadioPower();
                                    root.forceActiveFocus();
                                }
                            }
                        }

                        // Rescan Button (r)
                        Rectangle {
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            Layout.alignment: Qt.AlignVCenter
                            radius: 7
                            color: scanMouse.containsMouse || root.isScanning ? ColorUtils.applyAlpha(theme.accentPrimary, 0.18) : theme.chipBg
                            border.width: 1
                            border.color: root.isScanning || scanMouse.containsMouse ? theme.borderBright : theme.borderSoft

                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "sync"
                                iconSize: 19
                                color: root.isScanning ? theme.accentBright : theme.textPrimary

                                RotationAnimation on rotation {
                                    loops: Animation.Infinite
                                    running: root.isScanning
                                    from: 0
                                    to: 360
                                    duration: 950
                                }
                            }

                            FE.CyberToolTip {
                                theme: theme
                                shown: scanMouse.containsMouse
                                text: "Rescan (r)"
                            }
                            MouseArea {
                                id: scanMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.triggerRescan();
                                    root.forceActiveFocus();
                                }
                            }
                        }

                        // Help Button (?)
                        Rectangle {
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            Layout.alignment: Qt.AlignVCenter
                            radius: 7
                            color: root.showHelp ? theme.accentPrimary : (helpBtnMouse.containsMouse ? ColorUtils.applyAlpha(theme.accentPrimary, 0.18) : theme.chipBg)
                            border.width: 1
                            border.color: root.showHelp || helpBtnMouse.containsMouse ? theme.borderBright : theme.borderSoft

                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "help_outline"
                                iconSize: 18
                                color: root.showHelp ? theme.accentForeground : theme.textPrimary
                            }
                            FE.CyberToolTip {
                                theme: theme
                                shown: helpBtnMouse.containsMouse
                                text: "Keybindings (?)"
                            }
                            MouseArea {
                                id: helpBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.showHelp = !root.showHelp;
                                    root.forceActiveFocus();
                                }
                            }
                        }

                        // Close Button (Esc)
                        Rectangle {
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            Layout.alignment: Qt.AlignVCenter
                            radius: 7
                            color: closeBtnMouse.containsMouse ? theme.dangerBg : theme.chipBg
                            border.width: 1
                            border.color: closeBtnMouse.containsMouse ? theme.dangerColor : theme.borderSoft

                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "close"
                                iconSize: 18
                                color: closeBtnMouse.containsMouse ? theme.dangerColor : theme.textPrimary
                            }
                            MouseArea {
                                id: closeBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.dismiss()
                            }
                        }
                    }
                }

                // 2. TOP MODAL STRIP (Password Input / Confirm Forget / Status / Errors)
                Rectangle {
                    id: topModalStrip
                    readonly property bool hasError: Network.wifiActionError !== "" || BluetoothStatus.pairingError !== "" || root.statusIsError
                    visible: root.mode === "PASSWORD" || root.mode === "CONFIRM" || root.statusMessage !== "" || Network.wifiActionError !== "" || BluetoothStatus.pairingError !== ""
                    Layout.fillWidth: true
                    Layout.preferredHeight: 42
                    radius: 9
                    color: root.mode === "CONFIRM" || topModalStrip.hasError ? theme.dangerBg : theme.cardBg
                    border.width: 1
                    border.color: root.mode === "CONFIRM" || topModalStrip.hasError ? theme.dangerColor : theme.accentPrimary

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: 12
                            rightMargin: 10
                        }
                        spacing: 10

                        MaterialSymbol {
                            text: root.mode === "PASSWORD" ? "key" : (root.mode === "CONFIRM" ? "warning" : (topModalStrip.hasError ? "error" : "wifi_tethering"))
                            iconSize: 18
                            color: root.mode === "CONFIRM" || topModalStrip.hasError ? theme.dangerColor : theme.accentPrimary
                        }

                        // PASSWORD INPUT MODE
                        StyledText {
                            visible: root.mode === "PASSWORD"
                            text: `PASSWORD (${root.passwordTargetAp?.ssid ?? ""}):`
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            color: theme.accentPrimary
                        }

                        Rectangle {
                            visible: root.mode === "PASSWORD"
                            Layout.fillWidth: true
                            Layout.preferredHeight: 30
                            radius: 7
                            color: theme.inputBg
                            border.width: 1
                            border.color: passwordInput.activeFocus ? theme.accentPrimary : theme.dividerColor

                            RowLayout {
                                anchors {
                                    fill: parent
                                    leftMargin: 10
                                    rightMargin: 8
                                }
                                spacing: 6

                                TextInput {
                                    id: passwordInput
                                    Layout.fillWidth: true
                                    verticalAlignment: TextInput.AlignVCenter
                                    echoMode: root.showPasswordText ? TextInput.Normal : TextInput.Password
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 13
                                    color: theme.textPrimary
                                    selectionColor: theme.activeRowStart
                                    clip: true

                                    Keys.onPressed: event => {
                                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                            const ap = root.passwordTargetAp;
                                            const pw = passwordInput.text;
                                            passwordInput.text = "";
                                            root.passwordTargetAp = null;
                                            root.mode = "NORMAL";
                                            root.forceActiveFocus();
                                            if (ap && pw.length > 0) {
                                                Network.changePassword(ap, pw);
                                                root.showStatus(`Connecting to ${ap.ssid}...`, false);
                                            }
                                            event.accepted = true;
                                        } else if (event.key === Qt.Key_Escape) {
                                            passwordInput.text = "";
                                            root.passwordTargetAp = null;
                                            root.mode = "NORMAL";
                                            root.forceActiveFocus();
                                            event.accepted = true;
                                        }
                                    }
                                }

                                MaterialSymbol {
                                    text: root.showPasswordText ? "visibility_off" : "visibility"
                                    iconSize: 17
                                    color: eyeMouse.containsMouse ? theme.accentPrimary : theme.textMuted
                                    MouseArea {
                                        id: eyeMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.showPasswordText = !root.showPasswordText
                                    }
                                }
                            }
                        }

                        Rectangle {
                            visible: root.mode === "PASSWORD"
                            Layout.preferredHeight: 30
                            Layout.preferredWidth: connectBtnLbl.implicitWidth + 20
                            radius: 7
                            color: theme.accentPrimary

                            StyledText {
                                id: connectBtnLbl
                                anchors.centerIn: parent
                                text: "CONNECT"
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: 12
                                font.weight: Font.Bold
                                color: theme.accentForeground
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const ap = root.passwordTargetAp;
                                    const pw = passwordInput.text;
                                    passwordInput.text = "";
                                    root.passwordTargetAp = null;
                                    root.mode = "NORMAL";
                                    root.forceActiveFocus();
                                    if (ap && pw.length > 0) {
                                        Network.changePassword(ap, pw);
                                        root.showStatus(`Connecting to ${ap.ssid}...`, false);
                                    }
                                }
                            }
                        }

                        // CONFIRM FORGET MODE
                        StyledText {
                            visible: root.mode === "CONFIRM"
                            Layout.fillWidth: true
                            text: `${root.confirmPrompt}   [y] Forget   [Esc] Cancel`
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: theme.textPrimary
                        }

                        // STATUS / ERROR BANNER
                        StyledText {
                            visible: root.mode !== "PASSWORD" && root.mode !== "CONFIRM"
                            Layout.fillWidth: true
                            text: Network.wifiActionError || BluetoothStatus.pairingError || root.statusMessage
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: 13
                            color: Network.wifiActionError || BluetoothStatus.pairingError || root.statusIsError ? theme.dangerColor : theme.accentPrimary
                            elide: Text.ElideRight
                        }
                    }
                }

                // 3. TWO-COLUMN CHAMFERED PANES (58% List / 42% Live Telemetry Inspector)
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 12

                    // LEFT CHAMFERED PANE: CATEGORIZED WI-FI / BLUETOOTH LIST
                    ChamferedFrame {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 58
                        Layout.fillHeight: true
                        fillColor: theme.paneBg
                        borderColor: theme.borderStrong
                        innerGlowColor: theme.innerGlow
                        borderWidth: 1.3
                        chamfer: 12

                        Item {
                            anchors {
                                fill: parent
                                margins: 14
                            }

                        ListView {
                            id: deviceListView
                            anchors.fill: parent
                            clip: true
                            spacing: 6
                            boundsBehavior: Flickable.StopAtBounds
                            model: root.currentRows

                            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                            delegate: ColumnLayout {
                                id: listRowWrap
                                required property var modelData
                                required property int index

                                readonly property bool isCursor: index === root.currentCursor
                                width: ListView.view.width - (deviceListView.contentHeight > deviceListView.height ? 12 : 0)
                                spacing: 5

                                StyledText {
                                    visible: listRowWrap.modelData.section !== ""
                                    Layout.topMargin: listRowWrap.index === 0 ? 2 : 8
                                    Layout.leftMargin: 2
                                    text: listRowWrap.modelData.section
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                    color: theme.textMuted
                                }

                                Rectangle {
                                    id: itemCard
                                    readonly property bool showHover: cardMouse.containsMouse && !root.keyboardNavigating
                                    readonly property bool isActiveEntry: root.activeTab === "wifi"
                                        ? Boolean(listRowWrap.modelData.item?.active)
                                        : Boolean(listRowWrap.modelData.item?.connected)

                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 54
                                    radius: 10
                                    border.width: listRowWrap.isCursor ? 1.5 : 1
                                    border.color: listRowWrap.isCursor
                                        ? theme.activeRowBorder
                                        : (showHover ? theme.accentSecondary : theme.dividerColor)

                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop {
                                            position: 0.0
                                            color: listRowWrap.isCursor
                                                ? theme.activeRowStart
                                                : (itemCard.showHover ? theme.hoverRowBg : theme.cardBg)
                                        }
                                        GradientStop {
                                            position: 1.0
                                            color: listRowWrap.isCursor
                                                ? theme.activeRowEnd
                                                : (itemCard.showHover ? theme.hoverRowBg : theme.centerBg)
                                        }
                                    }

                                    RowLayout {
                                        anchors {
                                            fill: parent
                                            leftMargin: 14
                                            rightMargin: 12
                                        }
                                        spacing: 10

                                        // Name
                                        StyledText {
                                            Layout.fillWidth: true
                                            text: root.activeTab === "wifi"
                                                ? (listRowWrap.modelData.item?.ssid ?? "")
                                                : ((listRowWrap.modelData.item?.name || listRowWrap.modelData.item?.address) ?? "")
                                            font.pixelSize: 15
                                            font.weight: listRowWrap.isCursor || itemCard.isActiveEntry ? Font.DemiBold : Font.Normal
                                            color: theme.textPrimary
                                            elide: Text.ElideRight
                                        }

                                        // WI-FI Trailing Badges (Signal + Lock + Band)
                                        RowLayout {
                                            visible: root.activeTab === "wifi"
                                            spacing: 8

                                            MaterialSymbol {
                                                text: root.wifiBarIcon(listRowWrap.modelData.item?.strength ?? 0)
                                                iconSize: 20
                                                color: itemCard.isActiveEntry ? theme.accentPrimary : theme.textSecondary
                                            }

                                            MaterialSymbol {
                                                text: listRowWrap.modelData.item?.isSecure ? "lock" : "lock_open"
                                                iconSize: 17
                                                color: listRowWrap.modelData.item?.isSecure ? theme.textSecondary : theme.successColor
                                            }

                                            Rectangle {
                                                visible: itemCard.isActiveEntry || Boolean(listRowWrap.modelData.item?.isSaved)
                                                height: 24
                                                width: bandBadgeLbl.implicitWidth + 14
                                                radius: 6
                                                color: itemCard.isActiveEntry ? theme.inputBg : theme.centerBg
                                                border.width: 1
                                                border.color: itemCard.isActiveEntry ? theme.accentPrimary : theme.dividerColor

                                                StyledText {
                                                    id: bandBadgeLbl
                                                    anchors.centerIn: parent
                                                    text: itemCard.isActiveEntry
                                                        ? (listRowWrap.modelData.item?.bandLabel ?? "Wi-Fi")
                                                        : "Saved"
                                                    font.family: Appearance.font.family.monospace
                                                    font.pixelSize: 12
                                                    font.weight: Font.DemiBold
                                                    color: itemCard.isActiveEntry ? theme.accentPrimary : theme.textSecondary
                                                }
                                            }
                                        }

                                        // BLUETOOTH Trailing Badges (Icon + Type + Battery/Paired)
                                        RowLayout {
                                            visible: root.activeTab === "bluetooth"
                                            spacing: 8

                                            MaterialSymbol {
                                                text: Icons.getBluetoothDeviceMaterialSymbol(listRowWrap.modelData.item?.icon || "")
                                                iconSize: 19
                                                color: itemCard.isActiveEntry ? theme.accentPrimary : theme.textSecondary
                                            }

                                            StyledText {
                                                text: root.btTypeLabel(listRowWrap.modelData.item)
                                                font.pixelSize: 13
                                                color: theme.textSecondary
                                            }

                                            Rectangle {
                                                readonly property bool hasBat: Boolean(listRowWrap.modelData.item?.batteryAvailable)
                                                readonly property bool isPaired: Boolean(listRowWrap.modelData.item?.paired)
                                                visible: hasBat || isPaired || itemCard.isActiveEntry
                                                height: 24
                                                width: btPillRow.implicitWidth + 12
                                                radius: 6
                                                color: theme.inputBg
                                                border.width: 1
                                                border.color: itemCard.isActiveEntry ? theme.accentPrimary : theme.dividerColor

                                                Row {
                                                    id: btPillRow
                                                    anchors.centerIn: parent
                                                    spacing: 4

                                                    MaterialSymbol {
                                                        visible: parent.parent.hasBat
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: "battery_full"
                                                        iconSize: 14
                                                        color: theme.accentPrimary
                                                    }

                                                    StyledText {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: {
                                                            const dev = listRowWrap.modelData.item;
                                                            if (dev?.batteryAvailable) return `${Math.round(dev.battery * 100)}%`;
                                                            if (dev?.connected) return "Connected";
                                                            return "Paired";
                                                        }
                                                        font.family: Appearance.font.family.monospace
                                                        font.pixelSize: 12
                                                        font.weight: Font.DemiBold
                                                        color: itemCard.isActiveEntry ? theme.textPrimary : theme.textSecondary
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: cardMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: root.keyboardNavigating ? Qt.ArrowCursor : Qt.PointingHandCursor
                                        onPositionChanged: mouse => {
                                            const pt = cardMouse.mapToItem(root, mouse.x, mouse.y);
                                            if (Math.abs(pt.x - root.lastMouseRootX) > 1.5 || Math.abs(pt.y - root.lastMouseRootY) > 1.5) {
                                                root.lastMouseRootX = pt.x;
                                                root.lastMouseRootY = pt.y;
                                                root.keyboardNavigating = false;
                                            }
                                        }
                                        onClicked: {
                                            root.setCursor(listRowWrap.index, true);
                                            root.forceActiveFocus();
                                        }
                                        onDoubleClicked: {
                                            root.setCursor(listRowWrap.index, true);
                                            root.toggleSelectedConnection();
                                            root.forceActiveFocus();
                                        }
                                    }
                                }
                            }
                        }

                        // Empty List Fallback
                        ColumnLayout {
                            visible: root.currentRows.length === 0
                            anchors.centerIn: parent
                            spacing: 8

                            MaterialSymbol {
                                Layout.alignment: Qt.AlignHCenter
                                text: root.activeTab === "wifi"
                                    ? (Network.wifiEnabled ? "wifi_find" : "wifi_off")
                                    : (BluetoothStatus.enabled ? "bluetooth_searching" : "bluetooth_disabled")
                                iconSize: 44
                                color: theme.textMuted
                            }
                            StyledText {
                                Layout.alignment: Qt.AlignHCenter
                                text: {
                                    if (root.searchQuery.trim() !== "") return `No matches for "${root.searchQuery}"`;
                                    if (!root.isRadioOn) return root.activeTab === "wifi" ? "Wi-Fi radio is OFF (press p)" : "Bluetooth is OFF (press p)";
                                    return root.activeTab === "wifi" ? "No Wi-Fi networks found (press r)" : "No Bluetooth devices found (press r)";
                                }
                                font.pixelSize: 14
                                color: theme.textSecondary
                            }
                        }
                        }
                    }

                    // RIGHT CHAMFERED PANE: LIVE TELEMETRY & ACTION INSPECTOR
                    ChamferedFrame {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 42
                        Layout.fillHeight: true
                        fillColor: theme.paneBg
                        borderColor: theme.borderStrong
                        innerGlowColor: theme.innerGlow
                        borderWidth: 1.3
                        chamfer: 12

                        Item {
                            anchors {
                                fill: parent
                                margins: 16
                            }

                        ColumnLayout {
                            visible: root.hasSelection
                            anchors.fill: parent
                            spacing: 14

                            // Inspector Header (Name + Status Capsule)
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                StyledText {
                                    Layout.fillWidth: true
                                    text: root.activeTab === "wifi"
                                        ? (root.selectedEntry?.ssid ?? "")
                                        : ((root.selectedEntry?.name || root.selectedEntry?.address) ?? "")
                                    font.pixelSize: 22
                                    font.weight: Font.Bold
                                    color: theme.textPrimary
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    Layout.preferredHeight: 26
                                    Layout.preferredWidth: statusCapLbl.implicitWidth + 18
                                    radius: 6
                                    color: theme.inputBg
                                    border.width: 1
                                    border.color: {
                                        const act = root.activeTab === "wifi" ? root.selectedEntry?.active : root.selectedEntry?.connected;
                                        return act ? theme.accentPrimary : theme.dividerColor;
                                    }

                                    StyledText {
                                        id: statusCapLbl
                                        anchors.centerIn: parent
                                        text: {
                                            const e = root.selectedEntry;
                                            if (!e) return "";
                                            if (root.activeTab === "wifi") {
                                                const st = e.active ? "CONNECTED" : (e.isSaved ? "SAVED" : "AVAILABLE");
                                                return `${st} · ${e.securityBadge || "OPEN"}`;
                                            }
                                            const st = e.connected ? "CONNECTED" : (e.paired ? "PAIRED" : "DISCOVERED");
                                            const prof = (BluetoothStatus.deviceMeta?.profile || root.btTypeLabel(e)).toUpperCase();
                                            return `${st} · ${prof}`;
                                        }
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: 12
                                        font.weight: Font.Bold
                                        color: (root.activeTab === "wifi" ? root.selectedEntry?.active : root.selectedEntry?.connected)
                                            ? theme.accentPrimary
                                            : theme.textSecondary
                                    }
                                }
                            }

                            // Hero Signal / Battery + 18-Bar Visualizer Card
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 112
                                radius: 10
                                color: theme.centerBg
                                border.width: 1
                                border.color: theme.dividerColor

                                RowLayout {
                                    anchors {
                                        fill: parent
                                        leftMargin: 18
                                        rightMargin: 18
                                    }
                                    spacing: 16

                                    // Left Primary Metric + dBm / RSSI
                                    ColumnLayout {
                                        spacing: 2

                                        StyledText {
                                            text: {
                                                const e = root.selectedEntry;
                                                if (!e) return "—";
                                                if (root.activeTab === "wifi") return `${e.strength ?? 0}%`;
                                                if (e.batteryAvailable) return `${Math.round(e.battery * 100)}%`;
                                                const bp = BluetoothStatus.deviceMeta?.batteryPct ?? -1;
                                                if (bp >= 0) return `${bp}%`;
                                                return e.connected ? "LINKED" : (e.paired ? "PAIRED" : "IDLE");
                                            }
                                            font.family: Appearance.font.family.numbers
                                            font.pixelSize: 34
                                            font.weight: Font.Bold
                                            color: theme.textPrimary
                                        }

                                        StyledText {
                                            text: {
                                                const e = root.selectedEntry;
                                                if (!e) return "";
                                                if (root.activeTab === "wifi") {
                                                    return `${e.approxDbm} dBm`;
                                                }
                                                const rssi = BluetoothStatus.deviceMeta?.rssi;
                                                if (rssi !== null && rssi !== undefined) {
                                                    const q = rssi >= -62 ? "STRONG" : (rssi >= -78 ? "GOOD" : "FAIR");
                                                    return `RSSI: ${rssi} dBm · ${q}`;
                                                }
                                                return e.connected ? "Active BlueZ link" : (e.paired ? "Standby · Ready" : "Not paired");
                                            }
                                            font.family: Appearance.font.family.monospace
                                            font.pixelSize: 13
                                            color: theme.textMuted
                                        }
                                    }

                                    Item { Layout.fillWidth: true }

                                    // Right 18-Bar Animated Telemetry Visualizer
                                    Row {
                                        id: vizRow
                                        Layout.alignment: Qt.AlignBottom
                                        Layout.bottomMargin: 16
                                        spacing: 4

                                        readonly property real metricRatio: {
                                            const e = root.selectedEntry;
                                            if (!e) return 0.15;
                                            if (root.activeTab === "wifi") return Math.max(0.10, Math.min(1.0, (e.strength ?? 0) / 100.0));
                                            const rssi = BluetoothStatus.deviceMeta?.rssi;
                                            if (rssi !== null && rssi !== undefined) {
                                                return Math.max(0.15, Math.min(1.0, (rssi + 100) / 60.0));
                                            }
                                            if (e.batteryAvailable) return Math.max(0.15, Math.min(1.0, e.battery));
                                            return e.connected ? 0.78 : 0.25;
                                        }

                                        Repeater {
                                            model: 18

                                            delegate: Rectangle {
                                                id: eqBar
                                                required property int index
                                                readonly property bool isLit: {
                                                    const litCount = Math.round(vizRow.metricRatio * 18);
                                                    return eqBar.index < litCount;
                                                }
                                                readonly property real baseRamp: 0.22 + (eqBar.index / 17.0) * 0.72
                                                readonly property real waveMod: {
                                                    const e = root.selectedEntry;
                                                    const active = root.activeTab === "wifi" ? e?.active : e?.connected;
                                                    if (!active) return 0.0;
                                                    return Math.sin((eqBar.index * 0.75) + (root._waveTick * 0.9)) * 0.10;
                                                }
                                                anchors.bottom: parent.bottom
                                                width: 6
                                                height: Math.max(10, Math.round(62 * Math.max(0.16, Math.min(1.0, baseRamp + waveMod))))
                                                radius: 2
                                                color: eqBar.isLit ? theme.accentPrimary : theme.inputBg
                                                opacity: eqBar.isLit ? (0.55 + 0.45 * (eqBar.index / 17.0)) : 0.55

                                                Behavior on height {
                                                    NumberAnimation { duration: 380; easing.type: Easing.OutCubic }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // 2-Column Metadata Grid
                            GridLayout {
                                Layout.fillWidth: true
                                Layout.leftMargin: 4
                                Layout.rightMargin: 4
                                columns: 2
                                rowSpacing: 11
                                columnSpacing: 20

                                // Row 1
                                StyledText {
                                    text: root.activeTab === "wifi" ? "BAND" : "TYPE"
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 13
                                    color: theme.textMuted
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignRight
                                    text: root.activeTab === "wifi"
                                        ? (root.selectedEntry?.freqDisplay ?? "—")
                                        : root.btFriendlyTypeDesc(root.selectedEntry)
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 14
                                    color: theme.textPrimary
                                    elide: Text.ElideRight
                                }

                                // Row 2
                                StyledText {
                                    text: root.activeTab === "wifi" ? "SPEED" : "ADDRESS"
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 13
                                    color: theme.textMuted
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignRight
                                    text: root.activeTab === "wifi"
                                        ? (root.selectedEntry?.rateDisplay ?? "—")
                                        : (root.selectedEntry?.address || "—")
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 14
                                    color: theme.textPrimary
                                    elide: Text.ElideRight
                                }

                                // Row 3
                                StyledText {
                                    text: root.activeTab === "wifi" ? "IPv4" : "BATTERY"
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 13
                                    color: theme.textMuted
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignRight
                                    text: {
                                        const e = root.selectedEntry;
                                        if (root.activeTab === "wifi") {
                                            return e?.active ? (Network.wifiIpv4 || "—") : "—";
                                        }
                                        if (e?.batteryAvailable) return `${Math.round(e.battery * 100)}%`;
                                        const bp = BluetoothStatus.deviceMeta?.batteryPct ?? -1;
                                        return bp >= 0 ? `${bp}%` : "N/A";
                                    }
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 14
                                    color: theme.textPrimary
                                    elide: Text.ElideRight
                                }

                                // Row 4
                                StyledText {
                                    text: root.activeTab === "wifi" ? "GATEWAY" : "PROFILE"
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 13
                                    color: theme.textMuted
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignRight
                                    text: {
                                        const e = root.selectedEntry;
                                        if (root.activeTab === "wifi") {
                                            return e?.active ? (Network.wifiGateway || "—") : "—";
                                        }
                                        return BluetoothStatus.deviceMeta?.profile || root.btTypeLabel(e);
                                    }
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 14
                                    color: theme.textPrimary
                                    elide: Text.ElideRight
                                }

                                // Row 5
                                StyledText {
                                    text: root.activeTab === "wifi" ? "INTERFACE" : "PROTOCOL"
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 13
                                    color: theme.textMuted
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignRight
                                    text: {
                                        const e = root.selectedEntry;
                                        if (root.activeTab === "wifi") {
                                            return e?.active ? (Network.wifiInterface || "wlan0") : (e?.bssid || "—");
                                        }
                                        return BluetoothStatus.deviceMeta?.protocol || "Bluetooth";
                                    }
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 14
                                    color: theme.textPrimary
                                    elide: Text.ElideRight
                                }

                                // Row 6: AUTO-CONNECT / AUTO-RECONNECT Switch
                                StyledText {
                                    text: root.activeTab === "wifi" ? "AUTO-CONNECT" : "AUTO-RECONNECT"
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 13
                                    color: theme.textMuted
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 24

                                    readonly property bool toggleChecked: root.activeTab === "wifi"
                                        ? (Boolean(root.selectedEntry?.isSaved) && Network.wifiAutoconnect)
                                        : Boolean(root.selectedEntry?.trusted ?? BluetoothStatus.deviceMeta?.trusted)

                                    Rectangle {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 36
                                        height: 20
                                        radius: 10
                                        color: parent.toggleChecked ? theme.accentPrimary : theme.inputBg
                                        border.width: 1
                                        border.color: parent.toggleChecked ? theme.accentPrimary : theme.dividerColor

                                        Rectangle {
                                            width: 14
                                            height: 14
                                            radius: 7
                                            anchors.verticalCenter: parent.verticalCenter
                                            x: parent.parent.toggleChecked ? parent.width - width - 3 : 3
                                            color: parent.parent.toggleChecked ? theme.accentForeground : theme.textMuted
                                            Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.toggleAutoConnect();
                                                root.forceActiveFocus();
                                            }
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillHeight: true }

                            // Action Buttons Row
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12

                                Rectangle {
                                    readonly property bool isActive: root.activeTab === "wifi"
                                        ? Boolean(root.selectedEntry?.active)
                                        : Boolean(root.selectedEntry?.connected)
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 42
                                    radius: 9
                                    color: primaryActMouse.containsMouse ? theme.hoverRowBg : theme.centerBg
                                    border.width: 1.5
                                    border.color: theme.accentPrimary

                                    StyledText {
                                        anchors.centerIn: parent
                                        text: {
                                            const e = root.selectedEntry;
                                            if (!e) return "";
                                            if (root.activeTab === "wifi") {
                                                if (Network.wifiConnecting && Network.wifiConnectTarget === e) return "CONNECTING...";
                                                return e.active ? "DISCONNECT" : "CONNECT";
                                            }
                                            if (e.connected) return "DISCONNECT";
                                            return e.paired ? "CONNECT" : "PAIR & CONNECT";
                                        }
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: 13
                                        font.weight: Font.Bold
                                        color: theme.textPrimary
                                    }

                                    MouseArea {
                                        id: primaryActMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.toggleSelectedConnection();
                                            root.forceActiveFocus();
                                        }
                                    }
                                }

                                Rectangle {
                                    readonly property bool canForget: root.activeTab === "wifi"
                                        ? Boolean(root.selectedEntry?.isSaved)
                                        : Boolean(root.selectedEntry?.paired || root.selectedEntry?.connected)
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 42
                                    radius: 9
                                    opacity: canForget ? 1.0 : 0.40
                                    color: forgetActMouse.containsMouse && canForget ? theme.dangerBg : theme.centerBg
                                    border.width: 1.5
                                    border.color: forgetActMouse.containsMouse && canForget ? theme.dangerColor : theme.dividerColor

                                    StyledText {
                                        anchors.centerIn: parent
                                        text: root.activeTab === "wifi" ? "FORGET" : "FORGET DEVICE"
                                        font.family: Appearance.font.family.monospace
                                        font.pixelSize: 13
                                        font.weight: Font.Bold
                                        color: forgetActMouse.containsMouse && parent.canForget ? theme.dangerColor : theme.textPrimary
                                    }

                                    MouseArea {
                                        id: forgetActMouse
                                        anchors.fill: parent
                                        enabled: parent.canForget
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.triggerForgetSelected();
                                            root.forceActiveFocus();
                                        }
                                    }
                                }
                            }
                        }

                        // Right Empty Inspector
                        StyledText {
                            visible: !root.hasSelection
                            anchors.centerIn: parent
                            text: root.activeTab === "wifi" ? "Select a network to inspect" : "Select a device to inspect"
                            font.pixelSize: 14
                            color: theme.textMuted
                        }
                        }
                    }
                }

                // 4. BOTTOM DETACHED CHAMFERED TACTICAL FOOTER PILL (matching Clipboard)
                ChamferedFrame {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: footerRow.implicitWidth + 32
                    implicitHeight: 32
                    fillColor: theme.paneBg
                    borderColor: theme.borderSoft
                    innerGlowColor: "transparent"
                    borderWidth: 1.1
                    chamfer: 7

                    RowLayout {
                        id: footerRow
                        anchors.centerIn: parent
                        spacing: 10

                        Text {
                            text: root.pendingKey ? `[ ${root.mode} (${root.pendingKey}…) ]` : `[ ${root.mode} ]`
                            font.family: theme.monoFont
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: {
                                if (root.mode === "SEARCH") return theme.badgeSearch;
                                if (root.mode === "PASSWORD") return theme.badgePassword;
                                if (root.mode === "CONFIRM") return theme.dangerColor;
                                return theme.accentBright;
                            }
                        }

                        Text {
                            text: root.currentRows.length > 0 ? `${root.currentCursor + 1}/${root.currentRows.length}` : "0/0"
                            font.family: theme.monoFont
                            font.pixelSize: 11
                            color: theme.textSecondary
                        }

                        Repeater {
                            model: [
                                "[ j/k Nav ]",
                                "[ Enter Toggle ]",
                                "[ r Scan ]",
                                "[ f Forget ]",
                                "[ p Radio ]",
                                "[ ? Help ]",
                                "[ Esc Close ]"
                            ]
                            delegate: Text {
                                required property string modelData
                                text: modelData
                                font.family: theme.monoFont
                                font.pixelSize: 11
                                color: theme.textMuted
                            }
                        }
                    }
                }
            }

            // Bluetooth Pairing Confirmation / Passkey / PIN Modal Overlay
            Item {
                id: btPairingOverlay
                readonly property var prompt: BluetoothStatus.pairingPrompt
                readonly property string ev: prompt?.event ?? ""
                readonly property bool needsInput: ev === "pin" || ev === "passkey"
                readonly property bool isDisplayOnly: ev === "display_passkey" || ev === "display_pin"
                readonly property string codeText: prompt?.passkey || prompt?.pincode || ""
                visible: prompt !== null
                anchors.fill: parent
                z: 28

                Connections {
                    target: BluetoothStatus
                    function onPairingPromptChanged() {
                        const p = BluetoothStatus.pairingPrompt;
                        if (!p) {
                            btPairingInput.text = "";
                            return;
                        }
                        if (root.activeTab !== "bluetooth") root.activeTab = "bluetooth";
                        btPairingInput.text = "";
                        Qt.callLater(() => {
                            if (p.event === "pin" || p.event === "passkey") {
                                btPairingInput.forceActiveFocus();
                            } else {
                                root.forceActiveFocus();
                            }
                        });
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: ColorUtils.applyAlpha("#06070a", 0.62)
                    MouseArea { anchors.fill: parent }
                }

                Rectangle {
                    width: Math.min(440, parent.width - 40)
                    implicitHeight: pairingCol.implicitHeight + 36
                    anchors.centerIn: parent
                    radius: 12
                    color: Appearance.glass.popoverBg
                    border.width: 1.5
                    border.color: theme.accentPrimary

                    ColumnLayout {
                        id: pairingCol
                        anchors {
                            fill: parent
                            margins: 18
                        }
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            MaterialSymbol {
                                text: btPairingOverlay.needsInput ? "pin" : "bluetooth_searching"
                                iconSize: 20
                                color: theme.accentPrimary
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: {
                                    switch (btPairingOverlay.ev) {
                                        case "confirm": return "PAIRING // CONFIRM PASSKEY";
                                        case "pin": return "PAIRING // ENTER PIN";
                                        case "passkey": return "PAIRING // ENTER PASSKEY";
                                        case "authorize": return "PAIRING // AUTHORIZE DEVICE";
                                        case "authorize_service": return "PAIRING // AUTHORIZE SERVICE";
                                        case "display_passkey": return "PAIRING // TYPE PASSKEY";
                                        case "display_pin": return "PAIRING // TYPE PIN";
                                        default: return "BLUETOOTH PAIRING";
                                    }
                                }
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: 12
                                font.weight: Font.Bold
                                color: theme.accentPrimary
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 1
                            color: theme.dividerColor
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3

                            StyledText {
                                Layout.fillWidth: true
                                text: btPairingOverlay.prompt?.name || "Bluetooth Device"
                                font.pixelSize: 17
                                font.weight: Font.DemiBold
                                color: theme.textPrimary
                                elide: Text.ElideRight
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: btPairingOverlay.prompt?.mac || ""
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: 12
                                color: theme.textMuted
                            }
                        }

                        // Large monospace passkey / PIN display
                        Rectangle {
                            visible: btPairingOverlay.codeText !== ""
                            Layout.fillWidth: true
                            Layout.preferredHeight: 62
                            radius: 8
                            color: theme.inputBg
                            border.width: 1
                            border.color: ColorUtils.applyAlpha(theme.accentPrimary, 0.45)

                            StyledText {
                                anchors.centerIn: parent
                                text: btPairingOverlay.codeText
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: 32
                                font.weight: Font.Bold
                                font.letterSpacing: 6
                                color: theme.textPrimary
                            }
                        }

                        // PIN / passkey input box
                        TextField {
                            id: btPairingInput
                            visible: btPairingOverlay.needsInput
                            Layout.fillWidth: true
                            Layout.preferredHeight: 40
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: 16
                            color: theme.textPrimary
                            placeholderText: btPairingOverlay.ev === "pin" ? "Enter PIN code..." : "Enter 6-digit passkey..."
                            placeholderTextColor: theme.textMuted
                            inputMethodHints: btPairingOverlay.ev === "passkey" ? Qt.ImhDigitsOnly : Qt.ImhNone
                            background: Rectangle {
                                radius: 7
                                color: theme.inputBg
                                border.width: 1
                                border.color: btPairingInput.activeFocus ? theme.accentPrimary : theme.dividerColor
                            }
                            Keys.onPressed: event => {
                                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    BluetoothStatus.respondPairing(true, btPairingInput.text);
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Escape) {
                                    BluetoothStatus.respondPairing(false);
                                    event.accepted = true;
                                }
                            }
                        }

                        StyledText {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            font.pixelSize: 13
                            color: theme.textSecondary
                            text: {
                                switch (btPairingOverlay.ev) {
                                    case "confirm": return "Verify this 6-digit passkey matches what is shown on your device.";
                                    case "display_passkey":
                                    case "display_pin": return "Enter this code on the Bluetooth device and press Enter.";
                                    case "pin":
                                    case "passkey": return "Enter the pairing code displayed on or required by the device.";
                                    case "authorize_service": return `Allow service access (${btPairingOverlay.prompt?.uuid || "unknown"})?`;
                                    default: return "Allow this device to pair and connect?";
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Rectangle {
                                visible: !btPairingOverlay.isDisplayOnly
                                Layout.fillWidth: true
                                Layout.preferredHeight: 36
                                radius: 7
                                color: rejectMouse.containsMouse ? theme.dangerBg : theme.cardBg
                                border.width: 1
                                border.color: rejectMouse.containsMouse ? theme.dangerColor : theme.dividerColor

                                StyledText {
                                    anchors.centerIn: parent
                                    text: "REJECT (Esc)"
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                    color: rejectMouse.containsMouse ? theme.dangerColor : theme.textSecondary
                                }
                                MouseArea {
                                    id: rejectMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: BluetoothStatus.respondPairing(false)
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 36
                                radius: 7
                                color: confirmMouse.containsMouse
                                    ? ColorUtils.applyAlpha(theme.accentPrimary, 0.30)
                                    : ColorUtils.applyAlpha(theme.accentPrimary, 0.18)
                                border.width: 1
                                border.color: theme.accentPrimary

                                StyledText {
                                    anchors.centerIn: parent
                                    text: btPairingOverlay.isDisplayOnly ? "CLOSE (Esc)" : (btPairingOverlay.needsInput ? "SUBMIT (Enter)" : "CONFIRM (Enter)")
                                    font.family: Appearance.font.family.monospace
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                    color: theme.textPrimary
                                }
                                MouseArea {
                                    id: confirmMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: BluetoothStatus.respondPairing(!btPairingOverlay.isDisplayOnly, btPairingInput.text)
                                }
                            }
                        }
                    }
                }
            }

            // Keybindings Overlay (?)
            ConnectivityKeybindingsOverlay {
                visible: root.showHelp
                anchors {
                    fill: parent
                    margins: 6
                }
                z: 30
                theme: theme
                onClosed: {
                    root.showHelp = false;
                    root.forceActiveFocus();
                }
            }
        }
    }
}
