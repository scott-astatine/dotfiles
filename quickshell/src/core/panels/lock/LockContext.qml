import "../../../services"
import "../../../components"
import "../.."
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam

Scope {
    id: root

    enum ActionEnum { Unlock, Poweroff, Reboot }

    signal shouldReFocus()
    signal unlocked(targetAction: var)
    signal failed()

    // Shared across all WlSessionLockSurface instances (laptop + 4K monitors)
    property string currentText: ""
    property bool unlockInProgress: false
    property bool unlockingTransition: false
    property bool _unlockCompleted: false
    property bool showFailure: false
    property bool fingerprintsConfigured: false
    property var targetAction: LockContext.ActionEnum.Unlock
    property bool alsoInhibitIdle: false

    function resetTargetAction() {
        root.targetAction = LockContext.ActionEnum.Unlock;
    }

    function clearText() {
        root.currentText = "";
    }

    function resetClearTimer() {
        passwordClearTimer.restart();
    }

    function reset() {
        unlockTransitionTimer.stop();
        root.resetTargetAction();
        root.clearText();
        root.unlockInProgress = false;
        root.unlockingTransition = false;
        root._unlockCompleted = false;
        root.showFailure = false;
        GlobalStates.screenUnlockFailed = false;
        stopFingerPam();
    }

    function finishUnlock() {
        if (root._unlockCompleted) return;
        root._unlockCompleted = true;
        unlockTransitionTimer.stop();
        root.unlockingTransition = false;
        root.unlocked(root.targetAction);
    }

    Timer {
        id: unlockTransitionTimer
        interval: 560
        repeat: false
        onTriggered: root.finishUnlock()
    }

    Timer {
        id: passwordClearTimer
        interval: 10000
        onTriggered: {
            if (!root.unlockingTransition && !root.unlockInProgress) {
                root.reset();
            }
        }
    }

    onCurrentTextChanged: {
        if (currentText.length > 0) {
            showFailure = false;
            GlobalStates.screenUnlockFailed = false;
        }
        GlobalStates.screenLockContainsCharacters = currentText.length > 0;
        passwordClearTimer.restart();
    }

    function tryUnlock(alsoInhibitIdle = false) {
        if (root.unlockInProgress || root.unlockingTransition) return;
        root.alsoInhibitIdle = alsoInhibitIdle;
        root.unlockInProgress = true;
        pam.start();
    }

    function tryFingerUnlock() {
    }

    function stopFingerPam() {
    }

    Process {
        id: fingerprintCheckProc
        running: false
        Component.onCompleted: {
            root.fingerprintsConfigured = false;
        }
    }

    PamContext {
        id: pam
        config: "vlock"

        onPamMessage: {
            if (this.responseRequired) {
                this.respond(root.currentText);
            }
        }

        onCompleted: result => {
            if (result == PamResult.Success) {
                root.stopFingerPam();
                root.unlockInProgress = false;
                root.unlockingTransition = true;
                unlockTransitionTimer.restart();
            } else {
                root.clearText();
                root.unlockInProgress = false;
                GlobalStates.screenUnlockFailed = true;
                root.showFailure = true;
                root.failed();
                root.shouldReFocus();
            }
        }
    }
}
