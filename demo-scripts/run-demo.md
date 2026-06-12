# DWP Core AI Platform demo run script

## 0. Presenter setup

- Open the web app start page from `azd env get-values` (`WEB_APP_NAME` or `WEB_APP_URL`).
- Keep Azure Portal tabs ready for API Management, Application Insights / Log Analytics, Foundry, and API Center.
- Use synthetic content only. Do not paste real claimant data.

## 1. Five-minute opener — Policy Navigator

**Requirement IDs:** MC-002, SC-003, SC-013.

1. Open **Search policy guidance**.
2. Ask: `What evidence is needed before a claimant can receive Universal Credit housing support?`
3. Submit and pause on the response.
4. Highlight:
   - The answer is grounded in public DWP / GOV.UK policy sources.
   - Citations are visible and can be opened.
   - The platform route is Web App → APIM → Foundry Policy Navigator → Foundry IQ / AI Search.
5. Optional follow-up: ask for a claimant-specific context and show the MCP `get-case-stub` tool response is synthetic.

## 2. Five-minute middle — Letter Rewriter

**Requirement IDs:** MC-004, MC-011, SC-006, SC-008.

1. Open **Rewrite a letter in plain English**.
2. Sign in when prompted.
3. Paste a short synthetic letter with official tone and one obviously synthetic identifier.
4. Submit and show the rewritten plain-English result.
5. Highlight the **Sensitivity: High** panel:
   - Guardrails detect risky personal data patterns.
   - APIM enforces content safety before Foundry receives requests.
   - Entra JWT validation is applied only to this product.

## 3. Three-minute closer — monitoring and governance

**Requirement IDs:** SC-004, SC-006, SC-007, SC-015, SC-018.

1. Open the API Management analytics blade and show recent calls.
2. Open the monitoring workbook and point to token usage, blocked content-safety requests, and p50/p95 agent latency.
3. In Log Analytics, run:

```kusto
ApiManagementGatewayLlmLog
| where TimeGenerated > ago(2h)
| summarize
    Requests=count(),
    Tokens=sum(tolong(TotalTokens)),
    Blocks=countif(tostring(ResponseCode) == "403" or tostring(BackendResponseCode) == "403")
  by OperationName, bin(TimeGenerated, 5m)
| order by TimeGenerated desc
```

4. Close by opening API Center and showing the MCP API tagged with `apiType: mcp`.

## Fallback talking points

- If Policy Navigator fails: show the architecture slide and explain the Foundry IQ + AI Search path; map to MC-002, SC-003, SC-013.
- If sign-in fails: show APIM `validate-azure-ad-token` policy and explain per-product Entra enforcement.
- If content safety cannot be demonstrated live: show the APIM policy with the live `llm-content-safety` block and the app error-summary design.
- If token metrics do not appear yet: explain ingestion delay and show the workbook query.
- If semantic cache, token limit, or circuit breaker is asked about: point to the commented-out Standard v2 / Premium v2 policy snippets. APIM Consumption supports the live demo controls but not those v2 policies.
