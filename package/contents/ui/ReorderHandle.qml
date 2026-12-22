/*
 * ReorderHandle.qml - the ≡ grip at the left of a row. Pressing and dragging
 * it drives a ListReorder controller; the rest of the row keeps its own
 * clicks. Hidden when there's no controller or reordering is disabled.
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

    MouseArea {
        id: grip
        anchors.fill: parent
        anchors.margins: -3
        hoverEnabled: true
        preventStealing: true        // the ListView must not flick instead
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        function _cy(mouse) {
            return mapToItem(handle.controller.listView.contentItem, mouse.x, mouse.y).y;
        }
        onPressed: (mouse) => handle.controller.begin(handle.index, _cy(mouse))
        onPositionChanged: (mouse) => { if (pressed) handle.controller.update(_cy(mouse)); }
        onReleased: handle.controller.end()
        onCanceled: handle.controller.cancel()
    }
}
