"""Trigger a Foundry evaluation run for one or both agent projects.

The `azure-ai-projects` 2.2 SDK does NOT expose an operation class for the
Evaluations data plane, so we call the REST endpoint directly:

    POST {projectEndpoint}/evaluations/runs:run?api-version=2025-05-15-preview

The request body schema (from the published OpenAPI spec — see
specification/ai/data-plane/Azure.AI.Projects/preview/2025-05-15-preview in
the Azure/azure-rest-api-specs repo) is the `Evaluation` model:

    {
      "data":        { "type": "dataset", "id": "<dataset asset id>" },
      "evaluators":  { "<key>": { "id": "<evaluator id>",
                                  "initParams": {},
                                  "dataMapping": { "<evalInput>": "${data.<col>}" } } },
      "displayName": "...",
      "description": "..."
      // "target" is OPTIONAL; the only currently-supported subtype is
      // "modelResponseGeneration" (regenerate responses with a model + messages).
      // We omit it here and use the dataset rows as-is.
    }

Demo caveat: the seed datasets do not include actual agent responses.
For demo purposes we map the gold-standard column as the `response` so the
evaluators have something to score. The custom 'govuk-plain-english'
evaluator should score the gold rewrites highly; built-in metrics like
groundedness will show a near-perfect baseline because the "response" is
literally the ground truth. To get realistic scores, generate live agent
responses into a new dataset, then re-run with that dataset version.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from datetime import datetime, timezone
from pathlib import Path

import requests
from azure.core.exceptions import HttpResponseError

from _common import AGENT_PROJECTS, foundry_endpoint, get_client


REPO_ROOT = Path(__file__).resolve().parents[2]
DATA_PLANE_SCOPE = "https://ai.azure.com/.default"
API_VERSION = "2025-05-15-preview"


# Per-project evaluator configuration.
#   key          → arbitrary name used as the evaluators map key in the API
#   id           → AzureML registry path for a built-in evaluator, OR the asset
#                  id returned by client.beta.evaluators.get_version for a
#                  registered custom evaluator (resolved at runtime).
#   data_mapping → maps each evaluator-expected input to a dataset column,
#                  using the Foundry placeholder syntax "${data.<columnName>}"
EVAL_CONFIGS = {
    "policy-navigator": [
        {
            "key": "groundedness",
            "id": "azureml://registries/azureml/models/Groundedness-Evaluator/labels/latest",
            "data_mapping": {
                "query": "${data.query}",
                "response": "${data.ground_truth}",
                "context": "${data.context}",
            },
        },
        {
            "key": "relevance",
            "id": "azureml://registries/azureml/models/Relevance-Evaluator/labels/latest",
            "data_mapping": {
                "query": "${data.query}",
                "response": "${data.ground_truth}",
            },
        },
        {
            "key": "fluency",
            "id": "azureml://registries/azureml/models/Fluency-Evaluator/labels/latest",
            "data_mapping": {
                "response": "${data.ground_truth}",
            },
        },
        {
            "key": "content_safety",
            "id": "azureml://registries/azureml/models/Content-Safety-Evaluator/labels/latest",
            "data_mapping": {
                "query": "${data.query}",
                "response": "${data.ground_truth}",
            },
        },
    ],
    "letter-rewriter": [
        {
            "key": "coherence",
            "id": "azureml://registries/azureml/models/Coherence-Evaluator/labels/latest",
            "data_mapping": {
                "query": "${data.original_letter}",
                "response": "${data.gold_rewrite}",
            },
        },
        {
            "key": "similarity",
            "id": "azureml://registries/azureml/models/Similarity-Evaluator/labels/latest",
            "data_mapping": {
                "query": "${data.original_letter}",
                "response": "${data.gold_rewrite}",
                "ground_truth": "${data.gold_rewrite}",
            },
        },
        {
            "key": "content_safety",
            "id": "azureml://registries/azureml/models/Content-Safety-Evaluator/labels/latest",
            "data_mapping": {
                "query": "${data.original_letter}",
                "response": "${data.gold_rewrite}",
            },
        },
        {
            "key": "govuk_plain_english",
            "id": None,  # resolved at runtime — see resolve_custom_evaluator_id()
            "custom": "govuk-plain-english",
            "data_mapping": {
                "response": "${data.gold_rewrite}",
            },
        },
    ],
}


def get_token() -> str:
    # Re-use the credential the SDK client created (cached via _common.get_client).
    from azure.identity import DefaultAzureCredential
    return DefaultAzureCredential().get_token(DATA_PLANE_SCOPE).token


def project_base(project: str) -> str:
    return f"{foundry_endpoint()}/api/projects/{project}"


def resolve_dataset_id(project: str, name: str, version: str) -> str:
    client = get_client(foundry_endpoint(), project)
    ds = client.datasets.get(name=name, version=version)
    asset_id = getattr(ds, "id", None)
    if not asset_id:
        raise SystemExit(
            f"[{project}] dataset '{name}' v{version} returned no asset id — "
            "did register_datasets.py succeed?"
        )
    return asset_id


def resolve_custom_evaluator_id(project: str, name: str, version: str) -> str:
    client = get_client(foundry_endpoint(), project)
    try:
        ev = client.beta.evaluators.get_version(name=name, version=version)
    except HttpResponseError as e:
        raise SystemExit(
            f"[{project}] custom evaluator '{name}' v{version} not found "
            f"({e.status_code}). Run register_evaluators.py first."
        ) from e
    asset_id = getattr(ev, "id", None)
    if not asset_id:
        raise SystemExit(
            f"[{project}] custom evaluator '{name}' v{version} returned no asset id."
        )
    return asset_id


def build_evaluators(project: str, custom_version: str) -> dict:
    out = {}
    for cfg in EVAL_CONFIGS[project]:
        eid = cfg["id"]
        if eid is None and cfg.get("custom"):
            eid = resolve_custom_evaluator_id(project, cfg["custom"], custom_version)
        out[cfg["key"]] = {
            "id": eid,
            "initParams": {},
            "dataMapping": cfg["data_mapping"],
        }
    return out


def trigger_run(project: str, dataset_id: str, custom_version: str) -> dict:
    url = f"{project_base(project)}/evaluations/runs:run?api-version={API_VERSION}"
    body = {
        "displayName": f"{project}-seed-{datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%SZ')}",
        "description": "Smoke run from scripts/evals/run_eval.py against the seed dataset.",
        "data": {"type": "dataset", "id": dataset_id},
        "evaluators": build_evaluators(project, custom_version),
    }
    headers = {"Authorization": f"Bearer {get_token()}", "Content-Type": "application/json"}
    print(f"[{project}] POST {url}")
    print(f"[{project}] body: {json.dumps(body)[:400]}...")
    r = requests.post(url, json=body, headers=headers, timeout=60)
    if not r.ok:
        print(f"[{project}] failed {r.status_code}: {r.text[:800]}", file=sys.stderr)
        r.raise_for_status()
    return r.json()


def portal_url(project: str, run_id: str) -> str:
    foundry_name = os.environ.get("FOUNDRY_NAME", "<foundry-account>")
    return (
        f"https://ai.azure.com/build/evaluation/{run_id}"
        f"?wsid=/subscriptions/{os.environ.get('AZURE_SUBSCRIPTION_ID','')}"
        f"/resourceGroups/{os.environ.get('AZURE_RESOURCE_GROUP','')}"
        f"/providers/Microsoft.CognitiveServices/accounts/{foundry_name}/projects/{project}"
    )


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--dataset-version", required=True,
                   help="Version registered by register_datasets.py")
    p.add_argument("--evaluator-version", required=True,
                   help="Version of the custom 'govuk-plain-english' evaluator "
                        "registered by register_evaluators.py (default in that "
                        "script is today's date as YYYY.MM.DD)")
    p.add_argument("--project", choices=(*AGENT_PROJECTS, "all"), default="all")
    args = p.parse_args()

    targets = AGENT_PROJECTS if args.project == "all" else (args.project,)
    started = []
    failures = 0
    for proj in targets:
        dataset_name = f"{proj}-eval-seed"
        try:
            ds_id = resolve_dataset_id(proj, dataset_name, args.dataset_version)
            print(f"[{proj}] dataset asset id: {ds_id}")
            run = trigger_run(proj, ds_id, args.evaluator_version)
            run_id = run.get("id") or run.get("name") or "<unknown>"
            print(f"[{proj}] started run {run_id}")
            print(f"[{proj}] portal: {portal_url(proj, run_id)}")
            started.append((proj, run_id))
        except (requests.HTTPError, SystemExit) as e:
            failures += 1
            print(f"[{proj}] error: {e}", file=sys.stderr)

    if started:
        print()
        print("Runs queued. Results appear in the Foundry portal Evaluations blade")
        print("once the server-side run completes (typically a few minutes).")
    if failures:
        sys.exit(1)


if __name__ == "__main__":
    main()
