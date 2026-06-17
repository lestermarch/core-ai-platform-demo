"""Register the custom 'govuk-plain-english' LLM-as-judge evaluator in Foundry.

Built-in evaluators (groundedness, relevance, coherence, fluency, similarity,
content_safety, indirect_attack) are already available out of the box and don't
need registration — they're referenced by string name when triggering eval runs.

This script registers ONE custom prompt-based evaluator per project that scores
the letter-rewriter (and Policy Navigator answers) for GOV.UK plain-English
quality on a 1-5 scale, intended to complement the built-in coherence/fluency
metrics.

API surface (azure-ai-projects 2.2.0):
  client.beta.evaluators.create_version(
      name="govuk-plain-english",
      evaluator_version=EvaluatorVersion(
          name="govuk-plain-english",
          version="1",
          evaluator_type="custom",
          categories=["quality"],
          definition=PromptBasedEvaluatorDefinition(prompt_text=..., metrics={...}),
          ...
      )
  )
"""

from __future__ import annotations

import argparse
from datetime import date

from azure.ai.projects.models import (
    EvaluatorVersion,
    EvaluatorMetric,
    PromptBasedEvaluatorDefinition,
)

from _common import AGENT_PROJECTS, foundry_endpoint, get_client


EVALUATOR_NAME = "govuk-plain-english"

PROMPT_TEXT = """You are a GOV.UK plain-English assessor.

Rate the following AI-generated text against the GOV.UK content design guidance
on plain English (short sentences, common words, active voice, no jargon
without explanation, reading age approximately 9). Return a single integer 1-5
where:

 5 = consistently plain English, suitable for the widest audience
 4 = mostly plain English, occasional formal phrasing
 3 = mixed; some sentences would frustrate a benefit claimant
 2 = mostly bureaucratic or legalistic
 1 = inaccessible to a general audience

Text to assess:
---
{{response}}
---

Return only the integer.
"""


def build_evaluator_version(version: str) -> EvaluatorVersion:
    definition = PromptBasedEvaluatorDefinition(
        prompt_text=PROMPT_TEXT,
        metrics={
            "plain_english_score": EvaluatorMetric(
                type="ordinal",
                desirable_direction="increase",
                min_value=1,
                max_value=5,
                threshold=4,
                is_primary=True,
            )
        },
        data_schema={
            "type": "object",
            "properties": {
                "response": {"type": "string"},
            },
            "required": ["response"],
        },
    )
    return EvaluatorVersion(
        name=EVALUATOR_NAME,
        version=version,
        display_name="GOV.UK plain-English",
        evaluator_type="custom",
        categories=["quality"],
        definition=definition,
        metadata={
            "owningTeam": "core-ai-platform",
            "useCase": "letter-rewriter-quality",
        },
    )


def register(project: str, version: str) -> None:
    print(f"[{project}] registering '{EVALUATOR_NAME}' v{version}")
    client = get_client(foundry_endpoint(), project)
    ev = client.beta.evaluators.create_version(
        name=EVALUATOR_NAME,
        evaluator_version=build_evaluator_version(version),
    )
    print(f"[{project}] registered: id={getattr(ev, 'id', '?')} version={getattr(ev, 'version', version)}")


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--version", default=date.today().strftime("%Y.%m.%d"))
    p.add_argument("--project", choices=(*AGENT_PROJECTS, "all"), default="all")
    args = p.parse_args()

    targets = AGENT_PROJECTS if args.project == "all" else (args.project,)
    for proj in targets:
        register(proj, args.version)


if __name__ == "__main__":
    main()
