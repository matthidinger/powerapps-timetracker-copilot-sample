# Weekly Timesheet — Shared Design Spec (pixel-twin contract)

The weekly timesheet appears on two surfaces that must read as the **same control**:

| Surface | Tech | Where | Owner |
| --- | --- | --- | --- |
| **PCF control** | TypeScript + CSS (PCF) | Inside the model-driven app (Beats 1b, 2) | this control |
| **MCP UI widget** | HTML + CSS + JS (MCP UI resource) | Inside M365 Copilot / Outlook calendar (reconcile) | calendar widget |

The reconcile payoff line is *"this is the same control I use inside the app, and it came to me."* That only lands if the two are visually indistinguishable. This document is the contract: same tokens, same grid, same data shape. Build to it exactly; if a token changes, it changes here first and both surfaces follow.

---

## 1. Data shape (the shared model)

Both surfaces consume the **same entry list** and fold it into a project × weekday matrix. This mirrors the `get_week_time_entries` MCP tool output so the in-app fetch (WebAPI) and the Copilot-side render converge.

```ts
interface WeekData {
  weekStart: string;   // "YYYY-MM-DD", Monday
  weekEnd:   string;   // "YYYY-MM-DD", Sunday
  entries:   TimeEntry[];
}

interface TimeEntry {
  timeentryid: string;
  projectid: string;
  projectName: string;        // leaf project name, e.g. "Data migration"
  projectCategory: number;    // option-set value, see §4
  projectCategoryName: string;
  projectPath?: string;       // top-level ancestor, e.g. "Contoso" (hierarchy prefix)
  description: string;
  date: string;               // "YYYY-MM-DD"
  duration: number;           // hours (decimal)
}
```

**Folding rule (identical on both surfaces):**

| Step | Rule |
| --- | --- |
| Row key | `projectid` (one row per project) |
| Column index | `(new Date(date).getDay() + 6) % 7` → Mon = 0 … Sun = 6 |
| Cell value | `sum(duration)` for that project on that weekday |
| Row order | by `projectPath` then `projectName`, ascending |
| Row accent | category color from `projectCategory` (§4) |
| Row total | sum across the 7 days |
| Column total | sum across all projects for that day |

Empty cells render blank (not `0`). Hours format: integers plain (`4`), decimals trimmed (`1.5`, `2.25`).

### 1.1 Calendar-reconcile contract

In reconcile the agent reconciles the user's Outlook calendar into the week. Mapping a calendar event to a leaf project is the **intelligence being demoed**, so the agent (declarative agent / MCP tool) **owns the mapping**. The widget is a pure renderer — same division of labor as log-time (agent acts, surface renders). This keeps both surfaces "the same control doing opposite moves."

The reconcile turn returns `proposedEntries[]`, **already mapped**, same shape as `TimeEntry` plus calendar provenance:

```ts
interface ProposedEntry extends TimeEntry {  // timeentryid empty until committed
  source: "calendar";
  sourceEventId?: string;   // Graph event id (idempotency)
  sourceSubject?: string;   // event subject, for the reconcile bar
}
```

**Render:** proposed entries fold into the same matrix but paint as **proposed** cells — identical token to the PCF staged state (§6): category-tinted pill + 1.5px dashed `#0f6cbd` ring + faint `rgba(15,108,189,.07)` fill + the arrival pulse. A reconcile bar summarizes (*"Reconciled N events → Xh across M projects"*) and **Confirm** commits them via mainstream create; after commit they render as normal cells.

**Ownership (no double-map):** the **tool/DA returns `proposedEntries` pre-mapped**; the widget does **not** keyword-map. A client-side keyword mapper (raw `calendarEvents[]` → project) is a **fallback only**, behind a flag, for offline/dev render when no agent is wired. Never run both. Rationale: (1) the event→project reasoning is the demoed value — hiding it in widget JS undercuts the story; (2) keeps both surfaces pure renderers; (3) deterministic for a live demo (script the tool output rather than hope a client matcher resolves drifting calendar data).

---

## 2. Design tokens

