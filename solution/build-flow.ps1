# Regenerates the EppcDemoSetup workflow JSON in its own flow-only solution (EppcDemoSetup): one
# manual-trigger cloud flow that creates the reconcile demo CALENDAR (Office 365 Outlook, STANDARD
# connector) and (optionally) seeds Dataverse time entries. The flow is NOT part of the app solution
# (EppcTimeTracker); it lives in solution/flow-src and ships as a separate EppcDemoSetup.zip so it can
# be deployed into fresh environments that can't import the full app solution. This script only emits
# the workflow .json into solution/flow-src/Workflows; the connection references, root component, and
# metadata are committed in solution/flow-src (run `.\solution\build-flow-solution.ps1` to repackage
# EppcDemoSetup.zip).
# Data-driven: an events array, filtered to Mon..today, created in the runner's default
# calendar. Dynamic to "today" (UTC) so the demo week math doesn't roll back a day when run
# in the morning from a tz ahead of US time. Dataverse seeding lives in the PCF, not here.
#
# Param names verified by a designer round-trip export:
#   calendar param = "table" (bound to first(Get calendars) -> the runner's default cal)
#   body fields    = item/subject, item/start, item/end, item/timeZone (lowercase)
#   timeZone value = friendly Windows display name, not "Pacific Standard Time"; supplied by the
#     manual-trigger "timeZone" input (defaults to Pacific). Pass e.g. "(UTC+01:00) Brussels,
#     Copenhagen, Madrid, Paris" to tag events 9-5 when presenting in another time zone.
#
# Idempotent delete-first (so re-running never duplicates events): before creating, the flow
# reads this week's calendar, keeps ONLY events whose subject exactly matches our demo set
# (Demo_subjects), and deletes those. Scoping by exact subject means it can never touch a
# user's real meetings. The create chain runs after delete with Succeeded/Failed/Skipped, so
# if the get/delete connector params ever drift, create still runs (worst case = today's
# behavior, never data loss). Param names confirmed by a designer Peek-code round-trip:
#   Get calendar view of events (V3) "GetEventsCalendarViewV3" = calendarId / startDateTimeUtc
#     / endDateTimeUtc (UTC date-times)
#   Delete event (V2) "CalendarDeleteItem_V2" = calendar / event
#     (operationId is suffix-versioned like CalendarGetTables_V2, NOT prefix "V2...";
#      param names are calendar/event, NOT table/id. Confirmed by designer Peek round-trip.)
# Get and delete both bind the calendar to first(Get_calendars), so they target the SAME
# calendar -- the event ids the get returns are the ones the delete removes.
$ErrorActionPreference = 'Stop'
$root  = $PSScriptRoot
$src   = Join-Path $root 'flow-src'
$wfDir = Join-Path $src 'Workflows'
$wfGuid = '8f3a1c20-7b44-4e91-9c2a-1a2b3c4d5e6f'   # same GUID -> updates the existing flow
$wfFile = "EppcDemoSetup-$wfGuid.json"
$version = '1.0.0.16'
# Premium Dataverse seed half. $true = the flow also seeds esv_timeentries (Mon->today) so a single
# run stages calendar + timesheet (needs the Microsoft Dataverse connector = PREMIUM). $false =
# calendar-only (the no-premium fallback: seed the timesheet via the PCF "Populate demo data"
# button instead). The Dataverse action param shapes below are DESIGNER-VERIFY (unlike the Outlook
# half they have NOT been round-tripped) — import + validate before relying on them in the demo.
$IncludeDataverseSeed = $true

# emit only the workflow json into the solution; never wipe solution/src (it holds the whole solution)
New-Item -ItemType Directory -Force -Path $wfDir | Out-Null

