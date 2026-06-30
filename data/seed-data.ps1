<#
  seed-data.ps1 — Sample data for the time-tracker demo (ESV consultancy).
  Creates a 3-level project hierarchy and ~2.5 weeks of time entries for the signed-in user.

  Dates are RELATIVE TO TODAY, so re-running = a fresh demo reset:
    - prior 2 weeks: fully logged (Submitted/Approved)
    - current week:  Mon/Tue only -> Wed-Fri are the gaps the demo reconciles

  Usage:
    cd data
    ..\schema\_auth.ps1 is dot-sourced automatically.
    .\seed-data.ps1 -EnvUrl https://<your-env>.crm.dynamics.com/
#>
param([Parameter(Mandatory)][string]$EnvUrl)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\..\schema\_auth.ps1"
$Token = Get-DataverseToken -EnvUrl $EnvUrl
function DV { param([string]$Method,[string]$Path,$Body,[hashtable]$Headers=@{})
  Invoke-Dataverse -EnvUrl $EnvUrl -Token $Token -Method $Method -Path $Path -Body $Body -ExtraHeaders $Headers }

$cat = @{ Standard=100000000; Invest=100000001; Internal=100000002; Absence=100000003 }
$st  = @{ Draft=100000000; Submitted=100000001; Approved=100000002; Invoiced=100000003 }
# esv_status (project health) — values/colors mirror the esv_project Status choice on the table.
$pst = @{ NotStarted=100000000; OnTrack=100000001; AtRisk=100000002; OverBudget=100000003; OnHold=100000004; Completed=100000005 }

# Dates are relative to today so re-running keeps the demo fresh.
$today = (Get-Date).Date
$dow = [int]$today.DayOfWeek                     # 0=Sun..6=Sat
$thisMonday = $today.AddDays( ($dow -eq 0) ? -6 : (1 - $dow) )

# ── Project tree (parents listed before children) ──
#   budget/logged drive the Budget Risk grid customizer; %-consumed, remaining hours and the
#   Status pill are derived below so the colors stay self-consistent (<85% On Track / 85-100%
#   At Risk / >100% Over Budget). 'status' overrides the derived value for variety (On Hold / Completed).
$projects = @(
  @{ name='Contoso';                          code='CTSO';          category='Standard'; billable=$true;  parent=$null;                              client='Contoso Ltd.';  lead='Dana Reyes';     rate=175; budget=3000; logged=2550 }
  @{ name='Fabrikam';                         code='FBRK';          category='Standard'; billable=$true;  parent=$null;                              client='Fabrikam, Inc.'; lead='Marcus Lee';     rate=165; budget=1800; logged=1170 }
  @{ name='Internal';                         code='INT';           category='Internal'; billable=$false; parent=$null;                              client='ESV (internal)'; lead='Priya Patel';    rate=0;   budget=600;  logged=300 }
  @{ name='Absence';                          code='ABS';           category='Absence';  billable=$false; parent=$null;                              client='ESV (internal)'; lead='—';              rate=0;   budget=0;    logged=0 }
  @{ name='Contoso - ERP Migration';          code='CTSO-ERP';      category='Standard'; billable=$true;  parent='Contoso';                          client='Contoso Ltd.';  lead='Dana Reyes';     rate=175; budget=2200; logged=2046 }
  @{ name='Contoso - Analytics Platform';     code='CTSO-ANA';      category='Standard'; billable=$true;  parent='Contoso';                          client='Contoso Ltd.';  lead='Sofia Nilsson';  rate=170; budget=800;  logged=520 }
  @{ name='Fabrikam - Field Service Rollout'; code='FBRK-FS';       category='Standard'; billable=$true;  parent='Fabrikam';                         client='Fabrikam, Inc.'; lead='Marcus Lee';     rate=165; budget=1800; logged=1170 }
  @{ name='Internal - AI Demo & R&D';         code='INT-AI';        category='Invest';   billable=$false; parent='Internal';                         client='ESV (internal)'; lead='Matt Hidinger';  rate=0;   budget=400;  logged=240 }
  @{ name='Internal - Sales & Pre-sales';     code='INT-SALES';     category='Internal'; billable=$false; parent='Internal';                         client='ESV (internal)'; lead='Priya Patel';    rate=0;   budget=300;  logged=90 }
  @{ name='Absence - PTO & Holiday';          code='ABS-PTO';       category='Absence';  billable=$false; parent='Absence';                          client='ESV (internal)'; lead='—';              rate=0;   budget=0;    logged=0 }
  @{ name='Discovery (ERP)';                  code='CTSO-ERP-DISC'; category='Standard'; billable=$true;  parent='Contoso - ERP Migration';          client='Contoso Ltd.';  lead='Tom Becker';     rate=160; budget=420;  logged=400; status='Completed' }
  @{ name='Data migration';                   code='CTSO-ERP-DATA'; category='Standard'; billable=$true;  parent='Contoso - ERP Migration';          client='Contoso Ltd.';  lead='Tom Becker';     rate=160; budget=900;  logged=860 }
  @{ name='Cutover & go-live';                code='CTSO-ERP-CUT';  category='Standard'; billable=$true;  parent='Contoso - ERP Migration';          client='Contoso Ltd.';  lead='Dana Reyes';     rate=175; budget=500;  logged=120 }
  @{ name='Hypercare';                        code='CTSO-ERP-HC';   category='Standard'; billable=$true;  parent='Contoso - ERP Migration';          client='Contoso Ltd.';  lead='Dana Reyes';     rate=175; budget=400;  logged=0 }
  @{ name='Dashboard build';                  code='CTSO-ANA-DASH'; category='Standard'; billable=$true;  parent='Contoso - Analytics Platform';     client='Contoso Ltd.';  lead='Sofia Nilsson';  rate=170; budget=800;  logged=520 }
  @{ name='Discovery (FS)';                   code='FBRK-FS-DISC';  category='Standard'; billable=$true;  parent='Fabrikam - Field Service Rollout'; client='Fabrikam, Inc.'; lead='Marcus Lee';     rate=165; budget=350;  logged=330 }
  @{ name='Configuration';                    code='FBRK-FS-CFG';   category='Standard'; billable=$true;  parent='Fabrikam - Field Service Rollout'; client='Fabrikam, Inc.'; lead='Marcus Lee';     rate=165; budget=1000; logged=1120 }
  @{ name='EPPC keynote prep';                code='INT-AI-EPPC';   category='Invest';   billable=$false; parent='Internal - AI Demo & R&D';         client='ESV (internal)'; lead='Matt Hidinger';  rate=0;   budget=120;  logged=96 }
  @{ name='Widget R&D';                       code='INT-AI-WIDGET'; category='Invest';   billable=$false; parent='Internal - AI Demo & R&D';         client='ESV (internal)'; lead='Matt Hidinger';  rate=0;   budget=200;  logged=150; status='OnHold' }
  @{ name='Proposals';                        code='INT-SALES-PROP';category='Internal'; billable=$false; parent='Internal - Sales & Pre-sales';     client='ESV (internal)'; lead='Priya Patel';    rate=0;   budget=150;  logged=60 }
  @{ name='Holiday';                          code='ABS-PTO-HOL';   category='Absence';  billable=$false; parent='Absence - PTO & Holiday';          client='ESV (internal)'; lead='—';              rate=0;   budget=0;    logged=0 }
)

