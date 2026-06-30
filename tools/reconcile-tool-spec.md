# `reconcile_from_calendar` tool spec

Contract for the calendar→timesheet reconcile flow. Pairs with DESIGN-SPEC §1.1
(`proposedEntries[]`) and the existing `get_week_time_entries` week-view tool. The agent
**orchestrates**; this tool owns the **deterministic** event→project mapping. No LLM mapping.

## Flow

The demo runs this as a **single chat turn** (the prompt is the demo; the in-widget Reconcile
button is an optional equivalent — see §S2):

```
User: "Fetch my week's events and reconcile them with my current timesheet."
  -> agent reads the week's calendar events (M365 Copilot native calendar grounding)
  -> agent maps each event subject -> leaf project, calls reconcile_from_calendar(proposedEntries[])
       (the tool owns the deterministic mapping; for the demo it is fixture-baked — §S1)
  -> host renders the reconcile widget via app.ontoolresult with { filterParams, proposedEntries[] }
  -> widget self-fetches the current week (show_weekly_timesheet) and animates proposedEntries[]
       as staged cells onto the real timesheet (DESIGN-SPEC §6 token)
  -> user clicks Confirm
  -> agent calls the built-in create tool once per entry (mainstream Dataverse create, real rules/permissions)
  -> grid normalizes the cells
```

The create on Confirm is the **mainstream** path (same production bar as log time). The only new piece is
the mapping tool; everything downstream is the proven create tool. The optional in-widget
Reconcile button reaches the same result by asking the agent the same prompt via `sendMessage`
(§S2) — it does **not** read the calendar itself.

## Tool

- **name:** `reconcile_from_calendar`
- **server:** `esv_ESVTimeTracker_MCPServer` (same custom-tool slot as `get_week_time_entries`)

### Input

```ts
{
  dateFrom: string;   // "YYYY-MM-DD" (Monday) — required, same convention as get_week_time_entries
  dateTo:   string;   // "YYYY-MM-DD" (Sunday) — required
  events?: Array<{    // passed by the agent from its calendar grounding; optional in fixture mode
    id?: string;
    subject: string;
    start: string;    // ISO datetime
    end: string;      // ISO datetime
    categories?: string[];
  }>;
}
```

### Output

```ts
{
  filterParams: { dateFrom: string; dateTo: string };
  proposedEntries: Array<{           // DESIGN-SPEC §1.1 ProposedEntry
    projectid: string;
    projectName: string;             // leaf project, e.g. "Cutover & go-live"
    projectCategory: number;         // option-set value (§4): Standard 100000000 / Invest …001 / Internal …002 / Absence …003
    projectCategoryName: string;
    projectPath?: string;            // top ancestor, e.g. "Contoso"
    description: string;             // event subject (provenance)
    date: string;                    // "YYYY-MM-DD" (event day)
    duration: number;                // hours = (end - start)
    source: "calendar";
    sourceEventId?: string;
    sourceSubject?: string;
  }>;
}
```

`timeentryid` is intentionally absent — these are proposals, not rows, until Confirm creates them.

## Deterministic mapping table (LOCKED — exact subject keys)

Keys are the **exact calendar fixture subjects** from `data/calendar-week.csv` (env-data,
seeded into the target environment; 18 events / 14 unique subjects). **Match by EXACT subject string, NOT a
keyword-contains rule** — two subjects break a contains-rule and must be exact-keyed:
`Daily standup - Contoso ERP` (a "Data migration" contains-match would miss it) and
`Internal AI demo - widget polish` (an "Internal AI demo" rule mis-maps it to EPPC keynote prep instead
of Widget R&D). Resolve the leaf to a real record by **`esv_code`** (stable across envs), never a
baked GUID.

