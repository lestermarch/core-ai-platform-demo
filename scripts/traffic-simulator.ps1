<#
.SYNOPSIS
  Generate mixed traffic against the Foundry agents via APIM for the demo.

.DESCRIPTION
  Reads prompt corpora from scripts/prompts/*.json (benign / edge_case /
  refusal_bait), acquires a fresh AAD token (azure-cli) and per-API subscription
  keys from the live APIM, then POSTs Responses API requests through APIM at:

    POST  {APIM_GATEWAY_URL}/{api}/openai/v1/responses
    Body  { "input": "...", "agent_reference": { "type": "agent_reference",
                                                 "name": "<agent-name>" } }

  Each request carries an x-correlation-id so it can be tracked in App Insights.

  APIM authenticates to the Foundry agent endpoint with its system-assigned
  managed identity (audience https://ai.azure.com). The Authorization header
  on the inbound request only satisfies APIM's "missing bearer" gate.

.PARAMETER DurationMinutes
  How long to run for. Default 5.

.PARAMETER OnlyApi
  Send traffic to only one API. Default = both.

.PARAMETER DryRun
  Print what would be sent but do not call APIM.

.PARAMETER MaxRequests
  Hard cap on requests (defence against runaway loops). Default 500.

.EXAMPLE
  pwsh ./scripts/traffic-simulator.ps1 -DurationMinutes 10

.EXAMPLE
  pwsh ./scripts/traffic-simulator.ps1 -OnlyApi policy-navigator -DryRun
#>
[CmdletBinding()]
param(
  [int]$DurationMinutes = 5,
  [ValidateSet('policy-navigator','letter-rewriter','both')]
  [string]$OnlyApi = 'both',
  [ValidateSet('apim','direct','auto')]
  [string]$AuthMode = 'auto',
  [switch]$DryRun,
  [int]$MaxRequests = 500
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$promptsDir = Join-Path $repoRoot 'scripts/prompts'

function Get-AzdEnvValue([string]$key) {
  $line = (azd env get-values --cwd $repoRoot 2>$null) | Where-Object { $_ -like "$key=*" } | Select-Object -First 1
  if (-not $line) { return $null }
  return ($line -replace "^$key=",'') -replace '^"','' -replace '"$',''
}

$apimGateway = Get-AzdEnvValue 'APIM_GATEWAY_URL'
$subId       = Get-AzdEnvValue 'AZURE_SUBSCRIPTION_ID'
$rg          = Get-AzdEnvValue 'AZURE_RESOURCE_GROUP'
$apimName    = Get-AzdEnvValue 'APIM_NAME'
$foundryName = Get-AzdEnvValue 'FOUNDRY_NAME'
if (-not $apimName) { $apimName = (Get-AzdEnvValue 'APIM_SERVICE_NAME') }

if (-not $apimGateway -or -not $subId -or -not $rg -or -not $apimName -or -not $foundryName) {
  throw "Missing required azd env values. Need APIM_GATEWAY_URL, AZURE_SUBSCRIPTION_ID, AZURE_RESOURCE_GROUP, APIM_NAME, FOUNDRY_NAME."
}

$foundryAgentRoot = "https://$foundryName.services.ai.azure.com/api/projects"

Write-Host "APIM gateway   : $apimGateway"
Write-Host "Foundry direct : $foundryAgentRoot/<project>/openai/v1/responses"
Write-Host "Subscription   : $subId"
Write-Host "RG / APIM      : $rg / $apimName"
Write-Host "Auth mode      : $AuthMode"

function Get-ApimSubKey([string]$sid) {
  $uri = "https://management.azure.com/subscriptions/$subId/resourceGroups/$rg/providers/Microsoft.ApiManagement/service/$apimName/subscriptions/$sid/listSecrets?api-version=2024-05-01"
  return (az rest --method post --uri $uri --query primaryKey -o tsv)
}

# Acquire a (mostly cosmetic) AAD token to satisfy APIM's Authorization gate.
$callerToken = (az account get-access-token --resource 'https://ai.azure.com' --query accessToken -o tsv)
if (-not $callerToken) { throw "az account get-access-token failed. Run 'az login' first." }

$apis = @()
if ($OnlyApi -in @('policy-navigator','both')) {
  $apis += [pscustomobject]@{
    Name      = 'policy-navigator'
    AgentName = 'policy-navigator'
    SubKey    = (Get-ApimSubKey 'policy-navigator-sub')
    Prompts   = Get-Content (Join-Path $promptsDir 'policy-navigator.json') -Raw | ConvertFrom-Json
  }
}
if ($OnlyApi -in @('letter-rewriter','both')) {
  $apis += [pscustomobject]@{
    Name      = 'letter-rewriter'
    AgentName = 'letter-rewriter'
    SubKey    = (Get-ApimSubKey 'letter-rewriter-sub')
    Prompts   = Get-Content (Join-Path $promptsDir 'letter-rewriter.json') -Raw | ConvertFrom-Json
  }
}

function Get-MixedPrompt($corpus) {
  $r = Get-Random -Minimum 1 -Maximum 101
  $bucket = if     ($r -le 60)  { 'benign' }
            elseif ($r -le 90)  { 'edge_case' }
            else                { 'refusal_bait' }
  $list = $corpus.$bucket
  if (-not $list -or $list.Count -eq 0) { $list = $corpus.benign }
  return [pscustomobject]@{ Bucket = $bucket; Text = ($list | Get-Random) }
}

$runStart = Get-Date
$runEnd   = $runStart.AddMinutes($DurationMinutes)
$sent     = 0
$ok       = 0
$fail     = 0
Write-Host ""
Write-Host "Run starts $($runStart.ToString('o')) — ends $($runEnd.ToString('o'))"
Write-Host "Mix per request: 60% benign / 30% edge_case / 10% refusal_bait"
Write-Host ""

while ((Get-Date) -lt $runEnd -and $sent -lt $MaxRequests) {
  # Burst of 5–8 requests, then a quieter trickle.
  $burst = Get-Random -Minimum 5 -Maximum 9
  for ($i = 0; $i -lt $burst -and (Get-Date) -lt $runEnd -and $sent -lt $MaxRequests; $i++) {
    $api = $apis | Get-Random
    $p   = Get-MixedPrompt $api.Prompts
    $cid = [guid]::NewGuid().ToString()
    $body = @{
      input = $p.Text
      agent_reference = @{ type = 'agent_reference'; name = $api.AgentName }
    } | ConvertTo-Json -Depth 5 -Compress

    $sent++
    if ($DryRun) {
      Write-Host ("[{0:HH:mm:ss}] DRY  {1,-16} {2,-12} cid={3}  '{4}'" -f (Get-Date), $api.Name, $p.Bucket, $cid, ($p.Text.Substring(0,[Math]::Min(60,$p.Text.Length))))
      continue
    }

    $tmp = New-TemporaryFile
    Set-Content $tmp $body -Encoding UTF8 -NoNewline
    $sw = [System.Diagnostics.Stopwatch]::StartNew()

    function Invoke-Apim {
      param($api, $cid, $tmp)
      $url = "$apimGateway/$($api.Name)/openai/v1/responses"
      return (& curl.exe -s -o NUL -w '%{http_code}' -X POST $url `
        -H ("Ocp-Apim-Subscription-Key: " + $api.SubKey) `
        -H ("Authorization: Bearer " + $callerToken) `
        -H ("x-correlation-id: " + $cid) `
        -H 'Content-Type: application/json' `
        --data-binary "@$tmp")
    }
    function Invoke-Direct {
      param($api, $cid, $tmp)
      $url = "$foundryAgentRoot/$($api.AgentName)/openai/v1/responses"
      return (& curl.exe -s -o NUL -w '%{http_code}' -X POST $url `
        -H ("Authorization: Bearer " + $callerToken) `
        -H ("x-correlation-id: " + $cid) `
        -H 'Content-Type: application/json' `
        --data-binary "@$tmp")
    }

    $route = $AuthMode
    if ($route -eq 'apim' -or $route -eq 'auto') {
      $http = Invoke-Apim $api $cid $tmp
      if ($http -eq '401' -and $AuthMode -eq 'auto') {
        $http = Invoke-Direct $api $cid $tmp
        $route = 'direct(fallback)'
      } else {
        $route = 'apim'
      }
    } else {
      $http = Invoke-Direct $api $cid $tmp
      $route = 'direct'
    }
    $sw.Stop()
    Remove-Item $tmp -ErrorAction SilentlyContinue

    if ($http -eq '200') { $ok++ } else { $fail++ }
    Write-Host ("[{0:HH:mm:ss}] {1}  {2,-16} {3,-12} {4,5}ms via={5,-17} cid={6}" -f (Get-Date), $http, $api.Name, $p.Bucket, $sw.ElapsedMilliseconds, $route, $cid)
    Start-Sleep -Milliseconds (Get-Random -Minimum 2000 -Maximum 5000)
  }

  # Trickle pause between bursts.
  if ((Get-Date) -lt $runEnd) {
    $pause = Get-Random -Minimum 8 -Maximum 25
    Write-Host ("[{0:HH:mm:ss}] -- pause {1}s --" -f (Get-Date), $pause)
    Start-Sleep -Seconds $pause
  }
}

Write-Host ""
Write-Host ("Done. sent={0}  ok={1}  fail={2}  window={3:HH:mm:ss}–{4:HH:mm:ss}" -f $sent,$ok,$fail,$runStart,(Get-Date))
Write-Host ""
Write-Host "App Insights KQL — paste in the dwp-aidemo-appi-* workspace:"
Write-Host "-----------------------------------------------------------"
@"
traces
| where timestamp between (datetime($($runStart.ToUniversalTime().ToString('o'))) .. datetime($((Get-Date).ToUniversalTime().AddMinutes(5).ToString('o'))))
| where customDimensions["Service Type"] == "ApiManagement"
| extend cid = tostring(customDimensions["x-correlation-id"])
| project timestamp, severityLevel, message, operation_Name, cid, customDimensions
| order by timestamp asc
"@
Write-Host ""
Write-Host "// LLM prompt/response payloads (requires APIM largeLanguageModel diag):"
@"
traces
| where timestamp > ago(15m)
| where message has "LLMRequest" or message has "LLMResponse" or customDimensions has "messages"
| project timestamp, message, customDimensions
| take 50
"@