Write-Host "Upserting $($projects.Count) projects..." -ForegroundColor Cyan
$idByName = @{}
function Esc($s) { $s -replace "'","''" }
function ProjectIdByName($name) {
  $filter = [Uri]::EscapeDataString("esv_name eq '$(Esc $name)'")
  $r = DV GET "esv_projects?`$select=esv_projectid&`$filter=$filter"
  if ($r.value.Count -gt 0) { return $r.value[0].esv_projectid } else { return $null }
}
function ProjStatus($budget,$logged,$override) {
  if ($override) { return $pst[$override] }
  if ($budget -le 0 -or $logged -le 0) { return $pst.NotStarted }
  $pct = $logged / $budget * 100
  if ($pct -gt 100) { return $pst.OverBudget }
  if ($pct -ge 85)  { return $pst.AtRisk }
  return $pst.OnTrack
}
function ProjDates($statusVal) {
  if ($statusVal -eq $pst.Completed)  { return @{ s=$today.AddDays(-150); e=$today.AddDays(-10) } }
  if ($statusVal -eq $pst.NotStarted) { return @{ s=$today.AddDays(14);   e=$today.AddDays(120) } }
  return @{ s=$today.AddDays(-90); e=$today.AddDays(60) }
}
foreach ($p in $projects) {
  $statusVal = ProjStatus $p.budget $p.logged $p.status
  $pct       = if ($p.budget -gt 0) { [math]::Round($p.logged / $p.budget * 100, 0) } else { 0 }
  $remaining = $p.budget - $p.logged
  $dates     = ProjDates $statusVal
  $body = @{
    esv_name            = $p.name
    esv_code            = $p.code
    esv_category        = $cat[$p.category]
    esv_billable        = $p.billable
    esv_client          = $p.client
    esv_lead            = $p.lead
    esv_billrate        = $p.rate
    esv_budgetedhours   = $p.budget
    esv_loggedhours     = $p.logged
    esv_percentconsumed = $pct
    esv_remaininghours  = $remaining
    esv_status          = $statusVal
    esv_startdate       = $dates.s.ToString('yyyy-MM-dd')
    esv_enddate         = $dates.e.ToString('yyyy-MM-dd')
    esv_description     = "$($p.category) work for $($p.client). Lead: $($p.lead)."
  }
  if ($p.parent) { $body['esv_ParentProject@odata.bind'] = "/esv_projects($($idByName[$p.parent]))" }
  $existingId = ProjectIdByName $p.name
  if ($existingId) {
    DV PATCH "esv_projects($existingId)" $body | Out-Null
    $idByName[$p.name] = $existingId
    Write-Host "  ~ $($p.name)" -ForegroundColor DarkYellow
  } else {
    $resp = DV POST 'esv_projects' $body @{ Prefer='return=representation' }
    $idByName[$p.name] = $resp.esv_projectid
    Write-Host "  + $($p.name)" -ForegroundColor Green
  }
}

