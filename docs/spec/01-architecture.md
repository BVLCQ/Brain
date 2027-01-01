# 01 — Architecture

Each choice below is labelled with how it was decided:

- **ruled**: an owner decision, cited by ID from [`decisions.md`](../product/decisions.md);
- **ADR**: an interpretation, recorded in [`docs/adr/`](../adr/);
- **technical**: the builder's own choice. Change it when a Phase 0 proof says so, and record why.

## 1. Shape

```
the owner's machine
┌────────────────────────────────────────────────────────────────────────────┐
│  browser ──HTTP (loopback)──┐                                              │
│  brain CLI ──HTTP + token───┤                                              │
│  coding agent ──MCP─────────┤                                              │
│                             ▼                                              │
│  ┌───────────────────────────────────────────────────────────────┐        │
│  │ Brain (Rails 8.1) — ONE process: Puma + Solid Queue (plugin)  │        │
│  │  controllers (HTML + JSON = the command layer)                │        │
│  │  /mcp (mcp gem) ──internal Rack request──► same controllers   │        │
│  │  models (Active Record, concerns, POROs) ── Event history     │        │
│  │  jobs (shallow) · Turbo Streams over Solid Cable              │        │
│  │  Outbound (the only egress) ── egress log                     │        │
│  └──────┬───────────────┬───────────────────┬────────────────────┘        │
│         ▼               ▼                   ▼                              │
│   SQLite (truth)   Active Storage      Hindsight (container, loopback)     │
│   + queue/cache/   (originals, disk)   memory bank + knowledge bank        │
│   cable DBs                                                                │
└────────────────────────────────────────────────────────────────────────────┘
         │ only through Outbound, per door, logged
         ▼
   LLM, embedding and decider providers (if consented) · extension hosts (if consented)
   (never Google: the agent reaches it with its own connector, one door run at a time; ADR-0007)
```

- **One user, one machine, one process** (B-01, B-02, B-09). The app binds `127.0.0.1` on port 8790 (B-10), and one
  login service keeps it running.
- **Offline works.** Without the internet, everything except LLM steps, doors, update checks and hosted providers keeps
  working.
- **A Core plus extensions** (N-01, [`11`](11-extensions.md)). Official extensions are Rails engines in the same
  process; declarative extensions are interpreted by the Core. Extensions add no process.
- **OS-agnostic** (N-10). Everything here works on macOS, Linux and Windows (Windows through WSL2, Q-11).

## 2. Stack

The summary is below. Versions and the reasons for each choice are in
[`docs/engineering/stack.md`](../engineering/stack.md).

