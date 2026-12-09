# Phase 0 — Foundations and proofs

**Goal:** put the guardrails in place on day one, and remove the risks that would make the build fail late:

- an install a non-developer can finish;
- memory that installs and repairs itself;
- agents that can be restricted;
- Google through the agent's connector;
- a Brain 2 oracle to compare against.

Nothing here is product code that must survive, except the repository skeleton, CI, the gates, the evidence
toolchain and the oracle harness.

**Exit criteria.** All of these, with evidence in `docs/reports/phase-0.md`:

1. `bin/ci` is green locally and in GitHub Actions. The data gate refuses a planted term. Locally it names the rule,
   file and line; in CI it names the rule only; it never prints the term. `main` requires `data-gate (status)` and
   `ci`. Bugbot reviews PRs.
2. The evidence runner captures and uploads screenshots and a video for a PR.
3. The Brain 2 oracle dumps canonical JSON for the demo and for generated instances covering all 67 event types (65 at the first pin).
4. The install spike has measured numbers per platform, and its packaging ADR is written.
5. Hindsight 1.3's endpoints are verified at a pinned digest. LM Studio installs and serves `bge-m3` with no window,
   and the keyword-search language is chosen.
6. At least two agents call a Brain MCP tool. Each agent's unattended restriction is known.
7. Each agent's Google connector is mapped: what it can read and write, interactively and unattended.

**Task format:** Goal · Port from · Do · Tests · Done when · Rulings · Depends on.

---

### P0-01 Repository, Rails skeleton, CI and the gates *(done — PR #1)*

- **Goal:** the repository exists with every guardrail from the first code commit (M-03).
- **Port from (Brain 2):**
  - `.github/workflows/ci.yml` and `data-gate.yml`;
  - `scripts/dev/public_gate.py`;
  - `brainlib/upstream.py` (scan rules: home paths, secrets, Slack workspaces, instance terms);
  - `brainlib/publicguard.py`;
  - `tests/test_ci_hardening.py`;
  - `.github/ISSUE_TEMPLATE/*`.
