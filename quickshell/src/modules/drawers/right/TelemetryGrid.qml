pragma ComponentBehavior: Bound

import "../../../core"
import "../../../core/functions"
import "../../../components"
import "../../../services"
import QtQuick
import QtQuick.Layouts
import Quickshell.Io

/**
 * 2-column Telemetry & Control Bento Matrix:
 *   Left column : WLAN card (dual harmonic waveform + inline dBm), BT card (44-tick micro-gauge)
 *   Right column: AUDIO (12 narrow segments), MIC (symmetrical waveform),
 *                 NIGHT LIGHT (starburst), DND (Notifications.silent)
 */
RowLayout {
    id: root
    required property var theme
    property bool panelActive: true

    signal openConnectivity(string tab)
    signal openAudioDialog(bool isSink)

    spacing: 10
    implicitHeight: 164
    Layout.preferredHeight: 164
    Layout.minimumHeight: 160
    Layout.maximumHeight: 168
    Layout.fillHeight: false

    readonly property int audioPercent: Math.round((Audio.sink?.audio?.volume ?? 0) * 100)
    readonly property bool audioMuted: Audio.sink?.audio?.muted ?? false
    readonly property int micPercent: Math.round((Audio.source?.audio?.volume ?? 0) * 100)
    readonly property bool micMuted: Audio.source?.audio?.muted ?? false

    property int liveMicDb: -60
    property var micBars: [
        0.08, 0.08, 0.08, 0.08, 0.08, 0.08, 0.08, 0.08, 0.08, 0.08,
        0.08, 0.08, 0.08, 0.08, 0.08, 0.08, 0.08, 0.08, 0.08, 0.08
    ]
    readonly property int defaultSourceId: Audio.source?.id ?? -1
    property bool _micRestarting: false

    onDefaultSourceIdChanged: {
        if (root.panelActive && !root.micMuted) {
            _micRestarting = true;
            micRestartTimer.restart();
        }
    }

    Timer {
        id: micRestartTimer
        interval: 80
        repeat: false
        onTriggered: root._micRestarting = false
    }

    Process {
        id: micSamplerProc
        running: root.panelActive && !root.micMuted && Audio.source !== null && !root._micRestarting
        command: ["python3", `${FileUtils.trimFileProtocol(Directories.scriptPath)}/audio/mic_level.py`]
        onRunningChanged: {
            if (!running) {
                root.liveMicDb = -60;
                root.micBars = [
                    0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06,
                    0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06
                ];
            }
        }
        stdout: SplitParser {
            onRead: line => {
                if (!micSamplerProc.running) return;
                const parts = line.trim().split(/\s+/);
                if (parts.length < 2) return;
                const lvl = parseFloat(parts[0]);
                const db = parseInt(parts[1], 10);
                if (isNaN(lvl) || isNaN(db)) return;
                root.liveMicDb = db;
                const next = root.micBars.slice(1);
                next.push(Math.max(0.06, Math.min(1.0, lvl)));
                root.micBars = next;
            }
        }
    }

    readonly property string micDbLabel: micMuted ? "MUTED" : `${root.liveMicDb}dB`

    readonly property var activeWifi: HardwareService.activeWifi
    readonly property string wlanHeadline: {
        if (HardwareService.ethernet) return Translation.tr("Ethernet Connected");
        if (!HardwareService.wifiEnabled) return Translation.tr("Radio Off");
        if (HardwareService.wifiStatus === "connected") {
            const parts = [HardwareService.networkName || "Wi-Fi"];
            const band = (activeWifi?.bandLabel ?? "").replace(" GHz", "G");
            if (band) parts.push(band);
            if (activeWifi?.rateDisplay) parts.push(activeWifi.rateDisplay);
            if (activeWifi?.approxDbm) {
                const dbmStr = String(activeWifi.approxDbm).trim();
                parts.push(dbmStr.includes("dBm") ? dbmStr : `${dbmStr} dBm`);
            }
            return parts.join(" · ");
        }
        return HardwareService.wifiStatus === "connecting"
            ? Translation.tr("Connecting...")
            : Translation.tr("Disconnected");
    }

    function btTypeLabel(iconStr) {
        const s = (iconStr || "").toLowerCase();
        if (s.includes("mouse")) return "Mouse";
        if (s.includes("keyboard")) return "Keyboard";
        if (s.includes("headset") || s.includes("headphone") || s.includes("earbud")) return "Earbuds";
        if (s.includes("audio") || s.includes("speaker")) return "Audio";
        if (s.includes("phone")) return "Phone";
        return "Device";
    }

    readonly property var btActiveDev: HardwareService.bluetoothFirstActiveDevice
    readonly property string btHeadline: {
        if (!HardwareService.bluetoothAvailable) return Translation.tr("Unavailable");
        if (!HardwareService.bluetoothEnabled) return Translation.tr("Bluetooth Off");
        if (btActiveDev) {
            const name = btActiveDev.name || Translation.tr("Connected");
            const batt = btActiveDev.batteryAvailable ? ` · ${Math.round(btActiveDev.battery * 100)}%` : "";
            const kind = btTypeLabel(btActiveDev.icon);
            return `${name}${batt} · Active (${kind})`;
        }
        return Translation.tr("Standby · No device");
    }
    readonly property real btGaugeRatio: {
        if (!HardwareService.bluetoothEnabled || !btActiveDev) return 0;
        if (btActiveDev.batteryAvailable) return Math.max(0.05, Math.min(1.0, btActiveDev.battery));
        return 0.72;
    }

    Connections {
        target: HardwareService
        function onNetworkStrengthChanged() { wlanWave.requestPaint(); }
        function onWifiStatusChanged() { wlanWave.requestPaint(); }
        function onWifiEnabledChanged() { wlanWave.requestPaint(); }
    }

    // =========================================================================
    // LEFT COLUMN: WLAN + BT
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 52
        spacing: 8

        // WLAN CARD
        Rectangle {
            id: wlanCard
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 10
            color: wlanMouse.containsMouse ? root.theme.hoverRowBg : root.theme.cardBg
            border.width: 1
            border.color: HardwareService.wifiStatus === "connected" || wlanMouse.containsMouse
                ? ColorUtils.applyAlpha(root.theme.accentPrimary, wlanMouse.containsMouse ? 0.75 : 0.34)
                : root.theme.cardBorder

            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on border.color { ColorAnimation { duration: 120 } }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 7

                    MaterialSymbol {
                        text: HardwareService.networkMaterialSymbol
                        iconSize: 16
                        color: HardwareService.wifiEnabled ? root.theme.accentPrimary : root.theme.textMuted
                    }

                    Text {
                        Layout.fillWidth: true
                        text: `WLAN // ${root.wlanHeadline}`
                        font.family: root.theme.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: root.theme.textPrimary
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        Layout.preferredWidth: f8Txt.implicitWidth + 10
                        Layout.preferredHeight: 18
                        radius: 4
                        color: root.theme.keycapBg
                        border.width: 1
                        border.color: root.theme.keycapBorder
                        Text {
                            id: f8Txt
                            anchors.centerIn: parent
                            text: "w"
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: root.theme.textSecondary
                        }
                    }
                }

                // Dual harmonic waveform canvas matching reference visual
                Canvas {
                    id: wlanWave
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    readonly property color waveCol: HardwareService.wifiEnabled
                        ? root.theme.accentPrimary
                        : root.theme.textMuted
                    readonly property color secCol: root.theme.accentSecondary

                    onWaveColChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()

                    onPaint: {
                        const ctx = getContext("2d");
                        const w = width;
                        const h = height;
                        ctx.clearRect(0, 0, w, h);
                        if (w <= 4 || h <= 4) return;

                        const strength = HardwareService.wifiEnabled && HardwareService.wifiStatus === "connected"
                            ? Math.max(0.32, HardwareService.networkStrength / 100.0)
                            : 0.14;
                        const midY = h * 0.56;
                        const amp = h * 0.38 * strength;

                        // Ambient fill under primary wave
                        ctx.beginPath();
                        ctx.moveTo(0, h);
                        for (let x = 0; x <= w; x += 4) {
                            const t = x / w;
                            const env = Math.pow(Math.sin(t * Math.PI), 0.75);
                            const y = midY
                                - Math.sin(t * 15.0 + 0.4) * amp * env
                                - Math.sin(t * 29.0) * amp * 0.42 * env;
                            ctx.lineTo(x, y);
                        }
                        ctx.lineTo(w, h);
                        ctx.closePath();
                        const fillG = ctx.createLinearGradient(0, 0, 0, h);
                        fillG.addColorStop(0.0, Qt.rgba(waveCol.r, waveCol.g, waveCol.b, 0.28));
                        fillG.addColorStop(1.0, Qt.rgba(waveCol.r, waveCol.g, waveCol.b, 0.01));
                        ctx.fillStyle = fillG;
                        ctx.fill();

                        // Ghost harmonic echo curve
                        ctx.beginPath();
                        for (let x = 0; x <= w; x += 3) {
                            const t = x / w;
                            const env = Math.pow(Math.sin(t * Math.PI), 0.8);
                            const y = midY + 2
                                - Math.cos(t * 12.0 - 0.5) * amp * 0.7 * env
                                - Math.sin(t * 21.0 + 1.1) * amp * 0.32 * env;
                            if (x === 0) ctx.moveTo(x, y);
                            else ctx.lineTo(x, y);
                        }
                        ctx.strokeStyle = Qt.rgba(secCol.r, secCol.g, secCol.b, 0.38);
                        ctx.lineWidth = 1.1;
                        ctx.stroke();

                        // Primary crisp signal curve
                        ctx.beginPath();
                        for (let x = 0; x <= w; x += 3) {
                            const t = x / w;
                            const env = Math.pow(Math.sin(t * Math.PI), 0.75);
                            const y = midY
                                - Math.sin(t * 15.0 + 0.4) * amp * env
                                - Math.sin(t * 29.0) * amp * 0.42 * env;
                            if (x === 0) ctx.moveTo(x, y);
                            else ctx.lineTo(x, y);
                        }
                        ctx.strokeStyle = Qt.rgba(waveCol.r, waveCol.g, waveCol.b, 0.90);
                        ctx.lineWidth = 1.6;
                        ctx.stroke();
                    }
                }
            }

            MouseArea {
                id: wlanMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton) HardwareService.toggleWifi();
                    else root.openConnectivity("wifi");
                }
            }

            StyledToolTip {
                text: Translation.tr("LMB: Open Wi-Fi HUD (w / Alt+Shift+O) · RMB: Toggle Radio")
                visible: wlanMouse.containsMouse
            }
        }

        // BT CARD
        Rectangle {
            id: btCard
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 10
            color: btMouse.containsMouse ? root.theme.hoverRowBg : root.theme.cardBg
            border.width: 1
            border.color: HardwareService.bluetoothConnected || btMouse.containsMouse
                ? ColorUtils.applyAlpha(root.theme.accentPrimary, btMouse.containsMouse ? 0.75 : 0.34)
                : root.theme.cardBorder

            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on border.color { ColorAnimation { duration: 120 } }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 7

                    MaterialSymbol {
                        text: HardwareService.bluetoothEnabled
                            ? (root.btActiveDev ? Icons.getBluetoothDeviceMaterialSymbol(root.btActiveDev.icon || "") : "bluetooth")
                            : "bluetooth_disabled"
                        iconSize: 16
                        color: HardwareService.bluetoothConnected
                            ? root.theme.accentPrimary
                            : (HardwareService.bluetoothEnabled ? root.theme.textSecondary : root.theme.textMuted)
                    }

                    Text {
                        Layout.fillWidth: true
                        text: `BT // ${root.btHeadline}`
                        font.family: root.theme.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: root.theme.textPrimary
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        Layout.preferredWidth: btCountTxt.implicitWidth + 10
                        Layout.preferredHeight: 18
                        radius: 4
                        color: root.theme.keycapBg
                        border.width: 1
                        border.color: root.theme.keycapBorder
                        Text {
                            id: btCountTxt
                            anchors.centerIn: parent
                            text: HardwareService.bluetoothActiveDeviceCount.toString()
                            font.family: root.theme.monoFont
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: HardwareService.bluetoothActiveDeviceCount > 0
                                ? root.theme.accentPrimary
                                : root.theme.textMuted
                        }
                    }
                }

                // Precision 44-bar micro tick gauge matching reference image
                Row {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 18
                    Layout.maximumHeight: 20
                    spacing: 3

                    readonly property int totalBars: 44
                    readonly property int litBars: Math.round(root.btGaugeRatio * totalBars)

                    Repeater {
                        model: parent.totalBars
                        delegate: Rectangle {
                            required property int index
                            width: Math.max(2, (parent.width - (parent.totalBars - 1) * 3) / parent.totalBars)
                            height: parent.height
                            radius: 1
                            color: index < parent.litBars
                                ? (root.btGaugeRatio <= 0.2 ? root.theme.warningColor : root.theme.accentPrimary)
                                : ColorUtils.applyAlpha(root.theme.textMuted, 0.20)
                            opacity: index < parent.litBars ? (0.65 + 0.35 * (index / Math.max(1, parent.totalBars))) : 1.0
                        }
                    }
                }
            }

            MouseArea {
                id: btMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton) HardwareService.setBluetoothEnabled(!HardwareService.bluetoothEnabled);
                    else root.openConnectivity("bluetooth");
                }
            }

            StyledToolTip {
                text: Translation.tr("LMB: Open Bluetooth Hub (b) · RMB: Toggle Power")
                visible: btMouse.containsMouse
            }
        }
    }

    // =========================================================================
    // RIGHT COLUMN: AUDIO, MIC, NIGHT LIGHT, DND
    // =========================================================================
    ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 48
        spacing: 6

        // 1. AUDIO OUTPUT
        Rectangle {
            id: audioCard
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 8
            color: audioCardMouse.containsMouse ? root.theme.hoverRowBg : root.theme.cardBg
            border.width: 1
            border.color: audioCardMouse.containsMouse
                ? ColorUtils.applyAlpha(root.theme.accentPrimary, 0.65)
                : root.theme.cardBorder

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                MaterialSymbol {
                    text: root.audioMuted ? "volume_off" : (root.audioPercent > 50 ? "volume_up" : "volume_down")
                    iconSize: 16
                    color: root.audioMuted ? root.theme.dangerColor : root.theme.accentPrimary

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Audio.toggleMute()
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: root.audioMuted ? "AUDIO // MUTED" : `AUDIO // ${root.audioPercent}%`
                    font.family: root.theme.monoFont
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: root.audioMuted ? root.theme.textMuted : root.theme.textPrimary
                    elide: Text.ElideRight
                }

                // 12 narrow precision LED segments
                Item {
                    Layout.preferredWidth: 94
                    Layout.preferredHeight: 16

                    Row {
                        anchors.fill: parent
                        spacing: 2.5
                        readonly property int segments: 12
                        readonly property real fillRatio: root.audioMuted ? 0 : Math.min(1.0, Math.max(0.0, root.audioPercent / 100.0))
                        Repeater {
                            model: parent.segments
                            delegate: Rectangle {
                                required property int index
                                width: 5.5
                                height: 14
                                anchors.verticalCenter: parent.verticalCenter
                                radius: 1.5
                                readonly property bool active: parent.fillRatio >= (index / 12.0 + 0.02)
                                color: active
                                    ? (root.audioMuted ? root.theme.textMuted : root.theme.accentPrimary)
                                    : ColorUtils.applyAlpha(root.theme.textMuted, 0.14)
                                border.width: active ? 0 : 1
                                border.color: ColorUtils.applyAlpha(root.theme.textMuted, 0.28)
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        function applyX(mx) {
                            if (!Audio.sink?.audio) return;
                            const ratio = Math.max(0, Math.min(1, mx / width));
                            Audio.sink.audio.muted = false;
                            Audio.sink.audio.volume = ratio;
                        }
                        onPressed: (mouse) => { if (mouse.button === Qt.LeftButton) applyX(mouse.x); }
                        onPositionChanged: (mouse) => { if (pressedButtons & Qt.LeftButton) applyX(mouse.x); }
                        onClicked: (mouse) => { if (mouse.button === Qt.RightButton) root.openAudioDialog(true); }
                        onWheel: (wheel) => {
                            if (!Audio.sink?.audio) return;
                            const delta = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                            Audio.sink.audio.volume = Math.max(0, Math.min(1, Audio.sink.audio.volume + delta));
                        }
                    }
                }
            }

            MouseArea {
                id: audioCardMouse
                anchors.fill: parent
                z: -1
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton) root.openAudioDialog(true);
                    else Audio.toggleMute();
                }
                onWheel: (wheel) => {
                    if (!Audio.sink?.audio) return;
                    const delta = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                    Audio.sink.audio.volume = Math.max(0, Math.min(1, Audio.sink.audio.volume + delta));
                }
            }

            StyledToolTip {
                text: Translation.tr("LMB: Mute (M) · Drag/Scroll: Volume (+/-) · RMB: Output Devices")
                visible: audioCardMouse.containsMouse
            }
        }

        // 2. MIC INPUT
        Rectangle {
            id: micCard
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 8
            color: micMouse.containsMouse ? root.theme.hoverRowBg : root.theme.cardBg
            border.width: 1
            border.color: micMouse.containsMouse
                ? ColorUtils.applyAlpha(root.theme.accentPrimary, 0.65)
                : root.theme.cardBorder

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                MaterialSymbol {
                    text: root.micMuted ? "mic_off" : "mic"
                    iconSize: 16
                    color: root.micMuted ? root.theme.dangerColor : root.theme.accentPrimary
                }

                Text {
                    Layout.fillWidth: true
                    text: root.micMuted ? "MIC // MUTED" : `MIC // LIVE · ${root.micDbLabel}`
                    font.family: root.theme.monoFont
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: root.micMuted ? root.theme.textMuted : root.theme.textPrimary
                    elide: Text.ElideRight
                }

                // 20-bar real-time PipeWire input level waveform
                Item {
                    Layout.preferredWidth: 94
                    Layout.preferredHeight: 18

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 1
                        color: ColorUtils.applyAlpha(root.theme.accentPrimary, root.micMuted ? 0.15 : 0.35)
                    }

                    Row {
                        anchors.centerIn: parent
                        spacing: 2
                        readonly property int bars: 20
                        Repeater {
                            model: parent.bars
                            delegate: Rectangle {
                                required property int index
                                readonly property real sample: root.micBars[index] ?? 0.08
                                readonly property real dist: Math.abs(index - 9.5) / 9.5
                                width: 2.5
                                height: root.micMuted ? 2 : Math.max(3, Math.round(17 * sample))
                                anchors.verticalCenter: parent.verticalCenter
                                radius: 1
                                color: root.micMuted
                                    ? ColorUtils.applyAlpha(root.theme.textMuted, 0.25)
                                    : (sample > 0.72 ? root.theme.warningColor : root.theme.accentPrimary)
                                opacity: root.micMuted ? 0.4 : Math.max(0.35, 1.0 - dist * 0.45)

                                Behavior on height { NumberAnimation { duration: 45 } }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        function applyMicX(mx) {
                            if (!Audio.source?.audio) return;
                            const r = Math.max(0, Math.min(1, mx / width));
                            Audio.source.audio.muted = false;
                            Audio.source.audio.volume = r;
                        }
                        onPressed: (mouse) => { if (mouse.button === Qt.LeftButton) applyMicX(mouse.x); }
                        onPositionChanged: (mouse) => { if (pressedButtons & Qt.LeftButton) applyMicX(mouse.x); }
                        onClicked: (mouse) => { if (mouse.button === Qt.RightButton) root.openAudioDialog(false); }
                        onWheel: (wheel) => {
                            if (!Audio.source?.audio) return;
                            const delta = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                            Audio.source.audio.volume = Math.max(0, Math.min(1, Audio.source.audio.volume + delta));
                        }
                    }
                }
            }

            MouseArea {
                id: micMouse
                anchors.fill: parent
                z: -1
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton) root.openAudioDialog(false);
                    else Audio.toggleMicMute();
                }
                onWheel: (wheel) => {
                    if (!Audio.source?.audio) return;
                    const delta = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                    Audio.source.audio.volume = Math.max(0, Math.min(1, Audio.source.audio.volume + delta));
                }
            }

            StyledToolTip {
                text: Translation.tr("LMB: Mute Mic (m) · Scroll: Gain (%1%) · RMB: Input Devices").arg(root.micPercent)
                visible: micMouse.containsMouse
            }
        }

        // 3. NIGHT LIGHT
        Rectangle {
            id: nightCard
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 8
            color: nightMouse.containsMouse ? root.theme.hoverRowBg : root.theme.cardBg
            border.width: 1
            border.color: Hyprsunset.temperatureActive || nightMouse.containsMouse
                ? ColorUtils.applyAlpha(root.theme.accentPrimary, nightMouse.containsMouse ? 0.72 : 0.45)
                : root.theme.cardBorder

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                MaterialSymbol {
                    text: Hyprsunset.temperatureActive ? "brightness_high" : "light_mode"
                    iconSize: 16
                    color: Hyprsunset.temperatureActive ? root.theme.accentPrimary : root.theme.textMuted
                }

                Text {
                    Layout.fillWidth: true
                    text: Hyprsunset.temperatureActive
                        ? `NIGHT LIGHT // ${Hyprsunset.automatic ? "AUTO · " : ""}${Hyprsunset.colorTemperature}K`
                        : "NIGHT LIGHT // OFF"
                    font.family: root.theme.monoFont
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Hyprsunset.temperatureActive ? root.theme.textPrimary : root.theme.textSecondary
                    elide: Text.ElideRight
                }

                MaterialSymbol {
                    text: "wb_sunny"
                    iconSize: 15
                    color: Hyprsunset.temperatureActive ? root.theme.accentPrimary : root.theme.textSecondary
                    opacity: Hyprsunset.temperatureActive ? 1.0 : 0.65
                }
            }

            MouseArea {
                id: nightMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton) {
                        Config.options.light.night.automatic = !Config.options.light.night.automatic;
                    } else {
                        Hyprsunset.toggleTemperature();
                    }
                }
                onWheel: (wheel) => {
                    const step = wheel.angleDelta.y > 0 ? 100 : -100;
                    const nextTemp = Math.max(2500, Math.min(6500, Config.options.light.night.colorTemperature + step));
                    Config.options.light.night.colorTemperature = nextTemp;
                    if (!Hyprsunset.temperatureActive) Hyprsunset.toggleTemperature(true);
                }
            }

            StyledToolTip {
                text: Translation.tr("LMB: Toggle Night Light (n) · Scroll: Adjust Temp · RMB: Toggle Auto")
                visible: nightMouse.containsMouse
            }
        }

        // 4. DND (Do Not Disturb)
        Rectangle {
            id: dndCard
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 8
            color: Notifications.silent
                ? ColorUtils.applyAlpha(root.theme.accentSecondary, 0.16)
                : (dndMouse.containsMouse ? root.theme.hoverRowBg : root.theme.cardBg)
            border.width: 1
            border.color: Notifications.silent
                ? ColorUtils.applyAlpha(root.theme.accentSecondary, 0.58)
                : (dndMouse.containsMouse ? ColorUtils.applyAlpha(root.theme.accentPrimary, 0.6) : root.theme.cardBorder)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                MaterialSymbol {
                    text: Notifications.silent ? "notifications_off" : "notifications_paused"
                    iconSize: 16
                    fill: Notifications.silent ? 1 : 0
                    color: Notifications.silent ? root.theme.accentSecondary : root.theme.textMuted
                }

                Text {
                    Layout.fillWidth: true
                    text: Notifications.silent ? "DND // ON" : "DND // OFF"
                    font.family: root.theme.monoFont
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Notifications.silent ? root.theme.textPrimary : root.theme.textSecondary
                }
            }

            MouseArea {
                id: dndMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Notifications.silent = !Notifications.silent
            }

            StyledToolTip {
                text: Translation.tr("Toggle Do Not Disturb (d)")
                visible: dndMouse.containsMouse
            }
        }
    }
}
