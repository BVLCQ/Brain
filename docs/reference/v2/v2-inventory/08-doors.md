> **Status: stub — scope only; `spec/06-doors.md` carries what was verified.** This file was written by an inventory agent whose run was cut by the provider's usage limit (2026-11-28). What is here was read from the v2 source at `0399292`; for anything missing, the v2 source is the reference.

# Brain v2 inventory — slice 08: the doors (writes to the outside world)

Source: clean clone `sbf` at commit `0399292` (v2.63.4). All `file:line` references are relative to the clone root.
Product strings are quoted verbatim in Portuguese. Fictional cast only (voce, marina-demo, heitor-demo, …).

Door numbering follows `AGENTS.md` "Portas estreitas": 1 Foco (Google Calendar) · 2 Mensagens (Slack) · 3 Publicação ·
4 Backup (slice 06 — cross-reference only) · 5 Framework upstream (slice 06 — cross-reference only) ·
6 Pastas de oportunidade (Google Drive) · 7 Sugestões e bugs (GitHub issues).

## 1. Scope read

| File | Lines | Bytes | Read in full? |
|---|---:|---:|---|
| `brainlib/focus.py` | 472 | 22 406 | yes |
| `brainlib/gcal.py` | 133 | 6 549 | yes |
| `brainlib/outbox.py` | 121 | 6 554 | yes |
| `brainlib/share.py` | 346 | 20 093 | yes |
| `brainlib/onepager.py` | 502 | 27 341 | yes |
| `brainlib/oppdrive.py` | 423 | 25 021 | yes |
| `brainlib/feedback.py` | 762 | 41 026 | yes |
| `brainlib/issues.py` | 139 | 6 341 | yes |
| `brainlib/publicguard.py` | 192 | 10 629 | yes |
| `scripts/google_auth.py` | 64 | 3 160 | yes |
| `guides/google-oauth.md` | 57 | 2 370 | yes |
| `guides/feedback-issues.md` | 116 | 7 123 | yes |
| `.github/ISSUE_TEMPLATE/bug.yml` | 60 | 1 916 | yes |
| `.github/ISSUE_TEMPLATE/sugestao.yml` | 50 | 1 716 | yes |
| `.github/ISSUE_TEMPLATE/proposta-codigo.yml` | 50 | 1 638 | yes |
| `.github/ISSUE_TEMPLATE/ui.yml` | 34 | 1 099 | yes |
| `.github/ISSUE_TEMPLATE/config.yml` | 5 | 270 | yes |
| `brainlib/backup.py` | 163 | 7 801 | **no** — owned by slice 06; cross-referenced only |

Supporting files read **in part** (only the pieces the doors depend on; they belong to other slices): `brainlib/gates.py`
(approval verification), `brainlib/schema.py` (event schemas for `focus.*`, `message.*`, `share.*`, `doc.*`, `feedback.*`),
`brainlib/state.py` (the reducers that derive each door's status), `brainlib/config.py` (defaults of `[focus]`, `[work]`,
`[outbound]`, `[publish]`, `[oppdrive]`, `[feedback]`), `brainlib/cli.py` (argparse wiring for `focus`, `outbox`, `share`,
`publish`, `proposal accept`), `brainlib/upstream.py` (`_leak_terms`, `_scan_line` — used by `publicguard.scan`),
`brainlib/util.py` (`sha`, `is_nightly`, `require_http_url`), `commands/{focus,outbox,publish,share,opportunity,feedback}/SKILL.md`
and the tests named in section 3. Where a statement rests on one of those partial reads it carries its own `file:line`.

<!-- CONTINUE -->
