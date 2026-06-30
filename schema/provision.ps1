<#
  provision.ps1 — Idempotent Dataverse schema provisioning for the time-tracker demo.
  Creates: publisher (esv) + solution (EppcTimeTracker) + tables (esv_project, esv_timeentry)
           + columns + color-coded option sets + relationships, then publishes.

  Re-runnable: every component is created only if missing.

  Usage:
    cd work\time-tracker\deliverables\schema
    .\provision.ps1                                  # defaults to demo environment
    .\provision.ps1 -EnvUrl https://other.crm.dynamics.com/
#>
param([Parameter(Mandatory)][string]$EnvUrl)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\_auth.ps1"

$PublisherUnique = 'esvdemo'
$PublisherPrefix = 'esv'
$SolutionUnique  = 'EppcTimeTracker'
$LCID = 1033

$Token = Get-DataverseToken -EnvUrl $EnvUrl
function DV { param([string]$Method,[string]$Path,$Body,[hashtable]$Headers=@{})
  Invoke-Dataverse -EnvUrl $EnvUrl -Token $Token -Method $Method -Path $Path -Body $Body -ExtraHeaders $Headers }
function Lbl { param([string]$Text) @{ '@odata.type'='Microsoft.Dynamics.CRM.Label';
  LocalizedLabels=@(@{ '@odata.type'='Microsoft.Dynamics.CRM.LocalizedLabel'; Label=$Text; LanguageCode=$LCID }) } }
$SolHeader = @{ 'MSCRM.SolutionUniqueName' = $SolutionUnique }

function Test-Exists { param([string]$Path)
  try { DV GET $Path | Out-Null; return $true } catch {
    if ($_.Exception.Response.StatusCode.value__ -eq 404) { return $false }
    throw } }

# ── 1. Publisher ─────────────────────────────────────────────
Write-Host "Publisher '$PublisherUnique'..." -NoNewline
$pub = DV GET "publishers?`$filter=uniquename eq '$PublisherUnique'&`$select=publisherid"
if ($pub.value.Count -eq 0) {
  DV POST 'publishers' @{ uniquename=$PublisherUnique; friendlyname='ESV Demo';
    description='Publisher for the time-tracker demo (grounded in ESV consultancy scenario).';
    customizationprefix=$PublisherPrefix; customizationoptionvalueprefix=72814 } | Out-Null
  $pub = DV GET "publishers?`$filter=uniquename eq '$PublisherUnique'&`$select=publisherid"
  Write-Host " created." -ForegroundColor Green
} else { Write-Host " exists." -ForegroundColor DarkGray }
$publisherId = $pub.value[0].publisherid

# ── 2. Solution ──────────────────────────────────────────────
Write-Host "Solution '$SolutionUnique'..." -NoNewline
$sol = DV GET "solutions?`$filter=uniquename eq '$SolutionUnique'&`$select=solutionid"
if ($sol.value.Count -eq 0) {
  DV POST 'solutions' @{ uniquename=$SolutionUnique; friendlyname='Time Tracker';
    version='1.0.0.0'; description='Brownfield time-tracking demo: 3-level project hierarchy + weekly time entries.';
    'publisherid@odata.bind'="/publishers($publisherId)" } | Out-Null
  Write-Host " created." -ForegroundColor Green
} else { Write-Host " exists." -ForegroundColor DarkGray }

# ── 3. Tables ────────────────────────────────────────────────
function Ensure-Entity {
  param([string]$Schema,[string]$Display,[string]$Plural,[string]$Desc,[string]$PrimaryDisplay)
  $logical = $Schema.ToLower()
  Write-Host "Table $Schema..." -NoNewline
  if (Test-Exists "EntityDefinitions(LogicalName='$logical')?`$select=LogicalName") {
    Write-Host " exists." -ForegroundColor DarkGray; return }
  $body = @{
    '@odata.type'='Microsoft.Dynamics.CRM.EntityMetadata'
    SchemaName=$Schema; DisplayName=(Lbl $Display); DisplayCollectionName=(Lbl $Plural)
    Description=(Lbl $Desc); OwnershipType='UserOwned'; IsActivity=$false; HasActivities=$false; HasNotes=$false
    PrimaryNameAttribute="$($PublisherPrefix)_name"
    Attributes=@(@{
      '@odata.type'='Microsoft.Dynamics.CRM.StringAttributeMetadata'
      SchemaName="$($PublisherPrefix)_Name"; IsPrimaryName=$true; MaxLength=200
      FormatName=@{ Value='Text' }; RequiredLevel=@{ Value='ApplicationRequired' }
      DisplayName=(Lbl $PrimaryDisplay) })
  }
  DV POST 'EntityDefinitions' $body $SolHeader | Out-Null
  Write-Host " created." -ForegroundColor Green
}

