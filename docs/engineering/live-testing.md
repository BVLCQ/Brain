# Live browser testing (Playwright)

Offline tests prove that the code does what the tests say. Live evidence proves to a human that the app does what
the PR says. Every PR that changes what a person sees or does carries screenshots (and a video for multi-step flows),
captured **locally** from the bakery demo. **A-17 reduces this for the current phase**: the evidence is captured once,
after the review approves, by a lighter agent, and §5 says what each PR needs.

## 1. Toolchain

- Playwright runs in its **own pinned toolchain** under `script/evidence/`. It is never a dependency of the app,
  of `bin/dev` or of `bin/ci`.
  - `script/evidence/mise.toml` pins Node for that directory only. The app's `mise.toml` stays Ruby-only.
  - `script/evidence/package.json` and `package-lock.json` pin `playwright`.
  - Browsers install into `~/.local/share/brain-evidence/browsers` (`PLAYWRIGHT_BROWSERS_PATH`), outside the
    repository.
- Install once per machine: `script/evidence/setup`. It runs `npm ci` and `npx playwright install chromium`.
- `capture` reads a scenario, drives Chromium and writes the evidence. `upload` attaches files to the PR's draft
  evidence release.

## 2. Servers

Evidence is served from the PR's own worktree (**head**). Since A-17 there is no "before" capture, so the base server
below is optional, for when a comparison is wanted:

```bash
lsof -nP -iTCP:3001 -iTCP:3002 -sTCP:LISTEN     # check first
git worktree add .worktrees/base origin/main
(cd .worktrees/base && bin/setup --skip-server && bin/rails demo:reset && SOLID_QUEUE_IN_PUMA=1 bin/rails server -p 3001)
(cd .worktrees/p2-07-review-queue && bin/rails db:prepare && bin/rails demo:reset && SOLID_QUEUE_IN_PUMA=1 bin/rails server -p 3002)
```

- If 3001 or 3002 is taken by something you did not start, **leave it alone** and use free adjacent ports
  (3201/3202).
