# Demo walkthrough

A suggested click-through that shows the sample's capabilities end to end. It
assumes you have provisioned the environment (see the README's *Provision from
scratch*) and staged a demo week (run the `EppcDemoSetup` flow, or re-run
`data/seed-data.ps1`).

The narrative is simple: **start with the app you already have, then add agentic
AI on top of it without rebuilding anything.**

## Before you start

- The model-driven app is open in a browser tab.
- A week of data is staged: prior days logged, the current week partly logged,
  with a few days left open (the gaps the calendar reconcile will fill).
- A test email with clear project + duration + date cues is sitting in Outlook
  (for the create-from-email step).
- Optional staging prompts are in `docs/demo-prompts.txt`.

## The walkthrough

### 1. The app, as-is

Open the model-driven Time Tracking app. Show the project grid and the weekly
timesheet. This is an ordinary line-of-business app — the brownfield anchor.
Nothing AI yet.

### 2. Copilot inside the app

Open Copilot in the app and ask a screen-grounded question, e.g.
*"What did I log this week, and where am I under target?"* Copilot answers from
what's on screen — no new UI, no data export.

### 3. Agent Mode takes an action

Ask the agent to create a record, e.g.
*"Log 4 hours to the Contoso migration project for yesterday."* The agent calls
the app's own create tool and writes a real Dataverse row. Show the new entry
appear in the timesheet.

### 4. Create a record from an email

In Outlook, open the staged email and ask the agent to
*"Create a time entry from this email — fill the description, date, duration, and
project from the content."* The form prefills from the email body. Confirm to
commit.

### 5. Calendar → week-view widget

In the weekly timesheet grid, choose **Ask Copilot** and ask it to
*"Reconcile my time for this week from my calendar."* The
`reconcile_from_calendar` tool reads the calendar server-side, maps each meeting
to the right project, and returns pre-summed proposals. The week-view widget
renders them as **staged** entries (dashed ring + tinted fill). Review, then
**Confirm** to commit them as real time entries. The open days fill in; the week
is reconciled.

> Why it's robust on stage: the calendar read and the meeting→project mapping
> happen in the tool (server-side), so the live moment never depends on an LLM
> mapping meetings correctly in front of an audience.

### 6. The reveal

Show the MCP pane on the app. The tools you just used in Copilot and Outlook are
exposed through an MCP server that the platform generated when you published the
app. The "AI layer" was the app's own tools all along — publishing the app
published the agent surface.

## Reset between runs

- **Per run:** trigger the `EppcDemoSetup` flow — it clears and recreates the
  week's calendar events (Mon→today) and reseeds the draft time entries, staging
  the "before" state again. Re-running is safe.
- **Full reseed (rare):** re-run `data/seed-data.ps1` to rebuild the project tree
  and history from scratch.
