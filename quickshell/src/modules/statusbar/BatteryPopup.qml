pragma ComponentBehavior: Bound

import "../../core"
import "../../components"
import "../../services"
import QtQuick
import QtQuick.Layouts

StyledPopup {
    id: root
    readonly property var theme: hudTheme

    ColumnLayout {
        id: columnLayout
        width: Math.max(220, implicitWidth)
        spacing: 6

        StyledPopupHeaderRow {
            icon: Battery.isCharging ? "battery_charging_full" : "battery_full"
            label: Translation.tr("Power Telemetry")
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: theme.dividerColor
        }

        StyledPopupValueRow {
            visible: {
                let timeValue = Battery.isCharging ? Battery.timeToFull : Battery.timeToEmpty;
                let power = Battery.energyRate;
                return !(Battery.chargeState == 4 || timeValue <= 0 || power <= 0.01);
            }
            icon: "schedule"
            label: Battery.isCharging ? Translation.tr("To full") : Translation.tr("Remaining")
            value: {
                function formatTime(seconds) {
                    const h = Math.floor(seconds / 3600);
                    const m = Math.floor((seconds % 3600) / 60);
                    return h > 0 ? `${h}h ${m}m` : `${m}m`;
                }
                return formatTime(Battery.isCharging ? Battery.timeToFull : Battery.timeToEmpty);
            }
        }

        StyledPopupValueRow {
            visible: !(Battery.chargeState != 4 && Battery.energyRate == 0)
            icon: "bolt"
            label: Battery.chargeState == 4
                ? Translation.tr("Status")
                : (Battery.chargeState == 1 ? Translation.tr("Charging") : Translation.tr("Draw"))
            value: Battery.chargeState == 4 ? Translation.tr("Full") : `${Battery.energyRate.toFixed(1)} W`
        }

        StyledPopupValueRow {
            icon: "heart_check"
            label: Translation.tr("Health")
            value: `${(Battery.health).toFixed(1)}%`
        }
    }
}