- **Do:**
  1. `rails new . --skip --database=sqlite3 --css=tailwind --javascript=importmap --skip-kamal --skip-thruster --skip-docker --skip-action-mailer --skip-action-mailbox --skip-action-text`.
     - Use the latest stable Ruby and Rails (A-10). [`stack.md`](../../engineering/stack.md) names them and its
       "Version policy" says how to confirm that nothing newer is stable.
     - `--skip` keeps the files already here (`docs/`, `README.md`, `STYLE.md`, `AGENTS.md`, `CLAUDE.md`,
       `LICENSE`) instead of stopping at an overwrite prompt. Delete the placeholder `.gitignore` before you run
       it, so that Rails writes its own, then add back `.worktrees/` and `*.local.md`.
  2. Vendor daisyUI 5 (`vendor/daisyui/daisyui.mjs`, `daisyui-theme.mjs`) and record the version in
     [`../../engineering/stack.md`](../../engineering/stack.md).
  3. Add `config/ci.rb` and `bin/ci` with the steps in [`../../engineering/workflow.md`](../../engineering/workflow.md)
     §5, plus `.github/workflows/ci.yml` (jobs in [`../../engineering/testing.md`](../../engineering/testing.md) §8,
     ending with the aggregate `ci` job).
     Set the minimal `permissions:` and pin every action to a commit SHA.
  4. Write `script/data-gate` and `.github/workflows/data-gate.yml`, ported from Brain 2's gate, exactly as
     [`../../engineering/workflow.md`](../../engineering/workflow.md) §4 specifies:
     - the rules, including opaque attachments and the commit identities;
     - the private term list: plain, `person:` and `regex:` lines, the canary, the local file, the base64 secret;
     - it **fails closed**;
     - what each run prints: never a value, and in CI no path for the private list;
     - `pull_request_target`, `main`'s copy, no `if:`, and the commit status `data-gate (status)`.
  5. Write `script/check_agents_docs` (Fizzy's idea). It pins the Ruby version, port 8790, the MCP server names
     (`brain3`/`brain`) and the daisyUI version, checks that `mise.toml` and `.ruby-version` name the same Ruby,
     and checks that the `CLAUDE.md` imports resolve. Wrap it in `test/static/docs_pins_test.rb`.
  6. Write `script/hooks/{pre-commit,commit-msg,pre-push}` (fail closed on missing binary or exit 126/127), and have `bin/setup` set `core.hooksPath`.
  7. Add `bin/gitleaks-audit` (from Fizzy), actionlint and zizmor.
  8. Add `.github/ISSUE_TEMPLATE/sugestao.yml` and `bug.yml`, ported from Brain 2 in PT-BR, with bakery examples.
  9. Keep `LICENSE` (MIT, Q-04), added with the plan. The data gate allows the owner's name in `LICENSE`'s copyright
     line and nowhere else.
  10. **Repository settings.** On 2026-11-30 the owner did the first two and approved the third:
      - Cursor Bugbot is on.
      - The private term file, with its canary, is on the build machine at `~/.config/brain/private-terms`, and the
        `BRAIN_PRIVATE_TERMS` secret holds it.
      - **You** turn on protection, **after the skeleton PR merges**: the status `data-gate (status)` does not exist
        before `main` carries `data-gate.yml`. Create a ruleset on the default branch, with no bypass, that mirrors
        Brain 2's:
        - changes reach `main` only through a pull request, with no approval required and squash merge only;
        - the commit status `data-gate (status)` and the check `ci` are required;
        - force pushes and deletion are blocked.

        Read the ruleset back with `gh api` and put it in the phase report.
- **Tests:**
  - data-gate tests, one per rule, with synthetic terms (including NFKC/`Cf` invisible-char normalization, real names suffixed with `-demo` refused while only the declared cast is exempt, and 3+ char ledger name parts). A planted term fails with the rule and line locally, and with the rule only in CI mode. **The output never contains the term.**
  - the list's failures: missing, empty, comment-only, a term under four characters, a `regex:` line that does not
    compile.
  - CI hardening, ported from Brain 2's `test_ci_hardening.py`:
    - the gate's trigger, with no `if:`;
    - the secret only in the gate step's `env:`, and no `set -x`;
    - minimal `permissions:`, and actions pinned to SHAs.
- **Done when:**
  - `bin/ci` prints its signoff line locally;
  - CI is green on the skeleton PR;
  - Bugbot posted a review on the skeleton PR's head (or its out-of-credits notice);
  - the gate was proved **before** the merge with a throwaway mirror workflow, because the skeleton PR's own
    `data-gate.yml` cannot run on it. The proof is a synthetic-term run, then the real list on a clean tree, with the
    status read back. The mirror is then deleted;
  - the ruleset is active, and the phase report shows it as read back;
  - **after** the merge and the protection: a draft PR that plants only the canary goes from `pending` to
    `failure`, and its public log names the rule, with no path and no term. The PR is then closed and its branch
    deleted.
- **Rulings:** A-07, A-10, M-03, M-04, A-08 · **Depends on:** —

### P0-02 Evidence toolchain *(done — PR #6)*

- **Goal:** every UI PR from here on can carry evidence ([`../../engineering/live-testing.md`](../../engineering/live-testing.md)).
- **Port from:** Brain 2 `scripts/dev/pr_evidence.sh` (the draft release `evidence/pr-<n>`).
- **Do:**
  - write `script/evidence/{setup,capture,upload}`, `mise.toml` (Node for this directory only), `package.json` and
    the lockfile, and the scenario format;
  - write `test/evidence/smoke.json` against `/up`;
  - git-ignore `.worktrees/` and `tmp/evidence/`.
- **Tests:** `capture` exits non-zero on a failed assertion, and `upload` refuses a bad file name.
- **Done when:** this task's own PR carries:
  - both viewports;
  - the video;
  - the Markdown table printed by `upload`.
- **Rulings:** A-07 · **Depends on:** P0-01

### P0-03 The Brain 2 oracle *(done — PR #7)*

- **Goal:** a canonical, deterministic description of what Brain 2 computes from its data, to compare Brain 3's
  importer and models against (C-07, M-07).
- **Port from:** Brain 2 `brainlib/state.py`, `planning.py`, `model.py`, `portfolio.py`, `demo.py`, and the `core.py`
  writer.
- **Do:**
  1. Pin Brain 2 at a commit of its public repository and record it in `test/import/oracle/BRAIN2_COMMIT` (at least `90a776a`, carrying the 2026-12-01 security fixes; moved to `cedf8dd` on 2026-12-09, Q-08).
  2. Write `dump_state.py <instance-dir>`, which prints canonical JSON (sorted keys, ISO dates) of:
     - people with aliases;
     - tasks, with every derived field (effective status, late, blocked, suggested due);
     - decisions with their supersede chains, and wins;
     - proposals, and questions with their states;
     - the planning tree, with computed progress, declared progress and health;
     - the portfolio, with hours/month and ICE;
     - artifacts with their originals;
     - the Drive doc links of opportunities and processes (suggestions, sync, close state);
     - the count of events by type.
  3. Write `generate.py --seed N --events M`. It drives **Brain 2's own writer** to produce valid instances covering:
     - all 67 types;
     - legacy IDs;
     - unicode (accents, U+2028, U+2029 and U+0085 inside strings); invoke Brain 2's Python with `python3 -I`.
     - very long titles;
     - supersedes, merges and reopen cycles;
     - suggested dues;
     - lateral opportunity stages.
  4. Add the `import.yml` CI job, which checks out the pinned commit and runs Python 3.12.
- **Tests:**
  - the generator emits every one of the 67 types (it asserts per-type counts);
  - the same seed gives the same JSON (hash compared).
- **Done when:** the CI job uploads oracle JSON for the Brain 2 demo and seeds 1–10, and the determinism test is
  green.
- **Rulings:** C-07, L-20, M-01, M-07 · **Depends on:** P0-01

### P0-04 Install spike (measured, not assumed) *(done — PR #8)*

- **Goal:** know how a non-developer installs a Ruby app with one command and no compiler (B-03, L-03).
- **Do:**
  1. **Ruby.** On a clean macOS user account (no Homebrew, no Command Line Tools), run `mise use ruby@4.0.x`.
     Record whether mise installs a precompiled Ruby or compiles one (and what compiling would need).
  2. **Gems.** Build a toy release of the skeleton per platform (macOS arm64 and x86_64, Linux x86_64 and arm64), with
     every native gem prebuilt (puma, sqlite3, bootsnap, msgpack and every gem with a C extension the skeleton has).
     Test variants (a) and (b) for "no compiler on the user's machine":
     - (a) a release tarball with a vendored bundle;
     - (b) `bundle install` restricted to precompiled platform gems.
  3. **Fallback**, recorded but not preferred: the app as a container image through OrbStack or Docker.
  4. Run each variant on:
     - a clean macOS (a VM if one is available, otherwise a new user account);
     - a clean Ubuntu 24.04 (a container with systemd);
     - Windows 11 + WSL2, if a machine is available. If not, write down exactly what could not be run.
  5. Record wall-clock time, every prompt, every failure and the disk used.
  6. Write `docs/reports/install-spike.md` and **ADR-0008 (packaging)**. Set the acceptance targets of
     [`../../spec/08-install-and-operations.md`](../../spec/08-install-and-operations.md) §1 from the numbers.
- **Done when:**
  - the report has numbers for each variant on each platform, or says why it does not;
  - ADR-0008 is merged;
  - the spec/08 targets are filled in.
- **Rulings:** B-03, B-05, B-06, L-03 · **Depends on:** P0-01

### P0-05 Memory runtime and Hindsight 1.3 *(done — PR #9)*

- **Goal:** prove that memory can be installed, started, verified and repaired by Brain with no terminal (B-04), and
  know Hindsight 1.3's real API (H-03).
- **Port from:** Brain 2 `brainlib/services.py`, `setup.py` (`docker_ensure`, `_run_memoria`, `lmstudio_up`),
  `memory.py`, `services/compose*.yaml`.
- **Do:**
  1. **Container runtime, unattended.**
     - macOS: install OrbStack from the command line. Record every prompt (password, Apple approvals), how Brain can
       announce it beforehand, and the time taken.
     - Linux and WSL2: the same for Docker Engine.
  2. **Hindsight.** Write a Compose project for Brain 3 (container and project names separate from Brain 2's), with
     the image pinned by digest. Record the version label.
  3. **API.** Check health, bank create, retain, recall (one bank per call), document delete, and the **knowledge
     bank** (stored as written, no extraction). Also check bank export and import.
  4. **Local embeddings: LM Studio, unattended** (Q-03).
     - Install LM Studio's headless runtime, `llmster`: `curl -fsSL https://lmstudio.ai/install.sh | bash` on macOS
       and Linux, `install.ps1` on Windows.
     - Download `bge-m3` with `lms get`, and start the loopback server with `lms server start`.
     - Wire Hindsight to it as Brain 2's `services/compose.yaml` does: provider `openai`, model
       `text-embedding-bge-m3`.
     - Record every prompt, the time taken and the model's size. Check the case where the LM Studio app is already
       installed, and never stop or reconfigure an LM Studio that Brain did not start.
  5. **Multilingual search.** Hindsight's keyword search uses an English dictionary by default
     (`HINDSIGHT_API_TEXT_SEARCH_EXTENSION_NATIVE_LANGUAGE`, per its multilingual guide). Compare `portuguese` and
     `simple` on the demo plus a short English and Spanish sample, and pin the better one. The default reranker
     (`hs-rerank-1`) already covers pt, es and en.
  6. Record sanitised HTTP fixtures (VCR) for CI.
  7. Write `docs/reports/hindsight.md`.
- **Done when:**
  - the report lists every verified endpoint, the digest, the runtime and LM Studio install prompts and timings, and
    the keyword-search language chosen;
  - the fixtures are committed;
  - [`../../spec/05-memory.md`](../../spec/05-memory.md) is corrected wherever reality differs.
- **Rulings:** B-04, H-01, H-03, H-04 · **Depends on:** P0-01

### P0-06 MCP, CLI and the agents matrix *(done)*

- **Goal:**
  - prove [ADR-0002](../../adr/0002-the-json-api-is-the-command-layer.md): MCP and the CLI dispatch to the same
    controller action;
  - know how each agent connects and whether it can run restricted when nobody is present (F-08).
- **Do:**
  1. Mount the `mcp` gem at `/mcp`: stateless, Host and Origin checks, bearer token. Add one read tool and one write
     tool, each dispatching **as an internal Rack request** to a toy controller action that answers HTML and JSON.
     Measure the dispatch overhead.
  2. Write a toy `bin/brain` (stdlib only) that calls the same action, and the `brain mcp` stdio bridge.
  3. For Claude Code, Codex, Cursor and Hermes (plus any other agent installed), record:
     - registration over HTTP and over stdio;
     - the interactive call (✓/✗);
     - **unattended restricted mode**: only Brain's MCP, the `brain` CLI and allowed read connectors, with no shell
       and no file edits (✓/✗, with the exact flags or config);
     - a prompt-submit hook for recall (✓/✗);
     - session resume, for "Responder e retomar" (✓/✗).
  4. Write `docs/reports/agents-matrix.md`.
- **Done when:**
  - at least two agents are ✓ interactive;
  - every agent's unattended answer is recorded, with its flags;
  - the dispatch overhead is measured.
- **Rulings:** F-01, F-02, F-03, F-08, H-05, L-11 · **Depends on:** P0-01

### P0-07 Google through the agent's connector

- **Goal:** know what each agent's Google connector can do before Phase 6 depends on it
  ([ADR-0007](../../adr/0007-google-through-the-agents-connector.md), Q-01). Brain never signs in to Google.
- **Port from:** Brain 2's opportunity door: `brainlib/oppdrive.py`, `[oppdrive].tools` in
  `config/brain.toml.example`, and the step of `commands/update/SKILL.md` that runs it.
- **Do:**
  1. **OWNER:** connect Google (Calendar and Drive) inside the agent or agents he uses, as each agent documents. No
     Google Cloud.
  2. For each agent with a Google connector, list the tools (name and inputs). Mark each capability in ADR-0007's
     "To prove" list ✓ or ✗.
  3. Run each write once interactively and once in the agent's unattended restricted mode (P0-06), with only that
     door's tools allowed. Use a throwaway event, folder and Doc, and delete them afterwards.
  4. For each door, decide the minimum tool set and the fallback where a capability is ✗ (ICS, a local or Google Drive
     for desktop folder, or the door stays off).
  5. Write `docs/reports/google-connector.md`.
- **Done when:**
  - the report has a row for each agent and capability, with the exact tool names;
  - every bullet of ADR-0007's "To prove" is answered;
  - nothing from the owner's account is committed: titles and IDs are printed in the terminal only.
- **Rulings:** J-01, J-03, J-04, J-05 · **Depends on:** P0-06

### P0-08 Phase report

- **Do:** write `docs/reports/phase-0.md`:
  - the results and numbers;
  - the ADRs written;
  - which defaults were used;
  - new entries in [`../QUESTIONS.md`](../QUESTIONS.md);
  - the plan changes a proof forced (edit the affected phase files in the same PR).

  Close with a Jira summary the owner can paste.
- **Done when:** merged (M-04). The PR summary tells the owner what changed and what he must do next (the OWNER
  items).
- **Depends on:** P0-01 … P0-07
