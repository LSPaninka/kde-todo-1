/*
 * MiniSpeedometer.qml - semicircular gauge for the panel's "velocímetro"
 * view. The colored zone along the arc is the sprint's elapsed time
 * (`zoneValue`); the needle is the share of hours logged (`needleValue`).
 * Needle short of the zone's end = behind; past it = ahead.
 */

import QtQuick

Item {
    id: gauge

    property real zoneValue: 0          // 0..100
    property color zoneColor: "#29B6F6"
    property real needleValue: 0        // 0..100
    property color needleColor: "white"
    property color trackColor: Qt.rgba(1, 1, 1, 0.18)
    property real thickness: 4
    property bool showNeedle: true

    onZoneValueChanged: canvas.requestPaint()
    onZoneColorChanged: canvas.requestPaint()
    onNeedleValueChanged: canvas.requestPaint()
    onNeedleColorChanged: canvas.requestPaint()
    onTrackColorChanged: canvas.requestPaint()
    onShowNeedleChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true
        onPaint: {
            var ctx = getContext("2d");
            ctx.reset();
            ctx.clearRect(0, 0, width, height);
            var t = gauge.thickness;
            var hub = Math.max(2, t * 0.6);
            var cx = width / 2;
            var cy = height - hub - 1;
            var r = Math.max(2, Math.min(width / 2 - t / 2 - 1, cy - t / 2 - 1));

            // Track: the whole upper half, left → right.
            ctx.lineCap = "round";
            ctx.lineWidth = t;
            ctx.beginPath();
            ctx.arc(cx, cy, r, Math.PI, 2 * Math.PI);
            ctx.strokeStyle = gauge.trackColor;
            ctx.stroke();

            // Zone: elapsed sprint time.
            var z = Math.max(0, Math.min(100, gauge.zoneValue)) / 100;
            if (z > 0) {
                ctx.beginPath();
                ctx.arc(cx, cy, r, Math.PI, Math.PI + z * Math.PI);
                ctx.strokeStyle = gauge.zoneColor;
                ctx.stroke();
            }

            // Needle: hours logged.
            if (gauge.showNeedle) {
                var n = Math.max(0, Math.min(100, gauge.needleValue)) / 100;
                var a = Math.PI + n * Math.PI;
                var len = r + t / 2;
                ctx.lineCap = "round";
                ctx.lineWidth = Math.max(1.5, t * 0.45);
                ctx.beginPath();
                ctx.moveTo(cx, cy);
                ctx.lineTo(cx + Math.cos(a) * len, cy + Math.sin(a) * len);
                ctx.strokeStyle = gauge.needleColor;
                ctx.stroke();
            }

            // Hub.
            ctx.beginPath();
            ctx.arc(cx, cy, hub, 0, 2 * Math.PI);
            ctx.fillStyle = gauge.needleColor;
            ctx.fill();
        }
    }
}