Ensure-Entity 'esv_Project'   'Project'    'Projects'     '3-level project hierarchy (Client > Project > Task).' 'Project Name'
Ensure-Entity 'esv_TimeEntry' 'Time Entry' 'Time Entries' 'A logged block of billable or non-billable work.'      'Title'

# ── 4. Columns ───────────────────────────────────────────────
function Ensure-Attribute {
  param([string]$EntityLogical,[string]$Schema,[hashtable]$Body)
  $attrLogical = $Schema.ToLower()
  Write-Host "  $EntityLogical.$Schema..." -NoNewline
  if (Test-Exists "EntityDefinitions(LogicalName='$EntityLogical')/Attributes(LogicalName='$attrLogical')?`$select=LogicalName") {
    Write-Host " exists." -ForegroundColor DarkGray; return }
  DV POST "EntityDefinitions(LogicalName='$EntityLogical')/Attributes" $Body $SolHeader | Out-Null
  Write-Host " created." -ForegroundColor Green
}
function Opt { param([int]$Value,[string]$Label,[string]$Color)
  @{ '@odata.type'='Microsoft.Dynamics.CRM.OptionMetadata'; Value=$Value; Label=(Lbl $Label); Color=$Color } }

# Project columns
Ensure-Attribute 'esv_project' 'esv_Code' @{
  '@odata.type'='Microsoft.Dynamics.CRM.StringAttributeMetadata'; SchemaName='esv_Code'
  MaxLength=20; FormatName=@{ Value='Text' }; RequiredLevel=@{ Value='None' }; DisplayName=(Lbl 'Code') }
Ensure-Attribute 'esv_project' 'esv_Category' @{
  '@odata.type'='Microsoft.Dynamics.CRM.PicklistAttributeMetadata'; SchemaName='esv_Category'
  RequiredLevel=@{ Value='ApplicationRequired' }; DisplayName=(Lbl 'Category')
  OptionSet=@{ '@odata.type'='Microsoft.Dynamics.CRM.OptionSetMetadata'; IsGlobal=$false; OptionSetType='Picklist'
    Options=@( (Opt 100000000 'Standard' '#107C10'), (Opt 100000001 'Invest' '#0078D4'),
               (Opt 100000002 'Internal' '#8764B8'), (Opt 100000003 'Absence' '#A0A0A0') ) } }
Ensure-Attribute 'esv_project' 'esv_Billable' @{
  '@odata.type'='Microsoft.Dynamics.CRM.BooleanAttributeMetadata'; SchemaName='esv_Billable'
  RequiredLevel=@{ Value='None' }; DisplayName=(Lbl 'Billable')
  OptionSet=@{ '@odata.type'='Microsoft.Dynamics.CRM.BooleanOptionSetMetadata'
    TrueOption=@{ '@odata.type'='Microsoft.Dynamics.CRM.OptionMetadata'; Value=1; Label=(Lbl 'Yes') }
    FalseOption=@{ '@odata.type'='Microsoft.Dynamics.CRM.OptionMetadata'; Value=0; Label=(Lbl 'No') } } }

# Project budget-risk + metadata columns (consumed by the Budget Risk grid customizer and views)
Ensure-Attribute 'esv_project' 'esv_Client' @{
  '@odata.type'='Microsoft.Dynamics.CRM.StringAttributeMetadata'; SchemaName='esv_Client'
  MaxLength=100; FormatName=@{ Value='Text' }; RequiredLevel=@{ Value='None' }; DisplayName=(Lbl 'Client') }
Ensure-Attribute 'esv_project' 'esv_Lead' @{
  '@odata.type'='Microsoft.Dynamics.CRM.StringAttributeMetadata'; SchemaName='esv_Lead'
  MaxLength=100; FormatName=@{ Value='Text' }; RequiredLevel=@{ Value='None' }; DisplayName=(Lbl 'Project Lead') }