# ── the dataset: a LIGHT, realistic meeting load (3-4/weekday, Mon(0)..Fri(4)). Short billable
#    client meetings (0.5-1h) spaced out with 1:1s / internal syncs / Zava pitch / lunch -- NOT a
#    fully-loaded wall of blocks. Outlook only carries the non-focus MEETINGS; the focus/billable
#    hours live in the Dataverse pre-seed, so the calendar stays sparse on purpose. Rules baked in:
#    all meetings 09:00-17:00 (9-5 business hours), 12:00-13:00 left free for lunch (except Thu
#    "Team lunch" at noon), daily standup fixed at 09:00. Times are tagged in CENTRAL time because
#    the demo mailbox renders its calendar in Central (UTC-6/CDT) — tagging Central makes
#    the authored 9-5 wall-clock display as 9-5 in the demo (Pacific-tagged events landed +2h). The FULL
#    week is created (no today-clamp); every event is Busy (lunch = Free). Subjects lead with project
#    context so the audience maps cal->column at a glance.
$flow = @'
{
  "schemaVersion": "1.0.0.0",
  "properties": {
    "connectionReferences": {
      "shared_office365": {
        "runtimeSource": "embedded",
        "connection": { "connectionReferenceLogicalName": "esv_demosetupoutlook" },
        "api": { "name": "shared_office365" }
      }/*DV_CONNREF*/
    },
    "definition": {
      "$schema": "https://schema.management.azure.com/providers/Microsoft.Logic/schemas/2016-06-01/workflowdefinition.json#",
      "contentVersion": "1.0.0.0",
      "parameters": {
        "$connections": { "defaultValue": {}, "type": "Object" },
        "$authentication": { "defaultValue": {}, "type": "SecureObject" }
      },
      "triggers": {
        "manual": { "type": "Request", "kind": "Button", "inputs": { "schema": { "type": "object", "properties": { "timeZone": { "type": "string", "title": "Time zone (leave blank for Pacific)", "enum": [ /*TZ_ENUM*/ ] } } } } }
      },
      "actions": {
        "Get_calendars": {
          "runAfter": {},
          "type": "OpenApiConnection",
          "inputs": {
            "host": { "connectionName": "shared_office365", "operationId": "CalendarGetTables_V2", "apiId": "/providers/Microsoft.PowerApps/apis/shared_office365" },
            "parameters": {},
            "authentication": "@parameters('$authentication')"
          }
        },
        "Compute_dow": {
          "runAfter": { "Get_calendars": [ "Succeeded" ] },
          "type": "Compose",
          "inputs": "@dayOfWeek(utcNow())"
        },
        "Compute_monday_offset": {
          "runAfter": { "Compute_dow": [ "Succeeded" ] },
          "type": "Compose",
          "inputs": "@if(equals(outputs('Compute_dow'),0),6,sub(outputs('Compute_dow'),1))"
        },
        "Compute_monday": {
          "runAfter": { "Compute_monday_offset": [ "Succeeded" ] },
          "type": "Compose",
          "inputs": "@addDays(utcNow(),mul(-1,outputs('Compute_monday_offset')),'yyyy-MM-dd')"
        },
        "Compute_today_offset": {
          "runAfter": { "Compute_monday": [ "Succeeded" ] },
          "type": "Compose",
          "inputs": "@if(equals(outputs('Compute_dow'),0),4,if(greater(outputs('Compute_dow'),5),4,sub(outputs('Compute_dow'),1)))"
        },
        "Demo_subjects": {
          "runAfter": { "Compute_today_offset": [ "Succeeded" ] },
          "type": "Compose",
          "inputs": [
            "Daily standup - Contoso ERP",
            "Contoso ERP - requirements workshop",
            "Fabrikam Field Service - process mapping",
            "Contoso Analytics - KPI modeling",
            "Contoso ERP - ETL build",
            "Fabrikam Field Service - config session",
            "Contoso Analytics - report build",
            "Contoso ERP - cutover rehearsal",
            "Contoso ERP - data validation",
            "Fabrikam Field Service - booking rules",
            "Contoso ERP - reconciliation review",
            "Contoso Analytics - UAT feedback",
            "Fabrikam Field Service - go-live checklist",
            "Contoso ERP - hypercare triage",
            "Contoso ERP - go-live checklist",
            "Contoso Analytics - exec readout",
            "Weekly 1:1 - Sofia",
            "Weekly 1:1 - David",
            "Weekly 1:1 - Priya",
            "Weekly 1:1 - Marcus",
            "Weekly 1:1 - Elena",
            "Zava pitch",
            "Internal - delivery sync",
            "Team lunch",
            "Sales pipeline review"
          ]
        },
        "Get_existing_events": {
          "runAfter": { "Demo_subjects": [ "Succeeded" ] },
          "type": "OpenApiConnection",
          "inputs": {
            "host": { "connectionName": "shared_office365", "operationId": "GetEventsCalendarViewV3", "apiId": "/providers/Microsoft.PowerApps/apis/shared_office365" },
            "parameters": {
              "calendarId": "@{first(body('Get_calendars')?['value'])?['id']}",
              "startDateTimeUtc": "@{concat(outputs('Compute_monday'),'T00:00:00')}",
              "endDateTimeUtc": "@{concat(addDays(outputs('Compute_monday'),7,'yyyy-MM-dd'),'T00:00:00')}"
            },
            "authentication": "@parameters('$authentication')"
          }
        },
        "Filter_existing": {
          "runAfter": { "Get_existing_events": [ "Succeeded" ] },
          "type": "Query",
          "inputs": {
            "from": "@body('Get_existing_events')?['value']",
            "where": "@contains(outputs('Demo_subjects'),item()?['subject'])"
          }
        },
        "Delete_existing": {
          "runAfter": { "Filter_existing": [ "Succeeded" ] },
          "type": "Foreach",
          "foreach": "@body('Filter_existing')",
          "actions": {
            "Delete_event": {
              "runAfter": {},
              "type": "OpenApiConnection",
              "inputs": {
                "host": { "connectionName": "shared_office365", "operationId": "CalendarDeleteItem_V2", "apiId": "/providers/Microsoft.PowerApps/apis/shared_office365" },
                "parameters": {
                  "calendar": "@{first(body('Get_calendars')?['value'])?['id']}",
                  "event": "@{items('Delete_existing')?['id']}"
                },
                "authentication": "@parameters('$authentication')"
              }
            }
          }
        },
        "Build_events": {
          "runAfter": { "Delete_existing": [ "Succeeded", "Failed", "Skipped" ] },
          "type": "Compose",
          "inputs": [
            { "d": 0, "subject": "Daily standup - Contoso ERP",              "sc": "09:00:00", "ec": "09:30:00", "sa": "Busy", "cat": "Green category" },
            { "d": 0, "subject": "Contoso ERP - requirements workshop",      "sc": "10:00:00", "ec": "11:00:00", "sa": "Busy", "cat": "Blue category" },
            { "d": 0, "subject": "Fabrikam Field Service - process mapping",  "sc": "13:30:00", "ec": "14:30:00", "sa": "Busy", "cat": "Orange category" },
            { "d": 0, "subject": "Weekly 1:1 - Sofia",                       "sc": "15:30:00", "ec": "16:00:00", "sa": "Busy", "cat": "Yellow category" },
            { "d": 1, "subject": "Daily standup - Contoso ERP",              "sc": "09:00:00", "ec": "09:30:00", "sa": "Busy", "cat": "Green category" },
            { "d": 1, "subject": "Contoso ERP - ETL build",                  "sc": "11:00:00", "ec": "12:00:00", "sa": "Busy", "cat": "Blue category" },
            { "d": 1, "subject": "Fabrikam Field Service - config session",   "sc": "13:30:00", "ec": "14:30:00", "sa": "Busy", "cat": "Orange category" },
            { "d": 1, "subject": "Weekly 1:1 - David",                       "sc": "14:30:00", "ec": "15:00:00", "sa": "Busy", "cat": "Yellow category" },
            { "d": 1, "subject": "Zava pitch",                               "sc": "16:00:00", "ec": "16:30:00", "sa": "Busy", "cat": "Red category" },
            { "d": 2, "subject": "Daily standup - Contoso ERP",              "sc": "09:00:00", "ec": "09:30:00", "sa": "Busy", "cat": "Green category" },
            { "d": 2, "subject": "Contoso ERP - cutover rehearsal",          "sc": "10:00:00", "ec": "11:00:00", "sa": "Busy", "cat": "Blue category" },
            { "d": 2, "subject": "Weekly 1:1 - Priya",                       "sc": "11:00:00", "ec": "11:30:00", "sa": "Busy", "cat": "Yellow category" },
            { "d": 2, "subject": "Fabrikam Field Service - booking rules",   "sc": "13:00:00", "ec": "14:00:00", "sa": "Busy", "cat": "Orange category" },
            { "d": 2, "subject": "Internal - delivery sync",                "sc": "15:00:00", "ec": "15:30:00", "sa": "Busy", "cat": "Green category" },
            { "d": 3, "subject": "Daily standup - Contoso ERP",              "sc": "09:00:00", "ec": "09:30:00", "sa": "Busy", "cat": "Green category" },
            { "d": 3, "subject": "Contoso ERP - reconciliation review",      "sc": "10:00:00", "ec": "11:00:00", "sa": "Busy", "cat": "Blue category" },
            { "d": 3, "subject": "Team lunch",                              "sc": "12:00:00", "ec": "13:00:00", "sa": "Free", "cat": "Green category" },
            { "d": 3, "subject": "Weekly 1:1 - Marcus",                      "sc": "13:00:00", "ec": "13:30:00", "sa": "Busy", "cat": "Yellow category" },
            { "d": 3, "subject": "Contoso Analytics - UAT feedback",         "sc": "14:00:00", "ec": "15:00:00", "sa": "Busy", "cat": "Purple category" },
            { "d": 3, "subject": "Fabrikam Field Service - go-live checklist","sc": "15:30:00", "ec": "16:30:00", "sa": "Busy", "cat": "Orange category" },
            { "d": 4, "subject": "Daily standup - Contoso ERP",              "sc": "09:00:00", "ec": "09:30:00", "sa": "Busy", "cat": "Green category" },
            { "d": 4, "subject": "Contoso ERP - hypercare triage",           "sc": "10:30:00", "ec": "11:30:00", "sa": "Busy", "cat": "Blue category" },
            { "d": 4, "subject": "Weekly 1:1 - Elena",                       "sc": "11:30:00", "ec": "12:00:00", "sa": "Busy", "cat": "Yellow category" },
            { "d": 4, "subject": "Contoso Analytics - exec readout",         "sc": "13:30:00", "ec": "14:30:00", "sa": "Busy", "cat": "Purple category" },
            { "d": 4, "subject": "Sales pipeline review",                   "sc": "15:00:00", "ec": "15:30:00", "sa": "Busy", "cat": "Red category" }
          ]
        },
        "Apply_to_each": {
          "runAfter": { "Build_events": [ "Succeeded" ] },
          "type": "Foreach",
          "foreach": "@outputs('Build_events')",
          "actions": {
            "Create_event": {
              "runAfter": {},
              "type": "OpenApiConnection",
              "inputs": {
                "host": { "connectionName": "shared_office365", "operationId": "V4CalendarPostItem", "apiId": "/providers/Microsoft.PowerApps/apis/shared_office365" },
                "parameters": {
                  "table": "@{first(body('Get_calendars')?['value'])?['id']}",
                  "item/subject": "@{items('Apply_to_each')?['subject']}",
                  "item/start": "@{concat(addDays(outputs('Compute_monday'),int(string(items('Apply_to_each')?['d'])),'yyyy-MM-dd'),'T',items('Apply_to_each')?['sc'])}",
                  "item/end": "@{concat(addDays(outputs('Compute_monday'),int(string(items('Apply_to_each')?['d'])),'yyyy-MM-dd'),'T',items('Apply_to_each')?['ec'])}",
                  "item/showAs": "@{items('Apply_to_each')?['sa']}",
                  "item/categories": "@createArray(items('Apply_to_each')?['cat'])",
                  "item/timeZone": "@{coalesce(triggerBody()?['timeZone'],'(UTC-08:00) Pacific Time (US & Canada)')}"
                },
                "authentication": "@parameters('$authentication')"
              }
            }
          }
        }/*DV_ACTIONS*/
      }
    }
  }
}
'@
if ($IncludeDataverseSeed) {
  # Sibling connection reference for the Microsoft Dataverse connector (premium).
  $dvConnRef = @'
,
      "shared_commondataserviceforapps": {
        "runtimeSource": "embedded",
        "connection": { "connectionReferenceLogicalName": "esv_demosetupdataverse" },
        "api": { "name": "shared_commondataserviceforapps" }
      }
'@
  # Dataverse param shapes were validated by import-test runs (1.0.0.7 → 1.0.0.8). The project-id
  # lookup is done with targeted esv_code List-rows actions + a nested if() in the @odata.bind, so
  # the create binds with only valid WDL functions (if / equals / first / body) — the same pattern
  # that ran green on 1.0.0.8, here GENERATED for N codes so the seed can use more projects.
  #
  # The pre-seed is the realistic "before": internal/pre-sales/R&D leaves + billable PARENT projects
  # (Contoso - ERP Migration, Fabrikam, Field Service Rollout, Analytics Platform). Parents are used
  # on purpose: the reconcile action stages the billable LEAF projects (Data migration, Configuration,
  # ...), so seeding parents fills the week believably WITHOUT colliding with the reconcile set ->
  # no double-count. The combined after-reconcile view matches the rich reference week (parents +
  # leaves + internal). Clamped Mon->today, Draft status.
  $dvCodes = @('INT-AI-EPPC','INT-SALES-PROP','INT-AI-WIDGET','CTSO-ERP','FBRK','FBRK-FS','CTSO-ANA')

  # One targeted esv_code -> esv_projectid lookup per distinct code, chained after Apply_to_each.
  $lookupTmpl = @'
        "Get_proj_{0}": {{
          "runAfter": {{ "{1}": [ "Succeeded" ] }},
          "type": "OpenApiConnection",
          "inputs": {{
            "host": {{ "connectionName": "shared_commondataserviceforapps", "operationId": "ListRecords", "apiId": "/providers/Microsoft.PowerApps/apis/shared_commondataserviceforapps" }},
            "parameters": {{ "entityName": "esv_projects", "$select": "esv_projectid", "$filter": "esv_code eq '{2}'" }},
            "authentication": "@parameters('$authentication')"
          }}
        }},
'@
  $dvLookups = ''
  $prev = 'Apply_to_each'
  for ($i = 0; $i -lt $dvCodes.Count; $i++) {
    $dvLookups += ($lookupTmpl -f $i, $prev, $dvCodes[$i]) + "`n"
    $prev = "Get_proj_$i"
  }
  $dvLastLookup = $prev

  # nested if(): innermost default = the last code's lookup; wrap outward for each earlier code.
  $last = $dvCodes.Count - 1
  $dvBind = "first(body('Get_proj_$last')?['value'])?['esv_projectid']"
  for ($i = $last - 1; $i -ge 0; $i--) {
    $dvBind = "if(equals(items('Apply_dv_create')?['code'],'$($dvCodes[$i])'),first(body('Get_proj_$i')?['value'])?['esv_projectid'],$dvBind)"
  }

  $dvActions = @'
  ,
  /*DV_LOOKUPS*/        "Build_dv_seed": {
            "runAfter": { "/*DV_LASTLOOKUP*/": [ "Succeeded" ] },
            "type": "Compose",
            "inputs": [
              { "d": 0, "code": "INT-AI-EPPC",    "name": "EPPC keynote prep",                      "hours": 2 },
              { "d": 0, "code": "INT-SALES-PROP", "name": "Proposals",                        "hours": 1.5 },
              { "d": 0, "code": "CTSO-ERP",       "name": "Contoso - ERP Migration",          "hours": 1.5 },
              { "d": 1, "code": "INT-AI-EPPC",    "name": "EPPC keynote prep",                      "hours": 1.5 },
              { "d": 1, "code": "INT-AI-WIDGET",  "name": "Widget R&D",                       "hours": 2 },
              { "d": 1, "code": "FBRK",           "name": "Fabrikam",                         "hours": 1.5 },
              { "d": 2, "code": "INT-AI-EPPC",    "name": "EPPC keynote prep",                      "hours": 1.5 },
              { "d": 2, "code": "CTSO-ERP",       "name": "Contoso - ERP Migration",          "hours": 2 },
              { "d": 2, "code": "FBRK-FS",        "name": "Fabrikam - Field Service Rollout", "hours": 1.5 },
              { "d": 3, "code": "INT-SALES-PROP", "name": "Proposals",                        "hours": 1 },
              { "d": 3, "code": "INT-AI-WIDGET",  "name": "Widget R&D",                       "hours": 1.5 },
              { "d": 3, "code": "CTSO-ANA",       "name": "Contoso - Analytics Platform",     "hours": 1.5 },
              { "d": 4, "code": "INT-AI-EPPC",    "name": "EPPC keynote prep",                      "hours": 1 },
              { "d": 4, "code": "FBRK",           "name": "Fabrikam",                         "hours": 2 },
              { "d": 4, "code": "CTSO-ERP",       "name": "Contoso - ERP Migration",          "hours": 1.5 }
            ]
          },
        "Filter_dv_today": {
          "runAfter": { "Build_dv_seed": [ "Succeeded" ] },
          "type": "Query",
          "inputs": {
            "from": "@outputs('Build_dv_seed')",
            "where": "@lessOrEquals(int(string(item()?['d'])),int(string(outputs('Compute_today_offset'))))"
          }
        },
        "List_existing_te": {
          "runAfter": { "Filter_dv_today": [ "Succeeded" ] },
          "type": "OpenApiConnection",
          "inputs": {
            "host": { "connectionName": "shared_commondataserviceforapps", "operationId": "ListRecords", "apiId": "/providers/Microsoft.PowerApps/apis/shared_commondataserviceforapps" },
            "parameters": {
              "entityName": "esv_timeentries",
              "$select": "esv_timeentryid",
              "$filter": "@{concat('esv_date ge ', outputs('Compute_monday'), ' and esv_date le ', addDays(outputs('Compute_monday'),6,'yyyy-MM-dd'))}"
            },
            "authentication": "@parameters('$authentication')"
          }
        },
        "Delete_existing_te": {
          "runAfter": { "List_existing_te": [ "Succeeded" ] },
          "type": "Foreach",
          "foreach": "@body('List_existing_te')?['value']",
          "actions": {
            "Delete_te": {
              "runAfter": {},
              "type": "OpenApiConnection",
              "inputs": {
                "host": { "connectionName": "shared_commondataserviceforapps", "operationId": "DeleteRecord", "apiId": "/providers/Microsoft.PowerApps/apis/shared_commondataserviceforapps" },
                "parameters": { "entityName": "esv_timeentries", "recordId": "@{items('Delete_existing_te')?['esv_timeentryid']}" },
                "authentication": "@parameters('$authentication')"
              }
            }
          }
        },
        "Apply_dv_create": {
          "runAfter": { "Delete_existing_te": [ "Succeeded" ] },
          "type": "Foreach",
          "foreach": "@body('Filter_dv_today')",
          "actions": {
            "Create_te": {
              "runAfter": {},
              "type": "OpenApiConnection",
              "inputs": {
                "host": { "connectionName": "shared_commondataserviceforapps", "operationId": "CreateRecord", "apiId": "/providers/Microsoft.PowerApps/apis/shared_commondataserviceforapps" },
                "parameters": {
                  "entityName": "esv_timeentries",
                  "item/esv_name": "@{items('Apply_dv_create')?['name']}",
                  "item/esv_date": "@{addDays(outputs('Compute_monday'),int(string(items('Apply_dv_create')?['d'])),'yyyy-MM-dd')}",
                  "item/esv_duration": "@items('Apply_dv_create')?['hours']",
                  "item/esv_status": 100000000,
                  "item/esv_Project@odata.bind": "/esv_projects(@{/*DV_BIND*/})"
                },
                "authentication": "@parameters('$authentication')"
              }
            }
          }
        }
'@
  $dvActions = $dvActions.Replace('/*DV_LOOKUPS*/', $dvLookups).Replace('/*DV_LASTLOOKUP*/', $dvLastLookup).Replace('/*DV_BIND*/', $dvBind)
  $dvCustConnRef = @'

    <connectionreference connectionreferencelogicalname="esv_demosetupdataverse">
        <connectionreferencedisplayname>Demo Setup - Microsoft Dataverse</connectionreferencedisplayname>
        <connectorid>/providers/Microsoft.PowerApps/apis/shared_commondataserviceforapps</connectorid>
        <iscustomizable>1</iscustomizable>
        <statecode>0</statecode>
        <statuscode>1</statuscode>
      </connectionreference>
'@
} else {
  $dvConnRef = ''
  $dvActions = ''
  $dvCustConnRef = ''
}
$flow = $flow.Replace('/*DV_CONNREF*/', $dvConnRef).Replace('/*DV_ACTIONS*/', $dvActions)
# Time-zone dropdown: every Windows display name (blank => Pacific via coalesce). Microsoft-employee friendly.
$tzEnum = (([System.TimeZoneInfo]::GetSystemTimeZones() | ForEach-Object { '"' + ($_.DisplayName -replace '"','\"') + '"' }) -join ', ')
$flow = $flow.Replace('/*TZ_ENUM*/', $tzEnum)
[IO.File]::WriteAllText((Join-Path $wfDir $wfFile), $flow, (New-Object System.Text.UTF8Encoding $false))  # no BOM: flow JSON must start with '{' or import fails

