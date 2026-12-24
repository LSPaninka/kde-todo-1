# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A KDE Plasma 6 plasmoid (`org.kde.plasma.categorizedtodo`) targeted at **Kubuntu 26.04 / Plasma 6.6 / Qt 6.10**. Pure QML — no native code, no external libraries beyond what ships with Plasma 6 + Qt 6 (`org.kde.plasma.*`, `org.kde.kirigami`, `org.kde.kcmutils`, `QtQuick`, `QtQuick.Controls`, `QtQuick.Dialogs`, `QtQuick.LocalStorage`). This is the Plasma 6 port (version 2.0.0, same plugin `Id` and same config keys); the Plasma 5 version lives on the `claude/todo-notion-jira-enhancements` branch. README is authored in Spanish; UI strings are bilingual via `i18n`.

## Common commands

Install / develop / uninstall (all wrap `kpackagetool6`):

```bash
./install.sh              # install or upgrade for current user; checks QML deps
./install.sh --dev        # symlink package/ into ~/.local/share/plasma/plasmoids/ — recommended for iteration
./install.sh --no-deps    # skip the apt-based QML dependency check
./install.sh --uninstall
```

Reload Plasma after installing or after editing QML in dev mode:

```bash
systemctl --user restart plasma-plasmashell
```

Tail QML errors / Jira debug logs:

```bash
journalctl --user -f | grep -iE "qml|plasma"
plasmoidviewer -a package   # isolated test (plasma-sdk)
journalctl --user -f _COMM=plasmashell | grep -i jirastore   # Jira fetch/parse traces (jiraDebug=true by default)
```

There is **no test suite, no linter, no build step** — `package/` is the deliverable. The `todo.plasmoid` file at the repo root is a stale prebuilt zip; the source of truth is `package/`.

## Architecture

### Operating modes, one widget

`main.qml` is a thin dispatcher. `Plasmoid.configuration.mode` selects between:

- **`todo`** — local list (`TodoView.qml`) backed by `TaskStore` + SQLite. Up to **7** user-defined categories (`Math.min(7, …)` clamp everywhere) plus an always-on "Global" tab (`GlobalView.qml`). The compact view shows hover tooltips with each category's pending titles; **clicking a specific ToDo swatch opens the popup and jumps to that category's tab** (`TaskStore.requestCategory` → `categoryRequested`, `TodoView` maps category `i` → tab `i+1`). Each `CategoryView`'s text field is **dual-mode**: quick-add by default (Enter / "Agregar" creates a task in that category), toggled to a live filter by the magnifier button left of "New…". **Subtasks are edited inside `TaskEditDialog`** (add/edit/remove rows + `TaskStore.setTaskSubtasks`), not inline — `TaskItem`'s expanded view is read-only (description + checkable subtask rows). Expansion state is persistent per task id (`_expandOverrides`/`_expandDefault` on the view) so toggling a done-checkbox never collapses open cards. **Drag-to-reorder** uses `ListReorder.qml` (declared inside the ListView; **live**: rows bind `transform: Translate { y: controller.offsetFor(index) }` with a Behavior — the grabbed row follows the pointer, the rows it passes slide by one step; target = grabbed row's center vs the others' layout centers; on release it animates into the slot (`settling`) and only then emits `moveRequested(from, to)`, so the store's new order matches the screen. It never touches the model mid-drag, since reassigning the JS-array model rebuilds delegates) + `ReorderDragArea.qml` (the MouseArea; `requireShift: true` is laid over the whole row in `TaskItem`/`JiraIssueItem` so Shift+drag works anywhere — non-Shift presses are rejected and fall through to buttons / the row click) + `ReorderHandle.qml` (the ≡ grip); disabled while a search filter is active. Header buttons sort newest → oldest: `TaskStore.sortCategoryNewestFirst` (left of expand/collapse) and `JiraStore.sortTabNewestFirst` (left of refresh; not on HU). ToDo order = `tasks.position` per category via `TaskStore.moveTask` (Global keeps its automatic sort); Jira order = `JiraStore.applyOrder/moveIssue` per tab (`cat<N>` / `done`) in `settings` as `<cfgPrefix>.order.<tab>` JSON, unseen issues first. `TaskItem` shows the creation age ("Hace 5min / 7h / 25d / 1m 7d", calendar months) from `createdAt`. **Priority letters/colors/count are user-configurable** (`priorityLevels`/`priorityColors` StringLists, ordered low→high; `CategoryHelper.priorityLevelsList/priorityColor/priorityRank/defaultPriority`; editor `configPriorities.qml`). **JSON import/export moved to the `configData.qml` settings page** (it opens the same SQLite DB by instantiating its own `Database`+`TaskStore` against the shared `CategorizedToDo` LocalStorage name). **Optionally syncs two-way with a Notion database** — see below.
- **`jira`** / **`jira2`** — two independent read-only Jira instances (`JiraView.qml`), each backed by its own `JiraStore` with a `cfgPrefix` (`"jira"` / `"jira2"`). **The whole Jira stack is parameterized by that prefix**: `JiraStore`/`JiraView`/`JiraIssueItem`/`JiraIssueDialog` read config keys as `<cfgPrefix>Site`, `<cfgPrefix>CategoryNames`, `<cfgPrefix>StatusNames`, … and SQLite settings as `<cfgPrefix>.site`, `<cfgPrefix>.sprint`, …; the issue cache (`jira_cache`, **schema v5**) is keyed by `(instance, issue_key)`. Config pages `configJira[2]{,Categories,Statuses}.qml`. Up to **10** configurable categories per instance. Clicking an issue opens `JiraIssueDialog.qml` (detail + comments via `JiraStore.fetchIssueDetail` → `/rest/api/3/issue/{key}`, ADF flattened by `_adfToText`); right-click / a modal button change status via `/transitions`. The popup footer has a consumed-hours bar (worklog-ring math: `quemadas / (quemadas + disponible)`) and a celeste sprint-progress bar. When a sprint is active the footer figures come from `JiraStore._fetchSprintHours()`, which replicates the worklog-calendar's **subtask+customfield** strategy: it queries `issuetype in subTaskIssueTypes() AND assignee = currentUser()` (no status filter), locates the active sprint inside `<cfgPrefix>SprintField` (default `customfield_10020`), then over the subtasks in that sprint computes `disponible = Σ _remainingSecFromFields` and `quemadas = Σ my worklogs whose started ∈ [sprint.start, sprint.end]` (author matched via `myAccountId` from `/myself`). Do **not** revert to a `sprint = N` JQL — it fails on team-managed/next-gen projects. `_remainingSecFromFields` honors the `<cfgPrefix>RemainingMode` config (`calculated` = `max(0, original − spent)`, default; `api` = Jira's `remainingEstimateSeconds`). Right-click **"Pasar a TEST QA"** (`JiraStore.moveToQa`) walks the configured `<cfgPrefix>QaRoute` (statuses separated by `>`) one transition at a time — Jira only lists transitions out of the *current* status, so each step re-fetches `/transitions` and takes the one into the next route status; an off-route status re-enters at the furthest route status offered. Progress/result goes through `opMessage`/`opIsError`/`opRunning`, shown in `JiraView`'s header. Row tints come from `JiraStore.highlightFor(issue)` (`"bug"` = issue or parent issuetype matches `^(error|bug)`, via `parentIssuetype` normalized from `parent.fields.issuetype`; `"word"` = summary contains one of `<cfgPrefix>HighlightWords`), used by `JiraIssueItem` and the HU rows. `created` is fetched and normalized for the right-hand "22/12 10:30 / hace 2d y 6h" column (`JiraView.now` ticks every minute).
- **`gh`** — read-only (`GhView.qml`) of items from a GitHub Projects (V2) project, fetched via GraphQL v4 and backed by `GhStore` + SQLite cache (`gh_cache` table).
- **`trello`** — one Trello board (`TrelloView.qml` + `TrelloStore.qml`, REST v1, key+token in an `Authorization: OAuth …` header). **Tabs are the board's open lists, not configurable categories**: `TrelloStore.visibleLists()` = lists minus `trelloHiddenLists`; per-list color / counter text color live in `trelloListColors` / `trelloListTextColors` as `"listId=value"` StringList entries (keyed by list id so renames/reorders survive; editor `configTrelloLists.qml`, which fetches the lists itself via XHR with the *applied* credentials). `trelloOnlyMine` (default true) filters by `idMembers ∋ myId`. Read **and write**: create (quick-add field / modal, auto-assigned to me), `updateCard` diffs only changed fields (move = `idList`), checklist items + comments apply immediately from `TrelloCardDialog.qml`. Snapshot cache is a JSON blob in `settings` (`trello.cache`) — no schema migration. `TrelloView` only reassigns its `_lists` array when the list structure changes (`_listsKey`), otherwise every store bump would rebuild the tab Repeater and reset the selected tab. See `docs/TRELLO.md`.
- **`notion`** (DISABLED for now) — the `ntn` CLI list/edit mode (`NotionView.qml` + `NotionStore.qml`). Files remain but the mode is not selectable (removed from the wheel cycle, `ModeMenuButton`, and `configGeneral`); `main.qml` migrates anyone left in it back to `todo`. Notion is now a **ToDo-mode sync** instead (`NotionSyncStore.qml`, HTTP API). See `docs/NOTION.md`.

