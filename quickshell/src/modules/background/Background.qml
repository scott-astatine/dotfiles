pragma ComponentBehavior: Bound

import "../../services"
import "../../core"
import "../../services"
import "../../core"
import "../../core"
import "../../core"
import "../../core/functions" as CF
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

import "../../components"
import "../../components/widgetCanvas"
import "./widgets/weather"
import "./widgets/mediaVisualizer"

Variants {
    id: root
    model: Quickshell.screens

    PanelWindow {
        id: bgRoot

        required property var modelData

        // Hide when fullscreen
        property list<HyprlandWorkspace> workspacesForMonitor: Hyprland.workspaces.values.filter(workspace => workspace.monitor && workspace.monitor.name == monitor.name)
        property var activeWorkspaceWithFullscreen: workspacesForMonitor.filter(workspace => ((workspace.toplevels.values.filter(window => window.wayland?.fullscreen)[0] != undefined) && workspace.active))[0]
        visible: GlobalStates.screenLocked || (!(activeWorkspaceWithFullscreen != undefined)) || !Config?.options.background.hideWhenFullscreen

        // Workspaces
        property HyprlandMonitor monitor: Hyprland.monitorFor(modelData)
        property list<var> relevantWindows: HyprlandData.windowList.filter(win => win.monitor == monitor?.id && win.workspace.id >= 0).sort((a, b) => a.workspace.id - b.workspace.id)
        property int firstWorkspaceId: relevantWindows[0]?.workspace.id || 1
        property int lastWorkspaceId: relevantWindows[relevantWindows.length - 1]?.workspace.id || 10
        property int workspaceChunkSize: Config?.options.bar.workspaces.shown ?? 10
        property int totalWorkspaces: Math.ceil(lastWorkspaceId / workspaceChunkSize) * workspaceChunkSize
        // Wallpaper (committed Config + non-mutating live preview override + bundled fallback)
        readonly property string fallbackWallpaperPath: Quickshell.shellPath("assets/default_wallpaper.jpg")
        readonly property string committedWallpaperPath: Config.options.background.wallpaperPath || fallbackWallpaperPath
        readonly property string activeRawPath: (Wallpapers.previewActive && Wallpapers.previewWallpaperPath) ? Wallpapers.previewWallpaperPath : committedWallpaperPath
        property bool wallpaperIsVideo: activeRawPath.endsWith(".mp4") || activeRawPath.endsWith(".webm") || activeRawPath.endsWith(".mkv") || activeRawPath.endsWith(".avi") || activeRawPath.endsWith(".mov")
        readonly property bool committedIsVideo: committedWallpaperPath.endsWith(".mp4") || committedWallpaperPath.endsWith(".webm") || committedWallpaperPath.endsWith(".mkv") || committedWallpaperPath.endsWith(".avi") || committedWallpaperPath.endsWith(".mov")
        readonly property bool videoPlayingUnderneath: !bgRoot.wallpaperSafetyTriggered && !GlobalStates.screenLocked && (
            (Wallpapers.previewActive && Wallpapers.previewIsVideo && Wallpapers.previewVideoPlaying)
            || (!Wallpapers.previewActive && bgRoot.committedIsVideo && Wallpapers.activeVideoPlaying)
        )
        property string wallpaperPath: wallpaperIsVideo
            ? ((Wallpapers.previewActive && Wallpapers.previewThumbnailPath) ? Wallpapers.previewThumbnailPath : (Config.options.background.thumbnailPath || ""))
            : activeRawPath
        property string lastRenderedSource: ""
        property bool wallpaperSafetyTriggered: {
            const enabled = Config.options.workSafety.enable.wallpaper;
            const sensitiveWallpaper = (CF.StringUtils.stringListContainsSubstring(wallpaperPath.toLowerCase(), Config.options.workSafety.triggerCondition.fileKeywords));
            const sensitiveNetwork = (CF.StringUtils.stringListContainsSubstring(Network.networkName.toLowerCase(), Config.options.workSafety.triggerCondition.networkNameKeywords));
            return enabled && sensitiveWallpaper && sensitiveNetwork;
        }
        readonly property real parallaxRation: Config.options.background.parallax.workspaceZoom
        property real minSuitableScale: 1 // Some reasonable init, to be updated
        property real effectiveWallpaperScale: minSuitableScale * parallaxRation
        property int wallpaperWidth: modelData.width // Some reasonable init value, to be updated
        property int wallpaperHeight: modelData.height // Some reasonable init value, to be updated
        property real scaledWallpaperWidth: wallpaperWidth * effectiveWallpaperScale
        property real scaledWallpaperHeight: wallpaperHeight * effectiveWallpaperScale
        property real parallaxTotalPixelsX: Math.max(0, scaledWallpaperWidth - screen.width)
        property real parallaxTotalPixelsY: Math.max(0, scaledWallpaperHeight - screen.height)
        readonly property bool verticalParallax: (Config.options.background.parallax.autoVertical && wallpaperHeight > wallpaperWidth) || Config.options.background.parallax.vertical
        // Colors
        property bool shouldBlur: (GlobalStates.screenLocked && Config.options.lock.blur.enable)
        property color dominantColor: Appearance.colors.colPrimary // Default, to be changed
        property bool dominantColorIsDark: dominantColor.hslLightness < 0.5
        property color colText: {
            if (wallpaperSafetyTriggered)
                return CF.ColorUtils.mix(Appearance.colors.colOnLayer0, Appearance.colors.colPrimary, 0.75);
            return (GlobalStates.screenLocked && shouldBlur) ? Appearance.colors.colOnLayer0 : CF.ColorUtils.colorWithLightness(Appearance.colors.colPrimary, (dominantColorIsDark ? 0.8 : 0.12));
        }
        Behavior on colText {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        // Layer props
        screen: modelData
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: (GlobalStates.screenLocked && !scaleAnim.running) ? WlrLayer.Overlay : WlrLayer.Bottom
        // WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "quickshell:background"
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: {
            if (!bgRoot.wallpaperSafetyTriggered || bgRoot.wallpaperIsVideo)
                return "transparent";
            return CF.ColorUtils.mix(Appearance.colors.colLayer0, Appearance.colors.colPrimary, 0.75);
        }
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        property real reloadToken: Date.now()

        Connections {
            target: Wallpapers
            function onChanged() {
                bgRoot.reloadToken = Date.now();
                bgRoot.updateZoomScale();
            }
        }

        onWallpaperPathChanged: {
            bgRoot.reloadToken = Date.now();
            bgRoot.updateZoomScale();
        }

        // Wallpaper zoom scale
        function updateZoomScale() {
            if (!bgRoot.wallpaperPath) return;
            getWallpaperSizeProc.path = bgRoot.wallpaperPath;
            getWallpaperSizeProc.running = true;
        }
        Process {
            id: getWallpaperSizeProc
            property string path: bgRoot.wallpaperPath
            command: ["magick", "identify", "-format", "%w %h", path]
            stdout: StdioCollector {
                id: wallpaperSizeOutputCollector
                onStreamFinished: {
                    const output = wallpaperSizeOutputCollector.text;
                    const [width, height] = output.split(" ").map(Number);
                    if (!Number.isFinite(width) || !Number.isFinite(height) || width <= 0 || height <= 0)
                        return;
                    const [screenWidth, screenHeight] = [bgRoot.screen.width, bgRoot.screen.height];
                    bgRoot.wallpaperWidth = width;
                    bgRoot.wallpaperHeight = height;
                    bgRoot.minSuitableScale = Math.max(screenWidth / width, screenHeight / height);
                }
            }
        }

        property string activeWallpaperSource: bgRoot.wallpaperSafetyTriggered ? "" : (bgRoot.wallpaperPath ? (bgRoot.wallpaperPath.startsWith("file://") ? `${bgRoot.wallpaperPath}?v=${bgRoot.reloadToken}` : `file://${bgRoot.wallpaperPath}?v=${bgRoot.reloadToken}`) : `file://${bgRoot.fallbackWallpaperPath}`)

        onActiveWallpaperSourceChanged: {
            prevWallpaper.source = bgRoot.lastRenderedSource || "";
            prevWallpaper.opacity = bgRoot.lastRenderedSource ? 1.0 : 0.0;
            wallpaper.scale = 1.06;
            wallpaper.opacity = 0;
            wallpaper.source = activeWallpaperSource;
            bgRoot.lastRenderedSource = activeWallpaperSource;
        }

        Item {
            anchors.fill: parent

            // Previous Wallpaper layer for crossfade
            Image {
                id: prevWallpaper
                visible: opacity > 0 && String(source) !== "" && !blurLoader.active && !bgRoot.videoPlayingUnderneath
                opacity: 0
                cache: false
                smooth: true
                fillMode: Image.PreserveAspectCrop
                source: ""
                x: wallpaper.x
                y: wallpaper.y
                width: wallpaper.width
                height: wallpaper.height
                Behavior on opacity {
                    NumberAnimation {
                        duration: 650
                        easing.type: Easing.OutCubic
                    }
                }
            }

            // Main Wallpaper layer with scale & crossfade zoom-out animation
            StyledImage {
                id: wallpaper
                visible: opacity > 0 && !blurLoader.active && !bgRoot.videoPlayingUnderneath
                opacity: 0
                scale: 1.0
                cache: false
                smooth: true

                property int workspaceIndex: (bgRoot.monitor.activeWorkspace?.id ?? 1) - 1
                property real middleFraction: 0.5
                property real fraction: {
                    if (bgRoot.totalWorkspaces <= 1) {
                        return middleFraction;
                    }
                    return Math.max(0, Math.min(1, workspaceIndex / (bgRoot.totalWorkspaces - 1)));
                }

                property real usedFractionX: {
                    let usedFraction = middleFraction;
                    if (Config.options.background.parallax.enableWorkspace && !bgRoot.verticalParallax) {
                        usedFraction = fraction;
                    }
                    if (Config.options.background.parallax.enableSidebar) {
                        let sidebarFraction = bgRoot.parallaxRation / bgRoot.workspaceChunkSize / 2;
                        usedFraction += (sidebarFraction * GlobalStates.sidebarRightOpen - sidebarFraction * GlobalStates.sidebarLeftOpen);
                    }
                    return Math.max(0, Math.min(1, usedFraction));
                }
                property real usedFractionY: {
                    let usedFraction = middleFraction;
                    if (Config.options.background.parallax.enableWorkspace && bgRoot.verticalParallax) {
                        usedFraction = fraction;
                    }
                    return Math.max(0, Math.min(1, usedFraction));
                }

                x: {
                    if (bgRoot.screen.width > width) {
                        return (bgRoot.screen.width - width) / 2;
                    }
                    return -bgRoot.parallaxTotalPixelsX * usedFractionX;
                }
                y: {
                    if (bgRoot.screen.height > height) {
                        return (bgRoot.screen.height - height) / 2;
                    }
                    return -bgRoot.parallaxTotalPixelsY * usedFractionY;
                }

                fillMode: Image.PreserveAspectCrop

                onStatusChanged: {
                    if (status === Image.Ready) {
                        wallpaper.opacity = 1.0;
                        wallpaper.scale = 1.0;
                        prevWallpaper.opacity = 0.0;
                    } else if (status === Image.Error && !String(wallpaper.source).includes("default_wallpaper.jpg")) {
                        const fb = `file://${bgRoot.fallbackWallpaperPath}`;
                        wallpaper.source = fb;
                        bgRoot.lastRenderedSource = fb;
                        getWallpaperSizeProc.path = bgRoot.fallbackWallpaperPath;
                        getWallpaperSizeProc.running = true;
                    }
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: 650
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: 650
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on x {
                    NumberAnimation {
                        duration: 600
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on y {
                    NumberAnimation {
                        duration: 600
                        easing.type: Easing.OutCubic
                    }
                }
                width: bgRoot.scaledWallpaperWidth
                height: bgRoot.scaledWallpaperHeight
            }

            Loader {
                id: blurLoader
                active: Config.options.lock.blur.enable && (GlobalStates.screenLocked || scaleAnim.running)
                anchors.fill: wallpaper
                scale: GlobalStates.screenLocked ? Config.options.lock.blur.extraZoom : 1
                Behavior on scale {
                    NumberAnimation {
                        id: scaleAnim
                        duration: 400
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
                    }
                }
                sourceComponent: GaussianBlur {
                    source: wallpaper
                    radius: GlobalStates.screenLocked ? Config.options.lock.blur.radius : 0
                    samples: radius * 2 + 1

                    Rectangle {
                        opacity: GlobalStates.screenLocked ? 1 : 0
                        anchors.fill: parent
                        color: CF.ColorUtils.transparentize(Appearance.colors.colLayer0, 0.7)
                    }
                }
            }

            WidgetCanvas {
                id: widgetCanvas
                width: parent.width
                height: parent.height
                readonly property real parallaxFactor: {
                    var f = Config.options.background.parallax.widgetsFactor;
                    return f / bgRoot.parallaxRation;
                }
                readonly property real baseWallpaperOffsetX: (bgRoot.screen.width - wallpaper.width) / 2
                readonly property real baseWallpaperOffsetY: (bgRoot.screen.height - wallpaper.height) / 2
                readonly property real wallpaperTotalOffsetX: wallpaper.x - baseWallpaperOffsetX
                readonly property real wallpaperTotalOffsetY: wallpaper.y - baseWallpaperOffsetY
                readonly property bool locked: GlobalStates.screenLocked
                x: wallpaperTotalOffsetX * parallaxFactor * !locked
                y: wallpaperTotalOffsetY * parallaxFactor * !locked

                transitions: Transition {
                    PropertyAnimation {
                        properties: "width,height"
                        duration: Appearance.animation.elementMove.duration
                        easing.type: Appearance.animation.elementMove.type
                        easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                    }
                    AnchorAnimation {
                        duration: Appearance.animation.elementMove.duration
                        easing.type: Appearance.animation.elementMove.type
                        easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                    }
                }

                FadeLoader {
                    shown: Config.options.background.widgets.weather.enable
                    sourceComponent: WeatherWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                    }
                }

                //FadeLoader {
                //    shown: Config.options.background.widgets.mediaVisualizer?.enable ?? false
                //    sourceComponent: MediaVisualizerWidget {
                //        screenWidth: bgRoot.screen.width
                //        screenHeight: bgRoot.screen.height
                //        scaledScreenWidth: bgRoot.screen.width
                //        scaledScreenHeight: bgRoot.screen.height
                //        wallpaperScale: 1
                //    }
                //}
            }
        }
    }
}
