/*
 * JiraIssueItem.qml - delegate for a single Jira issue.
 *
 *  [type] [KEY-123]  Summary text...        [priority]  [status]
 *                    ↳ Parent: PARENT-12 — parent summary
 *                    [====== consumed-hours bar ======]  8h / 10h
 *
 * Left click: open the detail modal (via the `activated` signal).
 * Right click: context menu to change the issue's status (available
 * transitions), walk it to TEST QA through every status of the configured
 * route ("Pasar a …", JiraStore.moveToQa) or open it in Jira.
 *
 * The row is tinted soft red for Error/Bug issues (or sub-tasks of an Error
 * user story) and in the configured color when the summary has one of the
 * highlight words (JiraStore.highlightFor). On the right: when it was
 * created and how long ago ("22/12 10:30" over "hace 2d y 6h").
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

Rectangle {
    id: item

    property var issue        // normalized issue from JiraStore
    property var jira: null   // the JiraStore (for transitions)
    property string cfgPrefix: "jira"

    // Emitted on left click; JiraView opens the detail modal.
    signal activated(var issue)

    // "Now", ticked every minute by JiraView so the relative age stays fresh.
    property real now: Date.now()

    // Drag-to-reorder: the list's ListReorder controller and this row's index.
    property var reorder: null
    property int rowIndex: -1

    // Highlight tint ("" = none).
    readonly property string _hlKind: jira ? (jira.version, jira.highlightFor(issue)) : ""
    readonly property color _hlColor: _hlKind ? jira.highlightColor(_hlKind) : "transparent"

    function _createdMs() {
        if (!issue || !issue.created) return NaN;
        return new Date(issue.created).getTime();
    }
    function _createdText() {
        var t = _createdMs();
        return isNaN(t) ? "" : Qt.locale().toString(new Date(t), "dd/MM hh:mm");
    }
    // "hace 2d y 6h" / "hace 5h y 10m" / "hace 25m".
    function _ageText() {
        var t = _createdMs();
        if (isNaN(t)) return "";
        var mins = Math.floor((now - t) / 60000);
        if (mins < 1) return i18n("recién");
        var d = Math.floor(mins / 1440);
        var h = Math.floor((mins % 1440) / 60);
        var m = mins % 60;
        if (d > 0) return h > 0 ? i18n("hace %1d y %2h", d, h) : i18n("hace %1d", d);
        if (h > 0) return m > 0 ? i18n("hace %1h y %2m", h, m) : i18n("hace %1h", h);
        return i18n("hace %1m", m);
    }

    // Right-click menu state (transitions fetched lazily).
    property var _transitions: []
    property bool _transitionsLoading: false

    width: parent ? parent.width : 0
    implicitHeight: outer.implicitHeight + Kirigami.Units.smallSpacing * 2
    radius: 4
    color: _hlKind
           ? Qt.rgba(_hlColor.r, _hlColor.g, _hlColor.b, cardMouse.containsMouse ? 0.22 : 0.14)
           : (cardMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.04))
    border.width: 1
    border.color: _hlKind ? Qt.rgba(_hlColor.r, _hlColor.g, _hlColor.b, 0.45)
                          : Qt.rgba(1, 1, 1, 0.08)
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

    // -------- Consumed-hours helpers (calculated strategy) --------
    // remaining = max(0, original - spent), so consumed = min(spent, original)
    // and the bar never exceeds 100% even when time is overrun.
    readonly property int _origSec:  issue && issue.originalSec ? issue.originalSec : 0
    readonly property int _spentSec: issue && issue.spentSec  ? issue.spentSec  : 0
    readonly property real _progress: _origSec > 0 ? Math.min(1, _spentSec / _origSec) : 0
    readonly property bool _hasEstimate: _origSec > 0

    function _fmtH(sec) {
        if (!sec || sec <= 0) return "0h";
        var h = Math.floor(sec / 3600);
        var m = Math.floor((sec % 3600) / 60);
        if (h > 0 && m > 0) return h + "h " + m + "m";
        if (h > 0) return h + "h";
        return m + "m";
    }
    function _barColor() {
        if (_spentSec > _origSec) return "#e74c3c";   // overrun
        if (_progress >= 0.9) return "#e67e22";
        if (_progress >= 0.7) return "#f1c40f";
        return "#2ecc71";
    }

    // A user-configured color for this exact status name (case-insensitive)
    // wins over Jira's own colorName mapping. Returns "" if none is set.
    function _configuredStatusColor(statusName) {
        var s = (statusName || "").trim().toLowerCase();
        if (!s) return "";
        var names  = Plasmoid.configuration[cfgPrefix+"StatusNames"]  || [];
        var colors = Plasmoid.configuration[cfgPrefix+"StatusColors"] || [];
        for (var i = 0; i < names.length; i++) {
            if ((names[i] || "").trim().toLowerCase() === s) {
                var c = (colors[i] || "").trim();
                if (c.length > 0) return c;
            }
        }
        return "";
    }

    function _statusColor(name) {
        // A per-status override configured by the user takes precedence.
        var cfg = _configuredStatusColor(issue ? issue.statusName : "");
        if (cfg) return cfg;
        // Map Jira's named colorName to a real RGB. Jira returns names
        // like "blue-gray", "yellow", "green", "warm-red", etc.
        switch ((name || "").toLowerCase()) {
            case "blue-gray":
            case "medium-gray": return "#42526e";
            case "yellow":      return "#f5a623";
            case "green":       return "#2ecc71";
            case "brown":       return "#8b572a";
            case "warm-red":    return "#e74c3c";
            case "purple":      return "#9b59b6";
            case "blue":        return "#3498db";
        }
        // Fallback by category.
        switch (issue && issue.statusCat) {
            case "new":           return "#42526e";
            case "indeterminate": return "#f5a623";
            case "done":          return "#2ecc71";
        }
        return "#7f8c8d";
    }

    function _typeBadge(name, isSub) {
        if (isSub) return "↳";
        var n = (name || "").toLowerCase();
        if (n.indexOf("story") >= 0)   return "S";
        if (n.indexOf("bug") >= 0)     return "B";
        if (n.indexOf("epic") >= 0)    return "E";
        if (n.indexOf("task") >= 0)    return "T";
        return (name || "?").substring(0, 1).toUpperCase();
    }

    function _typeColor(name, isSub) {
        if (isSub) return "#5e6c84";
        var n = (name || "").toLowerCase();
        if (n.indexOf("story") >= 0) return "#65ba43";
        if (n.indexOf("bug") >= 0)   return "#e5493a";
        if (n.indexOf("epic") >= 0)  return "#904ee2";
        if (n.indexOf("task") >= 0)  return "#4bade8";
        return "#7f8c8d";
    }

    // -------- Right-click menu --------
    function _openContextMenu(x, y) {
        item._transitions = [];
        item._transitionsLoading = true;
        ctxMenu.x = x;
        ctxMenu.y = y;
        ctxMenu.open();
        if (jira && issue) {
            jira.fetchTransitions(issue.key, function(ok, arr) {
                item._transitionsLoading = false;
                item._transitions = ok ? arr : [];
            });
        } else {
            item._transitionsLoading = false;
        }
    }

    function _applyTransition(id) {
        if (!jira || !issue) return;
        jira.transitionIssue(issue.key, id, function(ok, err) {
            if (ok) jira.fetch();
        });
    }

    MouseArea {
        id: cardMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (mouse) => {
            if (mouse.button === Qt.MiddleButton) {
                // Middle click opens the issue directly in the browser.
                if (issue && issue.url) Qt.openUrlExternally(issue.url);
            } else if (mouse.button === Qt.RightButton) {
                item._openContextMenu(mouse.x, mouse.y);
            } else {
                item.activated(issue);
            }
        }
    }

    QQC2.Menu {
        id: ctxMenu

        QQC2.MenuItem {
            text: i18n("Ver detalle")
            icon.name: "dialog-information"
            onTriggered: item.activated(issue)
        }

        QQC2.Menu {
            id: stateMenu
            title: i18n("Cambiar estado")
            enabled: !item._transitionsLoading && item._transitions.length > 0

            QQC2.MenuItem {
                text: i18n("Cargando…")
                enabled: false
                visible: item._transitionsLoading
                height: visible ? implicitHeight : 0
            }
            QQC2.MenuItem {
                text: i18n("(sin transiciones)")
                enabled: false
                visible: !item._transitionsLoading && item._transitions.length === 0
                height: visible ? implicitHeight : 0
            }
            Instantiator {
                model: item._transitions
                delegate: QQC2.MenuItem {
                    text: modelData.toStatus
                          ? (modelData.name + " → " + modelData.toStatus)
                          : modelData.name
                    onTriggered: {
                        item._applyTransition(modelData.id);
                        ctxMenu.close();
                    }
                }
                onObjectAdded: function(index, object) { stateMenu.insertItem(index, object); }
                onObjectRemoved: function(index, object) { stateMenu.removeItem(object); }
            }
        }

        // Walk the sub-task to the end of the configured route (TEST QA),
        // one transition per status.
        QQC2.MenuItem {
            readonly property bool can: (jira ? (jira.version, jira.canMoveToQa(issue)) : false)
            visible: can
            height: visible ? implicitHeight : 0
            enabled: jira && !jira.opRunning
            text: jira ? i18n("Pasar a %1", jira.qaTarget()) : ""
            icon.name: "go-next-skip"
            onTriggered: { if (jira && issue) jira.moveToQa(issue, null); }
        }

        QQC2.MenuSeparator {}

        QQC2.MenuItem {
            text: i18n("Ver en Jira")
            icon.name: "internet-services"
            onTriggered: { if (issue && issue.url) Qt.openUrlExternally(issue.url); }
        }
    }

    RowLayout {
      id: outer
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.leftMargin: Kirigami.Units.smallSpacing
      anchors.rightMargin: Kirigami.Units.smallSpacing
      anchors.topMargin: Kirigami.Units.smallSpacing
      spacing: Kirigami.Units.smallSpacing

      ColumnLayout {
        id: col
        Layout.fillWidth: true
        spacing: 2

        // -------- Header row --------
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            ReorderHandle {
                controller: item.reorder
                index: item.rowIndex
                Layout.alignment: Qt.AlignVCenter
            }

            // Issuetype badge
            Rectangle {
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                radius: 3
                color: item._typeColor(issue ? issue.issuetype : "", issue ? issue.isSubtask : false)
                Text {
                    anchors.centerIn: parent
                    text: item._typeBadge(issue ? issue.issuetype : "", issue ? issue.isSubtask : false)
                    color: "white"
                    font.bold: true
                    font.pixelSize: 12
                }
            }

            // Issue key (monospace)
            PlasmaComponents3.Label {
                text: issue ? issue.key : ""
                font.family: "monospace"
                font.bold: true
                opacity: 0.9
            }

            // Summary
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: issue ? issue.summary : ""
                elide: Text.ElideRight
            }

            // Priority chip
            Rectangle {
                visible: issue && issue.priority
                Layout.preferredHeight: 18
                Layout.preferredWidth: prioLbl.implicitWidth + 12
                radius: 9
                color: Qt.rgba(1, 1, 1, 0.08)
                border.color: Qt.rgba(1, 1, 1, 0.15)
                border.width: 1
                PlasmaComponents3.Label {
                    id: prioLbl
                    anchors.centerIn: parent
                    text: issue ? issue.priority : ""
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    opacity: 0.9
                }
            }

            // Status chip
            Rectangle {
                Layout.preferredHeight: 20
                Layout.preferredWidth: statusLbl.implicitWidth + 14
                radius: 4
                color: item._statusColor(issue ? issue.statusColor : "")
                PlasmaComponents3.Label {
                    id: statusLbl
                    anchors.centerIn: parent
                    text: issue ? issue.statusName : ""
                    color: "white"
                    font.bold: true
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                }
            }
        }

        // -------- Optional parent line for subtasks --------
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            Layout.leftMargin: 28
            visible: issue && issue.parentKey
            text: issue
                  ? i18n("↳ Parent: %1 — %2", issue.parentKey, issue.parentSummary)
                  : ""
            elide: Text.ElideRight
            opacity: 0.6
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            font.italic: true
        }

        // -------- Consumed-hours progress bar --------
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 28
            Layout.topMargin: 2
            visible: item._hasEstimate
            spacing: Kirigami.Units.smallSpacing

            Rectangle {
                id: barTrack
                Layout.fillWidth: true
                Layout.preferredHeight: 6
                radius: 3
                color: Qt.rgba(1, 1, 1, 0.10)

                Rectangle {
                    width: Math.round(barTrack.width * item._progress)
                    height: parent.height
                    radius: 3
                    color: item._barColor()
                }
            }

            PlasmaComponents3.Label {
                text: item._fmtH(item._spentSec) + " / " + item._fmtH(item._origSec)
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                opacity: 0.7
            }
        }
    }

      // -------- Created: date over relative age --------
      ColumnLayout {
        visible: item._createdText().length > 0
        Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
        spacing: 0
        PlasmaComponents3.Label {
            Layout.alignment: Qt.AlignRight
            text: item._createdText()
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            opacity: 0.8
        }
        PlasmaComponents3.Label {
            Layout.alignment: Qt.AlignRight
            text: item._ageText()
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            opacity: 0.55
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
