pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import "../components"
import Quickshell

/**
 * Legacy BluetoothStatus singleton wrapper forwarding to consolidated HardwareService.
 */
Singleton {
    id: root

    readonly property bool available: HardwareService.bluetoothAvailable
    readonly property bool enabled: HardwareService.bluetoothEnabled
    readonly property var firstActiveDevice: HardwareService.bluetoothFirstActiveDevice
    readonly property int activeDeviceCount: HardwareService.bluetoothActiveDeviceCount
    readonly property bool connected: HardwareService.bluetoothConnected
    readonly property var connectedDevices: HardwareService.bluetoothConnectedDevices
    readonly property var pairedButNotConnectedDevices: HardwareService.bluetoothPairedButNotConnectedDevices
    readonly property var unpairedDevices: HardwareService.bluetoothUnpairedDevices
    readonly property var friendlyDeviceList: HardwareService.bluetoothFriendlyDeviceList
    readonly property var deviceMeta: HardwareService.bluetoothDeviceMeta
    readonly property bool agentReady: HardwareService.bluetoothAgentReady
    readonly property var pairingPrompt: HardwareService.bluetoothPairingPrompt
    readonly property string pairingError: HardwareService.bluetoothPairingError

    function setEnabled(enabled) { HardwareService.setBluetoothEnabled(enabled); }
    function setDiscovering(enabled) { HardwareService.setBluetoothDiscovering(enabled); }
    function inspectDevice(mac) { HardwareService.inspectBluetoothDevice(mac); }
    function toggleDevice(dev) { HardwareService.toggleBluetoothDevice(dev); }
    function setTrusted(dev, trusted) { HardwareService.setBluetoothTrusted(dev, trusted); }
    function forgetDevice(dev) { HardwareService.forgetBluetoothDevice(dev); }
    function respondPairing(accept, value = "") { HardwareService.respondBluetoothPairing(accept, value); }
    function cancelPairing() { HardwareService.cancelBluetoothPairing(); }
}