### Color — neutrals & surface
| Token | Hex | Use |
| --- | --- | --- |
| `surface` | `#ffffff` | Card background |
| `surface-alt` | `#faf9f8` | Header row, weekend columns |
| `surface-zebra` | `#fbfbfa` | Alternating row |
| `border-subtle` | `#edebe9` | Grid lines |
| `border-default` | `#e1dfdd` | Card edge, inputs |
| `text-primary` | `#242424` | Hours, project leaf |
| `text-secondary` | `#616161` | Meta, hierarchy prefix |
| `text-tertiary` | `#8a8886` | Day-of-month subscripts |
| `row-hover` | `#f3f2f1` | Row hover |

### Color — accents
| Token | Hex | Use |
| --- | --- | --- |
| `today-tint` | `#eff6fc` | Today column fill |
| `today-rule` | `#0f6cbd` | Today header underline (2px) |
| `yesterday-rule` | `#f7630c` | Yesterday column bottom accent (3px). Ties to the log-time "yesterday" target. |
| `copilot-grad` | `linear-gradient(90deg,#f3f9ff,#faf5ff)` | Prompt bar background |
| `copilot-primary` | `#0f6cbd` | Ask Copilot button, focus ring |

### Type — `"Segoe UI", -apple-system, BlinkMacSystemFont, Roboto, sans-serif`
| Role | Size / weight | Notes |
| --- | --- | --- |
| Card title | 16 / 600 | "Weekly timesheet" |
| Meta / week range | 12 / 400 | `text-secondary` |
| Column header | 12 / 600 | uppercase, letter-spacing .02em |
| Day-of-month subscript | 11 / 400 | `text-tertiary` |
| Project leaf | 13 / 600 | `text-primary` |
| Hierarchy prefix | 11 / 500 | `text-secondary`, e.g. "Contoso ›" |
| Cell hours | 13 / 500 | `font-variant-numeric: tabular-nums` |
| Totals | 13 / 700 | tabular-nums |
| Category / status chip | 11 / 600 | |

### Spacing & shape
| Token | Value |
| --- | --- |
| `card-radius` | 8px |
| `card-shadow` | `0 1px 2px rgba(0,0,0,.06), 0 2px 8px rgba(0,0,0,.04)` |
| `card-padding` | 16px |
| `cell-padding` | 8px 10px |
| `row-height` | 40px |
| `header-height` | 36px |
| `accent-bar` | 3px (category color, left of project cell) |
| `grid-line` | 1px solid `border-subtle` |

---

## 3. Layout & grid

Columns, left to right:

```
[ Project ] [ Mon ] [ Tue ] [ Wed ] [ Thu ] [ Fri ] [ Sat ] [ Sun ] [ Total ]
```

| Column | Width | Align | Sticky |
| --- | --- | --- | --- |
| Project | min 240px, flex | left | **left (sticky)** |
| Mon–Sun | 64px each | center | — |
| Total | 72px | center | right |

- **Header row is sticky** (top); **Project column is sticky** (left) so both scroll-anchor in narrow surfaces.
- **Weekend columns** (Sat/Sun) use `surface-alt` fill to de-emphasize.
- **Today column** uses `today-tint` + a 2px `today-rule` under its header.
- **Yesterday column** carries a 3px `yesterday-rule` bottom accent (the log-time target day).
- Horizontal scroll only below ~720px; never wrap cells.

**Footer (two rows):**
1. **Daily totals** — sum per day + grand total, with capacity coloring (§4).
2. **Billable split** — `Billable Nh · Non-billable Mh` derived from category (Standard = billable; Invest/Internal/Absence = non-billable). Right-aligned, `text-secondary`.

---

## 4. Status & category palettes

### Project category → row accent + cell pill tint
| Value | Name | Accent hex | Cell pill (12% tint) | Billable |
| --- | --- | --- | --- | --- |
| 100000000 | Standard | `#107C10` | `rgba(16,124,16,.12)` | yes |
| 100000001 | Invest | `#0078D4` | `rgba(0,120,212,.12)` | no |
| 100000002 | Internal | `#8764B8` | `rgba(135,100,184,.12)` | no |
| 100000003 | Absence | `#A0A0A0` | `rgba(160,160,160,.16)` | no |

Each project row shows: a 3px **accent bar** in the category color + a small **category chip** (filled with the pill tint, text in the accent color).

A filled day cell renders its hours inside a **pill** using the row's category tint. This is what makes the grid read as color-coded and dense without being loud.

