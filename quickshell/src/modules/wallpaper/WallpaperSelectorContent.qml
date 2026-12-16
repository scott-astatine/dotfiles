import "../../services"
import "../../components"
import "../../core"
import "../../core/functions"
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

MouseArea {
    id: root

    property string activeSource: "webb"
    property string filterText: ""
    property bool useDarkMode: Appearance.m3colors.darkmode
    property bool applyAfterDownload: false
    property real reveal: 0
    property int cardWidth: Math.min(width * 0.46, 768)
    property int cardHeight: Math.min(height * 0.48, 475)
    property int previewWidth: Math.max(88, Math.min(120, cardWidth * 0.15))
    property int previewHeight: cardHeight * 0.91
    property int selectedIndex: 0
    property var currentItems: {
        const needle = filterText.trim().toLowerCase();
        return NasaWallpapers.images.filter(image => !needle || `${image.title} ${image.description}`.toLowerCase().includes(needle)).map(image => ({
            id: image.id,
            path: image.thumbnail,
            title: image.title,
            detail: `NASA / ESA / CSA · ${image.width} × ${image.height} px`,
            image: image
        }));
    }

    readonly property var selectedItem: currentItems.length > 0 ? currentItems[Math.max(0, Math.min(selectedIndex, currentItems.length - 1))] : null
    readonly property string sourceLabel: "NASA / ESA / CSA JAMES WEBB SPACE TELESCOPE · VERIFIED 8K+"

    function selectStep(step) {
        if (currentItems.length === 0) return;
        carousel.currentIndex = (carousel.currentIndex + step + currentItems.length) % currentItems.length;
    }

    function applySelected() {
        if (!selectedItem) return;
        applyAfterDownload = true;
        NasaWallpapers.download(selectedItem.image);
    }

    function saveSelected() {
        if (!selectedItem) return;
        applyAfterDownload = false;
        NasaWallpapers.download(selectedItem.image);
    }

    function dismiss() {
        if (dismissTimer.running) return;
        reveal = 0;
        dismissTimer.start();
    }

    function handleKey(event) {
        if (event.key === Qt.Key_Escape) {
            if (filterText.length > 0) {
                filterText = "";
                searchField.text = "";
                searchDebounce.restart();
            } else dismiss();
            event.accepted = true;
        } else if (event.key === Qt.Key_Left) {
            selectStep(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Right) {
            selectStep(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            applySelected();
            event.accepted = true;
        } else if (event.key === Qt.Key_Backspace && filterText.length > 0) {
            filterText = filterText.slice(0, -1);
            searchField.text = filterText;
            searchDebounce.restart();
            event.accepted = true;
        } else if (event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
            filterText += event.text;
            searchField.text = filterText;
            searchDebounce.restart();
            event.accepted = true;
        }
    }

    anchors.fill: parent
    hoverEnabled: true
    focus: true
    acceptedButtons: Qt.LeftButton
    onClicked: dismiss()
    Keys.onPressed: event => root.handleKey(event)

    Component.onCompleted: {
        NasaWallpapers.search(activeSource, "", false);
        Qt.callLater(() => reveal = 1);
    }

    onCurrentItemsChanged: {
        selectedIndex = Math.max(0, Math.min(selectedIndex, currentItems.length - 1));
        if (currentItems.length > 0) carousel.positionViewAtIndex(selectedIndex, ListView.Contain);
    }

    Rectangle {
        id: backdrop
        anchors.fill: parent
        color: "#e60a0b10"
        opacity: root.reveal
        Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    }

    Item {
        id: pickerSurface
        anchors.fill: parent
        opacity: root.reveal
        scale: 0.985 + 0.015 * root.reveal
        Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 340; easing.type: Easing.OutCubic } }

        RowLayout {
            id: topBar
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                topMargin: 30
                leftMargin: 42
                rightMargin: 42
            }
            spacing: 16

            ColumnLayout {
                Layout.preferredWidth: 190
                spacing: 2
                StyledText {
                    font.pixelSize: Appearance.font.pixelSize.larger
                    font.weight: Font.DemiBold
                    text: Translation.tr("Wallpapers")
                }
                StyledText {
                    color: Appearance.colors.colSubtext
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    text: root.sourceLabel
                }
            }

            Item { Layout.fillWidth: true }

            ToolbarTextField {
                id: searchField
                Layout.preferredWidth: 220
                Layout.preferredHeight: 40
                placeholderText: Translation.tr("Search 8K+ Webb images")
                text: root.filterText
                onTextChanged: {
                    if (root.filterText !== text) root.filterText = text;
                    searchDebounce.restart();
                }
            }

            IconToolbarButton {
                implicitWidth: 40
                onClicked: root.dismiss()
                text: "close"
                StyledToolTip { text: Translation.tr("Close wallpaper picker · Esc") }
            }
        }

        ListView {
            id: carousel
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                verticalCenterOffset: 4
            }
            height: root.cardHeight + 30
            orientation: ListView.Horizontal
            model: root.currentItems
            currentIndex: root.selectedIndex
            spacing: -28
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            snapMode: ListView.SnapToItem
            highlightRangeMode: ListView.StrictlyEnforceRange
            preferredHighlightBegin: (width - root.cardWidth) / 2
            preferredHighlightEnd: preferredHighlightBegin + root.cardWidth
            highlightMoveDuration: 380
            highlightFollowsCurrentItem: true
            keyNavigationEnabled: false
            onCurrentIndexChanged: root.selectedIndex = currentIndex

            delegate: Item {
                id: card
                required property var modelData
                required property int index
                readonly property bool selected: ListView.isCurrentItem
                width: selected ? root.cardWidth : root.previewWidth
                height: selected ? root.cardHeight : root.previewHeight
                y: (carousel.height - height) / 2
                z: selected ? 10 : 2 - Math.abs(index - carousel.currentIndex)
                Behavior on width { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }
                Behavior on y { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: card.selected ? 0 : 1
                    radius: card.selected ? 20 : 14
                    color: Appearance.colors.colLayer1
                    border.width: card.selected ? 2 : 1
                    border.color: card.selected ? Appearance.colors.colPrimary : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.7)
                    clip: true

                    Image {
                        id: wallpaperPreview
                        anchors.fill: parent
                        source: card.modelData.path
                        sourceSize.width: Math.ceil(root.cardWidth * 1.25)
                        sourceSize.height: Math.ceil(root.cardHeight * 1.25)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: card.selected ? "transparent" : "#99090a0f"
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: card.selected ? 114 : 0
                        visible: card.selected
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "#00000000" }
                            GradientStop { position: 1.0; color: "#d9000000" }
                        }
                    }

                    Column {
                        visible: card.selected
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 24
                        spacing: 4
                        StyledText {
                            width: parent.width
                            font.pixelSize: Appearance.font.pixelSize.large
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            color: "white"
                            text: card.modelData.title
                        }
                        StyledText {
                            width: parent.width
                            font.pixelSize: Appearance.font.pixelSize.small
                            elide: Text.ElideRight
                            color: "#d8ffffff"
                            text: card.modelData.detail
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: "transparent"
                        border.width: card.selected ? 2 : 0
                        border.color: Appearance.colors.colPrimary
                        radius: card.selected ? 20 : 14
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (card.selected) root.applySelected();
                        else carousel.currentIndex = card.index;
                    }
                }
            }
        }

        ColumnLayout {
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: 38
            }
            spacing: 12

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                visible: NasaWallpapers.error.length > 0
                color: Appearance.colors.colError
                text: NasaWallpapers.error
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                visible: NasaWallpapers.error.length === 0 && NasaWallpapers.status.length > 0
                color: Appearance.colors.colSubtext
                text: NasaWallpapers.status
                elide: Text.ElideMiddle
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                visible: root.currentItems.length === 0 && NasaWallpapers.loading
                color: Appearance.colors.colSubtext
                text: Translation.tr("Checking the Webb archive for verified 8K images…")
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                visible: root.currentItems.length === 0 && !NasaWallpapers.loading
                color: Appearance.colors.colSubtext
                text: Translation.tr("No 8K+ Webb images found. Try a different search.")
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                visible: root.selectedItem !== null
                spacing: 10

                StyledText {
                    Layout.rightMargin: 8
                    color: Appearance.colors.colSubtext
                    font.pixelSize: Appearance.font.pixelSize.small
                    text: Translation.tr("← → Browse    Enter Apply    Esc Close")
                }
                RippleButton {
                    implicitHeight: 42
                    buttonRadius: height / 2
                    text: NasaWallpapers.downloading && !root.applyAfterDownload ? Translation.tr("Saving…") : Translation.tr("Download 8K original")
                    enabled: !NasaWallpapers.downloading
                    onClicked: root.saveSelected()
                }
                RippleButton {
                    implicitHeight: 42
                    buttonRadius: height / 2
                    toggled: true
                    colBackgroundToggled: Appearance.colors.colPrimary
                    colBackgroundToggledHover: Appearance.colors.colPrimaryHover
                    text: NasaWallpapers.downloading && root.applyAfterDownload ? Translation.tr("Applying…") : Translation.tr("Apply wallpaper")
                    enabled: !NasaWallpapers.downloading
                    onClicked: root.applySelected()
                }
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                color: Appearance.colors.colSubtext
                font.pixelSize: Appearance.font.pixelSize.smaller
                text: `${root.currentItems.length} ${Translation.tr("verified 8K+ Webb images")}  ·  ${NasaWallpapers.downloadDirectory}`
                elide: Text.ElideMiddle
            }
        }

        StyledIndeterminateProgressBar {
            visible: NasaWallpapers.loading
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
            }
        }
    }

    Timer {
        id: dismissTimer
        interval: 240
        onTriggered: GlobalStates.wallpaperSelectorOpen = false
    }
    Timer {
        id: searchDebounce
        interval: 450
        repeat: false
        onTriggered: {
            NasaWallpapers.search(root.activeSource, root.filterText, false);
        }
    }
    Connections {
        target: Wallpapers
        function onChanged() {
            if (!wallpaperApplyProc.running) root.dismiss();
        }
    }
    Connections {
        target: NasaWallpapers
        function onDownloadFinished(path) {
            if (!root.applyAfterDownload) return;
            root.applyAfterDownload = false;
            NasaWallpapers.status = "Download complete · applying wallpaper…";
            wallpaperApplyProc.command = [Directories.wallpaperSetScriptPath, path];
            wallpaperApplyProc.running = true;
        }
    }
    Process {
        id: wallpaperApplyProc
        property string errorOutput: ""
        stdout: StdioCollector {}
        stderr: StdioCollector {
            onStreamFinished: wallpaperApplyProc.errorOutput = text.trim()
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                NasaWallpapers.status = "Wallpaper applied successfully.";
            } else {
                NasaWallpapers.error = wallpaperApplyProc.errorOutput || `Wallpaper apply script exited with status ${exitCode}.`;
                NasaWallpapers.status = "";
            }
        }
    }
}
