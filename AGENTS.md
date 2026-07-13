# Working in this repo

A Power Platform time-tracking sample: a model-driven app, PCF controls, Copilot
widgets, a declarative agent, and a demo-setup flow. Start with the
[README](README.md); author the Copilot tools with
[docs/build-the-tools.md](docs/build-the-tools.md).

## Layout

- `schema/`, `data/` — PowerShell to provision tables and seed sample data (idempotent; pass `-EnvUrl`).
- `controls/` — PCF code components (timesheet matrix, grid host, budget-risk grid).
- `widget/` — HTML widgets pasted into the custom tools.
- `tools/` — declarative-agent + custom-tool specs and sample week data.
- `solution/build-flow.ps1` — regenerates the demo-setup cloud flow (`EppcDemoSetup`) into
  `solution/src/Workflows/`, so it ships inside the one `EppcTimeTracker` solution.
- `solution/build-flow-solution.ps1` — builds a flow-only solution zip (`EppcDemoSetup.zip`)
  for fresh environments where the full solution can't be imported (MCP server reference).
- `solution/src/` — unpacked solution XML for diffing (entities, controls, app, MCP server, flow).

## Conventions

- **Keep identifiers as-is.** Publisher prefix `esv`, table names, the
  `EppcTimeTracker` solution, and the `EppcDemoSetup` flow are wired throughout —
  renaming means re-provisioning. Genericize prose, not code.
- PowerShell scripts use `$envHost` (not the reserved `$host`) and URL-encode OData
  filters via `[Uri]::EscapeDataString`.
- `pac` needs `DOTNET_ROOT` set per shell (see README prerequisites).
- Don't commit secrets; `.secrets/` is gitignored.

## Verify

- Flow: `.\solution\build-flow.ps1` should regenerate the workflow JSON in `solution/src/Workflows/` cleanly.
- Schema/data: re-run `provision.ps1` / `seed-data.ps1` — both are safe to repeat.
