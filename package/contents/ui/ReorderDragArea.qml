/*
 * ReorderDragArea.qml - MouseArea that drives a ListReorder controller.
 *
 *   requireShift: false → any left press starts a drag (the ≡ grip).
 *   requireShift: true  → only Shift+press does; any other press is rejected
 *                         so it falls through to whatever is underneath
 *                         (buttons, checkboxes, the row's own click). Put it
 *                         on top of the whole row to drag from anywhere.
 */

import QtQuick

MouseArea {
    id: area

    property var controller          // ListReorder
    property int index: -1           // the row's index in the ListView
    property bool requireShift: false

    acceptedButtons: Qt.LeftButton
    preventStealing: true            // the ListView must not flick instead

    function _cy(mouse) {
        return mapToItem(controller.listView.contentItem, mouse.x, mouse.y).y;
    }

    onPressed: (mouse) => {
        if (!controller || !controller.enabled || controller.settling ||
            (requireShift && !(mouse.modifiers & Qt.ShiftModifier))) {
            mouse.accepted = false;
            return;
        }
        controller.begin(index, _cy(mouse));
    }
    onPositionChanged: (mouse) => { if (pressed) controller.update(_cy(mouse)); }
    onReleased: { if (controller) controller.end(); }
    onCanceled: { if (controller) controller.cancel(); }
}
