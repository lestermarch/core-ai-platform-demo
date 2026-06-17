"""Register the seed evaluation datasets as Foundry FileDataset versions.

Uploads `agents/<project>/eval-dataset.jsonl` as a versioned dataset in the
matching Foundry project. Version defaults to today's date; pass --version to
override.

Note: Foundry datasets require an account-scoped AzureStorageAccount connection
on the project. Pass --connection to target a specific connection; if omitted,
the project default is used. The repository's existing `dwp-storage` connection
is container-scoped and will fail with a clear error — create an account-scoped
connection in the portal first if needed.
"""

from __future__ import annotations

import argparse
import json
import os
from datetime import date
from pathlib import Path

from _common import AGENT_PROJECTS, foundry_endpoint, get_client


REPO_ROOT = Path(__file__).resolve().parents[2]


def strip_comment_rows(src: Path, dst: Path) -> int:
    """Foundry can't parse our `_comment` metadata rows; copy non-comment rows."""
    rows = 0
    with src.open("r", encoding="utf-8") as fin, dst.open("w", encoding="utf-8") as fout:
        for line in fin:
            line = line.strip()
            if not line:
                continue
            try:
                obj = json.loads(line)
            except json.JSONDecodeError:
                continue
            if isinstance(obj, dict) and "_comment" in obj:
                continue
            fout.write(json.dumps(obj) + "\n")
            rows += 1
    return rows


def register(project: str, version: str, connection: str | None) -> None:
    src = REPO_ROOT / "agents" / project / "eval-dataset.jsonl"
    if not src.exists():
        raise SystemExit(f"Dataset file not found: {src}")

    clean = src.with_suffix(".clean.jsonl")
    try:
        n = strip_comment_rows(src, clean)
        dataset_name = f"{project}-eval-seed"
        print(f"[{project}] uploading {n} rows as dataset '{dataset_name}' v{version}")

        client = get_client(foundry_endpoint(), project)
        kwargs = {
            "name": dataset_name,
            "version": version,
            "file_path": str(clean),
        }
        if connection:
            kwargs["connection_name"] = connection

        ds = client.datasets.upload_file(**kwargs)
        print(f"[{project}] registered: id={ds.id}")
    finally:
        if clean.exists():
            os.unlink(clean)


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--version", default=date.today().strftime("%Y.%m.%d"))
    p.add_argument("--connection", help="Foundry storage connection name (account-scoped)")
    p.add_argument("--project", choices=(*AGENT_PROJECTS, "all"), default="all")
    args = p.parse_args()

    targets = AGENT_PROJECTS if args.project == "all" else (args.project,)
    for proj in targets:
        register(proj, args.version, args.connection)


if __name__ == "__main__":
    main()
