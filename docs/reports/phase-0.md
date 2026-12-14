# Phase 0 report — Foundations and proofs

Date: 2026-12-12 · Task: P0-08 · Plan: [`phases/phase-0-foundations.md`](../plan/phases/phase-0-foundations.md)

PR numbers: the first six tasks merged on GitHub, and the repository's Forgejo copy numbers its PRs again from 1, so
this report writes **GH#n** for GitHub and **FJ#n** for Forgejo.

## 1. Verdict

Phase 0 is done, with two named exceptions. Every proof it asked for is in a report, with numbers, and Phase 1 can
start. Brain now builds, reviews and merges on the owner's Forgejo: three PRs (FJ#8, FJ#128, FJ#129) went through the
Hermes reviewer and the merge check unattended.

**Exit criterion 2 is only partly met** (§3): the evidence upload was ported to Forgejo and run live with a throwaway
file, but no PR has carried real screenshots and a video yet. Phase 1 has no UI, so nothing waits on it, and the first
UI PR (Phase 2) is its real test; it is tracked as F-11. **Exit criterion 8 is partly met by design**, and the phase file
allows that if the report names what blocks the move (§6).

Not everything in P0-09 is met. **The mirror to GitHub is off, and the preview runs on loopback only:** every merge
to `main` now deploys it by itself (§6), but it is not on the tailnet. Each has a named blocker (§6), and the phase file
says P0-09 never blocks Phase 1. Two blockers were platform behaviour I found by running it for real, Q-24 and Q-25,
which the owner answered (B and A, §11). On 2026-12-12 he also answered Q-26 (A), and the rewrite it asked for is done;
the public intake is on, with the GitHub App registered.

## 2. What shipped

