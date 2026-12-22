/*
 * Database.qml
 *
 * SQLite-backed persistence using QtQuick.LocalStorage 2.15. This module
 * ships with Qt 5 and is built on top of SQLite, so all writes are
 * properly synced (full ACID), atomic and durable across reboots.
 *
 * The DB file lives at:
 *   ~/.local/share/KDE/plasmashell/QML/OfflineStorage/Databases/<hash>.sqlite
 * The hash is the MD5 of the database name; an .ini next to the file
 * records the original name. See docs/PERSISTENCE.md for how to find
 * it and how to back it up.
 */

import QtQuick
// 2.0 is the stable URI; LocalStorage doesn't bump its version with Qt
// releases, so this import is the most portable across distros.
import QtQuick.LocalStorage as LS
import org.kde.plasma.plasmoid

QtObject {
    id: db

    property var _conn: null
    property bool ready: false

    // ------------------------------------------------------------------
    // Lifecycle
    // ------------------------------------------------------------------

    function init() {
        if (ready) return;
        try {
            // Empty version string opens any existing DB without a strict
            // version check — we manage migrations ourselves via the
            // schema_version table below.
            _conn = LS.LocalStorage.openDatabaseSync(
                "CategorizedToDo",
                "",
                "Categorized ToDo plasmoid data",
                5000000          // estimated max size (5 MB)
            );
            _migrate();
            ready = true;
        } catch (e) {
            console.warn("Database.init failed:", e);
            ready = false;
        }
    }

    // A millisecond timestamp as a plain number. NEVER `x | 0`: that
    // truncates to 32 bits and an epoch in ms doesn't fit (it's > 2^31).
    function _ms(v) {
        var n = Math.floor(Number(v));
        return isFinite(n) && n > 0 ? n : 0;
    }

    // Undo the old 32-bit truncation (see schema v6): the latest value ≤
    // `upper` that matches `stored` in its low 32 bits, but not before
    // `lower`. 0 stays 0 (unknown); a value that's already a plausible epoch
    // (≥ 2000-01-01) is kept as is.
    function _recoverMs(stored, upper, lower, now) {
        var x = Number(stored) || 0;
        if (x === 0) return 0;
        if (x >= 946684800000) return Math.floor(x);
        var M = 4294967296;
        var u = ((x % M) + M) % M;
        var c = upper - ((((upper - u) % M) + M) % M);
        while (lower > 0 && c < lower && c + M <= now) c += M;
        return c > 0 ? c : 0;
    }

    function _migrate() {
        _conn.transaction(function(tx) {
            tx.executeSql(
                "CREATE TABLE IF NOT EXISTS schema_version (v INTEGER NOT NULL)");

            var rs = tx.executeSql("SELECT v FROM schema_version");
            var v = rs.rows.length > 0 ? rs.rows.item(0).v : 0;

            if (v < 1) {
                tx.executeSql(
                    "CREATE TABLE IF NOT EXISTS tasks (" +
                    "  id INTEGER PRIMARY KEY," +
                    "  title TEXT NOT NULL," +
                    "  description TEXT NOT NULL DEFAULT ''," +
                    "  category INTEGER NOT NULL DEFAULT 0," +
                    "  priority TEXT NOT NULL DEFAULT 'M'," +
                    "  done INTEGER NOT NULL DEFAULT 0," +
                    "  archived INTEGER NOT NULL DEFAULT 0," +
                    "  created_at INTEGER NOT NULL DEFAULT 0," +
                    "  archived_at INTEGER NOT NULL DEFAULT 0" +
                    ")");
                tx.executeSql(
                    "CREATE TABLE IF NOT EXISTS subtasks (" +
                    "  id INTEGER PRIMARY KEY," +
                    "  task_id INTEGER NOT NULL," +
                    "  title TEXT NOT NULL," +
                    "  priority TEXT NOT NULL DEFAULT 'M'," +
                    "  done INTEGER NOT NULL DEFAULT 0," +
                    "  position INTEGER NOT NULL DEFAULT 0" +
                    ")");
                tx.executeSql(
                    "CREATE INDEX IF NOT EXISTS idx_subtasks_task ON subtasks(task_id)");
                tx.executeSql(
                    "CREATE INDEX IF NOT EXISTS idx_tasks_archived ON tasks(archived)");
                tx.executeSql(
                    "CREATE INDEX IF NOT EXISTS idx_tasks_category ON tasks(category)");
                tx.executeSql(
                    "CREATE TABLE IF NOT EXISTS settings (" +
                    "  key TEXT PRIMARY KEY," +
                    "  value TEXT NOT NULL" +
                    ")");
                tx.executeSql(
                    "CREATE TABLE IF NOT EXISTS jira_cache (" +
                    "  issue_key TEXT PRIMARY KEY," +
                    "  data TEXT NOT NULL," +
                    "  fetched_at INTEGER NOT NULL" +
                    ")");

                if (rs.rows.length > 0) {
                    tx.executeSql("UPDATE schema_version SET v=1");
                } else {
                    tx.executeSql("INSERT INTO schema_version (v) VALUES (1)");
                }
                v = 1;
            }
            if (v < 2) {
                tx.executeSql(
                    "CREATE TABLE IF NOT EXISTS gh_cache (" +
                    "  item_id TEXT PRIMARY KEY," +
                    "  data TEXT NOT NULL," +
                    "  fetched_at INTEGER NOT NULL" +
                    ")");
                tx.executeSql("UPDATE schema_version SET v=2");
                v = 2;
            }
            if (v < 3) {
                // Notion two-way sync bookkeeping (clock-safe newest-wins):
                //   notion_page_id    : the Notion page this task maps to
                //   updated_at        : local clock, bumped on every user edit
                //   notion_last_edited: the page.last_edited_time string we last
                //                       saw (exact remote-change detection, no
                //                       clock math)
                //   notion_synced_at  : local clock at the last reconcile (so
                //                       "updated_at > notion_synced_at" means the
                //                       user edited since we last synced)
                // Older DBs get the columns via ALTER TABLE.
                tx.executeSql(
                    "ALTER TABLE tasks ADD COLUMN notion_page_id TEXT NOT NULL DEFAULT ''");
                tx.executeSql(
                    "ALTER TABLE tasks ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0");
                tx.executeSql(
                    "ALTER TABLE tasks ADD COLUMN notion_last_edited TEXT NOT NULL DEFAULT ''");
                tx.executeSql(
                    "ALTER TABLE tasks ADD COLUMN notion_synced_at INTEGER NOT NULL DEFAULT 0");
                tx.executeSql("UPDATE schema_version SET v=3");
                v = 3;
            }
            if (v < 4) {
                // Optional link from a local task to a Jira issue/subtask
                // (the "todoJiraLink" feature). Empty = not linked.
                tx.executeSql(
                    "ALTER TABLE tasks ADD COLUMN jira_key TEXT NOT NULL DEFAULT ''");
                tx.executeSql("UPDATE schema_version SET v=4");
                v = 4;
            }
            if (v < 5) {
                // Support multiple Jira instances: the issue cache is now keyed
                // by (instance, issue_key). It's only a cache, so drop & recreate.
                tx.executeSql("DROP TABLE IF EXISTS jira_cache");
                tx.executeSql(
                    "CREATE TABLE jira_cache (" +
                    "  instance TEXT NOT NULL DEFAULT 'jira'," +
                    "  issue_key TEXT NOT NULL," +
                    "  data TEXT NOT NULL," +
                    "  fetched_at INTEGER NOT NULL," +
                    "  PRIMARY KEY (instance, issue_key)" +
                    ")");
                tx.executeSql("UPDATE schema_version SET v=5");
                v = 5;
            }
            if (v < 6) {
                // 1) Timestamps were written through `x | 0`, which truncates a
                //    millisecond epoch (> 2^31) to 32 bits: only the low 32 bits
                //    survived. The true value is stored (mod 2^32) + k·2^32. IDs
                //    grow with creation, so walking tasks from the newest id to
                //    the oldest and taking, for each, the latest candidate that
                //    is not after the previous (newer) task rebuilds a
                //    consistent timeline. Exact unless two consecutive tasks are
                //    more than 2^32 ms (~49.7 days) apart.
                // 2) Manual ordering: tasks.position, seeded per category in
                //    the current (id) order.
                tx.executeSql("ALTER TABLE tasks ADD COLUMN position INTEGER NOT NULL DEFAULT 0");
                var now = Date.now();
                var rows = tx.executeSql(
                    "SELECT id, created_at, archived_at, updated_at, notion_synced_at " +
                    "FROM tasks ORDER BY id DESC");
                var anchor = now;
                for (var r = 0; r < rows.rows.length; r++) {
                    var row = rows.rows.item(r);
                    var created = _recoverMs(row.created_at, anchor, 0, now);
                    if (created > 0) anchor = Math.min(anchor, created);
                    tx.executeSql(
                        "UPDATE tasks SET created_at=?, archived_at=?, updated_at=?, notion_synced_at=? WHERE id=?",
                        [created,
                         _recoverMs(row.archived_at, now, created, now),
                         _recoverMs(row.updated_at, now, created, now),
                         _recoverMs(row.notion_synced_at, now, created, now),
                         row.id]);
                }
                var act = tx.executeSql(
                    "SELECT id, category FROM tasks WHERE archived=0 ORDER BY category, id");
                var lastCat = null, pos = 0;
                for (var a = 0; a < act.rows.length; a++) {
                    var ar = act.rows.item(a);
                    if (ar.category !== lastCat) { lastCat = ar.category; pos = 0; }
                    tx.executeSql("UPDATE tasks SET position=? WHERE id=?", [pos++, ar.id]);
                }
                tx.executeSql("UPDATE schema_version SET v=6");
                v = 6;
            }
            // Future migrations: bump v and add ALTER TABLE / new tables.
        });
    }

    // ------------------------------------------------------------------
    // Settings (key/value table). Used as a fallback persistence layer
    // for things that should survive a Plasmoid.configuration loss
    // (Jira credentials, etc.).
    // ------------------------------------------------------------------

    function getSetting(key, fallback) {
        if (!ready) return fallback;
        var out = fallback;
        _conn.readTransaction(function(tx) {
            var rs = tx.executeSql("SELECT value FROM settings WHERE key=?", [key]);
            if (rs.rows.length > 0) out = rs.rows.item(0).value;
        });
        return out;
    }

    function setSetting(key, value) {
        if (!ready) return;
        _conn.transaction(function(tx) {
            tx.executeSql(
                "INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)",
                [key, String(value === undefined || value === null ? "" : value)]);
        });
    }

    // ------------------------------------------------------------------
    // Tasks
    // ------------------------------------------------------------------

    function loadAllTasks() {
        var result = { active: [], archived: [], maxId: 0 };
        if (!ready) return result;
        _conn.readTransaction(function(tx) {
            var rs = tx.executeSql("SELECT * FROM tasks ORDER BY id");
            for (var i = 0; i < rs.rows.length; i++) {
                var row = rs.rows.item(i);
                var task = _rowToTask(row);
                if (row.id > result.maxId) result.maxId = row.id;

                var sr = tx.executeSql(
                    "SELECT * FROM subtasks WHERE task_id=? ORDER BY position, id",
                    [task.id]);
                for (var j = 0; j < sr.rows.length; j++) {
                    var srow = sr.rows.item(j);
                    task.subtasks.push({
                        id: srow.id,
                        title: srow.title,
                        priority: srow.priority,
                        done: srow.done !== 0
                    });
                    if (srow.id > result.maxId) result.maxId = srow.id;
                }

                if (row.archived !== 0) result.archived.push(task);
                else result.active.push(task);
            }
        });
        // archived oldest-first by id; the UI prefers newest first.
        result.archived.reverse();
        return result;
    }

    function _rowToTask(row) {
        return {
            id: row.id,
            title: row.title,
            description: row.description || "",
            category: row.category | 0,
            priority: row.priority || "M",
            done: row.done !== 0,
            archivedAt: _ms(row.archived_at),
            createdAt: _ms(row.created_at),
            notionPageId: row.notion_page_id || "",
            updatedAt: _ms(row.updated_at),
            notionLastEdited: row.notion_last_edited || "",
            notionSyncedAt: _ms(row.notion_synced_at),
            jiraKey: row.jira_key || "",
            position: row.position | 0,
            subtasks: []
        };
    }

    // Save the whole task atomically (its row + subtasks). isArchived
    // controls the `archived` flag on the tasks row.
    function saveTask(t, isArchived) {
        if (!ready) return;
        _conn.transaction(function(tx) {
            tx.executeSql(
                "INSERT OR REPLACE INTO tasks " +
                "(id, title, description, category, priority, done, archived, created_at, archived_at, notion_page_id, updated_at, notion_last_edited, notion_synced_at, jira_key, position) " +
                "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                [
                    t.id,
                    t.title || "",
                    t.description || "",
                    t.category | 0,
                    t.priority || "M",
                    t.done ? 1 : 0,
                    isArchived ? 1 : 0,
                    _ms(t.createdAt),
                    _ms(t.archivedAt),
                    t.notionPageId || "",
                    _ms(t.updatedAt),
                    t.notionLastEdited || "",
                    _ms(t.notionSyncedAt),
                    t.jiraKey || "",
                    t.position | 0
                ]);
            tx.executeSql("DELETE FROM subtasks WHERE task_id=?", [t.id]);
            var subs = t.subtasks || [];
            for (var i = 0; i < subs.length; i++) {
                var s = subs[i];
                tx.executeSql(
                    "INSERT INTO subtasks (id, task_id, title, priority, done, position) " +
                    "VALUES (?, ?, ?, ?, ?, ?)",
                    [s.id, t.id, s.title || "", s.priority || "M", s.done ? 1 : 0, i]);
            }
        });
    }

    // Persist the manual order: [{ id, position }] in one transaction.
    function setTaskPositions(list) {
        if (!ready) return;
        _conn.transaction(function(tx) {
            for (var i = 0; i < list.length; i++)
                tx.executeSql("UPDATE tasks SET position=? WHERE id=?", [list[i].position | 0, list[i].id]);
        });
    }

    function deleteTask(id) {
        if (!ready) return;
        _conn.transaction(function(tx) {
            tx.executeSql("DELETE FROM subtasks WHERE task_id=?", [id]);
            tx.executeSql("DELETE FROM tasks WHERE id=?", [id]);
        });
    }

    function clearArchive() {
        if (!ready) return;
        _conn.transaction(function(tx) {
            tx.executeSql(
                "DELETE FROM subtasks WHERE task_id IN " +
                "(SELECT id FROM tasks WHERE archived=1)");
            tx.executeSql("DELETE FROM tasks WHERE archived=1");
        });
    }

    // Bulk update categories (used when categoryCount shrinks).
    function reassignCategories(fromIndexInclusive, newIndex) {
        if (!ready) return;
        _conn.transaction(function(tx) {
            tx.executeSql(
                "UPDATE tasks SET category=? WHERE category >= ?",
                [newIndex | 0, fromIndexInclusive | 0]);
        });
    }

    // ------------------------------------------------------------------
    // Jira cache
    // ------------------------------------------------------------------

    function saveJiraIssues(issues, fetchedAt, instance) {
        if (!ready) return;
        var inst = instance || "jira";
        _conn.transaction(function(tx) {
            tx.executeSql("DELETE FROM jira_cache WHERE instance=?", [inst]);
            for (var i = 0; i < issues.length; i++) {
                var iss = issues[i];
                tx.executeSql(
                    "INSERT INTO jira_cache (instance, issue_key, data, fetched_at) VALUES (?, ?, ?, ?)",
                    [inst, iss.key || ("?" + i), JSON.stringify(iss), _ms(fetchedAt)]);
            }
        });
    }

    function loadJiraIssues(instance) {
        var out = { issues: [], fetchedAt: 0 };
        if (!ready) return out;
        var inst = instance || "jira";
        _conn.readTransaction(function(tx) {
            var rs = tx.executeSql("SELECT data, fetched_at FROM jira_cache WHERE instance=?", [inst]);
            for (var i = 0; i < rs.rows.length; i++) {
                var row = rs.rows.item(i);
                try {
                    out.issues.push(JSON.parse(row.data));
                    if (row.fetched_at > out.fetchedAt) out.fetchedAt = row.fetched_at;
                } catch (e) { /* skip malformed entry */ }
            }
        });
        return out;
    }

    // ------------------------------------------------------------------
    // GitHub Projects cache
    // ------------------------------------------------------------------

    function saveGhItems(items, fetchedAt) {
        if (!ready) return;
        _conn.transaction(function(tx) {
            tx.executeSql("DELETE FROM gh_cache");
            for (var i = 0; i < items.length; i++) {
                var it = items[i];
                tx.executeSql(
                    "INSERT INTO gh_cache (item_id, data, fetched_at) VALUES (?, ?, ?)",
                    [it.id || ("?" + i), JSON.stringify(it), _ms(fetchedAt)]);
            }
        });
    }

    function loadGhItems() {
        var out = { items: [], fetchedAt: 0 };
        if (!ready) return out;
        _conn.readTransaction(function(tx) {
            var rs = tx.executeSql("SELECT data, fetched_at FROM gh_cache");
            for (var i = 0; i < rs.rows.length; i++) {
                var row = rs.rows.item(i);
                try {
                    out.items.push(JSON.parse(row.data));
                    if (row.fetched_at > out.fetchedAt) out.fetchedAt = row.fetched_at;
                } catch (e) { /* skip malformed entry */ }
            }
        });
        return out;
    }
}