# ── Clear existing time entries (demo reset) ──
Write-Host "Clearing existing time entries..." -ForegroundColor Cyan
do {
  $batch = DV GET 'esv_timeentries?$select=esv_timeentryid&$top=200'
  foreach ($t in $batch.value) { DV DELETE "esv_timeentries($($t.esv_timeentryid))" | Out-Null }
} while ($batch.value.Count -gt 0)

# ── Generate time entries relative to today ── ($today / $thisMonday computed above)

# description pools per leaf project
$desc = @{
  'Discovery (ERP)'   = @('Requirements workshop','Stakeholder interviews','Current-state assessment')
  'Data migration'    = @('Entity mapping','ETL build','Data validation','Reconciliation review')
  'Cutover & go-live' = @('Cutover rehearsal','Go-live checklist','Runbook review')
  'Hypercare'         = @('Incident triage','User support','Defect fixes')
  'Dashboard build'   = @('KPI modeling','Report build','UAT feedback')
  'Discovery (FS)'    = @('Process mapping','Field interviews','Gap analysis')
  'Configuration'     = @('Work order setup','Booking rules','Mobile config')
  'EPPC keynote prep' = @('Demo script','Widget polish','Dry run')
  'Widget R&D'        = @('MCP App prototype','Fluent UI styling','Drag-drop logic')
  'Proposals'         = @('SOW draft','Estimate review','Client deck')
  'Holiday'           = @('Public holiday')
}
# pool of billable leaves used for "normal" working days
$billableLeaves = @('Discovery (ERP)','Data migration','Cutover & go-live','Dashboard build','Discovery (FS)','Configuration')
$rng = [Random]::new(42)
function Pick($arr) { $arr[$rng.Next(0,$arr.Count)] }

$rows = New-Object System.Collections.ArrayList
function AddEntry($date,$leaf,$hours,$status) {
  $d = Pick $desc[$leaf]
  [void]$rows.Add(@{ leaf=$leaf; date=$date.ToString('yyyy-MM-dd'); hours=$hours; status=$status; description=$d })
}

# Two prior full weeks (Mon-Fri, ~8h/day), then current week Mon/Tue only.
$weeks = @(
  @{ start=$thisMonday.AddDays(-14); days=5; status='Approved'  }
  @{ start=$thisMonday.AddDays(-7);  days=5; status='Submitted' }
  @{ start=$thisMonday;              days=2; status='Draft'     }   # current week: gaps Wed-Fri
)
foreach ($w in $weeks) {
  $isCurrent = ($w.start -eq $thisMonday)
  for ($i=0; $i -lt $w.days; $i++) {
    $day = $w.start.AddDays($i)
    $remain = 8
    # Investment time (Invest, non-billable): every current-week day, ~2/3 of prior days
    if ($isCurrent -or $rng.Next(0,3) -lt 2) { AddEntry $day 'EPPC keynote prep' 2 $w.status; $remain -= 2 }
    # Internal / pre-sales (Internal, non-billable): current-week Monday, ~1/3 of prior days
    if (($isCurrent -and $i -eq 0) -or (-not $isCurrent -and $rng.Next(0,3) -eq 0)) { AddEntry $day 'Proposals' 2 $w.status; $remain -= 2 }
    # Billable blocks (Standard) fill the rest of the ~8h day
    while ($remain -gt 0) {
      $h = if ($remain -ge 4) { (Pick @(2,3,4)) } else { $remain }
      AddEntry $day (Pick $billableLeaves) $h $w.status
      $remain -= $h
    }
  }
}

Write-Host "Creating $($rows.Count) time entries..." -ForegroundColor Cyan
foreach ($r in $rows) {
  $body = @{
    esv_name        = "$($r.date) - $($r.leaf)"
    esv_date        = $r.date
    esv_duration    = $r.hours
    esv_description = $r.description
    esv_status      = $st[$r.status]
    'esv_Project@odata.bind' = "/esv_projects($($idByName[$r.leaf]))"
  }
  DV POST 'esv_timeentries' $body | Out-Null
}

Write-Host "`nSeed complete: $($idByName.Count) projects, $($rows.Count) time entries." -ForegroundColor Green
Write-Host "Current week ($($thisMonday.ToString('MMM d'))-) intentionally has Wed-Fri gaps for the demo." -ForegroundColor Green
