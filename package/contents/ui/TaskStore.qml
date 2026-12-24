/*
 * TaskStore.qml
 *
 * Central data store for the Categorized ToDo plasmoid.
 *
 * Persistence: SQLite via QtQuick.LocalStorage 2.15 (see Database.qml).
 * Each mutation writes to SQLite immediately within an atomic
 * transaction — no debounce, no buffered file I/O. SQLite's own WAL
 * (or rollback journal) guarantees durability across reboots.
 *
 * Source of truth in memory:
 *   tasks    : array of plain JS objects (active tasks)
 *   archived : array of plain JS objects (archived tasks)
 *   version  : bump counter for QML binding refresh
 *
 * Task shape (same as before):
 *   {
 *     id, title, description, category, priority,
 *     done, createdAt, archivedAt,
 *     subtasks: [ { id, title, priority, done } ]
 *   }
 */

import QtQuick
import org.kde.plasma.plasmoid

QtObject {
    id: store

    // Injected from main.qml.
    property var plasmoid: null
    property var database: null

    property var tasks: []
    property var archived: []
    property int version: 0

    property int _nextId: 1
    property bool _loaded: false

    // Which category tab the popup should show. Set by requestCategory() when
    // the user clicks a panel swatch so the popup jumps to that category.
    property int selectedCategory: -1

    signal changed()
    // Emitted by requestCategory(); TodoView listens and switches tabs.
    signal categoryRequested(int index)

    // Ask the popup to jump to a given ToDo category (from a panel swatch).
    function requestCategory(index) {
        selectedCategory = index;
        categoryRequested(index);
    }

    // ------------------------------------------------------------------
    // Lifecycle
    // ------------------------------------------------------------------

    function load() {
        if (!database) {
            console.warn("TaskStore.load: no Database");
            _loaded = true;
            _bump();
            return;
        }
        var data = database.loadAllTasks();
        tasks = data.active.map(_normalize);
        archived = data.archived.map(_normalize);
        _nextId = Math.max(1, data.maxId + 1);
        _loaded = true;
        _bump();
    }

    // Kept for API compatibility with the old caller chain — SQLite is
    // synchronous so there's nothing to flush.
    function flushNow() { /* no-op */ }

    // ------------------------------------------------------------------
    // Helpers
    // ------------------------------------------------------------------

    function _bump() {
        version = version + 1;
        changed();
    }

    function _normalize(t) {
        return {
            id: t.id || 0,
            title: t.title || "",
            description: t.description || "",
            category: (t.category === undefined) ? 0 : (t.category | 0),
            priority: t.priority || "M",
            done: !!t.done,
            createdAt: t.createdAt || Date.now(),
            archivedAt: t.archivedAt || 0,
            notionPageId: t.notionPageId || "",
            updatedAt: t.updatedAt || 0,
            notionLastEdited: t.notionLastEdited || "",
            notionSyncedAt: t.notionSyncedAt || 0,
            jiraKey: t.jiraKey || "",
            // Manual order inside its category (lower = higher in the list).
            position: t.position | 0,
            subtasks: (t.subtasks || []).map(function(s) {
                return {
                    id: s.id || 0,
                    title: s.title || "",
                    priority: s.priority || "M",
                    done: !!s.done
                };
            })
        };
    }

    // Stamp the local last-modified time. Called by every mutation so the
    // Notion sync engine can do newest-wins conflict resolution.
    function _touch(t) {
        t.updatedAt = Date.now();
    }

    function _categoryName(i) {
        if (!plasmoid) return "category-" + i;
        var arr = Plasmoid.configuration.categoryNames || [];
        return arr[i] || ("category-" + i);
    }

    // ------------------------------------------------------------------
    // Queries
    // ------------------------------------------------------------------

    // Tasks of a category in their manual order (position, then id).
    function tasksForCategory(catIndex) {
        var out = [];
        for (var i = 0; i < tasks.length; i++) {
            if (tasks[i].category === catIndex) out.push(tasks[i]);
        }
        out.sort(function(a, b) { return (a.position - b.position) || (a.id - b.id); });
        return out;
    }

    // Position that puts a task at the end of `catIndex` (excluding `exceptId`).
    function _endPosition(catIndex, exceptId) {
        var max = -1;
        for (var i = 0; i < tasks.length; i++) {
            var t = tasks[i];
            if (t.category === catIndex && t.id !== exceptId && t.position > max) max = t.position;
        }
        return max + 1;
    }

    // Header button: reorder a whole category newest → oldest (createdAt,
    // then id, both descending) and persist it as the manual order.
    function sortCategoryNewestFirst(catIndex) {
        var list = tasksForCategory(catIndex);
        list.sort(function(a, b) {
            return ((Number(b.createdAt) || 0) - (Number(a.createdAt) || 0)) || (b.id - a.id);
        });
        var changes = [];
        for (var p = 0; p < list.length; p++) {
            if (list[p].position !== p) {
                list[p].position = p;
                changes.push({ id: list[p].id, position: p });
            }
        }
        if (database && changes.length) database.setTaskPositions(changes);
        _bump();
    }

    // Drag-to-reorder: move a task to `toIndex` within its category's list
    // (as returned by tasksForCategory) and renumber that category 0..n-1.
    // Ordering isn't a content edit, so updatedAt (Notion sync) isn't touched.
    function moveTask(id, toIndex) {
        var i = _indexOf(tasks, id);
        if (i < 0) return;
        var list = tasksForCategory(tasks[i].category);
        var from = -1;
        for (var k = 0; k < list.length; k++) if (list[k].id === id) { from = k; break; }
        if (from < 0) return;
        toIndex = Math.max(0, Math.min(list.length - 1, toIndex | 0));
        if (toIndex === from) return;
        var moved = list.splice(from, 1)[0];
        list.splice(toIndex, 0, moved);
        var changes = [];
        for (var p = 0; p < list.length; p++) {
            if (list[p].position !== p) {
                list[p].position = p;
                changes.push({ id: list[p].id, position: p });
            }
        }
        if (database && changes.length) database.setTaskPositions(changes);
        _bump();
    }

    function pendingCountForCategory(catIndex) {
        var c = 0;
        for (var i = 0; i < tasks.length; i++) {
            if (tasks[i].category === catIndex && !tasks[i].done) c++;
        }
        return c;
    }

    function totalPending() {
        var c = 0;
        for (var i = 0; i < tasks.length; i++) if (!tasks[i].done) c++;
        return c;
    }

    function _indexOf(arr, id) {
        for (var i = 0; i < arr.length; i++) if (arr[i].id === id) return i;
        return -1;
    }

    function getTask(id) {
        var i = _indexOf(tasks, id);
        return (i >= 0) ? tasks[i] : null;
    }

    // Search active + archived (used by the Notion sync push side).
    function getAnyTask(id) {
        var i = _indexOf(tasks, id);
        if (i >= 0) return tasks[i];
        var k = _indexOf(archived, id);
        return (k >= 0) ? archived[k] : null;
    }

    function isArchived(id) {
        return _indexOf(archived, id) >= 0;
    }

    // ------------------------------------------------------------------
    // Mutations — each one writes to SQLite immediately.
    // ------------------------------------------------------------------

    function addTask(title, category, priority, description) {
        var t = _normalize({
            id: _nextId++,
            title: title,
            category: category | 0,
            priority: priority || "M",
            description: description || ""
        });
        t.position = _endPosition(t.category);
        _touch(t);
        tasks.push(t);
        if (database) database.saveTask(t, false);
        _bump();
        return t.id;
    }

    function updateTask(id, fields) {
        var i = _indexOf(tasks, id);
        if (i < 0) return;
        var t = tasks[i];
        var oldCat = t.category;
        for (var k in fields) if (fields.hasOwnProperty(k)) t[k] = fields[k];
        if (t.category !== oldCat) t.position = _endPosition(t.category, t.id);
        _touch(t);
        tasks[i] = t;
        if (database) database.saveTask(t, false);
        _bump();
    }

    function toggleTaskDone(id) {
        var i = _indexOf(tasks, id);
        if (i < 0) return;
        tasks[i].done = !tasks[i].done;
        _touch(tasks[i]);
        if (database) database.saveTask(tasks[i], false);
        _bump();
    }

    // Link (or unlink, with "") a task to a Jira issue/subtask key.
    function setJiraKey(id, key) {
        var loc = _locById(id);
        if (!loc) return;
        var t = loc.arr[loc.i];
        t.jiraKey = key || "";
        _touch(t);
        if (database) database.saveTask(t, loc.archived);
        _bump();
    }

    function addSubtask(taskId, title, priority) {
        var i = _indexOf(tasks, taskId);
        if (i < 0) return;
        tasks[i].subtasks.push({
            id: _nextId++,
            title: title,
            priority: priority || "M",
            done: false
        });
        _touch(tasks[i]);
        if (database) database.saveTask(tasks[i], false);
        _bump();
    }

    function updateSubtask(taskId, subId, fields) {
        var i = _indexOf(tasks, taskId);
        if (i < 0) return;
        var subs = tasks[i].subtasks;
        for (var j = 0; j < subs.length; j++) {
            if (subs[j].id === subId) {
                for (var k in fields) if (fields.hasOwnProperty(k)) subs[j][k] = fields[k];
                _touch(tasks[i]);
                if (database) database.saveTask(tasks[i], false);
                _bump();
                return;
            }
        }
    }

    function toggleSubtaskDone(taskId, subId) {
        var i = _indexOf(tasks, taskId);
        if (i < 0) return;
        var subs = tasks[i].subtasks;
        for (var j = 0; j < subs.length; j++) {
            if (subs[j].id === subId) {
                subs[j].done = !subs[j].done;
                _touch(tasks[i]);
                if (database) database.saveTask(tasks[i], false);
                _bump();
                return;
            }
        }
    }

    function removeSubtask(taskId, subId) {
        var i = _indexOf(tasks, taskId);
        if (i < 0) return;
        var subs = tasks[i].subtasks;
        for (var j = 0; j < subs.length; j++) {
            if (subs[j].id === subId) {
                subs.splice(j, 1);
                _touch(tasks[i]);
                if (database) database.saveTask(tasks[i], false);
                _bump();
                return;
            }
        }
    }

    // Replace a task's whole subtask list in one shot (used by the task edit
    // dialog, where subtasks are now added/edited/removed). Entries without an
    // id get a fresh one; blank titles are dropped; `done` is preserved.
    function setTaskSubtasks(taskId, subs) {
        var i = _indexOf(tasks, taskId);
        if (i < 0) return;
        var out = [];
        for (var j = 0; j < (subs ? subs.length : 0); j++) {
            var s = subs[j] || {};
            var title = ("" + (s.title || "")).trim();
            if (title.length === 0) continue;
            out.push({
                id: s.id ? s.id : _nextId++,
                title: title,
                priority: s.priority || "M",
                done: !!s.done
            });
        }
        tasks[i].subtasks = out;
        _touch(tasks[i]);
        if (database) database.saveTask(tasks[i], false);
        _bump();
    }

    function archiveTask(id) {
        var i = _indexOf(tasks, id);
        if (i < 0) return;
        var t = tasks[i];
        t.archivedAt = Date.now();
        t.done = true;
        _touch(t);
        archived.unshift(t);
        tasks.splice(i, 1);
        if (database) database.saveTask(t, true);
        _bump();
    }

    function restoreTask(id) {
        var i = _indexOf(archived, id);
        if (i < 0) return;
        var t = archived[i];
        t.archivedAt = 0;
        t.done = false;
        t.position = _endPosition(t.category, t.id);
        _touch(t);
        tasks.push(t);
        archived.splice(i, 1);
        if (database) database.saveTask(t, false);
        _bump();
    }

    function deleteArchived(id) {
        var i = _indexOf(archived, id);
        if (i < 0) return;
        archived.splice(i, 1);
        if (database) database.deleteTask(id);
        _bump();
    }

    function clearArchive() {
        archived = [];
        if (database) database.clearArchive();
        _bump();
    }

    // ------------------------------------------------------------------
    // Export / Import (used by the Export/Import dialogs in the UI)
    // ------------------------------------------------------------------

    function exportCategoryJson(catIndex) {
        var out = [];
        for (var i = 0; i < tasks.length; i++) {
            if (tasks[i].category === catIndex) out.push(tasks[i]);
        }
        return JSON.stringify({
            schema: "categorizedtodo.v1",
            exportedAt: Date.now(),
            category: catIndex,
            categoryName: _categoryName(catIndex),
            tasks: out
        }, null, 2);
    }

    function importCategoryJson(catIndex, jsonText) {
        var data = JSON.parse(jsonText);
        var src = null;
        if (Array.isArray(data)) src = data;
        else if (data && Array.isArray(data.tasks)) src = data.tasks;
        else throw new Error("Unrecognized JSON structure");

        var imported = 0;
        for (var i = 0; i < src.length; i++) {
            var raw = src[i];
            if (!raw || typeof raw !== "object") continue;
            var t = _normalize(raw);
            t.id = _nextId++;
            t.category = catIndex;
            t.archivedAt = 0;
            t.notionPageId = "";   // imported tasks are new to Notion
            _touch(t);
            for (var j = 0; j < t.subtasks.length; j++) {
                t.subtasks[j].id = _nextId++;
            }
            t.position = _endPosition(catIndex);
            tasks.push(t);
            if (database) database.saveTask(t, false);
            imported++;
        }
        _bump();
        return imported;
    }

    // ------------------------------------------------------------------
    // Category-count adjustments
    // ------------------------------------------------------------------

    function reassignOutOfRangeCategories(newCount) {
        var dirty = false;
        for (var i = 0; i < tasks.length; i++) {
            if (tasks[i].category >= newCount) {
                tasks[i].category = newCount - 1;
                tasks[i].position = _endPosition(newCount - 1, tasks[i].id);
                if (database) database.saveTask(tasks[i], false);
                dirty = true;
            }
        }
        for (var j = 0; j < archived.length; j++) {
            if (archived[j].category >= newCount) {
                archived[j].category = newCount - 1;
                if (database) database.saveTask(archived[j], true);
                dirty = true;
            }
        }
        if (dirty) _bump();
    }

    // Kept for API compatibility — was only used to rewrite filename
    // slugs in the old JSON-file backend.
    function notifyCategoryNamesChanged() { /* no-op for SQLite backend */ }

    // ------------------------------------------------------------------
    // Notion sync support
    //
    // The sync engine (NotionSyncStore) reads `tasks` / `archived` directly
    // for the push side and calls these helpers for the pull side. Sync
    // never bumps updatedAt on its own (that timestamp only tracks *user*
    // edits) — it writes the remote timestamp so newest-wins converges.
    // ------------------------------------------------------------------

    function _findByNotion(pageId) {
        if (!pageId) return null;
        for (var i = 0; i < tasks.length; i++)
            if (tasks[i].notionPageId === pageId) return { arr: tasks, i: i, archived: false };
        for (var j = 0; j < archived.length; j++)
            if (archived[j].notionPageId === pageId) return { arr: archived, i: j, archived: true };
        return null;
    }

    function _ensureSubIds(t) {
        var subs = t.subtasks || [];
        for (var i = 0; i < subs.length; i++) {
            if (!subs[i].id) subs[i].id = _nextId++;
        }
    }

    // Snapshot of every task (active + archived) for the push side.
    function allTasksForSync() {
        var out = [];
        for (var i = 0; i < tasks.length; i++)   out.push(tasks[i]);
        for (var j = 0; j < archived.length; j++) out.push(archived[j]);
        return out;
    }

    function _locById(taskId) {
        var i = _indexOf(tasks, taskId);
        if (i >= 0) return { arr: tasks, i: i, archived: false };
        var k = _indexOf(archived, taskId);
        if (k >= 0) return { arr: archived, i: k, archived: true };
        return null;
    }

    // localChanged(task) == the user edited this task since the last sync.
    // Uses two local-clock timestamps only, so it's immune to clock skew
    // between this machine and Notion's servers.
    function notionLocalChanged(t) {
        return (Number(t.updatedAt) || 0) > (Number(t.notionSyncedAt) || 0);
    }

    // After a push (create or update), remember the page id + the remote
    // last_edited_time we just produced, and stamp notionSyncedAt to now so
    // the pair reads as "in sync" on the next round.
    function markPushed(taskId, pageId, notionLastEdited) {
        var loc = _locById(taskId);
        if (!loc) return;
        var t = loc.arr[loc.i];
        if (pageId) t.notionPageId = pageId;
        t.notionLastEdited = notionLastEdited || t.notionLastEdited;
        t.notionSyncedAt = Date.now();
        if (database) database.saveTask(t, loc.archived);
        _bump();
    }

    // Upsert a task that came from Notion (pull side). `remote` fields:
    //   notionPageId, notionLastEdited (string), title, description,
    //   category, priority, done, archived (bool), subtasks[].
    // Stamps notionSyncedAt/updatedAt so the pair reads as "in sync".
    // Returns the local task id.
    function applyRemoteUpsert(remote) {
        var now = Date.now();
        var loc = _findByNotion(remote.notionPageId);
        var t;
        if (loc) {
            t = loc.arr[loc.i];
            var prevCat   = t.category;
            t.title       = remote.title;
            t.description = remote.description;
            t.category    = remote.category | 0;
            t.priority    = remote.priority || "M";
            t.done        = !!remote.done;
            t.notionLastEdited = remote.notionLastEdited || "";
            t.notionSyncedAt   = now;
            t.updatedAt        = now;   // pulled state == synced state
            t.subtasks    = (remote.subtasks || []).map(function(s) {
                return { id: s.id || 0, title: s.title || "",
                         priority: s.priority || "M", done: !!s.done };
            });
            _ensureSubIds(t);

            var wantArchived = !!remote.archived;
            if (wantArchived && !loc.archived) {
                t.archivedAt = now;
                tasks.splice(loc.i, 1);
                archived.unshift(t);
            } else if (!wantArchived && loc.archived) {
                t.archivedAt = 0;
                t.position = _endPosition(t.category, t.id);
                archived.splice(loc.i, 1);
                tasks.push(t);
            } else if (!wantArchived && t.category !== prevCat) {
                t.position = _endPosition(t.category, t.id);
            }
            if (database) database.saveTask(t, wantArchived);
            _bump();
            return t.id;
        }

        // New page from Notion → create a local task.
        t = _normalize({
            id: _nextId++,
            title: remote.title,
            description: remote.description,
            category: remote.category | 0,
            priority: remote.priority || "M",
            done: !!remote.done,
            notionPageId: remote.notionPageId,
            notionLastEdited: remote.notionLastEdited || "",
            notionSyncedAt: now,
            updatedAt: now,
            subtasks: remote.subtasks || []
        });
        _ensureSubIds(t);
        if (remote.archived) {
            t.archivedAt = now;
            archived.unshift(t);
        } else {
            t.position = _endPosition(t.category);
            tasks.push(t);
        }
        if (database) database.saveTask(t, !!remote.archived);
        _bump();
        return t.id;
    }
}