Ensure-Attribute 'esv_project' 'esv_Description' @{
  '@odata.type'='Microsoft.Dynamics.CRM.MemoAttributeMetadata'; SchemaName='esv_Description'
  MaxLength=2000; Format='TextArea'; RequiredLevel=@{ Value='None' }; DisplayName=(Lbl 'Description') }
Ensure-Attribute 'esv_project' 'esv_BillRate' @{
  '@odata.type'='Microsoft.Dynamics.CRM.DecimalAttributeMetadata'; SchemaName='esv_BillRate'
  Precision=2; MinValue=0; MaxValue=100000; RequiredLevel=@{ Value='None' }; DisplayName=(Lbl 'Bill Rate (USD/hr)') }
Ensure-Attribute 'esv_project' 'esv_BudgetedHours' @{
  '@odata.type'='Microsoft.Dynamics.CRM.DecimalAttributeMetadata'; SchemaName='esv_BudgetedHours'
  Precision=2; MinValue=0; MaxValue=1000000; RequiredLevel=@{ Value='None' }; DisplayName=(Lbl 'Budgeted Hours') }
Ensure-Attribute 'esv_project' 'esv_LoggedHours' @{
  '@odata.type'='Microsoft.Dynamics.CRM.DecimalAttributeMetadata'; SchemaName='esv_LoggedHours'
  Precision=2; MinValue=0; MaxValue=1000000; RequiredLevel=@{ Value='None' }; DisplayName=(Lbl 'Logged Hours') }
Ensure-Attribute 'esv_project' 'esv_PercentConsumed' @{
  '@odata.type'='Microsoft.Dynamics.CRM.DecimalAttributeMetadata'; SchemaName='esv_PercentConsumed'
  Precision=0; MinValue=0; MaxValue=1000; RequiredLevel=@{ Value='None' }; DisplayName=(Lbl '% Consumed') }
Ensure-Attribute 'esv_project' 'esv_RemainingHours' @{
  '@odata.type'='Microsoft.Dynamics.CRM.DecimalAttributeMetadata'; SchemaName='esv_RemainingHours'
  Precision=2; MinValue=-1000000; MaxValue=1000000; RequiredLevel=@{ Value='None' }; DisplayName=(Lbl 'Remaining Hours') }
Ensure-Attribute 'esv_project' 'esv_StartDate' @{
  '@odata.type'='Microsoft.Dynamics.CRM.DateTimeAttributeMetadata'; SchemaName='esv_StartDate'
  Format='DateOnly'; DateTimeBehavior=@{ Value='DateOnly' }
  RequiredLevel=@{ Value='None' }; DisplayName=(Lbl 'Start Date') }
Ensure-Attribute 'esv_project' 'esv_EndDate' @{
  '@odata.type'='Microsoft.Dynamics.CRM.DateTimeAttributeMetadata'; SchemaName='esv_EndDate'
  Format='DateOnly'; DateTimeBehavior=@{ Value='DateOnly' }
  RequiredLevel=@{ Value='None' }; DisplayName=(Lbl 'Due Date') }
Ensure-Attribute 'esv_project' 'esv_Status' @{
  '@odata.type'='Microsoft.Dynamics.CRM.PicklistAttributeMetadata'; SchemaName='esv_Status'
  RequiredLevel=@{ Value='None' }; DisplayName=(Lbl 'Status')
  OptionSet=@{ '@odata.type'='Microsoft.Dynamics.CRM.OptionSetMetadata'; IsGlobal=$false; OptionSetType='Picklist'
    Options=@( (Opt 100000000 'Not Started' '#A0A0A0'), (Opt 100000001 'On Track' '#107C10'),
               (Opt 100000002 'At Risk' '#F7630C'),     (Opt 100000003 'Over Budget' '#D13438'),
               (Opt 100000004 'On Hold' '#8764B8'),     (Opt 100000005 'Completed' '#0078D4') ) } }