| Exact subject | Leaf project | esv_code | Category |
|---|---|---|---|
| Daily standup - Contoso ERP | `Data migration` | CTSO-ERP-DATA | Standard |
| Contoso ERP - data migration working session | `Data migration` | CTSO-ERP-DATA | Standard |
| Contoso ERP - reconciliation review | `Data migration` | CTSO-ERP-DATA | Standard |
| Contoso ERP - data validation | `Data migration` | CTSO-ERP-DATA | Standard |
| Contoso ERP - cutover planning | `Cutover & go-live` | CTSO-ERP-CUT | Standard |
| Contoso ERP - cutover rehearsal | `Cutover & go-live` | CTSO-ERP-CUT | Standard |
| Contoso analytics dashboard review | `Dashboard build` | CTSO-ANA-DASH | Standard |
| Contoso analytics - KPI modeling | `Dashboard build` | CTSO-ANA-DASH | Standard |
| Contoso analytics - report build | `Dashboard build` | CTSO-ANA-DASH | Standard |
| Fabrikam field service - config session | `Configuration` | FBRK-FS-CFG | Standard |
| Fabrikam field service - booking rules | `Configuration` | FBRK-FS-CFG | Standard |
| Internal AI demo dry run | `EPPC keynote prep` | INT-AI-EPPC | Invest |
| Internal AI demo - dry run + wrap-up | `EPPC keynote prep` | INT-AI-EPPC | Invest |
| Internal AI demo - widget polish | `Widget R&D` | INT-AI-WIDGET | Invest |

Unmatched event -> omit from `proposedEntries` (do not guess). Sum to one `proposedEntry` per
(project, day): durations of all that day's events mapping to the same leaf are added.

**esv_code -> projectid is resolved at runtime** (`esv_projects?$filter=esv_code eq '<code>'`).
GUIDs differ per env; codes are stable. Resolved GUIDs (illustrative, for local verify only —
do NOT bake these; every environment mints different GUIDs):

| esv_code | example projectid |
|---|---|
| CTSO-ERP-DATA | 643786e9-3b69-f111-a826-000d3a5ad88c |
| CTSO-ERP-CUT | 653786e9-3b69-f111-a826-000d3a5ad88c |
| CTSO-ANA-DASH | 673786e9-3b69-f111-a826-000d3a5ad88c |
| FBRK-FS-CFG | cd975de8-3b69-f111-a825-6045bd06ff19 |
| INT-AI-EPPC | ce975de8-3b69-f111-a825-6045bd06ff19 |
| INT-AI-WIDGET | cf975de8-3b69-f111-a825-6045bd06ff19 |

## Reconcile gap scoping (LOCKED)

The fixture has events Mon-Fri, but **Mon/Tue are already logged** in the timesheet. The climax
is auto-filling the **empty Wed-Fri** days. Propose ONLY days not already logged
(Wed 2026-06-17, Thu 2026-06-18, Fri 2026-06-19) so reconcile fills the gaps and never
duplicates Mon/Tue. Either dedupe against existing week entries or fixture-bake the Wed-Fri set.

## S1 feasibility & implementation tiers

The `esv_ESVTimeTracker_MCPServer` is **auto-generated** by "Set up MCP" on the model-driven
app and is **Dataverse-scoped** — it cannot call Microsoft Graph directly. So:

