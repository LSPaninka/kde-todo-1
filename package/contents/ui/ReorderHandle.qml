/*
 * ReorderHandle.qml - the ≡ grip at the left of a row. Pressing and dragging
 * it drives a ListReorder controller (see ReorderDragArea); the rest of the
 * row keeps its own clicks. Hidden when there's no controller or reordering
 * is disabled.
 */

import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: handle

    property var controller          // ListReorder
    property int index: -1           // the row's index in the ListView

    visible: !!controller && controller.enabled
    implicitWidth: 14
    implicitHeight: 22

    Kirigami.Icon {
        anchors.centerIn: parent
        width: 14
        height: 14
        source: "handle-sort"
        opacity: grip.containsMouse || grip.pressed ? 0.95 : 0.4
    }

    ReorderDragArea {
        id: grip
        anchors.fill: parent
        anchors.margins: -3
        hoverEnabled: true
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        controller: handle.controller
        index: handle.index
    }
}
