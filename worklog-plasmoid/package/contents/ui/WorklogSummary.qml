/*
 * WorklogSummary.qml - data behind the panel (compact) views and tooltip.
 *
 * The stores hold ONE week: whichever the popup is showing. The panel must
 * always talk about the *current* week, so this object keeps its own
 * snapshot — per-day seconds (Sunday..Saturday) for Jira and Clockify —
 * captured only when a store finishes loading the current week
 * (store.loadedWeekStartMs === this week's Sunday). Navigating the popup to
 * another week therefore never changes what the panel shows.
 *
 * Refresh:
 *   - start() on plasmoid load (the popup may never have been opened);
 *   - every worklogPanelRefreshMinutes (0 = off);
 *   - a 1-minute clock tick keeps "now" fresh (sprint %, today's index) and
 *     refetches when the day changes.
 * Week fetches are skipped while the popup is open (the popup owns the
 * stores then); FullRepresentation jumps back to the current week when it
 * closes. Sprint info is fetched whenever Jira is configured.
 *
 * "Primary" hours = Clockify in "clockify" mode, Jira otherwise (also in
 * "jira-clockify", where Clockify is shown only in the tooltip). When the
 * second Jira instance is enabled (jira2Enabled), Jira hours are the SUM of
 * both instances — the tooltip shows the breakdown. Sprint figures (rings,
 * alert) come from the first instance only, like the popup's bottom panel.
 */

import QtQuick