### Time-entry status → corner dot (optional, top-right of cell)
| Value | Name | Dot hex |
| --- | --- | --- |
| 100000000 | Draft | `#A0A0A0` |
| 100000001 | Submitted | `#0078D4` |
| 100000002 | Approved | `#107C10` |
| 100000003 | Invoiced | `#8764B8` |

Status dots are **optional polish**; if a cell aggregates mixed statuses, omit the dot. Color-coding priority is **category** (rows/cells); status is a secondary signal.

### Daily-total capacity coloring (target = 8h/day)
| Condition | Color |
| --- | --- |
| `< 8h` (under) | `text-secondary` `#616161` |
| `= 8h` (±0.25 tolerance, full) | `#107C10` |
| `> 8h` (over) | `#B86A00` (amber) |

---

## 5. Component anatomy

```
┌─ card (surface, radius 8, shadow) ───────────────────────────────────┐
│  Weekly timesheet            ‹  Jun 15 – Jun 21  ›   [Today]          │  header
│  Billable 18h · Total 20h                                            │  meta
│  ┌─ prompt bar (copilot-grad) ─────────────────────────────────────┐ │
│  │ ✨  Ask Copilot to log time…                      [Ask Copilot] │ │  log-time inline action
│  └─────────────────────────────────────────────────────────────────┘ │
│  ┌─────────┬────┬────┬────┬────┬────┬────┬────┬───────┐               │
│  │ Project │Mon │Tue │Wed │Thu │Fri │Sat │Sun │ Total │               │  sticky header
│  ├─────────┼────┼────┼────┼────┼────┼────┼────┼───────┤               │
│  │▎Contoso›│ 4  │ 4  │    │    │    │    │    │   8   │               │  accent bar + pill cells
│  │  Data…  │                                                          │
│  │  [chip] │                                                          │
│  ├─────────┼────┼────┼────┼────┼────┼────┼────┼───────┤               │
│  │  Total  │ 8  │ 8  │ 4  │    │    │    │    │  20   │               │  capacity-colored footer
│  └─────────┴────┴────┴────┴────┴────┴────┴────┴───────┘               │
└──────────────────────────────────────────────────────────────────────┘
```

**Prompt bar** is the log-time inline-action entry point. It is **required on the PCF surface**. On the calendar-widget twin it may be hidden or shown disabled (the calendar context auto-fills instead of prompting). This is the one sanctioned divergence between the two surfaces.

---

## 6. States

| State | Treatment |
| --- | --- |
| Loading | 3–4 skeleton rows, shimmer on cells (`#f3f2f1` → `#edebe9`) |
| Empty week | Centered muted text: "No time logged this week yet." |
| Row hover | `row-hover` background |
| Cell empty | Blank (no `0`, no pill) |
| Over-capacity day | Daily total in amber per §4 |
| **Staged (Copilot-added)** | Entries that arrived since the surface loaded (what Copilot just created) render as **pending**: the hour pill keeps its category tint but gains a **1.5px dashed `#0f6cbd` ring** (`outline-offset: 1px`, weight 700, text `#0f6cbd`) and the cell gets a faint `rgba(15,108,189,.07)` fill. A 3-pulse `box-shadow` glow (1.6s) draws the eye on arrival, then settles. A status line reads *"Copilot staged N entries — review, then Submit to confirm."* |

### Staged-draft → commit (log-time pattern)
In log-time the agent writes the entries via mainstream Agent Mode create; the on-screen control re-queries and flags the new rows as **staged** (above). The user commits with a **Submit** affordance in the control — a mainstream Dataverse update (`esv_status` Draft → Submitted) that fires server validation, business rules, and security, then clears the staged state. This is the supported S1 path: there is **no** API for the agent to push un-persisted preview rows into the control, so "staged" = real Draft rows visually distinguished, not in-memory previews. On the **calendar-widget twin** (reconcile) the staged/commit affordances may be hidden — the calendar context auto-reconciles instead of prompting (same sanctioned divergence as the prompt bar).

---

## 7. Versioning

This spec is authoritative for both surfaces. Spec version **v1.2 (2026-06-19)**. Any visual change lands here first; ping the counterpart surface owner so the twin stays pixel-locked.
