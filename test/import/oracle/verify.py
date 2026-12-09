#!/usr/bin/env python3
"""Verify the Brain 2 oracle: all 67 event types, determinism, and demo + seeds 1..N dumps.

Usage:
    python3 -I test/import/oracle/verify.py [--brain2 PATH] [--out DIR] [--seeds 10] [--events 110]
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys
import tempfile
from pathlib import Path

ORACLE_DIR = Path(__file__).resolve().parent
if str(ORACLE_DIR) not in sys.path:
    sys.path.insert(0, str(ORACLE_DIR))

import dump_state
import generate

DEFAULT_NOW = "2026-12-01T12:00:00-03:00"


def _sha256(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Run Brain 2 oracle generation, coverage, and determinism checks.")
    parser.add_argument("--brain2", type=str, default=None)
    parser.add_argument("--out", type=Path, default=None)
    parser.add_argument("--seeds", type=int, default=10)
    parser.add_argument("--events", type=int, default=110)
    parser.add_argument("--now", type=str, default=DEFAULT_NOW)
    args = parser.parse_args(argv)

    brain2_dir = dump_state._resolve_brain2(args.brain2)
    os.environ["BRAIN_NOW"] = args.now
    if str(brain2_dir) not in sys.path:
        sys.path.insert(0, str(brain2_dir))

    from brainlib import demo, schema

    expected_types = set(schema.TYPES.keys())
    assert len(expected_types) == 67, f"Expected 67 Brain 2 event types, got {len(expected_types)}"

    out_dir = args.out.resolve() if args.out else None
    if out_dir:
        out_dir.mkdir(parents=True, exist_ok=True)

    manifest = {
        "brain2_commit": (ORACLE_DIR / "BRAIN2_COMMIT").read_text(encoding="utf-8").strip(),
        "now": args.now,
        "expected_event_types": len(expected_types),
        "demo": None,
        "seeds": [],
    }

    with tempfile.TemporaryDirectory(prefix="brain2-oracle-") as tmp:
        tmp_path = Path(tmp)

        # 1. Brain 2 canonical demo
        demo_dir_a = tmp_path / "demo-a"
        demo_dir_b = tmp_path / "demo-b"
        demo.build(demo_dir_a)
        demo.build(demo_dir_b)
        demo_json_a = dump_state.canonical_json(dump_state.dump_instance(demo_dir_a, brain2_dir, now_iso=args.now))
        demo_json_b = dump_state.canonical_json(dump_state.dump_instance(demo_dir_b, brain2_dir, now_iso=args.now))
        assert _sha256(demo_json_a) == _sha256(demo_json_b), "Demo dump is not deterministic"
        demo_data = json.loads(demo_json_a)
        manifest["demo"] = {
            "sha256": _sha256(demo_json_a),
            "total_events": demo_data["meta"]["total_events"],
            "distinct_event_types": demo_data["meta"]["distinct_event_types"],
        }
        if out_dir:
            (out_dir / "demo.json").write_text(demo_json_a, encoding="utf-8")

        # 2. Seeds 1..N: all 67 types + edge cases + determinism check
        for seed in range(1, args.seeds + 1):
            dir_a = tmp_path / f"seed-{seed:02d}-a"
            generate.generate_instance(seed, args.events, dir_a, brain2_dir, now_iso=args.now)
            payload_a = dump_state.dump_instance(dir_a, brain2_dir, now_iso=args.now)
            json_a = dump_state.canonical_json(payload_a)
            hash_a = _sha256(json_a)

            # Coverage assertions: all 67 event types present
            got_types = set(payload_a["event_counts"].keys())
            missing = sorted(expected_types - got_types)
            assert not missing, f"Seed {seed} missing event types: {missing}"
            assert all(v >= 1 for v in payload_a["event_counts"].values())

            # Edge-case assertions
            titles = [t["title"] for t in payload_a["tasks"]]
            assert any("\u2028" in t and "\u2029" in t and "\u0085" in t for t in titles), "Unicode separators missing"
            assert any(len(t) >= 250 for t in titles), "Very long title missing"
            assert any(t["due_suggested"] for t in payload_a["tasks"]), "Suggested due missing"
            assert any(t["duplicate_of"] for t in payload_a["tasks"]), "Merged/duplicate task missing"
            assert any(d["superseded_by"] for d in payload_a["decisions"]), "Superseded decision missing"
            opp_statuses = {o["status"] for o in payload_a["portfolio"]["opportunities"]}
            assert {"em-espera", "descartada"}.issubset(opp_statuses), "Lateral opportunity stages missing"
            assert "GOAL-9" in payload_a["planning"]["retired"], "Retired planning IDs missing"

            # Determinism: second independent generation must match byte-for-byte
            if seed <= 2 or seed == args.seeds:
                dir_b = tmp_path / f"seed-{seed:02d}-b"
                generate.generate_instance(seed, args.events, dir_b, brain2_dir, now_iso=args.now)
                json_b = dump_state.canonical_json(dump_state.dump_instance(dir_b, brain2_dir, now_iso=args.now))
                hash_b = _sha256(json_b)
                assert hash_a == hash_b, f"Seed {seed} is non-deterministic: {hash_a} != {hash_b}"

            manifest["seeds"].append({
                "seed": seed,
                "sha256": hash_a,
                "total_events": payload_a["meta"]["total_events"],
                "distinct_event_types": payload_a["meta"]["distinct_event_types"],
            })
            if out_dir:
                (out_dir / f"seed-{seed:02d}.json").write_text(json_a, encoding="utf-8")

    # Distinct seeds must produce distinct state hashes
    seed_hashes = {entry["sha256"] for entry in manifest["seeds"]}
    assert len(seed_hashes) == args.seeds, "Seeds produced duplicate hashes"

    if out_dir:
        (out_dir / "manifest.json").write_text(dump_state.canonical_json(manifest), encoding="utf-8")

    print(dump_state.canonical_json(manifest))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
