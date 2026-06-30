<#
  _auth.ps1 — Dataverse token helper (device-code, cached refresh token).
  Dot-source this from provisioning / seed scripts:  . "$PSScriptRoot\_auth.ps1"
  Then:  $tok = Get-DataverseToken -EnvUrl "https://your-env.crm.dynamics.com/"
  Use:   Invoke-Dataverse -EnvUrl ... -Token $tok -Method GET -Path "WhoAmI"

  Auth uses the Azure CLI public client (well-known, supports device code to Dataverse).
  Refresh token is cached at .secrets/<host>.refresh (gitignored) so subsequent runs are silent.
#>

$TenantId = $env:DATAVERSE_TENANT_ID; if (-not $TenantId) { $TenantId = 'organizations' }  # multi-tenant device-code auth; set DATAVERSE_TENANT_ID (or edit here) to pin to your Entra tenant
$ClientId = '04b07795-8ddb-461a-bbee-02f9e1bf7b46'  # Azure CLI public client
$SecretsDir = Join-Path $PSScriptRoot '..\.secrets'

function Get-DataverseToken {
  param([Parameter(Mandatory)][string]$EnvUrl)
  $resource = $EnvUrl.TrimEnd('/')
  $scope = "$resource/.default offline_access openid profile"
  $envHost = ([Uri]$resource).Host
  New-Item -ItemType Directory -Force -Path $SecretsDir | Out-Null
  $cacheFile = Join-Path $SecretsDir "$envHost.refresh"
  $tokenUrl = "https://login.microsoftonline.com/$TenantId/oauth2/v2.0/token"

  # 1) Try cached refresh token (silent)
  if (Test-Path $cacheFile) {
    try {
      $rt = Get-Content $cacheFile -Raw
      $body = @{ client_id=$ClientId; grant_type='refresh_token'; refresh_token=$rt; scope=$scope }
      $resp = Invoke-RestMethod -Method POST -Uri $tokenUrl -Body $body -ContentType 'application/x-www-form-urlencoded'
      if ($resp.refresh_token) { Set-Content -Path $cacheFile -Value $resp.refresh_token -NoNewline }
      return $resp.access_token
    } catch { Write-Host "Cached token failed, falling back to device code..." -ForegroundColor Yellow }
  }

  # 2) Device code flow
  $dcUrl = "https://login.microsoftonline.com/$TenantId/oauth2/v2.0/devicecode"
  $dc = Invoke-RestMethod -Method POST -Uri $dcUrl -Body @{ client_id=$ClientId; scope=$scope } -ContentType 'application/x-www-form-urlencoded'
  Write-Host "`n==== SIGN IN ====" -ForegroundColor Cyan
  Write-Host $dc.message -ForegroundColor Cyan
  try { Start-Process $dc.verification_uri } catch {}
  $deadline = (Get-Date).AddSeconds([int]$dc.expires_in)
  while ((Get-Date) -lt $deadline) {
    Start-Sleep -Seconds ([int]$dc.interval)
    try {
      $body = @{ client_id=$ClientId; grant_type='urn:ietf:params:oauth:grant-type:device_code'; device_code=$dc.device_code }
      $resp = Invoke-RestMethod -Method POST -Uri $tokenUrl -Body $body -ContentType 'application/x-www-form-urlencoded'
      if ($resp.refresh_token) { Set-Content -Path $cacheFile -Value $resp.refresh_token -NoNewline }
      Write-Host "Authenticated.`n" -ForegroundColor Green
      return $resp.access_token
    } catch {
      $err = $_.ErrorDetails.Message | ConvertFrom-Json -ErrorAction SilentlyContinue
      if ($err.error -eq 'authorization_pending') { continue }
      if ($err.error -eq 'slow_down') { Start-Sleep -Seconds 3; continue }
      throw "Device code auth failed: $($err.error_description ?? $_.Exception.Message)"
    }
  }
  throw "Device code expired before sign-in completed."
}

function Invoke-Dataverse {
  param(
    [Parameter(Mandatory)][string]$EnvUrl,
    [Parameter(Mandatory)][string]$Token,
    [string]$Method = 'GET',
    [Parameter(Mandatory)][string]$Path,   # relative to /api/data/v9.2/
    $Body = $null,
    [hashtable]$ExtraHeaders = @{}
  )
  $base = $EnvUrl.TrimEnd('/') + '/api/data/v9.2/'
  $uri = if ($Path -match '^https?://') { $Path } else { $base + $Path }
  $headers = @{
    Authorization     = "Bearer $Token"
    'OData-MaxVersion'= '4.0'
    'OData-Version'   = '4.0'
    Accept            = 'application/json'
    'Content-Type'    = 'application/json; charset=utf-8'
  }
  foreach ($k in $ExtraHeaders.Keys) { $headers[$k] = $ExtraHeaders[$k] }
  $json = if ($null -ne $Body) { ($Body | ConvertTo-Json -Depth 30) } else { $null }
  return Invoke-RestMethod -Method $Method -Uri $uri -Headers $headers -Body $json
}
