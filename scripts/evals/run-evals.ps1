<#
.SYNOPSIS
  Orchestrates registration of eval datasets, the custom govuk-plain-english
  evaluator, and (optionally) triggering eval runs against the two demo agents.

.DESCRIPTION
  Loads the active azd environment so the Python scripts can read FOUNDRY_ENDPOINT,
  FOUNDRY_NAME, AZURE_SUBSCRIPTION_ID and AZURE_RESOURCE_GROUP, then dispatches
  to the Python scripts in this folder.

  Requires Python 3.12+ and `pip install -r scripts/evals/requirements.txt`.

.PARAMETER Action
  One of: datasets, evaluators, run, all. Default: all.

.PARAMETER Version
  Dataset/evaluator version label. Default: yyyy.MM.dd.

.PARAMETER Project
  policy-navigator, letter-rewriter, or all. Default: all.

.PARAMETER Connection
  Name of an account-scoped AzureStorageAccount connection in the Foundry
  project. Required if the project default connection is container-scoped.

.EXAMPLE
  ./scripts/evals/run-evals.ps1 -Action all

.EXAMPLE
  ./scripts/evals/run-evals.ps1 -Action run -Version 2026.06.17
#>
[CmdletBinding()]
param(
    [ValidateSet('datasets','evaluators','run','all')]
    [string] $Action = 'all',

    [string] $Version = (Get-Date -Format 'yyyy.MM.dd'),

    [ValidateSet('policy-navigator','letter-rewriter','all')]
    [string] $Project = 'all',

    [string] $Connection,

    [string] $Python = 'py'
)

$ErrorActionPreference = 'Stop'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

# Load azd environment values into the current process so Python sees them.
$envValues = & azd env get-values 2>$null
if (-not $envValues) {
    throw "Could not read azd environment. Run 'azd env select <name>' first."
}
foreach ($line in $envValues) {
    if ($line -match '^([A-Z0-9_]+)="?(.*?)"?$') {
        [Environment]::SetEnvironmentVariable($Matches[1], $Matches[2], 'Process')
    }
}

if (-not $env:FOUNDRY_ENDPOINT) {
    throw "FOUNDRY_ENDPOINT not present in azd env. Did 'azd up' complete?"
}

Push-Location $scriptDir
try {
    if ($Action -in 'datasets','all') {
        $args = @('register_datasets.py', '--version', $Version, '--project', $Project)
        if ($Connection) { $args += @('--connection', $Connection) }
        & $Python -3.12 @args
        if ($LASTEXITCODE -ne 0) { throw "register_datasets.py exited $LASTEXITCODE" }
    }

    if ($Action -in 'evaluators','all') {
        & $Python -3.12 register_evaluators.py --version $Version --project $Project
        if ($LASTEXITCODE -ne 0) { throw "register_evaluators.py exited $LASTEXITCODE" }
    }

    if ($Action -in 'run','all') {
        & $Python -3.12 run_eval.py --dataset-version $Version --evaluator-version $Version --project $Project
        if ($LASTEXITCODE -ne 0) { throw "run_eval.py exited $LASTEXITCODE" }
    }
}
finally {
    Pop-Location
}