Both `FullRepresentation.qml` (popup) and `CompactRepresentation.qml` (panel) branch on `mode`. The compact view shows per-category swatches with counts in every mode; clicking a **specific swatch** opens the popup (and, in Jira, jumps to that category via `JiraStore.requestCategory`); hovering a Jira swatch lists that category's issue codes+names. **Mouse wheel over the compact view cycles `todo → jira → jira2 → gh → trello → todo`** (`_modeOrder` in `CompactRepresentation.qml`; per-swatch `SwatchBadge` MouseAreas pass wheel through with `wheel.accepted = false`). `FullRepresentation`'s StackLayout hosts two `JiraView`s (jira at index 1, jira2 at index 4) and `TrelloView` at index 5.

### Notion two-way sync (ToDo mode)

`NotionSyncStore.qml` talks to `api.notion.com/v1` with an internal integration token (`notionApiToken`; database id `notionDatabaseId`, both mirrored to SQLite via `persistCredentials`). `createDatabase()` bootstraps the DB under `notionParentPageId`. `sync()` is **two-way, newest-wins, no deletions**: each task ↔ one page, keyed by `notionPageId`/`LocalId`. Clock-safe change detection uses per-task `updatedAt` (local clock, bumped by `TaskStore._touch` on every user edit), `notionSyncedAt` (local clock of last reconcile) and `notionLastEdited` (the page's `last_edited_time` string) — see `TaskStore.notionLocalChanged`, `applyRemoteUpsert`, `markPushed`. Sync runs on startup and on popup-open (`main.qml._maybeNotionSync`, gated by `notionSyncOnOpen`) and via the "Notion" button in `TodoView`'s footer. The counter "inside" style has a `panelCounterScale` (50–100%) applied by `SwatchBadge`.

### Stores own the state, views are dumb

`main.qml` instantiates one `Database`, one `TaskStore`, one `JiraStore`, one `GhStore` and one `NotionStore`, and injects them down through `store:` / `jira:` / `gh:` / `notion:` properties. Every QML view receives them as properties — they never reach for `plasmoid` or the DB themselves. Mutations go through store methods (`addTask`, `archiveTask`, `toggleSubtaskDone`, `fetch`, `updatePage`, …); each store bumps a `version` int and emits `changed()` so QML bindings refresh. Plain JS arrays of plain objects are the in-memory model — there is no `ListModel`.

### Persistence: SQLite via QtQuick.LocalStorage

`Database.qml` wraps `QtQuick.LocalStorage` (synchronous, ACID, ships with Qt 6). The DB file lives at `~/.local/share/KDE/plasmashell/QML/OfflineStorage/Databases/<md5>.sqlite` (logical name `CategorizedToDo`). Tables: `tasks`, `subtasks`, `settings` (k/v fallback for credentials), `jira_cache`, `gh_cache`, `schema_version`. Schema migrations are gated on `schema_version.v` inside `_migrate()` — bump `v` and add a new `if (v < N)` block when changing schema. **Current schema is v5**: v3 adds the Notion-sync columns to `tasks`; v4 adds `tasks.jira_key` (ToDo↔Jira link); v5 recreates `jira_cache` with a composite PK `(instance, issue_key)` so the two Jira instances don't clobber each other's cache (`saveJiraIssues`/`loadJiraIssues` take an `instance` arg = the store's `cfgPrefix`); **v6** adds `tasks.position` (manual order within a category) and one-shot recovers the timestamps that older versions truncated to 32 bits (see `docs/PERSISTENCE.md`). **Never write `x | 0` on a millisecond timestamp** — it truncates to 32 bits; use `Database._ms()` / `Number(x)`.

Every store mutation commits inside `Database.transaction(...)` immediately — there is no debounce, no `flushNow()` queue (the function exists only as an API-compat no-op). `TaskStore.load()` is called once from `Component.onCompleted` and rebuilds the in-memory arrays from SQLite. Do **not** add a separate JSON-file path: previous JSON-file and `Plasmoid.configuration.tasksJson` backends were removed because `KConfigPropertyMap` debouncing and the `executable` data engine proved unreliable on the target setup (see `docs/PERSISTENCE.md`).

### Plasmoid.configuration vs SQLite

Schema is in `package/contents/config/main.xml` (KConfig XML). Use it for **widget configuration** (mode, category names/colors, popup size, panel layout, Jira JQL/refresh interval). Tasks and the Jira issue cache live in SQLite, **not** in `Plasmoid.configuration`.

**Jira credentials are mirrored to both layers.** `main.qml` wires `Connections { target: Plasmoid.configuration }` so any change to `jiraSite/Email/Token/Jql` calls `_jira.persistCredentials()` to write through to SQLite. On startup `JiraStore.restoreCredentialsFromCache()` re-populates `Plasmoid.configuration` if Plasma has lost it. Keep this two-way mirror intact when touching credential fields.

**GitHub credentials follow the same mirror.** `ghToken` / `ghOwner` round-trip through `GhStore.persistCredentials()` / `GhStore.restoreCredentialsFromCache()` (settings keys `gh.token`, `gh.owner`). **So do Trello's** (`trelloApiKey` / `trelloToken` / `trelloBoard` ↔ `trello.key` / `trello.token` / `trello.board`).

### Configurable Jira / GitHub categories

The Jira mode does not hardcode "To Do / In Progress / Done". Instead, parallel `StringList` entries in `main.xml` (`jiraCategoryNames`, `jiraCategoryColors`, `jiraCategoryTextColors`, `jiraCategoryFilterFields`, `jiraCategoryFilterValues`) drive up to **10** user-defined tabs/swatches (`Math.min(10, …)` clamp in `JiraView`, `CompactRepresentation._jiraCount`, `JiraStore._logCategoryCounts`; `configJiraCategories.qml` renders `_slots = 10`). `jiraCategoryFilterFields[i]` is one of `statusCategory`, `issuetype`, `status`, `priority`, or empty (matches all). `jiraCategoryFilterValues[i]` uses `;` as the OR separator within an entry (because the outer list itself is comma-separated).

The GitHub Projects mode mirrors this exactly with `ghCategory*` entries. Filter fields are `status` (the value of the project's `ghStatusField` single-select), `type` (`Issue`/`PullRequest`/`DraftIssue`), `state` (`OPEN`/`CLOSED`/`MERGED`/`DRAFT`), or `repo` (`owner/name`).

### ToDo ↔ Jira link (opt-in)

When `todoJiraLink` is on, each `TaskItem` shows a button left of the priority badge: a dash `–` when unlinked, or the linked issue key (`CP-123`). Clicking it opens `JiraSubtaskPicker.qml` (unlinked → pick; searches `JiraStore.issues` client-side by key+summary) or, when linked, the shared `JiraIssueDialog` via `openForLinked(key, taskId)` — which shows an extra "Cambiar subtarea" button that emits `relinkRequested`. The link is stored on the task as `jiraKey` (DB **schema v4** adds `tasks.jira_key`; `TaskStore.setJiraKey`). `TaskItem.expandSignal`/`expandTarget` (driven by the view's expand/collapse-all header buttons) let `CategoryView`/`GlobalView` expand or collapse every task's description at once. `TodoView` receives the `jira` store and hosts both the picker and the linked-detail dialog.

The matching `categoryNames`/`categoryColors`/`categoryCount` entries drive the ToDo mode tabs (1–4). When `categoryCount` shrinks, `TaskStore.reassignOutOfRangeCategories()` clamps existing tasks into the last surviving category — handle the same way for any new "shrink" path.

### QML module dependencies

`QtQuick.LocalStorage`, `QtQuick.Controls`, `QtQuick.Dialogs` and `QtQuick.Layouts` are imported but on Debian/Ubuntu often not installed by default. `install.sh` probes Qt 6's QML import paths for the `qmldir` files and offers `apt install qml6-module-qtquick-localstorage qml6-module-qtquick-controls qml6-module-qtquick-dialogs qml6-module-qtquick-layouts`. If you add a new QML import that isn't part of base Plasma 5, add it to `REQUIRED_QML_MODULES` in `install.sh`.

## Conventions worth knowing

- The repo is targeted at Plasma 6 (`metadata.json` with `X-Plasma-API-Minimum-Version: 6.0`, `kpackagetool6`). Don't reintroduce Plasma 5 APIs (`plasmoid` context object, `PlasmaCore.Units/Theme/IconItem/DataSource`, versioned imports, `metadata.desktop`).
- Plasma 6 specifics: `main.qml`'s root is a `PlasmoidItem`; it passes itself down as `plasmoidItem` (to `CompactRepresentation`, `FullRepresentation`, `TodoView`, `JiraView`) because `expanded` belongs to the `PlasmoidItem`, not to the `Plasmoid` attached object. Stores receive the `Plasmoid` attached object as `plasmoidApi`/`plasmoid`. Signal handlers that use arguments declare them explicitly (`onClicked: (mouse) => …`). The Jira Basic-auth header is built by `_basicAuth()` (Qt 6 deprecates `Qt.btoa(string)`). The `(version, expr)` comma idiom used to make bindings depend on a store's `version` is intentional (qmllint reports it as `comma`).
- `tools/qml-harness/` renders the real `main.qml` offscreen against fake KDE modules (`python3 tools/qml-harness/run.py package <out_dir>`, needs `PySide6-Essentials` and `libegl1`); goal is zero non-store `WARNING:` lines. Config pages that use `Kirigami.FormData` can only be checked with `qmllint`.
- After every store mutation, call `_bump()` so QML bindings re-evaluate — the arrays are reassigned by reference, but `version` is the binding trigger.
- IDs are monotonically increasing integers issued from `TaskStore._nextId`, seeded from `MAX(id)` across both tasks and subtasks at load time.
- `metadata.json` carries the version (`KPlugin.Version`) — bump it when releasing user-visible changes.
- Documentation source-of-truth: `README.md`, `docs/PERSISTENCE.md`, `docs/JIRA.md`, `docs/GH_PROJECTS.md`, `docs/TRELLO.md`. README is in Spanish.
- Stores that only `import QtQuick` (e.g. `TrelloStore`) can be exercised headlessly in a Qt 6 engine (`pyside6-qml` with `QT_QPA_PLATFORM=offscreen`) against mock `plasmoidApi`/`database` objects; `TrelloStore.apiBase` is overridable for pointing it at a local mock server. Keep mock `.py` files out of the QML test's directory — `pyside6-qml` imports them.
