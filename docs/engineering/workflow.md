# Development workflow

The short version is in [`AGENTS.md`](../../AGENTS.md). This file is the long version, task by task.

## 1. Pick up a task

1. Take the next open task in the current phase (`docs/plan/phases/phase-N-*.md`). The roadmap
   ([`docs/plan/roadmap.md`](../plan/roadmap.md)) says which phases may run in parallel.
2. Read, in this order:
   - the rulings the task cites (`docs/product/decisions.md`);
   - the spec section;
   - the ADRs it touches;
   - the Brain 2 reference it ports (`docs/reference/v2/`);
   - the comparable code in the reference apps ([`sota.md`](sota.md)).
3. Write the plan into the PR description draft before coding: the business flow, files to touch, migrations, the
   test strategy (which presences, which boundaries), and the evidence you will capture.
4. If something is ambiguous, check `docs/plan/QUESTIONS.md`. If the question is new, add it there with the options and
   a recommendation, and continue on the recommended default. Never block on a question, and never reopen a ruling.

## 2. Worktree and branch

```bash
git fetch origin
git worktree add .worktrees/p2-07-review-queue -b p2-07-review-queue origin/main
cd .worktrees/p2-07-review-queue
bin/setup                       # bundle, db:prepare, demo data, hooks
bin/rails tailwindcss:build     # app/assets/builds is per checkout
bin/rails test                  # green before you start
```

- One workstream is one branch and one worktree. Name the branch after the task (`p2-07-review-queue`).
- `.worktrees/` is git-ignored.
- Remove the worktree after the merge: `git worktree remove .worktrees/p2-07-review-queue`.

## 3. Commits

- Small, each green. The subject is imperative and in English: `Add the review queue query`.
- The trailers are provenance:
  - `Task: P2-07`, the plan task the commit implements;
  - `Trivial: <reason>`, for anything outside a plan task (a typo, a dependency bump).
- **Docs ride with behaviour.** A PR that changes behaviour (`app/`, `lib/`, `config/`, `db/`) updates the spec section
  it implements or ticks the task's acceptance checklist in its phase file. The `pre-push` hook checks this for the
  pushed range, and CI checks it for the PR.
- **Hooks** live in `script/hooks/`. `bin/setup` installs them through `git config core.hooksPath script/hooks`.

  | Hook | Checks |
  |---|---|
  | `pre-commit` | owner-data gate on the staged diff; no secrets (gitleaks, staged mode) |
  | `commit-msg` | a `Task:` or `Trivial:` trailer |
  | `pre-push` | owner-data gate on the pushed range; the docs-coupling check; `bin/rubocop` on changed files |

  Never `--no-verify` and never `--force`. A blocked hook is a bug to fix, in the change or in the hook (with a PR).

## 4. The owner-data gate (A-07)

The repository is public, and every example uses the fictional bakery. `script/data-gate` is the port of Brain 2's
`upstream scan`. It refuses a diff that contains any of the following:

- e-mail addresses outside `example.com` / `example.org` / `*.test`;
- personal paths (`/Users/<name>`, `/home/<name>`);
- tokens and keys (handed to gitleaks);
- phone, CPF, CNPJ and IP shapes;
- the **private term list**: names, companies, domains and channels that must never appear. It is read from the
  environment (`BRAIN_PRIVATE_TERMS_FILE` locally, a repository secret in CI) and **never committed**.
- images or videos outside `docs/mockups/` and `test/fixtures/files/` that were not produced by the evidence runner.

A refusal names the rule, the file and the line, **never the matched value**.

| Run | Covers |
|---|---|
| `script/data-gate` | the staged or pushed diff |
| `script/data-gate --all` | the whole tree (CI runs both) |

Passing the gate does not replace reading your own diff.

## 5. Before opening the PR

