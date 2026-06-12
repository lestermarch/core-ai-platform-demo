# DWP AI Demo MCP Tool

Azure Functions v4 (Node.js 20) HTTP tool for the DWP Foundry demo. The `get-case-stub` endpoint returns a sanitised synthetic claimant case stub from Cosmos DB so APIM can expose it as an MCP-compatible tool and register it in API Center.

## Local development

Prerequisites:

- Node.js 20+
- Azure Functions Core Tools v4
- Azure CLI authenticated with `az login`
- RBAC access to the Cosmos DB account

Install and run:

```powershell
npm install
npm start
```

Local settings are kept in `local.settings.json` and are ignored by Git.

## Configuration

| Setting | Description |
| --- | --- |
| `AzureWebJobsStorage` | Functions host storage setting for local development. |
| `FUNCTIONS_WORKER_RUNTIME` | Must be `node`. |
| `COSMOS_ENDPOINT` | Cosmos DB for NoSQL account endpoint. |
| `COSMOS_DATABASE` | Cosmos database name. Defaults to `aidemo`. |
| `APPLICATIONINSIGHTS_CONNECTION_STRING` | Optional Application Insights connection string. |

The function uses `DefaultAzureCredential`, so it uses the Function App managed identity in Azure and Azure CLI credentials locally.

## API

Route: `GET /api/get-case-stub?caseId=<id>` or `POST /api/get-case-stub` with JSON body `{ "caseId": "<id>" }`.

Responses:

- `200` with `{ caseId, claimantInitials, benefit, status, lastUpdated, notes }`
- `400` with `{ "error": "missing_caseId" }`
- `404` with `{ "error": "not_found" }`
- `500` with `{ "error": "internal_error" }`

All responses include `Access-Control-Allow-Origin: *` for the demo.

## APIM and Foundry integration

The Function App resource is tagged by the infra app module with `azd-service-name: mcp-tool`; `azure.yaml` deploys this code from `src/mcp-tool/`. APIM imports the HTTP function as an MCP server and publishes it through API Center. Foundry agents call the APIM MCP endpoint as the registered `get-case-stub` tool.