| Layer | Choice | Status |
|---|---|---|
| Language and framework | the latest stable Ruby and Rails (today Ruby 4.0 and Rails 8.1), pinned to exact versions · omakase | ruled (A-01, A-10) |
| UI | ERB + Turbo + Stimulus, Propshaft, importmap, **no JS build** | ruled (B-02) |
| CSS | Tailwind v4 + daisyUI 5, vendored and compiled by `tailwindcss-ruby` | ruled (the owner's request for this package) |
| Database | SQLite in WAL mode: primary + Solid Queue + Solid Cache + Solid Cable | ruled (C-01) |
| Jobs | Solid Queue inside Puma (`plugin :solid_queue`), with recurring tasks | ruled (B-09, G-05) |
| Files | Active Storage, local Disk service | ADR-0006 |
| JSON | jbuilder | technical |
| MCP | the `mcp` gem, Streamable HTTP at `/mcp`, stateless | technical (to prove in P0-06) |
| Memory | Hindsight 1.3 in a container (OrbStack on macOS, Docker Engine on Linux/WSL2) | ruled (H-01, H-03) |
| Secrets | Active Record encryption, keys in per-instance credentials | ADR-0004 |
| Tests | Minitest + fixtures; system tests with Selenium and headless Chrome; Playwright for live evidence (dev only) | technical |

## 3. Code layout

```
app/
  models/                 the domain: Active Record models, concerns (Task::Closeable, Eventable…), POROs
  controllers/            thin; every state change is a resource action with HTML + JSON
  views/                  ERB + Turbo; jbuilder for JSON; views never query
  javascript/controllers/ Stimulus: hotkey, navigable_list, dialog, jump, keycaps, drag_and_drop, live_job, theme…
  jobs/                   shallow: perform calls one model method (`_later` / `_now`)
  mcp/                    the MCP server, tool groups, prompts (skills) — dispatch through the app
extensions/               the official extensions, one Rails engine per folder ([`11`](11-extensions.md))
lib/brain/                launcher, platform helpers, CLI client (also packaged as `bin/brain`)
config/locales/pt-BR.yml  every product string
config/recurring.yml      the routine
script/                   install, release, data gate, evidence (dev tooling)
test/                     models · controllers · integration (API) · cli · mcp · system · import · privacy · static
docs/                     this documentation
```

User data never lives inside the app directory. The data directory is:

| Platform | Data directory |
|---|---|
| macOS | `~/Library/Application Support/Brain/` |
| Linux and WSL2 | `${XDG_DATA_HOME:-~/.local/share}/brain/` |

It contains `storage/` (the four SQLite files, moved there from the folder's root on an install from before issue #218,
[`08`](08-install-and-operations.md) §2 step 4), `files/` (Active Storage: the originals, in `<AAAA>/<MM>/<kind>/`
folders, [ADR-0006](../adr/0006-originals-in-active-storage.md) Amendment; its hidden `.entrada/` is where a file is written before it goes to its place, and keeps a drop's report until the page reads it and the locks of a move under way), `backups/`, `storage-set-aside/` (the copies Saúde's fixes keep before they touch a database, one folder for each run, [`08`](08-install-and-operations.md) §6), `exports/` (default export
folder), `log/`, `master.key` (0600), `credentials.yml.enc`, `extensions/` (the declarative extensions' packages, [`11`](11-extensions.md) §7), `extensions-offered/` (packages he was shown and did not install yet, for an hour, [`11`](11-extensions.md) §9), `extensions-drafts/` (packages his agent is writing, [`11`](11-extensions.md) §10) and `extensions-dev/` (native local extensions, developer mode
only; N-06). Development and test use the repository's own
`storage/` with demo data.

## 4. The write path

```
UI form ─────┐
brain CLI ───┼─► controller action (params, presence, gate) ─► model method ─► one transaction:
MCP tool ────┤    (MCP enters as an internal request)               rows changed + Event recorded (+ Approval)
job ─────────┘                                                      ─► after commit: Turbo broadcast, memory sync,
                                                                       activity line
```

- **One writer (C-06).** Rows change only inside model methods that also record their `Event`
  ([ADR-0001](../adr/0001-active-record-is-the-truth.md)). A static test refuses raw writes outside `app/models/`,
  and SQLite triggers make `events` immutable.
- **Codes.** `TASK-0146`, `GOAL-1`, `PROJ-3.2` and the rest come from an `IdSequence` per prefix, assigned inside
  the transaction. They are never reused, and legacy forms are accepted on input (C-04).
- **Presence travels with the request**, set by authentication and never by input:

  | Entry point | Presence | May |
  |---|---|---|
  | owner's browser session | `owner` | everything; confirming a form **is** the approval |
  | interactive agent or CLI token | `agent` | facts; autonomous changes with evidence; owner acts and doors **only** when relaying the owner with `quote` (D-06) |
  | Auto-sync run token (minted per run, expires) | `unattended` | facts; autonomous changes with evidence; never owner acts, approvals, sends, publications or calendar writes (D-10), except two door actions, each named by an accepted decision: the one its manifest declares unattended (only `focus`'s `remove_closed`, P-11), and the folders `opportunity_drive` makes on Drive under one standing yes the owner gave in person ([ADR-0003](../adr/0003-autonomy-approvals-and-undo.md)'s door row, accepted under P-04; [ADR-0007](../adr/0007-google-through-the-agents-connector.md) §7) |
  | recurring job | `system` | mechanical steps only |

## 5. The command layer

The full spec is [`03-api-cli-mcp.md`](03-api-cli-mcp.md), and the reasoning is
[ADR-0002](../adr/0002-the-json-api-is-the-command-layer.md). In short:

- Every action is a REST resource action that answers HTML and JSON.
- `GET /commands.json` is the catalog.
- The `brain` CLI is an HTTP client of that catalog.
- `/mcp` dispatches tool calls to the same actions through Rack.
- A parity test fails the build if a face misses a command (F-01, M-02).

## 6. Background work

There is one schedule (`config/recurring.yml`) and no OS units besides the login service (G-05, B-09). Its hours are the
machine's (B-14): `config.solid_queue.time_zone` is `Brain::MachineZone.zone`, what `Current.zone` reads, taken once at
boot. Solid Queue never makes up an hour it missed, so a job that must not lose a day looks for it itself, as Auto-sync
and the usage fold do:

| Job | When | Notes |
|---|---|---|
| `AutoSync` | at the times set in Rotina (default: before the first shift), plus "Sincronizar agora" | the unattended routine ([`07`](07-agents-and-pipeline.md) §5) |
| `Memory::Sync` | debounced after writes; inside Auto-sync | the Core, feeding the memory provider that is on (`hindsight`; Q-33); [`05`](05-memory.md) §2 |
| `Repos::Fetch` | inside Auto-sync and on demand | the `git_repos` extension; fetch only (G-04) |
| `Focus::RemoveClosed` | inside Auto-sync (step 4) | the `focus` extension; removes by itself the future, marked blocks of closed tasks, each in the activity drawer with an undo (P-11) |
| `Backup` | weekly, plus on demand | [`06`](06-doors.md) §6 |
| `Run::ExecutionJob` | when a command starts a live job, and on Tentar de novo or Continuar | runs a `Run`'s unfinished steps in order, holding the run's lock ([`04`](04-ui.md) §6, P3-06) |
| `Update::Check` | daily and whenever the app icon is clicked | [`08`](08-install-and-operations.md) §5 |
| `Extension::CatalogJob` | every 5 minutes, reading once a day | the extension catalog's index and its removed list, and turns off what the list names; asks nothing while no package of others is on ([`11`](11-extensions.md) §9) |
| `Harness::DriftCheckJob` | daily | runs Saúde's checks as the system, so each connected agent is read back from its home ([`07`](07-agents-and-pipeline.md) §6) |
| `Search::RepairJob` | daily at 11:00 | puts in the search the records it misses, by Saúde's own fix; no event when there are none ([`02`](02-domain-model.md) §5) |
| `Memory::UsageFold` | daily at 00:15; a missed run at the next start, or at the next look, every 5 minutes | the memory server's usage into Brain's own table, before the server deletes it ([`05`](05-memory.md) §7) |
| `Export::FinishJob` | every 5 minutes | ends an export, or its undo, that a crash or a folder that went away left halfway ([`06`](06-doors.md) §4) |
| `Services::Watch` | every 5 minutes | each extension's services (the memory runtime, [`05`](05-memory.md) §1); starts Brain's own stopped memory server again; otherwise a Health warning |

## 7. Everything that leaves the machine

- `Outbound` is the only code allowed to open a non-loopback connection. One static test fails on `Net::HTTP`,
  `URI.open`, `TCPSocket` or shelling out to `curl` anywhere else. Another runs the suite with WebMock and real
  connections off.
  - The one exception is G-04's fetch: the `git_repos` extension runs `git fetch` in each repository the owner follows,
    and git reaches that repository's own remotes with the owner's own settings and credentials. Brain sends nothing of
    the owner's through it, and it is not in the egress register ([ADR-0019](../adr/0019-the-readings-of-sources.md)
    item 9, whose fallback lists each fetch there).