1. `bin/ci`, the whole gate, as CI runs it (`config/ci.rb`):
   - `bin/setup --skip-server`;
   - `script/check_agents_docs`;
   - `bin/rubocop`;
   - `bin/bundler-audit check --update`;
   - `bin/importmap audit`;
   - `bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error`;
   - `bin/gitleaks-audit`;
   - `script/data-gate --all`;
   - `actionlint`, `zizmor .`;
   - `bin/rails test`;
   - `PARALLEL_WORKERS=1 bin/rails test:system`;
   - `RAILS_ENV=test bin/rails db:seed:replant` (the demo seeds still load).
2. **Review your own diff**, as a reviewer would. Findings are `file:line`, the harm and the minimal fix. Fix the
   blockers and review again. Check especially:
   - one writer;
   - presence and gates;
   - undo;
   - provenance;
   - outbound;
   - escaping of agent text;
   - keys versus controls;
   - copy (PT-BR, no command strings);
   - owner data.
3. **Live evidence** ([`live-testing.md`](live-testing.md)), for anything a person sees or does.

## 6. The pull request

- **Title:** `P2-07 Review queue: one anatomy for questions, proposals and gates`.
- **Body**, in this order:
  1. **Summary**: what changes for the owner, in two or three sentences.
  2. **Task and rulings**: `Task: P2-07` · rulings `E-09, D-08` · Jira card key, if the owner created one.
  3. **Change guide**: the files in reading order, and why each changed.
  4. **Reference**: the reference-app files that shaped it, if any.
  5. **Verification**: the commands you ran and their **real output**, with the test counts, never "tests pass".
  6. **UI evidence**: a table of before and after screenshots, desktop and mobile, light and dark, plus the video
     ([`live-testing.md`](live-testing.md)).
  7. **Risks and undo**: what could go wrong, and how the owner undoes it.
  8. **Outbound**: say so if the PR adds a flow of the owner's data to a third party (STYLE, "Talking to the outside
     world").
- Related tasks delivered together ride one PR.

## 7. Review and merge (M-04)

The owner's ruling: "If Bugbot approves, then merge. If Bugbot is out of credits, merge on CI. Don't need to wait for
my approval."

1. CI runs on every push: the test matrix, the system tests, the data gate, the clean-install jobs when install files
   change ([`testing.md`](testing.md) §8).
2. **Cursor Bugbot** reviews the PR's **current head**.
   - Wait until that review exists on that head.
   - A skipped check, a review of an older commit, or a dead watcher is **not** the review.
3. Weigh each finding:
   - fix what holds (new commit, new head, new review);
   - answer what doesn't, in the thread, with the reason.
4. **Merge** with a squash merge, keeping the trailers in the body, when Bugbot has no open blocking finding on the
   current head **and** CI is green.
5. **If Bugbot is out of credits** (its check says so), merge on green CI, and write "Bugbot sem créditos; merge com
   CI verde (M-04)" in the PR.
6. The owner's approval is not needed. The owner can still revert any merge.

## 8. After the merge

- Tick the task in its phase file, if the PR didn't already.
- If the task finishes a phase, write the phase report (`docs/reports/phase-N.md`):
  - what shipped;
  - the measurements taken;
  - the open questions;
  - the evidence links;
  - the Jira summary the owner can paste.
- Remove the worktree.

## 9. Releases

- Versions are `3.MINOR.PATCH`. The changelog (`CHANGELOG.md`) opens every version with **one sentence for
  non-technical readers**, which becomes the Novidades entry (B-15), followed by the technical notes.
- `script/release <version>` checks that `main` is green, tags the version and lets the release workflow build the
  per-platform artifacts and publish the GitHub Release the app's update check reads ([`../spec/08-install-and-operations.md`](../spec/08-install-and-operations.md) §5).

## 10. Working with the owner

- The owner reads the PR's Summary and the evidence. Write those for him, in plain words.
- Escalate (stop, explain in five lines or fewer, propose two paths) only when:
  - a ruling conflicts with another ruling;
  - following a rule produces a clearly wrong result;
  - a change would touch the owner's real data or a running Brain.