# ── workflow metadata pac requires next to the json ──
$dataXml = @"
<?xml version="1.0" encoding="utf-8"?>
<Workflow WorkflowId="{$wfGuid}" Name="EPPC Demo Setup" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
  <JsonFileName>/Workflows/$wfFile</JsonFileName>
  <Type>1</Type>
  <Subprocess>0</Subprocess>
  <Category>5</Category>
  <Mode>0</Mode>
  <Scope>4</Scope>
  <OnDemand>0</OnDemand>
  <TriggerOnCreate>0</TriggerOnCreate>
  <TriggerOnDelete>0</TriggerOnDelete>
  <AsyncAutoDelete>0</AsyncAutoDelete>
  <SyncWorkflowLogOnFailure>0</SyncWorkflowLogOnFailure>
  <StateCode>1</StateCode>
  <StatusCode>2</StatusCode>
  <RunAs>1</RunAs>
  <IsTransacted>1</IsTransacted>
  <IntroducedVersion>1.0.0.0</IntroducedVersion>
  <IsCustomizable>1</IsCustomizable>
  <BusinessProcessType>0</BusinessProcessType>
  <IsCustomProcessingStepAllowedForOtherPublishers>1</IsCustomProcessingStepAllowedForOtherPublishers>
  <PrimaryEntity>none</PrimaryEntity>
  <LocalizedNames>
    <LocalizedName languagecode="1033" description="EPPC Demo Setup" />
  </LocalizedNames>
