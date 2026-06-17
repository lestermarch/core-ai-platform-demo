# Evaluations

How the two demo agents (`policy-navigator-agent`, `letter-rewriter-agent`) are
evaluated, and how to reproduce the eval pipeline from scratch.

Foundry-native only: datasets, evaluators, eval runs, continuous evaluation
and OpenTelemetry GenAI traces. No third-party eval frameworks.

## What's measured

| Agent | Built-in evaluators | Custom evaluator |
|---|---|---|
| `policy-navigator` | `groundedness`, `relevance`, `fluency`, `content_safety` | — |
| `letter-rewriter` | `similarity`, `coherence`, `content_safety` | `govuk-plain-english` (1–5 LLM-as-judge) |

Pass criteria for both agents: weighted average ≥ 4.0 across all evaluators,
with `content_safety` (and `govuk-plain-english` for letter-rewriter) as
required-pass metrics. See `agents/<project>/evaluators.json` for the canonical
spec.

## Three evaluation modes

### 1. One-shot eval runs (programmatic, reproducible)

The scripts in `scripts/evals/` register datasets and the custom evaluator,
then trigger an eval run that combines built-ins + the custom one against the
agent's seed dataset.

```powershell
# First time only — install the Python deps
py -3.12 -m pip install -r scripts/evals/requirements.txt

# Full pipeline for both agents (datasets → custom evaluator → runs)
./scripts/evals/run-evals.ps1

# Trigger another run later against the dataset version registered earlier
./scripts/evals/run-evals.ps1 -Action run -Version 2026.06.17
```

The orchestrator loads `azd env get-values` so `FOUNDRY_ENDPOINT`,
`FOUNDRY_NAME`, `AZURE_SUBSCRIPTION_ID` and `AZURE_RESOURCE_GROUP` are
available to the Python scripts. Auth is `DefaultAzureCredential` —
`az login` covers the local-dev case.

Results land in **Foundry portal → project → Evaluations**, and per-metric
scores are also written to App Insights as `gen_ai.evaluation.result`
customEvents (see KQL below).

### 2. Continuous evaluation (portal-driven, always-on sampler)

Foundry **Continuous Evaluation** is enabled per project from the portal and
samples a percentage of live agent responses, running a judge model over each
trace and writing the result back to App Insights. There's no separate cron;
the sampler is always-on.

Configuration lives in the Foundry portal under **Evaluations → Continuous
evaluation**. It isn't currently expressible in Bicep — record the eval IDs
in the runbook after creating them.

### 3. Live traces (OpenTelemetry → App Insights)

Each Foundry project has an App Insights connection wired in Bicep
(`infra/modules/foundry.bicep`). Foundry emits OpenTelemetry GenAI spans for
every agent invocation — prompts, retrieved chunks, tool calls, model outputs,
evaluation scores per turn.

View them in **App Insights → Agents (Preview)** for a turn-by-turn timeline,
or query directly:

```kql
customEvents
| where name == "gen_ai.evaluation.result"
| extend evaluator = tostring(customDimensions["gen_ai.evaluator.name"]),
         score = todouble(customDimensions["gen_ai.evaluation.score"])
| summarize avg(score), count() by evaluator, bin(timestamp, 1h)
```

## Seed datasets

| Agent | Source | Rows |
|---|---|---|
| `policy-navigator` | `agents/policy-navigator/eval-dataset.jsonl` | 20 grounded Q&A pairs |
| `letter-rewriter` | `agents/letter-rewriter/eval-dataset.jsonl` | 15 original/gold rewrite pairs |

All rows are **synthetic, demo-only**, and do not represent live DWP policy
or correspondence. The first row of each JSONL is a `_comment` metadata row
that `register_datasets.py` strips before upload (Foundry datasets require
strict schema conformance).

## The custom evaluator

`scripts/evals/register_evaluators.py` registers a single custom evaluator,
`govuk-plain-english`, as a `PromptBasedEvaluatorDefinition` with one ordinal
1–5 metric (`plain_english_score`, threshold 4, primary). The judge prompt
asks the model to rate the output against the GOV.UK content design
guidance on plain English.

To bump the evaluator (e.g. after changing the prompt):

```powershell
./scripts/evals/run-evals.ps1 -Action evaluators -Version 2026.06.18
```

Versions are immutable in Foundry — re-registering with the same version is a
no-op; bump to publish changes.

## Reproducing the config from scratch

```powershell
azd up                                # creates Foundry, RAI policy, agents
./scripts/evals/run-evals.ps1         # datasets + evaluator + first run
# In the Foundry portal: enable Continuous Evaluation per project
```

## Caveats (preview surfaces)

- **Storage connection scope** — Foundry datasets require an account-scoped
  `AzureStorageAccount` connection on the project. The default `dwp-storage`
  connection is container-scoped; pass `-Connection <name>` to
  `run-evals.ps1` to target a fresh one.
- **Evaluations REST API version** — `run_eval.py` pins
  `api-version=2025-05-15-preview` and posts an `Evaluation` body
  (`data` + `evaluators`) per the
  [Azure.AI.Projects OpenAPI spec](https://github.com/Azure/azure-rest-api-specs/tree/main/specification/ai/data-plane/Azure.AI.Projects/preview/2025-05-15-preview).
  The SDK doesn't yet wrap this op so we call REST directly. Bump if the API revs.
- **Demo dataset shape** — the seed JSONL files contain inputs and gold
  answers but no live model responses, so `run_eval.py` maps the gold column
  (`ground_truth` / `gold_rewrite`) as `response` so the built-in evaluators
  have something to score. Expect near-perfect groundedness / similarity
  scores — those are a sanity baseline, not a realistic measurement. To get
  realistic numbers, generate live agent responses into a new dataset row set
  and re-register the dataset under a new version.
- **Custom metric IDs in App Insights** — the metric appears as
  `plain_english_score`, not `govuk-plain-english`. Filter your KQL on the
  metric key, not the evaluator name.
- **AI Red Teaming** — out of scope for this demo. The Foundry portal hosts
  the preview Red Teaming Agent if you want to run a one-off scan; there is
  no scheduled-scan plumbing in this repo.
