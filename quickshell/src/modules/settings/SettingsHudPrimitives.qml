import "../../core"
import "../../core/functions"
import "../../components"
import QtQuick
import QtQuick.Layouts

/**
 * Shared Cockpit HUD UI primitives for the redesigned Settings panel.
 * Houses ChamferBox, SectionCard, Toggle, Slider, Stepper, Segmented, TextInput, ActionRow.
 */
Item {
    id: root
    visible: false

    component HudChamferFrame: Item {
        id: frame
        property color fillColor: "#b00c0e13"
        property color borderColor: "#b0e88d40"
        property real borderWidth: 1.3
        property real chamfer: 10

        Canvas {
            id: c
            anchors.fill: parent
            antialiasing: true
            renderStrategy: Canvas.Cooperative
            readonly property color fc: frame.fillColor
            readonly property color bc: frame.borderColor
            readonly property real bw: frame.borderWidth
            readonly property real ch: frame.chamfer
            onFcChanged: requestPaint()
            onBcChanged: requestPaint()
            onBwChanged: requestPaint()
            onChChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d");
                const w = width;
                const h = height;
                ctx.clearRect(0, 0, w, h);
                if (w < 8 || h < 8) return;
                const pad = Math.max(1.0, bw);
                const cut = Math.max(2, Math.min(ch, Math.min(w, h) * 0.35));
                const l = pad, t = pad, r = w - pad, b = h - pad;
                ctx.beginPath();
                ctx.moveTo(l + cut, t);
                ctx.lineTo(r - cut, t);
                ctx.lineTo(r, t + cut);
                ctx.lineTo(r, b - cut);
                ctx.lineTo(r - cut, b);
                ctx.lineTo(l + cut, b);
                ctx.lineTo(l, b - cut);
                ctx.lineTo(l, t + cut);
                ctx.closePath();
                ctx.fillStyle = fc;
                ctx.fill();
                ctx.strokeStyle = bc;
                ctx.lineWidth = bw;
                ctx.stroke();
            }
        }
    }

    component HudSectionCard: Rectangle {
        id: secCard
        required property var theme
        property string title: ""
        property string icon: ""
        property string badge: ""
        default property alias bodyData: innerCol.data

        Layout.fillWidth: true
        implicitHeight: secLayout.implicitHeight + 24
        radius: 8
        color: secCard.theme.cardBg
        border.width: 1
        border.color: secCard.theme.borderSoft

        ColumnLayout {
            id: secLayout
            anchors {
                fill: parent
                margins: 12
            }
            spacing: 10

            RowLayout {
                visible: secCard.title !== ""
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 3
                    Layout.preferredHeight: 16
                    radius: 1.5
                    color: secCard.theme.accentBright
                }

                MaterialSymbol {
                    visible: secCard.icon !== ""
                    text: secCard.icon
                    iconSize: 16
                    color: secCard.theme.accentBright
                }

                Text {
                    text: secCard.title.toUpperCase()
                    font.family: secCard.theme.monoFont
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: secCard.theme.accentBright
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    visible: secCard.badge !== ""
                    implicitWidth: secBadgeTxt.implicitWidth + 12
                    implicitHeight: 18
                    radius: 4
                    color: secCard.theme.chipBg
                    border.width: 1
                    border.color: secCard.theme.borderSoft
                    Text {
                        id: secBadgeTxt
                        anchors.centerIn: parent
                        text: secCard.badge
                        font.family: secCard.theme.monoFont
                        font.pixelSize: 10
                        color: secCard.theme.textSecondary
                    }
                }
            }

            Rectangle {
                visible: secCard.title !== ""
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: secCard.theme.dividerColor
            }

            ColumnLayout {
                id: innerCol
                Layout.fillWidth: true
                spacing: 10
            }
        }
    }

    component HudToggleRow: Rectangle {
        id: togRow
        required property var theme
        property string label: ""
        property string description: ""
        property bool checked: false
        signal toggled(bool newValue)

        Layout.fillWidth: true
        implicitHeight: Math.max(42, togTxtCol.implicitHeight + 14)
        radius: 6
        color: togMouse.containsMouse ? ColorUtils.applyAlpha(theme.accent, 0.09) : "transparent"
        border.width: 1
        border.color: togMouse.containsMouse ? theme.borderSoft : "transparent"

        MouseArea {
            id: togMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: togRow.toggled(!togRow.checked)
        }

        RowLayout {
            anchors {
                fill: parent
                leftMargin: 8
                rightMargin: 8
            }
            spacing: 12

            ColumnLayout {
                id: togTxtCol
                Layout.fillWidth: true
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    text: togRow.label
                    wrapMode: Text.WordWrap
                    font.family: togRow.theme.uiFont
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: togRow.theme.textPrimary
                }
                Text {
                    visible: togRow.description !== ""
                    Layout.fillWidth: true
                    text: togRow.description
                    wrapMode: Text.WordWrap
                    font.family: togRow.theme.uiFont
                    font.pixelSize: 11
                    color: togRow.theme.textMuted
                }
            }

            // Sleek HUD pill switch
            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 42
                implicitHeight: 22
                radius: 11
                color: togRow.checked
                    ? ColorUtils.applyAlpha(togRow.theme.accent, 0.34)
                    : togRow.theme.chipBg
                border.width: 1.2
                border.color: togRow.checked ? togRow.theme.accentBright : togRow.theme.borderSoft

                Behavior on color { ColorAnimation { duration: 130 } }
                Behavior on border.color { ColorAnimation { duration: 130 } }

                Rectangle {
                    y: 3
                    x: togRow.checked ? parent.width - width - 3 : 3
                    width: 16
                    height: 16
                    radius: 8
                    color: togRow.checked ? togRow.theme.accentBright : togRow.theme.textMuted

                    Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 130 } }
                }
            }
        }
    }

    component HudSliderRow: ColumnLayout {
        id: sldRow
        required property var theme
        property string label: ""
        property real from: 0
        property real to: 100
        property real value: 50
        property real stepSize: 1
        property string suffix: ""
        signal moved(real newValue)

        Layout.fillWidth: true
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: sldRow.label
                font.family: sldRow.theme.uiFont
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: sldRow.theme.textPrimary
            }
            Rectangle {
                implicitWidth: valBadgeTxt.implicitWidth + 12
                implicitHeight: 20
                radius: 4
                color: sldRow.theme.chipBg
                border.width: 1
                border.color: sldRow.theme.borderSoft
                Text {
                    id: valBadgeTxt
                    anchors.centerIn: parent
                    text: `${Math.round(sldRow.value * 100) / 100}${sldRow.suffix}`
                    font.family: sldRow.theme.monoFont
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: sldRow.theme.accentBright
                }
            }
        }

        Item {
            id: trackHost
            Layout.fillWidth: true
            Layout.preferredHeight: 22

            readonly property real ratio: sldRow.to > sldRow.from
                ? Math.max(0, Math.min(1, (sldRow.value - sldRow.from) / (sldRow.to - sldRow.from)))
                : 0

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 6
                radius: 3
                color: sldRow.theme.chipBg
                border.width: 1
                border.color: sldRow.theme.borderSoft

                Rectangle {
                    width: Math.max(0, parent.width * trackHost.ratio)
                    height: parent.height
                    radius: 3
                    color: sldRow.theme.accent
                }
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, Math.min(parent.width - width, parent.width * trackHost.ratio - width * 0.5))
                width: 14
                height: 14
                radius: 7
                color: sldRow.theme.accentBright
                border.width: 1.5
                border.color: "#ffffff"
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                function applyX(mx) {
                    const r = Math.max(0, Math.min(1, mx / Math.max(1, width)));
                    let v = sldRow.from + r * (sldRow.to - sldRow.from);
                    if (sldRow.stepSize > 0)
                        v = Math.round(v / sldRow.stepSize) * sldRow.stepSize;
                    v = Math.max(sldRow.from, Math.min(sldRow.to, v));
                    sldRow.moved(v);
                }
                onPressed: mouse => applyX(mouse.x)
                onPositionChanged: mouse => { if (pressed) applyX(mouse.x); }
            }
        }
    }

    component HudSpinRow: RowLayout {
        id: spinRow
        required property var theme
        property string label: ""
        property string description: ""
        property real from: 0
        property real to: 1000
        property real stepSize: 1
        property real value: 0
        property string suffix: ""
        signal modified(real newValue)

        Layout.fillWidth: true
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Text {
                Layout.fillWidth: true
                text: spinRow.label
                font.family: spinRow.theme.uiFont
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: spinRow.theme.textPrimary
            }
            Text {
                visible: spinRow.description !== ""
                Layout.fillWidth: true
                text: spinRow.description
                wrapMode: Text.WordWrap
                font.family: spinRow.theme.uiFont
                font.pixelSize: 11
                color: spinRow.theme.textMuted
            }
        }

        Row {
            Layout.alignment: Qt.AlignVCenter
            spacing: 4

            Rectangle {
                implicitWidth: 26
                implicitHeight: 26
                radius: 5
                color: minusM.containsMouse ? spinRow.theme.accent : spinRow.theme.chipBg
                border.width: 1
                border.color: spinRow.theme.borderSoft
                Text {
                    anchors.centerIn: parent
                    text: "−"
                    font.family: spinRow.theme.monoFont
                    font.pixelSize: 14
                    font.weight: Font.Bold
                    color: minusM.containsMouse ? spinRow.theme.accentFg : spinRow.theme.textPrimary
                }
                MouseArea {
                    id: minusM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: spinRow.modified(Math.max(spinRow.from, spinRow.value - spinRow.stepSize))
                }
            }

            Rectangle {
                implicitWidth: Math.max(54, valTxt.implicitWidth + 16)
                implicitHeight: 26
                radius: 5
                color: spinRow.theme.chipBg
                border.width: 1
                border.color: spinRow.theme.borderStrong
                Text {
                    id: valTxt
                    anchors.centerIn: parent
                    text: `${spinRow.value}${spinRow.suffix}`
                    font.family: spinRow.theme.monoFont
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: spinRow.theme.accentBright
                }
            }

            Rectangle {
                implicitWidth: 26
                implicitHeight: 26
                radius: 5
                color: plusM.containsMouse ? spinRow.theme.accent : spinRow.theme.chipBg
                border.width: 1
                border.color: spinRow.theme.borderSoft
                Text {
                    anchors.centerIn: parent
                    text: "+"
                    font.family: spinRow.theme.monoFont
                    font.pixelSize: 14
                    font.weight: Font.Bold
                    color: plusM.containsMouse ? spinRow.theme.accentFg : spinRow.theme.textPrimary
                }
                MouseArea {
                    id: plusM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: spinRow.modified(Math.min(spinRow.to, spinRow.value + spinRow.stepSize))
                }
            }
        }
    }

    component HudSegmentedRow: RowLayout {
        id: segRow
        required property var theme
        property string label: ""
        property var options: [] // [{ label, value }]
        property var currentValue: null
        signal picked(var val)

        Layout.fillWidth: true
        spacing: 10

        Text {
            Layout.fillWidth: true
            text: segRow.label
            font.family: segRow.theme.uiFont
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: segRow.theme.textPrimary
        }

        Row {
            Layout.alignment: Qt.AlignVCenter
            spacing: 5
            Repeater {
                model: segRow.options
                delegate: Rectangle {
                    id: optChip
                    required property var modelData
                    readonly property bool isSel: segRow.currentValue === modelData.value
                    implicitWidth: optLbl.implicitWidth + 18
                    implicitHeight: 26
                    radius: 5
                    color: isSel
                        ? segRow.theme.accent
                        : (optMouse.containsMouse ? segRow.theme.cardFocusBg : segRow.theme.chipBg)
                    border.width: 1
                    border.color: isSel ? segRow.theme.borderBright : segRow.theme.borderSoft

                    Text {
                        id: optLbl
                        anchors.centerIn: parent
                        text: optChip.modelData.label
                        font.family: segRow.theme.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: optChip.isSel ? segRow.theme.accentFg : segRow.theme.textPrimary
                    }

                    MouseArea {
                        id: optMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: segRow.picked(optChip.modelData.value)
                    }
                }
            }
        }
    }

    component HudTextInputRow: RowLayout {
        id: txtRow
        required property var theme
        property string label: ""
        property string placeholder: ""
        property string textValue: ""
        property bool monospace: false
        signal committed(string newText)

        Layout.fillWidth: true
        spacing: 12

        Text {
            Layout.preferredWidth: 210
            text: txtRow.label
            elide: Text.ElideRight
            font.family: txtRow.theme.uiFont
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: txtRow.theme.textPrimary
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            radius: 6
            color: txtRow.theme.chipBg
            border.width: fieldInput.activeFocus ? 1.4 : 1.0
            border.color: fieldInput.activeFocus ? txtRow.theme.accentBright : txtRow.theme.borderSoft

            TextInput {
                id: fieldInput
                anchors {
                    fill: parent
                    leftMargin: 10
                    rightMargin: 10
                }
                verticalAlignment: TextInput.AlignVCenter
                text: txtRow.textValue
                font.family: txtRow.monospace ? txtRow.theme.monoFont : txtRow.theme.uiFont
                font.pixelSize: 13
                color: txtRow.theme.textPrimary
                selectionColor: txtRow.theme.accent
                selectedTextColor: txtRow.theme.accentFg
                clip: true

                Text {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    visible: fieldInput.text.length === 0
                    text: txtRow.placeholder
                    font: fieldInput.font
                    color: txtRow.theme.textMuted
                    elide: Text.ElideRight
                }

                onAccepted: {
                    txtRow.committed(text);
                    focus = false;
                }
                onActiveFocusChanged: {
                    if (!activeFocus && text !== txtRow.textValue)
                        txtRow.committed(text);
                }
            }
        }
    }

    component HudActionRow: Rectangle {
        id: actRow
        required property var theme
        property string label: ""
        property string description: ""
        property string buttonText: "OPEN"
        property string icon: "open_in_new"
        signal triggered()

        Layout.fillWidth: true
        implicitHeight: Math.max(46, actCol.implicitHeight + 14)
        radius: 6
        color: actRowM.containsMouse ? ColorUtils.applyAlpha(theme.accent, 0.12) : "transparent"
        border.width: 1
        border.color: actRowM.containsMouse ? theme.borderStrong : theme.borderSoft

        MouseArea {
            id: actRowM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: actRow.triggered()
        }

        RowLayout {
            anchors {
                fill: parent
                leftMargin: 10
                rightMargin: 10
            }
            spacing: 12

            ColumnLayout {
                id: actCol
                Layout.fillWidth: true
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    text: actRow.label
                    font.family: actRow.theme.uiFont
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: actRow.theme.textPrimary
                }
                Text {
                    visible: actRow.description !== ""
                    Layout.fillWidth: true
                    text: actRow.description
                    font.family: actRow.theme.uiFont
                    font.pixelSize: 11
                    color: actRow.theme.textMuted
                }
            }

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: btnRow.implicitWidth + 18
                implicitHeight: 28
                radius: 5
                color: actRowM.containsMouse ? actRow.theme.accent : actRow.theme.chipBg
                border.width: 1
                border.color: actRowM.containsMouse ? actRow.theme.borderBright : actRow.theme.borderStrong

                Row {
                    id: btnRow
                    anchors.centerIn: parent
                    spacing: 6
                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: actRow.icon
                        iconSize: 14
                        color: actRowM.containsMouse ? actRow.theme.accentFg : actRow.theme.accentBright
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: actRow.buttonText
                        font.family: actRow.theme.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: actRowM.containsMouse ? actRow.theme.accentFg : actRow.theme.textPrimary
                    }
                }
            }
        }
    }
}
