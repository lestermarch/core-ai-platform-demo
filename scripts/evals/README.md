# scripts/evals — Foundry evaluation orchestration

Programmatic registration of evaluation datasets, custom evaluators, and
one-shot eval runs against the two demo agents in the Foundry projects.

This wraps the Foundry-native evaluation features so the demo doesn't depend
on the portal UI for repeatable runs. Continuous evaluation, AI red-team
scans, and the live evaluations dashboard remain portal-driven.

## What it does

| Script | Foundry surface | Purpose |
|---|---|---|
| `register_datasets.py` | `azure-ai-projects` Datasets API | Uploads `agents/<project>/eval-dataset.jsonl` as a versioned `FileDataset` |
| `register_evaluators.py` | `azure-ai-projects` Beta Evaluators API | Registers the custom `govuk-plain-english` LLM-as-judge evaluator |
| `run_eval.py` | Foundry Evaluations REST API | Triggers an evaluation run combining built-in evaluators + the custom one |
| `run-evals.ps1` | — | PowerShell orchestrator that loads the azd env and dispatches |

Built-in evaluators (`groundedness`, `relevance`, `coherence`, `fluency`,
`similarity`, `content_safety`, `indirect_attack`) are referenced by name at
run time — no registration step required.

## Why not `azure-ai-evaluation`?

The `azure-ai-evaluation` SDK depends on `pandas<3`, and pandas 3.x is the
only branch with Windows ARM64 wheels. On a Windows ARM64 dev machine the
package can't be installed. We use `azure-ai-projects` for everything the SDK
supports, and the Foundry REST API for one-shot eval runs.

## Setup

```powershell
py -3.12 -m pip install -r scripts/evals/requirements.txt
azd env select dwp-demo
az login                    # for DefaultAzureCredential
```

## Usage

```powershell
# Full pipeline — datasets + evaluator + run for both agents
./scripts/evals/run-evals.ps1

# Just register today's datasets
./scripts/evals/run-evals.ps1 -Action datasets

# Trigger a run against a previously registered dataset version
./scripts/evals/run-evals.ps1 -Action run -Version 2026.06.17

# Single project
./scripts/evals/run-evals.ps1 -Project letter-rewriter

# Target a specific (account-scoped) storage connection if the project default
# is container-scoped
./scripts/evals/run-evals.ps1 -Action datasets -Connection dwp-storage-account
```

## Caveats (preview surfaces)

- **Storage connection scope.** Foundry datasets require an account-scoped
  `AzureStorageAccount` connection. The `dwp-storage` connection created by
  the postprovision hook is container-scoped — create an account-scoped one
  in the portal first if you hit `400 Connection scope mismatch`.
- **Evaluations REST API version.** Pinned to `2025-05-15-preview`. If the
  API rev changes, update `API_VERSION` in `run_eval.py`.
- **Custom evaluator metric IDs** must be referenced by the metric key
  (`plain_english_score`), not the evaluator name, when reading results from
  Application Insights or the portal.
