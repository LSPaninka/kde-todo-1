/*
 * TaskItem.qml - delegate for a single task inside a category list.
 *
 * Shows:
 *   - Colored stripe on the left (category color)
 *   - Checkbox (toggles done)
 *   - Title + priority badge
 *   - Expand button (shows description and subtasks) — only when there is
 *     something to expand (a description and/or subtasks)
 *   - Edit button (emits editRequested) — subtasks are edited there now
 *   - Archive button (store.archiveTask)
 *   - Read-only subtask rows (checkbox toggles done; edit happens in the modal)
 *
 * Expansion state is owned by the parent view (via _isExpanded/_setExpanded)
 * so it survives store bumps that recreate delegates — toggling a checkbox no
 * longer collapses the open cards.
 */

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid

Rectangle {
    id: item

    property var task             // plain task object snapshot
    property var store
    property var ownerView        // parent view: owns persistent expand state
    property color catColor: "#7f8c8d"
    property bool expanded: false

    // Manual ordering (CategoryView): the ListReorder controller and this
    // row's index. Without a controller (Global view) no grip is shown.
    property var reorder: null
    property int rowIndex: -1

    // "Now", ticked every minute by the view, for the relative age.
    property real now: Date.now()

    // "Hace 5min" / "Hace 7h" / "Hace 25d" / "Hace 1m 7d" (calendar months).
    function _ageText() {
        var c = task ? Number(task.createdAt) || 0 : 0;
        if (c <= 0) return "";
        var diff = now - c;
        if (diff < 60000) return i18n("Ahora");
        var mins = Math.floor(diff / 60000);
        if (mins < 60) return i18n("Hace %1min", mins);
        var hours = Math.floor(mins / 60);
        if (hours < 24) return i18n("Hace %1h", hours);
        var a = new Date(c), b = new Date(now);
        var months = (b.getFullYear() - a.getFullYear()) * 12 + (b.getMonth() - a.getMonth());
        var anchor = _addMonths(a, months);
        if (anchor.getTime() > now) anchor = _addMonths(a, --months);
        var days = Math.floor((now - anchor.getTime()) / 86400000);
        if (months <= 0) return i18n("Hace %1d", Math.floor(diff / 86400000));
        return days > 0 ? i18n("Hace %1m %2d", months, days) : i18n("Hace %1m", months);
    }
    // Same day-of-month `n` months later, clamped (31/1 + 1 month → 28/2).
    function _addMonths(d, n) {
        var y = d.getFullYear(), m = d.getMonth() + n;
        var last = new Date(y, m + 1, 0).getDate();
        return new Date(y, m, Math.min(d.getDate(), last),
                        d.getHours(), d.getMinutes(), d.getSeconds(), d.getMilliseconds());
    }

    // Bumped by the view's "expand all / collapse all" buttons. When it
    // changes, re-read the (now updated) persistent state. New delegates read
    // the persistent state on creation (Component.onCompleted).
    property int expandSignal: 0
    onExpandSignalChanged: expanded = item._readExpanded()
    Component.onCompleted: expanded = item._readExpanded()

    function _readExpanded() {
        if (ownerView && task && ownerView._isExpanded) return ownerView._isExpanded(task.id);
        return false;
    }
    function _storeExpanded(v) {
        expanded = v;
        if (ownerView && task && ownerView._setExpanded) ownerView._setExpanded(task.id, v);
    }

    readonly property bool _hasSubtasks: task && task.subtasks && task.subtasks.length > 0
    readonly property bool _hasDescription: task && task.description && task.description.length > 0
    readonly property bool _hasDetail: _hasSubtasks || _hasDescription

    signal editRequested(var task)
    // Jira-link feature (only used when Plasmoid.configuration.todoJiraLink).
    signal linkJiraRequested(var task)
    signal openJiraRequested(var task)

    width: parent ? parent.width : 0
    implicitHeight: col.implicitHeight + Kirigami.Units.smallSpacing * 2
    radius: 4
    color: Qt.rgba(1, 1, 1, 0.04)
    // Live drag (ListReorder): the grabbed row follows the pointer, the rows
    // it passes slide out of the way; both animate except the grabbed row
    // while it's being carried.
    readonly property bool _dragged: !!reorder && reorder.isDragged(rowIndex)
    z: _dragged ? 10 : 0
    transform: Translate {
        y: item.reorder ? item.reorder.offsetFor(item.rowIndex) : 0
        Behavior on y {
            enabled: !(item._dragged && !item.reorder.settling)
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
        }
    }
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.08)

    // Left color stripe.
    Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 4
        radius: 2
        color: item.catColor
    }

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 10
        anchors.rightMargin: Kirigami.Units.smallSpacing
        anchors.topMargin: Kirigami.Units.smallSpacing
        anchors.bottomMargin: Kirigami.Units.smallSpacing
        spacing: Kirigami.Units.smallSpacing

        // -------- Header row --------
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            ReorderHandle {
                controller: item.reorder
                index: item.rowIndex
                Layout.alignment: Qt.AlignVCenter
            }

            PlasmaComponents3.CheckBox {
                checked: item.task ? item.task.done : false
                onToggled: item.store.toggleTaskDone(item.task.id)
            }

            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: item.task ? item.task.title : ""
                // Show the full title (soft wrap) when expanded; otherwise
                // keep a single elided line so collapsed cards stay compact.
                elide: item.expanded ? Text.ElideNone : Text.ElideRight
                wrapMode: item.expanded ? Text.WordWrap : Text.NoWrap
                font.strikeout: item.task && item.task.done
                opacity: item.task && item.task.done ? 0.6 : 1.0
            }

            // How long ago it was created; the exact date on hover.
            PlasmaComponents3.Label {
                id: ageLabel
                visible: text.length > 0
                text: item._ageText()
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                opacity: 0.55
                HoverHandler { id: ageHover }
                PlasmaComponents3.ToolTip.text: item.task && item.task.createdAt
                        ? i18n("Creada el %1", Qt.locale().toString(new Date(item.task.createdAt), "dd/MM/yyyy hh:mm"))
                        : ""
                PlasmaComponents3.ToolTip.visible: ageHover.hovered
                PlasmaComponents3.ToolTip.delay: 400
            }

            // Jira-link button (left of the priority badge). Same raised style
            // as the "New…" button so it stands out; "–" when unlinked, the
            // issue key (e.g. CP-123) once linked. Normal (non-bold) weight.
            PlasmaComponents3.Button {
                visible: Plasmoid.configuration.todoJiraLink && item.task
                text: (item.task && item.task.jiraKey) ? item.task.jiraKey : "–"
                onClicked: {
                    if (item.task && item.task.jiraKey) item.openJiraRequested(item.task);
                    else item.linkJiraRequested(item.task);
                }
                PlasmaComponents3.ToolTip.text: (item.task && item.task.jiraKey)
                        ? i18n("Subtarea de Jira %1 — click para ver el detalle", item.task.jiraKey)
                        : i18n("Anexar una subtarea de Jira")
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.delay: 500
            }

            PriorityBadge {
                visible: Plasmoid.configuration.showPriorityIcons && item.task
                level: item.task ? item.task.priority : "M"
            }

            PlasmaComponents3.ToolButton {
                visible: item._hasDetail
                icon.name: item.expanded ? "go-up" : "go-down"
                onClicked: item._storeExpanded(!item.expanded)
                PlasmaComponents3.ToolTip.text: item.expanded
                        ? i18n("Collapse") : i18n("Expand")
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.delay: 500
            }

            PlasmaComponents3.ToolButton {
                icon.name: "document-edit"
                onClicked: item.editRequested(item.task)
                PlasmaComponents3.ToolTip.text: i18n("Edit task")
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.delay: 500
            }

            PlasmaComponents3.ToolButton {
                icon.name: "archive-insert"
                onClicked: item.store.archiveTask(item.task.id)
                PlasmaComponents3.ToolTip.text: i18n("Send to archive")
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.delay: 500
            }
        }

        // -------- Description --------
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.iconSizes.small
            text: item.task ? item.task.description : ""
            wrapMode: Text.WordWrap
            visible: item.expanded && item._hasDescription
            // Gray tint preserved via opacity, italic removed.
            opacity: 0.75
            font.italic: false
        }

        // -------- Subtasks (read-only; edited in the task modal) --------
        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.iconSizes.small
            spacing: 2
            visible: item.expanded && item._hasSubtasks

            Repeater {
                model: item._hasSubtasks ? item.task.subtasks.length : 0
                delegate: RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing
                    property var sub: item.task.subtasks[index]

                    PlasmaComponents3.CheckBox {
                        checked: sub.done
                        onToggled: item.store.toggleSubtaskDone(item.task.id, sub.id)
                    }
                    PlasmaComponents3.Label {
                        Layout.fillWidth: true
                        text: sub.title
                        elide: Text.ElideRight
                        font.strikeout: sub.done
                        opacity: sub.done ? 0.55 : 1.0
                    }
                    PriorityBadge {
                        visible: Plasmoid.configuration.showPriorityIcons
                        level: sub.priority
                    }
                }
            }
        }
    }

    // Outline on the row being carried.
    Rectangle {
        anchors.fill: parent
        z: 19
        visible: item._dragged
        color: "transparent"
        radius: item.radius
        border.width: 2
        border.color: Kirigami.Theme.highlightColor
    }

    // Shift + drag from anywhere on the row. Without Shift the press is
    // rejected and reaches the buttons / checkbox / row click underneath.
    ReorderDragArea {
        anchors.fill: parent
        z: 20
        enabled: !!item.reorder
        requireShift: true
        controller: item.reorder
        index: item.rowIndex
    }
}
