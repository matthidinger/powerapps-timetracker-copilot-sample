# Builds a flow-only solution zip (EppcDemoSetup.zip) containing just the "EPPC Demo Setup"
# cloud flow and its two connection references (Outlook + Dataverse). Import this into a fresh
# environment when the FULL EppcTimeTracker solution can't be imported (it contains an
# environment-specific MCP server reference that blocks migration).
#
# Prerequisites: pac CLI authenticated and pointed at the target environment.
# Usage:
#   .\solution\build-flow-solution.ps1
#   pac solution import --path solution\EppcDemoSetup.zip --activate-plugins
#
# Then open the flow in Power Automate, bind the two connection references, and turn it on.
$ErrorActionPreference = 'Stop'

$root   = $PSScriptRoot
$src    = Join-Path $root 'src'
$tmpDir = Join-Path $root 'flow-only-tmp'
$outZip = Join-Path $root 'EppcDemoSetup.zip'

# Clean previous build
if (Test-Path $tmpDir) { Remove-Item $tmpDir -Recurse -Force }
if (Test-Path $outZip) { Remove-Item $outZip -Force }

# Create the trimmed solution folder structure
New-Item -ItemType Directory -Force -Path (Join-Path $tmpDir 'Workflows') | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $tmpDir 'Other')     | Out-Null

# ── Solution.xml: flow (type=29) + connection references (type=10016) only
$solutionXml = @'
<?xml version="1.0" encoding="utf-8"?>
<ImportExportXml version="9.2.26064.138" SolutionPackageVersion="9.2" languagecode="1033" generatedBy="CrmLive" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
  <SolutionManifest>
    <UniqueName>EppcDemoSetup</UniqueName>
    <LocalizedNames>
      <LocalizedName description="EPPC Demo Setup (flow-only)" languagecode="1033" />
    </LocalizedNames>
    <Descriptions>
      <Description description="Flow-only solution: the EPPC Demo Setup cloud flow and its Outlook + Dataverse connection references. Use this when the full EppcTimeTracker solution cannot be imported." languagecode="1033" />
    </Descriptions>
    <Version>1.0.0.0</Version>
    <Managed>0</Managed>
    <Publisher>
      <UniqueName>esvdemo</UniqueName>
      <LocalizedNames>
        <LocalizedName description="ESV Demo" languagecode="1033" />
      </LocalizedNames>
      <Descriptions>
        <Description description="Publisher for the EPPC time-tracker keynote demo." languagecode="1033" />
      </Descriptions>
      <EMailAddress xsi:nil="true"></EMailAddress>
      <SupportingWebsiteUrl xsi:nil="true"></SupportingWebsiteUrl>
      <CustomizationPrefix>esv</CustomizationPrefix>
      <CustomizationOptionValuePrefix>72814</CustomizationOptionValuePrefix>
      <Addresses />
    </Publisher>
    <RootComponents>
      <RootComponent type="29" id="{8f3a1c20-7b44-4e91-9c2a-1a2b3c4d5e6f}" behavior="0" />
    </RootComponents>
    <MissingDependencies />
  </SolutionManifest>
</ImportExportXml>
'@
Set-Content -Path (Join-Path $tmpDir 'Other\Solution.xml') -Value $solutionXml -Encoding UTF8

# ── Customizations.xml: connection references only (no entities, app, MCP, etc.)
$customizationsXml = @'
<?xml version="1.0" encoding="utf-8"?>
<ImportExportXml xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
  <Entities />
  <Roles />
  <Workflows />
  <FieldSecurityProfiles />
  <Templates />
  <EntityMaps />
  <EntityRelationships />
  <OrganizationSettings />
  <optionsets />
  <WebResources />
  <CustomControls />
  <AppModuleSiteMaps />
  <AppModules />
  <EntityDataProviders />
  <connectionreferences>
    <connectionreference connectionreferencelogicalname="esv_demosetupoutlook">
      <connectionreferencedisplayname>EPPC Demo Setup - Office 365 Outlook</connectionreferencedisplayname>
      <connectorid>/providers/Microsoft.PowerApps/apis/shared_office365</connectorid>
      <iscustomizable>1</iscustomizable>
      <statecode>0</statecode>
      <statuscode>1</statuscode>
    </connectionreference>
    <connectionreference connectionreferencelogicalname="esv_demosetupdataverse">
      <connectionreferencedisplayname>EPPC Demo Setup - Microsoft Dataverse</connectionreferencedisplayname>
      <connectorid>/providers/Microsoft.PowerApps/apis/shared_commondataserviceforapps</connectorid>
      <iscustomizable>1</iscustomizable>
      <statecode>0</statecode>
      <statuscode>1</statuscode>
    </connectionreference>
  </connectionreferences>
  <Languages>
    <Language>1033</Language>
  </Languages>
</ImportExportXml>
'@
Set-Content -Path (Join-Path $tmpDir 'Other\Customizations.xml') -Value $customizationsXml -Encoding UTF8

# ── Copy the workflow files from the main solution source
$wfGuid = '8f3a1c20-7b44-4e91-9c2a-1a2b3c4d5e6f'
$wfJson = "EppcDemoSetup-$wfGuid.json"
$wfData = "$wfJson.data.xml"

$srcWf = Join-Path $src 'Workflows'
Copy-Item (Join-Path $srcWf $wfJson) (Join-Path $tmpDir "Workflows\$wfJson")
Copy-Item (Join-Path $srcWf $wfData) (Join-Path $tmpDir "Workflows\$wfData")

# ── [Content_Types].xml (required by the solution zip format)
$contentTypes = @'
<?xml version="1.0" encoding="utf-8"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="xml" ContentType="application/octet-stream" />
  <Default Extension="json" ContentType="application/octet-stream" />
</Types>
'@
Set-Content -LiteralPath (Join-Path $tmpDir '[Content_Types].xml') -Value $contentTypes

# ── Pack into a zip
Compress-Archive -Path (Join-Path $tmpDir '*') -DestinationPath $outZip -Force
Write-Host "Flow-only solution written to: $outZip" -ForegroundColor Green

# Clean up temp directory
Remove-Item $tmpDir -Recurse -Force

Write-Host @"

Next steps:
  1. pac solution import --path solution\EppcDemoSetup.zip --activate-plugins
  2. Open the flow in Power Automate
  3. Bind esv_demosetupoutlook -> your Office 365 Outlook connection
  4. Bind esv_demosetupdataverse -> your Dataverse connection
  5. Turn on the flow
"@
