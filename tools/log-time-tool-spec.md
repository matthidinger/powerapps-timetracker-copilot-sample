# `log_time_entries` tool spec

Contract for the log time "Copilot acts, in place" confirm flow. This tool **replaces the
declarative agent's auto-generated `create_record` form** as the confirm gate. Instead of a create
form that crams `Duration (hours): 4,4,4` into one field, the tool parses the natural-language
request and returns a **small confirm chip** (Day | Project | Hours + total) with a **Save to
timesheet** button. Save **stages** the entries as **pending cells in the WeeklyTimesheet matrix
already on screen** (in the control's memory, nothing written yet); the matrix is the visual payoff,
so the card stays small. **Submit** is the only thing that writes to Dataverse. Pairs with
`widget/beat2-confirm-card.html`, `tools/log-time-confirm-card.adaptivecard.json`, and the PCF
handler in `pcf/WeeklyTimesheet/index.ts`.

## Flow

```
User (in the in-app inline M365 Copilot panel, full screen in the model app, matrix on screen):
  "Log my Contoso migration work this week: 4 hours Monday, Tuesday, and Wednesday."
  -> agent routes the intent to  log_time_entries  (propose mode)  -- NOT the built-in create tool
  -> tool parses the NL into one entry per (project, day) and returns the CONFIRM CARD
       + structuredContent { intent:"log_time", weekOf, totalHours, entries[] }
  -> the card renders a small chip: Day | Project | Hours + total, primary "Save to timesheet"
  -> user clicks "Save to timesheet"
  -> the card posts the Power Apps host action  esv.logTime.save  (data.type:"PowerApps")
  -> the WeeklyTimesheet PCF already on screen catches it via Xrm.Copilot.addActionHandler
       (and a window.top message bridge), STAGES the entries in memory, and re-renders so they
       paint as pending cells IN PLACE -- nothing is written yet
  -> user reviews the staged cells and clicks "Submit" -> the PCF commits them as esv_timeentry
       rows (mainstream Dataverse create -- real validation, rules, security)
```

Save **stages** only; **Submit** performs a **mainstream Dataverse create** (same production bar as the old
create tool). Because nothing persists until Submit, a reload is a clean reset (it does not
re-accumulate hours, the old "every reload adds 4h" failure). Two things change from the generic
flow: the **confirm surface** (a custom card, not the create form) and the **commit point** (an
explicit Submit, not an implicit write on Save).

## Mechanism (verdict: C — Power Apps host action bridge)

The in-app inline panel is the **full M365 Copilot host docked in the model-driven app** (opened by
`Xrm.Copilot.openM365CopilotPanel()` / `sendPromptToM365Copilot`). In that surface, a tool's Custom
UI (HTML widget) or a native Adaptive Card can post a **Power Apps host action** that the app catches
directly — **bypassing the LLM** (no bot, no second hop). This is the documented MDA Copilot pattern.

- Card action payload uses `data.type:"PowerApps"` (Adaptive Card `Action.Submit`) or
  `window.top.postMessage({ eventName:"powerapps.copilot.chat.action", action, actionData })`
  (HTML widget; posts to `window.top` so the MDA top-window listener receives it).
- The app receives it via `Xrm.Copilot.addActionHandler(actionId, handler)` plus a `window.top`
  message listener (belt-and-suspenders, since the Copilot pane is a nested iframe). The handler
  lives in the **WeeklyTimesheet PCF already on screen**, so it **stages the entries in memory** and
  calls `loadAndRender()` for an **instant** pending-cell paint — no write, no polling, no
  refresh-window fragility. The Dataverse create happens later, on **Submit**
  (`context.webAPI.createRecord` per staged cell).
- Docs: `learn.microsoft.com/power-apps/maker/model-driven-apps/customize-microsoft-365-copilot-chat`
  and the `Xrm.Copilot.addActionHandler` client API reference.

Why not the alternatives:
- **A — raw Adaptive Card return.** **Confirmed NOT authorable on this surface:** the App MCP
  **Create custom tool** wizard's UI field is **HTML-only** — there is no Adaptive Card / response-template
  field. Adaptive Cards are maker-authorable only in the separate **Copilot Studio app-assistant-agent
  topic** path, not the App MCP custom tool. The AC JSON (`log-time-confirm-card.adaptivecard.json`) is
  kept as the **layout reference** and applies only if the topic path is used.
- **B — `callServerTool` widget round-trip.** Proven in BizChat (reconcile), and `callServerTool` IS
  supported from MCP App widgets, but a write-then-refresh would depend on the PCF poll window
  (`scheduleRefresh` = `[4000,8000,12000]` ms) — timing-fragile versus a human confirm click. The
  widget keeps `callServerTool` as a **fallback** for non-MDA surfaces (e.g. BizChat) only.

C is the shipping mechanism: standard, reversible, instant render, no bot. **The Custom UI path it
depends on is confirmed:** the App MCP custom-tool wizard exposes a **"custom HTML" box (Step 4)** that
takes a self-contained MCP Apps HTML file (`@modelcontextprotocol/ext-apps` `App` →
`app.ontoolresult` → `result.structuredContent`), and the `postMessage`→`addActionHandler` host bridge
is documented for it. Source: `learn.microsoft.com/power-apps/maker/model-driven-apps/enable-your-app-copilot`
, `.../generate-mcp-app-widgets`, `.../customize-microsoft-365-copilot-chat`.

## Tool

- **name:** `log_time_entries`
- **full id (publisher prefix `esv` + app):** `esv_esvtimetracker_log_time_entries`
- **server:** `esv_ESVTimeTracker_MCPServer` (same custom-tool slot as `show_weekly_timesheet` /
  `reconcile_from_calendar`)
- **Custom UI (confirmed path):** paste `widget/beat2-confirm-card.html` into the **"custom HTML" box**
  in **Step 4** of the App MCP **Create custom tool** wizard (after Test). HTML-only — not an Adaptive
  Card. The widget's `TOOL_NAME` constant must equal the full id above — confirm the id the designer
  generates and update if it differs.

### Input (propose mode)

The agent calls the tool with **either** the raw NL text **or** pre-parsed entries. The tool should
accept both so the planner can pass whichever it has; if both are present, structured wins.

```ts
{
  text?: string;          // the raw NL request, e.g. "Log my Contoso migration work this week:
                          //   4 hours Monday, Tuesday, and Wednesday." Tool parses it.
  weekOf?: string;        // "YYYY-MM-DD" (Monday) — optional anchor; default = current week's Monday
  entries?: Array<{       // pre-parsed entries (preferred when the planner already has them)
    date?: string;        // "YYYY-MM-DD"
    day?: string;         // "Mon".."Sun" — resolved against weekOf if date absent
    projectName: string;  // free text, e.g. "Contoso migration"
    projectCode?: string; // stable esv_code if the planner knows it (skips name resolution)
    hours: number;
  }>;
  commit?: boolean;       // false/absent = propose (return the card). true = fallback commit path
                          //   (non-MDA surfaces only; the MDA surface commits via the host bridge).
}
```

**NL parse rules (propose mode).** One entry per (project, day). "this week" anchors to `weekOf`
(or the current Monday). "Monday, Tuesday, and Wednesday … 4 hours" distributes the stated hours to
each named day. Map the spoken project phrase to a leaf project by `esv_code` (see resolution
below); keep the user's spoken phrase as `projectName` for display.

### Output (propose mode) — the confirm card

`structuredContent` (drives the widget AND grounds the model):

```ts
{
  intent: "log_time";
  weekOf: string;            // "YYYY-MM-DD" (Monday)
  totalHours: number;        // sum of entries[].hours
  entries: Array<{
    day: string;             // "Mon".."Sun" (display)
    date: string;            // "YYYY-MM-DD"
    projectName: string;     // spoken phrase, e.g. "Contoso migration"
    projectCode: string;     // resolved stable code, e.g. "CTSO-ERP-DATA"
    projectCategory: number; // option-set value (§4): Standard 100000000 / Invest …001 /
                             //   Internal …002 / Absence …003 — drives the category accent
    projectCategoryName: string;
    hours: number;
  }>;
}
```

`content` (text→model, so the agent narrates correctly): a one-line summary, e.g.
`"Ready to log 12h to Contoso migration (Mon/Tue/Wed, 4h each). Review and Save to timesheet."`

`_meta.ui.resourceUri` binds the widget (`beat2-confirm-card.html`). The widget reads
`structuredContent` via `app.ontoolresult`.

No rows are created in propose mode — these are proposals until the user clicks Save.

### SAVE action contract (the host bridge)

When the user clicks **Save to timesheet**, the card posts (it does **not** call back into the LLM):

```jsonc
// HTML widget: window.top.postMessage(payload, "*")
{ "eventName": "powerapps.copilot.chat.action",
  "action": "esv.logTime.save",
  "actionData": { "entries": [ { "date": "2026-06-15", "hours": 4,
                                 "projectName": "Contoso migration",
                                 "projectCode": "CTSO-ERP-DATA" }, ... ] } }

// Adaptive Card: Action.Submit data
{ "type": "PowerApps", "action": "esv.logTime.save",
  "actionData": { "entries": [ { "date": "...", "hours": 4,
                                 "projectName": "...", "projectCode": "..." }, ... ] } }
```

The PCF handler (`addActionHandler("esv.logTime.save", ...)`, mirrored by the `window.top` listener)
receives `actionData` as its single argument, reads `actionData.entries`, and **stages** each one in
memory (one pending cell per project/day, idempotent so a replayed Save never doubles up), then calls
`loadAndRender()` so they paint as **pending cells** in place. **No row is created here.**

On **Submit**, the PCF commits each staged cell as an `esv_timeentry`:

```jsonc
{ "esv_name": "<projectName or 'Time entry'>",
  "esv_date": "<date, yyyy-MM-dd>",
  "esv_duration": <hours>,
  "esv_status": 100000000,                                   // Draft
  "esv_Project@odata.bind": "/esv_projects(<resolved projectid>)" }
```

then clears the staged set and reloads. `Cancel` posts `esv.logTime.cancel` (no-op; the card
clears). This is **already implemented** in `pcf/WeeklyTimesheet/index.ts`
(`stageEntries` / `applyStagedOverlay` / `commitStaged` / `resolveDayIndex` / `resolveProjectId`).

## Project resolution (deterministic, env-portable)

Resolve the spoken project phrase to a real `esv_projectid` at runtime — never bake a GUID (they
differ per env; `esv_code` is stable, seeded by `seed-data.ps1`). Order:

1. **By code** (preferred): `esv_projects?$select=esv_projectid&$filter=esv_code eq '<projectCode>'`
2. **By exact name:** `…&$filter=esv_name eq '<projectName>'`
3. **By contains:** `…&$filter=contains(esv_name,'<projectName>')`

First hit wins. If nothing resolves, omit that entry (do not guess). For log time, **"Contoso
migration" → leaf `Data migration`, code `CTSO-ERP-DATA`, category Standard** (per the reconcile
mapping table). The tool stamps `projectCode` in the propose output so the SAVE payload carries the
stable code and the PCF resolves by code first.