QtObject {
    id: summary

    property var plasmoidApi: null
    property var plasmoidItem: null     // PlasmoidItem root, for `expanded`
    property var jiraStore: null
    property var jira2Store: null       // second Jira instance (optional)
    property var clockifyStore: null

    // ----- Snapshot of the current week -----
    property real weekStartMs: 0
    property var jiraDays: [0, 0, 0, 0, 0, 0, 0]       // seconds, Sun..Sat
    property var jira2Days: [0, 0, 0, 0, 0, 0, 0]
    property var clockifyDays: [0, 0, 0, 0, 0, 0, 0]
    property bool hasJiraData: false
    property bool hasJira2Data: false
    property bool hasClockifyData: false
    property real updatedAt: 0

    property real now: Date.now()
    property int version: 0
    signal changed()

    readonly property var _cfg: plasmoidApi ? plasmoidApi.configuration : null
    readonly property string source: _cfg ? (_cfg.worklogSource || "jira") : "jira"
    readonly property bool usesJira: source === "jira" || source === "jira-clockify"
    readonly property bool usesClockify: source === "clockify" || source === "jira-clockify"
    readonly property bool usesJira2: usesJira && !!jira2Store && !!_cfg && _cfg.jira2Enabled === true
    readonly property bool primaryIsClockify: source === "clockify"
    readonly property real targetSec:
        Math.max(0.25, Number(_cfg ? _cfg.worklogDailyTargetHours : 8) || 8) * 3600
    readonly property int refreshMinutes:
        _cfg ? Math.max(0, _cfg.worklogPanelRefreshMinutes | 0) : 15

    // ------------------------------------------------------------------
    // Lifecycle
    // ------------------------------------------------------------------

    function start() {
        _capture();
        refresh();
    }

    function refresh() {
        if (!plasmoidApi) return;
        var expanded = plasmoidItem ? plasmoidItem.expanded : false;
        var ws = new Date(_sundayMs(Date.now()));
        if (!expanded) {
            if (usesJira && jiraStore && jiraConfigured() && !jiraStore.loading)
                jiraStore.fetchWeek(ws);
            if (usesJira2 && jira2Configured() && !jira2Store.loading)
                jira2Store.fetchWeek(ws);
            if (usesClockify && clockifyStore && clockifyStore.ready && !clockifyStore.loading)
                clockifyStore.fetchWeek(ws);
        }
        if (jiraStore && jiraConfigured()) jiraStore.fetchSprintInfo();
    }

    // The store's _creds() flags an error when credentials are missing, so
    // never ask Jira for anything unless they're all present.
    function jiraConfigured() {
        if (!_cfg) return false;
        return !!((_cfg.jiraSite || "").trim() && (_cfg.jiraEmail || "").trim()
                  && (_cfg.jiraToken || "").trim());
    }
    function jira2Configured() {
        if (!_cfg) return false;
        return !!((_cfg.jira2Site || "").trim() && (_cfg.jira2Email || "").trim()
                  && (_cfg.jira2Token || "").trim());
    }

    property var _refreshTimer: Timer {
        interval: Math.max(1, summary.refreshMinutes) * 60 * 1000
        running: summary.refreshMinutes > 0
        repeat: true
        onTriggered: summary.refresh()
    }

    // Minute tick: keeps time-dependent figures fresh and handles midnight.
    property real _lastDayMs: 0
    property var _clock: Timer {
        interval: 60 * 1000
        running: true
        repeat: true
        onTriggered: {
            summary.now = Date.now();
            var day = summary._startOfDayMs(summary.now);
            if (summary._lastDayMs && day !== summary._lastDayMs) {
                summary._capture();     // drops the snapshot on a new week
                summary.refresh();
            }
            summary._lastDayMs = day;
            summary._bump();
        }
    }

    property var _jiraConn: Connections {
        target: summary.jiraStore
        function onChanged() { summary._capture(); }
    }
    property var _jira2Conn: Connections {
        target: summary.jira2Store
        function onChanged() { summary._capture(); }
    }
    property var _clockifyConn: Connections {
        target: summary.clockifyStore
        function onChanged() { summary._capture(); }
    }

    // Take a snapshot from whichever store currently holds the current week.
    function _capture() {
        now = Date.now();
        if (!_lastDayMs) _lastDayMs = _startOfDayMs(now);
        var ws = _sundayMs(now);
        if (weekStartMs !== ws) {
            weekStartMs = ws;
            jiraDays = [0, 0, 0, 0, 0, 0, 0];
            jira2Days = [0, 0, 0, 0, 0, 0, 0];
            clockifyDays = [0, 0, 0, 0, 0, 0, 0];
            hasJiraData = false;
            hasJira2Data = false;
            hasClockifyData = false;
        }
        if (jiraStore && !jiraStore.loading && jiraStore.loadedWeekStartMs === ws) {
            jiraDays = _perDay(jiraStore.worklogs || [], ws);
            hasJiraData = true;
            updatedAt = jiraStore.lastFetchedAt || Date.now();
        }
        if (jira2Store && !jira2Store.loading && jira2Store.loadedWeekStartMs === ws) {
            jira2Days = _perDay(jira2Store.worklogs || [], ws);
            hasJira2Data = true;
            updatedAt = Math.max(updatedAt, jira2Store.lastFetchedAt || 0);
        }
        if (clockifyStore && !clockifyStore.loading && clockifyStore.loadedWeekStartMs === ws) {
            clockifyDays = _perDay(clockifyStore.entries || [], ws);
            hasClockifyData = true;
            updatedAt = Math.max(updatedAt, clockifyStore.lastFetchedAt || 0);
        }
        // Always bump: sprint data lives on the Jira store and may have
        // changed even if the week snapshot didn't.
        _bump();
    }

    // Sum durationSec per local weekday for items inside [ws, ws + 7 days).
    function _perDay(items, ws) {
        var out = [0, 0, 0, 0, 0, 0, 0];
        var end = new Date(ws);
        end.setDate(end.getDate() + 7);         // DST-safe week end
        var endMs = end.getTime();
        for (var i = 0; i < items.length; i++) {
            var t = items[i].started;
            if (!(t >= ws && t < endMs)) continue;
            out[new Date(t).getDay()] += (items[i].durationSec | 0);
        }
        return out;
    }

    // ------------------------------------------------------------------
    // Queries used by the compact views and the tooltip
    // ------------------------------------------------------------------

    // Jira hours per day: instance 1, plus instance 2 when it's enabled.
    function jiraTotalDays() {
        if (!(usesJira2 && hasJira2Data)) return jiraDays;
        var out = [];
        for (var i = 0; i < 7; i++) out.push(jiraDays[i] + jira2Days[i]);
        return out;
    }
    function primaryDays() { return primaryIsClockify ? clockifyDays : jiraTotalDays(); }
    function hasPrimaryData() {
        if (primaryIsClockify) return hasClockifyData;
        return hasJiraData || (usesJira2 && hasJira2Data);
    }
    function todayIndex() { return new Date(now).getDay(); }
    function todaySec() { return primaryDays()[todayIndex()]; }
    function todayFraction() { return targetSec > 0 ? todaySec() / targetSec : 0; }

    // Monday..Friday: [{ index, letter, sec, isToday, isFuture }]
    function workdays() {
        var letters = ["D", "L", "M", "X", "J", "V", "S"];
        var days = primaryDays();
        var t = todayIndex();
        var out = [];
        for (var i = 1; i <= 5; i++) {
            out.push({ index: i, letter: letters[i], sec: days[i],
                       isToday: i === t, isFuture: i > t });
        }
        return out;
    }
    function workdaysSec() {
        var d = primaryDays();
        return d[1] + d[2] + d[3] + d[4] + d[5];
    }
    function weekendSec() {
        var d = primaryDays();
        return d[0] + d[6];
    }

    // Heat color scaled to the daily target, reusing the month heatmap's
    // red → yellow → green ramp (yellow at half the target, green at 100%).
    function heatColor(sec) {
        if (!(sec > 0)) return Qt.rgba(0.5, 0.5, 0.5, 0.35);
        var c = Math.min(1, sec / targetSec) * 4;
        var red    = Qt.rgba(231/255, 76/255,  60/255, 1);
        var yellow = Qt.rgba(241/255, 196/255, 15/255, 1);
        var green  = Qt.rgba(129/255, 199/255, 132/255, 1);
        if (c <= 2) return _lerp(red, yellow, c / 2);
        return _lerp(yellow, green, (c - 2) / 2);
    }
    function _lerp(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t,
                       a.b + (b.b - a.b) * t, 1);
    }

    // ----- Sprint (same math as SprintGauges) -----
    function hasSprint() {
        return !!(jiraStore && jiraStore.currentSprint && jiraStore.currentSprint.startDate);
    }
    function sprintPct() {
        if (!hasSprint()) return 0;
        var s = new Date(jiraStore.currentSprint.startDate).getTime();
        var e = new Date(jiraStore.currentSprint.endDate).getTime();
        if (isNaN(s) || isNaN(e) || e <= s) return 0;
        if (now <= s) return 0;
        if (now >= e) return 100;
        return (now - s) / (e - s) * 100;
    }
    function sprintTotalSec() {
        if (!jiraStore) return 0;
        return (jiraStore.sprintAvailableSec | 0) + (jiraStore.sprintConsumedSec | 0);
    }
    function hoursPct() {
        var total = sprintTotalSec();
        if (total <= 0) return 0;
        return Math.max(0, Math.min(100, (jiraStore.sprintConsumedSec | 0) / total * 100));
    }
    // "Finaliza mié 31/12, 23:59" — sprint end in local time ("" if unknown).
    function sprintEndText() {
        if (!hasSprint()) return "";
        var d = new Date(jiraStore.currentSprint.endDate);
        if (isNaN(d.getTime())) return "";
        // Qt.locale(): in Qt 6 a plain Qt.formatDateTime() gives English day names.
        return qsTr("Finaliza %1").arg(Qt.locale().toString(d, "ddd dd/MM, hh:mm"));
    }
    function sprintColor(pct) {
        if (pct >= 100) return "#B71C1C";
        if (pct >= 90)  return "#E53935";
        if (pct >= 85)  return "#FB8C00";
        if (pct >= 75)  return "#FBC02D";
        return "#29B6F6";
    }

    // Hours figure is only meaningful with an estimate behind it; without
    // one the views show "no data" instead of a misleading 0%.
    function hasHoursData() { return hasSprint() && sprintTotalSec() > 0; }
    function hoursColor(pct) { return pct >= 100 ? "#4CAF50" : "#81C784"; }

    // Pace: hours% − time%. ≥ 0 means the hours keep up with the sprint.
    function deltaPct() { return Math.round(hoursPct() - sprintPct()); }
    function paceColor() {
        var d = hoursPct() - sprintPct();
        if (d >= 0)   return "#66BB6A";   // on pace / ahead
        if (d > -15)  return "#FBC02D";   // a bit behind
        return "#E53935";                 // clearly behind
    }

    // Alert: the sprint is ≥85% through and less than 99% of my hours are
    // logged — the same condition that makes the popup's "Horas" ring blink.
    // Requires an estimate (otherwise 0% would always look "behind").
    function sprintBehind() {
        return hasSprint() && sprintTotalSec() > 0 && sprintPct() >= 85 && hoursPct() < 99;
    }
    function alertActive() { return sprintBehind(); }

    // ----- Formatting -----
    function fmt(sec) {
        sec = Math.max(0, sec | 0);
        var h = Math.floor(sec / 3600);
        var m = Math.round((sec % 3600) / 60);
        if (m === 60) { h++; m = 0; }
        if (h > 0 && m > 0) return h + "h " + m + "m";
        if (h > 0) return h + "h";
        return m + "m";
    }
    // Compact form for the panel: "5h30", "8h", "45m".
    function fmtShort(sec) {
        sec = Math.max(0, sec | 0);
        var h = Math.floor(sec / 3600);
        var m = Math.round((sec % 3600) / 60);
        if (m === 60) { h++; m = 0; }
        if (h === 0) return m + "m";
        return m > 0 ? h + "h" + (m < 10 ? "0" + m : m) : h + "h";
    }

    // Multi-line text for the native Plasma tooltip.
    function tooltipText() {
        var lines = [];
        var loading = (usesJira && jiraStore && jiraStore.loading)
                   || (usesJira2 && jira2Store.loading)
                   || (usesClockify && clockifyStore && clockifyStore.loading);

        if (!hasPrimaryData()) {
            lines.push(loading ? qsTr("Cargando…") : qsTr("Sin datos de esta semana todavía."));
        } else {
            var pct = Math.round(todayFraction() * 100);
            var today = qsTr("Hoy: %1 / %2 (%3%)").arg(fmt(todaySec())).arg(fmt(targetSec)).arg(pct);
            var ti = todayIndex();
            if (!primaryIsClockify && usesJira2 && hasJira2Data)
                today += "  —  " + qsTr("Jira 1 %1 · Jira 2 %2").arg(fmt(jiraDays[ti])).arg(fmt(jira2Days[ti]));
            if (source === "jira-clockify" && hasClockifyData)
                today += "  ·  " + qsTr("Clockify %1").arg(fmt(clockifyDays[ti]));
            lines.push(today);

            var week = qsTr("Semana (L–V): %1 / %2").arg(fmt(workdaysSec())).arg(fmt(targetSec * 5));
            if (weekendSec() > 0) week += "  " + qsTr("(+%1 fin de semana)").arg(fmt(weekendSec()));
            lines.push(week);
        }

        if (hasSprint()) {
            lines.push(qsTr("Sprint: %1% del tiempo  ·  Horas %2% (%3 quemadas, %4 disponibles)")
                       .arg(Math.round(sprintPct())).arg(Math.round(hoursPct()))
                       .arg(fmt(jiraStore.sprintConsumedSec)).arg(fmt(jiraStore.sprintAvailableSec)));
            var end = sprintEndText();
            if (end) lines.push(end);
        }
        if (sprintBehind()) {
            lines.push("⚠ " + qsTr("Sprint atrasado: %1% del tiempo y solo %2% de las horas cargadas.")
                       .arg(Math.round(sprintPct())).arg(Math.round(hoursPct())));
        }

        if (usesJira && jiraStore && jiraStore.lastError)
            lines.push(qsTr("Jira: %1").arg(jiraStore.lastError));
        if (usesJira2 && jira2Store.lastError)
            lines.push(qsTr("Jira 2: %1").arg(jira2Store.lastError));
        if (usesClockify && clockifyStore && clockifyStore.lastError)
            lines.push(qsTr("Clockify: %1").arg(clockifyStore.lastError));

        if (updatedAt > 0)
            lines.push(qsTr("Actualizado %1").arg(Qt.formatTime(new Date(updatedAt), "hh:mm")));
        return lines.join("\n");
    }

    // ------------------------------------------------------------------
    // Internals
    // ------------------------------------------------------------------

    function _sundayMs(t) {
        var d = new Date(t);
        d.setHours(0, 0, 0, 0);
        d.setDate(d.getDate() - d.getDay());
        return d.getTime();
    }
    function _startOfDayMs(t) {
        var d = new Date(t);
        d.setHours(0, 0, 0, 0);
        return d.getTime();
    }

    function _bump() {
        version = version + 1;
        changed();
    }
}