| Task | What | PRs |
|---|---|---|
| P0-01 | Rails 8.1.4.1 / Ruby 4.0.10 skeleton, daisyUI 5.8.3, `bin/ci`, the hardened owner-data gate, fail-closed git hooks | GH#1 |
| P0-02 | Isolated Playwright evidence capture and upload | GH#6; the upload moved to Forgejo in FJ#128 |
| P0-03 | The Brain 2 oracle: generator, dumper, determinism test, import CI. Pinned at `cedf8dd` (Q-08), 67 event types | GH#7, GH#13 |
| P0-04 | Install spike and ADR-0008 | GH#8 |
| P0-05 | Hindsight 1.3, LM Studio `bge-m3`, keyword-search language, recorded fixtures | GH#9 |
| P0-06 | `/mcp`, `bin/brain`, the agents matrix | GH#10 |
| P0-07 | The Google connector map, [`google-connector.md`](google-connector.md) | FJ#129 (a first try, FJ#9, was rejected and closed) |
| P0-08 | This report | this PR |
| P0-09 | The rulings and ADR-0009 (GH#14); the Rails stack family and the preview contract (GH#15); the platform's own side, in Factory (the `ci-ruby` image: Factory #120, open, F-1); then Brain's side: CI, data gate, mirror, intake, deps, `/release` (FJ#8); evidence upload, templates, 118 plan issues and the review fixes (FJ#128) | GH#14, GH#15, FJ#8, FJ#128 |

## 3. Exit criteria

| # | Criterion | Status | Evidence |
|---|---|---|---|
| 1 | `bin/ci` green locally and in CI; the gate refuses a planted term; `main` requires the gate and CI; Bugbot reviews | **met, with Bugbot replaced** | §4. Forgejo requires `CI / test`, `Data Gate / data-gate` and `Hermes / review`. The Hermes reviewer replaces Bugbot (M-04, A-11); turning Bugbot off on GitHub is an owner item |
| 2 | The evidence runner captures and uploads screenshots and a video | **partly** | Capture and the before/after table came with GH#6. The upload was ported to Forgejo attachments and run live with one throwaway file. No PR has carried real screenshots yet: the first UI PR (Phase 2) is the first real use |
| 3 | The oracle dumps canonical JSON for the demo and generated instances covering all 67 event types | **met** | GH#7, GH#13; `test/import/oracle/BRAIN2_COMMIT` is `cedf8dd`; `Import / import-parity` runs on Forgejo |
| 4 | The install spike has numbers per platform and its ADR is written | **met** | [`install-spike.md`](install-spike.md), ADR-0008 |
| 5 | Hindsight verified at a pinned digest; `bge-m3` served with no window; the search language chosen | **met** | [`hindsight.md`](hindsight.md) |
| 6 | At least two agents call a Brain MCP tool; each agent's unattended restriction known | **met** | [`agents-matrix.md`](agents-matrix.md): Claude Code and Hermes, both interactive and unattended |
| 7 | Each agent's Google connector mapped, interactively and unattended | **met** | [`google-connector.md`](google-connector.md): one agent has a connector |
| 8 | Brain runs on the pipeline, or the report names what blocks the move | **partly, named** | §6 |

## 4. Acceptance output

`bin/ci` on a fresh worktree of `main` plus this PR:

```
✅ Setup passed in 5.12s
✅ Docs: agent instructions passed in 0.38s
✅ Style: Ruby passed in 1.05s
✅ Security: Gem audit passed in 1.53s
✅ Security: Importmap audit passed in 2.24s
✅ Security: Brakeman audit passed in 1.96s
✅ Security: Gitleaks audit passed in 1.52s
✅ Security: Owner-data gate passed in 51.31s
✅ Security: Actions lint passed in 0.28s
✅ Security: Actions audit passed in 0.17s
✅ Tests: Rails passed in 10.15s
✅ Tests: System passed in 4.62s
✅ Tests: Seeds passed in 1.03s
Signoff: All systems go. Ready for merge.
✅ Continuous Integration passed in 1m21.38s
125 runs, 1803 assertions, 0 failures, 0 errors, 0 skips      (unit suite, UTC)
1 runs, 2 assertions, 0 failures, 0 errors, 0 skips          (system test, headless Chromium)
```

**CI is real** (FJ#8, comment "CI proof for Brain"). A planted test that fails only where `CI=true` turned
`CI / test (pull_request)` red (97 runs, 1,650 assertions, 1 failure; 41,027 bytes of job log, peak 521% CPU). The
merge API refused with `HTTP 405 … Not all required status checks successful`. Its revert turned it green (96 runs,
1,649 assertions, 0 failures, in UTC and again in `Etc/GMT+3`; 42,339 bytes; peak 818% of the job container).

**The gate holds.** The Forgejo data gate cannot run on its own PR (`pull_request_target` runs `main`'s copy), so a
throwaway branch carried the same workflow on `push` with the real term list. A clean tree passed. A commit that
planted only the canary turned it red, and its log said `private term list: at least one term appears in range — no
file or line`: neither the term nor the file. The branch is deleted. After the merge, the real context
`Data Gate / data-gate (pull_request_target)` ran on FJ#128 and FJ#129 and passed, and is now required. The local gate
also refused a commit of mine for a private place name, naming the file and line and never the term.

**Review and merge.** The Hermes reviewer judged every head. FJ#8: REJECT on the first head (a public GitHub issue
could plant a marker and silence the intake; zizmor's online audits dropped), APPROVE WITH NITS on the second, merged.
FJ#128: REJECT (the evidence script lost the port and scheme of `origin`), the platform's fixer repaired it, a scoped
verification approved, merged. FJ#129: merged after its review. FJ#9, my first P0-07 PR, was rejected for claims that
went further than the probes; the fixer's attempt was refused (a guarded line), and the PR stopped (§8).

**Plan issues.** `script/plan-issues` opened **118** issues (FJ#10 to FJ#127), one per open plan task, with the
options table and the `phase-N` label; a second run opened none.

## 5. Numbers from the proofs

| Proof | Result |
|---|---|
| Install (P0-04) | Precompiled Ruby 4.0.10 through `mise`: 24.3 s and 38.6 MB on macOS arm64, 6.4 s on Ubuntu arm64, no compiler. Twelve gems have C extensions and no precompiled platform gem (`puma`, `bootsnap`, `msgpack`, `nio4r`…), so a gem-compiling install is out. Cold install to `/up`: about 68 s on macOS, 10 to 14 s on Ubuntu. Targets: install command to the wizard's first screen in 3 minutes or less; to a working first day in 12 minutes or less |
| Memory (P0-05) | Hindsight 1.3.0 pinned by digest; recall 19.9 to 37.8 ms; `llmster` installs in 38 s with no prompt (3.5 GB), `bge-m3` is 634.55 MB; the `portuguese` search language beats `simple` (7 of 13 keyword hits against 5 of 13, no English or Spanish regression) |
| Agents (P0-06) | `mcp` gem 1.12.0 at `/mcp`. Internal dispatch adds 0.1 to 0.4 ms in process and about 1 ms over loopback; the cold stdlib CLI answers in 55 ms (p50). Claude Code and Hermes pass the unattended restriction with no bypass flag; Cursor stays interactive-only; Codex is not installed |
| Google (P0-07) | One agent (Claude Code) has a connector. Busy time works by a rule; the private event mark does not exist (the description carries it); a Drive file's content cannot be replaced in place; a binary cannot be sent; the agent once wrote an HTML export at half size and the connector stored it |

## 6. P0-09: the "Done when", item by item

| Item | Status | What is true |
|---|---|---|
| CI is real | **met** | §4 |
| The gate holds | **partly** | The Forgejo gate went red on a canary (§4). The mirror's refusal of a range with a canary is proven by `test/cli/mirror_test.rb` (a planted term pushes nothing), **not** by a Forgejo dry run: the mirror is off (Q-24, Q-25), and a canary on `main` is exactly what must never exist. The canary never reached GitHub: nothing did |
| The platform guards hold | **not exercised** | **There is no second reviewer to exercise:** the platform retired that route (R11, R29; `bin/merge-check` says "no second reviewer; protected-path PRs merge on green CI and Reviewer approval"). Two Brain PRs that touch `script/data-gate` (#135, #137) each got one Reviewer verdict, with its gate checklist ("no CI step, check, hook … weakened or bypassed"), and merged. The phase file's item names a guard the platform no longer has. A red `test-main` blocking the next merge was not tried (it would need a red `main`). **Observed instead:** a stopped lane (FJ#9, and Factory #120) is **not** sent to the owner. Its comment says "Nothing is queued and the owner is not asked", which is the opposite of the item |
| Review and merge work | **partly** | The reviewer posts a verdict and a status, and the merge check merges. Since 2026-12-12 the `hermes` user writes the owner's GitHub no-reply identity (F-13), the 28 commits that carried the platform address were rewritten (Q-26; 59 SHAs changed, because every later commit changes with them), and Brain's default merge style is rebase. Factory #153 (merged 2026-12-12) makes the merge check send Brain's `merge_style: rebase`, so the PR's commits land as they are. **Open:** the owner's own `merge` command in the platform still sends a merge commit (a platform follow-up), and "the same SHAs on GitHub `main`" is proved only by the mirror's first push |
| GitHub's jobs ran | **not met** | Nothing is mirrored. GitHub `main` is 32 commits behind Forgejo |
| Intake works | **partly** | The GitHub App is registered as "Brain (BVLCQ)" ("Brain" is taken) and installed only on `BVLCQ/Brain` (Q-02); its ID and key are Forgejo secrets, `INTAKE_ENABLED` is `on`, and a dispatched run went green on `90a5e52`. **Open:** a demo-text GitHub issue copied into Forgejo, and the comment after its fix reaches the mirror, which needs the mirror on |
| The preview deploys | **partly** | Factory #124 turned `deploy: on` for Brain, with `tailnet: false`. Its first deploy of `bb79cb87` failed (`App brain does not exist`: the platform had no Dokku app for Brain); `bin/bootstrap --only dokku`, the runbook's way, created it, bound to loopback; `bin/deployer deploy brain bb79cb871fea…` then ended `brain bb79cb87: live` in the deployer log, and `curl http://127.0.0.1:8105/release` returns `bb79cb871fea0e19bbd83473e69d4c20df4d65cf`, `/up` 200. **A merge deploys it by itself:** the next three merges (#135, #136, #137) each ended `live` in the deployer log with no manual step (`383bfc5b`, `3c92f564`, `7247040c`), and `/release` returns `7247040c0dd7144c96df8a3fe2196b5fc7748ff9`, the head of `main` after #137. **Not met:** "over the tailnet" (the reviewer refused it: Brain's HTML routes have no sign-in until Q-09 and P2-02, and the owner has not said so), and a planted bad build leaving the old release serving (the platform's self-tests cover it; not run for Brain). A failed SHA is not retried: the first one needed `bin/deployer deploy brain <sha>` |
| The docs agree | **met** | `bin/ci` and `script/check_agents_docs` are green; AGENTS.md, workflow.md, live-testing.md, stack.md and MASTER-PROMPT.md no longer describe a GitHub transition. What still says "Bugbot" is history: decisions, the roadmap's owner checkpoints and the Jira cards |

Also done in P0-09: Brain's Forgejo repository with the full history; the runner; the labels (`hold`, `needs-owner`,
`from-github`, `phase-0` to `phase-10`, and the platform's); branch protection on `main`; the private term list as a
secret; `CI_IMAGE` naming the `ci-ruby` image by digest; `/release` and the `BRAIN_DATA_DIR` database paths; the
evidence ports 3201/3202; the issue and PR templates; `actionlint` and `zizmor` over both workflow folders; a static
test that refuses a tailnet name, a private-network address or the registry host in a tracked file.

## 7. ADRs

- **ADR-0008** Packaging and distribution (P0-04).
- **ADR-0009** Delivery through the local pipeline (P0-09, written before the build). It now holds: it took effect
  when FJ#8 merged.
- **ADR-0007** gained "Proved in P0-07" (append-only).
- No ADR was needed for what the proofs showed; the plan changes in §9 are in the spec and phase files.

## 8. What went wrong, so the next phase does not repeat it

1. **FJ#9 overclaimed.** My first P0-07 PR said restricted mode ran for every write when it had run for some. The
   reviewer was right on both blockers. Closing the gap meant running the missing probes, and one of them overturned
   an answer I had already written: busy time. The rule for every report from here: a ✓ names the run that showed it.
2. **I broke the platform's Rails CI, and repaired it.** To get Chromium into the job image I re-pushed the same tag
   (`ci-ruby:4.0.10-24.23.0`), and Forgejo dropped the old manifest. Factory's own `ci-rails` job pins that old digest in
   its `RUBY_CI_IMAGE` variable, so it could no longer start. I pointed the variable at the new image (a strict superset
   of the old one) and re-ran Factory #120's CI: `ci-rails` is green again (11 s). **Lesson:** never overwrite a tag a
   pinned digest might come from; push a new tag. The Dockerfile change that explains the image is Factory #120, which
   the platform stopped because a Dockerfile is a protected path (F-1).
3. **The fixer cannot touch a guarded line, and a stopped PR goes nowhere.** FJ#9 and Factory #120 both ended
   "stopped" with the owner not asked. For FJ#9 I opened a replacement PR myself. This is a platform item (F-6).
4. **A script I tested only with its URL set by hand had a bug in its default.** `script/evidence/upload` and
   `script/plan-issues` dropped the port and scheme of `origin`. The reviewer found it. Tests of a script that reads the
   environment must also run with the environment empty.
5. **My own claim about the gate was wrong, and checking it found a real hole.** I wrote, in a draft of Q-25, that the
   mirror's gate refuses Forgejo's merge identity. I ran the gate over a range with those merge commits before
   publishing the claim: it answers "clean". The identity `hermes@noreply.<the tailnet host>` names the owner's network,
   the tailnet's name is not on the private term list yet, and the gate has no allow-list of commit identities. Nothing
   leaked, because the mirror is off, but with it on the name would have gone public. The fix is Q-25 plus F-10.

## 9. Plan changes the proofs forced

- [`phase-6-doors.md`](../plan/phases/phase-6-doors.md): P6-01 reads a connector's tool **inputs**, not its name, and
  compares every Drive write with its payload; P6-02 reads busy time by the keys that are present; P6-03 and P6-04 send
  the Markdown export to Drive as a Doc and keep the HTML export local or in a Drive for desktop folder.
- [`spec/06-doors.md`](../spec/06-doors.md) §4: the Drive replace path P0-07 recorded.
- [`testing.md`](../engineering/testing.md) §8 describes the real workflows and records zizmor's online audits as an
  accepted exception (F-3).
- [`workflow.md`](../engineering/workflow.md) lost its GitHub transition section; AGENTS.md and MASTER-PROMPT.md say
  where the work lives.

## 10. Defaults used (no owner answer needed to continue)

| Question | Default in force |
|---|---|
| Q-24 who holds the mirror's deploy key | was A with the mirror **off**; answered B on 2026-12-12 (§11). The platform's gated mirror shipped the same day (F-12). Q-26 is answered and done; the mirror is still off until F-12's tags are decided and the owner's steps of F-4 are done |
| Q-25 which identity Forgejo's merge writes | was none, the mirror off; answered A on 2026-12-12 (§11). The identity step is done (F-13), and the merge check merges Brain by rebase (F-7, Factory #153) |
| Q-02 the GitHub App | was: the intake off. Registered on 2026-12-12 as "Brain (BVLCQ)", and the intake is on (§6, F-5) |
| Q-09 how the preview signs in | A (`BRAIN_PREVIEW=1` signs the demo owner in); **answered A** by the owner on 2026-12-12. P2-02 builds it |

## 11. New questions

- **Q-24** Who holds the mirror's deploy key? **Answered B** (2026-12-12): the host deployer pushes after running the
  gate in a container with no network, so the key never enters Forgejo.
- **Q-25** Which identity does Forgejo's merge write on `main`? **Answered A** (2026-12-12): the platform sets that
  user's address to the GitHub no-reply identity the owner's commits carry, and merges Brain by rebase. The gate does
  not refuse the present identity (§8, item 5).
- **Q-26** What happens to the commits already on `main` that carry that identity? **Answered A** (2026-12-12) and
  done the same day, on the owner's instruction: Forgejo's `main` moved from `624b9d4` to `90a5e52` with the same trees,
  messages and dates; the 59 changed SHAs are in [`q26-sha-map.txt`](q26-sha-map.txt). SHAs this report cites from
  before that day are the old ones.

## 12. Open follow-ups

| # | Item | Owner |
|---|---|---|
| F-1 | **Done.** Factory #120 (the Dockerfile behind the `ci-ruby` image) merged on 2026-12-12, and Brain's `CI_IMAGE` names the image it builds | — |
| F-2 | Put the preview on the tailnet (`tailnet: true` in `apps.yml`) only after Brain has a sign-in (Q-09, P2-02) and the owner says so. Also: `bin/backup` fails as a whole when a sqlite app has no running web container (the reviewer's nit on Factory #124); Brain's container runs now, so watch it | platform, owner |
| F-3 | zizmor's online audits (impostor commits, known-vulnerable actions): a GitHub job with a token, once the mirror runs | builder, after F-4 |
| F-4 | Turn the mirror on, once F-12's tags are decided (F-7, F-13 and Q-26 are done): add the host's deploy key on GitHub, set `mirror` and `mirror_gate` for Brain in the platform's `apps.yml`, protect GitHub `main` so only that key pushes. Then drop Brain's `mirror.yml`, `script/mirror` with its tests (`test/cli/mirror_test.rb` and the mirror cases of `test/static/ci_hardening_test.rb`) and the `MIRROR_*` settings, fix the "Remotes" bullet of AGENTS.md (F-8), the `mirror.yml` row of `docs/engineering/testing.md` (line 145), the `mirror.yml` row of the data-gate table in `docs/engineering/workflow.md` (line 145, to be replaced by the deployer's gate run), a dated line in ADR-0009's addendum that the deployer is the one publisher (§ "only Brain's gated `mirror.yml` ever publishes" stays as history, ADRs being append-only) and the phase file's step 2 bullet for `mirror.yml`, which still says the workflow pushes with the deploy key | owner, then platform, then builder |
| F-5 | **Done** (2026-12-12): the App "Brain (BVLCQ)" is registered and installed on `BVLCQ/Brain` only, and `INTAKE_ENABLED` is `on` (§6) | — |
| F-6 | Platform guards: make a stalled or stopped lane reach the owner. The owner's answer on the gate (2026-12-12): **a change to `script/data-gate` does not wait for him.** It merges on green CI and the Reviewer's approval, like any other; the mirror runs GitHub `main`'s copy of the gate before the commit's own, so a weakened gate cannot publish by itself | platform |
| F-7 | Rebase merges for Brain (Q-25 A), with the owner's ok (2026-12-12). **Done for the merge check:** Brain's default merge style is `rebase`, and `bin/merge-check` sends each app's `merge_style` (Factory #153, merged). The owner's `merge` command in `bin/pipeline` still sends a merge commit | platform |
| F-8 | **Done** in this PR, with the owner's consent (2026-12-12): the "Upload" bullet of AGENTS.md is re-wrapped. The "Remotes" bullet is F-4's | — |
| F-9 | **Done** (2026-12-12): the two stale `dependabot/*` branches are deleted from GitHub; `main` is its only branch | — |
| F-10 | **Done** (2026-12-14): `script/data-gate` refuses any author or committer e-mail other than the owner's GitHub no-reply or a fictional domain, even one a remote-tracking ref already carries. Proved on the real history, the gate run the way the mirror runs it: the pre-rewrite `main` with the tailnet's name taken off the term list is refused on the e-mail rule alone (exit 4; the gate before F-10: exit 0), and today's `main` is clean | — |
| F-12 | The gated mirror in the platform's deployer. **Done for `main` on 2026-12-12** (platform PRs #130 and #148): the deployer runs Brain's `script/data-gate` on the exact range in a container with no network and the term file read-only, GitHub `main`'s copy of the gate first and the commit's own second, and pushes only on a clean result, never forced, for Rails apps only. **Still open: the version tags** (`mirror_tags` is refused until the deployer pushes tags), which the install URL and the releases need. Brain's entry keeps `mirror: null` until F-4 | platform |
| F-13 | **Done** (2026-12-12, the owner's ok): the `hermes` user's address is the owner's GitHub no-reply identity, and public. It writes every app's merges, not only Brain's | — |
| F-11 | Exit criterion 2: capture and upload real screenshots and a video on a PR. It happens with the first UI PR in Phase 2 (P2-01 has the style guide to capture) | builder |

## 13. The owner's next steps

Done on 2026-12-12: Q-26 (A, and the rewrite), Factory #120, the GitHub App (Q-02), Bugbot off, the tailnet's name in
the private term list (and both secrets), Q-09 (A), F-6, F-8, F-9 and F-13. Drive's Trash stays as it is (the owner:
it does not matter). What is left:

1. **J-09:** keep "a Drive file is updated in place" for exports, or relax it. Without a change, the Markdown export
   goes to Drive as a Doc and the HTML export stays local (or in a Drive for desktop folder).
2. **The tags (F-12):** whether the platform's deployer should push Brain's `v*` tags. The install URL and the releases
   need them; until then the mirror carries `main` only.
3. **Turning the mirror on (F-4):** add the host's deploy key on GitHub, then Brain's `mirror` and `mirror_gate` in the
   platform's `apps.yml`.

## 14. Next phase: the first three tasks

Phase 1 ([`phase-1-domain.md`](../plan/phases/phase-1-domain.md)):

1. **P1-01** History, presence and errors: `Current`, the `Event` model and `Eventable`, the immutability triggers.
2. **P1-02** Codes and legacy IDs.
3. **P1-03** People, identity and settings models.

## 15. Jira summary (to paste)

**Phase 0 — Foundations and proofs: done, with two exceptions: exit criterion 2 (real screenshots and a video uploaded
on a PR, F-11) and exit criterion 8 (the GitHub mirror, the public issue intake and the preview on the tailnet).** The
repository, `bin/ci` and the owner-data gate exist (green: 125 unit tests, 1,803 assertions, plus a headless-Chromium
system test). The Brain 2 oracle dumps all 67 event types. The install spike chose a precompiled-Ruby tarball
(ADR-0008): about 68 s on macOS and 10 to 14 s on Ubuntu to a running app. Hindsight 1.3 and the local `bge-m3`
embeddings are verified; Portuguese keyword search is chosen. Claude Code and Hermes both call Brain's MCP tools and
pass the unattended restriction. Claude Code's Google connector can create, change and delete calendar events and read
busy time, write Docs with suggestions, and upload text to Drive, but cannot set a private event mark, replace a Drive
file in place, or send a binary. Brain now builds, reviews and merges on the owner's Forgejo: three PRs went through the
AI reviewer and merge check, and 118 plan issues are open. **Still open:** the mirror waits on the tags of the gated
mirror (F-12) and the host's deploy key on GitHub; the intake is on, and its end-to-end
proof waits on the mirror; the preview deploys every merge on loopback and waits on the sign-in (P2-02, Q-09 A) and the
owner's word to reach the tailnet; criterion 2 only the first UI PR in Phase 2 can prove. **Next:** Phase 1, starting with P1-01 History, presence and errors.
