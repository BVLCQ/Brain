> **Status: stub — scope only; `spec/09-install-distribution-ops.md` carries what was verified.** This file was written by an inventory agent whose run was cut by the provider's usage limit (2026-11-28). What is here was read from the v2 source at `0399292`; for anything missing, the v2 source is the reference.

# Brain v2 inventory — slice 06: setup, install, config, doctor, services, update, upstream, demo, backup, CI

Source: clean clone `sbf` at commit `0399292` (Brain 2.63.4). All `file:line` references are relative to that clone root.
Prose is English; product strings are quoted verbatim in Portuguese. Nothing here comes from a live instance: behaviour
was observed from source and from a fictional demo built in a scratch directory.

## 1. Scope read

Every assigned file was read end to end (line counts from `wc -l` at commit `0399292`).

| File | Lines | Read in full? |
|---|---:|---|
| `brainlib/setup.py` | 1906 | yes |
| `brainlib/doctor.py` | 1219 | yes |
| `brainlib/upstream.py` | 1484 | yes |
| `brainlib/services.py` | 642 | yes |
| `brainlib/config.py` | 408 | yes |
| `brainlib/demo.py` | 399 | yes |
| `brainlib/backup.py` | 163 | yes |
| `brainlib/seed.py` | 206 | yes |
| `install.sh` | 309 | yes |
| `setup.md` (root) | 283 | yes |
| `README.md` | 156 | yes |
| `Abrir o Brain.command` | 36 | yes |
| `mise.toml` | 4 | yes |
| `requirements-tui.txt` | 30 | yes |
| `.gitignore` | 38 | yes |
| `scripts/installer-pins.json` | 21 | yes |
| `scripts/google_auth.py` | 64 | yes |
| `scripts/build_assets.py` | 65 | yes |
| `scripts/dev/run_tests.py` | 156 | yes |
| `scripts/dev/public_gate.py` | 422 | yes |
| `scripts/dev/pr_evidence.sh` | 61 | yes |
| `scripts/zsh/_brain` | 23 | yes |
| `.github/workflows/ci.yml` | 95 | yes |
| `.github/workflows/data-gate.yml` | 139 | yes |
| `.github/pull_request_template.md` | 20 | yes |
| `.github/ISSUE_TEMPLATE/{bug,sugestao,proposta-codigo,ui,config}.yml` | 60+50+50+34+5 | yes |
| `guides/setup.md` | 74 | yes |
| `guides/development.md` | 150 | yes |
| `guides/backup.md` | 30 | yes |
| `guides/plans/platform-support.md` | 227 | yes |
| `guides/plans/install-bootstrap.md` | 133 | yes |
| `guides/plans/onboarding-unification.md` | 361 | yes |
| `guides/plans/onboarding-in-settings.md` | 126 | yes |
| `AGENTS.md` (constitution) | 487 | yes |

Collateral read because the slice's behaviour lives there (owned by other slices; cited where used, not inventoried exhaustively):
`brain` (entry script, 22 lines, full), `services/*` (4 plists, 2 compose files, `watchdog.sh`, `decider-serve.sh`, `decider.service`,
`decider_serve.py` — full; `idle_unload.py` — partial), `brainlib/onboard.py` (web wizard back end — the parts each `WEB_STEPS`
screen calls), `brainlib/launcher.py` (app icon), `brainlib/runner.py` (schedule/nightly), `brainlib/decider.py`, `brainlib/cli.py`
(`cmd_init`, `open`, `app`, `schedule`, parser wiring), `brainlib/util.py` (platform/nightly helpers), `brainlib/perms.py`,
`brainlib/gcal.py::access_token`, `config/*.example`, `template/`, and the dumps `setup-config.md`, `cli-tree.md`, `bridge.md`, `events.md`.

Note on two masked lines: `ci.yml:61` and `data-gate.yml:81,89,136` contain the job token interpolation; my reading tool masks
them as `***`. They build an HTTP basic `AUTHORIZATION` header from `x-access-token:<job token>` (checkout) and a `Bearer` header
(status POST). The surrounding logic is quoted from the file as read.

<!-- CONTINUE -->
