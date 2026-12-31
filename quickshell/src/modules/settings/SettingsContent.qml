pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import "../../components"
import "../../services"
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes

/**
 * Cockpit Settings HUD Content wrapped inside VaporTransitionContainer:
 *   - Glowing left chamfered navigation rail with sliding OutQuint indicator
 *   - Live filter bar (supports settings, keybinds, & autostart search)
 *   - Subtle hud_glitch.frag.qsb + kinetic slide transition on tab changes
 */
VaporTransitionContainer {
    id: root

    openDuration: Math.round((Config.options?.appearance?.animations?.panelOpenDuration ?? 680) * (Config.options?.appearance?.animations?.speedScale ?? 1.0))
    closeDuration: Math.round((Config.options?.appearance?.animations?.panelCloseDuration ?? 560) * (Config.options?.appearance?.animations?.speedScale ?? 1.0))
    startDelayMs: 25
    enableRipples: (Config.options?.appearance?.animations?.enabled ?? true) && (Config.options?.appearance?.animations?.panelRipplesEnabled ?? true)
    glowCoreColor: hudTheme.accent
    glowEdgeColor: hudTheme.secondary

    signal launchToolRequested(string targetTool)
    signal dragBegin(real gx, real gy)
    signal dragUpdate(real gx, real gy)

    property int currentTab: 0
    property string filterQuery: ""
    property real _glitchProgress: 0.0
    property int _glitchSeed: 1
    property real _pageOffsetX: 0.0

    readonly property SettingsTheme hudTheme: SettingsTheme {
        id: settingsTheme
    }

    readonly property var tabs: [
        { id: "profile", label: Translation.tr("Profile & Theme"), icon: "tune", shortcut: "1" },
        { id: "shell", label: Translation.tr("Bar & HUDs"), icon: "space_dashboard", shortcut: "2" },
        { id: "animations", label: Translation.tr("Animations"), icon: "animation", shortcut: "3" },
        { id: "system", label: Translation.tr("Audio, Power & Net"), icon: "memory", shortcut: "4" },
        { id: "keybinds", label: Translation.tr("Keybindings"), icon: "keyboard", shortcut: "5" },
        { id: "autostart", label: Translation.tr("Autostart Apps"), icon: "rocket_launch", shortcut: "6" },
        { id: "about", label: Translation.tr("System Info"), icon: "info", shortcut: "7" }
    ]

    function selectTab(idx) {
        const clamped = (idx + tabs.length) % tabs.length;
        if (clamped === root.currentTab) return;
        const dir = clamped > root.currentTab ? 1 : -1;
        root.currentTab = clamped;
        root._glitchSeed = (root._glitchSeed * 19 + 5) % 97 + 1;
        tabSwitchAnim.dirSign = dir;
        tabSwitchAnim.restart();
    }

    function focusSearch() {
        searchField.forceActiveFocus();
        searchField.selectAll();
    }

    HyprConfigReader {
        id: hyprReader
    }

    ParallelAnimation {
        id: tabSwitchAnim
        property int dirSign: 1
        NumberAnimation {
            target: root
            property: "_glitchProgress"
            from: 0.0; to: 1.0
            duration: 130
            easing.type: Easing.Linear
        }
        NumberAnimation {
            target: root
            property: "_pageOffsetX"
            from: 24 * tabSwitchAnim.dirSign
            to: 0.0
            duration: 210
            easing.type: Easing.OutBack
            easing.overshoot: 0.9
        }
        onStopped: root._glitchProgress = 0.0
    }

    onOpenStarted: {
        hyprReader.reload();
        Qt.callLater(() => hudStage.forceActiveFocus());
    }

    SettingsHudPrimitives { id: prim }

    Item {
        id: hudStage
        anchors {
            fill: parent
            margins: 26
        }
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                if (searchField.activeFocus && root.filterQuery !== "") {
                    root.filterQuery = "";
                    searchField.focus = false;
                    hudStage.forceActiveFocus();
                } else {
                    root.dismiss();
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_Tab) {
                root.selectTab(root.currentTab + 1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Backtab) {
                root.selectTab(root.currentTab - 1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Slash || ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_F)) {
                root.focusSearch();
                event.accepted = true;
            } else if (!searchField.activeFocus && event.key >= Qt.Key_1 && event.key <= Qt.Key_7) {
                root.selectTab(event.key - Qt.Key_1);
                event.accepted = true;
            } else if ((event.modifiers & Qt.ControlModifier) && event.key >= Qt.Key_1 && event.key <= Qt.Key_7) {
                root.selectTab(event.key - Qt.Key_1);
                event.accepted = true;
            }
        }

        // Drag Settings smoothly in stationary fullscreen coordinate space
        MouseArea {
            anchors.fill: parent
            z: -1
            onPressed: mouse => {
                const p = mapToItem(null, mouse.x, mouse.y);
                root.dragBegin(p.x, p.y);
            }
            onPositionChanged: mouse => {
                if (pressed) {
                    const p = mapToItem(null, mouse.x, mouse.y);
                    root.dragUpdate(p.x, p.y);
                }
            }
        }

        RowLayout {
            anchors.fill: parent
            spacing: 12

            // ============================================================
            // LEFT GLOWING CHAMFERED NAVIGATION RAIL
            // ============================================================
            SettingsHudPrimitives.HudChamferFrame {
                id: navPane
                Layout.preferredWidth: 236
                Layout.fillHeight: true
                fillColor: root.hudTheme.railBg
                borderColor: root.hudTheme.borderStrong
                borderWidth: 1.4
                chamfer: 12

                ColumnLayout {
                    anchors {
                        fill: parent
                        margins: 14
                    }
                    spacing: 12

                    // Header Emblem + Brand (drag handle for floating window)
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: brandRow.implicitHeight

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            onPressed: mouse => {
                                const p = mapToItem(null, mouse.x, mouse.y);
                                root.dragBegin(p.x, p.y);
                            }
                            onPositionChanged: mouse => {
                                if (pressed) {
                                    const p = mapToItem(null, mouse.x, mouse.y);
                                    root.dragUpdate(p.x, p.y);
                                }
                            }
                        }

                        RowLayout {
                            id: brandRow
                            anchors.fill: parent
                            spacing: 10

                        Item {
                            implicitWidth: 28
                            implicitHeight: 28
                            Shape {
                                width: 214
                                height: 214
                                transformOrigin: Item.TopLeft
                                scale: 28 / 214
                                preferredRendererType: Shape.CurveRenderer

                                ShapePath {
                                    fillColor: "transparent"
                                    strokeColor: ColorUtils.applyAlpha(root.hudTheme.accent, 0.30)
                                    strokeWidth: 20
                                    capStyle: ShapePath.RoundCap
                                    joinStyle: ShapePath.RoundJoin
                                    PathSvg {
                                        path: "M 106.917,11.651 C 98.46,32.385 93.359,45.948 83.943,66.066 C 89.716,72.186 96.802,79.312 108.31,87.361 C 95.938,82.27 87.499,77.158 81.192,71.854 C 69.141,97 50.262,132.818 11.949,201.659 C 42.062,184.274 65.404,173.556 87.159,169.467 C 86.225,165.449 85.694,161.103 85.73,156.568 L 85.765,155.604 C 86.243,136.311 96.279,121.475 108.168,122.483 C 120.056,123.49 129.297,139.956 128.819,159.248 C 128.729,162.878 128.32,166.371 127.604,169.61 C 149.123,173.819 172.216,184.509 201.921,201.659 C 196.064,190.875 190.836,181.154 185.843,171.896 C 177.979,165.801 169.776,157.868 153.043,149.28 C 164.544,152.268 172.779,155.716 179.197,159.57 C 128.435,65.06 124.325,52.501 106.917,11.651 Z"
                                    }
                                }

                                ShapePath {
                                    fillColor: ColorUtils.applyAlpha(root.hudTheme.accent, 0.12)
                                    strokeColor: root.hudTheme.accentBright
                                    strokeWidth: 10
                                    capStyle: ShapePath.RoundCap
                                    joinStyle: ShapePath.RoundJoin
                                    PathSvg {
                                        path: "M 106.917,11.651 C 98.46,32.385 93.359,45.948 83.943,66.066 C 89.716,72.186 96.802,79.312 108.31,87.361 C 95.938,82.27 87.499,77.158 81.192,71.854 C 69.141,97 50.262,132.818 11.949,201.659 C 42.062,184.274 65.404,173.556 87.159,169.467 C 86.225,165.449 85.694,161.103 85.73,156.568 L 85.765,155.604 C 86.243,136.311 96.279,121.475 108.168,122.483 C 120.056,123.49 129.297,139.956 128.819,159.248 C 128.729,162.878 128.32,166.371 127.604,169.61 C 149.123,173.819 172.216,184.509 201.921,201.659 C 196.064,190.875 190.836,181.154 185.843,171.896 C 177.979,165.801 169.776,157.868 153.043,149.28 C 164.544,152.268 172.779,155.716 179.197,159.57 C 128.435,65.06 124.325,52.501 106.917,11.651 Z"
                                    }
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: "CONTROL DECK"
                                font.family: root.hudTheme.monoFont
                                font.pixelSize: 13
                                font.weight: Font.Bold
                                color: root.hudTheme.accentBright
                            }
                            Text {
                                text: (Config.options?.sidebar?.displayName || "").trim() || SystemInfo.username
                                font.family: root.hudTheme.uiFont
                                font.pixelSize: 11
                                color: root.hudTheme.textMuted
                                elide: Text.ElideRight
                            }
                        }
                    }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: root.hudTheme.dividerColor
                    }

                    // Tabs with animated glowing indicator
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        // Sliding glowing edge bar
                        Rectangle {
                            z: 5
                            x: 0
                            y: root.currentTab * 46 + 8
                            width: 3
                            height: 24
                            radius: 1.5
                            color: root.hudTheme.accentBright
                            Behavior on y {
                                NumberAnimation { duration: 180; easing.type: Easing.OutQuint }
                            }
                        }

                        Column {
                            anchors.fill: parent
                            spacing: 6

                            Repeater {
                                model: root.tabs
                                delegate: Rectangle {
                                    id: tabBtn
                                    required property var modelData
                                    required property int index
                                    readonly property bool active: root.currentTab === index

                                    width: parent.width
                                    height: 40
                                    radius: 7
                                    color: active
                                        ? root.hudTheme.cardFocusBg
                                        : (tabHover.containsMouse ? ColorUtils.applyAlpha(root.hudTheme.accent, 0.12) : "transparent")
                                    border.width: active ? 1.2 : 1.0
                                    border.color: active
                                        ? root.hudTheme.accentBright
                                        : (tabHover.containsMouse ? root.hudTheme.borderSoft : "transparent")

                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    MouseArea {
                                        id: tabHover
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.selectTab(tabBtn.index)
                                    }

                                    RowLayout {
                                        anchors {
                                            fill: parent
                                            leftMargin: 12
                                            rightMargin: 10
                                        }
                                        spacing: 10

                                        MaterialSymbol {
                                            text: tabBtn.modelData.icon
                                            iconSize: 17
                                            color: tabBtn.active ? root.hudTheme.accentBright : root.hudTheme.textSecondary
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: tabBtn.modelData.label
                                            elide: Text.ElideRight
                                            font.family: root.hudTheme.uiFont
                                            font.pixelSize: 13
                                            font.weight: tabBtn.active ? Font.Bold : Font.Medium
                                            color: tabBtn.active ? root.hudTheme.textPrimary : root.hudTheme.textSecondary
                                        }

                                        Text {
                                            text: tabBtn.modelData.shortcut
                                            font.family: root.hudTheme.monoFont
                                            font.pixelSize: 10
                                            color: tabBtn.active ? root.hudTheme.accentBright : root.hudTheme.textMuted
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Keybind Legend Footer inside rail
                    Text {
                        Layout.fillWidth: true
                        text: "[ Tab ] Cycle  ·  [ / ] Filter\n[ 1-7 ] Jump   ·  [ Esc ] Close"
                        font.family: root.hudTheme.monoFont
                        font.pixelSize: 10
                        lineHeight: 1.35
                        color: root.hudTheme.textMuted
                    }
                }
            }

            // ============================================================
            // RIGHT CHAMFERED CONTENT WORKSPACE
            // ============================================================
            SettingsHudPrimitives.HudChamferFrame {
                Layout.fillWidth: true
                Layout.fillHeight: true
                fillColor: root.hudTheme.paneBg
                borderColor: root.hudTheme.borderStrong
                borderWidth: 1.4
                chamfer: 12

                ColumnLayout {
                    anchors {
                        fill: parent
                        margins: 16
                    }
                    spacing: 12

                    // Top Search / Filter Ribbon & Window Controls
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        // Live Filter Box
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36
                            radius: 7
                            color: root.hudTheme.chipBg
                            border.width: searchField.activeFocus ? 1.4 : 1.0
                            border.color: searchField.activeFocus ? root.hudTheme.accentBright : root.hudTheme.borderSoft

                            RowLayout {
                                anchors {
                                    fill: parent
                                    leftMargin: 10
                                    rightMargin: 10
                                }
                                spacing: 8

                                MaterialSymbol {
                                    text: "search"
                                    iconSize: 16
                                    color: root.hudTheme.accentBright
                                }

                                TextInput {
                                    id: searchField
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    text: root.filterQuery
                                    font.family: root.hudTheme.uiFont
                                    font.pixelSize: 13
                                    color: root.hudTheme.textPrimary
                                    selectionColor: root.hudTheme.accent
                                    selectedTextColor: root.hudTheme.accentFg
                                    clip: true

                                    Text {
                                        anchors.fill: parent
                                        verticalAlignment: Text.AlignVCenter
                                        visible: searchField.text.length === 0
                                        text: Translation.tr("Filter settings, keybinds, or autostart apps...")
                                        font: searchField.font
                                        color: root.hudTheme.textMuted
                                    }

                                    onTextEdited: root.filterQuery = text

                                    Keys.onPressed: event => {
                                        if (event.key === Qt.Key_Escape) {
                                            if (root.filterQuery !== "") {
                                                root.filterQuery = "";
                                            } else {
                                                searchField.focus = false;
                                                hudStage.forceActiveFocus();
                                            }
                                            event.accepted = true;
                                        } else if (event.key === Qt.Key_Tab) {
                                            root.selectTab(root.currentTab + 1);
                                            event.accepted = true;
                                        } else if (event.key === Qt.Key_Backtab) {
                                            root.selectTab(root.currentTab - 1);
                                            event.accepted = true;
                                        }
                                    }
                                }

                                Text {
                                    visible: root.filterQuery !== ""
                                    text: "CLR"
                                    font.family: root.hudTheme.monoFont
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                    color: root.hudTheme.accentBright
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.filterQuery = ""
                                    }
                                }
                            }
                        }

                        // Dismiss Button
                        Rectangle {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            radius: 7
                            color: closeM.containsMouse ? root.hudTheme.accent : root.hudTheme.chipBg
                            border.width: 1
                            border.color: closeM.containsMouse ? root.hudTheme.borderBright : root.hudTheme.borderSoft

                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "close"
                                iconSize: 17
                                color: closeM.containsMouse ? root.hudTheme.accentFg : root.hudTheme.textPrimary
                            }

                            MouseArea {
                                id: closeM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.dismiss()
                            }
                        }
                    }

                    // Active Tab Viewport with Kinetic Slide + Subtle HUD Glitch Shader
                    Item {
                        id: pageViewport
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        layer.enabled: root._glitchProgress > 0.001 && root._glitchProgress < 0.999
                        layer.smooth: true
                        layer.effect: ShaderEffect {
                            readonly property real progress: root._glitchProgress
                            readonly property real seed: root._glitchSeed
                            readonly property vector2d resolution: Qt.vector2d(Math.max(1, pageViewport.width), Math.max(1, pageViewport.height))
                            readonly property color accentColor: root.hudTheme.accent
                            fragmentShader: Qt.resolvedUrl("../../components/shaders/hud_glitch.frag.qsb")
                        }

                        Item {
                            anchors.fill: parent
                            transform: Translate { x: root._pageOffsetX }

                            SettingsProfilePage {
                                anchors.fill: parent
                                visible: root.currentTab === 0
                                theme: root.hudTheme
                                filterQuery: root.filterQuery
                                onRequestCloseForTool: t => {
                                    root.launchToolRequested(t);
                                    root.dismiss();
                                }
                            }

                            SettingsShellPage {
                                anchors.fill: parent
                                visible: root.currentTab === 1
                                theme: root.hudTheme
                                filterQuery: root.filterQuery
                            }

                            SettingsAnimationsPage {
                                anchors.fill: parent
                                visible: root.currentTab === 2
                                theme: root.hudTheme
                                filterQuery: root.filterQuery
                            }

                            SettingsSystemPage {
                                anchors.fill: parent
                                visible: root.currentTab === 3
                                theme: root.hudTheme
                                filterQuery: root.filterQuery
                            }

                            SettingsKeybindsPage {
                                anchors.fill: parent
                                visible: root.currentTab === 4
                                theme: root.hudTheme
                                reader: hyprReader
                                filterQuery: root.filterQuery
                            }

                            SettingsAutostartPage {
                                anchors.fill: parent
                                visible: root.currentTab === 5
                                theme: root.hudTheme
                                reader: hyprReader
                                filterQuery: root.filterQuery
                            }

                            SettingsAboutPage {
                                anchors.fill: parent
                                visible: root.currentTab === 6
                                theme: root.hudTheme
                                filterQuery: root.filterQuery
                            }
                        }
                    }
                }
            }
        }
    }
}
