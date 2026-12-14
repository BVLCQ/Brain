#!/usr/bin/env python3
"""Score duplicate candidates with Brain 2's own dupes.py, for parity with Task::Similarity (P1-08).

Usage:
    python3 -I -B test/import/oracle/dupes_scores.py [--brain2 PATH] < cases.json > scores.json

`cases.json` holds `corpus` (every task's title, for the IDF), `stems` (texts) and `pairs` (`a` and `b` profiles:
`id`, `title`, `link`, `project`, `deliverable`, `people`). The output repeats them with Brain 2's stems, weights,
scores and reasons; `test/fixtures/files/dupes_oracle.json` is this output, committed.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from types import SimpleNamespace

ORACLE_DIR = Path(__file__).resolve().parent


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Score duplicate candidates with Brain 2's dupes.py.")
    parser.add_argument("--brain2", type=str, default=str(Path.home() / "Github/oss/brain2"))
    args = parser.parse_args(argv)

    brain2 = Path(args.brain2).expanduser().resolve()
    sys.path.insert(0, str(brain2))
    from brainlib import dupes

    cases = json.load(sys.stdin)
    index = dupes.Index([SimpleNamespace(title=title) for title in cases["corpus"]])
    stems = [{"text": text, "stems": sorted(dupes.stems(text))} for text in cases["stems"]]
    every_stem = sorted({stem for title in cases["corpus"] for stem in dupes.stems(title)} | {"forno", "ausen"})
    pairs = []
    for pair in cases["pairs"]:
        score, why = index.score(_profile(pair["a"]), _profile(pair["b"]))
        pairs.append({**pair, "score": score, "why": why})

    json.dump({
        "brain2_commit": (ORACLE_DIR / "BRAIN2_COMMIT").read_text(encoding="utf-8").strip(),
        "corpus": cases["corpus"],
        "stems": stems,
        "weights": {stem: index.w(stem) for stem in every_stem},
        "pairs": pairs,
    }, sys.stdout, ensure_ascii=False, indent=2)
    sys.stdout.write("\n")
    return 0


def _profile(given: dict) -> dict:
    return {"id": given.get("id"), "title": given["title"], "link": given.get("link") or "",
            "project": given.get("project") or "", "deliverable": given.get("deliverable") or "",
            "people": list(given.get("people") or [])}


if __name__ == "__main__":
    raise SystemExit(main())
