# Core AI Platform Demo

> ⚠️ **Demo / reference repository.** This is a throwaway demo used to illustrate a reference architecture. It is not production-ready, is not officially supported, and contains demo-safe defaults (audit-only policy, Consumption-tier APIM, placeholder guardrails). Do not use as-is for production workloads.

This repo is an [Azure Developer CLI (`azd`)](https://learn.microsoft.com/azure/developer/azure-developer-cli/) + Bicep reference demo for a **Microsoft Foundry-centred Core AI Platform**. It provisions the shared Azure foundation — Foundry, API Management, API Center, AI Search, Cosmos DB, Storage, App Service, Functions, Log Analytics / Application Insights — and wires it up with two exemplar use cases: **Policy Navigator** and **Letter Rewriter**.

The intent is to show, end-to-end, how the building blocks of an enterprise AI platform fit together on Azure: Foundry as the model/project/agent spine, APIM as the AI gateway in front of it, API Center as the API/MCP inventory, AI Search for retrieval, Cosmos DB for agent state, and a GOV.UK Prototype Kit web front end consuming it all through managed identity.

## Architecture summary

The platform uses Microsoft Foundry as the model, project and agent spine. Azure API Management fronts Foundry as the demo AI gateway, API Center records the API/MCP estate, Azure AI Search supports policy retrieval, Cosmos DB stores agent state and case stubs, Blob Storage holds seeded policy documents, and App Service hosts the GOV.UK Prototype Kit front end. Azure Functions exposes the MCP-style case-stub tool. Log Analytics and Application Insights provide platform telemetry, while audit-only Azure Policy assignments and RBAC wire the governance baseline.

## Prerequisites

- Azure subscription with permission to create resource groups, role assignments and policy assignments.
- Azure CLI with Bicep support (`az bicep version`).
- Azure Developer CLI (`azd`).
- PowerShell 7+ for hooks.
- Node.js 20+ for the web and function services.
- Access to Foundry and model quota in the target region. The demo defaults to `swedencentral`.

## Quickstart

```powershell
az login
azd auth login
azd env new dwp-demo
azd env set AZURE_LOCATION swedencentral
azd up
```

After deployment, the postprovision hook seeds storage and Cosmos data, prepares APIM named values, creates the web Entra app registration, and performs best-effort registrations for Foundry/API Center items.

## Deployed resources

- Log Analytics workspace and Application Insights
- Storage account with policy/config/function containers
- Microsoft Foundry account, projects and model deployments
- Azure AI Search Basic service
- Cosmos DB for NoSQL serverless account and demo containers
- API Management Consumption service, APIs, products/subscriptions and policies
- API Center service and demo API records
- Linux App Service plan and GOV.UK Prototype Kit web app
- Linux Consumption Function App for the MCP tool
- RBAC assignments for the web app, Foundry identity and deploying principal
- Audit-only Azure Policy assignments

## What this demo shows

- **Slide 4:** end-to-end Foundry-centred platform architecture.
- **Slides 5-13:** Foundry projects, model deployments, guardrails, tracing and evaluation evidence points.
- **Slides 14-18:** APIM as the enterprise AI gateway in front of Foundry.
- **Slide 19:** API Center inventory for REST/MCP-style surfaces.
- **Slide 20:** AI Search / Foundry IQ knowledge grounding pattern.
- **Slide 21:** Cosmos DB for agent state, threads and vector-ready data.
- **Slides 22-24:** Entra identity, monitoring, policy and operational governance.
- **Slide 25:** coverage-matrix narrative across the compliance requirements.

## Evaluations and guardrails

Foundry-native evaluations and guardrails are first-class in this demo:

- **Guardrails** — four layers (web app → APIM → Foundry RAI policy on the deployment → agent system prompt). The Foundry account hosts both the model and the Content Safety APIs (Prompt Shields, text analysis, groundedness, PII via the Language sibling) — no separate Content Safety resource. App-side decisions emit `guardrail.decision` customEvents to App Insights. See [Guardrails](docs/guardrails.md).
- **Evaluations** — built-in evaluators (groundedness, relevance, fluency, coherence, similarity, content_safety) plus a custom `govuk-plain-english` LLM-as-judge evaluator, registered and triggered programmatically by `scripts/evals/`. Continuous evaluation and traces flow into App Insights via OpenTelemetry GenAI spans. See [Evaluations](docs/evaluations.md).

## Documentation

- [Runbook](docs/RUNBOOK.md)
- [Architecture](docs/architecture.md)
- [Evaluations](docs/evaluations.md)
- [Guardrails](docs/guardrails.md)
- [Demo script](demo-scripts/run-demo.md)
- [APIM policies](apim-policies/README.md)
- [Web app notes](src/web/README.md)
- [MCP tool notes](src/mcp-tool/README.md)
- [Evaluation orchestration scripts](scripts/evals/README.md)

## Known limitations

- The demo uses APIM **Consumption** for affordability. Consumption does not support the full Premium v2 AI gateway feature set such as `llm-token-limit`, `llm-emit-token-metric`, semantic cache, Unified Model API and richer MCP/A2A management policies.
- APIM policies are demo-safe placeholders and may need Premium v2 rewrites for production gateway controls.
- Foundry IQ knowledge-base creation remains a postprovision TODO because the required APIs are still moving.
- Foundry agent registration/application publication is handled as a best-effort postprovision TODO via preview REST APIs.
- Entra app registration client ID is created after infrastructure deployment, so the web app starts with a placeholder and is updated by the hook.

## License

This demo is provided as-is, with no warranty, for illustrative and educational use only.
