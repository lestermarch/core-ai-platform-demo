$ErrorActionPreference = 'Continue'

$Failures = [System.Collections.Generic.List[string]]::new()

function Get-AzdEnvironmentValues {
    $values = @{}
    try {
        $output = azd env get-values 2>$null
        if ($LASTEXITCODE -eq 0 -and $output) {
            foreach ($line in $output) {
                if ($line -match '^\s*([^=]+)=(.*)\s*$') {
                    $values[$Matches[1].Trim()] = $Matches[2].Trim().Trim('"')
                }
            }
        }
    }
    catch {
        Write-Warning "Could not read azd environment values: $($_.Exception.Message)"
    }
    return $values
}

$AzdValues = Get-AzdEnvironmentValues

function Get-ConfigValue {
    param([Parameter(Mandatory = $true)][string] $Name)
    if ($envValue = [Environment]::GetEnvironmentVariable($Name)) { return $envValue }
    if ($AzdValues.ContainsKey($Name) -and $AzdValues[$Name]) { return $AzdValues[$Name] }
    return ''
}

function Test-HttpEndpoint {
    param(
        [Parameter(Mandatory = $true)][string] $Name,
        [Parameter(Mandatory = $true)][string] $Uri,
        [int] $ExpectedStatus = 200
    )

    try {
        Write-Host "Testing ${Name}: $Uri"
        $response = Invoke-WebRequest -Uri $Uri -UseBasicParsing -TimeoutSec 30
        if ([int]$response.StatusCode -eq $ExpectedStatus) {
            Write-Host "PASS $Name returned HTTP $($response.StatusCode)" -ForegroundColor Green
            return $true
        }
        $Failures.Add("$Name returned HTTP $($response.StatusCode), expected $ExpectedStatus")
    }
    catch {
        $Failures.Add("$Name failed: $($_.Exception.Message)")
    }
    return $false
}

$WebAppName = Get-ConfigValue 'WEB_APP_NAME'
$FunctionAppName = Get-ConfigValue 'FUNCTION_APP_NAME'
$ApimGatewayUrl = (Get-ConfigValue 'APIM_GATEWAY_URL').TrimEnd('/')
$FoundryEndpoint = (Get-ConfigValue 'FOUNDRY_ENDPOINT').TrimEnd('/')

$WebAppUrl = if ($WebAppName) { "https://$WebAppName.azurewebsites.net" } else { Get-ConfigValue 'WEB_APP_URL' }
$FunctionUrl = if ($FunctionAppName) { "https://$FunctionAppName.azurewebsites.net" } else { '' }

Write-Host ""
Write-Host "DWP Foundry demo post-deploy smoke tests" -ForegroundColor Cyan
Write-Host "Web app URL: $WebAppUrl"

if ($WebAppUrl) {
    Test-HttpEndpoint 'web /healthz' "$WebAppUrl/healthz" 200 | Out-Null
}
else {
    $Failures.Add('WEB_APP_NAME or WEB_APP_URL is not set; skipped web smoke test.')
}

Write-Host "Function URL: $FunctionUrl"
if ($FunctionUrl) {
    Test-HttpEndpoint 'function get-case-stub' "$FunctionUrl/api/get-case-stub?caseId=UC-1001" 200 | Out-Null
}
else {
    $Failures.Add('FUNCTION_APP_NAME is not set; skipped Function smoke test.')
}

Write-Host ""
Write-Host "============================================================" -ForegroundColor Green
Write-Host "Demo ready" -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Green
Write-Host "Start page:        $WebAppUrl"
Write-Host "Policy navigator: $WebAppUrl/search-policy-guidance"
Write-Host "Letter rewriter:  $WebAppUrl/rewrite-letter"
Write-Host "APIM gateway:     $ApimGatewayUrl"
Write-Host "Foundry endpoint: $FoundryEndpoint"
Write-Host "Run script:        ./demo-scripts/run-demo.md"

if ($Failures.Count -gt 0) {
    Write-Host ""
    Write-Host "Smoke-test warnings:" -ForegroundColor Yellow
    $Failures | ForEach-Object { Write-Host " - $_" -ForegroundColor Yellow }
}
