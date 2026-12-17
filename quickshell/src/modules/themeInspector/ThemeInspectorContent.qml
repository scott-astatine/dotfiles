pragma ComponentBehavior: Bound

import "../../components"
import "../../core"
import "../../core/functions"
import "../../services"
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell

Item {
    id: root

    signal closed()

    property string toastMessage: ""
    property bool toastError: false
    property real reveal: 0

    readonly property var themeState: PaletteManager.currentThemeState ?? ({})
    readonly property var wallInfo: PaletteManager.wallpaperInfo ?? ({})
    readonly property var extInfo: PaletteManager.extractionInfo ?? ({})
    readonly property var candidates: PaletteManager.extractedCandidates ?? []
    readonly property var contrastList: PaletteManager.contrastDiagnostics ?? []
    readonly property var semData: themeState?.semantic ?? ({})
    readonly property var glassData: themeState?.glass ?? ({})

    function openInit() {
        reveal = 1;
        root.forceActiveFocus();
    }

    function showToast(msg, isErr) {
        toastMessage = msg;
        toastError = Boolean(isErr);
        toastTimer.restart();
    }

    function copyValue(val, label) {
        const txt = String(val ?? "");
        if (!txt) return;
        Quickshell.clipboardText = txt;
        Quickshell.execDetached(["wl-copy", txt]);
        showToast(`Copied ${label || txt}: ${txt}`, false);
    }

    function formatBytes(bytesVal) {
        const b = Number(bytesVal || 0);
        if (!b) return "—";
        if (b < 1024) return `${b} B`;
        if (b < 1048576) return `${(b / 1024).toFixed(1)} KB`;
        return `${(b / 1048576).toFixed(2)} MB`;
    }

    function entriesList(obj) {
        if (!obj || typeof obj !== "object") return [];
        const out = [];
        for (const k in obj) {
            if (Object.prototype.hasOwnProperty.call(obj, k)) {
                out.push({ key: k, value: String(obj[k]) });
            }
        }
        return out;
    }

    Timer {
        id: toastTimer
        interval: 2600
        onTriggered: root.toastMessage = ""
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            root.closed();
            event.accepted = true;
        }
    }

    // Outer Frosted Glass Container
    Rectangle {
        id: shellCard
        anchors.fill: parent
        radius: 16
        clip: true
        color: Appearance.glass.floatingBg
        border.width: 1.5
        border.color: Appearance.glass.border
        opacity: root.reveal
        scale: 0.97 + 0.03 * root.reveal
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        // Specular top sheen
        Rectangle {
            anchors.fill: parent
            radius: shellCard.radius
            gradient: Gradient {
                GradientStop { position: 0.0; color: Appearance.glass.specularTop }
                GradientStop { position: 0.22; color: Appearance.glass.specularMid }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }

        ColumnLayout {
            anchors {
                fill: parent
                margins: 16
            }
            spacing: 12

            // 1. HEADER & EXPLICIT CONTROLS
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    radius: 9
                    color: Appearance.glass.cardBg
                    border.width: 1
                    border.color: Appearance.semantic.primary

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "palette"
                        iconSize: 20
                        color: Appearance.semantic.primary
                    }
                }

                ColumnLayout {
                    spacing: 1
                    StyledText {
                        text: "GLOBAL THEME DIAGNOSTIC INSPECTOR"
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 14
                        font.weight: Font.Bold
                        color: Appearance.semantic.textPrimary
                    }
                    StyledText {
                        text: "Read-only inspection of perceptual wallpaper extraction, palette tokens & WCAG contrast"
                        font.pixelSize: 11
                        color: Appearance.semantic.textMuted
                    }
                }

                // Live Pipeline Status Badge
                Rectangle {
                    Layout.preferredHeight: 24
                    Layout.preferredWidth: statusLbl.implicitWidth + 16
                    radius: 6
                    color: {
                        if (root.extInfo.fallbackActivated) return Appearance.semantic.warningContainer;
                        if (PaletteManager.extracting) return Appearance.semantic.infoContainer;
                        return Appearance.semantic.successContainer;
                    }
                    border.width: 1
                    border.color: {
                        if (root.extInfo.fallbackActivated) return Appearance.semantic.warning;
                        if (PaletteManager.extracting) return Appearance.semantic.info;
                        return Appearance.semantic.success;
                    }

                    StyledText {
                        id: statusLbl
                        anchors.centerIn: parent
                        text: {
                            if (PaletteManager.extracting) return "EXTRACTING…";
                            if (root.extInfo.fallbackActivated) return "FALLBACK ACTIVE";
                            return root.extInfo.cacheHit ? "CACHED" : "LIVE OK";
                        }
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: {
                            if (root.extInfo.fallbackActivated) return Appearance.semantic.warningContainerFg;
                            if (PaletteManager.extracting) return Appearance.semantic.infoContainerFg;
                            return Appearance.semantic.successContainerFg;
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                ActionBtn {
                    iconName: "refresh"
                    label: "Reprocess"
                    onClicked: {
                        PaletteManager.reprocessCurrentWallpaper();
                        root.showToast("Reprocessing wallpaper (bypassing cache)…", false);
                    }
                }

                ActionBtn {
                    iconName: "history"
                    label: "Restore Last"
                    btnEnabled: PaletteManager.canRestoreLast
                    onClicked: {
                        const ok = PaletteManager.restoreLastValid();
                        root.showToast(ok ? "Restored previous valid palette" : "No distinct previous palette available", !ok);
                    }
                }

                ActionBtn {
                    iconName: "content_copy"
                    label: "Copy JSON"
                    onClicked: root.copyValue(JSON.stringify(root.themeState, null, 2), "diagnostics JSON")
                }

                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: 8
                    color: closeMouse.containsMouse ? Appearance.semantic.destructiveContainer : Appearance.glass.inputBg
                    border.width: 1
                    border.color: closeMouse.containsMouse ? Appearance.semantic.destructive : Appearance.glass.divider

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "close"
                        iconSize: 17
                        color: closeMouse.containsMouse ? Appearance.semantic.destructive : Appearance.semantic.textSecondary
                    }

                    MouseArea {
                        id: closeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closed()
                    }
                }
            }

            // 2. MAIN SCROLLABLE BODY
            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: bodyCol.implicitHeight + 8
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                ColumnLayout {
                    id: bodyCol
                    width: parent.width - 10
                    spacing: 12

                    // A & E ROW: WALLPAPER INFO + EXTRACTION DIAGNOSTICS
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        // A. Wallpaper Info
                        SectionBox {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            titleText: "A. WALLPAPER INFORMATION"
                            iconName: "wallpaper"

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12

                                Rectangle {
                                    Layout.preferredWidth: 156
                                    Layout.preferredHeight: 96
                                    radius: 9
                                    clip: true
                                    color: Appearance.semantic.background
                                    border.width: 1
                                    border.color: Appearance.glass.divider

                                    Image {
                                        anchors.fill: parent
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        cache: false
                                        source: root.wallInfo.path ? ("file://" + root.wallInfo.path) : ""
                                    }
                                }

                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 2
                                    columnSpacing: 10
                                    rowSpacing: 4

                                    MetaLabel { text: "Path:" }
                                    MetaValue { text: root.wallInfo.path || "—"; elide: Text.ElideMiddle }
                                    MetaLabel { visible: Boolean(root.themeState.restoredPaletteOnly); text: "Active Wallpaper:" }
                                    MetaValue { visible: Boolean(root.themeState.restoredPaletteOnly); text: Config.options.background.wallpaperPath || root.themeState.activeWallpaperPath || "—"; elide: Text.ElideMiddle }
                                    MetaLabel { text: "Dimensions:" }
                                    MetaValue { text: (root.wallInfo.width && root.wallInfo.height) ? `${root.wallInfo.width} × ${root.wallInfo.height} (${root.wallInfo.format || "?"})` : "—" }
                                    MetaLabel { text: "File Size:" }
                                    MetaValue { text: `${root.formatBytes(root.wallInfo.fileSize)} • sha:${root.wallInfo.sha256 || "—"}` }
                                    MetaLabel { text: "Timestamp:" }
                                    MetaValue { text: root.extInfo.timestamp || "—" }
                                    MetaLabel { text: "Status:" }
                                    MetaValue {
                                        text: root.extInfo.fallbackActivated
                                            ? `Fallback (${root.extInfo.fallbackReason || "error"})`
                                            : `${root.extInfo.status || "ok"} (${root.extInfo.durationMs ?? 0} ms)`
                                    }
                                }
                            }
                        }

                        // E. Extraction Diagnostics
                        SectionBox {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            titleText: "E. EXTRACTION DIAGNOSTICS"
                            iconName: "analytics"

                            GridLayout {
                                Layout.fillWidth: true
                                columns: 2
                                columnSpacing: 10
                                rowSpacing: 4

                                MetaLabel { text: "Algorithm:" }
                                MetaValue { text: root.extInfo.algorithm || "—" }
                                MetaLabel { text: "Clusters:" }
                                MetaValue { text: `${root.extInfo.clustersRequested ?? 0} raw → ${root.extInfo.clustersMerged ?? 0} merged` }
                                MetaLabel { text: "Composition:" }
                                MetaValue { text: `${root.extInfo.compositionType || "—"} (L̄=${root.extInfo.meanLightness ?? "—"}, C̄=${root.extInfo.meanChroma ?? "—"}, p90C=${root.extInfo.p90Chroma ?? "—"})` }
                                MetaLabel { text: "Scheme / Mode:" }
                                MetaValue { text: `${root.extInfo.mode || "—"} • req=${root.extInfo.requestedScheme || "auto"} → ${root.extInfo.resolvedScheme || "—"}` }
                                MetaLabel { text: "Selection:" }
                                MetaValue { text: root.extInfo.selectionReason || "—"; wrapMode: Text.WordWrap }
                            }

                            StyledText {
                                visible: (root.extInfo.warnings?.length ?? 0) > 0 || (root.extInfo.errors?.length ?? 0) > 0
                                Layout.fillWidth: true
                                text: {
                                    const errs = (root.extInfo.errors ?? []).join(" | ");
                                    const warns = (root.extInfo.warnings ?? []).join(" | ");
                                    return [errs ? `Errors: ${errs}` : "", warns ? `Warnings: ${warns}` : ""].filter(Boolean).join("   ");
                                }
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: 11
                                color: (root.extInfo.errors?.length ?? 0) > 0 ? Appearance.semantic.error : Appearance.semantic.warning
                                wrapMode: Text.WordWrap
                            }
                        }
                    }

                    // B. RAW EXTRACTED SEED CLUSTERS (BEFORE PALETTE SYNTHESIS)
                    SectionBox {
                        Layout.fillWidth: true
                        titleText: `B. RAW EXTRACTED SEED CLUSTERS (${root.candidates.length} pre-normalization clusters • click to copy HEX)`
                        iconName: "blur_circular"

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 5

                            StyledText {
                                Layout.fillWidth: true
                                text: "Raw image cluster centroids (OKLCH L, C, h° and spatial spread) before Section C's perceptual lightness, chroma, and WCAG contrast adjustments."
                                font.pixelSize: 11
                                color: Appearance.semantic.textMuted
                                wrapMode: Text.WordWrap
                            }

                            Repeater {
                                model: root.candidates

                                delegate: Rectangle {
                                    id: candRow
                                    required property var modelData
                                    readonly property bool isPrimary: modelData.role === "primary"
                                    readonly property bool isAcc: Boolean(modelData.accepted)

                                    Layout.fillWidth: true
                                    height: 36
                                    radius: 8
                                    color: isPrimary
                                        ? Appearance.semantic.selectionBg
                                        : (candMouse.containsMouse ? Appearance.glass.inputBg : Appearance.glass.panelBg)
                                    border.width: isPrimary ? 1.5 : 1
                                    border.color: isPrimary ? Appearance.semantic.primary : Appearance.glass.divider

                                    RowLayout {
                                        anchors {
                                            fill: parent
                                            leftMargin: 8
                                            rightMargin: 10
                                        }
                                        spacing: 10

                                        Rectangle {
                                            Layout.preferredWidth: 24
                                            Layout.preferredHeight: 24
                                            radius: 6
                                            color: candRow.modelData.hex || "#000000"
                                            border.width: 1
                                            border.color: Appearance.glass.border
                                        }

                                        StyledText {
                                            Layout.preferredWidth: 70
                                            text: (candRow.modelData.hex || "").toUpperCase()
                                            font.family: Appearance.font.family.monospace
                                            font.pixelSize: 12
                                            font.weight: Font.Bold
                                            color: candRow.isPrimary ? Appearance.semantic.selectionFg : Appearance.semantic.textPrimary
                                        }

                                        StyledText {
                                            Layout.preferredWidth: 165
                                            text: `L=${Number(candRow.modelData.okL || 0).toFixed(2)}  C=${Number(candRow.modelData.okC || 0).toFixed(3)}  h=${Number(candRow.modelData.okH || 0).toFixed(0)}°`
                                            font.family: Appearance.font.family.monospace
                                            font.pixelSize: 11
                                            color: candRow.isPrimary ? Appearance.semantic.selectionFg : Appearance.semantic.textSecondary
                                        }

                                        StyledText {
                                            Layout.preferredWidth: 125
                                            text: `area ${(Number(candRow.modelData.weight || 0) * 100).toFixed(1)}% • sp ${(Number(candRow.modelData.spatialSpread || 0) * 100).toFixed(0)}%`
                                            font.family: Appearance.font.family.monospace
                                            font.pixelSize: 11
                                            color: candRow.isPrimary ? Appearance.semantic.selectionFg : Appearance.semantic.textMuted
                                        }

                                        Rectangle {
                                            Layout.preferredHeight: 20
                                            Layout.preferredWidth: badgeTxt.implicitWidth + 12
                                            radius: 5
                                            color: candRow.isPrimary
                                                ? Appearance.semantic.primary
                                                : (candRow.isAcc ? Appearance.semantic.successContainer : Appearance.semantic.surfaceSecondary)

                                            StyledText {
                                                id: badgeTxt
                                                anchors.centerIn: parent
                                                text: {
                                                    const r = candRow.modelData.role;
                                                    if (r === "primary") return "★ PRIMARY";
                                                    if (r === "secondary") return "SECONDARY";
                                                    if (r === "tertiary") return "TERTIARY";
                                                    return candRow.isAcc ? "ACCEPTED" : "REJECTED";
                                                }
                                                font.family: Appearance.font.family.monospace
                                                font.pixelSize: 10
                                                font.weight: Font.Bold
                                                color: candRow.isPrimary
                                                    ? Appearance.semantic.accentForeground
                                                    : (candRow.isAcc ? Appearance.semantic.successContainerFg : Appearance.semantic.textMuted)
                                            }
                                        }

                                        StyledText {
                                            Layout.fillWidth: true
                                            text: candRow.modelData.reason || ""
                                            font.pixelSize: 11
                                            color: candRow.isPrimary ? Appearance.semantic.selectionFg : Appearance.semantic.textSecondary
                                            elide: Text.ElideRight
                                        }
                                    }

                                    MouseArea {
                                        id: candMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.copyValue(candRow.modelData.hex, "cluster HEX")
                                    }
                                }
                            }
                        }
                    }

                    // C. GENERATED SEMANTIC PALETTE
                    SectionBox {
                        Layout.fillWidth: true
                        titleText: "C. GENERATED SEMANTIC & GLASS PALETTE (click any swatch to copy HEX)"
                        iconName: "gradient"

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            PaletteGroup {
                                Layout.fillWidth: true
                                groupTitle: "Foundation"
                                items: root.entriesList(root.semData.foundation)
                                onCopyRequested: (k, v) => root.copyValue(v, k)
                            }
                            PaletteGroup {
                                Layout.fillWidth: true
                                groupTitle: "Accent & Interactive"
                                items: root.entriesList(root.semData.accent)
                                onCopyRequested: (k, v) => root.copyValue(v, k)
                            }
                            PaletteGroup {
                                Layout.fillWidth: true
                                groupTitle: "Typography"
                                items: root.entriesList(root.semData.typography)
                                onCopyRequested: (k, v) => root.copyValue(v, k)
                            }
                            PaletteGroup {
                                Layout.fillWidth: true
                                groupTitle: "Semantic Status"
                                items: root.entriesList(root.semData.status)
                                onCopyRequested: (k, v) => root.copyValue(v, k)
                            }
                            PaletteGroup {
                                Layout.fillWidth: true
                                groupTitle: "Glassmorphism Surfaces (#AARRGGBB)"
                                items: root.entriesList(root.glassData)
                                onCopyRequested: (k, v) => root.copyValue(v, k)
                            }
                        }
                    }

                    // D. CONTRAST DIAGNOSTICS
                    SectionBox {
                        Layout.fillWidth: true
                        titleText: `D. WCAG CONTRAST & COMPOSITED GLASS AUDIT (${root.contrastList.length} checks)`
                        iconName: "contrast"

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Repeater {
                                model: root.contrastList

                                delegate: Rectangle {
                                    id: cRow
                                    required property var modelData
                                    readonly property bool passOk: Boolean(modelData.passed)
                                    readonly property bool adj: Boolean(modelData.autoAdjusted)

                                    Layout.fillWidth: true
                                    height: 30
                                    radius: 7
                                    color: Appearance.glass.panelBg
                                    border.width: 1
                                    border.color: cRow.passOk ? Appearance.glass.divider : Appearance.semantic.error

                                    RowLayout {
                                        anchors {
                                            fill: parent
                                            leftMargin: 10
                                            rightMargin: 10
                                        }
                                        spacing: 10

                                        // Sample chip showing actual FG on effective BG
                                        Rectangle {
                                            Layout.preferredWidth: 44
                                            Layout.preferredHeight: 20
                                            radius: 5
                                            color: cRow.modelData.effectiveBg || cRow.modelData.bg || "#000000"
                                            border.width: 1
                                            border.color: Appearance.glass.border

                                            StyledText {
                                                anchors.centerIn: parent
                                                text: "Aa"
                                                font.pixelSize: 11
                                                font.weight: Font.Bold
                                                color: cRow.modelData.fg || "#ffffff"
                                            }
                                        }

                                        StyledText {
                                            Layout.preferredWidth: 270
                                            text: cRow.modelData.pair || ""
                                            font.family: Appearance.font.family.monospace
                                            font.pixelSize: 11
                                            color: Appearance.semantic.textPrimary
                                            elide: Text.ElideRight
                                        }

                                        StyledText {
                                            Layout.preferredWidth: 78
                                            text: `${Number(cRow.modelData.ratio || 0).toFixed(2)} : 1`
                                            font.family: Appearance.font.family.monospace
                                            font.pixelSize: 11
                                            font.weight: Font.Bold
                                            color: cRow.passOk ? Appearance.semantic.success : Appearance.semantic.error
                                        }

                                        StyledText {
                                            Layout.preferredWidth: 74
                                            text: `≥ ${Number(cRow.modelData.target || 0).toFixed(1)} : 1`
                                            font.family: Appearance.font.family.monospace
                                            font.pixelSize: 11
                                            color: Appearance.semantic.textMuted
                                        }

                                        Rectangle {
                                            Layout.preferredHeight: 19
                                            Layout.preferredWidth: cBadge.implicitWidth + 10
                                            radius: 4
                                            color: {
                                                if (!cRow.passOk) return Appearance.semantic.errorContainer;
                                                if (cRow.adj) return Appearance.semantic.warningContainer;
                                                return Appearance.semantic.successContainer;
                                            }
                                            StyledText {
                                                id: cBadge
                                                anchors.centerIn: parent
                                                text: !cRow.passOk ? "FAIL" : (cRow.adj ? "AUTO-FIXED" : "PASS")
                                                font.family: Appearance.font.family.monospace
                                                font.pixelSize: 10
                                                font.weight: Font.Bold
                                                color: {
                                                    if (!cRow.passOk) return Appearance.semantic.errorContainerFg;
                                                    if (cRow.adj) return Appearance.semantic.warningContainerFg;
                                                    return Appearance.semantic.successContainerFg;
                                                }
                                            }
                                        }

                                        StyledText {
                                            id: contrastNote
                                            Layout.fillWidth: true
                                            text: cRow.modelData.note || ""
                                            font.pixelSize: 11
                                            color: Appearance.semantic.textSecondary
                                            elide: Text.ElideRight
                                            ToolTip.visible: contrastNoteMouse.containsMouse && Boolean(cRow.modelData.renderStack)
                                            ToolTip.text: `${cRow.modelData.renderStack || ""}\nWorst backdrop: ${cRow.modelData.compositeBackdrop || "—"}\nTested: ${(cRow.modelData.testedBackdrops || []).join(", ")}`

                                            MouseArea {
                                                id: contrastNoteMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                acceptedButtons: Qt.NoButton
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Footer Toast
            Rectangle {
                visible: root.toastMessage !== ""
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                radius: 7
                color: root.toastError ? Appearance.semantic.errorContainer : Appearance.semantic.selectionBg
                border.width: 1
                border.color: root.toastError ? Appearance.semantic.error : Appearance.semantic.primary

                StyledText {
                    anchors {
                        verticalCenter: parent.verticalCenter
                        left: parent.left
                        right: parent.right
                        leftMargin: 12
                        rightMargin: 12
                    }
                    text: root.toastMessage
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: 11
                    color: root.toastError ? Appearance.semantic.errorContainerFg : Appearance.semantic.selectionFg
                    elide: Text.ElideRight
                }
            }
        }
    }

    component ActionBtn: Rectangle {
        id: ab
        required property string iconName
        required property string label
        property bool btnEnabled: true
        signal clicked()

        Layout.preferredHeight: 30
        Layout.preferredWidth: abRow.implicitWidth + 16
        radius: 8
        opacity: ab.btnEnabled ? 1.0 : 0.45
        color: abMouse.containsMouse && ab.btnEnabled ? Appearance.semantic.hoverBg : Appearance.glass.inputBg
        border.width: 1
        border.color: abMouse.containsMouse && ab.btnEnabled ? Appearance.semantic.primary : Appearance.glass.divider

        RowLayout {
            id: abRow
            anchors.centerIn: parent
            spacing: 5
            MaterialSymbol {
                text: ab.iconName
                iconSize: 15
                color: Appearance.semantic.primary
            }
            StyledText {
                text: ab.label
                font.family: Appearance.font.family.monospace
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: Appearance.semantic.textPrimary
            }
        }

        MouseArea {
            id: abMouse
            anchors.fill: parent
            enabled: ab.btnEnabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: ab.clicked()
        }
    }

    component SectionBox: Rectangle {
        id: sb
        required property string titleText
        required property string iconName
        default property alias bodyData: sbCol.data

        implicitHeight: sbCol.implicitHeight + 24
        radius: 12
        color: Appearance.glass.cardBg
        border.width: 1
        border.color: Appearance.glass.divider

        ColumnLayout {
            id: sbCol
            anchors {
                fill: parent
                margins: 12
            }
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                MaterialSymbol {
                    text: sb.iconName
                    iconSize: 16
                    color: Appearance.semantic.secondary
                }
                StyledText {
                    text: sb.titleText
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: Appearance.semantic.secondary
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Appearance.glass.divider
                }
            }
        }
    }

    component MetaLabel: StyledText {
        font.family: Appearance.font.family.monospace
        font.pixelSize: 11
        color: Appearance.semantic.textMuted
        Layout.alignment: Qt.AlignTop
    }

    component MetaValue: StyledText {
        Layout.fillWidth: true
        font.family: Appearance.font.family.monospace
        font.pixelSize: 11
        color: Appearance.semantic.textPrimary
        elide: Text.ElideRight
    }

    component PaletteGroup: ColumnLayout {
        id: pg
        required property string groupTitle
        required property var items
        signal copyRequested(string k, string v)

        spacing: 5

        StyledText {
            text: pg.groupTitle
            font.pixelSize: 12
            font.weight: Font.DemiBold
            color: Appearance.semantic.textSecondary
        }

        Flow {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: pg.items

                delegate: Rectangle {
                    id: sw
                    required property var modelData
                    width: 168
                    height: 44
                    radius: 8
                    color: swMouse.containsMouse ? Appearance.semantic.hoverBg : Appearance.glass.panelBg
                    border.width: 1
                    border.color: swMouse.containsMouse ? Appearance.semantic.primary : Appearance.glass.divider

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: 6
                            rightMargin: 6
                        }
                        spacing: 7

                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: 6
                            color: Appearance.semantic.background
                            border.width: 1
                            border.color: Appearance.glass.border

                            Rectangle {
                                anchors.fill: parent
                                radius: parent.radius
                                color: sw.modelData.value
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            StyledText {
                                Layout.fillWidth: true
                                text: sw.modelData.key
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: Appearance.semantic.textPrimary
                                elide: Text.ElideRight
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: sw.modelData.value.toUpperCase()
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: 10
                                color: Appearance.semantic.textMuted
                                elide: Text.ElideRight
                            }
                        }
                    }

                    MouseArea {
                        id: swMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pg.copyRequested(sw.modelData.key, sw.modelData.value)
                    }
                }
            }
        }
    }
}