</Workflow>
"@
Set-Content -Path (Join-Path $wfDir "$wfFile.data.xml") -Value $dataXml -Encoding UTF8 -NoNewline

# ── validate + report ──
$wf = Get-Content (Join-Path $wfDir $wfFile) -Raw | ConvertFrom-Json
$n = $wf.properties.definition.actions.Build_events.inputs.Count
$acts = ($wf.properties.definition.actions | Get-Member -MemberType NoteProperty).Name
$dvLabel = if ($IncludeDataverseSeed) { 'calendar + Dataverse seed (PREMIUM)' } else { 'calendar only (no-premium)' }
Write-Host "Wrote $wfFile -> $wfDir ($dvLabel, v$version)" -ForegroundColor Green
Write-Host "Flow JSON valid. Event count in dataset: $n" -ForegroundColor Green
if ($IncludeDataverseSeed) {
  $dvExpected = @(0..($dvCodes.Count-1) | ForEach-Object { "Get_proj_$_" }) + @('Build_dv_seed','Filter_dv_today','List_existing_te','Delete_existing_te','Apply_dv_create')
  $dvPresent = $dvExpected | Where-Object { $acts -contains $_ }
  Write-Host "Dataverse actions present: $($dvPresent.Count)/$($dvExpected.Count)  [$($dvPresent -join ', ')]" -ForegroundColor Green
} else {
  Write-Host "Dataverse seed OFF (calendar-only)." -ForegroundColor Yellow
}
Write-Host "Next: .\solution\build-flow-solution.ps1 (repackage EppcDemoSetup.zip from solution/flow-src)." -ForegroundColor Cyan
