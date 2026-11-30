# Brain v3 — Stage 1 verification report

Verified on 2026-11-28 against a full (non-shallow) clone of `BVLCQ/second-brain-framework` at commit `0399292` (Brain 2.63.4),
plus rubygems, ruby-lang.org, the MCP Ruby SDK docs, the Hindsight docs and the GitHub API. `vault/` and `config/.env` were never read.
Labels: **measured** (I ran the command), **read** (taken from a document or upstream page), **unverified**.

## 1. Verdict

The brief is sound enough to build on. Of 38 claims, 31 hold as written (C27 and C29 checked by reading only), 6 needed a correction (C8, C10, C31 and C34 outright; C14 and C32 in detail) and 1 is only partly verified (C37).
None of the corrections changes the direction of the remake. Three change details of the plan: the test count is 1,767 methods
(the `grep` in the brief misses 126 `async def` tests), the CI suite takes about 3 minutes of wall-clock (not 12 to 15), and two
upstream versions moved in the last week (the `mcp` gem is 1.12.0, Hindsight is 1.3.0). The largest change does not come from the
verification at all: it comes from your message of 2026-11-28 ("every feature must be intact", "only Render, Harness and MCP", "every
user must be able to use their own memory banks and file structure"). That message settles contradiction 1 (two-way Markdown stays)
and makes "the v2 vault is adopted in place" a requirement. Both are designed for in `spec/`.

## 2. Claims table

| # | Claim | Status | Measured value | Command or source |
|---|---|---|---|---|
| C1 | Head `0399292`, version 2.63.4 | verified | `0399292` (2026-11-27 22:38 -03), `__version__ = "2.63.4"`; `main` on GitHub still at this sha | `git log -1`, `brainlib/__init__.py:16`, GitHub API `/commits/main` |
| C2 | Domain and CLI: 33,405 lines, 70 files | verified | 33,405 / 70 | `git ls-files 'brainlib/*.py' \| grep -v tui/ \| xargs wc -l` |
| C3 | TUI: 5,771 lines, 11 files | verified | 5,771 / 11 | same, `brainlib/tui/*.py` |
| C4 | Panel JS 7,304 (extra 4,768 · core 2,103 · forms 433) | verified | identical | `wc -l brainlib/assets/src/*.js` |
| C5 | Panel CSS 1,093 lines, 2 files | verified | dashboard.css 852 + onboard.css 241 | `wc -l` |
| C6 | Built HTML 18,531 lines in 3 files + 82-line `shell.html` | verified | 8,483 + 8,483 + 1,565 = 18,531; shell 82 | `wc -l` |
| C7 | Tests: 43,076 lines, 134 files | verified | identical | `git ls-files 'tests/*.py'` |
| C8 | 1,646 test methods | **corrected** | the brief's grep gives **1,645** at this commit; the real count is **1,767** test methods in 411 classes (1,641 `def` + 126 `async def`, which the grep cannot see). 4 method names repeat across files | Python `ast` walk over `tests/*.py` (`_work` tool `count_tests.py`) |
| C9 | 23 files run panel JS through node | verified | 23 files name `node` as an executable | grep + AST check |
| C10 | Full suite takes 12–15 minutes | **corrected** | CI wall-clock for the whole run on `0399292`: **2 min 54 s** (4 Python versions in parallel, each using the per-class parallel runner `scripts/dev/run_tests.py`). A serial local run was not timed (`platform-support.md` says "~7–8 min") | GitHub API `/actions/runs` timestamps |
| C11 | 29 skills (1,004 lines); 25 `.claude/commands/*.md` | verified | identical | `git ls-files` |
| C12 | Guides: 16 files, 6,764 lines | verified | identical (user-guide 1,081 · commands 1,385 · memory 563) | `wc -l` |
| C13 | Services 12 files / 831 lines; scripts 7 / 812 | verified | identical | `git ls-files services scripts` |
| C14 | 137 unique command names | verified, with a second measure | 137 distinct `add_parser` names; the argparse tree has **57 top-level commands and 213 command paths** (a name like `add` or `list` repeats under many parents). v3 must give a destination to all 213 | grep; argparse walk (`appendix/v2-dumps/cli-tree.md`) |
| C15 | 65 forms | verified | 65 | `grep -cE '^\s+Form\(' brainlib/forms.py`; dump in `appendix/v2-dumps/forms.md` |
| C16 | 16 `/api/…` routes | verified | 16 | grep; `appendix/v2-dumps/bridge.md` |
| C17 | Allowlist: 23 top-level commands, 55 subcommand entries | verified | 23 / 55; 6 of the 23 are whole-command entries guarded by a rule function (`delivery`, `progress`, `share`, `render`, `search`, `doctor`) | `serve.ALLOWED`, `serve.ALLOWED_RULES` |
| C18 | Wizard: 11 steps | verified | `inicio, voce, sobre, agente, conectores, memoria, chaves, maquina, planejamento, conversa, pronto` | `setup.WEB_STEPS` |
| C19 | 65 event types, 22 namespaces, 14 ID-bearing kinds | verified | identical | `schema.TYPES`, `schema.ID_ENTITIES` |
| C20 | 12 source-required fact types, 14 nightly-forbidden | verified | identical; nightly also refuses **any** `by: owner` event and `focus.applied` with `mode: google` | `core.FACT_TYPES`, `core.NIGHT_FORBIDDEN`, `core.py:104-107` |
| C21 | 5 provenance values; `[equipe]` would be the 6th | verified | `doc, observado, declarado, sem-fonte, sistema`. `sistema` is set by `Brain._normalize` as the default for `by: system` events (`core.py:112`) and is not offered by the CLI | `schema.PROV` |
| C22 | 533 commits since 2026-09-15; 342 in the last 14 days | verified | 533 (clone and API agree); first commit 2026-09-15; 342 between 2026-11-13 and 2026-11-27 | `git rev-list --count HEAD`, API `Link` header |
| C23 | 1 open issue, 1 open PR | verified | 1 issue (memory screen, three loose ends), 1 PR (local decider under launchd) | GitHub API |
| C24 | `team-memory.md` is an active proposal, not implemented | verified | header says "PROPOSTA ATIVA (não implementada)"; no `team.` event, command or gateway in `brainlib/` | header; `grep -rnE '"team\.' brainlib` → nothing |
| C25 | Team events list | verified and classified | **events** (§8): `team.enabled`, `team.linked`, `team.unlinked`, `team.queued`, `team.shared`, `team.held`, `team.retracted`, `team.disabled`. **Server MCP tools** (§5.1): `team.recall`, `team.state`, `team.decisions`, `team.model`. **Config**: `[team] enabled`, `[team] llm_provider`; watch source `kind = "team"`; RAW type `team/` | `guides/plans/team-memory.md` |
| C26 | D1–D8 as summarized | verified | table at lines 388–395 matches the brief word for word in meaning | same file |
| C27 | `memory-setups.md` partially delivered; 11 decisions, the 11th revoked | read | header confirms "PARCIALMENTE ENTREGUE (v2.4.0–v2.7.0)"; the revocation is restated in the team plan header and in `AGENTS.md` | headers |
| C28 | Status of the other plans | verified | platform-support **partially delivered** · install-bootstrap **active, no status line, decisions recorded 2026-11-20** · onboarding-unification **delivered (2.23.0 + 2.30.0)** · onboarding-in-settings **superseded** · state-of-memory **superseded (2026-11-07)** | plan headers |
| C29 | Since v2.24.0 confirming a form is the approval | read | stated in `AGENTS.md` (Superfícies › Formulários) and in the team plan header | documents |
| C30 | CI: ubuntu-24.04, data gate on PRs, Python 3.11–3.14 | verified | `ci.yml`: `ubuntu-24.04`, matrix 3.11–3.14, node v22.23.1 pinned by checksum. `data-gate.yml`: `pull_request_target`, image pinned by digest, publishes the commit status `data-gate (status)` | `.github/workflows/` |
| C31 | Config sections | **corrected** | the list omits **`[views]`** (5 keys) and the nested table `[memory.entity_types]`; `timezone` and `vacations` are top-level keys | `config.DEFAULTS` |
| C32 | Module line counts | verified, two slips | every count matches except `seed.py` (206, not 207). The TUI has **four** key-map modules (`ask_keys` 243, `config_keys` 71, `feedback_keys` 39, `portfolio_keys` 264), not three | `wc -l brainlib/*.py` |
| C33 | Rails 8.1.4.1 is the latest stable | verified | 8.1.4.1 | rubygems API |
| C34 | `mcp` gem v1.11.0 (2026-11-19) | **corrected** | latest is **1.12.0**, published 2026-11-28 | rubygems API |
| C35 | Ruby MCP SDK transport facts | verified (read) | Rack app mountable at `/mcp`; validates `Host` and `Origin` by default (loopback only, widen with `allowed_hosts` / `allowed_origins`); in-memory sessions on the legacy lifecycle (single process) or `stateless: true`; the controller form builds a server per request with `server_context`. **New and useful:** bearer auth as an OAuth 2.1 resource server (`token_verifier:`, JWT or introspection), and a sessionless "modern lifecycle" (MCP 2026-07-28) | ruby.sdk.modelcontextprotocol.io › Transports, Authorization |
| C36 | Hindsight recall takes one `bank_id`; multi-bank cookbook exists | verified (read) | `recall(bank_id=…, query=…)`; the cookbook does one recall per bank and merges in the application. Results carry `document_id`, `tags`, `metadata` | hindsight.vectorize.io › API › Recall; cookbook recipe |
| C37 | Hindsight pinned by digest; local server reports v1.2.0 | partly verified | `services/compose.yaml` pins `ghcr.io/vectorize-io/hindsight@sha256:d311bdee…` (which version that digest is: unverified). Latest upstream release is **v1.3.0** (2026-11-24) | compose file; GitHub releases API |
| C38 | Current stable Ruby | verified | **4.0.10**; 3.4.13 is also maintained. Rails 8.1 needs Ruby ≥ 3.2 | ruby-lang.org/en/downloads |

Machine context (section 1.4 of the brief): the company machine has only the system Ruby 2.6.10 (**measured** again today); `node` v26 and Python 3.12
(mise) are present. The personal machine was not checked (**unverified**).

## 3. Corrections that change the plan

1. **Test inventory is 1,767 methods, and 126 of them are async.** Appendix B sizes the port from the AST count, and the v3 test
   regime needs an answer for the async TUI tests (they go away with the TUI).
2. **The suite is fast when run in parallel (about 3 minutes in CI).** The v3 target is the same order: a domain suite under 60 s and a
   full run under 5 minutes, so the "run the suite after every task" rule stays affordable.
3. **Upstream moved under the brief.** `mcp` 1.12.0 and Hindsight 1.3.0 landed within four days. The plan pins both, and Phase 0
   re-checks them. Two upstream features change the design for the better:
   - the MCP SDK's **bearer-token verifier** gives the team server a standard login (OIDC) with no home-made token scheme;
   - Hindsight's **"import facts extracted outside Hindsight"** (archive import, no LLM call on the server) is exactly what the team
     bank needs: members extract locally, the server only stores, embeds and consolidates. Its **bank export/import** gives the
     migration a no-LLM way to move or back up a personal bank.
4. **mise installs precompiled Ruby by default** (macOS arm64, Linux glibc x86_64/arm64) and `rv` does the same for macOS 14+ on both
   architectures, Linux and Windows 10+ (**read**, not yet tried). A target machine with only Ruby 2.6 therefore does not need a
   compiler to get Ruby. Gems with C extensions still do, unless the release ships them prebuilt. That is the install spike in Phase 0.
5. **213 command paths, not 137, need a destination.** `appendix/C-cli-to-v3-map.md` maps each one.

## 4. Contradictions

| # | Tension | Reading A | Reading B | Designed for |
|---|---|---|---|---|
| 1 | Invariant 13 (two-way Markdown) against working default 1 (export-only) | keep the harvest of owner edits | Markdown becomes export-only | **A.** Your 2026-11-28 message says every feature stays and every user keeps their file structure. The harvest is kept as a v3 job. Confirm in `QUESTIONS.md` Q3 |
| 2 | "Goals and projects in team memory" against link-based goals | the team tree owns shared goals and projects | goals stay local and link to a team tree | **Both, layered:** the server owns the team tree (TGOAL/TPROJ); a member either links an existing local project or adopts a team project. Local trees stay the member's. Q9 |
| 3 | "Stakeholders in team memory" against band X for person records | share people | never share people | A team stakeholder is a **role card about the work** (name, organisation, role in a project), created by hand on the team side. Local person records never go up. Q10 |
| 4 | Hindsight on both sides against install weight | — | — | Hindsight stays. The app starts and is useful before the memory server is up; the wizard installs the container runtime as its own visible step; an existing server is adopted |
| 5 | "The UI calls the domain directly" against the `/api/cmd` contract | — | — | The allowlist is replaced by a **command registry** (each command declares who may call it); the visible command log becomes an **activity log** in plain language, fed by the ledger |
| 6 | (new) "No CLI" against v2's rule that agents write only through `./brain` | — | — | Agents write only through typed MCP tools generated from the same command registry. `./brain` is not shipped |
| 7 | (new) "Only MCP for agents" against door 2, where the agent itself sends the Slack message with its own connector | the app sends | the agent sends | The agent keeps sending (connections stay in the harness). The app records the approval and hands the agent an approved, hash-bound text; the agent reports the permalink back. An agent can never approve |
| 8 | (new) Chat approvals ("ok" typed to the agent) against "an agent can never approve" | approvals only in the web UI | the agent may relay the owner's words | UI approval is the default; relayed approval is an explicit setting, marked in the ledger as relayed and refused at night. Q5 |
| 9 | (new) v2 ruling "Windows = WSL2" (2026-11-18) against "OS compatibility" as the first reason for the remake | WSL2 remains the Windows answer | native Windows | macOS and Linux native first; Windows through WSL2 or the container image; native Windows later if you ask. Q7 |
| 10 | (new) The nightly routine needs a coding agent on the host, against "a user who installs and uses it unaided" | — | — | The app works without any agent (capture, plan, review, memory in `embed` mode). The agent is a wizard step with a live test. Without one, the daily routine says so plainly instead of failing silently |

## 5. Owner must rule

None of these blocks the start: each has a default the implementer follows until you rule. Full options, cost and reversibility are in
`QUESTIONS.md`.

1. Packaging for the local app: native self-contained release, or everything in containers? Recommended: native on macOS/Linux, image for the team server (Q1).
2. Ledger home: does the JSONL file stay the truth locally? Recommended: yes (Q2).
3. Two-way Markdown stays? Recommended: yes, as your message implies (Q3).
4. Where does v3 live: a new repository or a `v3/` tree in the current one? Recommended: new public repository with the data gate ported (Q4).
5. May an agent relay a chat approval? Recommended: off by default, opt-in (Q5).
6. Team server: hosting, domain and login? Recommended: one small server deployed with Kamal, company SSO (OIDC) (Q8).
7. Shared goals and projects: team-owned tree with local links? Recommended: yes (Q9).
8. What may a team stakeholder card contain? Recommended: role card only (Q10).
9. Can a browser-only user keep a personal memory on the server? Recommended: no in v3.0 (Q11).
10. D2–D8 of the team plan: accept the recommendations as written? Recommended: yes (Q12–Q18).
11. v2 freeze policy and product languages? Recommended: fixes only from the day Phase 1 starts; PT-BR first with i18n from day one (Q19, Q20).
