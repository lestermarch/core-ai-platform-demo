# DWP Core AI Platform web app

Unified Express and Nunjucks web app styled with GOV.UK Frontend v5.

## Local development

```powershell
cd src\web
npm install
npm run dev
```

Do not use real claimant data in the demo journeys.

## Environment variables

- `PORT` - defaults to `3000`
- `APPLICATIONINSIGHTS_CONNECTION_STRING` - enables App Insights auto-instrumentation
- `SESSION_SECRET` - Express session secret
- `APIM_BASE_URL` - base URL for API Management
- `APIM_POLICY_NAV_KEY` - Policy Navigator APIM subscription key
- `APIM_POLICY_NAV_PATH` - optional path, defaults to `/policy-navigator/ask`
- `APIM_LETTER_KEY` - Letter Rewriter APIM subscription key
- `APIM_LETTER_PATH` - optional path, defaults to `/letter-rewriter/rewrite`
- `COSMOS_ENDPOINT` - Cosmos DB account endpoint for managed identity access
- `COSMOS_DATABASE_NAME` - defaults to `aidemo`
- `COSMOS_THREADS_CONTAINER` - defaults to `threads`
- `ENTRA_CLIENT_ID`, `ENTRA_TENANT_ID`, `ENTRA_CLIENT_SECRET` - MSAL confidential client settings
- `ENTRA_REDIRECT_URI` - optional callback URI
- `ENTRA_SCOPES` - space- or comma-separated scopes, defaults to `User.Read`

## Deployment

The App Service Linux Node runtime uses `npm start` from `package.json`.

```powershell
azd deploy web
```
