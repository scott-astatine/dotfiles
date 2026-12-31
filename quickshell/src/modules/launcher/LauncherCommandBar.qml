pragma ComponentBehavior: Bound

import "../../core"
import "../../core/functions"
import "../../components"
import "../../services"
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell

/**
 * Center Avionics Command Visor:
 *   - Left glowing hollowed vector Arch crest
 *   - Horizontally-expanding chamfered search input with REGION SEARCH & WS ARC toggle
 *   - Tumbler-animated Mode Pill strip (`Tab` cycles modes cleanly)
 */
ColumnLayout {
    id: root

    required property var theme
    property string searchingText: ""
    property real visorExpand: 1.0  // 0.1 -> 1.0 OutExpo width expand
    property real tumblerOpen: 1.0  // 0 -> 1 flips mode pills 90deg -> 0deg

    signal queryEdited(string text)
    signal moveSelection(int delta)
    signal cycleMode(int step)
    signal selectMode(string mode)
    signal submitCurrent()
    signal triggerSelectedAction(int idx)
    signal closeRequested()
    signal regionSearchRequested()
    signal frequencyHop()

    function focusInput() {
        searchInput.forceActiveFocus();
    }

    function setInputText(text) {
        if (searchInput.text !== text) {
            searchInput.text = text;
        }
        searchInput.cursorPosition = searchInput.text.length;
    }

    function appendTypedText(ch) {
        searchInput.forceActiveFocus();
        const pos = searchInput.cursorPosition;
        const t = searchInput.text;
        searchInput.text = t.slice(0, pos) + ch + t.slice(pos);
        searchInput.cursorPosition = pos + ch.length;
    }

    readonly property var modeDefs: [
        { id: "apps", label: "APPS", hint: "(default)", icon: "apps" },
        { id: "math", label: "# MATH", hint: "=", icon: "calculate" },
        { id: "shell", label: "SHELL", hint: "$", icon: "terminal" },
        { id: "emojis", label: "EMOJI", hint: ":", icon: "add_reaction" },
        { id: "actions", label: "ACTIONS", hint: "/", icon: "settings_suggest" },
        { id: "web", label: "WEB", hint: "?", icon: "travel_explore" }
    ]

    spacing: 10

    // Main Command Visor Row (Arch Emblem + Chamfered Search Bar + [Tab] Keycap)
    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        spacing: 14

        // Glowing Hollowed Vector Arch Crest
        Item {
            Layout.preferredWidth: 52
            Layout.preferredHeight: 52
            Layout.alignment: Qt.AlignVCenter
            opacity: root.visorExpand

            Shape {
                width: 214
                height: 214
                transformOrigin: Item.TopLeft
                scale: 52 / 214
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: ColorUtils.applyAlpha(root.theme.accent, 0.34)
                    strokeWidth: 20
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    PathSvg {
                        path: "M 106.917,11.651 C 98.46,32.385 93.359,45.948 83.943,66.066 C 89.716,72.186 96.802,79.312 108.31,87.361 C 95.938,82.27 87.499,77.158 81.192,71.854 C 69.141,97 50.262,132.818 11.949,201.659 C 42.062,184.274 65.404,173.556 87.159,169.467 C 86.225,165.449 85.694,161.103 85.73,156.568 L 85.765,155.604 C 86.243,136.311 96.279,121.475 108.168,122.483 C 120.056,123.49 129.297,139.956 128.819,159.248 C 128.729,162.878 128.32,166.371 127.604,169.61 C 149.123,173.819 172.216,184.509 201.921,201.659 C 196.064,190.875 190.836,181.154 185.843,171.896 C 177.979,165.801 169.776,157.868 153.043,149.28 C 164.544,152.268 172.779,155.716 179.197,159.57 C 128.435,65.06 124.325,52.501 106.917,11.651 Z"
                    }
                }
                ShapePath {
                    fillColor: ColorUtils.applyAlpha(root.theme.accent, 0.12)
                    strokeColor: root.theme.accentBright
                    strokeWidth: 9
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    PathSvg {
                        path: "M 106.917,11.651 C 98.46,32.385 93.359,45.948 83.943,66.066 C 89.716,72.186 96.802,79.312 108.31,87.361 C 95.938,82.27 87.499,77.158 81.192,71.854 C 69.141,97 50.262,132.818 11.949,201.659 C 42.062,184.274 65.404,173.556 87.159,169.467 C 86.225,165.449 85.694,161.103 85.73,156.568 L 85.765,155.604 C 86.243,136.311 96.279,121.475 108.168,122.483 C 120.056,123.49 129.297,139.956 128.819,159.248 C 128.729,162.878 128.32,166.371 127.604,169.61 C 149.123,173.819 172.216,184.509 201.921,201.659 C 196.064,190.875 190.836,181.154 185.843,171.896 C 177.979,165.801 169.776,157.868 153.043,149.28 C 164.544,152.268 172.779,155.716 179.197,159.57 C 128.435,65.06 124.325,52.501 106.917,11.651 Z"
                    }
                }
            }
        }

        // Chamfered Search Bar Ribbon (expands horizontally from center during boot)
        Item {
            id: visorFrame
            Layout.preferredWidth: 740
            Layout.preferredHeight: 54
            Layout.alignment: Qt.AlignVCenter

            transform: Scale {
                origin.x: visorFrame.width * 0.5
                origin.y: visorFrame.height * 0.5
                xScale: Math.max(0.08, root.visorExpand)
                yScale: 1.0
            }

            Canvas {
                anchors.fill: parent
                antialiasing: true
                readonly property color bg: root.theme.panelBg
                readonly property color bd: root.theme.borderStrong
                onBgChanged: requestPaint()
                onBdChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()

                onPaint: {
                    const ctx = getContext("2d");
                    const w = width;
                    const h = height;
                    ctx.clearRect(0, 0, w, h);
                    if (w < 20 || h < 10) return;

                    const c = 10;
                    const p = 1.5;

                    function trace() {
                        ctx.beginPath();
                        ctx.moveTo(p + c, p);
                        ctx.lineTo(w - p - c, p);
                        ctx.lineTo(w - p, p + c);
                        ctx.lineTo(w - p, h - p - c);
                        ctx.lineTo(w - p - c, h - p);
                        ctx.lineTo(p + c, h - p);
                        ctx.lineTo(p, h - p - c);
                        ctx.lineTo(p, p + c);
                        ctx.closePath();
                    }

                    // Outer soft neon glow
                    ctx.save();
                    trace();
                    ctx.strokeStyle = ColorUtils.applyAlpha(root.theme.accent, 0.28);
                    ctx.lineWidth = 4.5;
                    ctx.stroke();
                    ctx.restore();

                    // Smoked backdrop + specular sheen
                    ctx.save();
                    trace();
                    ctx.fillStyle = bg;
                    ctx.fill();
                    const sheen = ctx.createLinearGradient(0, 0, 0, h);
                    sheen.addColorStop(0.0, Qt.rgba(1.0, 1.0, 1.0, 0.08));
                    sheen.addColorStop(0.5, "transparent");
                    sheen.addColorStop(1.0, ColorUtils.applyAlpha(root.theme.accent, 0.10));
                    ctx.fillStyle = sheen;
                    ctx.fill();
                    ctx.restore();

                    // Crisp glowing perimeter border
                    trace();
                    ctx.strokeStyle = bd;
                    ctx.lineWidth = 1.5;
                    ctx.stroke();
                }
            }

            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: 18
                    rightMargin: 14
                }
                spacing: 10

                // Mode Glyph
                MaterialSymbol {
                    text: {
                        switch (LauncherSearch.activeMode) {
                        case "math": return "calculate";
                        case "shell": return "terminal";
                        case "emojis": return "add_reaction";
                        case "actions": return "settings_suggest";
                        case "web": return "travel_explore";
                        default: return "center_focus_strong";
                        }
                    }
                    iconSize: 20
                    color: root.theme.accentBright
                    Layout.alignment: Qt.AlignVCenter
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 22
                    color: root.theme.dividerColor
                    Layout.alignment: Qt.AlignVCenter
                }

                // Tactical optical search reticle (replaces `Q >`)
                SearchReticleIcon {
                    size: 20
                    accentColor: root.theme.accentBright
                    glowColor: root.theme.accent
                    active: searchInput.activeFocus || searchInput.text.length > 0
                    Layout.alignment: Qt.AlignVCenter
                }

                // Native Crisp Search Input
                TextInput {
                    id: searchInput
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    font.family: root.theme.uiFont
                    font.pixelSize: 18
                    font.weight: Font.Medium
                    color: root.theme.textPrimary
                    selectionColor: root.theme.accent
                    selectedTextColor: root.theme.accentFg
                    clip: true
                    focus: true

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        visible: searchInput.text.length === 0
                        text: Translation.tr("Search apps, calculate, run command...")
                        font: searchInput.font
                        color: root.theme.textMuted
                    }

                    onTextEdited: root.queryEdited(text)

                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Escape) {
                            root.closeRequested();
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Tab) {
                            root.cycleMode(1);
                            root.frequencyHop();
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Backtab) {
                            root.cycleMode(-1);
                            root.frequencyHop();
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Down || ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_N)) {
                            root.moveSelection(1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Up || ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_P)) {
                            root.moveSelection(-1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            root.submitCurrent();
                            event.accepted = true;
                        } else if (event.key === Qt.Key_F1) {
                            root.triggerSelectedAction(0);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_F2) {
                            root.triggerSelectedAction(1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_F3) {
                            root.triggerSelectedAction(2);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_F4) {
                            root.triggerSelectedAction(3);
                            event.accepted = true;
                        }
                    }
                }

                // Inline WS ARC Toggle Pill (persisted to Config.options.overview.enable)
                Rectangle {
                    id: wsToggleBtn
                    Layout.preferredWidth: wsBtnRow.implicitWidth + 14
                    Layout.preferredHeight: 28
                    Layout.alignment: Qt.AlignVCenter
                    radius: 5
                    color: Config.options.overview.enable
                        ? ColorUtils.applyAlpha(root.theme.accent, 0.22)
                        : (wsToggleMouse.containsMouse ? root.theme.chipHoverBg : root.theme.chipBg)
                    border.width: 1
                    border.color: Config.options.overview.enable ? root.theme.accentBright : root.theme.borderSoft

                    Row {
                        id: wsBtnRow
                        anchors.centerIn: parent
                        spacing: 5
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "space_dashboard"
                            iconSize: 14
                            color: Config.options.overview.enable ? root.theme.accentBright : root.theme.textSecondary
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "WS ARC"
                            font.family: root.theme.monoFont
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: Config.options.overview.enable ? root.theme.accentBright : root.theme.textSecondary
                        }
                    }
                    MouseArea {
                        id: wsToggleMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Config.options.overview.enable = !Config.options.overview.enable;
                            root.focusInput();
                        }
                    }
                }

                // REGION SEARCH Button
                Rectangle {
                    Layout.preferredWidth: regionBtnRow.implicitWidth + 16
                    Layout.preferredHeight: 28
                    Layout.alignment: Qt.AlignVCenter
                    radius: 5
                    color: regionMouse.containsMouse ? root.theme.chipHoverBg : root.theme.chipBg
                    border.width: 1
                    border.color: regionMouse.containsMouse ? root.theme.accentBright : root.theme.borderSoft

                    Row {
                        id: regionBtnRow
                        anchors.centerIn: parent
                        spacing: 5
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "image_search"
                            iconSize: 14
                            color: root.theme.accentBright
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "REGION SEARCH"
                            font.family: root.theme.monoFont
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: root.theme.textPrimary
                        }
                    }
                    MouseArea {
                        id: regionMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.regionSearchRequested()
                    }
                }
            }
        }

        // Detached [Tab] Mode Cycle Keycap
        Rectangle {
            Layout.preferredWidth: 50
            Layout.preferredHeight: 38
            Layout.alignment: Qt.AlignVCenter
            radius: 6
            opacity: root.visorExpand
            color: tabMouse.containsMouse ? root.theme.chipHoverBg : root.theme.panelBg
            border.width: 1.2
            border.color: tabMouse.containsMouse ? root.theme.accentBright : root.theme.borderSoft

            Text {
                anchors.centerIn: parent
                text: "Tab"
                font.family: root.theme.monoFont
                font.pixelSize: 13
                font.weight: Font.Bold
                color: tabMouse.containsMouse ? root.theme.accentBright : root.theme.textPrimary
            }
            MouseArea {
                id: tabMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.cycleMode(1);
                    root.frequencyHop();
                    root.focusInput();
                }
            }
        }
    }

    // Avionics Tumbler Mode Pill Strip (no CLIP ; pill — dedicated popup handles Clipboard)
    Row {
        Layout.alignment: Qt.AlignHCenter
        spacing: 8

        Repeater {
            model: root.modeDefs
            delegate: Rectangle {
                id: modeChip
                required property var modelData
                readonly property bool active: LauncherSearch.activeMode === modelData.id

                implicitWidth: chipRow.implicitWidth + 18
                implicitHeight: 28
                radius: 14
                color: active
                    ? root.theme.accent
                    : (chipMouse.containsMouse ? root.theme.chipHoverBg : root.theme.chipBg)
                border.width: 1
                border.color: active ? root.theme.borderBright : root.theme.borderSoft

                transform: Rotation {
                    origin.x: modeChip.width * 0.5
                    origin.y: modeChip.height * 0.5
                    axis { x: 1; y: 0; z: 0 }
                    angle: (1.0 - root.tumblerOpen) * 90.0
                }
                opacity: Math.max(0.0, Math.min(1.0, root.tumblerOpen * 1.4))

                Row {
                    id: chipRow
                    anchors.centerIn: parent
                    spacing: 5
                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: modeChip.modelData.icon
                        iconSize: 14
                        color: modeChip.active ? root.theme.accentFg : root.theme.accent
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: `${modeChip.modelData.label} ${modeChip.modelData.hint}`
                        font.family: root.theme.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: modeChip.active ? root.theme.accentFg : root.theme.textPrimary
                    }
                }

                MouseArea {
                    id: chipMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.selectMode(modeChip.modelData.id);
                        root.frequencyHop();
                        root.focusInput();
                    }
                }
            }
        }
    }
}
