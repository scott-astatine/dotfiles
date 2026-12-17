pragma ComponentBehavior: Bound

import "../../../core"
import "../../../core/functions"
import "../../../components"
import "../../../services"
import "../../fileExplorer"
import "calendar/calendar_layout.js" as CalendarLayout
import QtQuick
import QtQuick.Layouts

/**
 * Floating Lower-Left Workspace Card:
 *   Segmented Tabs: CAL | TODO · done/total | TIMER
 *   - CAL: Monthly grid (with today highlight) + bottom 3-task mini preview strip
 *   - TODO: Interactive checklist + inline add task bar (keyboard + mouse)
 *   - TIMER: Unified Pomodoro & Stopwatch powered by TimerService
 */
ChamferedFrame {
    id: root
    chamfer: 14
    borderWidth: focusedPane ? 1.8 : 1.3
    property bool focusedPane: false
    property int currentTab: 0 // 0 = CAL, 1 = TODO, 2 = TIMER
    property int selectedTodoIdx: 0
    property int monthShift: 0
    property int timerMode: 0 // 0 = Pomodoro, 1 = Stopwatch

    readonly property int todoTotal: Todo.list.length
    readonly property int todoDone: {
        let count = 0;
        for (let i = 0; i < Todo.list.length; i++) {
            if (Todo.list[i].done) count++;
        }
        return count;
    }

    readonly property var viewingDate: CalendarLayout.getDateInXMonthsTime(monthShift)
    readonly property var calendarGrid: CalendarLayout.getCalendarLayout(viewingDate, monthShift === 0)
    readonly property var weekDays: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
    readonly property int visibleCalendarCells: {
        if (!calendarGrid || !calendarGrid[5]) return 35;
        for (let c = 0; c < 7; c++) {
            if ((calendarGrid[5][c]?.today ?? -1) >= 0) return 42;
        }
        return 35;
    }

    function cycleTab() {
        currentTab = (currentTab + 1) % 3;
    }

    function focusAddTask() {
        currentTab = 1;
        todoInput.forceActiveFocus();
    }

    function moveSelection(delta) {
        if (currentTab === 1 && Todo.list.length > 0) {
            selectedTodoIdx = Math.max(0, Math.min(Todo.list.length - 1, selectedTodoIdx + delta));
        } else if (currentTab === 0) {
            monthShift += delta;
        }
    }

    function triggerSelected() {
        if (currentTab === 1 && Todo.list.length > 0) {
            const idx = Math.max(0, Math.min(Todo.list.length - 1, selectedTodoIdx));
            if (Todo.list[idx].done) Todo.markUnfinished(idx);
            else Todo.markDone(idx);
        } else if (currentTab === 2) {
            if (timerMode === 0) TimerService.togglePomodoro();
            else TimerService.toggleStopwatch();
        }
    }

    function deleteSelected() {
        if (currentTab === 1 && Todo.list.length > 0) {
            const idx = Math.max(0, Math.min(Todo.list.length - 1, selectedTodoIdx));
            Todo.deleteItem(idx);
            if (selectedTodoIdx >= Todo.list.length) selectedTodoIdx = Math.max(0, Todo.list.length - 1);
        }
    }

    function formatClockSeconds(totalSec) {
        const s = Math.max(0, Math.floor(totalSec));
        const mm = Math.floor(s / 60);
        const ss = s % 60;
        return `${mm < 10 ? "0" : ""}${mm}:${ss < 10 ? "0" : ""}${ss}`;
    }

    function formatStopwatch10ms(t10ms) {
        const ms10 = Math.max(0, Math.floor(t10ms));
        const totalSec = Math.floor(ms10 / 100);
        const cs = ms10 % 100;
        const mm = Math.floor(totalSec / 60);
        const ss = totalSec % 60;
        return `${mm < 10 ? "0" : ""}${mm}:${ss < 10 ? "0" : ""}${ss}.${cs < 10 ? "0" : ""}${cs}`;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 10

        // Segmented Tabs Bar
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            radius: 7
            color: root.theme.floatingBg
            border.width: 1
            border.color: root.theme.cardBorder

            RowLayout {
                anchors.fill: parent
                anchors.margins: 3
                spacing: 4

                SegTabButton {
                    theme: root.theme
                    active: root.currentTab === 0
                    label: "CAL"
                    onClicked: root.currentTab = 0
                }

                SegTabButton {
                    theme: root.theme
                    active: root.currentTab === 1
                    label: `TODO · ${root.todoDone}/${root.todoTotal}`
                    onClicked: root.currentTab = 1
                }

                SegTabButton {
                    theme: root.theme
                    active: root.currentTab === 2
                    label: "TIMER"
                    onClicked: root.currentTab = 2
                }
            }
        }

        // =====================================================================
        // TAB 0: CALENDAR + 3-ITEM MINI TODO STRIP
        // =====================================================================
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.currentTab === 0
            spacing: 6

            // Month navigation row
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                IconNavBtn {
                    theme: root.theme
                    iconText: "chevron_left"
                    onClicked: root.monthShift--
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: `${root.monthShift !== 0 ? "• " : ""}${Qt.formatDateTime(root.viewingDate, "MMMM yyyy")}`
                    font.family: root.theme.uiFont
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: root.theme.textPrimary
                    horizontalAlignment: Text.AlignHCenter

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.monthShift = 0
                    }
                }

                Item { Layout.fillWidth: true }

                IconNavBtn {
                    theme: root.theme
                    iconText: "chevron_right"
                    onClicked: root.monthShift++
                }
            }

            // Weekday Headers
            RowLayout {
                Layout.fillWidth: true
                spacing: 2
                Repeater {
                    model: root.weekDays
                    delegate: Text {
                        required property string modelData
                        Layout.fillWidth: true
                        text: modelData
                        font.family: root.theme.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: root.theme.textMuted
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }

            // 5 or 6 Week Rows (automatically omits trailing all-next-month row)
            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 7
                rowSpacing: 4
                columnSpacing: 2

                Repeater {
                    model: root.visibleCalendarCells
                    delegate: Item {
                        required property int index
                        readonly property int r: Math.floor(index / 7)
                        readonly property int c: index % 7
                        readonly property var cell: (root.calendarGrid && root.calendarGrid[r] && root.calendarGrid[r][c])
                            ? root.calendarGrid[r][c]
                            : ({ day: "", today: -1 })
                        readonly property bool isToday: cell.today === 1
                        readonly property bool isCurrentMonth: cell.today >= 0

                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Rectangle {
                            anchors.centerIn: parent
                            width: Math.min(parent.width - 4, 34)
                            height: Math.min(parent.height - 4, 30)
                            radius: 7
                            color: parent.isToday
                                ? root.theme.accentPrimary
                                : (dayMouse.containsMouse ? root.theme.hoverRowBg : "transparent")

                            Text {
                                anchors.centerIn: parent
                                text: String(parent.parent.cell.day ?? "")
                                font.family: root.theme.monoFont
                                font.pixelSize: 12
                                font.weight: parent.parent.isToday ? Font.Bold : Font.Normal
                                color: parent.parent.isToday
                                    ? root.theme.accentForeground
                                    : (parent.parent.isCurrentMonth ? root.theme.textPrimary : root.theme.textMuted)
                                opacity: parent.parent.isCurrentMonth ? 1.0 : 0.45
                            }
                        }

                        MouseArea {
                            id: dayMouse
                            anchors.fill: parent
                            hoverEnabled: true
                        }
                    }
                }
            }

            // Thin divider + Compact Bottom 3-Item TODO Preview Strip
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: root.theme.dividerColor
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 24
                spacing: 6

                Repeater {
                    model: Math.min(3, Todo.list.length)
                    delegate: Rectangle {
                        required property int index
                        readonly property var task: Todo.list[index]
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        radius: 4
                        color: miniTaskMouse.containsMouse ? root.theme.hoverRowBg : "transparent"

                        Text {
                            anchors.fill: parent
                            anchors.leftMargin: 4
                            anchors.rightMargin: 4
                            verticalAlignment: Text.AlignVCenter
                            text: `${parent.task.done ? "[✓]" : "[ ]"} ${parent.task.content}`
                            font.family: root.theme.monoFont
                            font.pixelSize: 11
                            color: parent.task.done ? root.theme.textMuted : root.theme.textSecondary
                            elide: Text.ElideRight
                        }

                        MouseArea {
                            id: miniTaskMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.currentTab = 1
                        }
                    }
                }

                Text {
                    visible: Todo.list.length === 0
                    Layout.fillWidth: true
                    text: Translation.tr("No active tasks — press 'a' to add")
                    font.family: root.theme.monoFont
                    font.pixelSize: 11
                    color: root.theme.textMuted
                    horizontalAlignment: Text.AlignHCenter

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.focusAddTask()
                    }
                }
            }
        }

        // =====================================================================
        // TAB 1: INTERACTIVE TODO MANAGER
        // =====================================================================
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.currentTab === 1
            spacing: 8

            ListView {
                id: todoListView
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 5
                model: Todo.list

                delegate: Rectangle {
                    id: todoRow
                    required property var modelData
                    required property int index
                    width: todoListView.width
                    height: 32
                    radius: 6
                    readonly property bool isSelected: root.focusedPane && index === root.selectedTodoIdx
                    color: isSelected
                        ? root.theme.pillBg
                        : (rowMouse.containsMouse ? root.theme.hoverRowBg : root.theme.floatingBg)
                    border.width: 1
                    border.color: isSelected
                        ? root.theme.accentPrimary
                        : root.theme.cardBorder

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8

                        Text {
                            text: todoRow.modelData.done ? "[✓]" : "[ ]"
                            font.family: root.theme.monoFont
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            color: todoRow.modelData.done ? root.theme.accentPrimary : root.theme.textMuted
                        }

                        Text {
                            Layout.fillWidth: true
                            text: todoRow.modelData.content
                            font.family: root.theme.uiFont
                            font.pixelSize: 13
                            font.strikeout: Boolean(todoRow.modelData.done)
                            color: todoRow.modelData.done ? root.theme.textMuted : root.theme.textPrimary
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            Layout.preferredWidth: 20
                            Layout.preferredHeight: 20
                            radius: 4
                            visible: rowMouse.containsMouse || todoRow.isSelected
                            color: delMouse.containsMouse ? root.theme.dangerBg : "transparent"

                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "close"
                                iconSize: 14
                                color: delMouse.containsMouse ? root.theme.dangerColor : root.theme.textMuted
                            }

                            MouseArea {
                                id: delMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Todo.deleteItem(todoRow.index)
                            }
                        }
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        z: -1
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.selectedTodoIdx = todoRow.index;
                            if (todoRow.modelData.done) Todo.markUnfinished(todoRow.index);
                            else Todo.markDone(todoRow.index);
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: Todo.list.length === 0
                    text: Translation.tr("ZERO TASKS QUEUED")
                    font.family: root.theme.monoFont
                    font.pixelSize: 12
                    color: root.theme.textMuted
                }
            }

            // Inline Add Task Input
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: 7
                color: root.theme.inputBg
                border.width: 1
                border.color: todoInput.activeFocus ? root.theme.accentPrimary : root.theme.cardBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 6

                    Text {
                        text: "+"
                        font.family: root.theme.monoFont
                        font.pixelSize: 14
                        font.weight: Font.Bold
                        color: root.theme.accentPrimary
                    }

                    TextInput {
                        id: todoInput
                        Layout.fillWidth: true
                        font.family: root.theme.uiFont
                        font.pixelSize: 13
                        color: root.theme.textPrimary
                        clip: true
                        Keys.onReturnPressed: {
                            const txt = text.trim();
                            if (txt.length > 0) {
                                Todo.addTask(txt);
                                text = "";
                            }
                        }
                        Keys.onEscapePressed: focus = false

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: Translation.tr("Add task and press Enter...")
                            font: todoInput.font
                            color: root.theme.textMuted
                            visible: todoInput.text.length === 0
                        }
                    }
                }
            }
        }

        // =====================================================================
        // TAB 2: POMODORO & STOPWATCH TIMER
        // =====================================================================
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.currentTab === 2
            spacing: 10

            // Sub-mode switcher
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SegTabButton {
                    theme: root.theme
                    active: root.timerMode === 0
                    label: TimerService.pomodoroBreak ? "POMO · BREAK" : "POMO · FOCUS"
                    onClicked: root.timerMode = 0
                }
                SegTabButton {
                    theme: root.theme
                    active: root.timerMode === 1
                    label: "STOPWATCH"
                    onClicked: root.timerMode = 1
                }
            }

            // Central Readout Box
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 10
                color: root.theme.floatingBg
                border.width: 1
                border.color: ColorUtils.applyAlpha(root.theme.accentPrimary, 0.3)

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 4

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.timerMode === 0
                            ? root.formatClockSeconds(TimerService.pomodoroSecondsLeft)
                            : root.formatStopwatch10ms(TimerService.stopwatchTime)
                        font.family: root.theme.monoFont
                        font.pixelSize: 34
                        font.weight: Font.Bold
                        color: root.theme.accentPrimary
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.timerMode === 0
                            ? `CYCLE ${TimerService.pomodoroCycle + 1}/${TimerService.cyclesBeforeLongBreak}`
                            : `${TimerService.stopwatchLaps.length} LAPS`
                        font.family: root.theme.monoFont
                        font.pixelSize: 11
                        color: root.theme.textMuted
                    }
                }
            }

            // Action Controls
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: 7
                    readonly property bool isRunning: root.timerMode === 0 ? TimerService.pomodoroRunning : TimerService.stopwatchRunning
                    color: isRunning ? root.theme.pillBg : root.theme.floatingBg
                    border.width: 1
                    border.color: isRunning ? root.theme.accentPrimary : root.theme.cardBorder

                    Text {
                        anchors.centerIn: parent
                        text: parent.isRunning ? "PAUSE" : "START"
                        font.family: root.theme.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: parent.isRunning ? root.theme.accentPrimary : root.theme.textPrimary
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.timerMode === 0) TimerService.togglePomodoro();
                            else TimerService.toggleStopwatch();
                        }
                    }
                }

                Rectangle {
                    visible: root.timerMode === 1
                    Layout.preferredWidth: 72
                    Layout.preferredHeight: 32
                    radius: 7
                    color: root.theme.floatingBg
                    border.width: 1
                    border.color: root.theme.cardBorder

                    Text {
                        anchors.centerIn: parent
                        text: "LAP"
                        font.family: root.theme.monoFont
                        font.pixelSize: 12
                        color: root.theme.textSecondary
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: TimerService.stopwatchRecordLap()
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 72
                    Layout.preferredHeight: 32
                    radius: 7
                    color: root.theme.floatingBg
                    border.width: 1
                    border.color: root.theme.cardBorder

                    Text {
                        anchors.centerIn: parent
                        text: "RESET"
                        font.family: root.theme.monoFont
                        font.pixelSize: 12
                        color: root.theme.textSecondary
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.timerMode === 0) TimerService.resetPomodoro();
                            else TimerService.stopwatchReset();
                        }
                    }
                }
            }
        }
    }

    component SegTabButton: Rectangle {
        id: stBtn
        required property var theme
        required property bool active
        required property string label
        signal clicked()

        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: 5
        color: active
            ? root.theme.accentPrimary
            : (stMouse.containsMouse ? root.theme.hoverRowBg : "transparent")

        Behavior on color { ColorAnimation { duration: 120 } }

        Text {
            anchors.centerIn: parent
            text: stBtn.label
            font.family: root.theme.monoFont
            font.pixelSize: 11
            font.weight: stBtn.active ? Font.Bold : Font.Medium
            color: stBtn.active ? root.theme.accentForeground : root.theme.textPrimary
            opacity: stBtn.active ? 1.0 : 0.85
            elide: Text.ElideRight
        }

        MouseArea {
            id: stMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: stBtn.clicked()
        }
    }

    component IconNavBtn: Rectangle {
        id: navBtn
        required property var theme
        required property string iconText
        signal clicked()

        Layout.preferredWidth: 24
        Layout.preferredHeight: 24
        radius: 5
        color: navMouse.containsMouse ? root.theme.hoverRowBg : "transparent"

        MaterialSymbol {
            anchors.centerIn: parent
            text: navBtn.iconText
            iconSize: 16
            color: navMouse.containsMouse ? root.theme.accentPrimary : root.theme.textSecondary
        }

        MouseArea {
            id: navMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: navBtn.clicked()
        }
    }
}