# Time Entry columns
Ensure-Attribute 'esv_timeentry' 'esv_Date' @{
  '@odata.type'='Microsoft.Dynamics.CRM.DateTimeAttributeMetadata'; SchemaName='esv_Date'
  Format='DateOnly'; DateTimeBehavior=@{ Value='DateOnly' }
  RequiredLevel=@{ Value='ApplicationRequired' }; DisplayName=(Lbl 'Date') }
Ensure-Attribute 'esv_timeentry' 'esv_Duration' @{
  '@odata.type'='Microsoft.Dynamics.CRM.DecimalAttributeMetadata'; SchemaName='esv_Duration'
  Precision=2; MinValue=0; MaxValue=24; RequiredLevel=@{ Value='ApplicationRequired' }
  DisplayName=(Lbl 'Duration (hours)') }
Ensure-Attribute 'esv_timeentry' 'esv_Description' @{
  '@odata.type'='Microsoft.Dynamics.CRM.MemoAttributeMetadata'; SchemaName='esv_Description'
  MaxLength=2000; Format='TextArea'; RequiredLevel=@{ Value='None' }; DisplayName=(Lbl 'Description') }
Ensure-Attribute 'esv_timeentry' 'esv_Status' @{
  '@odata.type'='Microsoft.Dynamics.CRM.PicklistAttributeMetadata'; SchemaName='esv_Status'
  RequiredLevel=@{ Value='None' }; DisplayName=(Lbl 'Status')
  OptionSet=@{ '@odata.type'='Microsoft.Dynamics.CRM.OptionSetMetadata'; IsGlobal=$false; OptionSetType='Picklist'
    Options=@( (Opt 100000000 'Draft' '#A0A0A0'), (Opt 100000001 'Submitted' '#0078D4'),
               (Opt 100000002 'Approved' '#107C10'), (Opt 100000003 'Invoiced' '#8764B8') ) } }

# ── 5. Relationships ─────────────────────────────────────────
function Ensure-Relationship { param([string]$Schema,[hashtable]$Body)
  Write-Host "Relationship $Schema..." -NoNewline
  if (Test-Exists "RelationshipDefinitions(SchemaName='$Schema')?`$select=SchemaName") {
    Write-Host " exists." -ForegroundColor DarkGray; return }
  DV POST 'RelationshipDefinitions' $Body $SolHeader | Out-Null
  Write-Host " created." -ForegroundColor Green
}
$cascadeStd = @{ Assign='NoCascade'; Delete='RemoveLink'; Merge='NoCascade'; Reparent='NoCascade'; Share='NoCascade'; Unshare='NoCascade' }

Ensure-Relationship 'esv_project_parentproject' @{
  '@odata.type'='Microsoft.Dynamics.CRM.OneToManyRelationshipMetadata'
  SchemaName='esv_project_parentproject'; ReferencedEntity='esv_project'; ReferencingEntity='esv_project'
  CascadeConfiguration=$cascadeStd
  AssociatedMenuConfiguration=@{ Behavior='UseCollectionName'; Group='Details'; Order=10000; Label=(Lbl 'Sub-projects') }
  Lookup=@{ '@odata.type'='Microsoft.Dynamics.CRM.LookupAttributeMetadata'; SchemaName='esv_ParentProject'
    RequiredLevel=@{ Value='None' }; DisplayName=(Lbl 'Parent Project') } }

Ensure-Relationship 'esv_project_timeentries' @{
  '@odata.type'='Microsoft.Dynamics.CRM.OneToManyRelationshipMetadata'
  SchemaName='esv_project_timeentries'; ReferencedEntity='esv_project'; ReferencingEntity='esv_timeentry'
  CascadeConfiguration=$cascadeStd
  AssociatedMenuConfiguration=@{ Behavior='UseCollectionName'; Group='Details'; Order=10000; Label=(Lbl 'Time Entries') }
  Lookup=@{ '@odata.type'='Microsoft.Dynamics.CRM.LookupAttributeMetadata'; SchemaName='esv_Project'
    RequiredLevel=@{ Value='ApplicationRequired' }; DisplayName=(Lbl 'Project') } }

# ── 6. Publish ───────────────────────────────────────────────
Write-Host "Publishing customizations..." -NoNewline
DV POST 'PublishAllXml' @{} | Out-Null
Write-Host " done." -ForegroundColor Green
Write-Host "`nSchema provisioning complete for $EnvUrl" -ForegroundColor Cyan
