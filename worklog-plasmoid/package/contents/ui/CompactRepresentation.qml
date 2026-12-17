/*
 * CompactRepresentation.qml - panel view.
 *
 * Views, chosen in the config (worklogPanelView) or by turning the mouse
 * wheel over the widget (in _views order, wrapping around):
 *
 *   "today": hours logged today + a bar against the daily target
 *            (red → yellow → green, the month heatmap's ramp).
 *   "week":  five mini bars, Monday..Friday; today is underlined.
 *   Sprint views — "time" = % of the sprint elapsed, "hours" = % of my
 *   sprint hours logged:
 *   "rings":      two separate rings (time, hours).
 *   "bullet":     one bar = hours, colored by pace; a tick marks the time.
 *   "stacked":    two stacked bars (time over hours); optional % inside
 *                 each bar (worklogPanelStackedLabels).
 *   "concentric": outer ring = time, inner ring = hours.
 *   "ringtick":   one ring = hours (pace color) with a tick at the time.
 *   "thermo":     two vertical bars (time, hours).
 *   "numbers":    "72% · 40%", or the pace delta "−32%"
 *                 (worklogPanelNumbersDelta).
 *   "gauge":      semicircle; colored zone = time, needle = hours.
 *   "icon":  the plain calendar icon.
 *
 * Sprint views without an active sprint render dimmed with "—"; the hours
 * part is dimmed when there's no estimate (so it never reads as a real 0%).
 *
 * A red dot in the top-right corner flags a sprint that is ≥85% through
 * with less than 99% of the hours logged. Data comes from WorklogSummary;
 * the native Plasma tooltip (main.qml) shows the full summary.
 */

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

