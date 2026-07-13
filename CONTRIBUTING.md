# Contributing

Thanks for your interest in improving this sample. It's a teaching artifact — a
brownfield Power Platform time-tracking app with AI tooling layered on top — so
the bar for contributions is *clarity*: changes should make the sample easier to
understand, stand up, and adapt, without breaking the wiring that makes it work.

Please also read [`AGENTS.md`](AGENTS.md) for the repo's conventions and
[`README.md`](README.md) for how the pieces fit together.

## Ground rules

- **Keep identifiers as-is.** The publisher prefix `esv`, the table names, the
  `EppcTimeTracker` solution, and the `EppcDemoSetup` flow are wired throughout
  the schema, controls, tools, and flow. Renaming any of them means
  re-provisioning the environment. **Genericize prose, not code.**
- **Never commit secrets.** Auth tokens and refresh tokens live under `.secrets/`
  (gitignored). Don't add credentials, environment URLs you don't own, tenant
  IDs, or connection details to tracked files.
- **Keep changes surgical.** Small, focused pull requests are far easier to review
  than sweeping refactors. If you're changing behavior, say why in the PR.

## Development setup

This repo is developed on Windows with PowerShell. You'll need:

- **.NET SDK 8** (user-scope at `C:\Users\<you>\.dotnet` or machine-wide at
  `C:\Program Files\dotnet` — both work).
- **Power Platform CLI (`pac`)**, installed as a dotnet tool. `pac` needs
  `DOTNET_ROOT` set to your .NET SDK path per shell (run
  `dotnet --list-runtimes` to confirm the path):

  ```powershell
  # User-scope install
  $env:DOTNET_ROOT="$env:USERPROFILE\.dotnet"
  $env:Path="$env:USERPROFILE\.dotnet;$env:USERPROFILE\.dotnet\tools;"+$env:Path

  # Machine-wide install (e.g. via Visual Studio)
  $env:DOTNET_ROOT="$env:ProgramFiles\dotnet"
  $env:Path="$env:ProgramFiles\dotnet;$env:USERPROFILE\.dotnet\tools;"+$env:Path
  ```

- **Node.js** (LTS) for building the PCF code components under `controls/`.
- A Power Platform environment you can make in, if you want to test end to end.

## Verifying your change

Match the verification to what you touched:

- **PCF controls (`controls/`):** `npm ci && npm run build` in the control folder.
- **Flow (`solution/build-flow.ps1`):** re-run it; the workflow JSON in
  `solution/src/Workflows/` should regenerate cleanly.
- **Schema / data (`schema/`, `data/`):** `provision.ps1` and `seed-data.ps1` are
  idempotent — re-running them against your own env (`-EnvUrl`) is safe.
- **Solution XML (`solution/src/`):** confirm it still packs:

  ```powershell
  pac solution pack --zipfile out.zip --folder solution/src --packagetype Unmanaged
  ```

- **Docs / specs (`docs/`, `tools/`):** no build needed, but keep them consistent
  with the code they describe.

## Pull requests

1. Fork and branch from `main`.
2. Make your change, with a clear commit message explaining the *why*.
3. Run the relevant verification above.
4. Open a PR describing what changed and how you tested it. Screenshots help for
   UI/control changes.

## Reporting bugs and ideas

Open a [GitHub issue](../../issues). For anything security-sensitive, follow
[`SECURITY.md`](SECURITY.md) instead of filing a public issue.

By contributing, you agree that your contributions are licensed under the repo's
[MIT License](LICENSE).
