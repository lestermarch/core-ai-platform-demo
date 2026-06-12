# Foundry agent assets

This folder contains portable, declarative assets for the two demo Foundry Projects:

- `policy-navigator/` defines `policy-navigator-agent`, its Foundry IQ knowledge base, guardrails, evaluators and seed Q&A dataset.
- `letter-rewriter/` defines `letter-rewriter-agent`, its APIM-hosted MCP tool reference, guardrails, evaluators and seed rewrite dataset.

## Postprovision hook contract

Foundry agent application creation is not fully Bicep-able for this demo. The `azd` postprovision hook is expected to consume these files after core infrastructure exists:

1. Read `policy-navigator/knowledge-base.yaml`, upload/download the public sources listed in `../data/policy-docs-seed.md` into the `policy-docs` blob container, create or update the AI Search index `dwp-policy-idx`, and register the Foundry IQ knowledge base `dwp-policy-kb` with vector and semantic retrieval.
2. Read each `agent.yaml`, resolve placeholders such as `${APIM_BASE_URL}` and `${POLICY_STORAGE_ACCOUNT_NAME}` from the azd environment, then create or update the Foundry prompt agent in the named project.
3. Attach each `guardrails.json` object to its agent and preserve compliance metadata for audit mapping.
4. Register each `evaluators.json` suite and upload the matching `eval-dataset.jsonl`. JSONL rows containing `_comment` are metadata-only and should be ignored by import code.
5. Upsert `../data/case-stub-seed.json` into the Cosmos DB `aidemo` database, `case-stub` container, using `/caseId` as the partition key.
6. Use the platform default Cosmos thread persistence for agent conversations in the `threads` container.

All evaluation and case data in this repository is synthetic and for demo use only. Do not use it for live claimant decisions or correspondence.
