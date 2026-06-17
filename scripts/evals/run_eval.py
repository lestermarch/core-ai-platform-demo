"""Trigger a Foundry evaluation run for one or both agents.

The `azure-ai-projects` 2.2 SDK exposes evaluator and dataset operations but
does not yet provide a stable client method to create one-shot evaluation
RUNS. This script therefore calls the Foundry data-plane Evaluations REST API
directly, using a managed-identity bearer token.

Per agent, it kicks off a run that:
  - Reads from the seed dataset registered by register_datasets.py
  - Targets the Foundry agent (policy-navigator-agent / letter-rewriter-agent)
  - Runs the built-in evaluators declared in agents/<project>/evaluators.json
  - Runs the custom 'govuk-plain-english' evaluator registered by
    register_evaluators.py (letter-rewriter only)

Prints the eval run ID and a portal URL for monitoring. The actual run
executes server-side and takes a few minutes.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import time
from datetime import datetime
from pathlib import Path

import requests
from azure.identity import DefaultAzureCredential

from _common import AGENT_PROJECTS, foundry_endpoint


REPO_ROOT = Path(__file__).resolve().parents[2]
DATA_PLANE_SCOPE = "https://ai.azure.com/.default"
API_VERSION = "2025-05-15-preview"


# Built-in evaluator identifiers per the Foundry catalog.
BUILTIN_EVALUATORS = {
    "policy-navigator": ["groundedness", "relevance", "fluency", "content_safety"],
    "letter-rewriter": ["similarity", "coherence", "content_safety"],
}


def get_token() -> str:
    cred = DefaultAzureCredential()
    return cred.get_token(DATA_PLANE_SCOPE).token


def project_base(project: str) -> str:
    return f"{foundry_endpoint()}/api/projects/{project}"


def load_evaluators_config(project: str) -> dict:
    cfg = REPO_ROOT / "agents" / project / "evaluators.json"
    return json.loads(cfg.read_text(encoding="utf-8"))


def build_evaluator_refs(project: str) -> dict:
    """Map evaluator name → Foundry evaluator reference."""
    refs = {}
    for name in BUILTIN_EVALUATORS[project]:
        refs[name] = {
            "evaluatorId": f"azureml://registries/azureml/models/{name}-evaluator/labels/latest"
        }
    if project == "letter-rewriter":
        refs["govuk_plain_english"] = {"evaluatorName": "govuk-plain-english"}
    return refs


def trigger_run(project: str, dataset_name: str, dataset_version: str, agent_name: str) -> dict:
    url = f"{project_base(project)}/evaluations/runs:run?api-version={API_VERSION}"
    body = {
        "displayName": f"{project}-seed-{datetime.utcnow().strftime('%Y%m%dT%H%M%SZ')}",
        "data": {
            "type": "dataset",
            "datasetName": dataset_name,
            "datasetVersion": dataset_version,
        },
        "target": {
            "type": "agent",
            "agentName": agent_name,
        },
        "evaluators": build_evaluator_refs(project),
    }
    headers = {"Authorization": f"Bearer {get_token()}", "Content-Type": "application/json"}
    print(f"[{project}] POST {url}")
    r = requests.post(url, json=body, headers=headers, timeout=60)
    if not r.ok:
        print(f"[{project}] failed {r.status_code}: {r.text[:500]}", file=sys.stderr)
        r.raise_for_status()
    return r.json()


def portal_url(project: str, run_id: str) -> str:
    foundry_name = os.environ.get("FOUNDRY_NAME", "<foundry-account>")
    return (
        f"https://ai.azure.com/projectoverview?wsid="
        f"/subscriptions/{os.environ.get('AZURE_SUBSCRIPTION_ID','')}"
        f"/resourceGroups/{os.environ.get('AZURE_RESOURCE_GROUP','')}"
        f"/providers/Microsoft.CognitiveServices/accounts/{foundry_name}/projects/{project}"
        f"#evaluation/runs/{run_id}"
    )


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--dataset-version", required=True, help="Version registered by register_datasets.py")
    p.add_argument("--project", choices=(*AGENT_PROJECTS, "all"), default="all")
    args = p.parse_args()

    targets = AGENT_PROJECTS if args.project == "all" else (args.project,)
    started = []
    for proj in targets:
        dataset_name = f"{proj}-eval-seed"
        agent_name = f"{proj}-agent"
        try:
            run = trigger_run(proj, dataset_name, args.dataset_version, agent_name)
            run_id = run.get("id") or run.get("name") or "<unknown>"
            print(f"[{proj}] started run {run_id}")
            print(f"[{proj}] portal: {portal_url(proj, run_id)}")
            started.append((proj, run_id))
        except requests.HTTPError as e:
            print(f"[{proj}] error: {e}", file=sys.stderr)

    if started:
        print()
        print("Runs queued. Results appear in the Foundry portal Evaluations blade")
        print("once the server-side run completes (typically a few minutes).")


if __name__ == "__main__":
    main()
