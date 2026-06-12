# DWP Core AI Platform demo architecture

```mermaid
flowchart LR
    User[Caseworker / Presenter] --> Web[Azure App Service\nGOV.UK Prototype Kit web app]
    Web --> APIM[Azure API Management\nConsumption AI Gateway]
    APIM --> Foundry[Microsoft Foundry\nPolicy + Letter projects]
    Web --> Cosmos[Cosmos DB\nthreads + case-stub]
    Foundry --> IQ[Foundry IQ knowledge base]
    IQ --> Search[Azure AI Search]
    Foundry --> MCP[Azure Function\nget-case-stub MCP tool]
    MCP --> Cosmos
    Storage[Azure Storage\npolicy-docs container] --> IQ
    APIM --> ApiCenter[Azure API Center\nAPI catalogue]
    MCP --> ApiCenter
    Web --> AppInsights[Application Insights]
    APIM --> AppInsights
    Foundry --> AppInsights
    MCP --> AppInsights
    AppInsights --> LAW[Log Analytics Workspace]
```

## Components

**Web App** provides the presenter-facing GOV.UK styled journeys for Policy Navigator and Letter Rewriter. It satisfies MC-002 by exposing grounded guidance, and supports MC-004 / MC-011 by surfacing sensitivity and guardrail outcomes.

**API Management** is the public control point between the app and Foundry. It demonstrates `llm-content-safety`, `llm-emit-token-metric`, Entra token validation, and managed identity routing for SC-004, SC-006, SC-007, SC-015, SC-012, and SC-018.

**Microsoft Foundry** hosts the Policy Navigator and Letter Rewriter projects, model deployments, guardrails, evaluators, and agent applications. It supports MC-002, MC-004, MC-011, SC-003, SC-006, SC-008, SC-013, and SC-018.

**Foundry IQ, Azure AI Search, and Storage** provide retrieval over public policy documents. This is the live evidence path for cited policy answers and maps to SC-003 and SC-013.

**Cosmos DB** stores synthetic case stubs and conversation/thread metadata. It enables the MCP tool demo without using real claimant data, supporting the demo data guardrail behind MC-004 and MC-011.

**Azure Function MCP tool** exposes `get-case-stub` so Foundry can demonstrate tool use and tool-response guardrails. It supports SC-006, SC-008, and SC-013.

**API Center** catalogues the APIM products and MCP API with governance metadata such as `apiType: mcp`, owning team, data classification, and risk tier. It supports MC-001, MC-010, SC-013, and SC-018.

**Application Insights and Log Analytics** receive web, APIM, Function, and Foundry telemetry. They back the workbook tiles for token usage, content-safety blocks, and agent latency, supporting SC-004, SC-007, SC-015, and SC-018.
