pragma Singleton
pragma ComponentBehavior: Bound

import "../core"
import "."
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Wayland

/**
 * Provides extra features not in Quickshell.Services.Notifications:
 *  - Persistent storage
 *  - Popup notifications, with timeout
 *  - Notification groups by app
 */
Singleton {
	id: root
    component Notif: QtObject {
        id: wrapper
        required property int notificationId // Could just be `id` but it conflicts with the default prop in QtObject
        property Notification notification
        property list<var> actions: notification?.actions.map((action) => ({
            "identifier": action.identifier,
            "text": action.text,
        })) ?? []
        property bool popup: false
        property bool isTransient: notification?.hints.transient ?? false
        property string appIcon: notification?.appIcon ?? ""
        property string appName: notification?.appName ?? ""
        property string desktopEntry: notification?.desktopEntry ?? ""
        property string body: notification?.body ?? ""
        property string image: notification?.image ?? ""
        property string summary: notification?.summary ?? ""
        property double time
        property string urgency: notification?.urgency.toString() ?? "normal"
        property int timeoutDurationMs: 0
        property int remainingMs: 0
        property bool paused: false
        property double timerStartedAt: 0
        property Timer timer

        onNotificationChanged: {
            if (notification === null) {
                root.discardNotification(notificationId);
            }
        }
    }

    function notifToJSON(notif) {
        return {
            "notificationId": notif.notificationId,
            "actions": notif.actions,
            "appIcon": notif.appIcon,
            "appName": notif.appName,
            "desktopEntry": notif.desktopEntry,
            "body": notif.body,
            "image": notif.image,
            "summary": notif.summary,
            "time": notif.time,
            "urgency": notif.urgency,
        }
    }
    function notifToString(notif) {
        return JSON.stringify(notifToJSON(notif), null, 2);
    }

    component NotifTimer: Timer {
        required property int notificationId
        interval: 7000
        running: true
        repeat: false
        onTriggered: () => {
            const index = root.list.findIndex((notif) => notif.notificationId === notificationId);
            const notifObject = index >= 0 ? root.list[index] : null;
            if (notifObject) {
                if (notifObject.isTransient) root.discardNotification(notificationId);
                else root.timeoutNotification(notificationId);
            }
            destroy();
        }
    }

    property bool silent: false
    property int unread: 0
    property var filePath: Directories.notificationsPath
    property list<Notif> list: []
    property var popupList: list.filter((notif) => notif.popup);
    property bool popupInhibited: (GlobalStates?.sidebarRightOpen ?? false) || silent
    property var latestTimeForApp: ({})
    Component {
        id: notifComponent
        Notif {}
    }
    Component {
        id: notifTimerComponent
        NotifTimer {}
    }

    function stringifyList(list) {
        return JSON.stringify(list.map((notif) => notifToJSON(notif)), null, 2);
    }
    
    onListChanged: {
        // Update latest time for each app
        root.list.forEach((notif) => {
            if (!root.latestTimeForApp[notif.appName] || notif.time > root.latestTimeForApp[notif.appName]) {
                root.latestTimeForApp[notif.appName] = Math.max(root.latestTimeForApp[notif.appName] || 0, notif.time);
            }
        });
        // Remove apps that no longer have notifications
        Object.keys(root.latestTimeForApp).forEach((appName) => {
            if (!root.list.some((notif) => notif.appName === appName)) {
                delete root.latestTimeForApp[appName];
            }
        });
    }

    function appNameListForGroups(groups) {
        return Object.keys(groups).sort((a, b) => {
            // Sort by time, descending
            return groups[b].time - groups[a].time;
        });
    }

    function groupsForList(list) {
        const groups = {};
        list.forEach((notif) => {
            if (!groups[notif.appName]) {
                groups[notif.appName] = {
                    appName: notif.appName,
                    appIcon: notif.appIcon,
                    notifications: [],
                    time: 0
                };
            }
            groups[notif.appName].notifications.push(notif);
            // Always set to the latest time in the group
            groups[notif.appName].time = latestTimeForApp[notif.appName] || notif.time;
        });
        return groups;
    }

    property var groupsByAppName: groupsForList(root.list)
    property var popupGroupsByAppName: groupsForList(root.popupList)
    property list<string> appNameList: appNameListForGroups(root.groupsByAppName)
    property list<string> popupAppNameList: appNameListForGroups(root.popupGroupsByAppName)

    // Quickshell's notification IDs starts at 1 on each run, while saved notifications
    // can already contain higher IDs. This is for avoiding id collisions
    property int idOffset
    signal initDone();
    signal notify(notification: var);
    signal discard(id: int);
    signal discardAll();
    signal timeout(id: var);

	NotificationServer {
        id: notifServer
        // actionIconsSupported: true
        actionsSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        bodyMarkupSupported: true
        bodySupported: true
        imageSupported: true
        keepOnReload: false
        persistenceSupported: true

        onNotification: (notification) => {
            notification.tracked = true
            const newNotifObject = notifComponent.createObject(root, {
                "notificationId": notification.id + root.idOffset,
                "notification": notification,
                "time": Date.now(),
            });
			root.list = [...root.list, newNotifObject];

            // Popup
            if (!root.popupInhibited) {
                newNotifObject.popup = true;
                if (notification.expireTimeout != 0) {
                    const totalMs = Math.max(1500, notification.expireTimeout < 0
                        ? (Config?.options.notifications?.timeout ?? 7000)
                        : notification.expireTimeout);
                    newNotifObject.timeoutDurationMs = totalMs;
                    newNotifObject.remainingMs = totalMs;
                    newNotifObject.timerStartedAt = Date.now();
                    newNotifObject.timer = notifTimerComponent.createObject(root, {
                        "notificationId": newNotifObject.notificationId,
                        "interval": totalMs,
                    });
                }
                root.unread++;
            }
            root.notify(newNotifObject);
            // console.log(notifToString(newNotifObject));
            notifFileView.setText(stringifyList(root.list));
        }
    }

    function markAllRead() {
        root.unread = 0;
    }

    function discardNotification(id) {
        console.log("[Notifications] Discarding notification with ID: " + id);
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        const notifServerIndex = notifServer.trackedNotifications.values.findIndex((notif) => notif.id + root.idOffset === id);
        if (index !== -1) {
            const target = root.list[index];
            if (target?.timer) {
                target.timer.stop();
                target.timer.destroy();
                target.timer = null;
            }
            root.list.splice(index, 1);
            notifFileView.setText(stringifyList(root.list));
            triggerListChange()
        }
        if (notifServerIndex !== -1) {
            notifServer.trackedNotifications.values[notifServerIndex].dismiss()
        }
        root.discard(id); // Emit signal
    }

    function discardAllNotifications() {
        root.list.forEach((n) => {
            if (n?.timer) {
                n.timer.stop();
                n.timer.destroy();
                n.timer = null;
            }
        });
        root.list = []
        triggerListChange()
        notifFileView.setText(stringifyList(root.list));
        notifServer.trackedNotifications.values.forEach((notif) => {
            notif.dismiss()
        })
        root.discardAll();
    }

    function cancelTimeout(id) {
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        const notif = index >= 0 ? root.list[index] : null;
        if (notif?.timer) notif.timer.stop();
    }

    function pauseTimeout(id) {
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        const notif = index >= 0 ? root.list[index] : null;
        if (!notif || notif.paused) return;
        notif.paused = true;
        if (notif.timer && notif.timer.running) {
            const elapsed = Math.max(0, Date.now() - notif.timerStartedAt);
            notif.remainingMs = Math.max(500, notif.remainingMs - elapsed);
            notif.timer.stop();
        }
    }

    function resumeTimeout(id) {
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        const notif = index >= 0 ? root.list[index] : null;
        if (!notif || !notif.popup) return;
        notif.paused = false;
        if (notif.timer) {
            notif.timer.interval = Math.max(500, notif.remainingMs || notif.timeoutDurationMs || 3500);
            notif.timerStartedAt = Date.now();
            notif.timer.restart();
        }
    }

    function focusNotificationApp(notif) {
        if (!notif) return false;
        const cleanTok = s => String(s || "")
            .replace(/\.desktop$/i, "")
            .replace(/^.*\//, "")
            .trim()
            .toLowerCase();

        const rawTokens = [cleanTok(notif.desktopEntry), cleanTok(notif.appIcon), cleanTok(notif.appName)].filter(Boolean);
        if (rawTokens.length === 0) return false;

        // Expand common short tokens / aliases so e.g. "Zen Browser" -> "zen", "VS Code" -> "code"
        const tokens = [];
        for (let i = 0; i < rawTokens.length; i++) {
            const t = rawTokens[i];
            if (tokens.indexOf(t) < 0) tokens.push(t);
            const parts = t.split(/[\s._-]+/).filter(p => p.length >= 2);
            for (let j = 0; j < parts.length; j++) {
                if (tokens.indexOf(parts[j]) < 0) tokens.push(parts[j]);
            }
        }

        const scoreMatch = (appClass, titleStr) => {
            const c = String(appClass || "").toLowerCase();
            const ti = String(titleStr || "").toLowerCase();
            for (let i = 0; i < rawTokens.length; i++) {
                if (c === rawTokens[i]) return 100;
            }
            for (let i = 0; i < tokens.length; i++) {
                if (c === tokens[i]) return 80;
                if (c && (c.includes(tokens[i]) || tokens[i].includes(c))) return 60;
            }
            for (let i = 0; i < rawTokens.length; i++) {
                if (ti && ti.includes(rawTokens[i])) return 30;
            }
            return 0;
        };

        let bestScore = 0;
        let bestToplevel = null;
        const liveToplevels = ToplevelManager.toplevels?.values ?? [];
        for (let i = 0; i < liveToplevels.length; i++) {
            const tl = liveToplevels[i];
            const s = scoreMatch(tl.appId, tl.title);
            if (s > bestScore) {
                bestScore = s;
                bestToplevel = tl;
            }
        }

        if (bestToplevel) {
            const addr = bestToplevel.HyprlandToplevel?.address;
            if (addr) {
                Hyprland.dispatch("focuswindow", "address:0x" + addr);
            } else {
                bestToplevel.activate();
            }
            return true;
        }

        let bestWinScore = 0;
        let bestWin = null;
        const clients = HyprlandData.windowList ?? [];
        for (let i = 0; i < clients.length; i++) {
            const w = clients[i];
            const s = Math.max(scoreMatch(w.class, w.title), scoreMatch(w.initialClass, w.initialTitle));
            if (s > bestWinScore) {
                bestWinScore = s;
                bestWin = w;
            }
        }
        if (bestWin?.address) {
            Hyprland.dispatch("focuswindow", "address:" + bestWin.address);
            return true;
        }
        return false;
    }

    function timeoutNotification(id) {
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        if (root.list[index] != null) {
            root.list[index].popup = false;
            root.list[index].paused = false;
            if (root.list[index].timer) {
                root.list[index].timer.stop();
                root.list[index].timer.destroy();
                root.list[index].timer = null;
            }
        }
        root.timeout(id);
    }

    function timeoutAll() {
        root.popupList.forEach((notif) => {
            root.timeout(notif.notificationId);
        })
        root.popupList.forEach((notif) => {
            notif.popup = false;
        });
    }

    function attemptInvokeAction(id, notifIdentifier) {
        console.log("[Notifications] Attempting to invoke action with identifier: " + notifIdentifier + " for notification ID: " + id);
        const notifServerIndex = notifServer.trackedNotifications.values.findIndex((notif) => notif.id + root.idOffset === id);
        console.log("Notification server index: " + notifServerIndex);
        if (notifServerIndex !== -1) {
            const notifServerNotif = notifServer.trackedNotifications.values[notifServerIndex];
            const action = notifServerNotif.actions.find((action) => action.identifier === notifIdentifier);
            // console.log("Action found: " + JSON.stringify(action));
            action.invoke()
        } 
        else {
            console.log("Notification not found in server: " + id)
        }
        root.discardNotification(id);
    }

    function triggerListChange() {
        root.list = root.list.slice(0)
    }

    function refresh() {
        notifFileView.reload()
    }

    Component.onCompleted: {
        refresh()
    }

    FileView {
        id: notifFileView
        path: Qt.resolvedUrl(filePath)
        onLoaded: {
            const fileContents = notifFileView.text()
            root.list = JSON.parse(fileContents).map((notif) => {
                return notifComponent.createObject(root, {
                    "notificationId": notif.notificationId,
                    "actions": [], // Notification actions are meaningless if they're not tracked by the server or the sender is dead
                    "appIcon": notif.appIcon,
                    "appName": notif.appName,
                    "desktopEntry": notif.desktopEntry ?? "",
                    "body": notif.body,
                    "image": notif.image,
                    "summary": notif.summary,
                    "time": notif.time,
                    "urgency": notif.urgency,
                });
            });
            // Find largest notificationId
            let maxId = 0
            root.list.forEach((notif) => {
                maxId = Math.max(maxId, notif.notificationId)
            })

            console.log("[Notifications] File loaded")
            root.idOffset = maxId
            root.initDone()
        }
        onLoadFailed: (error) => {
            if(error == FileViewError.FileNotFound) {
                console.log("[Notifications] File not found, creating new file.")
                root.list = []
                notifFileView.setText(stringifyList(root.list));
            } else {
                console.log("[Notifications] Error loading file: " + error)
            }
        }
    }
}
