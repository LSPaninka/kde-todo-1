/*
 * ListReorder.qml - live drag-to-reorder controller for a ListView whose
 * model is a plain JS array (the stores' style).
 *
 * Declare it INSIDE the ListView and give each delegate:
 *   - a ReorderDragArea (the ≡ grip via ReorderHandle, and/or a Shift+drag
 *     area over the whole row) pointing at it, and
 *   - `transform: Translate { y: controller.offsetFor(index) }` (+ a
 *     Behavior, see TaskItem / JiraIssueItem) and a raised z while dragged.
 *
 * While dragging, the grabbed row follows the pointer and the rows it passes
 * slide out of the way — purely visual offsets: the model is NOT touched
 * mid-drag (reassigning the JS array would rebuild the delegates and kill the
 * drag). On release the grabbed row glides into its slot, and only then
 * moveRequested(from, to) is emitted; the view applies it through its store,
 * whose new order matches what's already on screen, so nothing jumps.
 *
 * Auto-scrolls near the top/bottom edge. `enabled: false` turns it off (e.g.
 * while a search filter is active).
 */

import QtQuick

Item {
    id: ctl

    property var listView
    readonly property bool active: fromIndex >= 0
    property int fromIndex: -1
    property int toIndex: -1          // final index the grabbed row would take
    property bool settling: false     // release animation running
    property real _startY: 0          // content y where the drag started
    property real _pointerY: 0        // current content y of the pointer
    property real _rowStep: 0         // grabbed row height + spacing
    property real _settleOffset: 0

    // Duration of the slide / settle animations (ms); delegates use it too.
    readonly property int animMs: 140

    signal moveRequested(int from, int to)

    x: 0
    y: 0
    width: 0
    height: 0

    // Vertical offset to draw delegate `index` at, given the current drag.
    function offsetFor(index) {
        if (fromIndex < 0) return 0;
        if (index === fromIndex) return settling ? _settleOffset : (_pointerY - _startY);
        var to = toIndex;
        if (to > fromIndex && index > fromIndex && index <= to) return -_rowStep;
        if (to < fromIndex && index >= to && index < fromIndex) return _rowStep;
        return 0;
    }
    function isDragged(index) { return fromIndex >= 0 && index === fromIndex; }

    function begin(index, contentY) {
        if (!enabled || !listView || settling) return;
        var it = listView.itemAtIndex(index);
        if (!it) return;
        _rowStep = it.height + (listView.spacing || 0);
        _startY = contentY;
        _pointerY = contentY;
        fromIndex = index;
        toIndex = index;
    }

    function update(contentY) {
        if (fromIndex < 0 || settling) return;
        _pointerY = contentY;
        toIndex = _targetIndex();
        var viewY = contentY - listView.contentY;
        autoScroll.dir = viewY < 24 ? -1 : (viewY > listView.height - 24 ? 1 : 0);
    }

    function end() {
        if (fromIndex < 0 || settling) return;
        autoScroll.dir = 0;
        // Glide the grabbed row into its slot, then commit.
        _settleOffset = (toIndex - fromIndex) * _rowStep;
        settling = true;
        settleTimer.restart();
    }

    function cancel() {
        settleTimer.stop();
        autoScroll.dir = 0;
        settling = false;
        fromIndex = -1;
        toIndex = -1;
    }

    // Where the grabbed row lands: compare its CENTER (as it's drawn now)
    // with the other rows' centers, in their original layout positions.
    function _targetIndex() {
        var it = listView.itemAtIndex(fromIndex);
        if (!it) return fromIndex;
        var center = it.y + (_pointerY - _startY) + it.height / 2;
        var target = fromIndex;
        for (var i = fromIndex + 1; i < listView.count; i++) {
            var o = listView.itemAtIndex(i);
            if (!o || center < o.y + o.height / 2) break;
            target = i;
        }
        if (target === fromIndex) {
            for (var j = fromIndex - 1; j >= 0; j--) {
                var p = listView.itemAtIndex(j);
                if (!p || center > p.y + p.height / 2) break;
                target = j;
            }
        }
        return target;
    }

    Timer {
        id: settleTimer
        interval: ctl.animMs + 20
        onTriggered: {
            var from = ctl.fromIndex, to = ctl.toIndex;
            // Commit first: the store's new order rebuilds the delegates in
            // exactly the positions now on screen; then clear the offsets.
            if (to !== from && from >= 0) ctl.moveRequested(from, to);
            ctl.cancel();
        }
    }

    // The model must not change under a drag (delegates would be rebuilt).
    Connections {
        target: ctl.listView || null
        function onModelChanged() { if (!ctl.settling) ctl.cancel(); }
    }

    Timer {
        id: autoScroll
        property int dir: 0
        interval: 30
        repeat: true
        running: ctl.active && !ctl.settling && dir !== 0
        onTriggered: {
            var lv = ctl.listView;
            var maxY = Math.max(0, lv.contentHeight - lv.height);
            var before = lv.contentY;
            lv.contentY = Math.max(0, Math.min(maxY, lv.contentY + dir * 8));
            ctl.update(ctl._pointerY + (lv.contentY - before));
        }
    }
}
