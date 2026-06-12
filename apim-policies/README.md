# APIM policy set

These policies configure Azure API Management as the demo AI Gateway on the Consumption tier.

## Live on Consumption

- `validate-azure-ad-token` checks Entra app roles before Foundry calls.
- `llm-content-safety` enables prompt shield and completion safety using Azure AI Content Safety.
- `authentication-managed-identity` authenticates APIM to Foundry with the APIM system-assigned identity.
- `llm-emit-token-metric` emits token metrics with user, subscription, operation, region and API dimensions.
- CORS, correlation ID handling and header cleanup are applied globally.

## Commented out until Standard v2 or higher

The API policies include XML comments for the v2 upgrade path:

- `llm-token-limit`
- `llm-semantic-cache-lookup`
- `llm-semantic-cache-store`

The build plan keeps these disabled because APIM Consumption does not support token limits, semantic caching, circuit breakers, workspaces or BYO AI Gateway integration with Foundry.

## Named values populated by postprovision

The `azd` postprovision hook must create:

- `tenant-id` — Entra tenant ID used by `validate-azure-ad-token`.
- `content-safety-endpoint` — Azure AI Content Safety endpoint consumed by `llm-content-safety`.

If the Content Safety policy is later switched to key-based authentication, the hook should also add a secret named value such as `content-safety-key`.

## References

- Microsoft Learn: [Azure API Management GenAI gateway capabilities](https://learn.microsoft.com/azure/api-management/genai-gateway-capabilities)
- Microsoft Learn: [`llm-content-safety` policy](https://learn.microsoft.com/azure/api-management/llm-content-safety-policy)
- Microsoft Learn: [`llm-emit-token-metric` policy](https://learn.microsoft.com/azure/api-management/llm-emit-token-metric-policy)

Microsoft Learn has been moving AI Gateway policy names from the older `azure-openai-*` naming to the provider-neutral `llm-*` names for the 2026 API gateway documentation set. Keep the commented v2 snippets on `llm-*` names unless the target APIM API version requires the older aliases.
