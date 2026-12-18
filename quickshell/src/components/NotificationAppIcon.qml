pragma ComponentBehavior: Bound

import "../core"
import "../core/functions"
import "../services"
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Widgets

/**
 * Chamfered obsidian emblem chamber displaying notification artwork or resolved
 * desktop app icon (appIcon -> desktopEntry -> appName -> crisp glyph fallback),
 * with a corner mini app-icon badge whenever notification image artwork is shown.
 */
Item {
    id: root

    property string appIcon: ""
    property string appName: ""
    property string desktopEntry: ""
    property string summary: ""
    property var urgency: NotificationUrgency.Normal
    property string image: ""
    property real emblemSize: 44
    property bool compactBadgeMode: false

    readonly property bool isUrgent: urgency === NotificationUrgency.Critical
        || String(urgency) === NotificationUrgency.Critical.toString()
        || String(urgency).toLowerCase() === "critical"
    readonly property color rimColor: isUrgent ? Appearance.semantic.destructive : Appearance.semantic.primary

    implicitWidth: emblemSize
    implicitHeight: emblemSize

    readonly property string resolvedIconPath: {
        const directCandidates = [
            root.appIcon,
            root.appIcon ? root.appIcon.toLowerCase() : "",
            root.desktopEntry,
            root.desktopEntry ? root.desktopEntry.toLowerCase() : "",
            root.appName,
            root.appName ? root.appName.toLowerCase() : "",
            root.appName ? root.appName.toLowerCase().replace(/\s+/g, "-") : ""
        ];
        for (let i = 0; i < directCandidates.length; i++) {
            const raw = String(directCandidates[i] || "").trim();
            if (!raw) continue;
            if (raw.startsWith("file://")) return raw;
            if (raw.startsWith("/")) return "file://" + raw;
            const clean = raw.replace(/\.desktop$/i, "");
            if (AppSearch.iconExists(clean)) {
                return Quickshell.iconPath(clean, true);
            }
        }
        const heuristicKeys = [root.desktopEntry, root.appIcon, root.appName].filter(Boolean);
        for (let j = 0; j < heuristicKeys.length; j++) {
            const guessed = AppSearch.guessIcon(String(heuristicKeys[j]));
            if (guessed && guessed !== "image-missing" && guessed !== "application-x-executable" && AppSearch.iconExists(guessed)) {
                return Quickshell.iconPath(guessed, true);
            }
        }
        return "";
    }

    readonly property bool isFileImageIcon: resolvedIconPath.startsWith("file://") || resolvedIconPath.startsWith("/")

    // Chamfered HUD backdrop frame (hidden in compact inline tab mode)
    Shape {
        id: frameShape
        visible: !root.compactBadgeMode
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        readonly property real c: Math.max(5, Math.round(root.emblemSize * 0.18))

        ShapePath {
            strokeWidth: root.isUrgent ? 1.5 : 1.2
            strokeColor: ColorUtils.applyAlpha(root.rimColor, root.isUrgent ? 0.85 : 0.58)
            fillColor: root.isUrgent
                ? ColorUtils.applyAlpha(Appearance.semantic.destructiveContainer, 0.72)
                : ColorUtils.applyAlpha(Appearance.semantic.surfaceSecondary, 0.82)
            startX: frameShape.c; startY: 1
            PathLine { x: frameShape.width - 1; y: 1 }
            PathLine { x: frameShape.width - 1; y: frameShape.height - frameShape.c }
            PathLine { x: frameShape.width - frameShape.c; y: frameShape.height - 1 }
            PathLine { x: 1; y: frameShape.height - 1 }
            PathLine { x: 1; y: frameShape.c }
            PathLine { x: frameShape.c; y: 1 }
        }
    }

    // Main visual slot: Artwork -> App Theme Icon -> Crisp Material Glyph
    Item {
        id: artHost
        anchors.fill: parent
        anchors.margins: root.compactBadgeMode ? 0 : 4

        // 1. Explicit notification artwork / avatar image
        Image {
            id: notifArtwork
            visible: root.image !== "" && !root.compactBadgeMode
            anchors.fill: parent
            source: root.image
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            sourceSize.width: Math.round(root.emblemSize * 2)
            sourceSize.height: Math.round(root.emblemSize * 2)

            layer.enabled: visible
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: notifArtwork.width
                    height: notifArtwork.height
                    radius: 6
                }
            }
        }

        // 2a. Resolved direct file path app icon
        Image {
            id: directAppImage
            visible: (!notifArtwork.visible || root.compactBadgeMode) && root.resolvedIconPath !== "" && root.isFileImageIcon
            anchors.centerIn: parent
            width: Math.round(artHost.width * (root.compactBadgeMode ? 0.92 : 0.86))
            height: width
            fillMode: Image.PreserveAspectFit
            source: root.resolvedIconPath
            asynchronous: true
            smooth: true
        }

        // 2b. Resolved freedesktop icon theme icon
        IconImage {
            id: themeAppIcon
            visible: (!notifArtwork.visible || root.compactBadgeMode) && root.resolvedIconPath !== "" && !root.isFileImageIcon
            anchors.centerIn: parent
            implicitSize: Math.round(artHost.width * (root.compactBadgeMode ? 0.92 : 0.84))
            asynchronous: true
            source: visible ? root.resolvedIconPath : ""
        }

        // 3. Semantic MaterialSymbol fallback when no app icon exists
        MaterialSymbol {
            visible: (!notifArtwork.visible || root.compactBadgeMode) && root.resolvedIconPath === ""
            anchors.centerIn: parent
            text: {
                const defaultIcon = NotificationUtils.findSuitableMaterialSymbol("");
                const guessedIcon = NotificationUtils.findSuitableMaterialSymbol(root.summary || root.appName);
                return (root.isUrgent && guessedIcon === defaultIcon) ? "priority_high" : guessedIcon;
            }
            fill: 1
            iconSize: Math.round(artHost.width * (root.compactBadgeMode ? 0.85 : 0.62))
            color: root.isUrgent ? Appearance.semantic.destructive : Appearance.semantic.primary
        }
    }

    // Mini glowing app emblem badge docked on bottom-right when artwork image is displayed
    Rectangle {
        visible: root.image !== "" && !root.compactBadgeMode && root.resolvedIconPath !== ""
        width: 18
        height: 18
        radius: 5
        anchors {
            right: parent.right
            bottom: parent.bottom
            rightMargin: -3
            bottomMargin: -3
        }
        color: Appearance.semantic.background
        border.width: 1
        border.color: root.rimColor

        IconImage {
            visible: !root.isFileImageIcon
            anchors.centerIn: parent
            implicitSize: 13
            asynchronous: true
            source: visible ? root.resolvedIconPath : ""
        }

        Image {
            visible: root.isFileImageIcon
            anchors.centerIn: parent
            width: 13
            height: 13
            fillMode: Image.PreserveAspectFit
            source: root.resolvedIconPath
            asynchronous: true
        }
    }
}
