# Testing

Tests are the spec with teeth. Every owner ruling that can be checked by a machine has a test that fails when the
ruling is broken (M-02). Offline tests run once, in CI, on every PR (A-20). Live browser evidence ([`live-testing.md`](live-testing.md))
goes with every PR that changes what a person sees or does, reduced for this phase by A-17 (captured once, after the
review approves).

## 1. Principles

- **Rails built-ins.** Minitest, fixtures, Capybara with Selenium. No RSpec, FactoryBot or shoulda.
- **Fixtures are the bakery demo** ("Forno & Farinha"). Prefer an existing fixture, and add one when a scenario
  repeats. Never real names, companies, e-mails or data (A-07). A test ported from a reference app renames its
  fixture people (`users(:…)`) to the cast. `DemoContent` builds the same bakery for a running checkout
  (`bin/rails demo:reset`), through the domain methods and in the voice that may make each change, and its cast
  (`DemoContent::CAST`) is the fixture people's: `test/models/demo_content_test.rb` holds the two together, and
  checks that a reset run twice leaves the same counts.
- **No network.** WebMock blocks real connections in every test. VCR cassettes record provider responses (Hindsight,
  GitHub, LLM providers), and fake Rack servers stand in for flows (GitHub's device flow). Once VCR hooks into
  WebMock it decides every request, so the guard in `test/test_helper.rb` (`ZeroEgress`) sets both: outside a
  cassette, only loopback goes for real, and every test starts from that rule again. Brain never
  calls Google: door tests use a fake agent runner ([ADR-0007](../adr/0007-google-through-the-agents-connector.md)).
- **Deterministic time.** Use `travel_to`, and never read the clock directly in code: use `Current.time` and
  `Current.today`, which follow the machine's zone (B-14). The suite runs once, in `Etc/GMT+3`, the
  owner's offset (A-20), where a day read from the server's clock and one read from the machine's differ every evening;
  in UTC they never do, and the bug hides. GitHub's macOS job runs it in UTC too, after the merge. Any test that dates things in the machine's zone includes `MachineZone`, which pins
  `ENV["TZ"]` to the fixtures' zone, `America/Sao_Paulo`, and resets `Current`. That covers the dated page tests
  (every system test, and the integration page tests), and also tests that never render a page, such as the import's
  (`test/import/import_v2_test.rb`). A request reads the machine's zone afresh, so `Current.zone` set in the test never
  reaches the page, while Capybara's server is a thread of the test process and shares its `ENV`.
  `test/system/machine_zone_test.rb` guards it half an hour before the fixtures' midnight; the system tests pass with
  `TZ=UTC`, `America/Sao_Paulo` and `Pacific/Kiritimati`. A test that moves the clock (`travel`) starts from a pinned
  one (`TaskTestHelper`), never from the real one: the minutes it travels reach past the machine's midnight whenever
  the suite runs late in its day, and what it closed falls out of today (#195).
- **Pages read as finished.** The integration page tests end with `assert_no_broken_text` (`test/test_helper.rb`).
  It fails on "translation missing" anywhere in the markup, and on `undefined` or `NaN` (case-sensitive, glued to a
  word or not) in what the page shows. What the page shows is its text and these attributes: `title`, `aria-label`,
  `alt`, `placeholder`, `aria-valuenow`, `aria-valuetext`, and the `value` of a `progress` or `meter`. It never reads
  scripts, styles or any other attribute, and never a plain `value`: a script's nonce and the CSRF token are random
  base64 and spell `NaN` now and then (issue #212). It reads the server's HTML, so text that JavaScript writes is not
  covered.
- **Query counts count every read** (`QueryCounting#queries_in`, #240). A page or a query object keeps a fixed number
  of queries however many rows there are, and the owner guard refuses an agent's token before any query. The counter
  counts a read the query cache answers like any other (it leaves out only the schema's and the transactions' own
  statements), because the cache lives on the test's one connection and carries over from one request to the next:
  a request that repeats an earlier one's reads would otherwise count none, and a zero would not mean zero.
  `test/integration/query_counting_test.rb` proves a cached read counts.
- **Names start with a verb.** `test "refuses mine for another person"`, not `test "should refuse"`.
- **Every presence.** A command's tests cover the owner, an agent without `relay`, an agent relaying with a quote,
  and unattended, each with the result its class says ([ADR-0003](../adr/0003-autonomy-approvals-and-undo.md)).
  A relay's yes is heard only with its switch on (Limites dos agentes), and many start off: a test of what a relay
  may do says `setup :let_agents_bring_all`.
- **Paths, not just the happy one.** Conditions, boundaries (empty, max, invalid, unicode including U+2028, U+2029,
  U+0085 and accents), exceptions. A happy-path-only test is a review finding.

## 2. Suites

| Directory | What it proves | Notes |
|---|---|---|
| `test/models/` | domain methods: rows **and** their event, in one transaction; inverses (undo); validations with Brain 2's PT-BR messages; derived values (progress, health, lateness, ICE, hours, codes) | the bulk of the suite; Brain 2's rules are ported here. **Runs in under a minute** (M-01): CI prints its time, and a run over 60 s fails the `test` job |
| `test/controllers/`, `test/integration/` | HTML and JSON on every action; the envelope; every error code; presence × gate; Turbo responses | `post_json`, `assert_ok`, `assert_error :gate_required` helpers |
| `test/cli/` | `bin/brain` as a subprocess against the app booted in-process on a random port: output shapes, exit codes, `--md`, `commands --json`, `--help --agent` | the CLI uses only the standard library, and so do its tests |
| `test/mcp/` | `/mcp` JSON-RPC: initialize, `tools/list`, `describe`, dispatch to the same actions, read tools equal to Brain 2's outputs on the demo | snapshots in `test/mcp/snapshots/` |
| `test/system/` | the UI in headless Chrome: flows, keys equal clicks, Shift keycaps without layout shift, live updates, both themes, axe-core | four processes in CI (`PARALLEL_WORKERS=4`, A-20), each with its own database, server and browser |
| `test/import/` | Brain 2 → Brain 3 parity against the oracle ([`../spec/09-import-from-v2.md`](../spec/09-import-from-v2.md) §5) | needs Python 3 and a pinned Brain 2 checkout; its own CI job |
| `test/privacy/` | outbound: zero non-loopback requests per door state, memory mode and extension state (over every page, command and job, `ExtensionsOffTest`); the egress register; secrets never readable back | WebMock, plus the `Outbound` purpose policy |
| `test/static/` | invariants as code checks (§5) | fast; run first |
| `test/jobs/` | shallow jobs call one model method; Auto-sync steps isolated; `Current` restored | |

The test helpers give each presence a one-liner: `as_owner`, `as_agent`, `as_agent(relay: true, quote: "ok")`,
`as_unattended`. Each sets the request's authentication the way production does, never by stubbing `Current`.

**Generated input** (P10-01b, `test/support/generated.rb`). Where Brain reads text it did not write, a `*_generated_test.rb` says what must hold of
**any** input and tries many: what is typed (`typed_text`), agents' text on a page (`agent_text`) and in the terminal (`terminal`), a Brain 2 folder
(`import/folder`), and the smaller doors (`outside_text`).

- The suite tries few (a few seconds in all), and always the same ones: its seed is fixed (`Generated::SEED`), so a pull request never turns red for a
  fault that was there before it. It guards; it finds nothing new.
- **New faults are found by a campaign, by hand: when one of those readers changes, and before a release.** `GENERATED_RUNS=20000 bin/rails test <file>`
  (the folder: 500) draws a fresh seed for each property and prints it.
- One that falls is made smaller, and the message says what makes it again: `GENERATED_SEED=… GENERATED_RUNS=1 bin/rails test <file>`.
- What falls is fixed at its cause, and its smallest input stays as a plain example in the reader's own test. The example is the guard of its rule: few
  inputs reach a rare one.
- Judge by something that is not the code's own pattern: another parser, or a plain reading written in the test.
- Say what holds, not what the code does: reads or refuses in words, the same in any case or accent form, what Brain writes it reads back, nothing hidden
  comes out, what follows is still there, the source is as it was. A property that lets every refusal pass needs a test that the plain input is taken.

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
- **Mobile subset:** a second driven class at 390×844 (`MobileSystemTestCase`) covers the shell, the drawer and the
  main pages. Chrome keeps a window at least 500 px wide, so the phone's width is emulated (`add_emulation`). Keys are
  off on mobile (E-21), and a test checks that.
- **Motion:** drawers slide in, so a test that reads a drawer's colours or clicks inside it calls `reduce_motion`
  (CDP `prefers-reduced-motion: reduce`; Brain's CSS then drops the transition, ui-style.md §8).
- **Themes:** a page with no `data-theme` follows the system's colour scheme, so a test picks a theme with
  `emulate_color_scheme("dark")` (CDP `Emulation.setEmulatedMedia`; teardown clears it). The route sweep (P2-15,
  `test/system/route_sweep_test.rb`) opens every page (`RoutePages.all`, below) on the fixtures in `brain` and
  `brain-dark` at the desktop size, again on a phone in the light theme, and again on a fresh install (every row gone
  but the extensions' and the events, so the pages that need no record show their empty states) in both themes. On
  each page it gathers every finding before it fails, and fails on:
  - `undefined`, `NaN` or an empty chip (a `badge` or `b-code` a person sees that says nothing) in the rendered page,
    text that JavaScript writes included: the page's `innerText` and the attributes `assert_no_broken_text` reads;
  - anything but one `h1`, or a visible heading that skips a level (spec/04 §8);
  - axe-core AA violations (`axe_violations`, `test/support/axe_assertions.rb`: it injects the `axe.min.js` bundled in
    the `axe-core-api` gem through the driver and runs the WCAG 2.0–2.2 A and AA rules). The audit reads a settled
    page and settles again after itself (#22): Turbo's `aria-busy` on `<html>` is watched across the audit, and its
    own finding is dropped only when a navigation really passed through and the flag cleared — one that never clears
    still fails. The settled waits sit above the bound a loaded runner guards (pitfall 30);
  - a field that waits, at rest, whose edge (or fill) is under 3:1 against what is around it (P-22). The sweep opens no
    form dialog and no collapsed part, which share the same rule; a page with its own `<style>` (`layouts/phone`) is
    not in it and measures its field in its own test (`phone_test.rb`);
  - a console error, read from Chrome's log (`goog:loggingPrefs`), which a page's refused resource or policy writes
    too;
  - an empty state with no next step: every `data-empty` element (the `empty_state` helper) holds a non-blank
    `data-next-step`.

  A probe test plants one of each on a page and checks that the sweep catches it.
- **Keyboard:** the five tests in [`../design/keyboard.md`](../design/keyboard.md) §5.
- **The page list comes from the routes** (`test/support/route_pages.rb`, #216). The keyboard sweep, the live updates
  sweep and the route sweep open `RoutePages.all`: every GET route of the app with no parameter, a held fixture record
  for each route that names one (`SAMPLES`), the variants that render other markup (`VARIANTS`), and the pages,
  records, record tabs and settings panels of the extensions that are on. A route that is not a page is in `EXCLUDED`
  with its reason. A new page needs no edit to any sweep; a new route that names a record fails `RoutePagesTest` until
  it has a sample or an exclusion.
- **Live updates:** an API write from a second session appears on the open page without a reload (E-13). Until
  P3 adds the writes' HTTP faces, the second session is the agent's model write those faces will call, from the test
  thread (`test/system/live_updates_test.rb`); a marker set on the page before the write proves there was no reload.
- **Untrusted text:** agent-written fixtures containing `<script>`, `<img onerror>` and fake code chips render as
  text.
- **Trusted Types** (P10-01a, from Fizzy). The test environment serves a report-only `require-trusted-types-for 'script'`
  (`config/initializers/content_security_policy.rb`), and `test/support/trusted_types.rb` lists what the system tests trip in
  `tmp/trusted_types.json`, by the place that wrote and its line, without failing any. Outside the tests nothing serves it. Brain's own
  places are held by `test/static/html_sinks_test.rb`; nearly all that is left in the list is Turbo's, so the policy is not enforced.
- **Failure screenshots** go to `tmp/screenshots/`. CI uploads them as artifacts.
- **A failure says what happened** (`test/support/failure_trace.rb`, #104): at most 60 lines in the test's own output, here
  and in CI. They hold the page's last events (what was pressed and typed in, Turbo's submits, visits and renders,
  whether the `h1` is a new node, each refresh heard and why one was left out) and the requests the server answered, on
  one clock, then the address, the headings and the open dialogs with their fields. A test that passes prints nothing.
  - Read it before the message: `Also found "<<ERROR>>"` is an element replaced while Capybara read it, so the new page
    was landing as the wait ended.
  - It listens from the browser's driver and from a wrapper around Capybara's app; the app serves none of it. What the
    app filters from its log is filtered here, but for the made-up titles and questions of the tests.
  - A request with no answer after 4 seconds is told apart, below those lines: where its thread stood then, and every other
    thread that was in the app or in the database, as one of them may have held what it waited for.
- **A press that submits goes in `until_answered { … }`**, and another's write that the page should show goes in
  `until_refreshed { … }` (`ApplicationSystemTestCase`, #104). They wait for the page to be drawn, by its events; the
  10 s ceiling is only for an answer that never comes. The answer has to be a page: a gate's dialog, a stream, is not.
- **An element has 10 s to come** (`Capybara.default_max_wait_time`, the same ceiling): the tests judge what the page
  shows, not how loaded the machine is. A test about speed gives its own `wait:`.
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
| `no_command_strings_test` | a view, locale value, flash or error message contains a command line, a path or a flag (L-07); a key never shown in the app (a developer task's terminal text) is allow-listed with its reason |
| `outbound_only_test` | `Net::HTTP`, `URI.open`, `TCPSocket`, `Socket.tcp`, an HTTP client gem or a shell `curl`/`wget` appears in `app/`, `lib/`, `config/`, `extensions/` or `db/` outside `app/models/outbound*` |
| `colour_literals_test` | a hex, rgb, hsl, oklch (or other colour function) literal, a named colour in CSS, or a Tailwind palette utility (`bg-red-500`, `text-white`) appears in views, helpers, JS, Brain's CSS or icons outside `app/assets/tailwind/themes.css` |
| `themes_test` | `themes.css` drifts from Brain 2's tokens as `ui-style.md` §2 lists them, `secondary`/`accent` stop aliasing `primary`, or a `*-content` colour, the text or `text-muted` falls under 4.5:1 on its fill or base |
| `type_scale_test` | `tokens.css` declares other than the seven sizes, or a `text-[…]`/`text-(…)` arbitrary size, a size utility outside the seven, or a `font-size` not through `var(--text-…)` appears in views, helpers, JS or Brain's CSS |
| `b_selectors_referenced_test` | a `b-*` selector in `brain.css` is applied by no view, helper or controller, or a `b-*` class is applied but defined nowhere |
| `html_safe_test` | `raw`, `html_safe` or `<%==` appears outside the allow-list (each entry names why its string is trusted) |
| `locales_test` | a key is missing from `pt-BR.yml`, a key is unused, or a value is empty. "Used" is read from the code: the key or a parent read whole is named, or its parent is named (a `scope:`, a lazy `t(".x.#{…}")`, a built `"….refusals"`) and its own name appears as data; keys a later task will use sit in `PENDING`, each with its task |
| `dev_routes_test` | a development-only route (`/dev/session`, `/styleguide`) exists in the production route set |
| `user_guide_test` | the user guide (`docs/guia/`) holds a command line or a code block, quotes from the screen (**“…”**) a text no locale file has, has a text of the screen in bold without those marks, links to a page, heading or picture that is not there, or names a person outside the demo |
| `docs_pins_test` | wraps `script/check_agents_docs`: a value restated in the docs disagrees with its source |

## 6. Memory

- Unit tests use VCR cassettes of Hindsight's API. Flows (sync, rebuild, repair) run against a fake Hindsight Rack
  app.
  - The cassettes are P0-05's and apps/brain #37's (`test/vcr_cassettes/hindsight/`; each one's calls are listed
    in [`docs/reports/hindsight.md`](../reports/hindsight.md) §6), replayed with VCR's strict matcher (method, URI and
    body), so the client builds each JSON body in the recorded key order; a drifted key order shows up as "unhandled
    request". `test/integration/hindsight_contract_test.rb` keeps replaying them by hand, unchanged, and
    `test/extensions/hindsight/client_test.rb` through the client.
  - The fake is `FakeHindsight` (`test/support/fake_hindsight.rb`): stateful and in memory, mounted with
    `stub_request(:any, FakeHindsight::ROOT).to_rack(FakeHindsight.new)`, so calls still go through `Outbound` and the
    egress register. It answers the verified endpoints plus the transfer restore; its archive is JSON standing in for
    Hindsight's ZIP. Set `holding` and an asynchronous retain waits, counted in the bank's `pending_operations`, until
    `settle` applies it or `drop` loses it, as a failed operation does. `retention_days` with `now=` name a server
    that deletes its record as the real one does (docs/reports/hindsight.md §3): a call older than the retention back
    from `now` is gone before the reading. They go together — one without the other raises, so the any-window fake
    cannot come back by omission.
  - Client tests (`test/extensions/hindsight/client_test.rb`) assert one `EgressEntry` per call: `memory.server`,
    `127.0.0.1`, `local`, allowed, the body's bytes and its payload class.
  - Sync tests (`test/models/memory/sync_test.rb`, `corpus_test.rb`, `test/extensions/hindsight/provider_test.rb`) run
    `Memory::Sync` through the hindsight provider against the fake. A stored file planted as a symlink is made in the
    test's own original (never a fixture's blob, which parallel workers share) and removed in `ensure`.
- The **recall eval** (`test/integration/memory_eval_test.rb`, the gold set in `test/fixtures/files/memory_gold.yml`,
  the scoring in `test/support/memory_eval.rb`) runs in CI with the suite and prints its numbers: P0-05's 13 questions and 12
  that nothing answers, on the answers recorded in `test/vcr_cassettes/hindsight/recall_eval.yml`, and the questions about the
  records. A question is `recording` only with its answer in that cassette (a test compares them).
  - **Live:** `bin/memory-dev`, then `bin/rails memory:eval`, then `bin/memory-dev down`. It runs `test/live/memory_eval.rb`, which
    the suite never loads, with Brain's side in the test database. The server must hold no other memory, and is emptied after.
  - **After a new question, a new pin or another embedding model:** `bin/rails "memory:eval[record]"` writes the cassette again,
    whole. Read the scores before changing a limit in the test, and the cut and the age's weight in ADR-0013's amendment.
- A scheduled CI job (weekly) runs the memory integration tests against a real Hindsight container at the pinned
  digest. It catches API drift before an image upgrade.
- **Live memory work** (`bin/memory-dev`, `bin/rails memory:eval`) needs `bge-m3` loaded in the machine's LM Studio, and both
  refuse while `lms ps` does not list it. Loading it is the owner's act, in LM Studio, best with no idle limit, since one may
  unload it in the middle of the work. An agent never loads or unloads a model: not with `lms load` or `lms unload`, and not
  by sending a request, which makes the server load the model by itself. With the model not loaded, stop and ask.

## 7. Performance

Targets come from measurements, never from guesses (P2-15):

- Início render on the demo, and on the **generated scale fixture** (`bin/rails demo:scale[N]`, generated and never
  committed): the demo plus N tasks, the newest 1,000 of them open or closed lately and the others closed or dropped, each on a day of its own, and
  beside them what a person has with so many: decisions, wins, documents and meetings, people, goals with their projects and deliverables, questions and
  proposals, conversations, notes, processes, opportunities, daily briefs and Auto-sync runs. About 20 s for 1,000 tasks, 100 s for 5,000 and 15 min for 20,000;
- the jump menu's search latency;
- an import of the scale ledger.

`test/performance/` holds the benchmarks. They are not part of `bin/rails test` (their files do not end in
`_test.rb`). `home_benchmark.rb` times Início, or any page given as `PAGE`, in process, after the demo or the scale
fixture: `bin/rails runner test/performance/home_benchmark.rb`. The targets and their measurements are in
[`../reports/phase-2.md`](../reports/phase-2.md) §4; the suite guards what does not depend on the machine (Início's query
budget and one review-queue read per page, `test/integration/home_page_test.rb`).

**Brain at scale (P10-04).** `test/performance/scale/run 1000 5000 20000` makes each volume in a data folder of its own, measures Brain there in production
mode and prints a table for each part: the pages, what an agent calls, the writes, the background, and the start. `--only pages,agents` measures some parts;
`--folder F` keeps the data in F and takes it from there the next time (remove it by hand after); `--match PATTERN --sql 5` shows the queries behind some
readings. It opens no Brain there is and no connection. Read the queries, the rows, the allocations and the processor time, which another program's load
hardly moves; the wall time is the best of five, with the load average beside it. The numbers so far are in [`../reports/performance.md`](../reports/performance.md). A
page whose queries grow with the records fails `test/integration/page_growth_test.rb`.

A CI job that runs the benchmarks on
`main`, records the numbers in the job summary and fails beyond the recorded margin is not built yet.

## 8. CI (Forgejo Actions, plus GitHub Actions on the mirror)

CI is split by what Brain's runner can do (A-12, [ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md) §5):

- **Brain's own Forgejo runner** (two jobs at once on the owner's Mac, Linux arm64 job containers) runs every gate a PR must pass, from
  `.forgejo/workflows/`. Branch protection requires the exact contexts, copied from a real run: CI
  (`CI / test (pull_request)`), the data gate (`Data Gate / data-gate (pull_request_target)`) and the Hermes reviewer
  (`Hermes / review (pull_request)`).
  - Job images are pulled by their full registry name, from the repository variable `CI_IMAGE`, with credentials.
    The image carries Ruby, Debian's headless Chromium and its driver, `gitleaks`, `actionlint` and `zizmor`, so the
    job runs as uid 1000 with no download.
  - Dependent jobs carry `if: always() && !failure()` plus their event and ref conditions. A required check is never a
    dependent job: Forgejo gives a skipped one a green status, and it waits in the runner's queue again.
  - Only trusted runs on `main` mount shared caches.
- **`zizmor` runs offline** (`bin/ci`, in the job container, which has no token for GitHub's API). Its online audits,
  which compare an action's pinned SHA with the repository's history and flag known-vulnerable versions, are not run
  by any workflow. This is an accepted exception, because every action Brain uses is pinned by SHA, comes from
  `actions/*` or the Forgejo mirror of it, and the weekly `deps.yml` lists the pins for the owner to read. The online
  audits come back with a GitHub job when the mirror's own token is set (tracked in
  [`reports/phase-0.md`](../reports/phase-0.md), "Open follow-ups", item F-3).
- **GitHub Actions, on the public mirror,** runs only what a Linux arm64 container cannot do, after the merge and on
  a schedule. A red run there comes back as a Forgejo issue, and it blocks the next release, not merges. One that only
  lacked a machine is filed after a day with no green run.

| Runs on | Workflow | Trigger | Jobs |
|---|---|---|---|
| Forgejo | `ci.yml` | every PR and every push to `main`; `main` again by hand | on a PR, two jobs side by side: `system` runs `.forgejo/actions/system-tests` (the system tests in headless Chromium, in four processes) and `test` runs `.forgejo/actions/bin-ci` (the steps of `config/ci.rb` in order: docs, RuboCop, the audits, `actionlint`, `zizmor`, the unit suite in `Etc/GMT+3`, the extension matrix, the seeds). `test` is the name the merge check reads (ADR-0009 §10) and stands for both: its last step, `script/ci-beside`, waits for `system` and is red unless that passed. The suite takes six processes, not one per core: the two share one machine of 12 cores and 12 GB, and the runner has two slots. On `main`, `test-main`, which the deployer waits for, asks `script/ci-tested` whether this very commit passed `CI / test (pull_request)`: if so it is green in seconds, else it runs both actions (A-20). `test/static/ci_parity_test.rb` keeps the two actions equal to `bin/ci`. The runner cuts any job at 60 minutes: a run of `main` cut with no test red is started again by hand on `main`'s tip, and never merged over. A run by hand runs everything and posts no commit status, so the old `CI / test-main (push)` stays red on that commit: read the run itself |
| Forgejo | `data-gate.yml` | every PR, from `main`'s copy; every push to `main` | the gate on the PR tip; a required status. A newer run of the same PR and head, as each edit of the body asks for, cancels the older one; a cancelled run reads as a failure until the newer ends, and on `main` nothing is cancelled |
| Forgejo | `import.yml` | PRs that touch `app/models/import/**` or `test/import/**` | `import-parity` |
| Forgejo | `install.yml` | PRs that touch what an install is made of: `script/install`, the `Gemfile` with its lock and the Ruby's version, `lib/brain/**`, `config/**` (of its locales, only the setup's own), the setup's pages, the evidence runner. Not `main`, which is what the PR proved | `install-ubuntu` in a clean Ubuntu arm64 container |
| Forgejo | `intake.yml` | every 10 minutes, once `INTAKE_ENABLED` is `on` | `script/intake`: copy new GitHub issues; comment on GitHub when a fix reaches the mirror; file red GitHub runs as issues (A-15) |
| Forgejo | `deps.yml` | weekly | `script/deps-report`: `bundler-audit`, `bundle outdated` and the action pins, filed as one dependency issue |
| GitHub | `ci-macos.yml` | every push to `main` | `macos-latest`, three parts, one after the other: `bin/rails test` in UTC, the same in GMT+3, and the extension matrix. A run takes the sum of the three, and a release waits for the one of main's head |
| GitHub | `install.yml` | pushes to `main` that touch install files, weekly, and on dispatch | `install-macos` (clean runner); `install-macos-intel`, which builds Intel's Ruby and package and installs them twice, with no browser (P8-11); `release-linux`, then `install-windows`, which installs it in a WSL2 Ubuntu on `windows-2025` (P8-08) |
| GitHub | `data-gate.yml` | every push to `main` | the backstop gate |
| GitHub | `import.yml` | weekly and on dispatch | import parity on Python 3.12 |
| GitHub | `memory.yml` | weekly (arrives with P5-01) | memory integration against the pinned Hindsight image |
| GitHub | `release.yml` | `v*` tags, and on dispatch | `build` per platform (macOS arm64 on `macos-15`, macOS x86_64 on `macos-15-intel`, Linux x86_64 on `ubuntu-22.04`, Linux arm64 on `ubuntu-22.04-arm`): `script/release build` with mise's precompiled Ruby, or on Intel the one `script/release-ruby` has just built, then a smoke of the unpacked tarball with `CC=/nonexistent` to `/up` 200. `assets`, read-only: `SIZES.json` and `SHA256SUMS`. `sign`, read-only and alone with the owner's key: `SHA256SUMS.sig` (B-18), once every version already tagged is led to that key (P8-21). `publish`, on a tag only and the one job that may write, with no checkout and no third-party action: it verifies the checksums, the papers of passage and the signature, and makes the GitHub Release, a draft until every asset is up. mise is pinned by version. A dispatch builds, smokes, writes the checksums and sizes and tries the signing, and publishes nothing. `test/static/release_workflow_test.rb` holds its shape, and runs its signing step |

**The gem audit's ignore list** is `config/bundler-audit.yml`. An advisory is on it only with the reason
beside it and an open issue that removes it, and `bundler_audit_ignore_test` keeps both. It is empty: the one it held,
CVE-2026-159134 in `pdf-reader` (#209), left with the patched release, 2.18.0. An advisory with a patch is answered by
the bump, never by the list. `bin/bundler-audit check --update` asks for the advisories up to three times. If the network does
not come back, a copy whose last advisory is under seven days old serves, and the log says so; an older one, one that is
not whole (a clone whose checkout stopped halfway), or none, is red with an exit of its own, 2 (`test/cli/bundler_audit_test.rb`).

`install.yml` runs `script/install` with `BRAIN_INSTALL_NO_OPEN=1` and expects `/up` healthy. Only then does
`script/evidence/install-wizard` bring Playwright, run the installer again, and take the link it hands the browser through
the whole setup ([`live-testing.md`](live-testing.md) §7), and then an extension from the installed command to the records it leaves (P7-07b). Each job keeps the log, the pictures and the video as its artifact.

`bin/ci` runs the same steps locally, in the same order ([`workflow.md`](workflow.md) §5), minus the ones the job
container has no business with: the dev setup, and the owner-data gate, which has its own workflow because it needs
the private term list.

## 9. Flaky tests

- Never retry to green, and never add `sleep`. Wait on DOM state (Capybara's waiting matchers) or on a job's
  completion.
- **Wait for the fact you assert.** What a test waits for and what it asserts next are the same fact. A lock that is free
  is not a process that is gone, and content on screen is not a frame that has loaded: five CI rounds between 2026-12-19
  and 2026-12-28 went to waits on the fact next door (#431).
- **A new or changed test that waits runs five times before the push**: one that starts, signals or waits for a process, or
  waits on a page. That file only, five times in a row, each with another seed, and one failure in five is a failure. It
  finds a race before CI does; it is never a way to get to green. Everything else a lane runs, it runs once, and A-20 wins
  wherever the two disagree. A Mac does not show every race of a busy Linux, so the rule above is also read, by the builder
  and by the reviewer.
- **Reproduce before you file.** An issue for a red test names the command, the seed and the clock that make it red.
  A red seen once and not reproduced is reported with what was tried, not filed as a bug: #189 was filed from a log
  line read as a full disk and closed as no defect, while #195 was reproduced by the clock alone and fixed in a day.
- A flaky test is a bug. Fix the root cause in the same PR that sees it, or open an issue and quarantine it, with the
  issue link in a skip message. A quarantined test blocks the phase's closing report until it is fixed.
- **A frame's content shows before its load event.** Turbo writes a frame's new content a repaint or two before
  `turbo:frame-load`, and a controller that acts on that event (the /ask panel's moves the focus and scrolls) acts
  after Capybara already sees the content (#338).
  - The panel took the focus from Renomear's autofocused title, so the end of a title typed at once went into the
    question box. That was the product's bug, and the panel now leaves an autofocused field alone.
  - A step on panel content that has just loaded raced the scroll. A click right after Sessões could also land on the
    new conversation's recent list, which shows the same session.
  - `AskTest#loading_the_panel` waits for the load event: a listener added after the controller's sets a mark on the
    dialog. Wait the same way before acting on any frame whose controller works on `turbo:frame-load`.

## 10. The extension matrix (P4-14, spec/11 §11)

Each official extension's suite (`test/extensions/<name>/`) runs with **every official extension on**, with **each of
its hard dependencies off** (it stays off with it, as turning a dependency off turns its dependents off, and nothing
breaks), and with **each `enhances` on and off** — N-07, R17, N-10.

- **By hand:** `script/extension-matrix` (plain Ruby, no Rails boot, no shell line — the same command on macOS, Linux
  and Windows/WSL2). It prints one line per configuration — extension, configuration, suite, result, time — and a
  summary; a line that says `skipped` is an extension with no suite folder yet (`google`, `brain2_import` today), said
  and never silent. `script/extension-matrix auto <base>` runs only what the change can touch (the extensions whose
  files changed, everyone that uses their contracts, and, for a changed contract snapshot under
  `test/snapshots/extension_contracts/`, its users' suites, named on their own lines).
- **A red line means** the suite failed in that configuration: the line names the extension, the configuration and
  the suite, the run prints the failure's tail under it, the summary counts it red, and the whole run exits 1. Nothing
  is retried, waited longer for, or continued (#104). Fix the suite or the extension; never the runner.
- **A plan with nothing to run** is green when it was chosen (`auto`: nothing changed that the matrix covers), and
  red when it is the whole matrix: an empty registry, or suites that moved, is never a green gate; the run says which.
- **How a configuration reaches the suite:** the runner hands each child run `BRAIN_MATRIX_OFF` (the names held off,
  empty for every one on), and a hook in `test_helper` enables the rest in every test's setup with the raw
  `update!` the suites themselves use — the suites' own setups still win, and a run without the variable is exactly as
  it was. A test that asserts an off state pins it (`extensions(:processes).turn_off`), the way seven of the
  extensions' tests now do.
- **In CI:** the step `Tests: Extension matrix` of `bin/ci` (`config/ci.rb`, the composite action, and the macOS job
  after the merge). The whole matrix takes about 16 s here and 12 s in CI's image, so every job runs all of it; the
  `auto` mode is ready for the day it outgrows the job. Linux is Forgejo's `test`/`test-main` container, macOS is
  `ci-macos.yml`. Windows (WSL2) waits for a machine to run it on — Q-44 — and nothing else waits.