Item {
    id: compact

    // The PlasmoidItem root (main.qml); owns `expanded`.
    property var plasmoidItem
    property var summary

    readonly property var _views: ["today", "week", "rings", "bullet", "stacked",
                                   "concentric", "ringtick", "thermo", "numbers",
                                   "gauge", "icon"]
    readonly property string view: {
        var v = Plasmoid.configuration.worklogPanelView || "today";
        return _views.indexOf(v) >= 0 ? v : "today";
    }

    readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    // Panel thickness: the dimension the panel imposes on us.
    readonly property real thickness: Math.max(16, vertical ? width : height)
    readonly property real pad: Math.max(2, Math.round(thickness * 0.08))
    readonly property int _v: summary ? summary.version : 0

    readonly property color _trackColor: Qt.rgba(Kirigami.Theme.textColor.r,
                                                 Kirigami.Theme.textColor.g,
                                                 Kirigami.Theme.textColor.b, 0.18)

    // Shared sprint figures for the sprint views.
    readonly property bool  _hasSprint: summary ? (_v, summary.hasSprint()) : false
    readonly property bool  _hasHours:  summary ? (_v, summary.hasHoursData()) : false
    readonly property real  _timePct:   summary ? (_v, summary.sprintPct()) : 0
    readonly property real  _hoursPct:  summary ? (_v, summary.hoursPct()) : 0
    readonly property bool  _behind:    summary ? (_v, summary.sprintBehind()) : false
    readonly property color _timeColor:  summary ? summary.sprintColor(_timePct) : "#29B6F6"
    readonly property color _hoursColor: summary ? summary.hoursColor(_hoursPct) : "#81C784"
    readonly property color _paceColor:  summary ? (_v, summary.paceColor()) : "#81C784"
    readonly property bool  _stackedLabels: Plasmoid.configuration.worklogPanelStackedLabels === true
    readonly property bool  _numbersDelta:  Plasmoid.configuration.worklogPanelNumbersDelta === true
    readonly property real  _dimNoSprint: 0.45
    readonly property real  _dimNoHours:  0.4

    function _pctText(has, pct) { return has ? Math.round(pct) + "%" : "—"; }

    // Alert dot. On data views it gets its own room (right side on a
    // horizontal panel, top on a vertical one) so it never covers numbers or
    // rings; on the plain icon it overlaps the corner, like a badge.
    readonly property bool _alert: summary ? (_v, summary.alertActive()) : false
    readonly property real _dot: Math.max(6, Math.round(thickness * 0.24))
    readonly property real _reserve: (_alert && view !== "icon") ? Math.round(_dot * 0.8) : 0

    // Size follows the active view along the panel's free axis.
    // Whole pixels: text-based views have fractional implicit sizes, which
    // would leave the panel item on a sub-pixel boundary (blurry).
    readonly property real _contentLength: Math.ceil((viewLoader.item
        ? (vertical ? viewLoader.item.implicitHeight : viewLoader.item.implicitWidth)
        : thickness) + _reserve)
    Layout.minimumWidth:    vertical ? 0 : _contentLength
    Layout.preferredWidth:  vertical ? -1 : _contentLength
    Layout.minimumHeight:   vertical ? _contentLength : 0
    Layout.preferredHeight: vertical ? _contentLength : -1

    function _cycleView(delta) {
        var i = _views.indexOf(view);
        var n = _views.length;
        Plasmoid.configuration.worklogPanelView = _views[((i + delta) % n + n) % n];
    }

    Loader {
        id: viewLoader
        anchors.fill: parent
        anchors.rightMargin: compact.vertical ? 0 : compact._reserve
        anchors.topMargin: compact.vertical ? compact._reserve : 0
        sourceComponent: ({
            "today": todayView, "week": weekView, "rings": ringsView,
            "bullet": bulletView, "stacked": stackedView, "concentric": concentricView,
            "ringtick": ringTickView, "thermo": thermoView, "numbers": numbersView,
            "gauge": gaugeView, "icon": iconView
        })[compact.view] || todayView
    }

    // Red alert dot (sprint behind), top-right corner, above every view.
    Rectangle {
        z: 10
        width: compact._dot
        height: compact._dot
        radius: compact._dot / 2
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 1
        anchors.rightMargin: 1
        color: "#E53935"
        border.width: 1
        border.color: Kirigami.Theme.backgroundColor
        visible: compact._alert
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        property real _wheelAcc: 0
        onClicked: compact.plasmoidItem.expanded = !compact.plasmoidItem.expanded
        // Accumulate so a touchpad's stream of tiny deltas switches one view
        // per notch instead of spinning through all of them.
        onWheel: (wheel) => {
            var d = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.angleDelta.x;
            if (d === 0) { wheel.accepted = false; return; }
            _wheelAcc += d;
            if (Math.abs(_wheelAcc) >= 120) {
                compact._cycleView(_wheelAcc > 0 ? 1 : -1);   // up → next, like the ToDo plasmoid
                _wheelAcc = 0;
            }
            wheel.accepted = true;
        }
    }

    // ------------------------------------------------------------------
    // "today": 5h30 + bar
    // ------------------------------------------------------------------
    Component {
        id: todayView
        Item {
            id: today
            readonly property bool hasData: compact.summary && (compact._v, compact.summary.hasPrimaryData())
            readonly property real sec: hasData ? (compact._v, compact.summary.todaySec()) : 0
            readonly property real frac: hasData ? Math.min(1, (compact._v, compact.summary.todayFraction())) : 0
            readonly property int textPx: Math.max(9, Math.min(Kirigami.Theme.defaultFont.pixelSize,
                                                               Math.round(compact.thickness * (compact.vertical ? 0.28 : 0.38))))
            readonly property real barH: Math.max(3, Math.round(compact.thickness * 0.12))
            readonly property bool showIcon: !compact.vertical && compact.thickness >= 22

            implicitWidth: compact.vertical ? compact.thickness : row.implicitWidth + 2 * compact.pad
            implicitHeight: compact.vertical ? col.implicitHeight + 2 * compact.pad : compact.thickness

            RowLayout {
                id: row
                anchors.centerIn: parent
                spacing: Math.max(3, compact.pad)
                visible: !compact.vertical

                Kirigami.Icon {
                    visible: today.showIcon
                    source: "view-calendar-week"
                    Layout.preferredWidth: Math.round(compact.thickness * 0.55)
                    Layout.preferredHeight: Math.round(compact.thickness * 0.55)
                }
                ColumnLayout {
                    spacing: 2
                    PlasmaComponents3.Label {
                        id: hLabel
                        Layout.alignment: Qt.AlignHCenter
                        text: today.hasData ? compact.summary.fmtShort(today.sec) : "—"
                        font.bold: true
                        font.pixelSize: today.textPx
                        opacity: today.hasData ? 1.0 : 0.6
                    }
                    Rectangle {
                        Layout.preferredWidth: Math.max(hLabel.implicitWidth, Math.round(compact.thickness * 0.9))
                        Layout.preferredHeight: today.barH
                        radius: today.barH / 2
                        color: compact._trackColor
                        Rectangle {
                            width: Math.round(parent.width * today.frac)
                            height: parent.height
                            radius: parent.radius
                            color: compact.summary ? compact.summary.heatColor(today.sec) : "transparent"
                        }
                    }
                }
            }

            // Vertical panel: number over a full-width bar.
            ColumnLayout {
                id: col
                anchors.centerIn: parent
                width: compact.thickness - 2 * compact.pad
                spacing: 2
                visible: compact.vertical
                PlasmaComponents3.Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: today.hasData ? compact.summary.fmtShort(today.sec) : "—"
                    font.bold: true
                    font.pixelSize: today.textPx
                    opacity: today.hasData ? 1.0 : 0.6
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: today.barH
                    radius: today.barH / 2
                    color: compact._trackColor
                    Rectangle {
                        width: Math.round(parent.width * today.frac)
                        height: parent.height
                        radius: parent.radius
                        color: compact.summary ? compact.summary.heatColor(today.sec) : "transparent"
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------------
    // "week": Mon..Fri mini bars
    // ------------------------------------------------------------------
    Component {
        id: weekView
        Item {
            id: week
            readonly property real gap: 2
            readonly property real marker: 2
            readonly property real barW: compact.vertical
                ? Math.max(3, Math.floor((compact.thickness - 2 * compact.pad - 4 * gap) / 5))
                : Math.max(4, Math.round(compact.thickness / 6))
            readonly property real barH: compact.vertical
                ? Math.round(compact.thickness * 0.6)
                : compact.thickness - 2 * compact.pad - marker - 1

            implicitWidth: compact.vertical ? compact.thickness : 5 * barW + 4 * gap + 2 * compact.pad
            implicitHeight: compact.vertical ? barH + marker + 1 + 2 * compact.pad : compact.thickness

            Row {
                anchors.centerIn: parent
                spacing: week.gap

                Repeater {
                    model: compact.summary ? (compact._v, compact.summary.workdays()) : []
                    delegate: Column {
                        spacing: 1
                        Rectangle {
                            width: week.barW
                            height: week.barH
                            radius: Math.min(2, week.barW / 2)
                            color: compact._trackColor
                            opacity: modelData.isFuture ? 0.5 : 1.0
                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: Math.round(parent.height *
                                                   Math.min(1, modelData.sec / compact.summary.targetSec))
                                radius: parent.radius
                                color: compact.summary.heatColor(modelData.sec)
                            }
                        }
                        // Today marker.
                        Rectangle {
                            width: week.barW
                            height: week.marker
                            radius: 1
                            color: modelData.isToday ? Kirigami.Theme.highlightColor : "transparent"
                        }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------------
    // "rings": mini Sprint + Horas rings
    // ------------------------------------------------------------------
    Component {
        id: ringsView
        Item {
            id: rings
            readonly property real d: compact.thickness - 2 * compact.pad
            readonly property real gap: Math.max(2, compact.pad)
            readonly property real sprintPct: compact.summary ? (compact._v, compact.summary.sprintPct()) : 0
            readonly property real hoursPct: compact.summary ? (compact._v, compact.summary.hoursPct()) : 0
            readonly property bool behind: compact.summary ? (compact._v, compact.summary.sprintBehind()) : false

            implicitWidth: compact.vertical ? compact.thickness : 2 * d + gap + 2 * compact.pad
            implicitHeight: compact.vertical ? 2 * d + gap + 2 * compact.pad : compact.thickness
            opacity: compact._hasSprint ? 1.0 : compact._dimNoSprint

            Grid {
                anchors.centerIn: parent
                columns: compact.vertical ? 1 : 2
                spacing: rings.gap

                RingGauge {
                    id: sprintRing
                    diameter: rings.d
                    thickness: Math.max(2.5, rings.d * 0.16)
                    value: rings.sprintPct
                    baseColor: compact.summary ? compact.summary.sprintColor(rings.sprintPct) : "#29B6F6"
                    trackColor: compact._trackColor
                    useFadeLoop: false
                    centerLabel: ""
                }
                RingGauge {
                    id: hoursRing
                    diameter: rings.d
                    thickness: Math.max(2.5, rings.d * 0.16)
                    value: rings.hoursPct
                    baseColor: rings.hoursPct >= 100 ? "#4CAF50" : "#81C784"
                    paleColor: "#C8E6C9"
                    trackColor: compact._trackColor
                    useFadeLoop: true
                    intermittent: rings.behind
                    centerLabel: ""
                    opacity: compact._hasHours ? 1.0 : compact._dimNoHours
                }
            }

            Component.onCompleted: {
                sprintRing.startFill();
                hoursRing.startFill();
            }
        }
    }

    // ------------------------------------------------------------------
    // "bullet": hours bar (pace color) + tick at the sprint's elapsed time
    // ------------------------------------------------------------------
    Component {
        id: bulletView
        Item {
            readonly property real barW: compact.vertical ? compact.thickness - 2 * compact.pad
                                                          : Math.round(compact.thickness * 1.6)
            readonly property real barH: Math.max(5, Math.round(compact.thickness * (compact.vertical ? 0.22 : 0.32)))
            implicitWidth: compact.vertical ? compact.thickness : barW + 2 * compact.pad
            implicitHeight: compact.vertical ? barH + 2 * compact.pad + 6 : compact.thickness
            opacity: compact._hasSprint ? 1.0 : compact._dimNoSprint

            MiniBar {
                anchors.centerIn: parent
                width: parent.barW
                height: parent.barH
                value: compact._hasHours ? compact._hoursPct : 0
                fillColor: compact._paceColor
                trackColor: compact._trackColor
                markerValue: compact._hasSprint ? compact._timePct : -1
                markerColor: Kirigami.Theme.textColor
                markerOverhang: Math.max(2, Math.round(parent.barH * 0.4))
            }
        }
    }

    // ------------------------------------------------------------------
    // "stacked": time bar over hours bar (optional % inside each)
    // ------------------------------------------------------------------
    Component {
        id: stackedView
        Item {
            id: stacked
            readonly property bool labels: compact._stackedLabels
            readonly property real gap: 2
            readonly property real barH: compact.vertical
                ? (labels ? Math.max(10, Math.round(compact.thickness * 0.26)) : Math.max(4, Math.round(compact.thickness * 0.14)))
                : (labels ? Math.max(10, Math.floor((compact.thickness - 2 * compact.pad - gap) / 2))
                          : Math.max(4, Math.round(compact.thickness * 0.2)))
            readonly property real barW: compact.vertical ? compact.thickness - 2 * compact.pad
                                                          : Math.round(compact.thickness * (labels ? 1.7 : 1.5))
            readonly property int labelPx: Math.max(7, Math.round(barH * 0.72))
            implicitWidth: compact.vertical ? compact.thickness : barW + 2 * compact.pad
            implicitHeight: compact.vertical ? 2 * barH + gap + 2 * compact.pad : compact.thickness
            opacity: compact._hasSprint ? 1.0 : compact._dimNoSprint

            Column {
                anchors.centerIn: parent
                spacing: stacked.gap
                MiniBar {
                    width: stacked.barW
                    height: stacked.barH
                    value: compact._timePct
                    fillColor: compact._timeColor
                    trackColor: compact._trackColor
                    label: stacked.labels ? compact._pctText(compact._hasSprint, compact._timePct) : ""
                    labelPx: stacked.labelPx
                    labelColor: Kirigami.Theme.textColor
                }
                MiniBar {
                    width: stacked.barW
                    height: stacked.barH
                    value: compact._hasHours ? compact._hoursPct : 0
                    fillColor: compact._hoursColor
                    trackColor: compact._trackColor
                    label: stacked.labels ? compact._pctText(compact._hasHours, compact._hoursPct) : ""
                    labelPx: stacked.labelPx
                    labelColor: Kirigami.Theme.textColor
                    opacity: compact._hasHours ? 1.0 : compact._dimNoHours
                }
            }
        }
    }

    // ------------------------------------------------------------------
    // "concentric": outer ring = time, inner ring = hours
    // ------------------------------------------------------------------
    Component {
        id: concentricView
        Item {
            id: conc
            readonly property real d: compact.thickness - 2 * compact.pad
            readonly property real t: Math.max(2.5, d * 0.13)
            readonly property real gapR: Math.max(1, t * 0.45)
            implicitWidth: compact.vertical ? compact.thickness : d + 2 * compact.pad
            implicitHeight: compact.vertical ? d + 2 * compact.pad : compact.thickness
            opacity: compact._hasSprint ? 1.0 : compact._dimNoSprint

            RingGauge {
                id: outerRing
                anchors.centerIn: parent
                diameter: conc.d
                thickness: conc.t
                value: compact._timePct
                baseColor: compact._timeColor
                trackColor: compact._trackColor
                useFadeLoop: false
                centerLabel: ""
            }
            RingGauge {
                id: innerRing
                anchors.centerIn: parent
                diameter: Math.max(6, conc.d - 2 * (conc.t + conc.gapR))
                thickness: conc.t
                value: compact._hasHours ? compact._hoursPct : 0
                baseColor: compact._hoursColor
                paleColor: "#C8E6C9"
                trackColor: compact._trackColor
                useFadeLoop: true
                intermittent: compact._behind
                centerLabel: ""
                opacity: compact._hasHours ? 1.0 : compact._dimNoHours
            }
            Component.onCompleted: { outerRing.startFill(); innerRing.startFill(); }
        }
    }

    // ------------------------------------------------------------------
    // "ringtick": hours ring (pace color) with a tick at the time
    // ------------------------------------------------------------------
    Component {
        id: ringTickView
        Item {
            readonly property real d: compact.thickness - 2 * compact.pad
            implicitWidth: compact.vertical ? compact.thickness : d + 2 * compact.pad
            implicitHeight: compact.vertical ? d + 2 * compact.pad : compact.thickness
            opacity: compact._hasSprint ? 1.0 : compact._dimNoSprint

            RingGauge {
                id: tickRing
                anchors.centerIn: parent
                diameter: parent.d
                thickness: Math.max(2.5, parent.d * 0.16)
                value: compact._hasHours ? compact._hoursPct : 0
                baseColor: compact._paceColor
                trackColor: compact._trackColor
                useFadeLoop: false
                centerLabel: ""
                markerValue: compact._hasSprint ? compact._timePct : -1
                markerColor: Kirigami.Theme.textColor
            }
            Component.onCompleted: tickRing.startFill()
        }
    }

    // ------------------------------------------------------------------
    // "thermo": two vertical bars (time, hours)
    // ------------------------------------------------------------------
    Component {
        id: thermoView
        Item {
            id: thermo
            readonly property real barW: Math.max(4, Math.round(compact.thickness / 5))
            readonly property real gap: Math.max(2, Math.round(barW * 0.6))
            readonly property real barH: compact.vertical ? Math.round(compact.thickness * 0.6)
                                                          : compact.thickness - 2 * compact.pad
            implicitWidth: compact.vertical ? compact.thickness : 2 * barW + gap + 2 * compact.pad
            implicitHeight: compact.vertical ? barH + 2 * compact.pad : compact.thickness
            opacity: compact._hasSprint ? 1.0 : compact._dimNoSprint

            Row {
                anchors.centerIn: parent
                spacing: thermo.gap
                MiniBar {
                    vertical: true
                    width: thermo.barW
                    height: thermo.barH
                    value: compact._timePct
                    fillColor: compact._timeColor
                    trackColor: compact._trackColor
                }
                MiniBar {
                    vertical: true
                    width: thermo.barW
                    height: thermo.barH
                    value: compact._hasHours ? compact._hoursPct : 0
                    fillColor: compact._hoursColor
                    trackColor: compact._trackColor
                    opacity: compact._hasHours ? 1.0 : compact._dimNoHours
                }
            }
        }
    }

    // ------------------------------------------------------------------
    // "numbers": "72% · 40%"  or the pace delta "−32%"
    // ------------------------------------------------------------------
    Component {
        id: numbersView
        Item {
            id: nums
            readonly property bool delta: compact._numbersDelta
            readonly property int px: Math.max(9, Math.min(Kirigami.Theme.defaultFont.pixelSize + 1,
                                                           Math.round(compact.thickness * (compact.vertical ? 0.26 : 0.4))))
            readonly property string deltaText: {
                if (!compact._hasHours) return "—";
                var d = compact.summary ? (compact._v, compact.summary.deltaPct()) : 0;
                return d > 0 ? "+" + d + "%" : (d < 0 ? "\u2212" + (-d) + "%" : "0%");
            }
            readonly property var layoutItem: delta ? deltaLbl : (compact.vertical ? numCol : numRow)
            implicitWidth: compact.vertical ? compact.thickness : layoutItem.implicitWidth + 2 * compact.pad
            implicitHeight: compact.vertical ? layoutItem.implicitHeight + 2 * compact.pad : compact.thickness
            opacity: compact._hasSprint ? 1.0 : compact._dimNoSprint

            PlasmaComponents3.Label {
                id: deltaLbl
                visible: nums.delta
                anchors.centerIn: parent
                text: nums.deltaText
                color: compact._hasHours ? compact._paceColor : Kirigami.Theme.textColor
                font.bold: true
                font.pixelSize: nums.px
            }
            Row {
                id: numRow
                visible: !nums.delta && !compact.vertical
                anchors.centerIn: parent
                spacing: 3
                PlasmaComponents3.Label {
                    text: compact._pctText(compact._hasSprint, compact._timePct)
                    color: compact._hasSprint ? compact._timeColor : Kirigami.Theme.textColor
                    font.bold: true
                    font.pixelSize: nums.px
                }
                PlasmaComponents3.Label {
                    text: "·"
                    opacity: 0.6
                    font.pixelSize: nums.px
                }
                PlasmaComponents3.Label {
                    text: compact._pctText(compact._hasHours, compact._hoursPct)
                    color: compact._hasHours ? compact._hoursColor : Kirigami.Theme.textColor
                    font.bold: true
                    font.pixelSize: nums.px
                }
            }
            Column {
                id: numCol
                visible: !nums.delta && compact.vertical
                anchors.centerIn: parent
                spacing: 0
                PlasmaComponents3.Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: compact._pctText(compact._hasSprint, compact._timePct)
                    color: compact._hasSprint ? compact._timeColor : Kirigami.Theme.textColor
                    font.bold: true
                    font.pixelSize: nums.px
                }
                PlasmaComponents3.Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: compact._pctText(compact._hasHours, compact._hoursPct)
                    color: compact._hasHours ? compact._hoursColor : Kirigami.Theme.textColor
                    font.bold: true
                    font.pixelSize: nums.px
                }
            }
        }
    }

    // ------------------------------------------------------------------
    // "gauge": semicircle — zone = time, needle = hours
    // ------------------------------------------------------------------
    Component {
        id: gaugeView
        Item {
            readonly property real gh: compact.vertical ? Math.round((compact.thickness - 2 * compact.pad) * 0.62)
                                                        : compact.thickness - 2 * compact.pad
            readonly property real gw: compact.vertical ? compact.thickness - 2 * compact.pad
                                                        : Math.round(gh * 1.75)
            implicitWidth: compact.vertical ? compact.thickness : gw + 2 * compact.pad
            implicitHeight: compact.vertical ? gh + 2 * compact.pad : compact.thickness
            opacity: compact._hasSprint ? 1.0 : compact._dimNoSprint

            MiniSpeedometer {
                anchors.centerIn: parent
                width: parent.gw
                height: parent.gh
                thickness: Math.max(2.5, parent.gh * 0.14)
                zoneValue: compact._timePct
                zoneColor: compact._timeColor
                needleValue: compact._hasHours ? compact._hoursPct : 0
                showNeedle: compact._hasHours
                needleColor: Kirigami.Theme.textColor
                trackColor: compact._trackColor
            }
        }
    }

    // ------------------------------------------------------------------
    // "icon": the plain calendar icon
    // ------------------------------------------------------------------
    Component {
        id: iconView
        Item {
            implicitWidth: compact.thickness
            implicitHeight: compact.thickness
            Kirigami.Icon {
                anchors.fill: parent
                anchors.margins: compact.pad
                source: "view-calendar-week"
            }
        }
    }
}