- **Graph calendar READ** in S1 = the declarative agent's **native M365 Copilot calendar
  grounding** (the agent already has the signed-in user's calendar). The app's MCP server does
  NOT read Graph. There is no S1 path for the app MCP tool to call Graph itself.
- **Deterministic mapping** must live in a custom tool, because the auto-generated Dataverse
  tools can't run subject->project rules.

Two build tiers:

1. **Demo-safe (recommended):** a custom tool grounded in the **fixed fixture**. The
   mapping table above is baked in; the tool returns the same `proposedEntries[]` for the demo
   week every run. Deterministic, no live-Graph dependency, no LLM mapping — bulletproof on
   stage. The agent still "reads the calendar" for narrative (native grounding) and passes
   subjects; the tool resolves them against the baked table. Implement as a Dataverse **custom
   API** or a Power Automate **flow** surfaced as the MCP tool.
2. **General (advanced):** same custom API/flow, but the mapping runs over **live** events
   the agent passes from Graph grounding (keyword contains-rules), not a fixed fixture.

Either tier keeps mapping deterministic and the agent purely orchestrating. Tier 1 is the
production bar.

## S2 host capabilities — confirmed

Verified directly against a live M365 Copilot session (`m365.cloud.microsoft/chat`, ESV Time
Tracker declarative agent) via CDP, from inside the sandboxed widget. These are measured facts, not
inference — they replace the earlier untested assumption that the widget "can't pass a prompt back."

**Host = `M365Copilot v1.0.0`. Advertised capabilities: `{ serverTools, serverResources, openLinks, logging }`.**

- **No `sampling`** → `createSamplingMessage` is hard-gated off. The widget cannot run its own LLM call.
- **The widget's `callServerTool` reaches exactly one MCP server: the Power Platform / Dataverse
  server.** Proven reachable: `show_weekly_timesheet` (real data), `log_time_entries`, generic
  `create_record`/`delete_record`. Every calendar/Graph/connector tool name returns "Unknown tool."
  Calendar lives in Exchange/Graph, not Dataverse, so **no widget-reachable tool reads the calendar.**
  This is why the calendar read must be the **agent's** native grounding, not a widget call (§S1).
- **`sendMessage` and `updateModelContext` WORK** despite not appearing in the advertised capability
  set (the SDK gates them on the call result, not a capability flag). Confirmed:
  `sendMessage({ role:'user', content:[{ type:'text', text }] })` → `isError:false`, injects a real
  user bubble **and triggers a full agent turn**. `updateModelContext({ content:[…] })` → accepted.
  - **Caveat:** the triggered turn is **model-mediated / non-deterministic**. A vague prompt made the
    agent render a generic Dataverse grid instead of reading the calendar. Tight agent instructions +
    a specific prompt (`tools/agent-instructions.md`) are required to make it reliably call THIS tool.

### Chosen architecture — single-turn live reconcile (Option A)

One user prompt does the whole reconcile; no flow, no Outlook→Dataverse sync, no connector consent,
no OBO. Pure MCP-app pattern (fits the open-source story):

```
prompt ─▶ agent reads calendar (native grounding) ─▶ agent maps events
       ─▶ reconcile_from_calendar(proposedEntries[])   ← AIB echo/mapping tool, customux = THIS widget
       ─▶ host app.ontoolresult ─▶ widget self-fetches baseline + animates staged cells
```

- The **in-widget Reconcile button** is an optional convenience: it calls
  `sendMessage(RECONCILE_PROMPT)` to ask the agent the exact same prompt. Same outcome, one extra
  visible chat bubble. The button does **not** read the calendar itself.
- The **widget self-fetches the baseline**: a reconcile render arrives as `proposedEntries[]` only
  (no `timeEntries`), so the widget calls `show_weekly_timesheet` for the rendered week and overlays
  the proposals onto the real logged rows ("reconcile with my *current* timesheet").

### Widget flags (in `widget/week-view-widget.html`, all default `false` = baked stage-safe)

| Flag | On = | Off (default) = |
| --- | --- | --- |
| `USE_SENDMSG_RECONCILE` | Reconcile button → `sendMessage(RECONCILE_PROMPT)` (Option A) | baked `SAMPLE_PROPOSED` animation |
| `USE_LIVE_RECONCILE_BASELINE` | reconcile render self-fetches the real week before overlaying | proposals animate onto the loaded data as-is |
| `USE_LIVE_RECONCILE` | Reconcile button → `callServerTool(reconcile…)` directly (Option B; needs server-side calendar read) | — |
| `RECONCILE_PROMPT` | the exact prompt sent to the agent | — |

To go live for an advanced demo: author the echo/mapping tool + agent instructions
(`../docs/build-the-tools.md` → optional live section), then flip `USE_SENDMSG_RECONCILE` and
`USE_LIVE_RECONCILE_BASELINE` to `true`. The baked default keeps both off.


## Open dependencies

- **Per-event durations/days** from `data/calendar-week.csv` (env-data; not yet on `main`) to bake
  the exact Wed-Fri `proposedEntries[]`. The subject->leaf->code mapping is LOCKED above; only the
  hours per (project, day) still need the CSV's start/end columns.
- esv_code -> projectid resolution is CONFIRMED working (table above); codes are
  seeded by `seed-data.ps1` (line 66) so the tool is env-portable.
- The custom tool (mapping baked, `esv_code`->projectid at runtime, emits `proposedEntries[]`) must
  be authored in the auto-generated MCP server and the app **re-published as an agent** (regenerates
  tool schema). That authoring + republish is a **maker-portal action** (env-data) — it cannot
  be done headlessly (mcptool.xml is content-excluded). My headless deliverables: this locked spec +
  the exact sample `proposedEntries[]` JSON (pending the CSV) that the tool bakes and the widget renders.
