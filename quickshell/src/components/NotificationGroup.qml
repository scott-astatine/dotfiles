pragma ComponentBehavior: Bound

import "../services"
import "../core"
import "../core/functions"
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Services.Notifications

/**
 * Option A: Tactical Chamfered Telemetry Toast
 * Dark translucent obsidian glass, dual-layer glowing borders, four kinetic corner
 * lock brackets, dramatic signal-lock & cross-scan entrance, hover-to-pause TTL laser,
 * and click-body focus-to-source-app behavior.
 */
Item {
    id: root

    property var notificationGroup
    property var notifications: notificationGroup?.notifications ?? []
    property int notificationCount: notifications.length
    property bool multipleNotifications: notificationCount > 1
    property bool expanded: false
    property bool popup: false
    property real padding: 12

    readonly property var latestNotif: notificationCount > 0 ? notifications[notificationCount - 1] : null
    readonly property bool isCritical: notifications.some(n => {
        const u = n?.urgency;
        return u === NotificationUrgency.Critical
            || String(u ?? "") === NotificationUrgency.Critical.toString()
            || String(u ?? "").toLowerCase() === "critical";
    })
    readonly property bool hasTimedNotif: Boolean(root.popup && root.latestNotif && (root.latestNotif.timeoutDurationMs ?? 0) > 0)
    readonly property bool isHovered: cardHover.hovered

    // Accent palette: copper-amber / primary in normal state, pulsing crimson in critical state
    readonly property color accentColor: isCritical ? Appearance.semantic.destructive : Appearance.semantic.primary
    readonly property color secondaryAccent: isCritical ? Appearance.semantic.warning : Appearance.semantic.info
    readonly property color frameBgColor: isCritical
        ? ColorUtils.applyAlpha("#1b0b0f", 0.90)
        : ColorUtils.applyAlpha(Appearance.semantic.background, 0.88)

    // Swipe-to-dismiss kinematics shared with parent NotificationListView
    property real dragConfirmThreshold: 70
    property real dismissOvershoot: 28
    property var qmlParent: root?.parent?.parent
    property int ownIndex: root.index ?? (root.parent ? Array.prototype.indexOf.call(root.parent.children, root) : -1)
    property var parentDragIndex: qmlParent?.dragIndex ?? -1
    property var parentDragDistance: qmlParent?.dragDistance ?? 0
    property real dragIndexDiff: Math.abs((parentDragIndex ?? -1) - ownIndex)
    property real xOffset: dragIndexDiff === 0 ? (parentDragDistance ?? 0) :
        Math.abs(parentDragDistance ?? 0) > dragConfirmThreshold ? 0 :
        dragIndexDiff === 1 ? ((parentDragDistance ?? 0) * 0.25) :
        dragIndexDiff === 2 ? ((parentDragDistance ?? 0) * 0.08) : 0

    // Dramatic Kinetic Signal-Lock animation channels
    readonly property bool _scanEnabled: (Config.options?.appearance?.animations?.enabled ?? true)
        && (Config.options?.appearance?.animations?.notificationScanEnabled ?? true)
    readonly property real _animScale: Config.options?.appearance?.animations?.speedScale ?? 1.0
    readonly property int _enterDur: Math.max(80, Math.round((Config.options?.appearance?.animations?.notificationEnterDuration ?? 280) * _animScale))
    readonly property int _scanDur: Math.max(100, Math.round((Config.options?.appearance?.animations?.notificationScanDuration ?? 420) * _animScale))
    property real _enterX: root.popup ? 72 : 0
    property real _enterScale: root.popup ? 0.90 : 1.0
    property real _enterOpacity: root.popup ? 0.0 : 1.0
    property real _bracketSpread: root.popup ? 18.0 : 0.0
    property real _bracketOpacity: root.popup ? 0.0 : 1.0
    property real _scanY: -0.25
    property real _scanX: -0.25
    property real _scanAlpha: 0.0
    property real _flickerAlpha: 1.0
    property real _contentShift: root.popup ? 14 : 0
    property real _contentOpacity: root.popup ? 0.0 : 1.0
    property string _lockTag: "SYNC"
    property real _ttlProgress: 1.0
    property bool _closing: false

    implicitHeight: cardStage.implicitHeight + 12

    function focusAndDismiss(targetNotif) {
        const chosen = targetNotif || root.latestNotif;
        if (chosen) {
            Notifications.focusNotificationApp(chosen);
        }
        destroyWithAnimation(false);
    }

    function destroyWithAnimation(left) {
        if (root._closing) return;
        root._closing = true;
        ttlAnim.stop();
        if (root.qmlParent && typeof root.qmlParent.resetDrag === "function") {
            root.qmlParent.resetDrag();
        }
        destroyAnim.goLeft = Boolean(left);
        destroyAnim.restart();
    }

    function toggleExpanded() {
        root.expanded = !root.expanded;
    }

    function syncHoverPause(pausedState) {
        if (!root.popup || root._closing) return;
        for (let i = 0; i < root.notifications.length; i++) {
            const n = root.notifications[i];
            if (!n) continue;
            if (pausedState) Notifications.pauseTimeout(n.notificationId);
            else Notifications.resumeTimeout(n.notificationId);
        }
    }

    onLatestNotifChanged: {
        if (root.popup && root.latestNotif && root.latestNotif.timeoutDurationMs > 0) {
            root._ttlProgress = 1.0;
            ttlAnim.duration = Math.max(800, root.latestNotif.remainingMs || root.latestNotif.timeoutDurationMs);
            ttlAnim.restart();
            if (cardHover.hovered) ttlAnim.pause();
        }
    }

    Component.onCompleted: {
        if (root.popup) {
            kineticEnterAnim.restart();
            if (root.latestNotif && root.latestNotif.timeoutDurationMs > 0) {
                ttlAnim.duration = Math.max(800, root.latestNotif.remainingMs || root.latestNotif.timeoutDurationMs);
                ttlAnim.restart();
            }
        }
    }

    // Track hover reliably across the whole toast including child buttons
    HoverHandler {
        id: cardHover
        onHoveredChanged: root.syncHoverPause(hovered)
    }

    // Live TTL bar countdown animation (freezes seamlessly when hovered)
    NumberAnimation {
        id: ttlAnim
        target: root
        property: "_ttlProgress"
        from: 1.0
        to: 0.0
        duration: 7000
        paused: cardHover.hovered
        easing.type: Easing.Linear
    }

    // Dramatic Kinetic Signal-Lock + Dual-Pass Scan Sweep Entrance
    ParallelAnimation {
        id: kineticEnterAnim

        NumberAnimation {
            target: root
            property: "_enterX"
            from: 72
            to: 0
            duration: root._enterDur
            easing.type: Easing.OutExpo
        }
        NumberAnimation {
            target: root
            property: "_enterScale"
            from: 0.89
            to: 1.0
            duration: Math.max(80, Math.round(root._enterDur * (300 / 280)))
            easing.type: Easing.OutBack
            easing.overshoot: 1.25
        }
        NumberAnimation {
            target: root
            property: "_enterOpacity"
            from: 0.0
            to: 1.0
            duration: Math.max(60, Math.round(root._enterDur * (150 / 280)))
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: root
            property: "_bracketSpread"
            from: 20.0
            to: 0.0
            duration: Math.max(80, Math.round(root._enterDur * (320 / 280)))
            easing.type: Easing.OutExpo
        }
        NumberAnimation {
            target: root
            property: "_bracketOpacity"
            from: 0.0
            to: 1.0
            duration: Math.max(60, Math.round(root._enterDur * (140 / 280)))
            easing.type: Easing.OutQuad
        }

        // Cross-scan laser sweeps + signal-lock flicker
        SequentialAnimation {
            ScriptAction { script: root._lockTag = root._scanEnabled ? "SYNC" : (root.isCritical ? "ALERT" : "LOCK"); }
            ParallelAnimation {
                NumberAnimation { target: root; property: "_scanAlpha"; from: 0.0; to: root._scanEnabled ? 1.0 : 0.0; duration: Math.max(40, Math.round(90 * root._animScale)) }
                NumberAnimation { target: root; property: "_scanY"; from: -0.15; to: 1.15; duration: root._scanEnabled ? root._scanDur : 1; easing.type: Easing.InOutCubic }
                NumberAnimation { target: root; property: "_scanX"; from: -0.15; to: 1.18; duration: root._scanEnabled ? Math.max(80, Math.round(root._scanDur * (380 / 420))) : 1; easing.type: Easing.OutQuint }
            }
            ParallelAnimation {
                NumberAnimation { target: root; property: "_scanAlpha"; to: 0.0; duration: Math.max(40, Math.round(root._scanDur * (140 / 420))); easing.type: Easing.OutQuad }
                SequentialAnimation {
                    ScriptAction { script: root._lockTag = root.isCritical ? "ALERT" : "LOCK"; }
                    NumberAnimation { target: root; property: "_flickerAlpha"; to: root._scanEnabled ? 0.42 : 1.0; duration: root._scanEnabled ? Math.max(20, Math.round(42 * root._animScale)) : 1 }
                    NumberAnimation { target: root; property: "_flickerAlpha"; to: 1.0; duration: root._scanEnabled ? Math.max(20, Math.round(48 * root._animScale)) : 1 }
                    NumberAnimation { target: root; property: "_flickerAlpha"; to: root._scanEnabled ? 0.65 : 1.0; duration: root._scanEnabled ? Math.max(20, Math.round(35 * root._animScale)) : 1 }
                    NumberAnimation { target: root; property: "_flickerAlpha"; to: 1.0; duration: root._scanEnabled ? Math.max(25, Math.round(60 * root._animScale)) : 1 }
                }
            }
        }

        // Telemetry content stagger reveal
        SequentialAnimation {
            PauseAnimation { duration: Math.max(30, Math.round(root._enterDur * (75 / 280))) }
            ParallelAnimation {
                NumberAnimation { target: root; property: "_contentShift"; from: 16; to: 0; duration: Math.max(60, Math.round(root._enterDur * (240 / 280))); easing.type: Easing.OutCubic }
                NumberAnimation { target: root; property: "_contentOpacity"; from: 0.0; to: 1.0; duration: Math.max(60, Math.round(root._enterDur * (210 / 280))); easing.type: Easing.OutQuad }
            }
        }
    }

    // Critical alert periodic pulse + kinetic micro-twitch
    SequentialAnimation {
        running: root.isCritical && !root._closing && root.visible
        loops: Animation.Infinite

        PauseAnimation { duration: 2600 }
        ParallelAnimation {
            SequentialAnimation {
                NumberAnimation { target: root; property: "_flickerAlpha"; to: 0.55; duration: 45 }
                NumberAnimation { target: root; property: "_flickerAlpha"; to: 1.0; duration: 55 }
                NumberAnimation { target: root; property: "_enterX"; to: -3; duration: 35 }
                NumberAnimation { target: root; property: "_enterX"; to: 2; duration: 35 }
                NumberAnimation { target: root; property: "_enterX"; to: 0; duration: 45 }
            }
            ParallelAnimation {
                NumberAnimation { target: root; property: "_scanAlpha"; from: 0.0; to: 0.65; duration: 70 }
                NumberAnimation { target: root; property: "_scanY"; from: -0.1; to: 1.1; duration: 300; easing.type: Easing.OutCubic }
                SequentialAnimation {
                    PauseAnimation { duration: 200 }
                    NumberAnimation { target: root; property: "_scanAlpha"; to: 0.0; duration: 100 }
                }
            }
        }
    }

    // Dismiss / swipe eject animation
    SequentialAnimation {
        id: destroyAnim
        property bool goLeft: false
        running: false

        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "_enterX"
                to: destroyAnim.goLeft ? -(root.width + root.dismissOvershoot) : (root.width + root.dismissOvershoot)
                duration: 210
                easing.type: Easing.InCubic
            }
            NumberAnimation {
                target: root
                property: "_enterScale"
                to: 0.92
                duration: 190
                easing.type: Easing.InQuad
            }
            NumberAnimation {
                target: root
                property: "_enterOpacity"
                to: 0.0
                duration: 170
                easing.type: Easing.InQuad
            }
            NumberAnimation {
                target: root
                property: "_bracketSpread"
                to: 22
                duration: 180
                easing.type: Easing.InQuad
            }
        }

        onFinished: () => {
            const ids = root.notifications.map(n => n?.notificationId).filter(id => id !== undefined && id !== null);
            for (let i = 0; i < ids.length; i++) {
                Notifications.discardNotification(ids[i]);
            }
        }
    }

    Item {
        id: cardStage
        width: parent.width
        implicitHeight: contentCol.implicitHeight + root.padding * 2
        x: root.xOffset + root._enterX
        y: 6
        scale: root._enterScale
        opacity: root._enterOpacity * root._flickerAlpha

        Behavior on x {
            enabled: !dragManager.dragging && !kineticEnterAnim.running && !destroyAnim.running
            NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
        }

        Behavior on implicitHeight {
            id: stageHeightAnim
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

        // Drag / Click / Right-click handler on the card body
        DragManager {
            id: dragManager
            anchors.fill: parent
            anchors.margins: 4
            interactive: !root.expanded
            automaticallyReset: false
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor

            onClicked: mouse => {
                const moved = Math.hypot(dragDiffX, dragDiffY);
                if (moved >= 10) return;
                if (mouse.button === Qt.MiddleButton) {
                    root.destroyWithAnimation(false);
                } else if (mouse.button === Qt.RightButton) {
                    root.toggleExpanded();
                } else if (mouse.button === Qt.LeftButton) {
                    root.focusAndDismiss(root.latestNotif);
                }
            }

            onDraggingChanged: () => {
                if (dragging && root.qmlParent) {
                    root.qmlParent.dragIndex = root.ownIndex;
                }
            }

            onDragDiffXChanged: () => {
                if (root.qmlParent) {
                    root.qmlParent.dragDistance = dragDiffX;
                }
            }

            onDragReleased: (diffX, diffY) => {
                if (Math.abs(diffX) > root.dragConfirmThreshold) {
                    root.destroyWithAnimation(diffX < 0);
                } else {
                    dragManager.resetDrag();
                    if (root.qmlParent) root.qmlParent.resetDrag();
                }
            }
        }

        // GPU-accelerated Chamfered Glass Frame
        Shape {
            id: chamferFrame
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            readonly property real pad: 4
            readonly property real c: 12
            readonly property real fw: Math.max(40, width - pad * 2)
            readonly property real fh: Math.max(40, height - pad * 2)

            // Outer ambient glow halo
            ShapePath {
                strokeWidth: cardHover.hovered || root.isCritical ? 5.0 : 3.5
                strokeColor: ColorUtils.applyAlpha(root.accentColor, cardHover.hovered ? 0.30 : (root.isCritical ? 0.32 : 0.18))
                fillColor: "transparent"
                startX: chamferFrame.pad + chamferFrame.c; startY: chamferFrame.pad
                PathLine { x: chamferFrame.pad + chamferFrame.fw - chamferFrame.c; y: chamferFrame.pad }
                PathLine { x: chamferFrame.pad + chamferFrame.fw; y: chamferFrame.pad + chamferFrame.c }
                PathLine { x: chamferFrame.pad + chamferFrame.fw; y: chamferFrame.pad + chamferFrame.fh - chamferFrame.c }
                PathLine { x: chamferFrame.pad + chamferFrame.fw - chamferFrame.c; y: chamferFrame.pad + chamferFrame.fh }
                PathLine { x: chamferFrame.pad + chamferFrame.c; y: chamferFrame.pad + chamferFrame.fh }
                PathLine { x: chamferFrame.pad; y: chamferFrame.pad + chamferFrame.fh - chamferFrame.c }
                PathLine { x: chamferFrame.pad; y: chamferFrame.pad + chamferFrame.c }
                PathLine { x: chamferFrame.pad + chamferFrame.c; y: chamferFrame.pad }
            }

            // Main obsidian translucent fill + primary chamfer rim
            ShapePath {
                strokeWidth: cardHover.hovered ? 1.6 : 1.3
                strokeColor: ColorUtils.applyAlpha(root.accentColor, cardHover.hovered ? 0.92 : (root.isCritical ? 0.85 : 0.62))
                fillColor: root.frameBgColor
                startX: chamferFrame.pad + chamferFrame.c; startY: chamferFrame.pad
                PathLine { x: chamferFrame.pad + chamferFrame.fw - chamferFrame.c; y: chamferFrame.pad }
                PathLine { x: chamferFrame.pad + chamferFrame.fw; y: chamferFrame.pad + chamferFrame.c }
                PathLine { x: chamferFrame.pad + chamferFrame.fw; y: chamferFrame.pad + chamferFrame.fh - chamferFrame.c }
                PathLine { x: chamferFrame.pad + chamferFrame.fw - chamferFrame.c; y: chamferFrame.pad + chamferFrame.fh }
                PathLine { x: chamferFrame.pad + chamferFrame.c; y: chamferFrame.pad + chamferFrame.fh }
                PathLine { x: chamferFrame.pad; y: chamferFrame.pad + chamferFrame.fh - chamferFrame.c }
                PathLine { x: chamferFrame.pad; y: chamferFrame.pad + chamferFrame.c }
                PathLine { x: chamferFrame.pad + chamferFrame.c; y: chamferFrame.pad }
            }

            // Subtle inset top specular glass sheen line
            ShapePath {
                strokeWidth: 1.0
                strokeColor: ColorUtils.applyAlpha("#ffffff", 0.20)
                fillColor: "transparent"
                startX: chamferFrame.pad + chamferFrame.c + 2; startY: chamferFrame.pad + 2
                PathLine { x: chamferFrame.pad + chamferFrame.fw - chamferFrame.c - 2; y: chamferFrame.pad + 2 }
            }
        }

        // Clipped interior overlay for laser scan sweeps + bottom TTL bar
        Item {
            id: fxClipHost
            anchors.fill: parent
            anchors.margins: 5
            clip: true

            // Top specular ambient gradient wash
            Rectangle {
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                }
                height: Math.round(parent.height * 0.45)
                gradient: Gradient {
                    GradientStop { position: 0.0; color: ColorUtils.applyAlpha(root.accentColor, 0.11) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }

            // Horizontal sweeping scan beam + phosphor glow halo
            Item {
                visible: root._scanAlpha > 0.01
                opacity: root._scanAlpha
                width: parent.width
                height: 30
                y: root._scanY * parent.height - height * 0.5

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 0.5; color: ColorUtils.applyAlpha(root.accentColor, 0.24) }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width
                    height: 2
                    color: root.accentColor
                }
            }

            // Vertical slicing photon blade
            Item {
                visible: root._scanAlpha > 0.01
                opacity: root._scanAlpha * 0.9
                width: 40
                height: parent.height
                x: root._scanX * parent.width - width * 0.5

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 0.5; color: ColorUtils.applyAlpha(root.secondaryAccent, 0.26) }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 2
                    height: parent.height
                    color: root.secondaryAccent
                }
            }

            // Bottom TTL Countdown Laser Progress Bar (pauses smoothly on hover)
            Item {
                visible: root.hasTimedNotif
                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                    leftMargin: 10
                    rightMargin: 10
                    bottomMargin: 1
                }
                height: 3

                Rectangle {
                    anchors.fill: parent
                    radius: 1.5
                    color: ColorUtils.applyAlpha(root.accentColor, 0.14)
                }

                Rectangle {
                    id: ttlFillBar
                    height: parent.height
                    width: Math.max(0, parent.width * root._ttlProgress)
                    radius: 1.5
                    color: cardHover.hovered ? Appearance.semantic.warning : root.accentColor

                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width > 4 ? 6 : 0
                        height: 5
                        radius: 2.5
                        color: Appearance.semantic.textPrimary
                        opacity: cardHover.hovered ? 0.45 : 0.90
                    }
                }
            }
        }

        // Four Kinetic Corner Lock Brackets [ ┌ ┐ └ ┘ ]
        Item {
            id: cornerBrackets
            anchors.fill: parent
            opacity: root._bracketOpacity
            readonly property real pad: Math.max(-2, 1 - (cardHover.hovered ? 2 : 0)) + root._bracketSpread
            readonly property real armLen: 11
            readonly property color bColor: cardHover.hovered || root.isCritical ? root.accentColor : ColorUtils.applyAlpha(root.accentColor, 0.85)

            // Top-Left ┌
            Rectangle { x: cornerBrackets.pad; y: cornerBrackets.pad; width: cornerBrackets.armLen; height: 2; color: cornerBrackets.bColor }
            Rectangle { x: cornerBrackets.pad; y: cornerBrackets.pad; width: 2; height: cornerBrackets.armLen; color: cornerBrackets.bColor }

            // Top-Right ┐
            Rectangle { x: parent.width - cornerBrackets.pad - cornerBrackets.armLen; y: cornerBrackets.pad; width: cornerBrackets.armLen; height: 2; color: cornerBrackets.bColor }
            Rectangle { x: parent.width - cornerBrackets.pad - 2; y: cornerBrackets.pad; width: 2; height: cornerBrackets.armLen; color: cornerBrackets.bColor }

            // Bottom-Left └
            Rectangle { x: cornerBrackets.pad; y: parent.height - cornerBrackets.pad - 2; width: cornerBrackets.armLen; height: 2; color: cornerBrackets.bColor }
            Rectangle { x: cornerBrackets.pad; y: parent.height - cornerBrackets.pad - cornerBrackets.armLen; width: 2; height: cornerBrackets.armLen; color: cornerBrackets.bColor }

            // Bottom-Right ┘
            Rectangle { x: parent.width - cornerBrackets.pad - cornerBrackets.armLen; y: parent.height - cornerBrackets.pad - 2; width: cornerBrackets.armLen; height: 2; color: cornerBrackets.bColor }
            Rectangle { x: parent.width - cornerBrackets.pad - 2; y: parent.height - cornerBrackets.pad - cornerBrackets.armLen; width: 2; height: cornerBrackets.armLen; color: cornerBrackets.bColor }
        }

        // Foreground HUD Content
        ColumnLayout {
            id: contentCol
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: root.padding + 2
            }
            spacing: 8
            opacity: root._contentOpacity
            transform: Translate { x: root._contentShift }

            // 1. TOP HEADER STRIP: App Tab Pill (icon + app name) + Telemetry Tag + Right Controls
            RowLayout {
                id: headerRow
                Layout.fillWidth: true
                spacing: 6

                // Notification Tab App Chip
                Rectangle {
                    id: appTabChip
                    Layout.preferredHeight: 22
                    Layout.preferredWidth: Math.min(headerRow.width * 0.56, tabChipRow.implicitWidth + 14)
                    radius: 5
                    color: ColorUtils.applyAlpha(root.accentColor, 0.14)
                    border.width: 1
                    border.color: ColorUtils.applyAlpha(root.accentColor, 0.36)

                    RowLayout {
                        id: tabChipRow
                        anchors {
                            fill: parent
                            leftMargin: 6
                            rightMargin: 7
                        }
                        spacing: 5

                        NotificationAppIcon {
                            compactBadgeMode: true
                            emblemSize: 14
                            appIcon: root.latestNotif?.appIcon ?? root.notificationGroup?.appIcon ?? ""
                            appName: root.latestNotif?.appName ?? root.notificationGroup?.appName ?? ""
                            desktopEntry: root.latestNotif?.desktopEntry ?? ""
                            summary: root.latestNotif?.summary ?? ""
                            urgency: root.isCritical ? NotificationUrgency.Critical : NotificationUrgency.Normal
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: String((root.notificationGroup?.appName || root.latestNotif?.appName || "SYSTEM")).toUpperCase()
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: Appearance.semantic.textPrimary
                            elide: Text.ElideRight
                        }
                    }
                }

                // Telemetry Status Pill: PAUSED on hover, CRITICAL if urgent, or signal-lock + timestamp
                Rectangle {
                    Layout.preferredHeight: 20
                    Layout.preferredWidth: telemetryBadgeText.implicitWidth + 10
                    radius: 4
                    color: cardHover.hovered
                        ? ColorUtils.applyAlpha(Appearance.semantic.warning, 0.18)
                        : (root.isCritical ? ColorUtils.applyAlpha(Appearance.semantic.destructive, 0.20) : "transparent")
                    border.width: (cardHover.hovered || root.isCritical) ? 1 : 0
                    border.color: cardHover.hovered ? Appearance.semantic.warning : Appearance.semantic.destructive

                    StyledText {
                        id: telemetryBadgeText
                        anchors.centerIn: parent
                        text: {
                            if (cardHover.hovered && root.hasTimedNotif) return "PAUSED";
                            if (root.isCritical) return "CRITICAL";
                            const ts = NotificationUtils.getFriendlyNotifTimeString(root.notificationGroup?.time);
                            return `${root._lockTag} · ${ts}`;
                        }
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: cardHover.hovered
                            ? Appearance.semantic.warning
                            : (root.isCritical ? Appearance.semantic.destructive : Appearance.semantic.textMuted)
                    }
                }

                Item { Layout.fillWidth: true }

                // Group expand pill (always accessible when grouped or to toggle extra body/actions)
                NotificationGroupExpandButton {
                    count: root.notificationCount
                    expanded: root.expanded
                    accentColor: root.accentColor
                    onClicked: root.toggleExpanded()
                    altAction: () => root.toggleExpanded()
                }

                // Crisp Close button (×)
                Rectangle {
                    id: closePill
                    Layout.preferredWidth: 22
                    Layout.preferredHeight: 22
                    radius: 5
                    color: closeMouse.containsMouse
                        ? ColorUtils.applyAlpha(Appearance.semantic.destructive, 0.24)
                        : ColorUtils.applyAlpha(Appearance.semantic.surfaceSecondary, 0.72)
                    border.width: 1
                    border.color: closeMouse.containsMouse
                        ? Appearance.semantic.destructive
                        : ColorUtils.applyAlpha(root.accentColor, 0.30)

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "close"
                        iconSize: 14
                        color: closeMouse.containsMouse ? Appearance.semantic.destructive : Appearance.semantic.textSecondary
                    }

                    MouseArea {
                        id: closeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.destroyWithAnimation(false)
                    }
                }
            }

            // Subtle header divider
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: ColorUtils.applyAlpha(root.accentColor, 0.18)
            }

            // 2. MAIN CONTENT: Left Chamfered App Emblem + Right Telemetry Message Feed
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                NotificationAppIcon {
                    Layout.alignment: Qt.AlignTop
                    emblemSize: 46
                    image: (!root.multipleNotifications ? (root.latestNotif?.image ?? "") : "")
                    appIcon: root.latestNotif?.appIcon ?? root.notificationGroup?.appIcon ?? ""
                    appName: root.latestNotif?.appName ?? root.notificationGroup?.appName ?? ""
                    desktopEntry: root.latestNotif?.desktopEntry ?? ""
                    summary: root.latestNotif?.summary ?? ""
                    urgency: root.isCritical ? NotificationUrgency.Critical : NotificationUrgency.Normal
                }

                ListView {
                    id: notificationsColumn
                    Layout.fillWidth: true
                    implicitHeight: contentHeight
                    spacing: root.expanded ? 8 : 5
                    interactive: false
                    clip: true

                    model: ScriptModel {
                        values: root.expanded
                            ? root.notifications.slice().reverse()
                            : root.notifications.slice().reverse().slice(0, 2)
                    }

                    delegate: NotificationItem {
                        required property int index
                        required property var modelData
                        width: notificationsColumn.width
                        notificationObject: modelData
                        expanded: root.expanded
                        onlyNotification: root.notificationCount === 1
                        opacity: (!root.expanded && index === 1 && root.notificationCount > 2) ? 0.55 : 1.0
                        onItemActivated: notif => root.focusAndDismiss(notif)
                        onDismissRequested: () => root.destroyWithAnimation(false)
                    }
                }
            }
        }
    }
}