| Spoken phrase | Leaf project | esv_code | Category |
|---|---|---|---|
| Contoso migration | `Data migration` | CTSO-ERP-DATA | Standard (100000000) |

## Agent instruction text (intent routing — LOCKED)

The built-in `create_record` tool competes for the same "log/track my work" intent. As with
`show_weekly_timesheet`, give `log_time_entries` enough naming + description salience that the planner
picks it over the generic create. Put this in the tool **description** (maker designer):

> **Log time entries to the user's weekly timesheet.** Use this whenever the user asks to log,
> track, record, enter, add, or fill in hours/time for one or more days — for example "log my
> Contoso migration work this week: 4 hours Mon, Tue, Wed." Parse the request into one entry per
> project per day and return a confirmation card the user reviews before saving. **Always use this
> tool for logging or tracking time; do not use the generic create record tool for time entries** —
> this tool understands multi-day, multi-hour phrasing and lands the entries in the timesheet matrix
> the user is already looking at.

And in the **agent instructions** (the declarative agent's system prompt), add a routing line:

> When the user asks to log, track, record, or fill in their hours or time, call
> `log_time_entries` (never the built-in create record tool). It returns a confirm card; the user
> saves it themselves, which writes the entries to their timesheet.

This mirrors how `show_weekly_timesheet` was named/described to win the "show my timesheet" intent
over the auto-generated grid/`view_data` tools.

## What's reversible vs. gated

- **Reversible (done in repo):** this spec, the confirm-card widget, the Adaptive Card layout, and
  the PCF handler (`addActionHandler` + `stageEntries` + `commitStaged` + `resolveProjectId`).
  Type-checks and lints clean. The PCF change is additive — if `Xrm.Copilot.addActionHandler` is
  absent, the handler simply isn't wired and nothing else changes.
- **Gated to the maker (maker-portal / live):** authoring `log_time_entries` in the App MCP designer
  (name, description, schema, Custom UI = the widget), `pac pcf push` of the updated control, and the
  **publish-as-agent** step. See `tools/maker-checklists.md` → Checklist C.

## Open dependencies

- `Xrm.Copilot.addActionHandler` is documented for the MDA Copilot panel; confirm the **exact action
  id round-trip** end-to-end on the in-app inline surface during dry run (autoSubmit:false /
  no live writes while testing — the log time debug discipline).
- The updated PCF (with the stage/commit handler, manifest ≥ 1.0.3) must be pushed (`pac pcf push`)
  and the app **published as an agent** so `log_time_entries` is exposed and the create tool stops
  winning the intent. Both are gated to the maker.
- Confirm the full tool id the designer mints matches the widget's `TOOL_NAME`
  (`esv_esvtimetracker_log_time_entries`); update the constant if the prefix differs.
