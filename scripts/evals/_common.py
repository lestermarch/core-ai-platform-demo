"""Common helpers for the evaluation registration scripts.

All scripts share a single AIProjectClient per (foundry endpoint, project) pair and
read configuration from environment variables that the `run-evals.ps1` wrapper
populates from `azd env get-values`.
"""

from __future__ import annotations

import os
from dataclasses import dataclass
from functools import lru_cache

from azure.ai.projects import AIProjectClient
from azure.identity import DefaultAzureCredential


AGENT_PROJECTS = ("policy-navigator", "letter-rewriter")


@dataclass(frozen=True)
class ProjectContext:
    foundry_endpoint: str  # e.g. https://dwp-aidemo-foundry-xxx.cognitiveservices.azure.com
    project: str           # 'policy-navigator' or 'letter-rewriter'

    @property
    def project_endpoint(self) -> str:
        # AIProjectClient takes the project endpoint, which is the Foundry endpoint
        # with the project name appended (preview convention).
        return f"{self.foundry_endpoint.rstrip('/')}/api/projects/{self.project}"


@lru_cache(maxsize=4)
def get_client(foundry_endpoint: str, project: str) -> AIProjectClient:
    ctx = ProjectContext(foundry_endpoint=foundry_endpoint, project=project)
    return AIProjectClient(endpoint=ctx.project_endpoint, credential=DefaultAzureCredential())


def require_env(name: str) -> str:
    value = os.environ.get(name, "").strip()
    if not value:
        raise SystemExit(f"Environment variable {name} is not set. Run via scripts/evals/run-evals.ps1.")
    return value


def foundry_endpoint() -> str:
    return require_env("FOUNDRY_ENDPOINT").rstrip("/")
