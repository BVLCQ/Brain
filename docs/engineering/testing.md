# Testing

Tests are the spec with teeth. Every owner ruling that can be checked by a machine has a test that fails when the
ruling is broken (M-02). Offline tests run on every push. Live browser evidence ([`live-testing.md`](live-testing.md))
goes with every PR that changes what a person sees or does.

## 1. Principles

- **Rails built-ins.** Minitest, fixtures, Capybara with Selenium. No RSpec, FactoryBot or shoulda.
- **Fixtures are the bakery demo** ("Forno & Farinha"). Prefer an existing fixture, and add one when a scenario
  repeats. Never real names, companies, e-mails or data (A-07). A test ported from a reference app renames its
  fixture people (`users(:…)`) to the cast.
- **No network.** WebMock blocks real connections in every test. VCR cassettes record provider responses (Hindsight,
  GitHub, LLM providers), and fake Rack servers stand in for flows (GitHub's device flow, the team hub). Brain never
  calls Google: door tests use a fake agent runner ([ADR-0007](../adr/0007-google-through-the-agents-connector.md)).
- **Deterministic time.** Use `travel_to`, and never read the clock directly in code: use `Current.time` and
  `Current.today`, which follow the machine's zone (B-14). The suite runs in **two zones**, `UTC` and `Etc/GMT+3`, to
  catch day-boundary bugs.
- **Names start with a verb.** `test "refuses mine for another person"`, not `test "should refuse"`.
- **Every presence.** A command's tests cover the owner, an agent without `relay`, an agent relaying with a quote,
  and unattended, each with the result its class says ([ADR-0003](../adr/0003-autonomy-approvals-and-undo.md)).
- **Paths, not just the happy one.** Conditions, boundaries (empty, max, invalid, unicode including U+2028, U+2029,
  U+0085 and accents), exceptions. A happy-path-only test is a review finding.

## 2. Suites

| Directory | What it proves | Notes |
|---|---|---|
| `test/models/` | domain methods: rows **and** their event, in one transaction; inverses (undo); validations with Brain 2's PT-BR messages; derived values (progress, health, lateness, ICE, hours, codes) | the bulk of the suite; Brain 2's rules are ported here. **Runs in under a minute** (M-01): CI prints its time, and a run over 60 s fails the `test` job |
| `test/controllers/`, `test/integration/` | HTML and JSON on every action; the envelope; every error code; presence × gate; Turbo responses | `post_json`, `assert_ok`, `assert_error :gate_required` helpers |
| `test/cli/` | `bin/brain` as a subprocess against the app booted in-process on a random port: output shapes, exit codes, `--md`, `commands --json`, `--help --agent` | the CLI uses only the standard library, and so do its tests |
| `test/mcp/` | `/mcp` JSON-RPC: initialize, `tools/list`, `describe`, dispatch to the same actions, read tools equal to Brain 2's outputs on the demo | snapshots in `test/mcp/snapshots/` |
| `test/system/` | the UI in headless Chrome: flows, keys equal clicks, Shift keycaps without layout shift, live updates, both themes, axe-core | serial (`PARALLEL_WORKERS=1`) |
| `test/import/` | Brain 2 → Brain 3 parity against the oracle ([`../spec/09-import-from-v2.md`](../spec/09-import-from-v2.md) §5) | needs Python 3 and a pinned Brain 2 checkout; its own CI job |
| `test/privacy/` | outbound: zero non-loopback requests per door state and memory mode; the egress register; secrets never readable back; the team barrier (Phase 9) | WebMock, plus the `Outbound` purpose policy |
| `test/static/` | invariants as code checks (§5) | fast; run first |
| `test/jobs/` | shallow jobs call one model method; Auto-sync steps isolated; `Current` restored | |

The test helpers give each presence a one-liner: `as_owner`, `as_agent`, `as_agent(relay: true, quote: "ok")`,
`as_unattended`. Each sets the request's authentication the way production does, never by stubbing `Current`.

## 3. Porting Brain 2's tests

Brain 2 has 134 test files and 1,767 test methods
([`../reference/v2/B-test-files.md`](../reference/v2/B-test-files.md)). They are the behavioural spec of the rules
Brain 3 keeps.

- Each phase file lists the Brain 2 test files whose behaviour it ports.
- A behaviour is **ported** (with a Minitest test that names the Brain 2 test in a comment), **dropped** (the ruling
  that removed it, for example the TUI, two-way Markdown, Slack messages), or **replaced** (the Brain 3 test that
  covers it differently).
- The phase report gives the counts per Brain 2 file: ported, dropped and replaced, with the reasons.
- Never port a Brain 2 test that pins a Brain 2 defect ([`../reference/v2/12-v2-defects-and-fixes.md`](../reference/v2/12-v2-defects-and-fixes.md)).
  Port the fix instead.

## 4. System tests

- **Driver:** Selenium, headless Chrome. Set the window size with a Chrome argument (`--window-size=1440,900`), as
  Fizzy does (`--window-size=1200,800`), and assert it in a smoke test so a driver change cannot silently shrink the
  viewport.
- **Mobile subset:** a second driven class at 390×844 covers the shell, the drawer and the main pages. Keys are off on
  mobile (E-21), and a test checks that.
- **Themes:** the route sweep runs every page of the demo in `brain` and `brain-dark`:
  - no `undefined`, `NaN` or empty chips;
  - one `h1`;
  - axe-core AA with no violations;
  - no console errors.
- **Keyboard:** the five tests in [`../design/keyboard.md`](../design/keyboard.md) §5.
- **Live updates:** an API write from a second session appears on the open page without a reload (E-13).
- **Untrusted text:** agent-written fixtures containing `<script>`, `<img onerror>` and fake code chips render as
  text. Evaluate Fizzy's Trusted Types violations helper (`test/application_system_test_case.rb`) in P2-01.
- **Failure screenshots** go to `tmp/screenshots/`. CI uploads them as artifacts.
- **Known driver quirks** are fixed in `ApplicationSystemTestCase`, with a comment stating the bug, the upstream link
  and the condition for removing the workaround. Fizzy's Capybara 3.40 reset workaround is the model.

## 5. Static tests (`test/static/`)

| Test | Fails when |
|---|---|
| `one_writer_test` | `update_columns`, `update_all`, `insert_all`, `upsert_all`, `delete_all`, `destroy_all` or raw SQL writes on domain tables appear outside `app/models/` (allow-list: the importer) |
| `events_immutable_test` | an `UPDATE` or `DELETE` on `events` succeeds (it checks the triggers) |
| `every_domain_method_tracks_test` | a public state-changing domain method records no event |
| `undo_declared_test` | a class 2, 3 or 4 command has no inverse and is not marked `irreversible` with a reason |
| `catalog_parity_test` | a command lacks a route, an HTML control (or `ui: false` with a reason), a JSON success, a CLI resolution or an MCP schema |
| `no_command_strings_test` | a view, locale value, flash or error message contains a command line, a path or a flag (L-07) |
| `outbound_only_test` | `Net::HTTP`, `URI.open`, `TCPSocket`, `Socket.tcp` or a shell `curl`/`wget` appears outside `app/models/outbound*` |
| `colour_literals_test` | a hex, rgb, hsl or oklch literal appears outside `app/assets/tailwind/themes.css` |
| `type_scale_test` | a `text-[…]` arbitrary size, or a size utility outside the seven, appears in views, helpers or JS |
| `b_selectors_referenced_test` | a `b-*` selector in `brain.css` is applied by no view, helper or controller |
| `html_safe_test` | `raw`, `html_safe` or `<%==` appears outside the allow-list |
| `locales_test` | a key is missing from `pt-BR.yml`, a key is unused, or a value is empty |
| `dev_routes_test` | a development-only route (`/dev/session`) exists in the production route set |
| `docs_pins_test` | wraps `script/check_agents_docs`: a value restated in the docs disagrees with its source |

## 6. Memory

- Unit tests use VCR cassettes of Hindsight's API. Flows (sync, rebuild, repair) run against a fake Hindsight Rack
  app.
- The **recall eval** (a gold set on the demo, deterministic scoring) runs on recorded responses in CI. The owner can
  run it live (`bin/rails memory:eval`).
- A scheduled CI job (weekly) runs the memory integration tests against a real Hindsight container at the pinned
  digest. It catches API drift before an image upgrade.

## 7. Performance

Targets come from measurements, never from guesses (P2-14):

- Início render on the demo, and on the **generated scale fixture** (`bin/rails demo:scale[N]`, generated and never
  committed);
- the jump menu's search latency;
- an import of the scale ledger.

`test/performance/` holds the benchmarks. They are not part of `bin/rails test`. CI runs them on `main` and records
the numbers in the job summary, and a regression beyond the margin recorded in the phase report fails the job.

## 8. CI (Forgejo Actions, plus GitHub Actions on the mirror)

From P0-09 on, CI is split by what Brain's runner can do (A-12,
[ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md) §5):

