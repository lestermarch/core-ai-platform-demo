$ErrorActionPreference = 'Continue'

$Failures = [System.Collections.Generic.List[string]]::new()
$Todos = [System.Collections.Generic.List[string]]::new()
$RepoRoot = Split-Path -Parent $PSScriptRoot
$DownloadRoot = Join-Path $RepoRoot '.azd-hook-cache'

function Write-Step {
    param([string] $Message)
    Write-Host ""
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Add-Failure {
    param([string] $Area, [string] $Message)
    $Failures.Add("${Area}: ${Message}")
    Write-Warning "${Area}: ${Message}"
}

function Add-Todo {
    param([string] $Message)
    $Todos.Add($Message)
    Write-Warning "TODO: $Message"
}

function Get-AzdEnvironmentValues {
    $values = @{}
    try {
        $output = azd env get-values 2>$null
        if ($LASTEXITCODE -eq 0 -and $output) {
            foreach ($line in $output) {
                if ($line -match '^\s*([^=]+)=(.*)\s*$') {
                    $name = $Matches[1].Trim()
                    $value = $Matches[2].Trim().Trim('"')
                    $values[$name] = $value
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
    param(
        [Parameter(Mandatory = $true)][string] $Name,
        [string] $Default = ''
    )
    if ($envValue = [Environment]::GetEnvironmentVariable($Name)) { return $envValue }
    if ($AzdValues.ContainsKey($Name) -and $AzdValues[$Name]) { return $AzdValues[$Name] }
    return $Default
}

function Invoke-AzCli {
    param(
        [Parameter(Mandatory = $true)][string] $Area,
        [Parameter(Mandatory = $true)][string[]] $Arguments,
        [switch] $AsJson
    )

    try {
        $output = & az @Arguments 2>&1
        if ($LASTEXITCODE -ne 0) {
            Add-Failure $Area ($output -join "`n")
            return $null
        }

        if ($AsJson -and $output) {
            return ($output -join "`n" | ConvertFrom-Json)
        }
        return $output
    }
    catch {
        Add-Failure $Area $_.Exception.Message
        return $null
    }
}

function Get-SubscriptionId {
    $account = Invoke-AzCli 'Azure account lookup' @('account', 'show', '--only-show-errors', '--output', 'json') -AsJson
    if ($account) { return $account.id }
    return ''
}

function Get-SafeFileNameFromUrl {
    param([Parameter(Mandatory = $true)][string] $Url)
    try {
        $uri = [Uri]$Url
        $fileName = [System.IO.Path]::GetFileName($uri.LocalPath)
        if ([string]::IsNullOrWhiteSpace($fileName)) {
            $hashBytes = [System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes($Url))
            $fileName = "policy-doc-$([Convert]::ToHexString($hashBytes).Substring(0, 12)).html"
        }
        return ($fileName -replace '[^A-Za-z0-9._-]', '-')
    }
    catch {
        $hashBytes = [System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes($Url))
        return "policy-doc-$([Convert]::ToHexString($hashBytes).Substring(0, 12)).html"
    }
}

function ConvertTo-CosmosAuthorizationHeader {
    param([Parameter(Mandatory = $true)][string] $AccessToken)
    return [System.Net.WebUtility]::UrlEncode("type=aad&ver=1.0&sig=$AccessToken")
}

$ResourceGroup = Get-ConfigValue 'AZURE_RESOURCE_GROUP'
$Location = Get-ConfigValue 'AZURE_LOCATION' 'swedencentral'
$FoundryName = Get-ConfigValue 'FOUNDRY_NAME'
$FoundryEndpoint = (Get-ConfigValue 'FOUNDRY_ENDPOINT').TrimEnd('/')
$SearchName = Get-ConfigValue 'AI_SEARCH_NAME'
$SearchEndpoint = (Get-ConfigValue 'AI_SEARCH_ENDPOINT').TrimEnd('/')
$StorageAccountName = Get-ConfigValue 'STORAGE_ACCOUNT_NAME'
$CosmosAccountName = Get-ConfigValue 'COSMOS_ACCOUNT_NAME'
$CosmosDatabase = Get-ConfigValue 'COSMOS_DATABASE' 'aidemo'
$ApimName = Get-ConfigValue 'APIM_NAME'
$ApimGatewayUrl = (Get-ConfigValue 'APIM_GATEWAY_URL').TrimEnd('/')
$ApiCenterName = Get-ConfigValue 'API_CENTER_NAME'
$WebAppName = Get-ConfigValue 'WEB_APP_NAME'
$FunctionAppName = Get-ConfigValue 'FUNCTION_APP_NAME'
$TenantId = Get-ConfigValue 'AZURE_TENANT_ID'
$ContentSafetyEndpoint = (Get-ConfigValue 'CONTENT_SAFETY_ENDPOINT').TrimEnd('/')
$AppInsightsKey = Get-ConfigValue 'APPINSIGHTS_INSTRUMENTATIONKEY'
$ApplicationInsightsConnectionString = Get-ConfigValue 'APPLICATIONINSIGHTS_CONNECTION_STRING'
$SubscriptionId = Get-SubscriptionId

if (-not $TenantId) {
    $account = Invoke-AzCli 'Azure tenant lookup' @('account', 'show', '--only-show-errors', '--output', 'json') -AsJson
    if ($account) { $TenantId = $account.tenantId }
}

if (-not $AppInsightsKey -and $ApplicationInsightsConnectionString -match 'InstrumentationKey=([^;]+)') {
    $AppInsightsKey = $Matches[1]
}

Write-Host "DWP Foundry demo post-provision hook"
Write-Host "Resource group: $ResourceGroup"
Write-Host "Location:       $Location"

Write-Step 'Uploading seed policy documents to Blob Storage'
try {
    $seedFile = Join-Path $RepoRoot 'data\policy-docs-seed.md'
    if (-not (Test-Path $seedFile)) {
        Add-Failure 'Policy document upload' "Missing seed file: $seedFile"
    }
    elseif (-not $StorageAccountName) {
        Add-Failure 'Policy document upload' 'STORAGE_ACCOUNT_NAME is not set.'
    }
    else {
        New-Item -ItemType Directory -Force -Path $DownloadRoot | Out-Null
        $seedContent = Get-Content $seedFile -Raw
        $urls = [regex]::Matches($seedContent, 'https?://[^\s\)\]>"'']+') | ForEach-Object { $_.Value } | Sort-Object -Unique
        foreach ($url in $urls) {
            try {
                $fileName = Get-SafeFileNameFromUrl $url
                $localFile = Join-Path $DownloadRoot $fileName
                Write-Host "Downloading $url"
                Invoke-WebRequest -Uri $url -OutFile $localFile -UseBasicParsing -MaximumRedirection 5
                Write-Host "Uploading policy-docs/$fileName"
                Invoke-AzCli 'Policy document upload' @(
                    'storage', 'blob', 'upload',
                    '--only-show-errors',
                    '--auth-mode', 'login',
                    '--account-name', $StorageAccountName,
                    '--container-name', 'policy-docs',
                    '--name', "policy-docs/$fileName",
                    '--file', $localFile,
                    '--overwrite', 'true',
                    '--output', 'none'
                ) | Out-Null
            }
            catch {
                Add-Failure 'Policy document upload' "Failed for $url - $($_.Exception.Message)"
            }
        }
    }
}
catch {
    Add-Failure 'Policy document upload' $_.Exception.Message
}
finally {
    if (Test-Path $DownloadRoot) { Remove-Item -Path $DownloadRoot -Recurse -Force -ErrorAction SilentlyContinue }
}

Write-Step 'Seeding Cosmos DB case-stub items'
try {
    $caseSeedFile = Join-Path $RepoRoot 'data\case-stub-seed.json'
    if (-not (Test-Path $caseSeedFile)) {
        Add-Failure 'Cosmos case-stub seed' "Missing seed file: $caseSeedFile"
    }
    elseif (-not $CosmosAccountName) {
        Add-Failure 'Cosmos case-stub seed' 'COSMOS_ACCOUNT_NAME is not set.'
    }
    else {
        $tokenResponse = Invoke-AzCli 'Cosmos token' @(
            'account', 'get-access-token',
            '--only-show-errors',
            '--resource', "https://$CosmosAccountName.documents.azure.com",
            '--output', 'json'
        ) -AsJson

        if (-not $tokenResponse -or -not $tokenResponse.accessToken) {
            Add-Failure 'Cosmos case-stub seed' 'Could not acquire Cosmos DB data-plane token.'
        }
        else {
            $items = Get-Content $caseSeedFile -Raw | ConvertFrom-Json
            if ($items -isnot [array]) { $items = @($items) }
            $authHeader = ConvertTo-CosmosAuthorizationHeader $tokenResponse.accessToken
            $cosmosUri = "https://$CosmosAccountName.documents.azure.com/dbs/$CosmosDatabase/colls/case-stub/docs"
            foreach ($item in $items) {
                try {
                    $caseId = $item.caseId
                    if (-not $caseId) { $caseId = $item.id }
                    if (-not $caseId) {
                        Add-Failure 'Cosmos case-stub seed' 'Skipping item without caseId or id.'
                        continue
                    }

                    $utcDate = (Get-Date).ToUniversalTime().ToString('r')
                    $headers = @{
                        Authorization = $authHeader
                        'x-ms-date' = $utcDate
                        'x-ms-version' = '2018-12-31'
                        'x-ms-documentdb-is-upsert' = 'true'
                        'x-ms-documentdb-partitionkey' = "[`"$caseId`"]"
                    }
                    Invoke-RestMethod -Method Post -Uri $cosmosUri -Headers $headers -ContentType 'application/json' -Body ($item | ConvertTo-Json -Depth 20 -Compress) | Out-Null
                    Write-Host "Upserted case-stub item $caseId"
                }
                catch {
                    Add-Failure 'Cosmos case-stub seed' "Failed to upsert item: $($_.Exception.Message)"
                }
            }
        }
    }
}
catch {
    Add-Failure 'Cosmos case-stub seed' $_.Exception.Message
}

Write-Step 'Registering Entra app for Letter Rewriter sign-in'
try {
    if (-not $WebAppName -or -not $ResourceGroup) {
        Add-Failure 'Entra app registration' 'WEB_APP_NAME or AZURE_RESOURCE_GROUP is not set.'
    }
    else {
        $displayName = 'DWP AI Demo - Letter Rewriter'
        $webAppUrl = "https://$WebAppName.azurewebsites.net"
        $redirectUri = "$webAppUrl/auth/callback"
        $existingApps = Invoke-AzCli 'Entra app lookup' @(
            'ad', 'app', 'list',
            '--only-show-errors',
            '--display-name', $displayName,
            '--output', 'json'
        ) -AsJson

        $app = $null
        if ($existingApps -and $existingApps.Count -gt 0) { $app = $existingApps[0] }
        if (-not $app) {
            $app = Invoke-AzCli 'Entra app create' @(
                'ad', 'app', 'create',
                '--only-show-errors',
                '--display-name', $displayName,
                '--web-redirect-uris', $redirectUri,
                '--sign-in-audience', 'AzureADMyOrg',
                '--output', 'json'
            ) -AsJson
        }
        else {
            Write-Host "Reusing existing app registration $($app.appId)"
            Invoke-AzCli 'Entra app redirect update' @(
                'ad', 'app', 'update',
                '--only-show-errors',
                '--id', $app.appId,
                '--web-redirect-uris', $redirectUri,
                '--output', 'none'
            ) | Out-Null
        }

        if ($app -and $app.appId) {
            $secret = Invoke-AzCli 'Entra app secret' @(
                'ad', 'app', 'credential', 'reset',
                '--only-show-errors',
                '--id', $app.appId,
                '--append',
                '--display-name', 'azd-demo-hook',
                '--output', 'json'
            ) -AsJson

            if ($secret -and $secret.password) {
                Invoke-AzCli 'Web app Entra settings' @(
                    'webapp', 'config', 'appsettings', 'set',
                    '--only-show-errors',
                    '--resource-group', $ResourceGroup,
                    '--name', $WebAppName,
                    '--settings',
                    "ENTRA_TENANT_ID=$TenantId",
                    "ENTRA_CLIENT_ID=$($app.appId)",
                    "ENTRA_CLIENT_SECRET=$($secret.password)",
                    '--output', 'none'
                ) | Out-Null

                Write-Host "Configured web app Entra settings for appId $($app.appId)"
            }
        }
    }
}
catch {
    Add-Failure 'Entra app registration' $_.Exception.Message
}

Write-Step 'Creating APIM named values'
try {
    if (-not $ApimName -or -not $ResourceGroup) {
        Add-Failure 'APIM named values' 'APIM_NAME or AZURE_RESOURCE_GROUP is not set.'
    }
    else {
        $namedValues = @(
            @{ Id = 'tenant-id'; Name = 'tenant-id'; Value = $TenantId; Secret = $false },
            @{ Id = 'content-safety-endpoint'; Name = 'content-safety-endpoint'; Value = $ContentSafetyEndpoint; Secret = $false },
            @{ Id = 'appinsights-key'; Name = 'appinsights-key'; Value = $AppInsightsKey; Secret = $true },
            @{ Id = 'foundry-endpoint'; Name = 'foundry-endpoint'; Value = $FoundryEndpoint; Secret = $false },
            @{ Id = 'apim-gateway-url'; Name = 'apim-gateway-url'; Value = $ApimGatewayUrl; Secret = $false }
        ) | Where-Object { $_.Value }

        foreach ($nv in $namedValues) {
            $secretValue = if ($nv.Secret) { 'true' } else { 'false' }
            $exists = & az apim nv show --resource-group $ResourceGroup --service-name $ApimName --named-value-id $nv.Id --only-show-errors --output none 2>$null
            $existsOk = ($LASTEXITCODE -eq 0)
            if ($existsOk) {
                Invoke-AzCli 'APIM named values update' @(
                    'apim', 'nv', 'update',
                    '--only-show-errors',
                    '--resource-group', $ResourceGroup,
                    '--service-name', $ApimName,
                    '--named-value-id', $nv.Id,
                    '--value', $nv.Value,
                    '--secret', $secretValue,
                    '--output', 'none'
                ) | Out-Null
            }
            else {
                Invoke-AzCli 'APIM named values create' @(
                    'apim', 'nv', 'create',
                    '--only-show-errors',
                    '--resource-group', $ResourceGroup,
                    '--service-name', $ApimName,
                    '--named-value-id', $nv.Id,
                    '--display-name', $nv.Name,
                    '--value', $nv.Value,
                    '--secret', $secretValue,
                    '--output', 'none'
                ) | Out-Null
            }
        }
    }
}
catch {
    Add-Failure 'APIM named values' $_.Exception.Message
}

# --- Foundry data-plane helpers ----------------------------------------------
$FoundryDataPlaneRoot = if ($FoundryName) { "https://$FoundryName.services.ai.azure.com" } else { '' }

function Get-FoundryDataPlaneToken {
    $t = az account get-access-token --resource 'https://ai.azure.com' --query accessToken -o tsv 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $t) { return '' }
    return $t.Trim()
}

function Invoke-FoundryRest {
    param(
        [Parameter(Mandatory)][string] $Method,
        [Parameter(Mandatory)][string] $Url,
        [object] $Body,
        [string] $Token
    )
    if (-not $Token) { throw 'No Foundry data-plane token.' }
    $headers = @('-H', "Authorization: Bearer $Token", '-H', 'Content-Type: application/json')
    $args = @('-s', '-X', $Method) + $headers + @($Url)
    if ($null -ne $Body) {
        $json = if ($Body -is [string]) { $Body } else { $Body | ConvertTo-Json -Depth 20 }
        $tmp = [System.IO.Path]::GetTempFileName()
        Set-Content -Path $tmp -Value $json -Encoding UTF8
        $args = @('-s', '-X', $Method) + $headers + @('--data-binary', "@$tmp", $Url)
        $out = & curl.exe @args 2>&1
        Remove-Item $tmp -Force
    }
    else {
        $out = & curl.exe @args 2>&1
    }
    return ($out -join "`n")
}

Write-Step 'Creating Foundry project connections (AI Search, Storage, Cosmos)'
try {
    if (-not $SubscriptionId -or -not $ResourceGroup -or -not $FoundryName) {
        Add-Failure 'Foundry connections' 'Subscription, resource group, or FOUNDRY_NAME is not available.'
    }
    else {
        $connSpecs = @(
            @{ Name = 'dwp-ai-search'; Category = 'CognitiveSearch'; Target = $SearchEndpoint; ResourceId = "/subscriptions/$SubscriptionId/resourceGroups/$ResourceGroup/providers/Microsoft.Search/searchServices/$SearchName" }
            @{ Name = 'dwp-storage'; Category = 'AzureBlob'; Target = "https://$StorageAccountName.blob.core.windows.net/policy-docs"; ResourceId = "/subscriptions/$SubscriptionId/resourceGroups/$ResourceGroup/providers/Microsoft.Storage/storageAccounts/$StorageAccountName"; Extra = @{ AccountName = $StorageAccountName; ContainerName = 'policy-docs' } }
            @{ Name = 'dwp-cosmos'; Category = 'CosmosDB'; Target = "https://$CosmosAccountName.documents.azure.com:443/"; ResourceId = "/subscriptions/$SubscriptionId/resourceGroups/$ResourceGroup/providers/Microsoft.DocumentDB/databaseAccounts/$CosmosAccountName" }
        )
        foreach ($project in @('policy-navigator', 'letter-rewriter')) {
            foreach ($c in $connSpecs) {
                if (-not $c.Target) { continue }
                $uri = "https://management.azure.com/subscriptions/$SubscriptionId/resourceGroups/$ResourceGroup/providers/Microsoft.CognitiveServices/accounts/$FoundryName/projects/$project/connections/$($c.Name)?api-version=2025-04-01-preview"
                $meta = @{ ApiType = 'Azure'; ResourceId = $c.ResourceId }
                if ($c.Extra) { foreach ($k in $c.Extra.Keys) { $meta[$k] = $c.Extra[$k] } }
                $body = @{
                    properties = @{
                        category = $c.Category
                        target = $c.Target
                        authType = 'AAD'
                        isSharedToAll = $true
                        metadata = $meta
                    }
                } | ConvertTo-Json -Depth 10 -Compress
                $tmp = [System.IO.Path]::GetTempFileName()
                Set-Content -Path $tmp -Value $body -Encoding UTF8
                $rawOut = & az rest --only-show-errors --method put --url $uri --body "@$tmp" --output none 2>&1
                $rawText = ($rawOut -join "`n")
                Remove-Item $tmp -Force
                if ($LASTEXITCODE -ne 0) {
                    if ($rawText -match 'already exist') {
                        Write-Host "Connection $project/$($c.Name) already shared from sibling project (OK)."
                    } else {
                        Add-Failure "Foundry connection $project/$($c.Name)" $rawText
                    }
                } else {
                    Write-Host "Created/updated connection $project/$($c.Name)"
                }
            }
        }
    }
}
catch {
    Add-Failure 'Foundry connections' $_.Exception.Message
}

Write-Step 'Creating Foundry vector store dwp-policy-kb and uploading policy docs'
$PolicyVectorStoreId = ''
try {
    if (-not $FoundryDataPlaneRoot) {
        Add-Failure 'Foundry vector store' 'FOUNDRY_NAME is not set.'
    }
    else {
        $token = Get-FoundryDataPlaneToken
        $projUrl = "$FoundryDataPlaneRoot/api/projects/policy-navigator"
        # Find existing vector store of that name
        $listOut = Invoke-FoundryRest -Method GET -Url "$projUrl/vector_stores?api-version=v1" -Token $token
        $existing = $null
        try {
            $list = $listOut | ConvertFrom-Json
            $existing = $list.data | Where-Object { $_.name -eq 'dwp-policy-kb' } | Select-Object -First 1
        } catch {}
        if ($existing) {
            $PolicyVectorStoreId = $existing.id
            Write-Host "Reusing existing vector store $PolicyVectorStoreId"
        }
        else {
            $createOut = Invoke-FoundryRest -Method POST -Url "$projUrl/vector_stores?api-version=v1" -Body @{ name = 'dwp-policy-kb' } -Token $token
            $vs = $createOut | ConvertFrom-Json
            if ($vs.id) { $PolicyVectorStoreId = $vs.id; Write-Host "Created vector store $PolicyVectorStoreId" }
            else { Add-Failure 'Foundry vector store' $createOut }
        }

        if ($PolicyVectorStoreId) {
            # Pull policy docs straight from blob storage (more reliable than relying on cache dir from earlier step)
            $vsCache = Join-Path ([System.IO.Path]::GetTempPath()) "dwp-vs-$([System.Guid]::NewGuid().ToString('N'))"
            New-Item -ItemType Directory -Force -Path $vsCache | Out-Null
            try {
                if ($StorageAccountName) {
                    $blobsJson = & az storage blob list --only-show-errors --auth-mode login --account-name $StorageAccountName --container-name 'policy-docs' --output json 2>$null
                    $blobs = @()
                    try { $blobs = $blobsJson | ConvertFrom-Json } catch {}
                    foreach ($b in $blobs) {
                        $safeName = ($b.name -replace '[\\/:*?"<>|]', '_')
                        $dest = Join-Path $vsCache $safeName
                        & az storage blob download --only-show-errors --auth-mode login --account-name $StorageAccountName --container-name 'policy-docs' --name $b.name --file $dest --output none 2>$null | Out-Null
                    }
                }
            } catch { Write-Warning "Failed to download blobs: $($_.Exception.Message)" }
            $docs = Get-ChildItem -Path $vsCache -File -ErrorAction SilentlyContinue
            $fileIds = @()
            $supportedExt = @('.c','.cpp','.cs','.css','.doc','.docx','.go','.html','.java','.js','.json','.md','.pdf','.php','.pptx','.py','.rb','.sh','.tex','.ts','.txt')
            foreach ($d in $docs) {
                if ($d.Length -le 0) { continue }
                $uploadPath = $d.FullName
                $ext = [System.IO.Path]::GetExtension($d.Name).ToLower()
                if ($supportedExt -notcontains $ext) {
                    # Assume GOV.UK HTML pages (most common case for these seeds) and rename for upload.
                    $renamed = "$($d.FullName).html"
                    Copy-Item $d.FullName $renamed -Force
                    $uploadPath = $renamed
                }
                $upArgs = @('-s', '-X', 'POST', '-H', "Authorization: Bearer $token", '-F', 'purpose=assistants', '-F', "file=@$uploadPath", "$projUrl/files?api-version=v1")
                $uOut = & curl.exe @upArgs 2>&1
                $uJson = $null; try { $uJson = ($uOut -join "`n") | ConvertFrom-Json } catch {}
                if ($uJson -and $uJson.id) {
                    $fileIds += $uJson.id
                    Write-Host "Uploaded $(Split-Path $uploadPath -Leaf) -> $($uJson.id)"
                }
                else {
                    Write-Warning "Upload failed for $($d.Name): $uOut"
                }
            }
            Remove-Item $vsCache -Recurse -Force -ErrorAction SilentlyContinue
            if ($fileIds.Count -gt 0) {
                # Per-file add (the file_batches endpoint isn't exposed on this build of Foundry).
                $added = 0
                foreach ($fid in $fileIds) {
                    $addBody = "{`"file_id`":`"$fid`"}"
                    $tmp = [System.IO.Path]::GetTempFileName()
                    Set-Content -Path $tmp -Value $addBody -Encoding UTF8
                    $aOut = & curl.exe -s -X POST -H "Authorization: Bearer $token" -H 'Content-Type: application/json' --data-binary "@$tmp" "$projUrl/vector_stores/$PolicyVectorStoreId/files?api-version=v1" 2>&1
                    Remove-Item $tmp -Force
                    if (($aOut -join ' ') -match '"vector_store.file"') { $added++ } else { Write-Warning "Add to VS failed: $aOut" }
                }
                Write-Host "Added $added/$($fileIds.Count) files to vector store $PolicyVectorStoreId"
            }
            else {
                Add-Todo 'No files uploaded to vector store. Check Storage blobs in container policy-docs.'
            }
        }
    }
}
catch {
    Add-Failure 'Foundry vector store' $_.Exception.Message
}

Write-Step 'Creating Foundry agents (new Agents API: policy-navigator + letter-rewriter)'
try {
    if (-not $FoundryDataPlaneRoot) {
        Add-Failure 'Foundry agents' 'FOUNDRY_NAME is not set.'
    }
    else {
        $token = Get-FoundryDataPlaneToken
        $funcUrl = if ($AzdValues.ContainsKey('FUNCTION_APP_URL') -and $AzdValues['FUNCTION_APP_URL']) { $AzdValues['FUNCTION_APP_URL'].TrimEnd('/') } else { "https://$FunctionAppName.azurewebsites.net" }

        # --- policy-navigator (file_search over dwp-policy-kb vector store) ---
        $pnProj = "$FoundryDataPlaneRoot/api/projects/policy-navigator"
        $pnInstructions = @'
You are the DWP Policy Navigator. Help colleagues find authoritative answers in DWP policy documents (Universal Credit, PIP, ESA, Pension Credit etc.).
- Always ground answers in the attached knowledge base. If you cannot find the answer, say so.
- Quote the source document name in your response.
- Use plain English, short sentences, and bullet points where helpful.
'@
        $pnTools = @()
        if ($PolicyVectorStoreId) {
            $pnTools += @{ type = 'file_search'; vector_store_ids = @($PolicyVectorStoreId) }
        }
        $pnBody = @{
            name = 'policy-navigator'
            description = 'Grounded Q&A over DWP policy documents using file_search over the dwp-policy-kb vector store.'
            definition = @{
                kind = 'prompt'
                model = 'gpt-5.4'
                instructions = $pnInstructions
                tools = $pnTools
            }
        }
        # Delete if existing so we recreate cleanly
        curl.exe -s -X DELETE -H "Authorization: Bearer $token" "$pnProj/agents/policy-navigator?api-version=v1" | Out-Null
        $pnOut = Invoke-FoundryRest -Method POST -Url "$pnProj/agents?api-version=v1" -Body $pnBody -Token $token
        $pn = $null; try { $pn = $pnOut | ConvertFrom-Json } catch {}
        if ($pn -and $pn.id) {
            Write-Host "Created agent policy-navigator (id: $($pn.id))"
            if ($pn.instance_identity.principal_id) { Write-Host "  Managed identity principalId: $($pn.instance_identity.principal_id)" }
        }
        else { Add-Failure 'Foundry agent policy-navigator' $pnOut }

        # --- letter-rewriter (MCP tool over the demo Function App) ---
        $lrProj = "$FoundryDataPlaneRoot/api/projects/letter-rewriter"
        $lrInstructions = @'
You are the DWP Letter Rewriter. Rewrite DWP customer letters in plain English (GOV.UK style guide).
- When a caseId is provided, call the case_stub MCP tool to retrieve case context before rewriting.
- Preserve all legal and policy meaning. Do not invent facts.
- Output the rewritten letter only, no preamble or commentary.
'@
        $lrBody = @{
            name = 'letter-rewriter'
            description = 'Rewrites DWP letters in plain English. Uses the case-stub MCP tool exposed by the demo Function App.'
            definition = @{
                kind = 'prompt'
                model = 'gpt-5.4-mini'
                instructions = $lrInstructions
                tools = @(@{ type = 'mcp'; server_label = 'case_stub'; server_url = "$ApimGatewayUrl/case-stub-mcp/mcp"; require_approval = 'never' })
            }
        }
        curl.exe -s -X DELETE -H "Authorization: Bearer $token" "$lrProj/agents/letter-rewriter?api-version=v1" | Out-Null
        $lrOut = Invoke-FoundryRest -Method POST -Url "$lrProj/agents?api-version=v1" -Body $lrBody -Token $token
        $lr = $null; try { $lr = $lrOut | ConvertFrom-Json } catch {}
        if ($lr -and $lr.id) {
            Write-Host "Created agent letter-rewriter (id: $($lr.id))"
            if ($lr.instance_identity.principal_id) { Write-Host "  Managed identity principalId: $($lr.instance_identity.principal_id)" }
        }
        else { Add-Failure 'Foundry agent letter-rewriter' $lrOut }
    }
}
catch {
    Add-Failure 'Foundry agents' $_.Exception.Message
}

Write-Step 'Registering MCP tool API in API Center'
try {
    if (-not $ApiCenterName -or -not $ResourceGroup -or -not $FunctionAppName) {
        Add-Failure 'API Center registration' 'API_CENTER_NAME, AZURE_RESOURCE_GROUP, or FUNCTION_APP_NAME is not set.'
    }
    else {
        $functionEndpoint = "https://$FunctionAppName.azurewebsites.net/api/get-case-stub"
        $mcpEndpoint = "$ApimGatewayUrl/case-stub-mcp/mcp"
        Invoke-AzCli 'API Center registration' @(
            'apic', 'api', 'create',
            '--only-show-errors',
            '--resource-group', $ResourceGroup,
            '--service-name', $ApiCenterName,
            '--api-id', 'get-case-stub-mcp',
            '--title', 'DWP case-stub MCP tool',
            '--type', 'rest',
            '--custom-properties', 'apiType=mcp',
            '--output', 'none'
        ) | Out-Null

        Invoke-AzCli 'API Center environment' @(
            'apic', 'environment', 'create',
            '--only-show-errors',
            '--resource-group', $ResourceGroup,
            '--service-name', $ApiCenterName,
            '--environment-id', 'production',
            '--title', 'Production',
            '--type', 'production',
            '--output', 'none'
        ) | Out-Null

        Invoke-AzCli 'API Center version' @(
            'apic', 'api', 'version', 'create',
            '--only-show-errors',
            '--resource-group', $ResourceGroup,
            '--service-name', $ApiCenterName,
            '--api-id', 'get-case-stub-mcp',
            '--version-id', 'v1-prod',
            '--title', 'v1',
            '--lifecycle-stage', 'production',
            '--output', 'none'
        ) | Out-Null

        Invoke-AzCli 'API Center definition' @(
            'apic', 'api', 'definition', 'create',
            '--only-show-errors',
            '--resource-group', $ResourceGroup,
            '--service-name', $ApiCenterName,
            '--api-id', 'get-case-stub-mcp',
            '--version-id', 'v1-prod',
            '--definition-id', 'openapi',
            '--title', 'OpenAPI',
            '--output', 'none'
        ) | Out-Null

        $envId = '/workspaces/default/environments/production'
        $defId = '/workspaces/default/apis/get-case-stub-mcp/versions/v1-prod/definitions/openapi'
        $serverFile = [System.IO.Path]::GetTempFileName()
        Set-Content -Path $serverFile -Value (@{ runtimeUri = @($mcpEndpoint) } | ConvertTo-Json -Compress) -Encoding UTF8
        try {
            Invoke-AzCli 'API Center deployment' @(
                'apic', 'api', 'deployment', 'create',
                '--only-show-errors',
                '--resource-group', $ResourceGroup,
                '--service-name', $ApiCenterName,
                '--api-id', 'get-case-stub-mcp',
                '--deployment-id', 'apim-mcp-gateway',
                '--title', 'APIM MCP gateway (production)',
                '--environment-id', $envId,
                '--definition-id', $defId,
                '--server', "@$serverFile",
                '--output', 'none'
            ) | Out-Null
        }
        finally {
            Remove-Item -Path $serverFile -Force -ErrorAction SilentlyContinue
        }
    }
}
catch {
    Add-Failure 'API Center registration' $_.Exception.Message
}

Write-Step 'Registering Foundry agents in API Center'
try {
    if (-not $ApiCenterName -or -not $ResourceGroup) {
        Add-Failure 'API Center agent registration' 'API_CENTER_NAME or AZURE_RESOURCE_GROUP is not set.'
    }
    else {
        $agentsToRegister = @(
            @{ Id = 'agent-policy-navigator'; Project = 'policy-navigator'; Title = 'DWP Policy Navigator (Foundry Agent)'; Description = 'Grounded Q&A over DWP policy documents using Foundry IQ file_search.' }
            @{ Id = 'agent-letter-rewriter';  Project = 'letter-rewriter';  Title = 'DWP Letter Rewriter (Foundry Agent)';  Description = 'Plain-English rewrite of DWP customer letters; uses the case-stub MCP tool.' }
        )
        foreach ($a in $agentsToRegister) {
            $agentUrl = "https://$FoundryName.services.ai.azure.com/api/projects/$($a.Project)/responses"
            $customProps = @{ apiType = 'foundry-agent'; protocol = 'openai-responses'; project = $a.Project } | ConvertTo-Json -Compress
            $cpFile = [System.IO.Path]::GetTempFileName()
            Set-Content -Path $cpFile -Value $customProps -Encoding UTF8
            # 1. API entry (REST kind; custom-properties tag it as a Foundry agent)
            Invoke-AzCli "API Center agent $($a.Id)" @(
                'apic','api','create','--only-show-errors',
                '--resource-group', $ResourceGroup,
                '--service-name', $ApiCenterName,
                '--api-id', $a.Id,
                '--title', $a.Title,
                '--type', 'rest',
                '--description', $a.Description,
                '--custom-properties', "@$cpFile",
                '--output','none'
            ) | Out-Null
            Remove-Item $cpFile -Force -ErrorAction SilentlyContinue

            # 2. Version
            Invoke-AzCli "API Center version $($a.Id)" @(
                'apic','api','version','create','--only-show-errors',
                '--resource-group', $ResourceGroup,
                '--service-name', $ApiCenterName,
                '--api-id', $a.Id,
                '--version-id', 'v1-prod',
                '--title', 'v1',
                '--lifecycle-stage', 'production',
                '--output','none'
            ) | Out-Null

            # 3. Definition (empty placeholder)
            Invoke-AzCli "API Center definition $($a.Id)" @(
                'apic','api','definition','create','--only-show-errors',
                '--resource-group', $ResourceGroup,
                '--service-name', $ApiCenterName,
                '--api-id', $a.Id,
                '--version-id', 'v1-prod',
                '--definition-id', 'openapi',
                '--title', 'OpenAPI',
                '--output','none'
            ) | Out-Null

            # 4. Import an inline OpenAPI spec describing the agent's /responses endpoint
            $openapi = @{
                openapi = '3.0.3'
                info = @{ title = $a.Title; version = '1.0.0'; description = $a.Description }
                servers = @(@{ url = "https://$FoundryName.services.ai.azure.com/api/projects/$($a.Project)" })
                paths = @{
                    '/responses' = @{
                        post = @{
                            summary = "Invoke the $($a.Project) Foundry agent (OpenAI Responses API)"
                            security = @(@{ AzureAD = @() })
                            requestBody = @{
                                required = $true
                                content = @{
                                    'application/json' = @{
                                        schema = @{
                                            type = 'object'
                                            required = @('input')
                                            properties = @{
                                                input = @{ type = 'string'; description = 'User prompt to send to the agent.' }
                                                agent = @{ type = 'string'; default = $a.Project; description = 'Agent name to route to.' }
                                            }
                                        }
                                    }
                                }
                            }
                            responses = @{
                                '200' = @{
                                    description = 'Agent response'
                                    content = @{ 'application/json' = @{ schema = @{ type = 'object' } } }
                                }
                            }
                        }
                    }
                }
                components = @{
                    securitySchemes = @{
                        AzureAD = @{ type = 'oauth2'; flows = @{ clientCredentials = @{ tokenUrl = "https://login.microsoftonline.com/$TenantId/oauth2/v2.0/token"; scopes = @{ 'https://ai.azure.com/.default' = 'Foundry data plane' } } } }
                    }
                }
            } | ConvertTo-Json -Depth 20 -Compress

            $specFile = [System.IO.Path]::GetTempFileName()
            Set-Content -Path $specFile -Value $openapi -Encoding UTF8
            $specMeta = '{"name":"openapi","version":"3.0.3"}'
            Invoke-AzCli "API Center spec import $($a.Id)" @(
                'apic','api','definition','import-specification','--only-show-errors',
                '--resource-group', $ResourceGroup,
                '--service-name', $ApiCenterName,
                '--api-id', $a.Id,
                '--version-id','v1-prod',
                '--definition-id','openapi',
                '--format','inline',
                '--specification', $specMeta,
                '--value', "@$specFile",
                '--output','none'
            ) | Out-Null
            Remove-Item $specFile -Force -ErrorAction SilentlyContinue

            # 5. Deployment pointing at the Foundry agent endpoint
            $envId = '/workspaces/default/environments/production'
            $defId = "/workspaces/default/apis/$($a.Id)/versions/v1-prod/definitions/openapi"
            $serverFile = [System.IO.Path]::GetTempFileName()
            Set-Content -Path $serverFile -Value (@{ runtimeUri = @($agentUrl) } | ConvertTo-Json -Compress) -Encoding UTF8
            try {
                Invoke-AzCli "API Center deployment $($a.Id)" @(
                    'apic','api','deployment','create','--only-show-errors',
                    '--resource-group', $ResourceGroup,
                    '--service-name', $ApiCenterName,
                    '--api-id', $a.Id,
                    '--deployment-id','foundry-agent',
                    '--title','Foundry agent endpoint',
                    '--environment-id', $envId,
                    '--definition-id', $defId,
                    '--server', "@$serverFile",
                    '--output','none'
                ) | Out-Null
            }
            finally { Remove-Item $serverFile -Force -ErrorAction SilentlyContinue }
            Write-Host "Registered agent $($a.Id) in API Center -> $agentUrl"
        }
    }
}
catch {
    Add-Failure 'API Center agent registration' $_.Exception.Message
}

Write-Step 'Enabling API Center AI Assessment (Spectral OpenAPI ruleset)'
try {
    if (-not $ApiCenterName -or -not $ResourceGroup) {
        Add-Failure 'API Center AI Assessment' 'API_CENTER_NAME or AZURE_RESOURCE_GROUP is not set.'
    }
    else {
        Invoke-AzCli 'API Center AI Assessment' @(
            'apic','api-analysis','create','--only-show-errors',
            '--resource-group', $ResourceGroup,
            '--service-name', $ApiCenterName,
            '--analyzer-config-name', 'spectral-openapi',
            '--title', 'Spectral (OpenAPI)',
            '--description', 'Default Spectral OpenAPI ruleset for API quality and AI readiness checks.',
            '--output','none'
        ) | Out-Null
        Write-Host "AI Assessment enabled (spectral-openapi). View results under each API in the API Center portal."
    }
}
catch {
    Add-Failure 'API Center AI Assessment' $_.Exception.Message
}

$webUrl = if ($WebAppName) { "https://$WebAppName.azurewebsites.net" } else { '' }
$functionUrl = if ($FunctionAppName) { "https://$FunctionAppName.azurewebsites.net/api/get-case-stub?caseId=UC-1001" } else { '' }
$foundryPortal = if ($ResourceGroup -and $FoundryName) { "https://ai.azure.com/resource/overview?wsid=/subscriptions/$SubscriptionId/resourceGroups/$ResourceGroup/providers/Microsoft.CognitiveServices/accounts/$FoundryName" } else { '' }
$apiCenterPortal = if ($ResourceGroup -and $ApiCenterName) { "https://portal.azure.com/#@/resource/subscriptions/$SubscriptionId/resourceGroups/$ResourceGroup/providers/Microsoft.ApiCenter/services/$ApiCenterName/overview" } else { '' }

Write-Host ""
Write-Host "============================================================" -ForegroundColor Green
Write-Host "DWP Foundry demo post-provision summary" -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Green
Write-Host "Web app:           $webUrl"
Write-Host "APIM gateway:      $ApimGatewayUrl"
Write-Host "Foundry endpoint:  $FoundryEndpoint"
Write-Host "Foundry portal:    $foundryPortal"
Write-Host "API Center portal: $apiCenterPortal"
Write-Host "MCP function:      $functionUrl"

if ($Todos.Count -gt 0) {
    Write-Host ""
    Write-Host "TODOs / manual verification:" -ForegroundColor Yellow
    $Todos | ForEach-Object { Write-Host " - $_" -ForegroundColor Yellow }
}

if ($Failures.Count -gt 0) {
    Write-Host ""
    Write-Host "Non-fatal failures:" -ForegroundColor Yellow
    $Failures | ForEach-Object { Write-Host " - $_" -ForegroundColor Yellow }
}
else {
    Write-Host ""
    Write-Host "No hook failures recorded." -ForegroundColor Green
}
