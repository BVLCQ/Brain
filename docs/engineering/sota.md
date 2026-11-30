# Reference apps (state of the art)

Use these codebases as the reference for clear, well-structured code and architecture that sticks to Rails' core
values, and for Hotwire, Stimulus, Turbo Frames and Turbo Streams done the state-of-the-art way. The people who build
them are the bar for our pull requests.

| App | What it is | Local clone |
|---|---|---|
| **Fizzy** | kanban boards, cards, comments; Hotwire-heavy, keyboard-complete | `~/Github/oss/fizzy` |
| **Once Campfire** | group chat; Action Cable, uploads, first-run setup | `~/Github/oss/once-campfire` |
| **Writebook** | books and pages; reading, editing, publishing, demo content | `~/Github/oss/writebook` |

If a clone is missing:

```bash
mkdir -p ~/Github/oss && cd ~/Github/oss
git clone https://github.com/basecamp/fizzy.git
git clone https://github.com/basecamp/once-campfire.git
git clone https://github.com/basecamp/writebook.git
```

Pull them before a big piece of work (`git -C ~/Github/oss/fizzy pull`). They move. Fizzy's own `AGENTS.md` and
`STYLE.md` are the source of this repository's [`STYLE.md`](../../STYLE.md).

## How to use them

1. Before building a non-trivial feature, find the comparable feature in the table below and read its code: model,
   controller, views, Stimulus controller, tests.
2. Match its shape. If Brain needs something different, say why in the PR.
3. Cite what shaped the approach in the PR body ("pattern: fizzy `app/javascript/controllers/hotkey_controller.js`").
4. The three apps run Rails edge (`8.2.0.alpha` in their lock files). Brain runs 8.1 stable
   ([`stack.md`](stack.md)). Before you port a pattern, check that every Rails API it calls exists in 8.1. If one does
   not, write the 8.1 equivalent and say so in the PR.

## Brain feature → where to look

Every path below was checked against the clones on 2026-11-30.

| Brain feature | Reference | Files |
|---|---|---|
| Keys press visible controls (E-02) | Fizzy | `app/javascript/controllers/hotkey_controller.js` |
| List and board navigation, j/k, off on mobile | Fizzy | `app/javascript/controllers/navigable_list_controller.js` (`static get shouldLoad() { return !isMobile() }`) |
| Jump menu (⌘K) | Fizzy | `app/javascript/controllers/bar_controller.js` |
| Dialogs | Fizzy | `dialog_controller.js`, `dialog_manager_controller.js` |
| People and project pickers | Fizzy | `combobox_controller.js` |
| Board drag and drop | Fizzy | `drag_and_drop_controller.js` |
| Light, dark and auto theme | Fizzy | `theme_controller.js` |
| Times in the machine's zone | Fizzy | `local_time_controller.js` |
| Drop zone for files (E-16) | Once Campfire | `app/javascript/controllers/drop_target_controller.js`, `upload_preview_controller.js` |
| Reader (Original · Resumo, E-17) | Writebook | `reading_progress_controller.js`, `toc_view_controller.js`, its reading views |
| Autosave of long text (profile, notes) | Writebook | `autosave_controller.js` |
| Close and reopen as a resource | Fizzy | `app/models/card/closeable.rb`, `resource :closure` in `config/routes.rb` |
| Event history (`track_event`) | Fizzy | `app/models/concerns/eventable.rb` (`track_event(action, creator: Current.user, …, **particulars)`), `app/models/event.rb` |
| Search on SQLite (FTS5) | Fizzy | `app/models/search.rb`, `app/models/search/`, `config/search.rb`, `rails-active_search` |
| First run (one owner, setup) | Once Campfire, Writebook | `app/models/first_run.rb` in both |
| Demo data | Writebook | `app/models/demo_content.rb` |
| JSON API next to HTML | Fizzy | its `docs/api/` and the jbuilder views beside the HTML ones |
| Local CI | Fizzy, Once Campfire | `bin/ci` + `config/ci.rb` |
| Docs that cannot drift | Fizzy | `script/check_agents_docs` (CLAUDE.md imports resolve; literal values in docs match their source) |
| Secrets audit | Fizzy | `bin/gitleaks-audit` |
| Tests without the network | Fizzy | `test/test_helper.rb` (WebMock, VCR, `parallelize`, `fixtures :all`) |
| System tests | Fizzy | `test/application_system_test_case.rb`: window size through a Chrome argument (`--window-size=1200,800`), a Capybara 3.40 reset workaround for recent Chrome, a Trusted Types violations helper |

## Patterns to port, and how Brain differs

**Port as is**

- vanilla Rails, with concerns per capability;
- REST resources for state changes;
- shallow `_later` / `_now` jobs;
- the hotkey and navigable-list approach to keyboard support;
- fixtures plus parallel tests, with serial system tests (`PARALLEL_WORKERS=1` in Fizzy's `config/ci.rb`);
- `bin/ci` as the one gate;
- docs pins checked in CI;
- a gitleaks secrets audit;
- `FirstRun` for the first owner;
- demo content as code.

**Brain differs, on purpose**

| Reference apps | Brain | Why |
|---|---|---|
| Plain CSS per component | Tailwind v4 + daisyUI 5, Brain 2's tokens as themes | the owner's request; the discipline stays (tokens, closed scale, no unused selectors) |
| Multi-user, multi-account, hosted | one user, one machine, loopback only | B-01, B-02 |
| Deployed with Kamal | installed with one command, updated from the app icon | B-03, B-08 |
| Separate MCP server project (Fizzy) | MCP inside the app, dispatching to the same controllers | F-01, [ADR-0002](../adr/0002-the-json-api-is-the-command-layer.md) |
| UUIDv7 keys (Fizzy) | integer keys plus human codes (`TASK-0146`) | codes are part of the product and must match Brain 2 (C-04) |
| Lexxy rich text | minimal Markdown, escaped (agent text is untrusted) | U13 |
