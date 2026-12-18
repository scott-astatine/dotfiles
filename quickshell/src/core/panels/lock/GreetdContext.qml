pragma ComponentBehavior: Bound

import "../../../services"
import "../../../core"
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd

/**
 * Greetd authentication context exposing the same reactive interface as LockContext
 * so LockSurface / LockAuthCard can serve as the boot login greeter without duplicating UI.
 */
Scope {
    id: root

    enum ActionEnum { Unlock, Poweroff, Reboot }

    signal shouldReFocus()
    signal unlocked(targetAction: var)
    signal failed()

    property string currentText: ""
    property bool unlockInProgress: false
    property bool unlockingTransition: false
    property bool _unlockCompleted: false
    property bool showFailure: false
    property bool fingerprintsConfigured: false
    property var targetAction: GreetdContext.ActionEnum.Unlock
    property bool alsoInhibitIdle: false

    readonly property string targetUser: {
        const envUser = (Quickshell.env("GREETER_USER") || "").trim();
        if (envUser) return envUser;
        const gUser = (Greetd.user || "").trim();
        if (gUser) return gUser;
        const cfgUser = (Config.options?.sidebar?.username || "").trim();
        if (cfgUser) return cfgUser;
        return SystemInfo.username;
    }

    property string _queuedPassword: ""
    property bool _restartAfterCancel: false

    function resetTargetAction() {
        root.targetAction = GreetdContext.ActionEnum.Unlock;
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
        root._queuedPassword = "";
        root._restartAfterCancel = false;
        root.unlockInProgress = false;
        root.unlockingTransition = false;
        root._unlockCompleted = false;
        root.showFailure = false;
        GlobalStates.screenUnlockFailed = false;
    }

    function finishUnlock() {
        if (root._unlockCompleted) return;
        root._unlockCompleted = true;
        unlockTransitionTimer.stop();
        root.unlockingTransition = false;
        root.unlocked(root.targetAction);

        if (Greetd.available && Greetd.state === GreetdState.ReadyToLaunch) {
            Greetd.launch(["start-hyprland"], [], true);
        }
    }

    function tryUnlock(alsoInhibitIdle = false) {
        if (root.unlockInProgress || root.unlockingTransition) return;

        if (!Greetd.available) {
            root.clearText();
            root.showFailure = true;
            GlobalStates.screenUnlockFailed = true;
            root.failed();
            root.shouldReFocus();
            return;
        }

        root.alsoInhibitIdle = alsoInhibitIdle;
        root.unlockInProgress = true;
        root.showFailure = false;
        GlobalStates.screenUnlockFailed = false;
        root._queuedPassword = root.currentText;

        if (Greetd.state === GreetdState.ReadyToLaunch) {
            root.unlockInProgress = false;
            root.unlockingTransition = true;
            unlockTransitionTimer.restart();
            return;
        }

        if (Greetd.state !== GreetdState.Inactive) {
            root._restartAfterCancel = true;
            Greetd.cancelSession();
        } else {
            Greetd.createSession(root.targetUser);
        }
    }

    Timer {
        id: unlockTransitionTimer
        interval: 560
        repeat: false
        onTriggered: root.finishUnlock()
    }

    Timer {
        id: passwordClearTimer
        interval: 15000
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

    Connections {
        target: Greetd

        function onStateChanged() {
            if (root._restartAfterCancel && Greetd.state === GreetdState.Inactive) {
                root._restartAfterCancel = false;
                Greetd.createSession(root.targetUser);
            }
        }

        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (error) {
                root._queuedPassword = "";
                root.clearText();
                root.unlockInProgress = false;
                GlobalStates.screenUnlockFailed = true;
                root.showFailure = true;
                root.failed();
                root.shouldReFocus();
                return;
            }
            if (responseRequired) {
                Greetd.respond(root._queuedPassword);
                root._queuedPassword = "";
            }
        }

        function onReadyToLaunch() {
            root._queuedPassword = "";
            root.unlockInProgress = false;
            root.unlockingTransition = true;
            unlockTransitionTimer.restart();
        }

        function onAuthFailure(message) {
            root._queuedPassword = "";
            root._restartAfterCancel = false;
            root.clearText();
            root.unlockInProgress = false;
            GlobalStates.screenUnlockFailed = true;
            root.showFailure = true;
            root.failed();
            root.shouldReFocus();
            if (Greetd.state !== GreetdState.Inactive) {
                Greetd.cancelSession();
            }
        }

        function onError(err) {
            root._queuedPassword = "";
            root._restartAfterCancel = false;
            root.clearText();
            root.unlockInProgress = false;
            GlobalStates.screenUnlockFailed = true;
            root.showFailure = true;
            root.failed();
            root.shouldReFocus();
        }
    }
}
