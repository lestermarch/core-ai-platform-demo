# DWP Core AI Platform demo runbook

## Prerequisites

- Azure CLI (`az`) with Bicep CLI support.
- Azure Developer CLI (`azd`).
- PowerShell 7 (`pwsh`).
- Node.js 20.
- Azure Functions Core Tools v4.
- Subscription rights to create App Service, Functions, AI Search, Cosmos DB, API Management, API Center, Storage, Application Insights, Log Analytics, and Azure AI Foundry resources.

## First-time setup

```powershell
az login
azd auth login
azd env new dwp-demo
azd env set AZURE_LOCATION swedencentral
azd env set AZURE_PRINCIPAL_ID <your-entra-object-id>
```

Sweden Central is the default demo region because model availability is strong and the build plan requires a single public region.

## Deploy

```powershell
azd up
```

`azd up` provisions infrastructure, deploys the web and Function apps, then runs:

- `hooks/postprovision.ps1` to seed policy documents and case stubs, create the Letter Rewriter Entra app, set APIM named values, register Foundry/API Center objects, and print key URLs.
- `hooks/postdeploy.ps1` to smoke-test `/healthz` and `/api/get-case-stub?caseId=UC-1001`.

## Common issues

### Model deployment quota in Sweden Central

If Foundry model deployment fails, check quota for the selected models in Sweden Central. Use a lower-capacity deployment or switch to the documented fallback model only for the demo.

### APIM Consumption named-value timing

APIM Consumption can report success before all management-plane operations are immediately available. Re-run `azd provision` or `./hooks/postprovision.ps1`; the hook is designed to be idempotent.

### Entra app permissions and secret rotation

The post-provision hook creates or reuses **DWP AI Demo - Letter Rewriter**, appends a client secret, and stores it in the web app settings. If sign-in fails, verify redirect URI `https://<web-app>.azurewebsites.net/auth/callback`, tenant ID, and app roles / token claims expected by APIM.

### Foundry preview APIs

Foundry IQ and Agent registration REST endpoints are preview and may change. If the hook logs TODOs, create or verify the knowledge base, agents, and project connections in the Foundry portal.

## Teardown

```powershell
./demo-scripts/teardown.ps1
```

The script asks for confirmation, deletes the Entra app registration when `ENTRA_CLIENT_ID` is available, then runs `azd down --force --purge`.
