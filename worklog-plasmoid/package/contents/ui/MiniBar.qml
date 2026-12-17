/*
 * MiniBar.qml - tiny progress bar for the panel views.
 *
 *   - Horizontal (fills left → right) or vertical (fills bottom → top).
 *   - Optional label centered inside the bar. It is drawn twice — light on
 *     the empty track, dark clipped to the filled part — so it stays
 *     readable wherever the fill edge falls (classic progress-bar trick).
 *   - Optional marker: a thin line across the bar at `markerValue` (0..100),
 *     used by the bullet view to show "where you should be".
 */

import QtQuick

Item {
    id: bar

    property real value: 0                     // 0..100
    property color fillColor: "#81C784"
    property color trackColor: Qt.rgba(1, 1, 1, 0.18)
    property bool vertical: false

    property string label: ""
    property int labelPx: 9
    property color labelColor: "white"         // over the empty track
    property color labelOnFillColor: "#1a1a1a" // over the fill

    property real markerValue: -1              // < 0 = no marker
    property color markerColor: "white"
    property real markerOverhang: 2

    readonly property real _f: Math.max(0, Math.min(1, value / 100))
    readonly property real _r: Math.min(width, height) / 2

    Rectangle {
        anchors.fill: parent
        radius: bar._r
        color: bar.trackColor

        Text {
            anchors.centerIn: parent
            visible: bar.label.length > 0
            text: bar.label
            color: bar.labelColor
            font.pixelSize: bar.labelPx
            font.bold: true
        }
    }

    // The fill is a full-size rounded rectangle clipped to the filled part,
    // so the start keeps its rounded end and the label lines up exactly.
    Item {
        id: fillClip
        clip: true
        x: 0
        y: bar.vertical ? bar.height - height : 0
        width: bar.vertical ? bar.width : Math.round(bar.width * bar._f)
        height: bar.vertical ? Math.round(bar.height * bar._f) : bar.height

        Rectangle {
            x: 0
            y: bar.vertical ? fillClip.height - bar.height : 0
            width: bar.width
            height: bar.height
            radius: bar._r
            color: bar.fillColor

            Text {
                anchors.centerIn: parent
                visible: bar.label.length > 0
                text: bar.label
                color: bar.labelOnFillColor
                font.pixelSize: bar.labelPx
                font.bold: true
            }
        }
    }

    Rectangle {
        visible: bar.markerValue >= 0
        readonly property real _m: Math.max(0, Math.min(1, bar.markerValue / 100))
        x: bar.vertical ? -bar.markerOverhang
                        : Math.round(bar.width * _m) - width / 2
        y: bar.vertical ? Math.round(bar.height * (1 - _m)) - height / 2
                        : -bar.markerOverhang
        width: bar.vertical ? bar.width + 2 * bar.markerOverhang : 2
        height: bar.vertical ? 2 : bar.height + 2 * bar.markerOverhang
        radius: 1
        color: bar.markerColor
    }
}
