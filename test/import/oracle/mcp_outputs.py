#!/usr/bin/env python3
"""Brain 2's MCP read-tool outputs on an instance, for the read-tools oracle test (P4-04, F-05).

Usage:
    python3 -I test/import/oracle/mcp_outputs.py <instance-dir> [--brain2 PATH] [--now ISO]

Each call is one Brain 2's mcp_server.call_tool answered (the server's own functions, nothing re-implemented here),
with the arguments CALLS names and one call per record the instance holds, so Brain answers the same calls over the
same data and test/import/read_tools_oracle_test.rb compares them, but for the differences allowed_differences.yml
lists. A `brain_read` call is made only for a file the instance really has.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path

DEFAULT_NOW = "2026-12-01T12:00:00-03:00"

# The fixed calls: each tool with Brain 2's defaults, and with a filter; brain_query over the index views (P4-04a).
# The oracle reads the views whose names Brain keeps for Brain 2 (`actions`, `deliveries`, `aliases`, `planning`,
# `processes`, `opportunities`, `edges`); the fiches of the entities whose names are Brain's own tables answer
# through the entity calls below. Left out, with their reasons: `is_overdue` in SQL (Brain 2 froze it at index
# time, the view is read-time — the fiches and the actions list bind the day), the artifact edges (Brain names an
# artifact by its original's code where Brain 2 named it by the vault path), and raw SQL against `people`,
# `decisions`, `questions` and `proposals` (Brain's own tables: the names hold Brain's columns). The refusals come
# too: a write, two statements, a pragma and an attach; and the runaway SELECT, cut by each side's own deadline.
CALLS = [
    ("brain_overview", {}),
    ("brain_search", {"query": "forno"}),
    ("brain_search", {"query": "forno lenha", "limit": 3}),
    ("brain_search", {"query": "nada que exista"}),
    ("brain_actions", {}),
    ("brain_actions", {"include_closed": True}),
    ("brain_actions", {"list": "waiting"}),
    ("brain_decisions", {}),
    ("brain_decisions", {"since": "2026-11-25"}),
    ("brain_timeline", {}),
    ("brain_timeline", {"days_back": 7, "days_ahead": 7}),
    ("brain_wins", {}),
    ("brain_wins", {"weeks": 2}),
    ("brain_query", {}),
    ("brain_query", {"sql": "SELECT id, title, status, list, owner, project, deliverable, priority, due, is_open FROM actions ORDER BY id"}),
    ("brain_query", {"sql": "SELECT id, title, closed, last_activity, is_open, is_blocked FROM actions WHERE is_open = 1 ORDER BY id"}),
    ("brain_query", {"sql": "SELECT id, title, date, ref, result, impact FROM deliveries ORDER BY id"}),
    ("brain_query", {"sql": "SELECT person_id FROM aliases WHERE alias_fold = 'mari-demo'"}),
    ("brain_query", {"sql": "SELECT id, kind, parent, title, status, due, done, weight, progress FROM planning ORDER BY id"}),
    ("brain_query", {"sql": "SELECT id, title, area, hours_month FROM processes ORDER BY id"}),
    ("brain_query", {"sql": "SELECT id, title, area, status, ice, ice_suggested FROM opportunities ORDER BY id"}),
    ("brain_query", {"sql": "SELECT src, rel, dst FROM edges WHERE rel NOT LIKE 'artifact%' ORDER BY src, rel, dst"}),
    ("brain_query", {"sql": "DELETE FROM actions"}),
    ("brain_query", {"sql": "SELECT 1; SELECT 2"}),
    ("brain_query", {"sql": "PRAGMA table_info(actions)"}),
    ("brain_query", {"sql": "ATTACH DATABASE 'x' AS y"}),
    ("brain_query", {"sql": "WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM c) SELECT COUNT(*) FROM c"}),
    ("brain_query", {"entity": "TASK-9999"}),
    ("brain_query", {"entity": "nada"}),
    ("brain_query", {"person": "ninguém"}),
]


def _resolve_brain2(explicit: str | None) -> Path:
    candidates = []
    if explicit:
        candidates.append(Path(explicit))
    env_dir = os.environ.get("BRAIN2_DIR")
    if env_dir:
        candidates.append(Path(env_dir))
    candidates.append(Path.home() / "Github" / "oss" / "brain2")
    for cand in candidates:
        if (cand / "brainlib" / "core.py").is_file():
            return cand.resolve()
    raise SystemExit("Brain 2 checkout not found; pass --brain2 PATH or set BRAIN2_DIR")


def outputs(instance_dir: Path, brain2_dir: Path, now_iso: str = DEFAULT_NOW) -> dict:
    os.environ["BRAIN_NOW"] = now_iso
    os.environ["BRAIN_HOME"] = str(instance_dir.resolve())
    brain2_str = str(brain2_dir)
    if brain2_str not in sys.path:
        sys.path.insert(0, brain2_str)

    from brainlib import core, mcp_server

    b = core.Brain()
    calls = list(CALLS)
    # One call per record: each project, each person, each process and opportunity (P4-04b's, refused as unknown
    # until it lands), the plan file and a document of each kind the instance has.
    for pid in sorted(b.plan.projects):
        calls.append(("brain_project", {"id": pid}))
    for person in sorted(b.state.people):
        calls.append(("brain_person", {"name": person}))
    calls.append(("brain_project", {"id": "PROJ-9999"}))
    calls.append(("brain_person", {"name": "ninguém"}))
    # The portfolio's four (P4-04b): one call per process and opportunity, the overview, the list with its filters, and
    # the rubric beside a scored ficha; the unknown ids are refused as not_found here.
    calls.append(("portfolio_overview", {}))
    for proc in sorted(b.state.processes):
        calls.append(("process", {"id": proc}))
    for oid in sorted(b.state.opportunities):
        calls.append(("opportunity", {"id": oid}))
    calls.append(("process", {"id": "PROC-9999"}))
    calls.append(("opportunity", {"id": "OPP-9999"}))
    calls.append(("opportunities", {}))
    calls.append(("opportunities", {"status": "triagem"}))
    calls.append(("opportunities", {"area": "producao"}))
    calls.append(("opportunities", {"area": "Cozinha"}))
    calls.append(("opportunities", {"status": "nada que exista"}))
    scored = next((oid for oid in sorted(b.state.opportunities) if b.state.opportunities[oid].score), None)
    if scored:
        calls.append(("opportunity", {"id": scored, "rubric": True}))
    calls.append(("brain_read", {"path": "PLANNING/goals.md"}))
    calls.append(("brain_read", {"path": "RAW/2026/01/01/nada.md"}))
    for art in sorted(b.state.artifacts.values(), key=lambda it: it.id):
        if (b.inst.vault / art.id).is_file():
            calls.append(("brain_read", {"path": art.id}))
    for raw in sorted({art.raw for art in b.state.artifacts.values() if art.raw}):
        if (b.inst.vault / raw).is_file():
            calls.append(("brain_read", {"path": raw}))
            break

    # brain_query (P4-04a): one fiche per prefix the instance holds, the owner's fiche, the actions of the first
    # project, and an entity with no table of its own (the last event). Feedbacks keep no Brain records, so no FB
    # fiche is asked: Brain 2 answered theirs from a table Brain does not hold.
    for records in (b.state.actions, b.state.decisions, b.state.deliveries, b.state.processes, b.state.opportunities,
                    b.state.questions, b.state.proposals):
        if records:
            calls.append(("brain_query", {"entity": sorted(records)[0]}))
    if b.plan.goals:
        calls.append(("brain_query", {"entity": sorted(b.plan.goals)[0]}))
    if b.plan.projects:
        calls.append(("brain_query", {"entity": sorted(b.plan.projects)[0]}))
        calls.append(("brain_query", {"project": sorted(b.plan.projects)[0]}))
    deliverables = sorted(it for it in b.plan.deliverables if "." in it)
    if deliverables:
        calls.append(("brain_query", {"entity": deliverables[0]}))
    for mid in sorted(b.state.messages)[:2]:
        calls.append(("brain_query", {"entity": mid}))
    if b.state.people:
        calls.append(("brain_query", {"person": sorted(b.state.people)[0]}))

    return {"now": now_iso, "calls": [
        {"name": name, "arguments": args, "output": _call(mcp_server, name, args)} for name, args in calls
    ]}


def _call(mcp_server, name: str, args: dict):
    """As the server's tools/call did: BrainError is its `erro:` text, and nothing else is caught."""
    try:
        return {"result": mcp_server.call_tool(name, args)}
    except Exception as e:  # noqa: BLE001 — util.BrainError: the server answered `erro: …` with isError
        return {"error": str(e)}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("instance", type=Path)
    parser.add_argument("--brain2", type=str, default=None)
    parser.add_argument("--now", type=str, default=DEFAULT_NOW)
    args = parser.parse_args()
    print(json.dumps(outputs(args.instance, _resolve_brain2(args.brain2), args.now), ensure_ascii=False, default=str))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
