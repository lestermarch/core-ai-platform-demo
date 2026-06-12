$ErrorActionPreference = 'Continue'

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

$azdValues = Get-AzdEnvironmentValues
$clientId = $env:ENTRA_CLIENT_ID
if (-not $clientId -and $azdValues.ContainsKey('ENTRA_CLIENT_ID')) {
    $clientId = $azdValues['ENTRA_CLIENT_ID']
}

Write-Host "This will permanently delete the azd environment resources with:"
Write-Host "  azd down --force --purge"
if ($clientId) {
    Write-Host "It will also delete Entra app registration: $clientId"
}

$confirmation = Read-Host "Type 'delete dwp demo' to continue"
if ($confirmation -ne 'delete dwp demo') {
    Write-Host "Teardown cancelled."
    exit 0
}

if ($clientId) {
    Write-Host "Deleting Entra app registration $clientId"
    az ad app delete --id $clientId --only-show-errors
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "Could not delete Entra app registration $clientId. Continue with azd down."
    }
}
else {
    Write-Warning "ENTRA_CLIENT_ID not set; skipping Entra app registration cleanup."
}

azd down --force --purge
exit $LASTEXITCODE
