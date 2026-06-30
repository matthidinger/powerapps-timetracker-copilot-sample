# Build the custom tools (maker authoring guide)

The exact steps for authoring the three custom tools that light up inside Microsoft 365 Copilot. Each tool is a two-step wizard: **Step 1** name, description, and an instructions prompt (you add the inputs by hand); **Step 2** paste the widget HTML. The instructions prompt defines the **output JSON shape**, and that shape is exactly what the widget receives and renders.

> **These tools don't travel in the exported solution.** Each is an AI Builder prompt
> bound to *this* environment's model and Dataverse knowledge source (environment-specific
> GUIDs), so you author the three tools once per environment here. The app, tables, PCF
> controls, and demo flow ship in the `EppcTimeTracker` solution — only this tool-authoring
> step is manual.

> Keep this file in sync with the code. If you change a widget, a tool prompt/input, or the PCF contract, update the matching row here — see [Keep in sync](#keep-in-sync) at the bottom.

### Summary of tools

| | **Tool 1** | **Tool 2** | **Tool 3** |
| --- | --- | --- | --- |
| **Name** | `log_time_entries` | `show_weekly_timesheet` | `reconcile_from_calendar` |
| **What it does** | log time, in place | show the portable timesheet | reconcile the week from calendar |
| **Full id** | `esv_esvtimetracker_log_time_entries` | `esv_esvtimetracker_show_weekly_timesheet` | `esv_esvtimetracker_reconcile_from_calendar` |
| **Widget** | [`widget/beat2-confirm-card.html`](../widget/beat2-confirm-card.html) | [`widget/week-view-widget.html`](../widget/week-view-widget.html) | [`widget/week-view-widget.html`](../widget/week-view-widget.html) (same as Tool 2) |

All three are **AI Builder prompt** custom tools. Each: **Step 1** Name + Description + Instructions prompt (add Inputs by hand); **Step 2** paste the Widget HTML. The instructions prompt defines the output JSON shape, which the widget renders.

> Tool 2 always runs live (loads the real timesheet from Dataverse). Tool 3's reconcile is **flag-gated**: the default is the **baked** Reconcile button (no live-calendar dependency), and the live single-turn path is one flag flip away. The flags live **inside the tool prompts** (below), so flipping them is a prompt edit — never a widget-HTML edit.

---

## Environment (one-time, per env)

- **Env:** your Dataverse environment — `https://<your-env>.crm.dynamics.com/`
- **Publisher prefix:** `esv` (auto-applied; it's why every full id starts `esv_esvtimetracker_…`)
- **Default-agent app id (sideload THIS one):** `<your default-agent app id>` (if two sideloaded agents share a name, only the app id + bound env URL tell them apart)
- **PCF on env:** `ESV.WeeklyTimesheet` (stage-then-commit)

**Order matters:** author/fix all three tools → push the PCF if it changed → **publish-as-agent (last)** → re-download + re-sideload → set as Default. Publishing before the tools are final regenerates a stale schema.

---

## How each tool is authored

Every tool below is the same two steps from the wizard:

- **Step 1 — Name, description, instructions.** Paste the Name, Description, and Instructions prompt. The Instructions are an AIB prompt that reads Dataverse, consumes the input field(s), and emits a fixed **output JSON shape**. **Add the Inputs by hand** — the wizard does not read them from the prompt; each tool lists its inputs at the bottom of Step 1 with the exact name to type. Where a tool passes **flags** to the widget, they are a constant block inside the prompt's output JSON — change a value there to retune the widget, no HTML edit. Finish Step 1 with **Test model response** and confirm the JSON matches the shape.
- **Step 2 — Widget HTML.** Paste the entire widget file into the **Custom HTML** box.

---

## Tool 1 — `log_time_entries`

Fires when the user logs time ("log my Contoso migration work this week: 4 hours Mon, Tue, Wed"). Parses the request and returns a small **confirm chip** (Day · Project · Hours + total) with **Save to timesheet**, instead of the auto-generated `create_record` form (which crams `4,4,4` into one Duration field).

**Save stages, Submit commits.** Save posts a Power Apps host action (`window.top` postMessage → `esv.logTime.save`) that the WeeklyTimesheet PCF already on screen catches and **stages in memory** (nothing written). **Submit** is the only Dataverse write. Deep contract: `tools/log-time-tool-spec.md`.

### Step 1 — Name, description, instructions

**Name**

```
log_time_entries
```

**Description** — this is the field that fixes the "agent calls the tool with empty args / always 4 hours" bug; the `IMPORTANT` line forces the planner to pass what the user actually typed.

```
Log time entries to the user's weekly timesheet. Use this whenever the user asks to log, track, record, enter, add, or fill in hours or time for one or more days (for example: "log my Contoso migration work this week: 4 hours Monday and Tuesday").

IMPORTANT: When you call this tool you MUST set the "nlTimeInputText" input to the user's complete, verbatim time-logging message, including the project, the day or days, and the hours they mentioned. Never call this tool with empty inputs.

The tool returns a confirmation card that the user reviews before the hours are saved to their timesheet.
```

**Instructions prompt** — dynamic-date version: **no hardcoded calendar dates** (the PCF resolves each day to the current week, so this demo works in any week for the next 6 months), and **Dataverse-grounded project matching** (the prompt reads the live `esv_project` table to return the real project name + code, instead of a hardcoded map). Outputs day-only entries.

> **Add the knowledge source first.** In the Instructions box, type `/` → **Knowledge → Dataverse** → connect → pick the **Projects** (`esv_project`) table. If it lets you scope columns, include `esv_name`, `esv_code`, `esv_category`, `esv_billable`, and `esv_parentproject`. Then paste the prompt below, and **Test** before Save (the banner: testing refreshes the JSON schema).

```
You convert a natural-language time-logging "user request" into a single JSON object for the user's weekly timesheet.

You are given the Projects table (esv_project) as Dataverse knowledge. Each project has: esv_name, esv_code, esv_category (choice), esv_billable, and an optional parent project (esv_parentproject).

Parse the user's request into one entry per (project, day):
- Days: output the short form "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", or "Sun" ("Monday"->"Mon", and so on). A range like "Monday through Wednesday" means Mon, Tue, Wed.
- Hours: use the exact number the user states. If they give one hours value for several days (e.g. "4 hours Monday and Tuesday"), apply that value to EACH named day.
- Project: find the SINGLE best-matching project record in the Projects table by comparing the user's words to esv_name and esv_code (case-insensitive; partial and fuzzy matches count).
    * When the user refers to a client or workstream generally (e.g. "Contoso", "Contoso migration"), pick the top-level deliverable project — the one whose parent is the client — NOT one of its sub-tasks.
    * Only pick a sub-task when the user names it specifically (e.g. "cutover", "hypercare", "discovery").
    * Output that record's esv_name verbatim as projectName and its esv_code verbatim as projectCode.
    * If no project is a confident match, keep the user's own project words as projectName and set projectCode to "".
- projectCategory / projectCategoryName: take from the matched project's esv_category, mapped as: Standard = 100000000, Invest = 100000001, Internal = 100000002, Absence = 100000003. If no project matched, use 100000000 / "Standard".
- totalHours = the sum of every entry's hours.

Do NOT output calendar dates. The timesheet resolves each day to the correct date of the current week automatically, so the demo works in any week.

Output ONLY the JSON object in the shape below, with no extra text, commentary, or markdown code fences. Fill every value from the ACTUAL request — do NOT copy these placeholder values:
{
  "intent": "log_time",
  "totalHours": <sum of hours>,
  "entries": [
    { "day": "<Mon|Tue|Wed|Thu|Fri>", "projectName": "<project>", "projectCode": "<code>", "projectCategory": <category>, "projectCategoryName": "<categoryName>", "hours": <number> }
  ]
}

User request:
```

> **Optional hardening.** Dataverse grounding is retrieval-based, so on rare runs it may pick a sub-task ("Data migration") over the deliverable ("Contoso - ERP Migration"). The "prefer the deliverable project over sub-tasks" rule steers it correctly; for belt-and-suspenders, append one sentence: *"If the request mentions Contoso without naming a sub-task, use Contoso - ERP Migration."*

**Inputs** (add manually at the bottom of Step 1):

| Name              | Type                         | Required | Sample                                                                             |
| ----------------- | ---------------------------- | -------- | ---------------------------------------------------------------------------------- |
| `nlTimeInputText` | String (single line of text) | Yes      | `log my Contoso migration work this week: 4 hours Monday, Tuesday, and Wednesday.` |

> The prompt appends the `nlTimeInputText` value after "User request:". The day → date mapping happens in the PCF (`resolveDayIndex`), so the prompt never needs a date.

**Flags:** none for this tool.

**Test model response** — paste the sample input, run, and confirm the output matches (day-only, no dates):

```jsonc
{
  "intent": "log_time",
  "totalHours": 12,
  "entries": [
    { "day": "Mon", "projectName": "Contoso - ERP Migration", "projectCode": "CTSO-ERP",
      "projectCategory": 100000000, "projectCategoryName": "Standard", "hours": 4 }
  ]
}
```

### Step 2 — Widget HTML

Paste the entire contents of [`widget/beat2-confirm-card.html`](../widget/beat2-confirm-card.html) into the **Custom HTML** box. Open → Ctrl+A → Ctrl+C → paste. Self-contained, HTML-only (not an Adaptive Card).

> The widget's `TOOL_NAME` constant **must equal** `esv_esvtimetracker_log_time_entries`. The primary Save path is the host bridge (`window.top` → PCF); `callServerTool` is only a fallback for non-MDA surfaces.

---

## Tool 2 — `show_weekly_timesheet`

Fires on "show me my timesheet for this week". Reads the week's entries from Dataverse and renders the portable timesheet via its widget — and carries the Reconcile button.

### Step 1 — Name, description, instructions

**Name**

```
show_weekly_timesheet
```

**Description**

```
Show the user's weekly timesheet. Returns their time entries for a given week so they can review hours, reconcile from calendar, and confirm. Use whenever the user asks to see, show, open, or fill in their timesheet or weekly hours.
```

**Instructions prompt** — this tool reads the timesheet from Dataverse. The prompt's whole job is the **query rule** (the empty-`[]` bug fix), the output shape, and the flags block.

```
You return the user's weekly timesheet for a date range as JSON, reading the team's time-entry data in Dataverse.

Read every time entry whose date (esv_date) is on or after dateFrom AND on or before dateTo. Filter on those TWO date bounds ONLY — do NOT add an owner / current-user condition and do NOT add a status condition. (An owner condition resolves to the agent identity, not the signed-in user, and returns an empty week: the card reads "0h this week" while the in-app control shows real hours.)

For each matching entry, output: timeentryid, projectid, projectName, projectCategory (the option-set value), projectCategoryName, projectPath, date (YYYY-MM-DD), duration (hours, decimal), description.

Always include the "flags" object below EXACTLY as written — these are constants the widget reads on render. To retune the widget, change a value here; do NOT edit the widget HTML.

Output ONLY this JSON (no prose, no code fences):
{
  "timeEntries": [
    { "timeentryid": "<id>", "projectid": "<id>", "projectName": "Data migration", "projectCategory": 100000000, "projectCategoryName": "Standard", "projectPath": "Contoso › ERP › Data migration", "date": "2026-06-15", "duration": 4.0, "description": "..." }
  ],
  "filterParams": { "dateFrom": "<dateFrom>", "dateTo": "<dateTo>" },
  "flags": { "USE_LIVE_READ": false, "USE_SENDMSG_RECONCILE": false, "RECONCILE_PROMPT": "Fetch my calendar events for this week and reconcile them with my current timesheet." }
}

Inputs:
- <<DATEFROM>>
- <<DATETO>>
```

**Inputs** (add manually at the bottom of Step 1):

| Name | Type | Required | Sample |
| --- | --- | --- | --- |
| `dateFrom` | String (`YYYY-MM-DD`) | Yes | `2026-06-15` (the Monday of the week) |
| `dateTo` | String (`YYYY-MM-DD`) | Yes | `2026-06-21` (the Sunday of the week) |

**Flags** (the `flags` object in the prompt's output — change a value here, not the HTML):

| Flag | Default | Effect when changed |
| --- | --- | --- |
| `USE_LIVE_READ` | `false` | `true` → the widget's prev/next week buttons re-query this tool live (only after the tool is verified for arbitrary weeks). `false` → nav renders the loaded week. |
| `USE_SENDMSG_RECONCILE` | `false` | `true` → the in-widget **Reconcile** button asks the agent the `RECONCILE_PROMPT` (live single-turn via Tool 3). `false` → the button runs the baked client-side animation (**default**). |
| `RECONCILE_PROMPT` | the text at left | the exact prompt the Reconcile button sends when `USE_SENDMSG_RECONCILE` is `true`; keep it matching the Tool 3 conversation starter. |

**Test model response** — "show my timesheet for 2026-06-15 to 2026-06-21" → confirm `timeEntries` is **populated** (not `[]`) and the `flags` object is present.

### Step 2 — Widget HTML

Paste the entire contents of [`widget/week-view-widget.html`](widget/week-view-widget.html) into the **Custom HTML** box. Open → Ctrl+A → Ctrl+C → paste. Self-contained (0 external refs).

> The widget's `TOOL_NAME` constant **must equal** `esv_esvtimetracker_show_weekly_timesheet`. If the designer mints a different full id, update `TOOL_NAME` in the widget and re-paste. The baked fallback still renders the visual, but live nav / live data won't bind.

---

## Tool 3 — `reconcile_from_calendar`

The **live single-turn reconcile** (one prompt → real calendar → real proposals). The widget can't read the calendar itself (the M365 Copilot host exposes no calendar tool to widgets and no sampling), so the **agent** reads it via native grounding, maps each event to a project, and calls this tool. This tool is an **echo/map**: it takes the events the agent passes and returns `proposedEntries[]`; the host renders the same timesheet widget, which self-fetches the current week and animates the proposals onto it. Architecture + host facts: `tools/reconcile-tool-spec.md` §S2.

> **Default is baked** — the Tool 2 Reconcile button with `USE_SENDMSG_RECONCILE:false`. Author Tool 3 to enable the live path. Going live also needs the agent instruction + conversation starter below in `tools/declarative-agent.md`.

### Step 1 — Name, description, instructions

**Name**

```
reconcile_from_calendar
```

**Description**

```
Reconcile the user's week from their calendar. Given the week's calendar events, return the proposed time entries (one per event, mapped to the most specific client project) so the timesheet can stage them for review. Use when the user asks to reconcile, fill, or catch up their week from their calendar.
```

**Instructions prompt** — AI Builder echoes/maps the events the agent passes into the widget's `proposedEntries[]` contract. **Date handling is hardened**: the model copies each event's calendar date verbatim (no weekday inference, no time-zone shift) — this is the fix for the observed off-by-one (events landing a day late, Monday dropping off the front).

```
You receive this week's calendar events. Each event has a subject, a start, and an end. Produce one proposed time entry per QUALIFYING event (see "Which events qualify" below).

DATE — read carefully, do NOT shift days:
- Each event's date is the calendar date it appears on in the user's own time zone: the YYYY-MM-DD portion of its "start" value.
- Copy that date verbatim into the entry. Never convert time zones, never add or subtract a day, and never infer a weekday name and then recompute a date.
- Example: an event whose start is 2026-06-23T09:00:00 MUST produce date 2026-06-23 — not 06-22, not 06-24. An event on Monday stays on Monday.

For each qualifying event:
- description = the event subject
- date = the event's calendar date (rule above)
- duration = end minus start, in decimal hours
- map the subject to the most specific client project in the three-level hierarchy (client -> project -> engagement); include projectName, projectPath, projectCategory (option-set value), and projectCategoryName.

WHICH EVENTS QUALIFY:
- Reconcile ONLY events that clearly belong to a billable client project — anything named for a client or engagement (e.g. Contoso, Fabrikam). "Daily standup - Contoso ERP" IS client work and counts.
- OMIT every event that is not specific client delivery work: internal meetings, team or delivery syncs, 1:1s, lunches and breaks, personal or admin blocks, sales or pipeline reviews, and new-business pitches (for example "Zava pitch"). Do not force a project onto these — leave them out entirely.

AGGREGATE: if several qualifying events on the SAME day map to the SAME project, output ONE entry for that (project, day) with the durations summed.

dateFrom = the Monday of the week these events fall in; dateTo = that Monday + 6 days (the Sunday). Derive both from the events' own dates, not from today.

Always include the "flags" object below EXACTLY as written — constants the widget reads on render. Change a value here, not the widget HTML.

Output ONLY this JSON (no prose, no code fences):
{
  "filterParams": { "dateFrom": "<Monday YYYY-MM-DD>", "dateTo": "<Sunday YYYY-MM-DD>" },
  "proposedEntries": [
    { "projectName": "Data migration", "projectPath": "Contoso › ERP › Data migration", "projectCategory": 100000000, "projectCategoryName": "Standard", "date": "2026-06-23", "duration": 2.0, "description": "<event subject>" }
  ],
  "flags": { "USE_LIVE_RECONCILE_BASELINE": true }
}

Inputs:
- <<EVENTS>>
```

**Inputs** (add manually at the bottom of Step 1):

| Name     | Type                                                                         | Required | Sample                                                                                                   |
| -------- | ---------------------------------------------------------------------------- | -------- | -------------------------------------------------------------------------------------------------------- |
| `events` | String (JSON array of the week's calendar events: `subject`, `start`, `end`) | Yes      | `[{"subject":"Contoso ERP — data migration","start":"2026-06-17T13:00:00","end":"2026-06-17T15:00:00"}]` |

> Sample payloads to test against: [`tools/reconcile-sample-week.json`](../tools/reconcile-sample-week.json) (the proposals) and [`tools/sample-baseline-week.json`](../tools/sample-baseline-week.json) (the logged baseline the widget self-fetches).

**Flags** (the `flags` object in the prompt's output):

| Flag | Default | Effect when changed |
| --- | --- | --- |
| `USE_LIVE_RECONCILE_BASELINE` | `true` | `true` → on this reconcile render the widget self-fetches the real week (`show_weekly_timesheet`) and overlays the proposals onto the actual logged rows ("reconcile with my **current** timesheet"). `false` → proposals animate onto whatever week is already loaded. |

**Test model response** — paste the sample `events`, run, and confirm `proposedEntries[]` maps each subject to a project and the `flags` object is present.

### Step 2 — Widget HTML

Paste the **same** [`widget/week-view-widget.html`](../widget/week-view-widget.html) as Tool 2. The widget detects a `proposedEntries`-only result and animates the staged cells onto the self-fetched current week.

### One more thing for the live path — a single agent instruction (NOT part of this wizard)

> **Skip this while authoring the tool.** It is a **different surface** from Tool 3's Instructions box: it lives in the **declarative agent's** Instructions (Copilot Studio agent builder, or `declarativeAgent.json` in the package), which you edit at the publish/sideload step — see `tools/declarative-agent.md`. You do **not** paste it into the custom-tool wizard.

This is what makes a typed prompt ("reconcile my week from my calendar") **reliably call Tool 3** instead of the agent answering in prose or rendering a generic grid (a vague prompt can misfire — observed in testing). It is **not a mode toggle**: add it **once** and leave it. In baked mode it lies dormant (the demo clicks the Reconcile button and never types the prompt); flip the flags and the same instruction is already in place for the live path. The flags alone switch the modes — this line never changes between them.

Append to the agent Instructions:

```
- When the user asks to reconcile, fill, or catch up their week from their calendar, first read this week's calendar events, then call reconcile_from_calendar with those events. Do not summarize the events in text and do not use the generic record tools for this — always render the result through reconcile_from_calendar so the timesheet can stage the proposals for confirmation.
```

Conversation starter to add (same surface): **Reconcile my week** → `Fetch my calendar events for this week and reconcile them with my current timesheet.`

---

## Publish + verify

After the tools are saved (and the PCF pushed if it changed):

1. **publish-as-agent** so the tool schemas regenerate and `log_time_entries` wins the log-time intent over the built-in create.
2. **Re-download** the declarative agent package, **re-sideload** it (your default-agent app id, bound to your env), remove any older same-name agents, and **set it as Default**.
3. **Hard-reload** the app tab (UCI caches form metadata + the PCF bundle).

**Verify Tool 2:** "show me my timesheet for this week" → the twin control renders the pre-entered seed (a few hours each day, Mon→today), with a **Reconcile from calendar** button on it (not a plain text card). Click Reconcile → the week fills to ~7.5–8h/day up through today (baked, by default).

**Verify Tool 1:** "log my Contoso migration work this week: 4 hours Monday, Tuesday, and Wednesday" → the **confirm chip** renders (Mon/Tue/Wed · Contoso - ERP Migration · 4h each · 12h total), **not** the create form → **Save to timesheet** stages three **pending cells** in the matrix (no Dataverse write; a reload clears them) → **Submit** commits them as rows.

**Verify Tool 3 (live, optional):** with the agent instruction added and the flags flipped, type "Fetch my calendar events for this week and reconcile them with my current timesheet" → the agent reads the calendar, calls `reconcile_from_calendar`, and the timesheet animates the staged proposals onto the real week.

---

## Keep in sync

This file drifts the moment the code does. When you change the left, update the right **in the same commit**:

| When you change… | Update here |
| --- | --- |
| A widget's layout/UX or data handling (`week-view-widget.html`, `beat2-confirm-card.html`) | Nothing to copy (the paste is a link), but re-paste into the designer and re-verify. Note any new input/output field in Step 1. |
| A tool's `TOOL_NAME` / the publisher prefix / app name | The **Full id** row + the `TOOL_NAME` note in Step 2 for that tool |
| Tool 1's parse rules, project mapping, or output JSON | Tool 1 Instructions prompt + its Test output shape |
| The `esv_project` table (new code, renamed project, changed category) | Nothing to copy — Tool 1 reads it live via Dataverse knowledge — but **re-Test** Tool 1's prompt so the planner sees the new rows |
| Tool 2's query rule (filters, columns) or its return shape | Tool 2 Instructions prompt (query rule + output shape) |
| A widget flag's name, default, or which tool emits it | The emitting tool's **Flags** table + `applyFlagOverrides` in `week-view-widget.html` |
| Tool 3's mapping or the calendar→entry contract | Tool 3 Instructions prompt + `tools/reconcile-tool-spec.md` §S2 |
| The PCF contract (`stageEntries` / `commitStaged` / action id `esv.logTime.save`) | Tool 1 intro + `tools/log-time-tool-spec.md` |
| Env / app ids / PCF version | The Environment block |
