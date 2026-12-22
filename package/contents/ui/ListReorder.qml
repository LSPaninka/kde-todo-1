/*
 * ListReorder.qml - drag-to-reorder controller for a ListView whose model is
 * a plain JS array (the stores' style).
 *
 * Declare it INSIDE the ListView (it becomes part of the content, so the
 * insertion line scrolls with the rows) and give each delegate a
 * ReorderHandle pointing at it. While dragging nothing in the model changes —
 * reassigning the array would recreate the delegates and kill the drag —
 * only a highlight line shows where the row will land. On release it emits
 * moveRequested(from, to), with `to` being the row's final index; the view
 * applies it through its store, which persists the new order.
 *
 * Auto-scrolls when the pointer nears the top/bottom edge. Set `enabled:
 * false` to turn reordering off (e.g. while a search filter is active).
 */

import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: ctl

    property var listView
    property bool active: fromIndex >= 0
    property int fromIndex: -1
    property int toIndex: -1          // insertion slot, 0..count
    property real _pointerY: 0        // content coordinates

    signal moveRequested(int from, int to)

    // Lives in the ListView's content item; doesn't take part in layout.
    x: 0
    y: 0
    width: listView ? listView.width : 0
    height: 0
    z: 100

    function begin(index, contentY) {
        if (!enabled || !listView) return;
        fromIndex = index;
        update(contentY);
    }
    function update(contentY) {
        if (!active) return;
        _pointerY = contentY;
        toIndex = _slotAt(contentY);
        var viewY = contentY - listView.contentY;
        autoScroll.dir = viewY < 24 ? -1 : (viewY > listView.height - 24 ? 1 : 0);
    }
    function end() {
        if (active && toIndex >= 0) {
            var to = toIndex > fromIndex ? toIndex - 1 : toIndex;
            var from = fromIndex;
            cancel();
            if (to !== from) moveRequested(from, to);
            return;
        }
        cancel();
    }
    function cancel() {
        fromIndex = -1;
        toIndex = -1;
        autoScroll.dir = 0;
    }

    // Insertion slot for a pointer at content-y `cy`: before the row under
    // the pointer if it's in that row's upper half, after it otherwise.
    function _slotAt(cy) {
        if (!listView || listView.count === 0) return 0;
        var idx = listView.indexAt(listView.width / 2, cy);
        if (idx < 0) {
            // In the spacing between two rows: slot right after the row above.
            var above = listView.indexAt(listView.width / 2, cy - (listView.spacing || 0) - 1);
            if (above >= 0) return above + 1;
            var first = listView.itemAtIndex(0);
            return (first && cy < first.y) ? 0 : listView.count;
        }
        var it = listView.itemAtIndex(idx);
        if (!it) return idx;
        return cy < it.y + it.height / 2 ? idx : idx + 1;
    }

    function _slotY(slot) {
        if (!listView || listView.count === 0) return 0;
        var gap = (listView.spacing || 0) / 2;
        if (slot < listView.count) {
            var it = listView.itemAtIndex(slot);
            return it ? it.y - gap - 1 : 0;
        }
        var last = listView.itemAtIndex(listView.count - 1);
        return last ? last.y + last.height + gap - 1 : 0;
    }

    // A drop into the row's own slot (just above or below it) is a no-op.
    readonly property bool _wouldMove:
        active && toIndex >= 0 && toIndex !== fromIndex && toIndex !== fromIndex + 1

    Rectangle {
        visible: ctl._wouldMove
        x: 0
        y: ctl._wouldMove ? ctl._slotY(ctl.toIndex) : 0
        width: ctl.width
        height: 3
        radius: 1.5
        color: Kirigami.Theme.highlightColor
    }

    // The model must not change under a drag (delegates would be rebuilt).
    Connections {
        target: ctl.listView || null
        function onModelChanged() { ctl.cancel(); }
    }

    Timer {
        id: autoScroll
        property int dir: 0
        interval: 30
        repeat: true
        running: ctl.active && dir !== 0
        onTriggered: {
            var lv = ctl.listView;
            var maxY = Math.max(0, lv.contentHeight - lv.height);
            var before = lv.contentY;
            lv.contentY = Math.max(0, Math.min(maxY, lv.contentY + dir * 8));
            ctl.update(ctl._pointerY + (lv.contentY - before));
        }
    }
}
