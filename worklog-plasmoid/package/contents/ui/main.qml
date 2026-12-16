/*
 * main.qml - root for the Jira Worklog Calendar plasmoid.
 *
 * Hosts both the JiraWorklogStore (already there) and the new
 * ClockifyStore, and dispatches compact / full representations. The
 * "worklogPinned" kcfg bool keeps the popup open across focus loss
 * (toggled by the pin button in the header).
 */

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    switchWidth: Kirigami.Units.gridUnit * 14
    switchHeight: Kirigami.Units.gridUnit * 10

    readonly property string source: Plasmoid.configuration.worklogSource || "jira"
    readonly property bool pinned:   Plasmoid.configuration.worklogPinned === true

    fullRepresentation: FullRepresentation {
        plasmoidItem: root
        jiraStore: _jira
        jira2Store: _jira2
        clockifyStore: _clockify
        googleStore: _google
        Layout.minimumWidth: Plasmoid.configuration.worklogPopupWidth
        Layout.minimumHeight: Plasmoid.configuration.worklogPopupHeight
        Layout.preferredWidth: Plasmoid.configuration.worklogPopupWidth
        Layout.preferredHeight: Plasmoid.configuration.worklogPopupHeight
    }

    compactRepresentation: CompactRepresentation {
        plasmoidItem: root
        summary: _summary
    }

    toolTipMainText: {
        if (root.source === "clockify")      return i18n("Clockify Worklog");
        if (root.source === "jira-clockify") return i18n("Jira / Clockify Worklog");
        return i18n("Jira Worklog Calendar");
    }
    // Hoy / semana / sprint summary (+ errors, last update) — see
    // WorklogSummary.tooltipText().
    toolTipSubText: (_summary.version, _summary.tooltipText())

    JiraWorklogStore {
        id: _jira
        plasmoidApi: Plasmoid
        instanceId: 1
    }
    // Second Jira instance — its own credentials via the jira2* keys.
    JiraWorklogStore {
        id: _jira2
        plasmoidApi: Plasmoid
        instanceId: 2
        siteKey: "jira2Site"
        emailKey: "jira2Email"
        tokenKey: "jira2Token"
    }
    ClockifyStore {
        id: _clockify
        plasmoidApi: Plasmoid
    }
    GoogleCalendarStore {
        id: _google
        plasmoidApi: Plasmoid
    }

    // Current-week snapshot + sprint alert behind the panel views/tooltip.
    WorklogSummary {
        id: _summary
        plasmoidApi: Plasmoid
        plasmoidItem: root
        jiraStore: _jira
        jira2Store: _jira2
        clockifyStore: _clockify
    }

    Component.onCompleted: {
        _jira.plasmoidApi     = Plasmoid;
        _jira2.plasmoidApi    = Plasmoid;
        _clockify.plasmoidApi = Plasmoid;
        _google.plasmoidApi   = Plasmoid;
        _jira.init();
        _jira2.init();
        _clockify.init();
        _google.init();
        // Load the current week now, so the panel has data even if the
        // popup is never opened.
        _summary.plasmoidApi = Plasmoid;
        _summary.start();
        // Apply the pinned state on startup.
        root.hideOnWindowDeactivate = !root.pinned;
    }

    Connections {
        target: Plasmoid.configuration
        function onWorklogPinnedChanged() {
            root.hideOnWindowDeactivate = !Plasmoid.configuration.worklogPinned;
        }
        // A different source needs that source's current week.
        function onWorklogSourceChanged() { _summary.refresh(); }
        function onJira2EnabledChanged()  { _summary.refresh(); }
    }
}