- **Brain's own Forgejo runner** (capacity 1, Linux arm64 job containers) runs every gate a PR must pass, from
  `.forgejo/workflows/`. Branch protection requires the exact contexts, copied from a real run: CI, the data gate and
  the Hermes reviewer.
  - Job images are pulled by their full registry name, from a repository variable, with credentials.
  - Dependent jobs carry `if: always() && !failure()` plus their event and ref conditions.
  - Only trusted runs on `main` mount shared caches.
- **GitHub Actions, on the public mirror,** runs only what a Linux arm64 container cannot do, after the merge and on
  a schedule. A red run there comes back as a Forgejo issue, and it blocks the next release, not merges.

| Runs on | Workflow | Trigger | Jobs |
|---|---|---|---|
| Forgejo | `ci.yml` | every PR and every push to `main` | the `checks`, `test` (the zones), `system` (headless Chromium in the job container, serial) and `seeds` jobs below, and `ci`, which needs them all (named so the platform's merge check reads it: `test` on PRs, `test-main` on `main`; ADR-0009 §10) |
| Forgejo | `data-gate.yml` | every PR, from `main`'s copy | the gate on the PR tip; a required status |
| Forgejo | `import.yml` | PRs that touch `app/models/import/**` or `test/import/**` | `import-parity` |
| Forgejo | `install.yml` | PRs that touch `script/install`, `lib/brain/**`, `config/**` | `install-ubuntu` in a clean Ubuntu arm64 container |
| Forgejo | `mirror.yml` | push to `main`, after its tests | the gate on the range, then push `main` and the tags to GitHub with the deploy key; a failed mirror never blocks a deploy |
| Forgejo | `deploy.yml` | push to `main`, only with `DEPLOY=true` | build the image, push it to the registry, deploy the Dokku preview, check the release SHA |
| Forgejo | `intake.yml` | every 10 minutes | copy new GitHub issues; comment on GitHub when a fix reaches the mirror; file red GitHub runs as issues (A-15) |
| Forgejo | `deps.yml` | weekly | `bundler-audit`, `bundle outdated` and the action pins, filed as one dependency issue |
| GitHub | `ci-macos.yml` | every push to `main` | `bin/rails test` on `macos-latest`, both zones |
| GitHub | `install.yml` | pushes to `main` that touch install files, weekly, and on dispatch | `install-macos` (clean runner) |
| GitHub | `data-gate.yml` | every push to `main` | the backstop gate |
| GitHub | `memory.yml`, `import.yml` | weekly | memory integration against the pinned Hindsight image; import parity |
| GitHub | `release.yml` | version tags | the per-platform artifacts (macOS arm64, Linux x86_64, Linux arm64), checksums, the GitHub Release |

**Until P0-09 merges,** CI is GitHub Actions only, as P0-01 built it. This table also defines the jobs the Forgejo
rows reuse:

| Workflow | Trigger | Jobs |
|---|---|---|
| `ci.yml` | every PR and every push to `main` | `checks` (rubocop, brakeman, bundler-audit, importmap audit, gitleaks, actionlint, zizmor, `check_agents_docs`) · `test` on `ubuntu-24.04` and `macos-latest`, each in both zones · `system` (ubuntu, headless Chrome, serial, screenshots uploaded on failure) · `seeds` (`db:seed:replant`) · `ci`, which needs every job above and fails unless all passed: the one check branch protection requires from this workflow |
| `data-gate.yml` | `pull_request_target` and every push to `main` | `data-gate`: `main`'s copy of the gate scans the PR tip, with the private term list from the `BRAIN_PRIVATE_TERMS` secret; fails closed; posts the commit status `data-gate (status)` ([`workflow.md`](workflow.md) §4) |
| `import.yml` | PRs that touch `app/models/import/**` or `test/import/**`, plus weekly | `import-parity` (Python 3, Brain 2 at a pinned commit of its public repository) |
| `install.yml` | PRs that touch `script/install`, `lib/brain/**`, `config/**`, plus weekly | `install-ubuntu` (clean `ubuntu:24.04` container), `install-macos` (clean runner): run `script/install` with `BRAIN_INSTALL_NO_OPEN=1` → `/up` healthy → Playwright opens the wizard's first screen → upload the install log and the video |
| `memory.yml` | weekly | memory integration against the pinned Hindsight image |
| `release.yml` | version tags | build the per-platform artifacts, checksums, the GitHub Release |

`bin/ci` runs the `ci.yml` steps locally in the same order ([`workflow.md`](workflow.md) §5).

## 9. Flaky tests

- Never retry to green, and never add `sleep`. Wait on DOM state (Capybara's waiting matchers) or on a job's
  completion.
- A flaky test is a bug. Fix the root cause in the same PR that sees it, or open an issue and quarantine it, with the
  issue link in a skip message. A quarantined test blocks the phase's closing report until it is fixed.
