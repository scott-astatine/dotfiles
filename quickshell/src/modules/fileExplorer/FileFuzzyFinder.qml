pragma ComponentBehavior: Bound

import "../../components"
import "../../core"
import "../../core/functions"
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io

Item {
    id: root

    required property var theme
    required property string helperScript
    required property string rootDir
    required property bool includeHidden

    property var results: []
    property int currentIndex: 0
    property int totalMatched: 0
    property bool searching: false
    property bool keyboardNavigating: false
    property real lastMouseRootX: -1
    property real lastMouseRootY: -1

    signal jumpToEntry(var item, bool openDirectly)
    signal cancelled()

    function open() {
        queryInput.text = "";
        results = [];
        currentIndex = 0;
        totalMatched = 0;
        keyboardNavigating = true;
        runSearch();
        Qt.callLater(() => queryInput.forceActiveFocus());
    }

    function moveSelection(delta) {
        if (results.length === 0) return;
        keyboardNavigating = true;
        currentIndex = Math.max(0, Math.min(results.length - 1, currentIndex + delta));
        resultList.positionViewAtIndex(currentIndex, ListView.Contain);
    }

    function acceptCurrent(openDirectly) {
        if (currentIndex < 0 || currentIndex >= results.length) return;
        root.jumpToEntry(results[currentIndex], openDirectly);
    }

    function runSearch() {
        if (!root.rootDir) return;
        searching = true;
        findProc.running = false;
        findProc.searchRoot = root.rootDir;
        findProc.searchQuery = queryInput.text;
        findProc.searchHidden = root.includeHidden ? "1" : "0";
        findProc.running = true;
    }

    Timer {
        id: searchDebounce
        interval: 90
        onTriggered: root.runSearch()
    }

    Process {
        id: findProc
        property string searchRoot: ""
        property string searchQuery: ""
        property string searchHidden: "0"
        command: ["python3", root.helperScript, "find", searchRoot, searchQuery, searchHidden]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    root.results = Array.isArray(data.results) ? data.results : [];
                    root.totalMatched = Number(data.totalMatched ?? root.results.length);
                    root.currentIndex = root.results.length > 0 ? 0 : -1;
                } catch (e) {
                    root.results = [];
                    root.currentIndex = -1;
                }
                root.searching = false;
            }
        }
    }

    // Dim click-catcher inside explorerFrame
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: root.cancelled()
    }

    Rectangle {
        id: modalCard
        anchors.centerIn: parent
        width: Math.min(parent.width - 64, 720)
        height: Math.min(parent.height - 64, 490)
        radius: 12
        color: root.theme.cyberpunk ? "#E4120D24" : root.theme.tooltipBg
        border.width: 1.5
        border.color: root.theme.accentSecondary

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: {}
        }

        ColumnLayout {
            anchors {
                fill: parent
                margins: 14
            }
            spacing: 10

            // Header / Prompt
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 42
                radius: 9
                color: root.theme.inputBg
                border.width: 1
                border.color: root.theme.accentSecondary

                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: 12
                        rightMargin: 12
                    }
                    spacing: 8

                    MaterialSymbol {
                        text: "manage_search"
                        iconSize: 20
                        color: root.theme.accentSecondary
                    }

                    TextInput {
                        id: queryInput
                        Layout.fillWidth: true
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 14
                        color: root.theme.textPrimary
                        selectionColor: root.theme.activeRowStart
                        clip: true

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: queryInput.text.length === 0
                            text: `Fuzzy find in ${FileUtils.folderNameForPath(root.rootDir) || "/"}...`
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: 13
                            color: root.theme.textMuted
                        }

                        onTextChanged: searchDebounce.restart()

                        Keys.onPressed: event => {
                            const ctrl = Boolean(event.modifiers & Qt.ControlModifier);
                            if (event.key === Qt.Key_Escape) {
                                root.cancelled();
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_J || event.key === Qt.Key_N))) {
                                root.moveSelection(1);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_K || event.key === Qt.Key_P))) {
                                root.moveSelection(-1);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                root.acceptCurrent(ctrl);
                                event.accepted = true;
                            }
                        }
                    }

                    StyledText {
                        text: root.searching ? "…" : `${root.results.length}${root.totalMatched > root.results.length ? "+" : ""}`
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: 12
                        color: root.theme.textMuted
                    }
                }
            }

            // Results List
            ListView {
                id: resultList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                model: root.results

                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                delegate: Rectangle {
                    id: resRow
                    required property var modelData
                    required property int index
                    readonly property bool isActive: index === root.currentIndex
                    readonly property bool showHover: resMouse.containsMouse && !root.keyboardNavigating

                    width: ListView.view.width - 8
                    height: 38
                    radius: 8
                    border.width: isActive ? 1 : 0
                    border.color: isActive ? root.theme.activeRowBorder : "transparent"

                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop {
                            position: 0.0
                            color: resRow.isActive
                                ? root.theme.activeRowStart
                                : (resRow.showHover ? root.theme.hoverRowBg : "transparent")
                        }
                        GradientStop {
                            position: 1.0
                            color: resRow.isActive
                                ? root.theme.activeRowEnd
                                : (resRow.showHover ? root.theme.hoverRowBg : "transparent")
                        }
                    }

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: 10
                            rightMargin: 10
                        }
                        spacing: 10

                        MaterialSymbol {
                            Layout.preferredWidth: 20
                            horizontalAlignment: Text.AlignHCenter
                            text: resRow.modelData.isDir ? "folder" : "draft"
                            iconSize: 19
                            fill: resRow.modelData.isDir ? 1 : 0
                            color: resRow.modelData.isDir ? root.theme.folderIconColor : root.theme.accentPrimary
                        }

                        StyledText {
                            text: resRow.modelData.name
                            font.pixelSize: 14
                            font.weight: resRow.isActive ? Font.DemiBold : Font.Normal
                            color: root.theme.textPrimary
                            elide: Text.ElideRight
                            Layout.maximumWidth: 240
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: resRow.modelData.relPath
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: 12
                            color: resRow.isActive ? root.theme.textPrimary : root.theme.textMuted
                            elide: Text.ElideMiddle
                        }
                    }

                    MouseArea {
                        id: resMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: root.keyboardNavigating ? Qt.ArrowCursor : Qt.PointingHandCursor
                        onPositionChanged: mouse => {
                            const pt = resMouse.mapToItem(root, mouse.x, mouse.y);
                            if (Math.abs(pt.x - root.lastMouseRootX) > 1.5 || Math.abs(pt.y - root.lastMouseRootY) > 1.5) {
                                root.lastMouseRootX = pt.x;
                                root.lastMouseRootY = pt.y;
                                root.keyboardNavigating = false;
                            }
                        }
                        onClicked: {
                            root.keyboardNavigating = false;
                            root.currentIndex = resRow.index;
                            root.acceptCurrent(false);
                        }
                    }
                }
            }

            // Empty State
            StyledText {
                visible: !root.searching && root.results.length === 0
                Layout.alignment: Qt.AlignHCenter
                text: "No matching files or folders"
                font.pixelSize: 13
                color: root.theme.textMuted
            }

            // Footer Hints
            RowLayout {
                Layout.fillWidth: true
                StyledText {
                    text: "Up/Down or Ctrl+j/k: Select   •   Enter: Jump to file/dir   •   Ctrl+Enter: Open file   •   Esc: Close"
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: 11
                    color: root.theme.textSecondary
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }
    }
}
