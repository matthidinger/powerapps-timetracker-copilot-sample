# Power Apps Time-Tracking Sample

A complete, migratable sample that shows how to bring AI into an existing
("brownfield") line-of-business app. It is a time-tracking model-driven app, a
set of PCF code components, custom Copilot widgets, a declarative agent, and a
provisioning flow — wired together so the app's own tools (create / edit / view /
reconcile-from-calendar) light up inside Microsoft 365 Copilot.

The theme: *breathe new life into your existing investments* — keep the app you
have and add agentic, in-context AI on top of it.

> 🎥 **Watch the keynote demo** — this sample presented live:
> [youtube.com/watch?v=nOqZhkdYDAQ](https://www.youtube.com/watch?v=nOqZhkdYDAQ&t=1461s).

![Reconcile a week of Outlook meetings into timesheet entries from Copilot — the hero moment](docs/images/copilot-reconcile-calendar.png)

> **Credits.** This sample is inspired by the work of Power Apps MVP
> **Diana Birkelbach** and her posts on building Copilot UI widgets powered by
> Power Apps. See
> ["Inside built-in and custom Copilot UI widgets powered by Power Apps"](https://dianabirkelbach.wordpress.com/2026/05/26/inside-built-in-and-custom-copilot-ui-widgets-powered-by-power-apps/).

A suggested click-through is in [`docs/demo-walkthrough.md`](docs/demo-walkthrough.md).

## Repo layout

| Path | What it is |
|---|---|
| `schema/_auth.ps1` | Dataverse token helper (device-code, cached refresh token) |
| `schema/provision.ps1` | Idempotent schema build (publisher, solution, tables, columns, option sets, relationships) |
| `data/seed-data.ps1` | One-time sample data: 3-level project tree + relative-to-today time entries |
| `controls/weekly-timesheet/` | PCF matrix control — the in-app weekly timesheet (project × day) |
| `controls/weekly-timesheet-grid/` | PCF grid host — staged-edit timesheet with Ask Copilot + Reconcile + Accept changes |
| `controls/budget-risk-grid/` | PCF grid customizer — status-color + budget-risk cell rendering on the project grid |
| `widget/week-view-widget.html` | Hero custom-tool widget — a week-view matrix that renders the agent's reconcile proposals and commits them |
| `widget/beat2-confirm-card.html` | Confirm-card widget for the log-time tool |
| `solution/build-flow.ps1` | Regenerates the "EPPC Demo Setup" cloud flow (Power Automate) — stages a demo week: clears + recreates calendar events and (optionally) seeds Dataverse time entries. Emits the workflow JSON into `solution/flow-src/Workflows/` (its own flow-only solution, separate from `EppcTimeTracker`) |
| `solution/build-flow-solution.ps1` | Packs `solution/flow-src/` into `EppcDemoSetup.zip` (via `pac solution pack`, with a pack→unpack self-test). Import this flow-only solution into any environment |
| `tools/` | Declarative-agent spec + custom-tool specs (log-time, reconcile-from-calendar), output schemas, sample week data |
| `docs/build-the-tools.md` | How to author the MCP custom tools and publish-as-agent |
| `solution/src/` | Unpacked `EppcTimeTracker` solution XML for source control / diffing |
| `solution/flow-src/` | Unpacked flow-only `EppcDemoSetup` solution (the flow + its two connection references) |
| `DESIGN-SPEC.md` | Visual + interaction spec for the widgets and controls |

## Data model

Two tables in the `EppcTimeTracker` solution (publisher prefix `esv`).

- **`esv_project`** — 3-level hierarchy via a self-referential parent lookup
  (client → project → engagement). Columns include name, category, billable.
- **`esv_timeentry`** — date, duration (hours), description, status, lookup to project.

Color-coded option sets:

| Option set | Value | Code | Color |
|---|---|---|---|
| Category | Standard | 100000000 | `#107C10` |
| | Invest | 100000001 | `#0078D4` |
| | Internal | 100000002 | `#8764B8` |
| | Absence | 100000003 | `#A0A0A0` |
| Status | Draft | 100000000 | |
| | Submitted | 100000001 | |
| | Approved | 100000002 | |
| | Invoiced | 100000003 | |

## What ships in the solution (and what you author)

The `EppcTimeTracker` solution carries the migratable pieces: the tables, the
model-driven app, the three PCF controls, and the "EPPC Demo Setup" flow. Import
the solution (or provision from code) and those travel with it.

The **three AI custom tools and their widgets are not in the solution.** Each is an
AI Builder prompt bound to *that* environment's model and Dataverse knowledge source
(environment-specific GUIDs that don't migrate), so you author the three tools once
per environment in the maker portal. It's a ~15-minute, one-time step — and it's the
part the sample is teaching: see
[`docs/build-the-tools.md`](docs/build-the-tools.md).

## What the sample demonstrates

1. The app, as-is — a model-driven app (the brownfield anchor).
2. Copilot inside the app — screen-grounded answers.
3. Agent Mode takes an action — create a record via the app's tools.
4. Create a record from an email — Outlook, form prefill.
5. Calendar → custom week-view widget — reconcile a week of meetings into time
   entries (the hero moment).
6. The reveal — publishing the app's tools is, under the hood, an MCP server.

## See it in action

**Agent Mode logs time inside the app.** Ask in natural language; the app's own
log-time tool stages the entries in a confirm card, and you commit them to the
weekly timesheet.

![Copilot logging time to the weekly timesheet from inside the model-driven app](docs/images/copilot-log-time-in-app.png)

**Create a record from an email.** In Outlook, the agent reads the message and
prefills a new project record — name, client, lead, category, and billable from
the email body — ready to confirm.

![Copilot creating a project record from an Outlook email](docs/images/copilot-create-project-from-email.png)

See the full [demo walkthrough](docs/demo-walkthrough.md) or watch the
[keynote video](https://www.youtube.com/watch?v=nOqZhkdYDAQ&t=1461s).

---

## Provision from scratch (stand the sample up in your own environment)

### 0. Prerequisites

- **.NET SDK 8** — user-scope (`C:\Users\<you>\.dotnet`) or machine-wide
  (`C:\Program Files\dotnet`, typical with Visual Studio) both work.
- **Node.js** (LTS) — required to build the PCF code components under `controls/`.
- **Power Platform CLI (`pac`)**: installed as a dotnet tool.
- `pac` requires `DOTNET_ROOT`. Set it to wherever your .NET SDK lives (run
  `dotnet --list-runtimes` to confirm the path) at the start of every `pac` shell:

  ```powershell
  # User-scope install (typical standalone install)
  $env:DOTNET_ROOT="$env:USERPROFILE\.dotnet"
  $env:Path="$env:USERPROFILE\.dotnet;$env:USERPROFILE\.dotnet\tools;"+$env:Path

  # Machine-wide install (typical with Visual Studio)
  $env:DOTNET_ROOT="$env:ProgramFiles\dotnet"
  $env:Path="$env:ProgramFiles\dotnet;$env:USERPROFILE\.dotnet\tools;"+$env:Path
  ```

- A Power Platform environment you can make and where you can enable preview
  features. Use a Production environment (not Developer) if you want to **share**
  the app with a team.
- **Premium connectors.** The demo-setup flow uses the **Office 365 Outlook** and
  **Microsoft Dataverse** connectors, which require Power Automate premium. A
  developer/trial plan covers this for testing; check seat licensing before rolling
  it out to a team. Everything else (the app, PCF controls, MCP tools) runs on the
  base Dataverse license.

### 1. Auth + select the environment

```powershell
pac auth create --name MyDemo                 # device-code, interactive
pac org select --environment https://<your-env>.crm.dynamics.com/
```

The PowerShell scripts authenticate separately (device-code, cached refresh
token under `.secrets/`, gitignored). The first run of any script prints a
device code to enter at microsoft.com/devicelogin; later runs are silent.

> The scripts take `-EnvUrl` as a required parameter — pass your own env URL to
> every script. `schema/_auth.ps1` resolves the tenant from the
> `DATAVERSE_TENANT_ID` environment variable and otherwise uses the multi-tenant
> `organizations` authority, so it works in any tenant out of the box.

### 2. Schema

```powershell
cd schema; .\provision.ps1 -EnvUrl https://<your-env>.crm.dynamics.com/
```

`provision.ps1` is idempotent and re-runnable: it creates the publisher,
solution, tables, columns, option sets, and relationships from code.

> Prebuilt solution `.zip`s are intentionally **not** shipped — an exported
> solution embeds environment-specific configuration (for example the MCP server
> URL). Build the schema from code, do the portal steps below, then **export your
> own** managed solution if you want to migrate it to other environments.

### 3. Sample data (one-time bootstrap)

```powershell
cd ..\data; .\seed-data.ps1 -EnvUrl https://<your-env>.crm.dynamics.com/
```

Seeds the project tree (3 levels) and time entries. Dates are relative to today:
prior weeks fully logged, current week partly logged. The remaining days are the
gaps the calendar-reconcile fills. Projects are data rows (not schema), so this
seed runs once per environment to create the tree the agent tools bind to by
`esv_code`.

### 4. Build and push the PCF controls

The three code components under `controls/` (the weekly-timesheet matrix, its
dataset grid host, and the budget-risk grid customizer) must be built and pushed
into the environment before the app can render them. From the repo root, build
and push each one (each `pac pcf push` lands the control in a temporary
`PowerAppsTools_esv` solution — that's expected):

```powershell
foreach ($c in 'weekly-timesheet','weekly-timesheet-grid','budget-risk-grid') {
  Push-Location "controls\$c"
  npm ci
  npm run build
  pac pcf push --publisher-prefix esv
  Pop-Location
}
```

You bind the pushed controls to the app in the portal (Portal phase step 2 below).

### 5. Deploy the demo-setup flow

The "EPPC Demo Setup" cloud flow ships as its **own** solution (`EppcDemoSetup`),
separate from the app solution. That's deliberate: the full `EppcTimeTracker`
solution carries an environment-specific MCP server reference that blocks import
into a fresh environment, whereas the flow-only solution imports anywhere. Build
and import it:

```powershell
.\solution\build-flow-solution.ps1        # emits solution\EppcDemoSetup.zip
pac solution import --path solution\EppcDemoSetup.zip --activate-plugins
```

After import, open the flow in Power Automate, bind its two connection references
(`esv_demosetupoutlook` → your Office 365 Outlook connection,
`esv_demosetupdataverse` → your Microsoft Dataverse connection), then **turn on**
the flow.

---

## Portal phase (GUI — must be done in the maker portal)

These steps cannot be scripted. Do them in `make.preview.powerapps.com` with the
target environment selected.

1. **Enable preview / Copilot settings** for the environment.
2. **Build the model-driven app**: New app (modern designer) → add `esv_project`
   and `esv_timeentry` → Save → Publish.
   - **Bind the PCF controls** you pushed in step 4 to the app:
     - On the `esv_timeentry` table, set the **Weekly Timesheet** (or **Weekly
       Timesheet Grid**) control as a custom control on the main form / view so
       the timesheet matrix renders in-app.
     - On the `esv_project` table's grid/view, add the **Budget Risk Grid
       Customizer** control so status pills and budget-risk cells render.
   - **Add the app to the `EppcTimeTracker` solution** so it migrates with
     everything else, then re-export (below). An app left outside the solution
     will not travel.
3. **Set up MCP** on the app (MCP pane). This is the "publishing = MCP server"
   reveal.
4. **Author the custom tools** (`docs/build-the-tools.md`): the log-time tool and
   the `reconcile_from_calendar` tool, plus the custom week-view widget
   (`widget/week-view-widget.html`). The reconcile tool returns pre-mapped
   `proposedEntries[]` (the Graph calendar read and the meeting→project mapping
   happen server-side, so the demo never depends on an on-stage LLM mapping). The
   widget renders them as the DESIGN-SPEC staged state and commits on Confirm.
5. **Publish**, then **download** the declarative-agent package from the MCP pane.
6. **Customize the agent** per `tools/declarative-agent.md` (name, description,
   instructions, conversation starters).
7. **Upload** via Teams (Manage your apps → Upload an app) or the M365 admin
   center. Set as default agent if desired.

### Re-export after portal changes

After adding the app/tools in the portal, export so source control stays current:

```powershell
$out="solution"
pac solution export --name EppcTimeTracker --path "$out\EppcTimeTracker.zip" --managed false --overwrite
pac solution export --name EppcTimeTracker --path "$out\EppcTimeTracker_managed.zip" --managed true --overwrite
pac solution unpack --zipfile "$out\EppcTimeTracker.zip" --folder "$out\src" --packagetype Unmanaged --allowDelete
```

> The demo-setup flow is intentionally **not** part of `EppcTimeTracker` — it has
> its own `EppcDemoSetup` solution (`solution/flow-src`, rebuilt by
> `build-flow.ps1` + `build-flow-solution.ps1`). Keep the flow out of the
> `EppcTimeTracker` solution in your source environment so this re-export doesn't
> pull it back in.

---

## Demo reset

The repo separates one-time bootstrap from per-run reset:

- **One-time (per environment):** `data\seed-data.ps1` creates the project tree
  and history. The "EPPC Demo Setup" flow ships as its **own** flow-only solution
  (`EppcDemoSetup`) — build + import it via `.\solution\build-flow-solution.ps1`
  (see step 5 above); bind its Outlook + Dataverse
  connections once and turn it on.
- **Per run:** trigger the "EPPC Demo Setup" flow. It clears and recreates the
  week's calendar events (Mon→today) in the runner's own calendar and (optionally,
  premium) reseeds the week's draft time entries — staging the "before" state in a
  single click. Re-running is safe (idempotent: it deletes the demo set first).
  - **Time zone:** the flow takes an optional `timeZone` input so 9–5 events land
    in your local time. Leave it blank for Pacific; pick another zone from the
    dropdown when you're presenting elsewhere.

> Connection-reference note: a solution-aware flow that uses connection
> references has a single, environment-wide binding. If multiple people need to
> run it against their own calendars, each should **clone (save-as)** the flow and
> bind their own connections, rather than sharing one copy as co-owners (which
> rebinds the shared connection for everyone).

Suggested staging prompts are in `docs/demo-prompts.txt`.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `You must install or update .NET to run this application` (pac) | Set `DOTNET_ROOT` to your .NET SDK path + PATH (see Prerequisites); run `dotnet --list-runtimes` to find it. Each new shell is a fresh process. |
| Unresolved reference `esv_ESVTimeTracker_MCPServer` when importing a solution | You're importing the full `EppcTimeTracker` `.zip`, which carries an environment-specific MCP server. Provision from code instead (schema + data + PCF push + the flow-only `EppcDemoSetup.zip`), then add the app + tools in the portal. |
| Device code prompt on every run | The cached refresh token is missing/expired. Re-auth once; it re-caches to `.secrets/`. |
| `$host` errors in custom scripts | `$host` is reserved in PowerShell; the scripts use `$envHost`. |
| OData filter fails on project names with `&` | Filter values are URL-encoded via `[Uri]::EscapeDataString`. Keep that if editing queries. |
| pac can't create tables | Expected. Schema goes through the Web API (EntityDefinitions/Attributes/RelationshipDefinitions); pac handles auth, solution export/import, and app publish. |

## Acknowledgements

Inspired by the Copilot-widget work of Power Apps MVP **Diana Birkelbach**
([blog](https://dianabirkelbach.wordpress.com/)). The project data (clients,
engagements) is fictional.

## License

[MIT](LICENSE).
