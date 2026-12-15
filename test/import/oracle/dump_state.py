#!/usr/bin/env python3
"""Canonical deterministic state dump of a Brain 2 instance.

Usage:
    python3 -I test/import/oracle/dump_state.py <instance-dir> [--brain2 PATH] [--now ISO] [--no-validate]
"""
from __future__ import annotations

import argparse
import json
import os
import sys
from collections import Counter
from pathlib import Path

DEFAULT_NOW = "2026-12-01T12:00:00-03:00"


def _iso(val) -> str | None:
    return val.isoformat() if val is not None and hasattr(val, "isoformat") else val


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


def dump_instance(instance_dir: Path, brain2_dir: Path, now_iso: str = DEFAULT_NOW, validate: bool = True) -> dict:
    os.environ["BRAIN_NOW"] = now_iso
    brain2_str = str(brain2_dir)
    if brain2_str not in sys.path:
        sys.path.insert(0, brain2_str)

    from brainlib import config, core, model

    inst = config.load(instance_dir.resolve())
    b = core.Brain(inst)
    if validate:
        problems = b.validate_all()
        if problems:
            raise RuntimeError(f"Brain 2 validation failed ({len(problems)}): {problems[:5]}")

    st = b.state
    plan = b.plan
    mb = model.ModelBuilder(b)
    built = mb.build()
    events = b.read_events()
    event_counts = dict(sorted(Counter(ev.get("type", "") for ev in events).items()))

    people = [
        {
            "id": p.id,
            "name": p.name,
            "aliases": sorted(set(p.aliases)),
            "role": p.role,
            "relation": p.relation,
            "email": p.email,
            "added": p.added,
            "demo": bool(p.demo),
        }
        for p in sorted(st.people.values(), key=lambda x: x.id)
    ]

    tasks = []
    for a in sorted(st.actions.values(), key=lambda x: x.id):
        item = mb.action(a)
        tasks.append({
            "id": item["id"],
            "title": item["title"],
            "owner": item["owner"],
            "owner_name": item["owner_name"],
            "list": item["list"],
            "status": item["status"],
            "kanban": item["kanban"],
            "open": bool(item["open"]),
            "mine": bool(item["mine"]),
            "due": item["due"],
            "due_in": item["due_in"],
            "due_suggested": bool(item["due_suggested"]),
            "due_reason": item["due_reason"],
            "overdue_days": item["overdue_days"],
            "late": bool(item["overdue_days"] and item["overdue_days"] > 0),
            "aging_days": item["aging_days"],
            "effort_min": item["effort_min"],
            "priority": item["priority"],
            "parked": bool(item["parked"]),
            "project": item["project"],
            "goal": item["goal"],
            "deliverable": item["deliverable"],
            "blocked": bool(item["blocked_by"]),
            "blocked_by": sorted(item["blocked_by"]),
            "blocked_by_all": sorted(item["blocked_by_all"]),
            "unblocks": sorted(item["unblocks"]),
            "people": sorted(item["people"]),
            "link": item["link"],
            "origin": item["origin"],
            "source": item["source"],
            "prov": item["prov"],
            "opened": item["opened"],
            "closed": item["closed"],
            "how": item["how"],
            "outcome": item["outcome"],
            "duplicate_of": a.duplicate_of,
            "not_dup": sorted(a.not_dup),
        })

    decisions = [
        {
            "id": d.id,
            "title": d.title,
            "date": _iso(d.date),
            "decided_by": list(d.decided_by),
            "project": d.project,
            "goal": plan.goal_of(d.project),
            "context": d.context,
            "rationale": d.rationale,
            "status": d.status,
            "supersedes": d.supersedes,
            "superseded_by": d.superseded_by,
            "source": d.source,
            "prov": d.prov,
        }
        for d in sorted(st.decisions.values(), key=lambda x: x.id)
    ]

    wins = [
        {
            "id": w.id,
            "title": w.title,
            "date": _iso(w.date),
            "ref": w.ref,
            "project": mb.ref_project(w.ref),
            "result": w.result,
            "evidence": w.evidence,
            "impact": w.impact,
            "source": w.source,
            "prov": w.prov,
        }
        for w in sorted(st.deliveries.values(), key=lambda x: x.id)
    ]

    proposals = [
        {
            "id": p.id,
            "kind": p.kind,
            "summary": p.summary,
            "target": p.target,
            "evidence": p.evidence,
            "status": p.status,
            "date": _iso(p.date),
            "quote": p.quote,
            "seq": p.seq,
            "into": p.into,
            "issue_title": p.issue_title,
            "issue_body": p.issue_body,
            "feedback": p.feedback,
        }
        for p in sorted(st.proposals.values(), key=lambda x: x.id)
    ]

    questions = [
        {
            "id": q.id,
            "text": q.text,
            "options": list(q.options),
            "context": sorted(q.context),
            "run": q.run,
            "kind": q.kind,
            "status": q.status,
            "answer": q.answer,
            "free": bool(q.free),
            "how": q.how,
            "reason": q.reason,
            "source": q.source,
            "prov": q.prov,
            "asked": _iso(q.asked),
            "answered": _iso(q.answered),
        }
        for q in sorted(st.questions.values(), key=lambda x: x.id)
    ]

    planning_goals = [
        {
            "id": g["id"],
            "title": g["title"],
            "status": g["status"],
            "horizon": g["horizon"],
            "why": g["why"],
            "progress": g["progress"],
            "declared": g["declared"],
            "health": g["health"],
            "health_label": g["health_label"],
            "health_from": g["health_from"],
            "health_reason": g["health_reason"],
            "projects": sorted(g["projects"]),
        }
        for g in sorted(built["goals"], key=lambda x: x["id"])
    ]

    planning_projects = [
        {
            "id": p["id"],
            "title": p["title"],
            "goal": p["goal"],
            "status": p["status"],
            "owner": p["owner"],
            "progress": p["progress"],
            "declared": p["declared"],
            "health": p["health"],
            "deliverables": sorted(p["deliverables"], key=lambda d: d["id"]),
        }
        for p in sorted(built["projects"], key=lambda x: x["id"])
    ]

    pf = built["portfolio"]
    portfolio_out = {
        "areas": sorted(pf["areas"], key=lambda a: a["id"]),
        "processes": sorted(pf["processes"], key=lambda p: p["id"]),
        "opportunities": sorted(pf["opportunities"], key=lambda o: o["id"]),
        "funnel": pf["funnel"],
        "matrix": pf["matrix"],
        "ranking": pf["ranking"],
        "counts": pf["counts"],
    }

    doc_links = [
        {
            "target": oid,
            "ref": d.ref,
            "kind": d.kind,
            "title": d.title,
            "date": _iso(d.date),
            "watch": bool(d.watch),
            "read": _iso(d.read),
            "suggestions": [{"date": _iso(s.get("date")), "what": s.get("what")} for s in d.suggestions],
            "synced": d.synced,
            "synced_on": _iso(d.synced_on),
            "close_approved": getattr(d, "close_approved", ""),
            "closed": getattr(d, "closed", ""),
        }
        for oid, o in sorted({**st.opportunities, **st.processes}.items())
        for d in getattr(o, "docs", [])
    ]

    artifacts = [
        {
            "id": a.id,
            "kind": a.kind,
            "title": a.title,
            "date": _iso(a.date),
            "raw": a.raw,
            "raw_exists": bool(a.raw and (inst.vault / a.raw).is_file()),
            "people": sorted(a.people),
            "projects": sorted(a.projects),
            "deliverable": a.deliverable,
            "link": a.link,
            "summary": a.summary,
            "prov": a.prov,
        }
        for a in sorted(st.artifacts.values(), key=lambda x: x.id)
    ]

    # The view model the screens read (P1-18's queries; model.ModelBuilder.build), without the vault's file lists,
    # which name paths of the instance. Brain 3 answers with the same keys; P1-20 compares the values.
    def no_files(row: dict) -> dict:
        return {k: v for k, v in row.items() if k != "files"}

    view_model = {
        "counts": {k: built["counts"][k] for k in ("mine_open", "mine_overdue", "waiting_open")},
        "agenda": built["agenda"],
        "wins": built["wins"],
        "timeline": built["timeline"],
        "decisions": [no_files(d) for d in built["decisions"]],
        "deliverables_done": built["deliverables_done"],
        "people": [no_files(p) for p in built["people"]],
        "goals": [no_files(g) for g in built["goals"]],
        "projects": [
            {**no_files(p), "deliverables": [no_files(d) for d in p["deliverables"]]} for p in built["projects"]
        ],
        "portfolio": {k: pf[k] for k in ("funnel", "matrix", "by_area", "by_goal", "ranking", "counts")},
    }

    return {
        "view_model": view_model,
        "meta": {
            "today": mb.today.isoformat(),
            "owner": b.owner,
            "total_events": len(events),
            "distinct_event_types": len(event_counts),
        },
        "people": people,
        "tasks": tasks,
        "decisions": decisions,
        "wins": wins,
        "proposals": proposals,
        "questions": questions,
        "planning": {
            "goals": planning_goals,
            "projects": planning_projects,
            "retired": sorted(plan.retired),
        },
        "portfolio": portfolio_out,
        "artifacts": artifacts,
        "doc_links": doc_links,
        "event_counts": event_counts,
    }


def canonical_json(data: dict) -> str:
    return json.dumps(data, sort_keys=True, ensure_ascii=False, indent=2) + "\n"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Dump canonical Brain 2 state JSON.")
    parser.add_argument("instance_dir", type=Path)
    parser.add_argument("--brain2", type=str, default=None)
    parser.add_argument("--now", type=str, default=DEFAULT_NOW)
    parser.add_argument("--no-validate", action="store_true")
    args = parser.parse_args(argv)

    brain2_dir = _resolve_brain2(args.brain2)
    payload = dump_instance(args.instance_dir, brain2_dir, now_iso=args.now, validate=not args.no_validate)
    sys.stdout.write(canonical_json(payload))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
