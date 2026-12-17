/*
 * FullRepresentation.qml - popup contents.
 *
 * Header   : title, week nav (← Today →), week label, view-mode toggle
 *            (9h ↔ 24h), sync ↻, debug ⓘ, pin 📌.
 * Body     : WorklogCalendar wired to both stores; emits separate
 *            create/edit signals for Jira and Clockify entries.
 * Footer   : week-total + (in jira-clockify mode) "Sync Jira → Clockify"
 *            button, mode hamburger menu (Jira / Jira-Clockify / Clockify),
 *            Configure… button.
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

Item {
    id: full

    property var jiraStore
    property var jira2Store
    property var clockifyStore
    property var googleStore
    // The PlasmoidItem root (main.qml); used to react to `expanded`.
    property var plasmoidItem

    property date currentWeekStart: _sundayOf(new Date())
    readonly property int _vJira: jiraStore ? jiraStore.version : 0
    readonly property int _vJira2: jira2Store ? jira2Store.version : 0
    readonly property int _vClockify: clockifyStore ? clockifyStore.version : 0
    readonly property int _vGoogle: googleStore ? googleStore.version : 0

    // Second Jira instance is active only when enabled and we're in a mode
    // that shows Jira.
    readonly property bool _showJira2:
        Plasmoid.configuration.jira2Enabled === true && _showJira && !!jira2Store

    // Whether Google Calendar event blocks are shown on the grid.
    readonly property bool _showGoogleEvents:
        Plasmoid.configuration.googleCalEnabled === true

    readonly property string source: Plasmoid.configuration.worklogSource || "jira"
    readonly property bool _isCombined: source === "jira-clockify"
    readonly property bool _showJira: source === "jira" || source === "jira-clockify"
    readonly property bool _showClockify: source === "clockify" || source === "jira-clockify"

    // Transient status text driven by sync flows. The status label's text
    // is a *binding* on these three values — never assigned imperatively
    // (doing so would clobber the binding, which is what made the message
    // stick previously).
    property string _statusOverride: ""
    property color  _statusOverrideColor: Kirigami.Theme.textColor
    property bool   _statusOverrideHoldsError: false

    Timer {
        id: _clearStatusTimer
        interval: 6000
        onTriggered: {
            full._statusOverride = "";
            full._statusOverrideHoldsError = false;
        }
    }
    function _setStatus(text, isError) {
        _statusOverride = text;
        _statusOverrideColor = isError ? Kirigami.Theme.negativeTextColor
                                        : Kirigami.Theme.positiveTextColor;
        _statusOverrideHoldsError = !!isError;
        _clearStatusTimer.restart();
    }

    function _sundayOf(d) {
        var c = new Date(d);
        c.setHours(0, 0, 0, 0);
        c.setDate(c.getDate() - c.getDay());
        return c;
    }
    function _formatWeekLabel(start) {
        var end = new Date(start.getTime() + 6 * 24 * 60 * 60 * 1000);
        var months = ["Ene","Feb","Mar","Abr","May","Jun","Jul","Ago","Sep","Oct","Nov","Dic"];
        return start.getDate() + " " + months[start.getMonth()] + " — " +
               end.getDate()   + " " + months[end.getMonth()] + " " + end.getFullYear();
    }

    // The bottom panel (below the calendar) is available in EVERY mode and
    // can show one of three views: Sprint/Horas rings, subtask table, or
    // monthly heatmap. A vertical switch on its right cycles between them
    // (order: rings → subtasks → heatmap). The whole panel can be hidden
    // via worklogShowSprintGauges (master toggle). The middle view is
    // gated by worklogShowSubtaskTable so users who don't want it get the
    // old two-way behaviour.
    readonly property bool _showBottomPanel:
        Plasmoid.configuration.worklogShowSprintGauges !== false
    readonly property bool _showSubtaskTable:
        Plasmoid.configuration.worklogShowSubtaskTable !== false

    // Available views, in switch order. "subtasks" only appears when the
    // master toggle is on.
    readonly property var _bottomViews: {
        var arr = ["rings"];
        if (_showSubtaskTable) arr.push("subtasks");
        arr.push("heatmap");
        return arr;
    }

    // Effective view. Fall back to "rings" if the saved value is no
    // longer available (e.g. user disabled the subtask table).
    readonly property string _rawBottomView:
        Plasmoid.configuration.worklogBottomView || "rings"
    readonly property string _bottomView:
        _bottomViews.indexOf(_rawBottomView) >= 0 ? _rawBottomView : "rings"
    readonly property bool _bottomIsRings:    _bottomView === "rings"
    readonly property bool _bottomIsSubtasks: _bottomView === "subtasks"
    readonly property bool _bottomIsHeatmap:  _bottomView === "heatmap"

    // The view actually rendered — swapped at the midpoint of the switch
    // animation (see bottomSwitchAnim). Settable (not a binding).
    property string _displayBottomView: "rings"

    function _animateBottomSwitch() {
        if (_bottomView === _displayBottomView) return;
        var oldIdx = _bottomViews.indexOf(_displayBottomView);
        var newIdx = _bottomViews.indexOf(_bottomView);
        if (oldIdx < 0) oldIdx = 0;
        if (newIdx < 0) newIdx = 0;
        bottomSwitchAnim.stop();
        bottomSwitchAnim.dir = (newIdx > oldIdx) ? 1 : -1;
        bottomSwitchAnim.start();
    }

    // Wheel cycles through _bottomViews. Clamps at the ends — no wrap.
    function _cycleBottomView(delta) {
        var idx = _bottomViews.indexOf(_bottomView);
        if (idx < 0) idx = 0;
        var next = idx + (delta > 0 ? 1 : -1);
        if (next < 0) next = 0;
        if (next >= _bottomViews.length) next = _bottomViews.length - 1;
        if (next !== idx) Plasmoid.configuration.worklogBottomView = _bottomViews[next];
    }

    function _refreshCurrentBottomView() {
        if (!_showBottomPanel) return;
        if (_bottomIsRings) {
            if (jiraStore) jiraStore.fetchSprintInfo();
            sprintGauges.startFillAnimation();
        } else if (_bottomIsSubtasks) {
            subtaskTable.refresh();
        } else if (_bottomIsHeatmap) {
            monthHeatmap.refresh();
        }
    }

    function syncNow() {
        if (_showJira     && jiraStore)     jiraStore.fetchWeek(currentWeekStart);
        if (_showJira2    && jira2Store)    jira2Store.fetchWeek(currentWeekStart);
        if (_showClockify && clockifyStore) clockifyStore.fetchWeek(currentWeekStart);
        if (_showGoogleEvents && googleStore) googleStore.fetchWeek(currentWeekStart);
        _refreshCurrentBottomView();
    }

    // Jira → Clockify sync. Each Jira instance copies into its OWN mapped
    // Clockify project (jira1ClockifyProjectId / jira2ClockifyProjectId),
    // so the two never land in the wrong project and their dedup checks
    // don't cross-contaminate. Runs sequentially and reports the totals.
    function syncJiraIntoClockify() {
        if (!clockifyStore) return;
        full._setStatus(i18n("Copiando Jira → Clockify…"), false);
        _clearStatusTimer.stop();
        var billable = Plasmoid.configuration.clockifyBillableDefault !== false;

        var jobs = [];
        if (jiraStore)
            jobs.push({ store: jiraStore, label: i18n("Jira 1"),
                        project: Plasmoid.configuration.jira1ClockifyProjectId || "" });
        if (full._showJira2 && jira2Store)
            jobs.push({ store: jira2Store, label: i18n("Jira 2"),
                        project: Plasmoid.configuration.jira2ClockifyProjectId || "" });

        var totCreated = 0, totSkipped = 0, totFailed = 0;
        var runJob = function(idx) {
            if (idx >= jobs.length) {
                full._setStatus(
                    i18n("Sync terminado: %1 creadas, %2 ya existían, %3 fallaron.",
                         totCreated, totSkipped, totFailed),
                    totFailed > 0);
                if (clockifyStore) clockifyStore.fetchWeek(full.currentWeekStart);
                return;
            }
            var job = jobs[idx];
            clockifyStore.syncFromJira(job.store.worklogs, job.project, billable,
                function(created, skipped, failed) {
                    totCreated += created; totSkipped += skipped; totFailed += failed;
                    runJob(idx + 1);
                });
        };
        runJob(0);
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing
        spacing: Kirigami.Units.smallSpacing

        // -------- Header --------
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Kirigami.Icon {
                source: "view-calendar-week"
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
            }
            PlasmaComponents3.Label {
                text: {
                    if (full.source === "clockify") return i18n("Clockify");
                    if (full.source === "jira-clockify") return i18n("Jira / Clockify");
                    return i18n("Jira Worklog");
                }
                font.bold: true
            }

            PlasmaComponents3.ToolButton {
                icon.name: "go-previous"
                onClicked: {
                    var d = new Date(full.currentWeekStart.getTime());
                    d.setDate(d.getDate() - 7);
                    full.currentWeekStart = d;
                    full.syncNow();
                }
            }
            PlasmaComponents3.Button {
                text: i18n("Hoy")
                onClicked: {
                    full.currentWeekStart = full._sundayOf(new Date());
                    full.syncNow();
                }
            }
            PlasmaComponents3.ToolButton {
                icon.name: "go-next"
                onClicked: {
                    var d = new Date(full.currentWeekStart.getTime());
                    d.setDate(d.getDate() + 7);
                    full.currentWeekStart = d;
                    full.syncNow();
                }
            }

            PlasmaComponents3.Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: full._formatWeekLabel(full.currentWeekStart)
                font.bold: true
            }

            PlasmaComponents3.Button {
                text: Plasmoid.configuration.worklogViewMode === "9h" ? i18n("Modo 9h") : i18n("Modo 24h")
                onClicked: {
                    Plasmoid.configuration.worklogViewMode =
                        Plasmoid.configuration.worklogViewMode === "9h" ? "24h" : "9h";
                }
                PlasmaComponents3.ToolTip.text: i18n("Cambiar entre vista 09:00–18:00 y 00:00–24:00")
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.delay: 500
            }
            PlasmaComponents3.ToolButton {
                icon.name: "view-refresh"
                enabled: (!jiraStore || !jiraStore.loading) && (!clockifyStore || !clockifyStore.loading)
                onClicked: full.syncNow()
                PlasmaComponents3.ToolTip.text: i18n("Sincronizar")
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.delay: 500
            }
            PlasmaComponents3.ToolButton {
                icon.name: "dialog-information"
                onClicked: debugOverlay.visible = true
                PlasmaComponents3.ToolTip.text: i18n("Ver diagnóstico")
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.delay: 500
            }
            // Google Calendar events toggle — shows/hides the red
            // background event blocks. Checkable; persists to kcfg.
            PlasmaComponents3.ToolButton {
                id: googleToggle
                icon.name: "view-calendar"
                checkable: true
                checked: full._showGoogleEvents
                onClicked: Plasmoid.configuration.googleCalEnabled = !Plasmoid.configuration.googleCalEnabled
                PlasmaComponents3.ToolTip.text: i18n("Mostrar / ocultar eventos de Google Calendar")
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.delay: 500
            }
            // Pin button — keeps the popup open until toggled off.
            PlasmaComponents3.ToolButton {
                id: pinBtn
                icon.name: Plasmoid.configuration.worklogPinned ? "window-pin" : "window-unpin"
                checkable: true
                checked: Plasmoid.configuration.worklogPinned === true
                onClicked: {
                    Plasmoid.configuration.worklogPinned = !Plasmoid.configuration.worklogPinned;
                }
                PlasmaComponents3.ToolTip.text: Plasmoid.configuration.worklogPinned
                                                ? i18n("Despinear (cerrar al perder foco)")
                                                : i18n("Pinear (mantener abierto)")
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.delay: 500
            }
        }

        // Status / errors. Pure binding — never assigned imperatively;
        // transient messages go through _setStatus() which writes
        // _statusOverride + restarts the auto-clear timer. The "no
        // message" state still returns a non-breaking space so the line
        // keeps its height and the calendar below doesn't jump up/down.
        PlasmaComponents3.Label {
            id: statusLabel
            Layout.fillWidth: true
            text: {
                if (full._statusOverride.length > 0) return full._statusOverride;
                if (jiraStore && jiraStore.loading) return i18n("Jira: cargando…");
                if (full._showJira2 && jira2Store && jira2Store.loading) return i18n("Jira 2: cargando…");
                if (clockifyStore && clockifyStore.loading) return i18n("Clockify: cargando…");
                if (jiraStore && jiraStore.lastError.length > 0)
                    return i18n("Jira: %1", jiraStore.lastError);
                if (full._showJira2 && jira2Store && jira2Store.lastError.length > 0)
                    return i18n("Jira 2: %1", jira2Store.lastError);
                if (clockifyStore && clockifyStore.lastError.length > 0)
                    return i18n("Clockify: %1", clockifyStore.lastError);
                return " ";   // U+00A0 NO-BREAK SPACE: reserves vertical space.
            }
            color: {
                if (full._statusOverride.length > 0) return full._statusOverrideColor;
                if ((jiraStore && jiraStore.lastError.length > 0) ||
                    (clockifyStore && clockifyStore.lastError.length > 0)) {
                    return Kirigami.Theme.negativeTextColor;
                }
                return Kirigami.Theme.textColor;
            }
            opacity: text === " " ? 0 : 0.8
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
        }

        // -------- Calendar --------
        WorklogCalendar {
            id: cal
            Layout.fillWidth: true
            Layout.fillHeight: true
            jiraStore: full.jiraStore
            jira2Store: full.jira2Store
            clockifyStore: full.clockifyStore
            googleStore: full.googleStore
            weekStart: full.currentWeekStart
            source: full.source
            onCreateJiraRequested:     (dayMs, startMs, endMs) => jiraEditDialog.openCreate(dayMs, startMs, endMs)
            onCreateClockifyRequested: (dayMs, startMs, endMs) => clockifyEditDialog.openCreate(startMs, endMs)
            onEditJiraRequested:       (entry) => jiraEditDialog.openEdit(entry, 0)
            onEditJira2Requested:      (entry) => jiraEditDialog.openEdit(entry, 1)
            onEditClockifyRequested:   (entry) => clockifyEditDialog.openEdit(entry)
            // One handler covers cross-day move, top resize and bottom
            // resize — all three end up as a Jira/Clockify update with
            // a new (start, duration) pair.
            onMoveJiraRequested: function(entry, newStartMs, newDurationSec) {
                if (!jiraStore) return;
                // _setStatus restarts the auto-clear timer; don't stop it
                // here — the message should fade naturally after 6 s while
                // the next status (loading / done) takes over via the
                // binding fallback.
                full._setStatus(i18n("Actualizando worklog Jira…"), false);
                jiraStore.updateWorklog(
                    entry.issueKey,
                    entry.id,
                    new Date(newStartMs),
                    newDurationSec,
                    undefined   // keep existing comment
                );
            }
            onMoveJira2Requested: function(entry, newStartMs, newDurationSec) {
                if (!jira2Store) return;
                full._setStatus(i18n("Actualizando worklog Jira 2…"), false);
                jira2Store.updateWorklog(
                    entry.issueKey,
                    entry.id,
                    new Date(newStartMs),
                    newDurationSec,
                    undefined
                );
            }
            onMoveClockifyRequested: function(entry, newStartMs, newDurationSec) {
                if (!clockifyStore) return;
                full._setStatus(i18n("Actualizando entrada Clockify…"), false);
                var newStart = new Date(newStartMs);
                var newEnd   = new Date(newStartMs + newDurationSec * 1000);
                clockifyStore.updateEntry(
                    entry.id,
                    newStart, newEnd,
                    entry.description,
                    entry.projectId,
                    entry.tagIds,
                    entry.billable
                );
            }
            // Duplicate-button handlers — clone the entry verbatim
            // (same start, same duration, same comment/project/tags/etc).
            // The existing onCreateFinished Connections triggers a
            // refetch so the new block appears alongside the original.
            onDuplicateJiraRequested: function(entry) {
                if (!jiraStore) return;
                full._setStatus(i18n("Duplicando worklog Jira…"), false);
                jiraStore.createWorklog(
                    entry.issueKey,
                    new Date(entry.started),
                    entry.durationSec,
                    entry.comment || ""
                );
            }
            onDuplicateJira2Requested: function(entry) {
                if (!jira2Store) return;
                full._setStatus(i18n("Duplicando worklog Jira 2…"), false);
                jira2Store.createWorklog(
                    entry.issueKey,
                    new Date(entry.started),
                    entry.durationSec,
                    entry.comment || ""
                );
            }
            onDuplicateClockifyRequested: function(entry) {
                if (!clockifyStore) return;
                full._setStatus(i18n("Duplicando entrada Clockify…"), false);
                clockifyStore.createEntry(
                    new Date(entry.started),
                    new Date(entry.started + entry.durationSec * 1000),
                    entry.description || "",
                    entry.projectId || "",
                    entry.tagIds || [],
                    entry.billable === true
                );
            }
        }

        // Central refetch trigger. Any successful mutation (drag-move,
        // modal create/save/delete) lands here and bumps a single
        // fetchWeek. On failure we surface the error in the status line.
        Connections {
            target: jiraStore
            function onUpdateFinished(ok, err) {
                if (ok) full.syncNow();
                else    full._setStatus(i18n("Jira: no se pudo guardar — %1", err), true);
            }
            function onCreateFinished(ok, err) {
                if (ok) full.syncNow();
                else    full._setStatus(i18n("Jira: no se pudo crear — %1", err), true);
            }
            function onDeleteFinished(ok, err) {
                if (ok) full.syncNow();
                else    full._setStatus(i18n("Jira: no se pudo borrar — %1", err), true);
            }
        }
        Connections {
            target: jira2Store
            function onUpdateFinished(ok, err) {
                if (ok) full.syncNow();
                else    full._setStatus(i18n("Jira 2: no se pudo guardar — %1", err), true);
            }
            function onCreateFinished(ok, err) {
                if (ok) full.syncNow();
                else    full._setStatus(i18n("Jira 2: no se pudo crear — %1", err), true);
            }
            function onDeleteFinished(ok, err) {
                if (ok) full.syncNow();
                else    full._setStatus(i18n("Jira 2: no se pudo borrar — %1", err), true);
            }
        }
        Connections {
            target: clockifyStore
            function onUpdateFinished(ok, err) {
                if (ok) full.syncNow();
                else    full._setStatus(i18n("Clockify: no se pudo guardar — %1", err), true);
            }
            function onCreateFinished(ok, err) {
                if (ok) full.syncNow();
                else    full._setStatus(i18n("Clockify: no se pudo crear — %1", err), true);
            }
            function onDeleteFinished(ok, err) {
                if (ok) full.syncNow();
                else    full._setStatus(i18n("Clockify: no se pudo borrar — %1", err), true);
            }
        }

        // -------- Bottom panel: rings ⟷ heatmap, with a vertical switch --
        // Fixed height so the vertical switch on the right never moves and
        // the heatmap (shorter than the rings) sits vertically centered.
        RowLayout {
            Layout.fillWidth: true
            visible: full._showBottomPanel
            spacing: Kirigami.Units.smallSpacing

            // Content area — both views exist; only the displayed one shows.
            // A short slide+fade plays on switch (down for heatmap, up for
            // rings), driven by full._displayBottomView swapping mid-anim.
            Item {
                id: bottomContent
                Layout.fillWidth: true
                Layout.preferredHeight: 200
                clip: true
                transform: Translate { id: bottomSlide }

                SprintGauges {
                    id: sprintGauges
                    anchors.centerIn: parent
                    width: parent.width
                    visible: full._displayBottomView === "rings"
                    jiraStore: full.jiraStore
                }
                SubtaskTable {
                    id: subtaskTable
                    anchors.fill: parent
                    visible: full._displayBottomView === "subtasks"
                    jiraStore: full.jiraStore
                    onSubtaskActivated: function(subtask) {
                        subtaskDetailDialog.openFor(subtask);
                    }
                    onOpenInJiraRequested: function(issueKey) {
                        if (jiraStore) {
                            var url = jiraStore.issueWebUrl(issueKey);
                            if (url.length > 0) Qt.openUrlExternally(url);
                        }
                    }
                    onTransitionRequested: function(subtask, transitionId) {
                        if (!jiraStore) return;
                        full._setStatus(i18n("Cambiando estado de %1…", subtask.key), false);
                        jiraStore.transitionIssue(subtask.key, transitionId, function(ok, err) {
                            if (ok) {
                                full._setStatus(i18n("Estado de %1 actualizado.", subtask.key), false);
                                subtaskTable.refresh();
                            } else {
                                full._setStatus(i18n("No se pudo cambiar el estado: %1", err), true);
                            }
                        });
                    }
                }
                MonthHeatmap {
                    id: monthHeatmap
                    anchors.centerIn: parent
                    width: parent.width
                    visible: full._displayBottomView === "heatmap"
                    clockifyStore: full.clockifyStore
                    jiraStore: full.jiraStore
                    // Clicking a day cell jumps the calendar to that day's week.
                    onDaySelected: function(date) {
                        full.currentWeekStart = full._sundayOf(date);
                        full.syncNow();
                    }
                }

                // Wheel over the bottom panel cycles the view: down moves
                // toward the heatmap end, up toward the rings end. Clamps
                // at the ends. WheelHandler doesn't consume clicks, so
                // heatmap cell clicks / ring / table interaction still
                // work.
                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: function(event) {
                        if (event.angleDelta.y === 0) return;
                        full._cycleBottomView(event.angleDelta.y < 0 ? +1 : -1);
                    }
                }
            }

            // Vertical switch: up to three stacked icon buttons (rings /
            // subtasks / heatmap), pinned to the vertical center of the
            // fixed-height panel.
            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                // Buttons only set the config; the onWorklogBottomViewChanged
                // Connections handles the animation + refresh of the new view.
                PlasmaComponents3.ToolButton {
                    icon.name: "office-chart-ring"
                    checkable: true
                    checked: full._bottomIsRings
                    onClicked: Plasmoid.configuration.worklogBottomView = "rings"
                    PlasmaComponents3.ToolTip.text: i18n("Ver anillos (Sprint / Horas)")
                    PlasmaComponents3.ToolTip.visible: hovered
                    PlasmaComponents3.ToolTip.delay: 500
                }
                PlasmaComponents3.ToolButton {
                    icon.name: "view-list-details"
                    checkable: true
                    checked: full._bottomIsSubtasks
                    visible: full._showSubtaskTable
                    onClicked: Plasmoid.configuration.worklogBottomView = "subtasks"
                    PlasmaComponents3.ToolTip.text: i18n("Ver tabla de subtareas")
                    PlasmaComponents3.ToolTip.visible: hovered
                    PlasmaComponents3.ToolTip.delay: 500
                }
                PlasmaComponents3.ToolButton {
                    icon.name: "view-calendar-month"
                    checkable: true
                    checked: full._bottomIsHeatmap
                    onClicked: Plasmoid.configuration.worklogBottomView = "heatmap"
                    PlasmaComponents3.ToolTip.text: i18n("Ver heatmap mensual")
                    PlasmaComponents3.ToolTip.visible: hovered
                    PlasmaComponents3.ToolTip.delay: 500
                }
            }
        }

        // Switch transition: phase 1 fades the current view out in the
        // direction of travel (positive dir → down, negative → up), swaps
        // the displayed view at opacity 0, then fades the new one in from
        // the opposite side. `dir` is set by _animateBottomSwitch() based
        // on the relative position of the source / target in _bottomViews,
        // so cycling rings → subtasks slides down and subtasks → rings
        // slides up, regardless of how many views are enabled.
        SequentialAnimation {
            id: bottomSwitchAnim
            property real dir: 1
            ParallelAnimation {
                NumberAnimation { target: bottomContent; property: "opacity"; to: 0; duration: 130; easing.type: Easing.InQuad }
                NumberAnimation { target: bottomSlide; property: "y"; to: bottomSwitchAnim.dir * 26; duration: 130; easing.type: Easing.InQuad }
            }
            PropertyAction { target: full; property: "_displayBottomView"; value: full._bottomView }
            PropertyAction { target: bottomSlide; property: "y"; value: -bottomSwitchAnim.dir * 26 }
            ParallelAnimation {
                NumberAnimation { target: bottomContent; property: "opacity"; to: 1; duration: 160; easing.type: Easing.OutQuad }
                NumberAnimation { target: bottomSlide; property: "y"; to: 0; duration: 160; easing.type: Easing.OutQuad }
            }
        }

        // -------- Footer --------
        RowLayout {
            Layout.fillWidth: true
            PlasmaComponents3.Label {
                text: {
                    var parts = [];
                    if (full._showJira && jiraStore) {
                        var jt = 0;
                        for (var i = 0; i < jiraStore.worklogs.length; i++) jt += jiraStore.worklogs[i].durationSec;
                        parts.push(i18n("Jira: %1h %2m", Math.floor(jt/3600), Math.floor((jt%3600)/60)));
                    }
                    if (full._showJira2 && jira2Store) {
                        var j2t = 0;
                        for (var k = 0; k < jira2Store.worklogs.length; k++) j2t += jira2Store.worklogs[k].durationSec;
                        parts.push(i18n("Jira 2: %1h %2m", Math.floor(j2t/3600), Math.floor((j2t%3600)/60)));
                    }
                    if (full._showClockify && clockifyStore) {
                        var ct = 0;
                        for (var j = 0; j < clockifyStore.entries.length; j++) ct += clockifyStore.entries[j].durationSec;
                        parts.push(i18n("Clockify: %1h %2m", Math.floor(ct/3600), Math.floor((ct%3600)/60)));
                    }
                    return parts.join("  ·  ");
                }
                opacity: 0.7
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            }

            // When the active sprint (first Jira instance) ends.
            PlasmaComponents3.Label {
                readonly property string endText: {
                    var sp = (full._vJira, jiraStore ? jiraStore.currentSprint : null);
                    if (!sp || !sp.endDate) return "";
                    var d = new Date(sp.endDate);
                    if (isNaN(d.getTime())) return "";
                    // Qt.locale(): in Qt 6 a plain Qt.formatDateTime() gives English day names.
                    return i18n("Finaliza %1", Qt.locale().toString(d, "ddd dd/MM, hh:mm"));
                }
                visible: endText.length > 0
                text: "·  " + endText
                opacity: 0.7
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            }
            Item { Layout.fillWidth: true }

            // Combined-mode-only: copy Jira worklogs into Clockify entries.
            // The destination project per Jira instance is configured in
            // Configurar → Clockify (no inline picker anymore).
            PlasmaComponents3.Button {
                visible: full._isCombined
                text: i18n("Jira → Clockify")
                icon.name: "edit-copy"
                onClicked: full.syncJiraIntoClockify()
                PlasmaComponents3.ToolTip.text: i18n("Crea una entrada Clockify por cada worklog de Jira que " +
                                                     "aún no tenga réplica. Cada Jira usa el proyecto Clockify " +
                                                     "que le asignaste en Configurar → Clockify.")
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.delay: 500
            }

            // Mode hamburger — uses a Popup with RadioButtons (real circles)
            // and a ButtonGroup so the selection is always exclusive and
            // can't be cleared by clicking the active one.
            PlasmaComponents3.ToolButton {
                id: modeBtn
                icon.name: "application-menu"
                onClicked: modePopup.open()
                PlasmaComponents3.ToolTip.text: i18n("Cambiar fuente de worklog")
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.delay: 500

                QQC2.Popup {
                    id: modePopup
                    parent: modeBtn
                    y: -implicitHeight - 4
                    padding: 10
                    modal: true
                    focus: true
                    closePolicy: QQC2.Popup.CloseOnEscape | QQC2.Popup.CloseOnPressOutsideParent

                    QQC2.ButtonGroup { id: sourceGroup }

                    contentItem: ColumnLayout {
                        spacing: 4
                        QQC2.RadioButton {
                            QQC2.ButtonGroup.group: sourceGroup
                            text: i18n("Jira")
                            checked: full.source === "jira"
                            onClicked: if (checked && full.source !== "jira") {
                                Plasmoid.configuration.worklogSource = "jira";
                                full.syncNow();
                                modePopup.close();
                            }
                        }
                        QQC2.RadioButton {
                            QQC2.ButtonGroup.group: sourceGroup
                            text: i18n("Jira / Clockify")
                            checked: full.source === "jira-clockify"
                            onClicked: if (checked && full.source !== "jira-clockify") {
                                Plasmoid.configuration.worklogSource = "jira-clockify";
                                full.syncNow();
                                modePopup.close();
                            }
                        }
                        QQC2.RadioButton {
                            QQC2.ButtonGroup.group: sourceGroup
                            text: i18n("Clockify")
                            checked: full.source === "clockify"
                            onClicked: if (checked && full.source !== "clockify") {
                                Plasmoid.configuration.worklogSource = "clockify";
                                full.syncNow();
                                modePopup.close();
                            }
                        }
                    }
                }
            }

            PlasmaComponents3.ToolButton {
                icon.name: "configure"
                text: i18n("Configurar…")
                onClicked: Plasmoid.internalAction("configure").trigger()
            }
        }
    }

    // -------- Modals --------
    // Refetch is driven by the store-level Connections above (which cover
    // both modal saves and drag-to-move) so we don't double-fire it.
    WorklogEditDialog {
        id: jiraEditDialog
        store: full.jiraStore
        store2: full.jira2Store
        store2Enabled: full._showJira2
        anchors.fill: parent
    }
    ClockifyEditDialog {
        id: clockifyEditDialog
        store: full.clockifyStore
        anchors.fill: parent
    }
    SubtaskDetailDialog {
        id: subtaskDetailDialog
        store: full.jiraStore
        anchors.fill: parent
    }

    // -------- Debug overlay --------
    Item {
        id: debugOverlay
        anchors.fill: parent
        visible: false
        z: 900

        Rectangle {
            anchors.fill: parent
            color: "#000000"
            opacity: 0.5
            MouseArea { anchors.fill: parent; onClicked: debugOverlay.visible = false }
        }

        Rectangle {
            anchors.centerIn: parent
            width: Math.max(400, parent.width - 16)
            height: Math.max(300, parent.height - 30)
            color: Kirigami.Theme.backgroundColor
            border.color: Kirigami.Theme.textColor
            border.width: 1
            radius: 4

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: Kirigami.Units.smallSpacing

                RowLayout {
                    Layout.fillWidth: true
                    PlasmaComponents3.Label {
                        Layout.fillWidth: true
                        text: i18n("Diagnóstico (Jira + Clockify)")
                        font.bold: true
                    }
                    PlasmaComponents3.ToolButton {
                        icon.name: "edit-clear-all"
                        text: i18n("Limpiar")
                        onClicked: {
                            if (jiraStore && jiraStore.hasDebugLog) jiraStore.clearDebugLog();
                            if (jira2Store && jira2Store.hasDebugLog) jira2Store.clearDebugLog();
                            if (clockifyStore && clockifyStore.hasDebugLog) clockifyStore.clearDebugLog();
                            if (googleStore && googleStore.hasDebugLog) googleStore.clearDebugLog();
                        }
                    }
                    PlasmaComponents3.ToolButton {
                        icon.name: "window-close"
                        onClicked: debugOverlay.visible = false
                    }
                }

                QQC2.ScrollView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    QQC2.TextArea {
                        id: logArea
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.WrapAnywhere
                        font.family: "monospace"
                        font.pixelSize: 11
                        text: {
                            var j = (jiraStore && jiraStore.hasDebugLog) ? jiraStore.lastDebugLog : "";
                            var j2 = (jira2Store && jira2Store.hasDebugLog) ? jira2Store.lastDebugLog : "";
                            var c = (clockifyStore && clockifyStore.hasDebugLog) ? clockifyStore.lastDebugLog : "";
                            var g = (googleStore && googleStore.hasDebugLog) ? googleStore.lastDebugLog : "";
                            var _ = (full._vJira, full._vJira2, full._vClockify, full._vGoogle);
                            if (!j && !j2 && !c && !g) return i18n("Sin datos. Pulsá ↻ para sincronizar.");
                            return "---- JIRA 1 ----\n" + (j || "(vacío)") +
                                   "\n\n---- JIRA 2 ----\n" + (j2 || "(vacío)") +
                                   "\n\n---- CLOCKIFY ----\n" + (c || "(vacío)") +
                                   "\n\n---- GOOGLE ----\n" + (g || "(vacío)");
                        }
                    }
                }
            }
        }
    }

    Component.onCompleted: {
        // Start with the displayed view matching the saved one (no anim).
        _displayBottomView = _bottomView;
        if (jiraStore && jiraStore.lastFetchedAt === 0 && _showJira) jiraStore.fetchWeek(currentWeekStart);
        if (jira2Store && jira2Store.lastFetchedAt === 0 && _showJira2) jira2Store.fetchWeek(currentWeekStart);
        if (clockifyStore && clockifyStore.lastFetchedAt === 0 && _showClockify) clockifyStore.fetchWeek(currentWeekStart);
        if (googleStore && googleStore.lastFetchedAt === 0 && _showGoogleEvents) googleStore.fetchWeek(currentWeekStart);
        full._refreshCurrentBottomView();
    }

    // Fetch (or clear-and-fetch) Google events when the toggle flips on,
    // and refetch when the chosen calendar changes while enabled.
    Connections {
        target: Plasmoid.configuration
        function onGoogleCalEnabledChanged() {
            if (full._showGoogleEvents && googleStore) googleStore.fetchWeek(full.currentWeekStart);
        }
        function onGoogleCalendarIdChanged() {
            if (full._showGoogleEvents && googleStore) googleStore.fetchWeek(full.currentWeekStart);
        }
        // The multi-calendar list changed — refetch (a color-only change
        // re-renders live via the color map, no fetch needed).
        function onGoogleCalendarIdsChanged() {
            if (full._showGoogleEvents && googleStore) googleStore.fetchWeek(full.currentWeekStart);
        }
        // Second Jira toggled on / credentials changed → fetch its week.
        function onJira2EnabledChanged() {
            if (full._showJira2 && jira2Store) jira2Store.fetchWeek(full.currentWeekStart);
        }
        function onJira2SiteChanged()  { if (full._showJira2 && jira2Store) jira2Store.fetchWeek(full.currentWeekStart); }
        function onJira2TokenChanged() { if (full._showJira2 && jira2Store) jira2Store.fetchWeek(full.currentWeekStart); }
    }

    // Animate the bottom-panel switch whenever the view changes (from the
    // vertical switch buttons, the mouse wheel, or the config dialog) and
    // refresh the newly-shown view.
    Connections {
        target: Plasmoid.configuration
        function onWorklogBottomViewChanged() {
            full._animateBottomSwitch();
            full._refreshCurrentBottomView();
        }
        function onWorklogShowSubtaskTableChanged() {
            // If the user disables the subtask table while it's the
            // visible view, fall back to rings.
            if (!full._showSubtaskTable && full._rawBottomView === "subtasks") {
                Plasmoid.configuration.worklogBottomView = "rings";
            }
        }
        function onWorklogSubtaskJqlChanged() {
            if (full._showBottomPanel && full._bottomIsSubtasks)
                subtaskTable.refresh();
        }
        function onWorklogSubtaskShowParentChanged() {
            // Pure layout change; the table re-binds via the property.
        }
    }

    // Re-trigger the fill animation every time the popup re-opens (Plasma
    // reuses the same FullRepresentation instance so Component.onCompleted
    // only fires once on first open). Also re-fetch the visible bottom view.
    Connections {
        target: full.plasmoidItem || null
        function onExpandedChanged() {
            if (!full.plasmoidItem.expanded) {
                // The stores hold one week, shared with the panel summary,
                // which needs the current one. If the popup was left on
                // another week, come back to the current week on close.
                var now = full._sundayOf(new Date());
                if (full.currentWeekStart.getTime() !== now.getTime()) {
                    full.currentWeekStart = now;
                    full.syncNow();
                }
                return;
            }
            full._refreshCurrentBottomView();
        }
    }

    // Refetch sprint info when the user toggles experimental Sprint config
    // — strategy / field / board / remaining mode — so the gauges update
    // without a manual sync click.
    Connections {
        target: Plasmoid.configuration
        function _refetchRings() {
            if (full._showBottomPanel && full._bottomIsRings && jiraStore)
                jiraStore.fetchSprintInfo();
        }
        function onWorklogSprintStrategyChanged() { _refetchRings(); }
        function onWorklogSprintFieldChanged()    { _refetchRings(); }
        function onWorklogSprintBoardIdChanged()  { _refetchRings(); }
        function onWorklogRemainingModeChanged()  { _refetchRings(); }
    }
}