- Never use port 3000 (the main development server), 8790 (the owner's installed Brain), 8787 (Brain 2), 8105 (the
  AI-Builder platform's deployed Brain) or 1234 (LM Studio).
- Never serve a second server from the main checkout. Always serve from worktrees, so the pid files and databases
  stay separate.
- Stop exactly the servers you started when you are done.
- Development's jobs go to Solid Queue, in the checkout's own `storage/development_queue.sqlite3` (issue #280). A
  plain `bin/rails server` only enqueues them. When the flow needs its jobs to run, start Solid Queue with
  `bin/rails solid_queue:start` beside a plain `bin/rails server`.
- `demo:reset` replaces the SQLite file. Start the server after the reset; a server that stays up keeps the old
  file, and a leftover record from an earlier run still answers (#333).

## 3. Signing in

Brain is single-user, and the owner session normally comes from the app icon's one-time code. In development and
test only, `GET /dev/session` signs in as the demo owner. A static test checks that the route does not exist in
production. Scenarios start with `{ "goto": "/dev/session" }`.

## 4. Scenarios

A scenario is a JSON file in `test/evidence/` (committed, so evidence is reproducible). `capture` defaults `themes` to
light and dark: set `"themes": ["light"]` unless the PR changes colours or the theme (A-17), and set `"video"` only for a
multi-step flow.

```json
{
  "name": "review-queue",
  "viewports": ["desktop", "mobile"],
  "themes": ["light"],
  "video": true,
  "steps": [
    { "goto": "/dev/session" },
    { "goto": "/revisao" },
    { "expect_text": "Revisão" },
    { "screenshot": "revisao" },
    { "press": "j" },
    { "hold": "Shift", "screenshot": "revisao-atalhos" },
    { "click": "role=button[name='Aceitar']" },
    { "expect_text": "Proposta aceita" },
    { "expect_url": "/revisao" },
    { "screenshot": "revisao-aceita" }
  ]
}
```

```bash
script/evidence/capture test/evidence/review-queue.json --base http://127.0.0.1:3001 --head http://127.0.0.1:3002
```

The built-in viewports are:

| Name | Size |
|---|---|
| `desktop` | 1440×900 |
| `mobile` | 390×844, touch, keys off |
| `tablet` | 1024×768, keys on (an iPad in landscape, whose Safari sends a Macintosh user agent); for flows that change between 900 and 1279 px |

`"video": true` records the flow at the scenario's first viewport; a list (`"video": ["mobile", "desktop"]`) records it
at each of those viewports, in the first theme.

| Step | Does |
|---|---|
| `goto` | navigate, and wait for Turbo to settle |
| `sign_in` | become the owner and end on the page named: through `/dev/session`, or, with `--link FILE`, by the launcher's one-time link in that file, which must lead there by itself (one pass, one `sign_in`; the file is deleted as it is read, and its code is written nowhere) |
| `click` | click a Playwright locator (prefer `role=` locators with the visible PT-BR name) |
| `press` | press a key, for keyboard flows (desktop only; ignored on mobile) |
| `hold` | hold a key while taking a screenshot (Shift keycaps) |
| `fill` | type into a field |
| `choose` | give a file field, which may be a hidden one, the files of `files`, by their whole paths |
| `expect_text` | assert visible text |
| `expect_url` | assert the path |
| `screenshot` | take a full-page screenshot, named after the step; a transition on its way is shown at its end |
| `wait_for` | wait for a selector or a live job's final state |

- Output goes to `tmp/evidence/<name>/` as `{before|after}-{viewport}-{theme}-{shot}.png`, `flow-after-{viewport}.webm`
  and `report.json`, with every assertion and its result.
- A failed assertion exits non-zero. Evidence of a broken flow is not evidence.

## 5. What to capture

| Change | Minimum |
|---|---|
| any UI change (A-17) | after only, once the review approves: desktop (1440×900) light plus mobile (390×844), for each screen the PR changes |
| colours or the theme change | also the dark theme at desktop |
| a multi-step flow (drag, undo, a gate dialog sequence) | the flow's video at desktop, plus screenshots of each state: empty, filled, error, done; a single-step change needs no recording |
| a fix round | recapture only the screens the round changed |
| no UI at all | a terminal transcript (the real command output) in Verification |
| keyboard behaviour | a `hold: Shift` screenshot, and the same flow driven by keys only |
| a live job | the job running, failed (with "tentar de novo"), and done (servers started with `SOLID_QUEUE_IN_PUMA=1`, or the run stays queued) |
| agent-facing changes (API, CLI, MCP) | the activity drawer entry the agent's action produced, plus the real CLI or MCP output in Verification |
| doors | the gate screen with the exact payload, against the fake servers; never a real Google or GitHub account in evidence |

**Never capture** real accounts, tokens, the Agentes token screen with a real token, or anything outside the demo.
Evidence is attached to a private Forgejo PR, but treat it as public: a screenshot can travel.

## 6. Upload and the PR body

```bash
script/evidence/upload 123 tmp/evidence/review-queue/*.png tmp/evidence/review-queue/*.webm
```

- The files are **attachments on the Forgejo PR**, sent through Forgejo's API. The API and the repository come from
  `origin`, and the token from `FORGEJO_TOKEN` or `git credential`, so no host is written in the script. Forgejo is
  private and sign-in only.
- Running it again adds to the same PR, replacing files with the same name.
- File names may use letters, digits, `.`, `-` and `_`.
- It prints the Markdown for the PR body. The **UI evidence** section has this shape:

```markdown
| Tela | Depois |
|---|---|
| Revisão · desktop · claro | ![](https://example.test/evidence/pr-123/after-desktop-light-revisao.png) |
| Revisão · mobile · claro | … |

(A "Antes" column and a dark row appear only when a comparison or a colour change calls for them, A-17.)

Vídeo: [flow-after-desktop.webm](https://example.test/evidence/pr-123/flow-after-desktop.webm)
```

## 7. Install acceptance (B-06, A-06)

The same runner drives the **setup wizard** after a clean install:

- **In CI**, `install.yml` runs `script/install` in a clean container or runner and waits for `/up`. Then
  `script/evidence/install-wizard` brings the browser and installs again, this time letting the installer open it: a
  stand-in for the system's opener takes the link, which opens `test/evidence/install-wizard.json` (Boas-vindas, then each
  step to Início). An installed Brain has no `/dev/session`, so the link is the only way in, as it is for a person.
  - Then it stops Brain and calls the address the installed window starts it by (spec/08 §3), through the system: `/up` must answer again.
  - Then `install-wizard extension` makes an extension with the installed command, previews it, installs it on Instaladas, uses it and removes it, and
    again after Brain stops and starts (P7-07b): `test/evidence/install-extension*.json`, each signed in by a link of the launcher's or of the preview's.
  - A walk waits for a `data-` attribute or an id, never for a sentence of a page whose change does not start the jobs: `test/static/install_walk_test.rb`
    holds, on every PR, that each name a walk presses is in a view.
  - The jobs upload the log, the pictures and the video. On the mirror anyone can read them, so
    `install-wizard logs` first looks in every file for a sign-in code, a session or the instance's key, however it is written
    (`script/evidence/leaks`), and keeps nothing if one is there. It cannot read what a picture or the video shows.
  - It installs for real, into the standard folders, so it refuses to run outside CI.
- **For a human acceptance run** on a second machine (user 2, A-06), the owner installs exactly as a newcomer would.
  The video and step timings go into `docs/reports/install-<platform>-<date>.md`, with demo data only.

## 8. Troubleshooting

| Symptom | Fix |
|---|---|
| pages render unstyled | `bin/rails tailwindcss:build` in that worktree |
| "not found" for demo records | `bin/rails demo:reset` in that worktree |
| port busy | `lsof -nP -iTCP:<port> -sTCP:LISTEN`; use another port; never kill what you didn't start |
| a flaky step | wait on state (`wait_for`), never on time |
| watching the run | `--headed --slow-mo 250` |

## 9. Four variations before a UI change (A-14)

> **Since P-01 (owner, 2026-12-15), screens are chosen in the clickable prototype,
> [`../prototipo/`](../prototipo/README.md)**, 4–5 versions per screen, on fake data. A UI task builds the version
> picked there. The four-variation round below applies only to a surface the prototype does not have yet: add it to
> the prototype as a new screen (or a new round of an existing one) instead of posting screenshots.

Every task that changes a surface a person sees gets four variations on its issue, **before any code**. That is a
gate. In a scope, produce every task's variations in one pass, before any of them is built. The exception: a page
ported from mockup direction A already carries the owner's pick (E-08); its issue cites E-08 instead
([ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md) §4).

- **What varies is stance, not pixels:** density, emphasis, layout, or the route a variant implies. The copy and the
  labels are the same in all four. A variant that renames a label is rejected.
- **The baseline:** for a ported page, direction A of the [mockups](../mockups/README.md) is one of the four.
- **How:** standalone HTML that links the app's real compiled CSS and uses only classes the app already renders,
  with demo data. Screenshots at desktop 1440×900 and mobile 390×844, light theme, made by the evidence runner. Look
  at every image before attaching it; captions come from the pixels, never from the file name.
- **On the issue:** the four images, a short comparison table and the recommendation.
- **Then** the task waits for the owner's letter (`awaits-choice`); silence is never a pick. Only the variant he
  picks is built. Other tasks in the scope go on meanwhile.
