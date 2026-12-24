/*
 * JiraView.qml - the popup contents when the plasmoid is in "jira" mode.
 *
 * Tabs come from the user-defined Jira categories (1..4), each with its
 * own name, color and filter (issuetype / status / statusCategory /
 * priority). See configJiraCategories.qml.
 */

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

Item {
    id: view
    property var jira
    // Config key prefix for this instance ("jira" or "jira2").
    property string cfgPrefix: "jira"
    property var plasmoidItem

    readonly property int _v: jira ? jira.version : 0
    readonly property int categoryCount:
        Math.min(10, Math.max(1, Plasmoid.configuration[cfgPrefix+"CategoryCount"] | 0 || 3))

    // Optional "HU" tab (user stories) shown first; fixed narrow width.
    readonly property bool _showHu: Plasmoid.configuration[cfgPrefix+"ShowHuTab"] !== false
    readonly property int _huW: 46
    readonly property int _huOffset: _showHu ? 1 : 0

    // Optional "Hechas" tab (my finished sub-tasks) shown last; fixed width.
    readonly property bool _showHechas: Plasmoid.configuration[cfgPrefix+"ShowHechasTab"] !== false
    readonly property int _hechasW: 68

    // Each category tab gets a 1/N share of the remaining bar width.
    readonly property real _tabWidth:
        ((view.width - 2 * Kirigami.Units.smallSpacing) - (_showHu ? _huW : 0) - (_showHechas ? _hechasW : 0)) / Math.max(1, categoryCount)

    // Ticks every minute so the rows' "hace 2d y 6h" stays current.
    property real now: Date.now()
    Timer {
        interval: 60 * 1000
        running: true
        repeat: true
        onTriggered: view.now = Date.now()
    }

    // The "Pasar a TEST QA" result stays in the header for a while.
    Timer {
        id: opClearTimer
        interval: 12000
        onTriggered: if (view.jira) view.jira.clearOp()
    }
    Connections {
        target: view.jira || null
        function onOpRunningChanged() {
            if (!view.jira.opRunning && view.jira.opMessage) opClearTimer.restart();
        }
    }

    // Order key of the selected tab: "cat<N>", "done" (Hechas) or "" (HU).
    function _currentOrderTab() {
        var i = tabs.currentIndex - _huOffset;
        if (i < 0) return "";
        if (i < categoryCount) return "cat" + i;
        if (_showHechas && i === categoryCount) return "done";
        return "";
    }

    // Per-tab client-side search (filters the current tab's list).
    property string searchText: ""
    function _filterIssues(arr) {
        var q = searchText.trim().toLowerCase();
        if (!q) return arr;
        var out = [];
        for (var i = 0; i < arr.length; i++) {
            var it = arr[i];
            var hay = ((it.key || "") + " " + (it.summary || "") + " " +
                       (it.statusName || "") + " " + (it.parentKey || "")).toLowerCase();
            if (hay.indexOf(q) >= 0) out.push(it);
        }
        return out;
    }
    function _filterParents(arr) {
        var q = searchText.trim().toLowerCase();
        if (!q) return arr;
        var out = [];
        for (var i = 0; i < arr.length; i++) {
            var p = arr[i];
            if (((p.key || "") + " " + (p.summary || "")).toLowerCase().indexOf(q) >= 0) out.push(p);
        }
        return out;
    }

    function _formatDate(ms) {
        if (!ms) return "";
        return Qt.formatDateTime(new Date(ms), Locale.ShortFormat);
    }
    function _categoryName(i) {
        var arr = Plasmoid.configuration[cfgPrefix+"CategoryNames"] || [];
        return arr[i] || qsTr("Cat. %1").arg(i + 1);
    }
    function _categoryColor(i) {
        var arr = Plasmoid.configuration[cfgPrefix+"CategoryColors"] || [];
        return arr[i] || "#7f8c8d";
    }

    // -------- Footer bars (totals + sprint) helpers --------
    function _fmtH(sec) {
        if (!sec || sec <= 0) return "0h";
        var h = Math.floor(sec / 3600);
        var m = Math.floor((sec % 3600) / 60);
        if (h > 0 && m > 0) return h + "h " + m + "m";
        if (h > 0) return h + "h";
        return m + "m";
    }
    function _barColorFor(orig, spent) {
        if (spent > orig) return "#e74c3c";
        var r = orig > 0 ? spent / orig : 0;
        if (r >= 0.9) return "#e67e22";
        if (r >= 0.7) return "#f1c40f";
        return "#2ecc71";
    }
    // Sprint progress by elapsed time; -1 when there's no usable sprint.
    function _sprintProgress() {
        if (!jira || !jira.currentSprint) return -1;
        var s = Date.parse(jira.currentSprint.startDate);
        var e = Date.parse(jira.currentSprint.endDate);
        if (isNaN(s) || isNaN(e) || e <= s) return -1;
        var now = Date.now();
        return Math.max(0, Math.min(1, (now - s) / (e - s)));
    }
    function _fmtSprintDate(iso) {
        if (!iso) return "—";
        var d = new Date(iso);
        if (isNaN(d.getTime())) return "—";
        // "ddd d/M hh:mm" → e.g. "lun 7/7 21:04".
        return Qt.formatDateTime(d, "ddd d/M hh:mm");
    }

    // Jump to the tab requested from a panel swatch click (offset by the HU tab).
    Connections {
        target: jira || null
        function onCategoryRequested(index) {
            if (index >= 0 && index < view.categoryCount)
                tabs.currentIndex = index + view._huOffset;
        }
    }
    // On (re)open, honour the last requested category.
    Component.onCompleted: {
        if (jira && jira.selectedCategory >= 0 && jira.selectedCategory < view.categoryCount)
            tabs.currentIndex = jira.selectedCategory + view._huOffset;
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
                source: "view-task"
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
            }
            PlasmaComponents3.Label {
                text: i18n("Jira")
                font.bold: true
            }
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: {
                    if (!jira) return "";
                    if (jira.opMessage) return jira.opMessage;
                    if (jira.loading) return i18n("Cargando…");
                    if (jira.lastError) return jira.lastError;
                    if (jira.lastFetchedAt > 0)
                        return i18n("Actualizado %1 — %2 incidencias",
                                    view._formatDate(jira.lastFetchedAt),
                                    (view._v, jira.totalCount()));
                    return i18n("Sin datos. Pulsá ↻ para cargar.");
                }
                elide: Text.ElideRight
                opacity: 0.7
                color: jira && jira.opMessage
                       ? (jira.opIsError ? Kirigami.Theme.negativeTextColor
                                         : (jira.opRunning ? Kirigami.Theme.textColor
                                                           : Kirigami.Theme.positiveTextColor))
                       : (jira && jira.lastError ? Kirigami.Theme.negativeTextColor
                                                 : Kirigami.Theme.textColor)
            }
            // Reorder the current tab newest → oldest (saved as its order).
            // Not for the HU tab, which has no manual order.
            PlasmaComponents3.ToolButton {
                icon.name: "view-sort-descending"
                enabled: jira && view._currentOrderTab() !== ""
                onClicked: {
                    var t = view._currentOrderTab();
                    if (t === "done") jira.sortTabNewestFirst("done", jira.doneIssues);
                    else if (t) jira.sortTabNewestFirst(t, jira.issuesByJiraCategory(parseInt(t.substring(3))));
                }
                PlasmaComponents3.ToolTip.text: i18n("Ordenar esta pestaña de la más nueva a la más antigua")
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.delay: 500
            }
            PlasmaComponents3.ToolButton {
                icon.name: "view-refresh"
                enabled: jira && !jira.loading
                onClicked: jira.fetch()
                PlasmaComponents3.ToolTip.text: i18n("Refrescar")
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.delay: 500
            }
            PlasmaComponents3.ToolButton {
                icon.name: "dialog-information"
                onClicked: debugOverlay.visible = true
                PlasmaComponents3.ToolTip.text: i18n("Ver diagnóstico de la última consulta")
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.delay: 500
            }
        }

        // -------- Tabs (optional "HU" first, then one per Jira category) --------
        QQC2.TabBar {
            id: tabs
            Layout.fillWidth: true

            // HU tab — narrow, just the two letters.
            Repeater {
                model: view._showHu ? 1 : 0
                QQC2.TabButton {
                    width: view._huW
                    leftPadding: 4
                    rightPadding: 4
                    contentItem: RowLayout {
                        spacing: 4
                        PlasmaComponents3.Label {
                            text: i18n("HU")
                            font.bold: true
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }

            Repeater {
                model: view.categoryCount
                QQC2.TabButton {
                    id: tabBtn
                    width: view._tabWidth
                    leftPadding: 8
                    rightPadding: 8
                    property int catCount: (view._v, jira ? jira.countByJiraCategory(index) : 0)
                    contentItem: RowLayout {
                        spacing: 6
                        Rectangle {
                            Layout.preferredWidth: 8
                            Layout.preferredHeight: 8
                            radius: 4
                            color: view._categoryColor(index)
                            Layout.alignment: Qt.AlignVCenter
                        }
                        PlasmaComponents3.Label {
                            text: view._categoryName(index)
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        TabCountBadge {
                            visible: tabBtn.catCount > 0
                            count: tabBtn.catCount
                            badgeColor: view._categoryColor(index)
                            Layout.alignment: Qt.AlignVCenter
                        }
                    }
                }
            }

            // "Hechas" tab — last, width fits the word.
            Repeater {
                model: view._showHechas ? 1 : 0
                QQC2.TabButton {
                    width: view._hechasW
                    leftPadding: 6
                    rightPadding: 6
                    contentItem: RowLayout {
                        spacing: 4
                        PlasmaComponents3.Label {
                            text: i18n("Hechas")
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }
        }

        // -------- Search box (filters the current tab's list) --------
        PlasmaComponents3.TextField {
            Layout.fillWidth: true
            placeholderText: i18n("Buscar subtareas en esta pestaña…")
            text: view.searchText
            onTextChanged: view.searchText = text
            Keys.onEscapePressed: { view.searchText = ""; text = ""; }
        }

        // -------- Body: HU list (optional) then a list per category tab --------
        StackLayout {
            id: stack
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: tabs.currentIndex

            // HU: list of unique parents (user stories) of the fetched issues.
            Repeater {
                model: view._showHu ? 1 : 0
                Item {
                    QQC2.ScrollView {
                        anchors.fill: parent
                        clip: true
                        ListView {
                            id: huList
                            spacing: 4
                            model: (view._v, view.searchText, jira ? view._filterParents(jira.parentsFromIssues()) : [])
                            delegate: Rectangle {
                                width: huList.width
                                implicitHeight: huRow.implicitHeight + Kirigami.Units.smallSpacing * 2
                                radius: 4
                                // Error/Bug user stories and highlight words, like the issue rows.
                                readonly property string hlKind: jira ? (view._v, jira.highlightFor(modelData)) : ""
                                readonly property color hlColor: hlKind ? jira.highlightColor(hlKind) : "transparent"
                                color: hlKind
                                       ? Qt.rgba(hlColor.r, hlColor.g, hlColor.b, huMouse.containsMouse ? 0.22 : 0.14)
                                       : (huMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.04))
                                border.width: 1
                                border.color: hlKind ? Qt.rgba(hlColor.r, hlColor.g, hlColor.b, 0.45)
                                                     : Qt.rgba(1, 1, 1, 0.08)

                                MouseArea {
                                    id: huMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.MiddleButton) {
                                            var u = jira ? jira.browseUrl(modelData.key) : "";
                                            if (u) Qt.openUrlExternally(u);
                                        } else {
                                            huDialog.openFor(modelData.key, modelData.summary);
                                        }
                                    }
                                }

                                RowLayout {
                                    id: huRow
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.leftMargin: Kirigami.Units.smallSpacing
                                    anchors.rightMargin: Kirigami.Units.smallSpacing
                                    spacing: Kirigami.Units.smallSpacing

                                    PlasmaComponents3.Label {
                                        text: modelData ? modelData.key : ""
                                        font.family: "monospace"
                                        font.bold: true
                                        opacity: 0.9
                                    }
                                    PlasmaComponents3.Label {
                                        Layout.fillWidth: true
                                        text: modelData ? modelData.summary : ""
                                        elide: Text.ElideRight
                                    }
                                    TabCountBadge {
                                        visible: modelData && modelData.count > 0
                                        count: modelData ? modelData.count : 0
                                        badgeColor: Kirigami.Theme.highlightColor
                                        Layout.alignment: Qt.AlignVCenter
                                    }
                                }
                            }

                            PlasmaComponents3.Label {
                                anchors.centerIn: parent
                                width: parent.width - 40
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                visible: huList.count === 0 && jira && !jira.loading
                                opacity: 0.55
                                text: i18n("No hay historias de usuario (padres) entre las incidencias cargadas.")
                            }
                        }
                    }
                }
            }

            Repeater {
                model: view.categoryCount
                Item {
                    QQC2.ScrollView {
                        anchors.fill: parent
                        clip: true
                        ListView {
                            id: list
                            spacing: 4
                            readonly property string tabKey: "cat" + index
                            model: (view._v, view.searchText, jira
                                    ? view._filterIssues(jira.applyOrder(tabKey, jira.issuesByJiraCategory(index))) : [])
                            delegate: JiraIssueItem {
                                width: list.width
                                issue: modelData
                                jira: view.jira
                                cfgPrefix: view.cfgPrefix
                                now: view.now
                                reorder: catReorder
                                rowIndex: index
                                onActivated: function(iss) { issueDialog.openFor(iss); }
                            }

                            // Drag-to-reorder; off while searching (filtered indexes).
                            ListReorder {
                                id: catReorder
                                listView: list
                                enabled: view.searchText.trim().length === 0
                                onMoveRequested: (from, to) => {
                                    var keys = jira.applyOrder(list.tabKey, jira.issuesByJiraCategory(index))
                                                   .map(function(x) { return x.key; });
                                    jira.moveIssue(list.tabKey, keys, from, to);
                                }
                            }

                            PlasmaComponents3.Label {
                                anchors.centerIn: parent
                                visible: list.count === 0 && jira && !jira.loading
                                width: parent.width - 40
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                opacity: 0.55
                                text: {
                                    if (!jira) return "";
                                    if (jira.lastError) return jira.lastError;
                                    if (jira.lastFetchedAt === 0)
                                        return i18n("Aún no se cargaron incidencias. Pulsá el botón de refrescar.");
                                    return i18n("Sin incidencias en esta categoría.");
                                }
                            }

                            PlasmaComponents3.BusyIndicator {
                                anchors.centerIn: parent
                                running: jira && jira.loading && list.count === 0
                                visible: running
                            }
                        }
                    }
                }
            }

            // "Hechas": my finished sub-tasks (separate JQL), same look.
            Repeater {
                model: view._showHechas ? 1 : 0
                Item {
                    QQC2.ScrollView {
                        anchors.fill: parent
                        clip: true
                        ListView {
                            id: doneList
                            spacing: 4
                            model: (view._v, view.searchText, jira
                                    ? view._filterIssues(jira.applyOrder("done", jira.doneIssues)) : [])
                            delegate: JiraIssueItem {
                                width: doneList.width
                                issue: modelData
                                jira: view.jira
                                cfgPrefix: view.cfgPrefix
                                now: view.now
                                reorder: doneReorder
                                rowIndex: index
                                onActivated: function(iss) { issueDialog.openFor(iss); }
                            }

                            ListReorder {
                                id: doneReorder
                                listView: doneList
                                enabled: view.searchText.trim().length === 0
                                onMoveRequested: (from, to) => {
                                    var keys = jira.applyOrder("done", jira.doneIssues)
                                                   .map(function(x) { return x.key; });
                                    jira.moveIssue("done", keys, from, to);
                                }
                            }

                            PlasmaComponents3.Label {
                                anchors.centerIn: parent
                                visible: doneList.count === 0 && jira && !jira.loading
                                width: parent.width - 40
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                opacity: 0.55
                                text: view.searchText.length > 0
                                      ? i18n("Ninguna subtarea finalizada coincide con la búsqueda.")
                                      : i18n("No tenés subtareas finalizadas (o aún no se cargaron).")
                            }
                        }
                    }
                }
            }
        }

        // -------- Totals + sprint bars --------
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            // --- Consumed hours across every fetched issue (ring-style) ---
            // consumed = Σ spent; remaining = Σ max(0, original - spent);
            // fill = consumed / (consumed + remaining), like the worklog ring.
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                visible: jira && (view._v, (jira.hoursConsumedSec() + jira.hoursAvailableSec())) > 0

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    Kirigami.Icon {
                        source: "chronometer"
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        Layout.alignment: Qt.AlignVCenter
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            PlasmaComponents3.ToolTip.text: (jira && (view._v, jira._hasSprintHours()))
                                    ? i18n("Horas del sprint: quemadas (worklogs del período) / (quemadas + disponible)")
                                    : i18n("Horas consumidas de todas las incidencias (quemadas / total)")
                            PlasmaComponents3.ToolTip.visible: containsMouse
                            PlasmaComponents3.ToolTip.delay: 500
                        }
                    }
                    Rectangle {
                        id: totalsTrack
                        Layout.fillWidth: true
                        Layout.preferredHeight: 14
                        radius: 7
                        color: Qt.rgba(1, 1, 1, 0.10)
                        Rectangle {
                            property int consumed: jira ? (view._v, jira.hoursConsumedSec()) : 0
                            property int remaining: jira ? (view._v, jira.hoursAvailableSec()) : 0
                            property int total: consumed + remaining
                            width: total > 0 ? Math.round(totalsTrack.width * (consumed / total)) : 0
                            height: parent.height
                            radius: 7
                            color: view._barColorFor(total, consumed)
                        }
                    }
                }
                // Indicator centered below the bar.
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    opacity: 0.75
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    text: {
                        if (!jira) return "";
                        var c = (view._v, jira.hoursConsumedSec());
                        var t = c + jira.hoursAvailableSec();
                        var pct = t > 0 ? Math.round(c / t * 100) : 0;
                        return view._fmtH(c) + " / " + view._fmtH(t) + "  ·  " + pct + "%";
                    }
                }
            }

            // --- Sprint progress (celeste) by elapsed time ---
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                visible: (view._v, view._sprintProgress()) >= 0

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    Kirigami.Icon {
                        source: "view-calendar"
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        Layout.alignment: Qt.AlignVCenter
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            PlasmaComponents3.ToolTip.text: (jira && jira.currentSprint && jira.currentSprint.name)
                                    ? i18n("Sprint: %1", jira.currentSprint.name)
                                    : i18n("Progreso del sprint actual")
                            PlasmaComponents3.ToolTip.visible: containsMouse
                            PlasmaComponents3.ToolTip.delay: 500
                        }
                    }
                    Rectangle {
                        id: sprintTrack
                        Layout.fillWidth: true
                        Layout.preferredHeight: 14
                        radius: 7
                        color: Qt.rgba(1, 1, 1, 0.10)
                        Rectangle {
                            width: Math.round(sprintTrack.width * Math.max(0, (view._v, view._sprintProgress())))
                            height: parent.height
                            radius: 7
                            color: "#48cae4"   // celeste
                        }
                    }
                }
                // Percentage centered below the bar.
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    opacity: 0.75
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    text: {
                        var p = (view._v, view._sprintProgress());
                        return p >= 0 ? Math.round(p * 100) + "%" : "";
                    }
                }
                // Sprint start → end.
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    opacity: 0.6
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    text: (jira && jira.currentSprint)
                          ? i18n("%1  →  %2",
                                 view._fmtSprintDate(jira.currentSprint.startDate),
                                 view._fmtSprintDate(jira.currentSprint.endDate))
                          : ""
                }
            }
        }

        // -------- Footer --------
        RowLayout {
            Layout.fillWidth: true

            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: jira ? i18np("%1 incidencia en total",
                                   "%1 incidencias en total",
                                   (view._v, jira.totalCount())) : ""
                opacity: 0.6
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            }

            ModeMenuButton {}
            PlasmaComponents3.ToolButton {
                icon.name: "configure"
                text: i18n("Configurar…")
                onClicked: Plasmoid.internalAction("configure").trigger()
            }
        }
    }

    // -------- Issue detail modal (opened from an issue click) --------
    JiraIssueDialog {
        id: issueDialog
        jira: view.jira
        cfgPrefix: view.cfgPrefix
    }

    // -------- HU (user story) modal --------
    HuDialog {
        id: huDialog
        jira: view.jira
        cfgPrefix: view.cfgPrefix
    }

    // Close the modals if the plasmoid popup is collapsed.
    Connections {
        target: view.plasmoidItem || null
        function onExpandedChanged() {
            if (!view.plasmoidItem.expanded) {
                if (issueDialog.opened) issueDialog.close();
                if (huDialog.opened) huDialog.close();
            }
        }
    }

    // -------- Debug overlay (in-popup modal showing last fetch log) --------
    Item {
        id: debugOverlay
        anchors.fill: parent
        visible: false
        z: 1000

        Rectangle {
            anchors.fill: parent
            color: "#000000"
            opacity: 0.5
            MouseArea {
                anchors.fill: parent
                onClicked: debugOverlay.visible = false
            }
        }

        Rectangle {
            anchors.centerIn: parent
            width: Math.max(300, parent.width - 20)
            height: Math.max(220, parent.height - 30)
            color: Kirigami.Theme.backgroundColor
            border.color: Kirigami.Theme.textColor
            border.width: 1
            radius: 4

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    PlasmaComponents3.Label {
                        Layout.fillWidth: true
                        text: i18n("Diagnóstico — última consulta Jira")
                        font.bold: true
                    }
                    PlasmaComponents3.ToolButton {
                        icon.name: "edit-copy"
                        text: i18n("Copiar")
                        enabled: jira && jira.hasDebugLog
                        onClicked: {
                            logArea.selectAll();
                            logArea.copy();
                            logArea.deselect();
                        }
                    }
                    PlasmaComponents3.ToolButton {
                        icon.name: "edit-clear-all"
                        text: i18n("Limpiar")
                        enabled: jira && jira.hasDebugLog
                        onClicked: jira.clearDebugLog()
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
                        text: (jira && jira.hasDebugLog)
                              ? ((view._v, jira.lastDebugLog))
                              : i18n("Sin datos. Pulsá ↻ para hacer un fetch primero.")
                    }
                }

                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    opacity: 0.6
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    text: i18n("Cada fetch reemplaza este log. Los warnings aparecen con [!].")
                }
            }
        }
    }
}