- Every call names a purpose from a closed list:
  - memory: `memory.server` (Brain's own Hindsight on loopback, or the one other he said yes to), `memory.server_test` (the test of one), `memory.llm`, `memory.embeddings`,
    `memory.reranker`, `memory.decider`, `memory.models_catalog`;
  - doors: none since P-07 dropped `door.github` (the feedback door). There is no Google purpose: Brain never calls Google, and Google door
    runs go through the agent ([ADR-0007](../adr/0007-google-through-the-agents-connector.md));
  - releases: `update.check`, `update.download`;
  - installs: `install.runtime`;
  - extensions: `extensions.catalog` (the catalog and its removed list), `extensions.package` (the files of a package he installs from the catalog), `extensions.repository` (those of one at the Git address he wrote) and `extension.<name>` (an
    extension's own declared `https` hosts, after the owner's typed consent; [`11`](11-extensions.md) §4 and §6, R4).
- The current settings decide whether a purpose is allowed **before** any byte leaves. Loopback destinations
  (Hindsight, LM Studio, a local decider) are classified `local`.
  - `Outbound.request(purpose, url, payload_class:, method:, body:, headers:)` is the one entry point (P1-16). An
    unknown purpose, verb or a URL that is not `http(s)` with a host is a programming error (`ArgumentError`), and
    nothing is written or sent. So is a call made inside a transaction (#125): a rollback would take its row back from
    the register, and a write would hold SQLite's one lock while the host answers. A caller asks first and writes after.
  - With `limit:` (bytes) or `deadline:` (the monotonic clock) the whole exchange is held, whatever the answer (P7-06b, `Outbound::Bounded`): the deadline runs from the question of
    where a given name leads to the last byte, the handshake and the headers included; the lines around a body are counted, 64 KB of them at most between two pieces of it; and the body of an answer that is
    no success is not read, only its code and headers. Either one needs `into:`. A call that gives neither is as before.
  - `Outbound::Destination` judges the URL alone, never a DNS answer (only `extension.<name>` and `extensions.repository` have their name resolved and judged, by `Outbound::Address`, and only once all else let it go): `localhost` and loopback addresses (`127/8`,
    `::1`, and IPv4 written as IPv6) are `local`; every other host is `remote`, a private local network included.
    Plain `http` is allowed only to loopback and private local networks (`10/8`, `172.16/12`, `192.168/16`,
    link-local, `fc00::/7`, `*.local`); anything else needs `https`.
  - `Outbound::Policy` reads the settings afresh on every call. A `local` destination always goes, but for an installer's, a release's, the catalog's, a package's and an extension's own purpose. A `remote` one
    goes only when its setting is on: a memory slot needs memory on and the owner's choice of that slot (the choice is the consent, P-10)
    ([`05`](05-memory.md) §3), the LLM slot only in `full` mode; `memory.models_catalog` reaches only the hosts of the slots that are open.
    `door.github` is gone with the feedback door (P-07). `memory.server` is the Hindsight container on this machine, and reaches another
    host only while the memory is in a server he said yes to, at its exact scheme, host, port and path (P5-14, [`05`](05-memory.md) §1b);
    `memory.server_test` reaches the address he is trying, only while that test runs, this machine included. A call to that server made by a sync or a rebuild
    that he stopped or left behind is refused (`errand_over`). The slots
    behind the server leave each by its own rule. `install.runtime` (P5-01) reaches only the memory runtime's pinned installers' hosts
    (`Memory::Runtime::Installer`), over `https`, never loopback, with no setting: the owner starts the install, and
    each file is checked against its pin before anything runs it. `extensions.catalog` (P7-05) reaches only the catalog's own host, over `https`, or a test
    catalog's on this machine, and only while there is a package it could turn off or let on, or by his own press in the store ([`11`](11-extensions.md) §9).
    `extensions.package` (P7-06) reaches only `github.com`, over `https` on its own port, and only in the owner's voice. `extensions.repository` (P7-06b) reaches the host he wrote, a public name over `https` on its own port, and only while he acts on the page. Every other purpose stays closed until the task that
    builds its flow adds its rule.
  - An extension reaches a host only through `Brain::Extensions.request`, for a purpose its manifest declares in
    `outbound`, or its own when it declares `egress`, and only while it is on ([`11`](11-extensions.md) §4); the bridge hands the call to `Outbound.request`,
    which judges and lists it like any other.
  - The policy is asked before the call, and once more in the write that lists it: a yes of his taken back meanwhile is a write too, and there is one
    at a time, so the call is listed before it, and on its way, or it does not go.
  - A plain `http` call goes through no proxy of the environment's (`http_proxy`): the proxy would read it whole, the key too. One over `https` goes through
    the environment's, which hears the host and the port (`CONNECT`) and then only what is encrypted.
  - A refusal raises `Outbound::Refused` (`door_closed`, F-06) with the reason (`purpose_off`, `https_required`; for an extension's own purpose also `https_alone`, `host_undeclared`, `network_unasked`, `native_unasked` and `private_address`).
- Every call **Brain makes** is logged in the egress register (the memory server's own calls to its providers are not, in any mode; Privacidade explains them once in words, P-18, and what it counts it calls Brain's): when, purpose, host, bytes out, payload class. The content is never
  logged.
  - `EgressEntry` keeps exactly that, plus whether the host was `local` or `remote` and whether the call
    was let go: no path, query, header or body. One the policy refused, or whose name was asked first and led nowhere (an
    extension's own host), is listed as not sent, with zero bytes; Privacidade says what may be behind that. The row is written before the
    request goes, so a call that times out is listed too, and it never changes once written. So "enviado" there means that Brain made the call, or handed
    the request to his agent for a door's run (below), and not that it arrived or was answered, which Privacidade says under the register. An outcome would take a column and a write after the call.
  - The payload class is what the body carries, declared by the caller: `none`, `metadata` (versions, counts, model
    names) or `owner_text` (the owner's own text).
  - A **door run through the agent** is a row of the same register too, written by the runner before the agent starts
    and never by `Outbound` (Brain opens no connection: the connector's traffic belongs to the agent,
    [ADR-0007](../adr/0007-google-through-the-agents-connector.md)): purpose `door.<name>`, no host, the payload's kind
    and digest (never its content), the door, the agent, the tools, the approval and whose yes it was. A run that dies
    before the agent answers is listed all the same — the prompt left the machine — and one refused before the agent
    starts is not, so a row no attempt names is an agent that started and never answered. The runner never starts inside
    a transaction, which would take the row back with it. `door.<name>` is no `Outbound` purpose: no call carries it,
    and no manifest declares it.
  - What an agent asks its own connectors when it reads a source is not in the register, with the owner there or in a round
    ([`07`](07-agents-and-pipeline.md) §5; no round does it before P4-13i): it is the agent's connection, and Brain sees none of it.
  - The register is read on **Privacidade** and, for a connection's doors, on **Conexões › Google** (the newest ten
    door runs), each page bounded with the agent and the approval read at once; and as the catalog command
    `settings.egress` (CLI and MCP), which answers the **100 newest rows, newest first**, never the register whole and
    never the content.
- The privacy suite (`test/privacy/`) and the test helper's guard run the whole suite with real connections off: a
  request answers from a WebMock stub or a VCR cassette, or goes for real only to loopback outside a cassette, and
  every test starts from that rule again. With every door off and memory `none`, no purpose reaches a remote host.
- The **Privacidade** screen shows the policy and the register in plain words (P6-08, the pick B of `cfg-privacidade`; his authorised phones too, while the way is on, which the register does not count, P8-16):
  - *Fica nesta máquina* and *Sai da máquina* list each destination with what goes, who opened it, its hosts and how many calls went in 30
    days. Brain's own calls are read from the policy by `Outbound::Reach`, which asks `refusal_for` about each host the settings name. The
    policy lets a purpose of the Core's reach only those same addresses (`addresses_of`) and names no host itself, so the page and it cannot
    part (`test/models/outbound/policy_test.rb`; the one exception is the address he types himself in the store, said as such). For the hosts
    Brain knows, `test/privacy/destinations_test.rb` compares the two in each memory mode, door state and extension state. A door the agent carries is listed while it is open, by the services its tools reach and with no host; a folder
    his exports or copies go to is on the side its service puts it, when Brain knows the service, and is said to stay only when it is Brain's
    own, where an install puts it. Any other is on neither side: *Não dá para saber se sai*, before both (ADR-0025 item 12).
  - One card says what goes without passing by Brain, and so by no register: the memory server (P-18), what the owner's coding agent sends to
    its own provider and its connector, `git fetch`, and the programs the memory uses.
  - The yeses he gave (doors, memory providers, extensions' hosts, the one that stays), those kept by an extension that is off
    said so, and the extensions with a network of their own are
    listed with the way to the one page that edits each.

## 8. Security (local)

- Bind `127.0.0.1` only. `config.hosts` allows only loopback names, and requests with a foreign `Origin` are
  refused. This blocks DNS rebinding and cross-site calls.
  - A request with no `Origin` (an agent, the CLI) passes. An `Origin` passes only when its host and port are the
    request's own `Host`; the scheme is not compared, because a TLS-terminating proxy hides it.
  - `/up` and `/release` answer any `Host`, because the deploy check reaches them by the container's address.
    Neither shows anything of the owner.
- **Owner session.** The launcher (app icon) mints a one-time code into a 0600 file in the data directory, and
  opens `/session/new?code=…`. The app exchanges the code for a signed, `HttpOnly`, `SameSite=Strict` cookie. A
  process that cannot read the owner's files cannot become the owner. Development has a dev-only sign-in route.
  - The code lives in `<data dir>/launch-code` (`LaunchCode`). Any code offered, right or wrong, consumes the file,
    so a guess gets no second try. A file that others can read is refused.
  - The launcher (`brain open`, `Brain::Launcher::Handoff`) never prints, logs or puts the code on a command line where
    the platform allows it: on macOS the link reaches the browser inside osascript's stdin and Launch Services; under
    WSL2 the opener gets the path of a 0600 page in the data folder that redirects to the link. On Linux it goes on
    `xdg-open`'s command line, because a snap browser cannot read the data folder (spec/08 §3). A code no browser
    redeemed is deleted with its page after 120 seconds ([`08`](08-install-and-operations.md) §3).
  - What comes from that page is cross-site, and a browser sends no `SameSite=Strict` cookie with the redirect after it, not even
    the one just set: the owner would meet the sign-in page. So `/session/new` answers a cross-site arrival (`Sec-Fetch-Site`) with a page
    that opens the same address again, now from Brain, and only then is the code spent.
  - The session is Rails's encrypted cookie session, sent back only when the request changed it (`ChangedSessionStore`,
    #104), kept 400 days from that change (B-19), and it gives the request the presence `owner` (L-02). JSON
    actions also accept an agent's bearer token. A page without either answers 401 with a pointer to the app icon.
  - **Every action is the owner's unless it opens itself to agents** (#213). A bearer token authenticates any JSON
    request, by `.json` or by `Accept`, whatever its scopes, but an action that has not declared an agent face
    (`allow_agent_access`) refuses it before it reads anything. A read answers 403 `forbidden_presence`. A write
    (any verb but `GET` and `HEAD`) meets the CSRF check first, because a token brings no form's authenticity token,
    and that check answers 422 (Rails's `InvalidAuthenticityToken`); where the check is off, as in the test
    environment, the write answers 403 `forbidden_presence` too. So a page with no JSON face, or one added later, never
    runs its queries for an agent. An action opens itself by declaring a command (`command`, P3-01, spec/03 §1): the
    catalog (`/commands`), the command layer's probe (`/command_probes`) and Saúde's checks today. A declared action's
    JSON face takes a verified token in place of the authenticity token, and checks the token's scope and who it
    speaks as before it reads anything (spec/03 §3).
    `test/integration/owner_guard_test.rb` sweeps the route table with every kind of token, with the CSRF check off
    and on, and names each route that sits outside `ApplicationController` (`/up`, `/release`, `/mcp`, `/cable` and
    turbo-rails's), so a new one fails the sweep until it is named.
  - **No Active Storage routes** (#231). Active Storage keeps the originals, but `config.active_storage.draw_routes`
    is off: its controllers sit outside `ApplicationController`, so with its routes drawn a process with neither
    session nor token took the CSRF token from the 401 page, created a blob (`/rails/active_storage/direct_uploads`)
    and wrote its bytes (`/rails/active_storage/disk/:token`). A file reaches the owner only through Baixar
    (`Documents::DownloadsController`), and nothing builds a blob URL. `local_security_test` holds both requests at
    404, and the sweep above fails if any Active Storage route is drawn again.
  - **Open without a session**, because they show nothing of the owner's: `/up`, `/release`, the installable app's
    manifest and service worker (Rails' `Rails::PwaController`, outside `ApplicationController`, answering `GET` only),
    and its offline page `/parado` (Q-12). A browser fetches the manifest without cookies, the service worker fetches
    the offline page the same way, and an installed window with its own cookie store has no session yet. The owner guard
    lists `/parado` as public and names the two PWA routes as outside, so the sweep still covers every other page.
  - **The window's address** (B-19, P8-03b) is a way in from the system, not over HTTP: `brain-` and 12 letters, which any site or program on
    the computer may call. All it does is start this Brain's service ([`08`](08-install-and-operations.md) §3). It carries no
    parameter, gives no session, mints no code and answers nothing, and the program behind it reads none of its arguments. `/parado` names it without a
    session; it is made from the data folder's place, and tells nobody the place. That page's policy lets it frame that
    address and no other.
  - **Cookies ignore ports.** Another server on `127.0.0.1` that the owner opens in the same browser receives the session's cookie with
    his visit, and could use it. The code of any program running as him could already read his files, so this is known and accepted: the
    cookie's name, `HttpOnly` and the `Origin` rule keep pages out, not programs of his own computer.
  - `GET /dev/session` signs in as the demo owner in development and test only. `dev_routes_test` proves the
    production route set has no `/dev` route.
  - **The preview** (Q-09 A). `BRAIN_PREVIEW=1` signs the demo owner in on arrival, and `BRAIN_PREVIEW_HOSTS`
    (comma-separated) adds the preview's own host names. Both are read only when that variable is set. Only the
    preview's environment sets it, never an install, and a run without it has no such switch.
  - **The demo** (P-17). `BRAIN_DEMO=1`, set only by `bin/brain-demo` ([`08`](08-install-and-operations.md) §4), names its cookie
    `_brain_demo_session_` and 12 digits made from its folder's name: cookies ignore ports, so with one name the demo would sign the owner out of
    his Brain, or out of another demo that is open. The browser forgets it 4 hours after its last change, when the demo must have ended. Its launch code
    is in the demo's own folder.
  - **The live updates' socket** (`/cable`, E-13) opens on the owner's session only (`ApplicationCable::Connection`
    reads it as the controllers do). An agent's bearer token, a token in the address, a session the launcher's code
    never opened or no session at all is refused before any stream is subscribed, and only the owner's pages carry
    the stream's signed name. The socket does not pass through `ApplicationController`, so the owner-only guard
    above does not reach it: the connection is its own guard. Its `Origin` answers to the foreign-`Origin` rule at
    the top of this section, which runs first, and then to Action Cable's own check, left on as a second layer: it
    accepts only the page's own origin, scheme included, which the app's own pages have (http on the installed app's
    loopback; https on the preview, whose proxy ends TLS and `assume_ssl` restores it). Every channel is
    Turbo's or keeps its rule: a stream is named and signed by the server, never taken from a param, and the
    signed name is printed only in the owner's pages, never on a JSON or agent face. Brain's one channel
    (`OwnerPagesChannel`) takes from the page the last event it was drawn with, and only compares it: its answer is a
    refresh, or nothing ([`04`](04-ui.md) §7).
  - **What the socket keeps.** A Solid Cable message is rendered owner HTML (a drawer entry, with the event's
    particulars) in `production_cable.sqlite3`, beside the primary database in the data directory. Pages read it
    within a poll (0.1 s). Solid Cable trims the messages older than a minute (`message_retention: 1.minute`) as
    later broadcasts are written, not on a clock, so the last few wait for the next write; none is kept a day. The
    backup snapshots the primary database only ([`06`](06-doors.md) §6), so the cable file is never backed up; the
    rows SQLite frees may linger in the file until it is vacuumed, which is why the data directory as a whole is the
    owner's data (never read, never copied whole).
- **The owner's phone** (N-14; the door is P8-14's and P8-14b's, what the phone sees is P8-18's; [ADR-0035](../adr/0035-brain-from-the-phone.md), proposed). Brain keeps binding `127.0.0.1` only. A phone comes in by a second loopback port of
  its own, port 8840 or the next free one (`Brain::PhonePort`), which answers 404, empty, while no extension gives a way in (`Phone::Way`). What that listener accepted is a phone's, asked of the socket and never of a header.
  - `Phone::Door` answers there, before Rails reads the request. It takes the way's exact `Host` and `Origin`, a short list of headers, no `Authorization`, and only the paths it names: the pairing page
    for anyone, and the assets, the service worker and `/cable` for a device. A page or a command opens itself to a device (`phone_pages`, `phone:`; `Phone::Reach`), and the action asks again. One that says nothing
    answers "Faça no computador" (403) to a device, and 404 to anyone else.
  - A device is let in by the owner at the computer, for a number both screens show (`Device::Pairing`), and by its own cookie, `__Host-brain_phone`, whose digest is looked up on each request. It ends after 30 days without use,
    or at once with Tirar o acesso, which closes its live socket too (`Device::Access`). From then on any page it asks for leads to `/celular/acesso`, which says so and nothing of his, and an open one goes there by itself.
  - A press that comes twice, with the token of the same form, is done once (`Phone::Pressed`): on a phone the network may take the answer of what Brain did.
  - The code is on Configurações › Celular alone, as text and as a QR that Brain draws (`Phone::Qr`, inline, with no service and no gem). That page is `no-store` and out of Turbo's cache, its address never has the code, and what it asks for
    while it waits is a signature that names nothing (P8-16).
  - Every answer there is `no-store`. `/mcp`, agents' tokens and the launcher's code are never answered. A phone is the owner, but not in person: its voice is `phone`, which `Autonomy::Policy` lets act only inside a command that says so, and never through a door nor to approve.
- CSRF is on for every form. Every response sends `frame-ancestors 'none'`, and a strict CSP allows no inline
  script. The importmap's inline tags carry the request's nonce. The policy is written outermost, so public files,
  error pages and refusals carry it too.
  - `style-src` keeps `'unsafe-inline'`: the server draws widths and grid places as `style=` attributes, which no nonce covers, and Turbo's
    progress bar adds a `<style>`. What styles alone could carry away has nowhere to go, since images, fonts and connections are the app's own.
  - Brain's own scripts make HTML of a string only where `test/static/html_sinks_test.rb` names it. Trusted Types are listed, not enforced:
    the test environment alone serves the report-only policy ([`testing.md`](../engineering/testing.md) §5), because Turbo itself writes such
    strings, and a policy that let Turbo's by would let everything by. No policy names an address to report to.
- **How often a token may call** (P10-01a, `Paced`). A token's calls count together over `/mcp` and the commands' JSON face: 1,200 in a
  minute, all at once if it likes, so no agent at work meets it and a loop does. The recall hook has a count of its own, 60 a minute,
  since each may wait for the memory. A call that sends JSON, asks for it or brings a token, by whoever has neither a token Brain knows nor
  the owner's session, is a stranger's: they all share one count of 60, whatever they make up, and a good token is never in it. The app's manifest is not
  either: a browser asks for it at each page, with no cookie. The owner's
  session is never counted, nor is the request a tool makes inside.
  - The refusal is 429 with `Retry-After: 60`, with nothing done or written: `too_many_requests` in the envelope, a JSON-RPC error at `/mcp`, and
    nothing at all from the hook's script, whose prompt goes on. A stranger is refused before Brain parses what they sent (`JsonGuard`), and so is
    anybody at `/mcp`. On the JSON face a token over its count is refused by the controller, after Rails parsed the body.
  - The counts are by the token's digest, in the process's memory: a restart forgets them, and there is no store whose failure could shut an
    agent or the owner out.
- **How heavy a request may be** (P10-01a). Rails parses a JSON body before a controller asks who calls, so `JsonGuard` asks first, and refuses
  with 413 before it is parsed:
  - a token Brain knows, and the owner's session: 64 MiB of JSON (`Brain::Commands::Declaration::BODY_MAX`), at `/mcp` and in `brain mcp` too. A
    command's limit is of characters, one of which takes up to 12 bytes of JSON, so no command may declare a text longer than fits
    (`LONGEST_TEXT`, 5,242,880), and `test/static/declared_sizes_test.rb` holds every one of them to it;
  - a stranger: 64 KiB, of any kind. At `/mcp` nothing of theirs is read;
  - no body passes 1 GB and the 1 MB a form puts round its files (`config/puma.rb`), since Puma writes it to the disk first. The phone's port takes 64 KB.
- **Active Storage opens nothing of what the owner sends in**: it has no analyzer, previewer or variant, so no image or video library is started on
  it. The one thing that opens a file is the reader of a PDF's text, in a process of its own ([ADR-0026](../adr/0026-a-pdf-is-read-in-a-process-of-its-own.md)).
- Agents use bearer **access tokens**. They are minted per connected harness by "Conectar", stored as digests,
  scoped (`read`, `write`, `relay`), revocable and listed under Configurações › Agentes. Auto-sync gets a
  fresh token per run, with presence `unattended`.
- Agent-written text (briefs, summaries, notes, question threads) is untrusted. It is always escaped and never
  rendered as HTML. Entity titles and statuses come from the data.
- What Brain reads and did not write (agents' text, dates and durations typed, a Brain 2 folder, file names, package files, headers)
  ends in a reading or a refusal in words, in a time that grows with its length alone, whatever its bytes are. Generated input holds
  it (`test/**/*_generated_test.rb`, [testing.md](../engineering/testing.md) §2).
- **The log has none of his words.** At production's level it keeps the codes, the dates, the numbers and the closed
  choices, which is what it is read for. A command's param is a text, and filtered, unless its declaration says otherwise:
  another type, an `enum:`, or `code: true` for a record's code, a digest or an hour; and even then only what is shaped as
  one stays (`Brain::Commands::Logged`), so a new command cannot leak by default (`test/static/log_words_test.rb`). The same
  rule reads a page's query, what a job is given and a file's key, of which the folder stays
  (`config/initializers/words_out_of_the_log.rb`). A number of more than six digits stays only under a param declared as a
  number, and what an address says with no `=` goes. A refusal, a request nobody could read, and an error a job or the queue met
  are logged by their class and place, never by their message. **What can still be his there:** a record's own address, a
  person's with the code made of their name; a one-word name that whoever calls gives a param; the message of any other error
  that a page met, which is the program's own; and the detail of a refused update, restore or backup, which may hold a path of
  this computer.

## 9. Configuration

There are no TOML or `.env` files to edit (B-12). Settings are models, edited on Configurações screens and through
the CLI and MCP (`brain settings …`). The settings are:

- profile;
- routine shifts;
- sources;
- memory setup and providers;
- door switches and destinations;
- agents;
- extensions (Configurações › Extensões);
- appearance.

Secrets are `Credential` rows ([ADR-0004](../adr/0004-secrets-with-rails-encryption.md)), never readable back.

## 10. What Brain 2 had that Brain 3 removes

| Brain 2 | Brain 3 | Ruling |
|---|---|---|
| JSONL ledger as truth, fold, projections | Active Record truth plus an `events` history | C-01, ADR-0001 |
| vault folders (`RAW/ PROCESSED/ FRESH/ PLANNING/…`) | database plus Active Storage originals; Markdown exports | C-02 |
| two-way Markdown (harvest of `todo.md`, `goals.md`, record `status:`) | UI and keyboard | C-03 |
| TUI | web screens and keys | E-07 |
| single-file panel, "retrato" mode, bridge `serve.py`, command console | the live app, activity drawer | E-10, E-18 |
| `./brain` CLI as the contract for everything | `brain` CLI as a client of the JSON API (agents and power users) | F-02 |
| launchd/cron units (nightly, update, watchdog, idle, decider) | recurring jobs in one process | B-09 |
| `brain.toml`, `watch.toml`, `config/.env` | settings screens, encrypted credentials | B-12 |
| doors 2 (Slack messages) and 5 (upstream) | removed | J-02, A-09 |
| team-memory plan (door 8) | removed; team features belong to a separate product, outside Brain 3's plan | B-01, I-01, N-11 |
