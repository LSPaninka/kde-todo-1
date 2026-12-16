/*
 * CompactRepresentation.qml - panel view.
 *
 * Four views, chosen in the config (worklogPanelView) or by turning the
 * mouse wheel over the widget (today → week → rings → icon → today):
 *
 *   "today": hours logged today + a bar against the daily target
 *            (red → yellow → green, the month heatmap's ramp).
 *   "week":  five mini bars, Monday..Friday; today is underlined.
 *   "rings": tiny Sprint (time elapsed) and Horas (hours logged) rings.
 *   "icon":  the plain calendar icon.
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

    readonly property var _views: ["today", "week", "rings", "icon"]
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

    // Alert dot. On data views it gets its own room (right side on a
    // horizontal panel, top on a vertical one) so it never covers numbers or
    // rings; on the plain icon it overlaps the corner, like a badge.
    readonly property bool _alert: summary ? (_v, summary.alertActive()) : false
    readonly property real _dot: Math.max(6, Math.round(thickness * 0.24))
    readonly property real _reserve: (_alert && view !== "icon") ? Math.round(_dot * 0.8) : 0

    // Size follows the active view along the panel's free axis.
    readonly property real _contentLength: (viewLoader.item
        ? (vertical ? viewLoader.item.implicitHeight : viewLoader.item.implicitWidth)
        : thickness) + _reserve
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
        sourceComponent: compact.view === "week"  ? weekView
                       : compact.view === "rings" ? ringsView
                       : compact.view === "icon"  ? iconView
                       : todayView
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
                }
            }

            Component.onCompleted: {
                sprintRing.startFill();
                hoursRing.startFill();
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
