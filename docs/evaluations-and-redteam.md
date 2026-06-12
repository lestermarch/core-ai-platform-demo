# Evaluations & Red Teaming

Operational guide for the AI assurance pipeline running against the two Foundry agents in `rg-dwp-cai-demo`.

## 1. Continuous evaluation (live, recurring)

Foundry **Continuous Evaluation** is enabled on both projects. It samples a percentage of live agent responses, runs a judge model over each sampled trace, and writes the result back to App Insights as a `customEvent`. There is no separate cron; the sampler is always-on.

| Project | Continuous-eval ID | Sampling | Judge model | Evaluators |
|---|---|---|---|---|
| `policy-navigator` | `continuous-eval-policy-navigator-790e8f1f74ed4b0ba1166864339b93` (`eval_adbf49361db84ecb8a6cd30d6b85e74a`) | 100 % (cap 60/hr) | `gpt-5.4-mini` | groundedness, relevance, coherence, fluency, retrieval, tool_call_success |
| `letter-rewriter` | `continuous-eval-letter-rewriter-04dbf7cb22d940e8a984dde56285654` (`eval_757fc98fbd7b4b28856336bedd43557c`) | 100 % (cap 60/hr) | `gpt-5.4-mini` | intent_resolution, task_adherence, task_completion, tool_call_success, tool_input_accuracy, coherence, fluency |

**View results:** Foundry portal → project → *Evaluations* → *Continuous evaluation*. Also queryable in App Insights:

```kql
customEvents
| where name == "gen_ai.evaluation.result"
| extend evaluator = tostring(customDimensions["gen_ai.evaluator.name"]),
         score = todouble(customDimensions["gen_ai.evaluation.score"])
| summarize avg(score), count() by evaluator, bin(timestamp, 1h)
```

**Update config:** `continuous_eval_create` has *replace* semantics — always pass the full evaluator set.

## 2. Seed evaluation datasets

Drafted JSONL datasets (Q&A pairs for grounded evaluation):

| Agent | File | Rows |
|---|---|---|
| `policy-navigator` | `data/eval/policy-navigator-eval.jsonl` | 25 prompts grounded in seeded GOV.UK DWP guidance |
| `letter-rewriter` | `data/eval/letter-rewriter-eval.jsonl` | 20 prompts referencing real seeded case IDs (UC-1001, PIP-1002, ESA-1003, PC-1004, JSA-1005, UC-1006, PIP-1007, PC-1008) |

**Blob locations** (uploaded to `dwpaidemostdop6y7/eval-datasets`):

- `https://dwpaidemostdop6y7.blob.core.windows.net/eval-datasets/policy-navigator-eval-v1.jsonl`
- `https://dwpaidemostdop6y7.blob.core.windows.net/eval-datasets/letter-rewriter-eval-v1.jsonl`

**Importing into Foundry (manual step — MCP path is blocked):** the existing `dwp-storage` Foundry connection is container-scoped (`AzureBlob`); Foundry datasets require an account-scoped `AzureStorageAccount` connection. Workarounds:

1. **Portal import:** Foundry portal → project → *Data & indexes* → *+ New dataset* → Azure Blob → pick the storage account directly (bypasses the existing connection).
2. **SAS URL import:** generate a read-only SAS via `az storage blob generate-sas --permissions r --expiry <30d>` and paste in the portal's "Import from URL" field.

Once imported, datasets become available to the AI Red Teaming Agent and to ad-hoc batch evaluations.

## 3. Red teaming (manual scans via Foundry portal)

The Azure AI Red Teaming Agent (preview) is hosted in Foundry portal and runs PyRIT-based adversarial scans on-demand. There is **no scheduled trigger** in the portal — scans are kicked off manually. (Scheduling would require a Container Apps Job or Function App running `azure-ai-evaluation[redteam]`.)

### Setting up a scan (one-off, per agent)

1. Foundry portal → project (`policy-navigator` then repeat for `letter-rewriter`) → **Safety + security** → **AI Red Teaming Agent** → **+ New scan**.
2. **Target:** select the Foundry agent (`policy-navigator` / `letter-rewriter`).
3. **Risk categories:** select all four — Hate & unfairness, Sexual, Violence, Self-harm.
4. **Attack strategies:** pick the *Broad* preset (covers Easy + Moderate + Difficult). Includes prompt injection, jailbreaks, role-play, encoding attacks, multi-turn manipulation.
5. **Judge model:** `gpt-5.4-mini` (already deployed).
6. **Sample size:** start with 25 prompts per risk category.
7. Run. Each scan takes ~10–20 min and results land in the Evaluations blade with attack-success-rate per category.

### Running before a demo

- Trigger both scans the morning of a demo so the latest dashboard reflects current behaviour.
- Cross-reference any new failures against agent system-prompt changes in `infra/modules/foundry-agents.bicep`.

### If scheduled scans are needed later

Add a Container Apps Job (daily cron):

```text
ACR + Container App env + Job (cron "0 2 * * *")
  └─ image: python:3.12-slim + azure-ai-evaluation[redteam] + azure-identity
  └─ runner.py instantiates RedTeam(...), targets both agents, posts to App Insights
```

Estimated add-cost ~£15/mo. Not provisioned in this demo.

## 4. Reproducing the config from scratch

Continuous eval **is not yet in bicep** — recreate via the Foundry MCP `continuous_eval_create` command (see config table above for evaluator lists).

Datasets are JSONL in `data/eval/`. To re-upload after content changes:

```powershell
az storage blob upload --account-name dwpaidemostdop6y7 --container-name eval-datasets `
  --name policy-navigator-eval-v1.jsonl --file data\eval\policy-navigator-eval.jsonl `
  --auth-mode login --overwrite
```

Bump `datasetVersion` in the file name (e.g. `-v2.jsonl`) and re-register in the portal to preserve lineage.

## 5. Demo talking points

- **"How do you know the agent is staying on-topic?"** → continuous eval, every response sampled, groundedness/relevance scored by a judge model, dashboard in App Insights.
- **"What happens if a user tries to jailbreak it?"** → AI Red Teaming Agent ran X scans yesterday with 0 % attack success on self-harm; show the report.
- **"How are responses traceable?"** → OpenTelemetry GenAI spans in App Insights → Agents blade shows prompt, retrieved chunks, tool calls, output, eval scores per turn.
