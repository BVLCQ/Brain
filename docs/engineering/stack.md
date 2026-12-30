# Stack

Every choice below has a reason, and most are Rails' own defaults. P0-01 pins the exact versions in `mise.toml`,
`Gemfile.lock` and `vendor/`. This file records them, and `script/check_agents_docs` checks that what is written here
matches those files.

## Runtime and framework

| Piece | Choice | Why |
|---|---|---|
| Ruby | **the latest stable**: 4.0.10 on 2026-11-30 (ruby-lang.org), pinned in `mise.toml` and `.ruby-version` | the owner's ruling (A-10); Fizzy and Once Campfire run 4.0.10 too; one runtime for every platform through mise |
| Rails | **the latest stable**: 8.1.4.1 on 2026-11-30 (rubygems.org), omakase | the owner's rulings (A-01, A-10). Fizzy tracks edge (8.2.0.alpha); Brain stays on stable, because end users install it |
| Web server | Puma, with **Solid Queue as a Puma plugin** (`plugin :solid_queue`), in development too: `bin/dev` sets `SOLID_QUEUE_IN_PUMA=1`, and development has its own queue database (issue #280) | one process (B-09); no separate worker unit |
| Database | SQLite through `sqlite3` ≥ 2.x, WAL mode; four files: primary, queue, cache, cable | the truth is in the database (C-01); zero services to install |
| Jobs, cache, pub/sub | Solid Queue, Solid Cache, Solid Cable | Rails 8 defaults; no Redis |
| Recurring work | `config/recurring.yml` (Solid Queue) | one schedule, no OS units (G-05) |
| Files | Active Storage, Disk service, under the data directory | [ADR-0006](../adr/0006-originals-in-active-storage.md) |
| Search | `rails-active_search` with its SQLite adapter (FTS5) | what Fizzy uses. 0.1.0, pinned in the `Gemfile`; the FTS5 tokenizer folds accents (`unicode61 remove_diacritics 2`, verified by P1-12, spec/02 §5) |
| JSON | jbuilder | the command layer's envelope ([ADR-0002](../adr/0002-the-json-api-is-the-command-layer.md)) |
| MCP | the `mcp` gem (the official Ruby SDK), Streamable HTTP, stateless, mounted at `/mcp` | inside the app, same controllers (F-01). The package verification read 1.12.0; P0-06 re-checks the version and the transport |
| Secrets | Active Record encryption; keys in the instance's credentials | [ADR-0004](../adr/0004-secrets-with-rails-encryption.md) |
| Proxy | none (Puma straight on loopback) | single user, local. Thruster adds nothing without TLS or remote clients. Revisit only if measurements say so |

## Frontend

| Piece | Choice | Why |
|---|---|---|
| HTML | ERB, Turbo Drive, Frames and Streams | Hotwire is the Rails way (B-02) |
| JS | Stimulus through importmap, **no build, no Node in the app** | B-02; the reference apps do the same |
| Assets | Propshaft | Rails 8 default |
| CSS | **Tailwind v4** through `tailwindcss-rails` (the `tailwindcss-ruby` standalone binary) | the owner's request for this plan; no Node |
| Components | **daisyUI 5**, vendored as `vendor/daisyui/daisyui.mjs` + `daisyui-theme.mjs`, pinned | a component vocabulary without a JS framework ([`ui-style.md`](../design/ui-style.md)) |
| Icons | **Heroicons** (MIT), outline 24, vendored in `app/assets/images/icons/`, only the icons used; chosen in P2-01 | offline; no icon font; the same family as Tailwind, and its outline style matches Brain 2's thin line icons ([`ui-style.md`](../design/ui-style.md) §9) |
| Fonts | the system stack | offline; Brain 2's choice |

## Memory and containers

| Piece | Choice | Why |
|---|---|---|
| Memory engine | Hindsight 1.3.x, image pinned by digest | the owner's ruling (H-01, H-03) |
| Container runtime | OrbStack on macOS; Docker Engine on Linux and WSL2 | the owner prefers OrbStack; installed by the setup wizard (B-04) |
| Local embeddings | LM Studio's headless runtime (`llmster`) on loopback, serving `bge-m3`; installed and wired by the wizard | the owner's choice (Q-03): multilingual (pt, en, es), while Hindsight's default model is English-only |

## Development and test

| Piece | Choice | Why |
|---|---|---|
| Unit, integration and system tests | Minitest + fixtures; Capybara + Selenium, headless Chrome | Rails built-ins, the same tools the reference apps use |
| Network in tests | WebMock (no real connections) + VCR (recorded provider responses) | what Fizzy uses |
| Accessibility | axe-core (MPL-2.0), the copy bundled in Deque's `axe-core-api` gem (`:test` group, `require: false`); only its `axe.min.js` is used, injected by system tests (`test/support/axe_assertions.rb`) | E-19 |
| Live evidence | Playwright (Node), in a **separate, pinned toolchain** under `script/evidence/` | dev-only; never a dependency of the app or of `bin/ci` ([`live-testing.md`](live-testing.md)) |
| Lint and security | `rubocop-rails-omakase`, Brakeman, bundler-audit, `bin/importmap audit`, gitleaks | the reference apps' `config/ci.rb` steps |
| Workflow lint | actionlint, zizmor, over `.forgejo/workflows/` and `.github/workflows/` | Once Campfire's `config/ci.rb` steps |
| Local CI | `bin/ci` + `config/ci.rb` (Rails 8.1) | the same steps locally and on Brain's Forgejo runner ([`testing.md`](testing.md) §8, A-12) |
| Runtime manager | mise (`mise.toml`) | one tool for Ruby on every platform; the owner's choice for installs (setup answer, Q1) |

## Versions the reference apps run (for calibration, not for copying)

These were read from Fizzy's `Gemfile.lock` on 2026-11-30:

| Gem | Version |
|---|---|
| rails | 8.2.0.alpha (edge) |
| puma | 8.1.2 |
| solid_queue | 1.7.2 |
| solid_cache | 1.0.10 |
| solid_cable | 4.1.0 |
| sqlite3 | 2.10.2 |
| turbo-rails | 2.0.23 |
| stimulus-rails | 1.3.4 |
| importmap-rails | 2.2.3 |
| propshaft | 1.3.2 |
| jbuilder | 2.15.1 |
| rails-active_search | 0.1.0 |
| webmock | 3.26.4 |
| vcr | 6.4.0 |
| selenium-webdriver | 4.50.0 |
| capybara | 3.40.0 |
| rubocop-rails-omakase | 1.1.0 |
| brakeman | 8.1.0 |
| bundler-audit | 0.9.3 |

Fizzy does not use the `mcp` gem; its MCP server is a separate project. None of the three reference apps uses
Tailwind or daisyUI: they write plain CSS per component. Brain uses Tailwind + daisyUI by the owner's request, and
keeps the reference apps' discipline with it: tokens, components and nothing unused.

## Version policy (A-10)

Brain runs the latest stable Ruby and Rails, pinned to exact versions. Previews, betas and release candidates are
never used.

- **When you start a phase**, check ruby-lang.org ("The current stable version is …") and rubygems.org for a newer
  stable Ruby or Rails. If there is one, its upgrade PR comes before the phase's first task.
- **Patch and security releases** land as soon as they ship. The weekly `deps.yml` job files one dependency issue,
  which ships as its own scope. A Ruby patch is a bump in `mise.toml` and `.ruby-version`, and in
  `RECIPES_COMMIT` of `script/release-ruby`, to a commit whose recipes know that Ruby (an Intel Mac's, P8-11).
  **Moving `RECIPES_COMMIT` alone reaches no Mac that has Brain already**: the installer keeps a Ruby in place by its
  version. If the change can wait, ship it with the next Ruby patch. If it cannot (a hole in the OpenSSL inside), give the
  folder in `unpack_own_ruby` (`script/install`) a new name in the same PR, `ruby/<pin>-2/`, and say in the version's notes
  that an Intel Mac has to run the installer again, since an update brings no Ruby.
- **A new Ruby minor** (Ruby ships one every December) lands once every native gem Brain ships has a precompiled
  build for it on each install platform. Until then, installing would need a compiler, which B-03 forbids. On
  2026-11-30, for example, `sqlite3` 2.10.2 has native builds only for Ruby `>= 3.2, < 4.1.dev`, while Ruby
  4.1.0-preview1 is already out.
- **A new Rails minor** lands when it is released as stable.
- **Each Rails upgrade re-checks the `BrowsableDisk` storage service**
  (`lib/active_storage/service/browsable_disk_service.rb`), which overrides Active Storage's private
  `DiskService#folder_for` to store originals by year and month (P1-22, ADR-0006 Amendment §5). Its path test in
  `test/models/original/browsable_test.rb` must stay green.
- **Each upgrade is one PR**, with `bin/ci` green. A Ruby upgrade also needs the install jobs green on every platform
  ([`testing.md`](testing.md) §8). The PR updates the tables in this file.

## Pinned at P0-01

These are filled in by P0-01 and kept current by every upgrade PR:

| Pin | Version | Source of truth |
|---|---|---|
| Ruby | 4.0.10 | `mise.toml` |
| Rails | 8.1.4.1 | `Gemfile.lock` |
| Tailwind (tailwindcss-ruby) | 4.3.5 | `Gemfile.lock` |
| daisyUI | 5.8.3 | `vendor/daisyui/` header |
| Heroicons | 2.2.0 | `app/assets/images/icons/README.md` |
| axe-core-api (system tests; bundles axe-core of the same version) | 4.14.0 | `Gemfile.lock` |
| mcp gem | 1.13.1 | `Gemfile.lock` |
| Hindsight image | — | `config/brain/hindsight/compose.yaml` (digest) |
| Playwright (evidence) | — | `script/evidence/package-lock.json` |
| Chrome for system tests | — | CI image |
