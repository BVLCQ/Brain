# Phase 8 — Install, setup and operations

**Goal:** a non-developer installs Brain 3 with one command and reaches a working first day alone (L-03). Updates
apply themselves safely, and Health fixes what it finds. Spec:
[`../../spec/08-install-and-operations.md`](../../spec/08-install-and-operations.md). Brain 2 cases: `test_install_*.py`,
`test_launcher.py`, `test_open_*.py`, `test_opener_windows.py`, `test_update_*.py`, `test_doctor_fix.py`,
`test_setup.py`, `test_wizard_stale_step.py`, `test_eng_onboard_later_task.py`.

**Exit:** user 2's acceptance run (A-06) meets the targets set in P0-04, or the gaps are listed with fixes planned.
The clean-install jobs are green on macOS, Ubuntu and Windows with WSL2 (N-10).

**The phone (N-14) is P8-13 to P8-19**, added on 2026-12-29: the owner reaches his installed Brain from his phone through his own Tailscale. The three UI rows build
version A of `celular`, which he picked in the prototype (P-21). The switch (P9-03) waits for P8-13 to P8-18. The Phase 8 report (P8-10) does not wait for them, as it
does not for P8-11 and P8-12: what they built goes in the final report (P10-06).

**P8-04 is twelve rows**, one PR each ([plan](../plans/P8-04.md), [checklist](../checklists/P8-04.md)). The whole of it: the 10 steps (Brain 2's `WEB_STEPS` minus "A conversa") plus "O que você quer usar" (N-09: the official extensions, Hindsight and the agent's sources checked; later steps show only what the choice needs) and "Instalar como app" (Q-12), each with live jobs; the memory step holds the provider keys and there is no separate "Chaves e portas" step (P-09), so the wizard has 11 steps; "Goals e projetos" offers describe, upload or by hand, as in Brain 2; the demo path from Boas-vindas, and its import option only once `brain2_import` registers it through its wizard-step entry (P9-01), never as a placeholder (N-13); "Sobre você" and "Goals e projetos" accept files; skipping a step that carries information creates a task; every step reachable later; "Pronto" (`wz-pronto` B) is built without its key card and without "Guardei", since the backup has no recovery key (P-20); "olhar o demo" opens a separate, throwaway instance (P-17).

| ID | Task | Do | Done when | Rulings | Depends |
|---|---|---|---|---|---|
| P8-01 | Release build | per-platform artifacts as decided in ADR-0008 (P0-04); checksums; `release.yml`; `script/release` | the release workflow builds every platform; sizes recorded | B-08 | P0-04 |
| P8-02 | The installer | `script/install`: detect the OS, architecture and WSL; mise and Ruby; the release; the data directory, `master.key` and credentials; `db:prepare`; the login service (launchd or systemd user unit); port 8790 or the next free one (B-10 names); an Intel Mac refused with a plain message, never a Ruby compile, until P8-11 (ADR-0008 Amendment); every step logged with stderr tails; idempotent; no `sudo`; `BRAIN_INSTALL_NO_OPEN`; the failure card | Brain 2's install cases; clean-container smoke | B-03, B-05, B-06, B-09, B-10 | P8-01 |
| P8-03 | App icon and `brain open` | macOS `Brain.app` with Brain 2's icon; Linux `.desktop`; a WSL2 Windows shortcut (`wslview`); `brain open` starts the service, checks for an update in the background, focuses the open Brain (reusing the tab where the platform allows: on macOS, each browser instance by process ID, headless ones skipped; Brain 2 2.65.1) or opens a one-time session link; the installable app (Q-12): Rails' PWA manifest and service worker with only an offline page, `brain open` focusing the installed window where it exists, and the installed window's session proved per browser (Safari, Chrome, Edge; Firefox says it cannot install) | Brain 2's launcher and opener cases, including two instances of one browser with the tab in the second and a headless one skipped; the manifest and offline-page tests; a manual install per browser and platform | B-03, Q-12 | P8-02 |
| P8-03b | The installed window starts a stopped Brain | "Ligar o Brain" on "O Brain está parado": an address of this data folder's own that the system hands to `brain start`, which starts the service and nothing else; registered by the installer and at every start of the installed Brain (macOS, Linux, Windows through WSL2); offered only where it was registered; taken back by Desinstalar ([checklist](../checklists/P8-03b.md)) | a real Chromium stops, presses and comes back; the program ignores whatever it is called with; nothing starts under an update, a restore, a reinstall or an uninstall | B-19, B-03, Q-12 | P8-03 |
| P8-03c | The clean installs press the window's address | `script/evidence/install-wizard` stops Brain after the setup and calls the address through the system, on macOS, Ubuntu and WSL2 | the three jobs green | B-19, B-06 | P8-03b |
| P8-04a | Setup wizard: the frame and first run | `/configuracao`, a page per step, its state read from the records; the launcher's session opens it while there is no owner; Boas-vindas; Você e sua rotina creates the owner; `wizard_step … at:` | a system test per step; a Brain with no owner opens the wizard, one with an owner does not | B-13, B-14, N-13 | P8-02, P8-03, P5-01, P4-08, P3-14, P5-04, P5-10a, P6-05c |
| P8-04b | Setup wizard: Sobre você | three questions or a file; the agent proposes, the owner applies; skipping a step that carries information creates one task; "Configuração guiada" on Visão geral, and Início's banner while there is no owner | the step's system test; skip → task, once | B-13, C-10, U6, U9 | P8-04a, P4-11c |
| P8-04c | Setup wizard: agent and extensions | Seu agente; O que você quer usar, Hindsight and the agent's sources checked | a system test per step; the chain turns on together | B-13, N-09, U4, U7 | P8-04b |
| P8-04d | Setup wizard: Conectores e fontes | the kinds of the extensions that are on, each a `Source` | the step's system test; only a checked source is listed | B-13, G-03 | P8-04c |
| P8-04e | Setup wizard: Memória | Configurações › Memória's layout and key, the install as a live job, the failure card with "Copiar diagnóstico" | the step's system test; the key in no event, log, run or URL | B-04, B-06, P-09, P-10 | P8-04c |
| P8-04f | Setup wizard: A máquina | Auto-sync's times over the shifts; starting with the system; checking the machine | the step's system test; off survives a new install of the same version | B-13, N-10, U7 | P8-04a |
| P8-04g | Setup wizard: Instalar como app | the browser's own path, here and on Aparência | the step's system test; Firefox is told plainly | B-03, Q-12 | P8-04a |
| P8-04h | Setup wizard: Goals e projetos by hand | the tree editor; one structural gate for the whole tree | the step's system test; the tree lands whole or not at all | B-13, D-04, D-06 | P8-04b |
| P8-04i | Setup wizard: Goals e projetos by the agent | describe or upload; the draft shown before it lands | the step's system test; a draft writes nothing in the tree | B-13 | P8-04h |
| P8-04j | Setup wizard: the demo's engine | a separate Brain with the bakery, deleted when closed, reached from nowhere | the owner's folder is byte for byte the same after a demo; nothing is left of it | P-17, A-07 | P8-04a |
| P8-04k | Setup wizard: Pronto | what was chosen, what is pending, the first three things to do | the step's system test; `install-wizard.json` reaches all eleven | B-13, P-20, U9 | P8-04d, P8-04e, P8-04f, P8-04g, P8-04i, P8-04j |
| P8-04l | Setup wizard: Ver a demo | the card on Boas-vindas, the way into the demo, and the band "Esta é a demonstração. Nada aqui é seu." with "Fechar e apagar" | the step's system test opens, enters and closes a demo | P-17, A-07 | P8-04j |
| P8-05 | Updates and Novidades | daily check plus check on icon click; apply as a live job (download, verify SHA-256 checksum and signature when configured, unpack beside the current version, back up, migrate, switch, restart, health; **automatic switch-back on failure**, judged on the Core alone; official extensions update with the release, and native local ones are handled by P8-06); Novidades (one sentence per version, the full changelog behind a toggle); the `CHANGELOG.md` convention | a test with two fake releases (bad checksum/signature refused, broken release switched back) | B-08, B-15 | P8-03 |
| P8-06 | Native local extensions (developer mode) | developer mode with typed consent; loading from `<data>/extensions-dev/` only; the "garantias suspensas" notice on Privacidade and Saúde; the no-new-gems check; safe-mode boot; across updates: saved state, the pre-check in a throwaway process of the new version, Core-only health for the switch-back, re-enable one by one with smoke checks, failure isolation, extension migrations after the Core's ([`spec/11`](../../spec/11-extensions.md) §8) | tests with two fake releases and three local extensions (one fine, one that fails to load, one whose migration fails): the update lands, the fine one comes back on, and both failing ones stay off, each with its own error (spec/11 §8 read as: an extension that fails to load and one whose migration fails are both failures, each isolated; P8-06 recorded this reading) | N-06, B-08 | P1-06, P8-05 |
| P8-07 | Health that fixes, support and uninstall | every check with level, cause, last check and a fix button; "Corrigir tudo o que é seguro"; `brain health --json` and `brain_health`; the support bundle (no data, no secrets); uninstall that keeps the data unless the owner types the folder name, and stops the local decider first (its server holds `decider/server.lock`; P5-08, ADR-0020); Saúde shows missing originals (`Original.missing_files` and `bin/rails originals:check`, P1-22) | a failing-state test per check | B-07 | P8-02, P1-22 |
| P8-08 | Clean-install CI | `install.yml`: a clean `ubuntu:24.04` container, a macOS runner and a Windows runner with WSL2 (N-10) → `script/install` → `/up` → Playwright opens the wizard → install log and video as artifacts | the three jobs green | B-06 | P8-04a |
| P8-09 | **OWNER**: user 2 acceptance | the owner installs on the second, clean machine as a newcomer would: no Homebrew, no agent help; timings, video and the step log in `docs/reports/install-macos-<date>.md` (demo data only) | the report merged; gaps turned into tasks | A-06, L-03 | P8-08, P8-04k, P8-04l |
| P8-10 | Report | `docs/reports/phase-8.md` | merged | — | P8-09 |
| P8-11 | Intel macOS release ([checklist](../checklists/P8-11.md)) | `macos-x86_64` (`x86_64-darwin`) as ADR-0008 decision 5 and its P8-01 Amendment say: an Intel Ruby that needs no compiler on the user's Mac (Brain's own archive, or the container fallback); a `macos-x86_64` entry in `release.yml`'s build matrix on an Intel runner with `MACOSX_DEPLOYMENT_TARGET=14.0`; `script/release` and the installer accept the platform, and the installer's Intel refusal goes | the release workflow builds and smokes `macos-x86_64`; the installer's Intel case installs instead of refusing | B-08 | P8-01, P8-02 |
| P8-12a | Signed releases ([checklist](../checklists/P8-12.md)) | `release.yml` signs `SHA256SUMS` in a job of its own and uploads `SHA256SUMS.sig`; a tag with no key, or with one that is not the pair of its tree's `config/release_signing_key.pem`, stops before publishing; `script/release-key`, the owner's one command, makes the pair | the workflow's own steps, run in tests, sign and refuse; the command is run with stand-ins for `gh` and `security`, and the private half is found nowhere else | B-08, B-18 | P8-01, P8-05 |
| P8-12 | First release run ([checklist](../checklists/P8-12.md)) | after P8-01 merges and the mirror runs (Q-24, Q-25): run `release.yml` by hand (`workflow_dispatch`) on `main`; every platform builds and smokes with no compiler, and the `assets` job writes `SHA256SUMS` and `SIZES.json`; link the run and its sizes on the issue; a red platform becomes a fix in `script/release` or `release.yml`; **before the first public release, turn signing on as B-18 rules** (built in P8-12a): the owner runs `script/release-key`, the public key it writes is merged as `config/release_signing_key.pem`, and a dispatch after that is green in its `sign` job | the dispatch run green on every platform, linked; it shows Apple Silicon's Ruby starting on macOS 15, and macOS 14 is said to be unproven | B-08, B-18 | P8-01, P8-12a |
| P8-13 | The phone, part 1: the tables ([checklist](../checklists/P8-13.md)) | `devices` (name, kind, state, the digests of the pairing code and of the session, when each ends, last use, taken away when) and `events.device_id`, empty for all else (ADR-0035 items 6, 7, 10). Ships alone; nothing reads them yet | the migration goes and comes back clean, with the schema changed by it alone; the restore's count names the table; a backup restored on another computer brings the devices with no way in | N-14, C-06 | P8-03, P4-12 |
| P8-14 | The phone, part 2: the Core's door, closed ([checklist](../checklists/P8-14.md)) | a second port on `127.0.0.1`, told by the socket that took the connection, which answers nothing; the point `phone_way`, one on at a time (ADR-0035 items 1, 2, 11 and 13) | 404, empty, to every route and verb at that port, whatever way is on; Brain starts with the port taken, and Saúde says so; turning the way off holds when the extension fails | N-14, B-01, N-01, N-02 | P8-13 |
| P8-14b | The phone, part 2b: the Core's door, open to his phone ([checklist](../checklists/P8-14.md)) | the exact address; the list of what the port answers, with `/mcp`, agents' tokens and the launcher's code never on it; pairing by a code good once and a number read on both screens; the device's cookie; the limits (ADR-0035 items 3 to 8, 11 to 13) | the sweep of routes at both ports; a test for each row of the ADR's attack table; a phone that writes the computer's own `Host` is still a phone; an authorised test phone reads Início, and is out at the request after it was taken away | N-14, B-01, N-01, N-02 | P8-14 |
| P8-15 | The phone, part 3: the rule ([checklist](../checklists/P8-15.md)) | the voice `phone` in `Autonomy::Policy`; `phone: true` on the commands of Q-144's answer, and no other, and `phone_pages` on its pages; the door reads both (`Phone::Reach`); every caller of `owner_voice?` read again; "Faça no computador"; the device in the events it caused (ADR-0035 items 9, 10) | the catalog's table has the new column; a command that says nothing is refused from a phone; each "in person" act is refused, one test for each; Desfazer from the phone takes back only what a phone may do | N-14, Q-144, D-10, D-11, L-02 | P8-14b |
| P8-15b | The phone, part 3b: what shows ([checklist](../checklists/P8-15.md)) | on a phone's page, no control that leads to a refusal, decided in one place; "feito" and its Desfazer with no session; the device's name in the drawer, the timeline and "O que o agente fez sozinho" | each page of the list asked for from a phone has no form, button or link the door refuses; the toast comes once, to the phone that acted and no other; the name follows a rename and outlives the access | N-14, Q-144, P-21, D-07 | P8-15 |
| P8-16 | The phone, part 4: Configurações › Celular ([checklist](../checklists/P8-16.md)) | the owner's pick of `celular`: the way's state, as the extension that is on gives it; Autorizar um celular; the number to compare; a code that ended; the devices with the last use; Tirar o acesso, and Tirar todos; Privacidade says that the pages go to the authorised devices. With no way installed it says what to turn on, and names no vendor of its own | system tests with a test way: pair, refuse, let the code end, take away; keys equal controls; both themes at 1440 and 390 | N-14, P-01, E-02, L-07 | P8-15b |
| P8-17 | The phone, part 5: the extension `tailscale` ([checklist](../checklists/P8-17.md)) | the thirteenth official extension, off by default: finds Tailscale on macOS (three variants), Linux and Windows with WSL2; not installed, signed out, no permission, no `https`; shows the name that becomes public before it is; turns its own port on and off and touches nothing else; Funnel refused and watched; Saúde (ADR-0035 items 14, 15; [`tailscale.md`](../../reference/tailscale.md)). Its entry in the wizard's list and in the public catalog's list of officials | the suite, on a fake program, on the three systems, with one recorded answer for each state and variant, and one it does not know; turning it off with Tailscale stopped still closes the door; the public API's static test; the API's facts read again on the day | N-14, N-02, N-10, L-07 | P8-16, P8-07 |
| P8-17b | The phone, part 5b: the address with Brain stopped ([checklist](../checklists/P8-17.md)) | the address goes down at a clean stop and the same one goes up at the start, by his standing word; a button that opens Tailscale's window on this computer (ADR-0035) | a real server stopped and started; another port, address or name closes it; a Tailscale that starts later is waited for | N-14, N-10, L-07 | P8-17 |
| P8-18 | The phone, part 6: what the phone sees ([checklist](../checklists/P8-18.md)) | the pick of `celular` on the phone: pairing, the first page, a thing it may not do, the computer off or asleep, access taken away, installing the window on iPhone and Android; every page of the phone's list with no control past the edge | system tests at 360, 390 and 430, in both themes, with touch; nothing of the owner's in the browser's caches after a visit; `/parado` with the phone's words | N-14, E-21, Q-12, L-07 | P8-16, P8-04g |
| P8-19 | **OWNER**: his own phone | he turns the extension on, authorises his phone, uses it away from home for a few days, takes it away and authorises it again. The list of what only a real machine proves is in [`tailscale.md`](../../reference/tailscale.md), and so is what he looks at on the phone, thing by thing | he says it works, or lists what does not; each gap becomes a task | N-14, A-06 | P8-17, P8-18 |
| P8-20 | Uninstall, part 2: what Brain left outside its folders ([checklist](../checklists/P8-20.md)) | two more items on Desinstalar's list: the memory server (its container; its volumes too with "Apagar também meus dados") and what Conectar put in his agents, taken away by Desconectar's own code, while Brain is still here; the local decider stopped; the terminal's authorization; what stays is said before the yes, on the last page and in a note beside the installer's logs | only what is provably this Brain's goes, on a computer with another Brain, Brain 2 or a server of his own; a cut between any two steps is finished by a second press; Docker off, a closed file or an open agent stops nothing and is named with where it is; evidence of both pages | N-08, B-07, B-04, B-10, H-01 | P8-07 |
| P8-21 | Passing from one signing key to another after a release ([checklist](../checklists/P8-21.md)) | the new public half, signed once by the old key, goes with every release from then on, and an installed Brain follows it; `script/release` and `script/release-key` make and check it. **It goes before the first public release (P8-12)**: an installed Brain checks an update with the code it already has, so one from a release without this could never follow a change of key. P10-06 does not wait for it | a Brain that holds an old key, and missed releases, reaches one signed by the new key; anything else is refused; the owner has the words for a key that was lost or stolen | B-18 | P8-12a |
| P8-22 | An update brings the login service's own file ([checklist](../checklists/P8-22.md)) | today `script/install` alone writes the launchd agent, the systemd unit and `service.env`, and an update inside Brain leaves them as the installed version wrote them; the update he approves writes the new one between the switch and the start (P8-22b says so before the press), and puts the old one back if the version fails | a file he changed, or of another Brain, is never written over; a kill at each step leaves the file of the version that runs; his choice on starting with the system stays; no test calls a real `launchctl` or `systemctl`; P10-06 does not wait for it, but it goes before the first public release: the updater of that one is the one its copies have | B-08, B-09, N-10 | P8-05, P8-03b |
| P8-22b | Atualização says what an update does to the login service's file ([checklist](../checklists/P8-22.md)) | cut from P8-22 for its size: before "Atualizar agora", one sentence when this version changes how the system starts Brain, or when the file here is not as Brain wrote it and will stay; after it, one in the outcome | said only when it is so, on macOS and Linux; no new screen, no command on it; it goes before the first public release, whose page is the one its copies have at their first update | B-08, B-15, N-10 | P8-22 |

**P8-01 checklist** (ruling B-08; [ADR-0008](../../adr/0008-packaging-and-distribution.md) and its P8-01 Amendment):

- [x] `script/release` (stdlib Ruby, `module Release`): `<version>` refuses a shape other than `3.MINOR.PATCH`, a
  version other than `Brain::Constants::VERSION`, a tag already on Forgejo or GitHub, and a `main` that is not green
  (Forgejo's combined status, GitHub's CI macOS and Install), then tags main on Forgejo and waits for the mirror;
  `wait` resumes after a timeout; `build`, `checksums` and `sizes` make the assets.
- [x] Three tarballs, `brain-<version>-macos-arm64`, `-linux-x86_64` and `-linux-arm64`, one top-level directory each,
  with the contents spec/08 §2 step 3 lists and nothing of the repository's own; `SHA256SUMS`; `SIZES.json`.
- [x] `.github/workflows/release.yml`: `v*` tags and dispatch; a build per platform on its pinned runner with mise's
  precompiled Ruby and no cache; a smoke of each tarball with `CC=/nonexistent` to `/up` 200; `publish`, on a tag
  only, the one job with `contents: write`, public only after every asset is up.
- [x] `tzinfo-data` on every platform.
- [x] Sizes recorded: the local macOS arm64 build in the PR; every release in its notes and `SIZES.json`.
- [x] mise pinned in `release.yml`, and the checksums and sizes computed in a read-only `assets` job, so `publish`,
  the one job that may write, runs no third-party action and no mise.
- [ ] Left to later tasks: the `workflow_dispatch` run that proves all three platforms build on GitHub, after the
  merge (P8-12); Intel macOS (P8-11, ADR-0008 Amendment); signing in the workflow (P8-05 built the signature and the
  `CHANGELOG.md` asset; the key is the owner's);
  `BOOTSNAP_CACHE_DIR` in the data directory and `assume_ssl`/`force_ssl` on loopback (P8-02).

**P8-02 checklist** (rulings B-03, B-05, B-06, B-09, B-10; [spec/08](../../spec/08-install-and-operations.md) §2;
[ADR-0008](../../adr/0008-packaging-and-distribution.md) and its P8-02 Amendment):

- [x] `script/install`, POSIX sh for `curl … | sh`, every command inside functions and `main` called on the last line,
  so a download cut short runs nothing; no `sudo` anywhere.
- [x] Detects the OS, the architecture and WSL: native Windows gets the way to WSL2, WSL 1 is refused, an Intel Mac is
  refused in plain words before anything downloads (until P8-11), and a shell under Rosetta counts as Apple Silicon.
- [x] mise into `~/.local/bin` when missing, pinned to `release.yml`'s version and verified by SHA-256; the Ruby the
  release's `mise.toml` pins, with `MISE_RUBY_COMPILE=false`.
- [x] The release: the platform's tarball from the release's `SHA256SUMS`, verified, unpacked under the app folder's
  `versions/` with `current` pointing at it, and not downloaded again when the same build is in place.
- [x] The data directory (0700), its `master.key` and credentials through `bin/rails brain:install:credentials`
  (`Brain::InstanceCredentials`): kept when they work, completed when a secret is missing, set aside and remade only when
  they cannot be read; production reads them from `BRAIN_DATA_DIR`.
- [x] The running Brain stopped, then `db:prepare`; port 8790 or the next free one up to 8799, recorded in `<data>/port`
  and kept on a re-run.
- [x] One login service, `app.brain3.default`: a launchd agent or a systemd user unit; with neither reachable (a
  container, WSL2 without systemd) Brain starts detached and the installer says so.
- [x] `/up`, then the browser on a one-time session link, never logged and deleted when no browser took it;
  `BRAIN_INSTALL_NO_OPEN=1` skips the browser.
- [x] Nothing of Brain's own comes from the shell: an exported `PORT`, `BINDING` or `BRAIN_PREVIEW` is cleared, the
  detached start runs under `env -i`, and the log and files are written under `umask 077` (review of #217).
- [x] Every step logged with its start, end, command, exit code and stderr tail; `last-install.txt` with the run's
  status and no home path, user name or environment; the failure card with the step, its last error line, the log and
  the retry command.
- [x] Left over from P8-01: `BOOTSNAP_CACHE_DIR` in the data directory, and no `assume_ssl`/`force_ssl` outside the
  preview.
- [x] Both clean-install jobs build a release from the commit under test, so neither waits on a published release; the
  Forgejo job removes the compilers before the plain user installs, and installs twice.
- [x] Brain 2's install cases rewritten in `test/install/installer_test.rb` against a fake machine (temporary home, stub
  service managers, no network); the clean-container smoke in the PR.
- [x] The SQLite files in `<data>/storage/`, as spec/01 §3 says (issue #218, settled before P8-12): `config/database.yml`
  points there, and `Brain::StorageLocation` moves a set left at the data folder's root, from the installer's step
  «Mover o banco de dados para storage» and from Puma's start, by a rename, never deleting or writing over; a set in
  both places stays in both, with the installer's warning and a Saúde check (P8-07).
  Review of #248: the port is chosen before the move; a step that fails after it (`db:prepare`, «Ativar a versão») or
  an interrupted install gives the moved sets back to the root by a rename, before the failure card, so the version
  that ran does not open empty files; `stop_brain` fails when Brain is still alive after 20 s; a side file in `storage/`
  with no main file refuses the move and Puma's start; `-journal` moves with its set; a test boots production and
  asserts no database is opened before Puma's move.
- [x] Second review (#223): an old `~/.local/bin/mise` is version-checked too; the wait for the recorded port is 10 s
  again; «Ativar a versão» runs just before the service; a `LEAK_PROBE` proves `env -i`; the service's environment sets
  `BRAIN_PREVIEW` and `BRAIN_PREVIEW_HOSTS` empty; credentials that do not parse stop with a pt-BR line naming
  `credentials.yml.enc`.
- [x] The wizard's failure card and its "copiar diagnóstico", with `last-install.txt` in it, came with P8-04e.
- [ ] Left to later tasks: Intel macOS (built by P8-11); updates, backups before a migration and pruning old versions came with P8-05. The app icon and the CLI
  on PATH came with P8-03.

**P8-07 checklist** (ruling B-07; [spec/08](../../spec/08-install-and-operations.md) §6 and §9; the owner's picks
`cfg-saude` D and `cfg-instancia` D):

- [x] Every Core check with its level, its cause in plain words, when it ran and its fix or its screen
  (`Health::Checks`, `Health::Machine`): instance, database, storage (issue #218's database in both places), disk,
  originals (`Original.missing_files`, P1-22), agents, sources, clock and the login service; the extensions' checks after
  them. A failing-state test per check (`test/models/health/checks_test.rb`), each read from a fake machine.
- [x] The fixes (`Health::Fix`), owner acts with their events and their undo or why they have none: the owner and an
  agent relaying him fix; an agent alone and an unattended run are refused before anything changes. "Corrigir tudo o
  que é seguro" runs only the safe ones; storage's and database's are not safe.
- [x] Review of #248: the database fix (REINDEX on a structurally broken file can overwrite live pages) is not safe, and
  keeps a consistent copy of each broken database in `storage-set-aside/<time>/` first (SQLite's online backup, or
  no copy and no rebuild when SQLite refuses it: issue #89), irreversibly, Saúde's text naming the folder; Desinstalar
  deletes a data folder only when `master.key` and `credentials.yml.enc` are in it, and the versions folder passes the same
  home/root guard; the support bundle drops the installer's `message=` and names official extensions and their checks
  only; the login service's missing row points to the icon and the owner's agent, not to a terminal installer.
- [x] Saúde as pick D: the problems in cards with their buttons, the rest in one line that opens; "Corrigir tudo o que
  é seguro" (f), "Checar de novo" (r) and "Pacote de suporte" (s). The last run is kept 15 minutes (`Health::Report`),
  and Visão geral reads it.
- [x] `brain health --json` (and `--md`) and the MCP tool `brain_health` (`checks`), from Saúde's JSON face, which an
  agent's read token reads.
- [x] The support bundle (`Health::SupportBundle`, a stored zip with stdlib's CRC-32), proved by canaries to carry no
  record, file name, credential, master key, environment value or log line.
- [x] Desinstalar on Instância (pick D's gate, u): the owner's alone, in person; only what carries Brain 3's mark goes;
  the data stays unless its exact name is typed (`Uninstall`, `Brain::Launcher::Uninstaller`). It runs detached from a
  one-time ticket the page writes, with no CLI verb, so no agent starts one.
- [ ] Left to later tasks:
  - the Hindsight, Google-tools and backup-age checks, with the tasks that build those parts (P5, P4; the update check came with P8-05);
  - `brain_health`'s `fix` action, once a relayed presence reaches the command layer (P3-01);
  - the agent registrations among Desinstalar's items (P4-08);
  - the live-job view of a fix (E-12) and "Pedir ao agente para corrigir", with the live jobs and the agent runs;
  - on a real Mac, that the detached uninstaller outlives `launchctl bootout` (with #239's real-machine list).

**P8-05 checklist** (rulings B-08, B-15; [spec/08](../../spec/08-install-and-operations.md) §5; the owner's pick B of
`cfg-atualizacao`):

- [x] The check (`Update::Check`): the release feed through Outbound (`update.check`), the newest release with a package for
  this platform, kept in `<data>/update/state.json`; daily (`Update::CheckJob`, `config/recurring.yml`), on the icon's click
  (`bin/rails brain:update:check`, the task `brain open` asks for) and from "Procurar atualização". Anyone present may ask;
  it never downloads a package. The policy opens `update.*` to the feed's host and GitHub's asset hosts over https, and a
  redirect is followed by hand, each hop listed (`Outbound.get`).
- [x] The apply (`Update::Apply`, `Update::ApplyJob`, `bin/brain-updater`, `Brain::Updater`): the owner's alone, in person;
  download, verify (SHA-256, and Ed25519 over `SHA256SUMS` when a public key is configured), unpack beside the current
  version, stop, back up, migrate, switch, start, health; a live job in `<data>/update/job.json`; the switch-back judged on
  the Core alone (`brain:update:health`); the live data never migrated (a copy is) and gone live by flushed renames, put back by renames, nothing deleted; old versions
  pruned after a success, the replaced one kept.
- [x] Atualização e Novidades as pick B ("Versão em destaque"): the stats with their two buttons (`p`, `a`), the steps, the
  outcome in plain words, Novidades with the changelog behind a toggle; `/configuracoes/novidades` shows the same list.
- [x] The `CHANGELOG.md` convention (`Update::Changelog`), shipped in the tarball and as a release asset covered by
  `SHA256SUMS`; `script/release sign` writes `SHA256SUMS.sig`.
- [x] Saúde's `update` check (the row P8-07 left for this task).
- [x] "Done when": `test/models/update/chain_test.rb`, two fake releases over a fake mirror: a bad checksum and a bad or
  missing signature refused with nothing unpacked or switched, a broken release switched back with the live data as they
  were; `test/lib/brain/updater/applier_test.rb` adds a failing migration, a Core that is not sound, a
  version that never answers /up, and a service that will not start or stop.
- [x] Rebuild of the apply path (PR #260, two review rounds): the live files are never migrated (a consistent copy is, in
  `update/staging-<job>/`), live is reached by journaled, flushed renames only, a start after a kill is settled by renames
  alone (`Brain::Updater::Reconciliation`, run in `config/puma.rb` before any database opens, judged by the
  updater's lock, never by a pid), a done job is never touched again, and a refused boot exits 0 and `brain open` explains
  it in PT-BR (spec/08 §5, ADR-0008 Amendment P8-05). Tests: `test/lib/brain/updater/{applier,reconciliation,snapshot,puma_boot}_test.rb`,
  `test/models/update/chain_test.rb`. Also: no second update over an unsettled one; `brain open` starts nothing while an
  update runs, and the updater restarts for real and checks `X-Brain-Version`; tar extraction resolves links by real paths
  and checks every folder it makes; downloads are counted as they stream; loopback is reachable by `update.*` only as the
  feed itself; an unreadable `BRAIN_UPDATE_PUBLIC_KEY` refuses.
- [x] Final round (PR #260, the owner's one more round, 2026-12-16): the way back has its own journal state,
  `rolling_back`, written and flushed once the new version is stopped and before the first rename (the updater's and
  Reconciliation's), so a kill anywhere in a rollback's renames is settled going back and ends `rolled_back`; the updater ends the job before it starts the old version,
  so that Puma never waits on it; going forward needs the folders as the forward renames left them (`previous-<id>/storage`
  there, `failed-<id>/storage` not); `F_FULLFSYNC` on macOS, the journal's own writes included; an updater that took the
  job over is alive by its lock alone; a Brain that starts while the updater copies (no journal yet) waits; an updater
  that is not the job's own writes nothing; the icon's refusal is shown in PT-BR (macOS's dialog, a Linux notification);
  an update that ended refused leaves `refused-<id>`, and its folders are never pruned. The KILLS table of
  `reconciliation_test.rb` covers every forward and rollback kill point on the same boot and on another one.
- [x] The owner's rulings of 2026-12-16: Q-36 A (the icon's click only checks; B-16), and no signing for now, decided
  again before the first public release (B-17, P8-12).
- [ ] Left to later tasks and to a real machine:
  - signing in the release workflow: decided by B-18 (GitHub Actions, the key as a secret), built in P8-12a; the
    owner's key is still to be made;
  - a release that pins another Ruby than the running one is refused plainly; installing that Ruby through mise
    (`install.runtime`) is not built;
  - native local extensions across an update: built by P8-06 (its checklist below);
  - on a real Mac and Linux, that the detached updater outlives the service it stops (launchd's `bootout`, systemd's unit
    stop), the update run end to end against a real release, with #239's real-machine list.

**P8-06 checklist** (rulings N-06, B-08; [spec/11](../../spec/11-extensions.md) §8; the owner's picks D of `ext-dev`,
B of `cfg-privacidade`, D of `cfg-saude`):

- [x] Developer mode's screen, Configurações › Extensões › Modo desenvolvedor (pick D): the switch first (P3-04's typed
  consent gate to turn on, Ligar `m` opening its dialog; anyone present to turn off, which turns every native extension off and drops a pending restore), then the
  native extensions with their switches, problems and errors, then the folder's rules and what an update does, folded.
  The switch lives here only; Extensões' card opens it (m).
- [x] Native code loads only from `<data>/extensions-dev/<name>/`, judged by lstat first (`Brain::NativeExtensions::Folder`):
  no link anywhere (the folder itself included), no name that walks out, nothing owned by another user or writable by
  the world or a shared group (the user's own private group may write), no device, pipe or socket, a bounded tree, its manifest and engine.
- [x] No new gems: no Gemfile, gems.rb or gemspec, no Ruby that inlines or installs one, and no gem activated by its
  `require`.
- [x] "Garantias suspensas" on Privacidade, Saúde (a warning naming each one), Extensões and Modo desenvolvedor while the
  code of a native extension runs in Brain.
- [x] Safe-mode boot: native code is required only at a server's start, before Rails initializes
  (`config/environment.rb`), from the boot file `<data>/extensions-dev.json` (atomic, flushed, under a lock). An error
  or an exit at `require`, a rule broken at registration (taken out whole, `Registry#forget`), or the process dying while
  it loads (the `loading` and `booting` crash marks) leaves that one out, and Brain starts without it; the rows follow
  what loaded after the start, and the boot file follows the rows (`Extension::NativesJob`). The boot writes the file
  only when there is a crash mark to clear or code to load, and a disk that refuses it (ENOSPC, EIO, EACCES) starts
  Brain on the Core alone, never a failed start. An engine whose `require` failed after its class was defined (Rails
  still sets that Railtie up) counts as running for "garantias suspensas", and Brain starts again once without it.
- [x] Turning one on: a throwaway process of the running release (`bin/brain-native-check enable`, `Check`) loads it, runs
  its migrations in one transaction (rolled back whole on a failure; a version another migration uses is refused) and
  its declared `smoke_check` (rolled back after), with Ruby's own sockets closed, its own process group, no inherited descriptor or
  pipe, and a deadline that kills the group; then the row, then the boot file, then Brain starts again to load it. One
  name is checked by one move at a time (a lock beside the boot file). Turning one off, or developer mode off, writes
  the boot file first and the rows after.
- [x] Across an update: each one's state saved in the job (on, settings, API); a pre-check of each in a throwaway process
  of the new release with an empty data folder and Ruby's own sockets closed, named on Atualização and never blocking; the boot file
  emptied so the new version starts on the Core alone (and the updater's migration and health check run with
  `BRAIN_CORE_ONLY`), so the switch-back judges the Core only; once the update ended and the Core is sound, each turned
  back on one by one through the same check (migrations after the Core's), one check per job, one that fails off by
  itself with its state, data and error; one restart loads those that passed. The pre-check counts only for that update,
  on the version it checked: after a switch back, the old version checks each one itself.
- [x] Saúde: an error per native extension that failed, with Tentar de novo and "Pedir ao agente para corrigir" (the
  request written out for the owner's agent, which reads the same error on Saúde).
- [x] Tests: two fake releases (one lands, one is switched back) with the bakery's three native extensions (one fine,
  one that fails to load, one whose migration fails), the real throwaway process on the fixtures (including a hang, a
  network call, a grandchild left running and an Engine that raises inside its own body), the folder's refusals, the
  crash marks, a disk that refuses the boot file, and the kill-point rows of every move (row then file on, file then
  row off).
- [x] `brain extensions validate` on a native extension's folder: the throwaway check, in a process of its own, and what it does not promise (issue 288)
- [x] A native extension that hangs the start: Brain starts again on the Core alone within a bound, and says so (issue 288)
- [ ] Left to later tasks: `validate`'s warnings on private API use or monkeypatching (spec/11 §8), and a real machine's run of an update with a native
  extension (#239's list).

**P8-03 checklist** (rulings B-03, Q-12, read with B-10; [spec/08](../../spec/08-install-and-operations.md) §3;
[ADR-0008](../../adr/0008-packaging-and-distribution.md) and its P8-03 Amendment):

- [x] The icon, named Brain 3 until the switch (B-10) and carrying a mark of its own, never written over one that is not
  its own: `~/Applications/Brain 3.app` with Brain 2's icon (an `.icns` built at install from `public/icon.png`, now Brain 2's), `brain3.desktop` on Linux, a
  "Brain 3" shortcut on the Windows desktop under WSL2 (`wsl.exe -d <distribution> -e ~/.local/bin/brain3 open`, made by
  PowerShell with every value passed through `WSLENV`, never inside the script).
- [x] `~/.local/bin/brain3`, and `brain` when no other program holds the name, running the release's `bin/brain` with
  the service's Ruby; the installer's step «Instalar o ícone e o comando».
- [x] `brain open` reads the port from `<data>/port`; so do `probe` and `mcp` when no `--url`, `BRAIN_URL` or
  `cli.json` names one.
- [x] It starts the service (`launchctl kickstart` or `bootstrap`, `systemctl --user start`, or detached from
  `<data>/service.env` with nothing of the caller's environment).
- [x] It asks for the release's update check in the background, detached, and never waits for it; the check itself is
  P8-05's (`bin/rails brain:update:check`).
- [x] It focuses the open Brain on macOS by process ID, default browser first, headless instances skipped, a closed
  browser never launched; a tab whose session is gone gets a new link in place; otherwise the installed app's window or
  the default browser gets a one-time link (Brain 2 2.65.1's cases in `test/lib/brain/launcher/mac_browsers_test.rb`,
  and every script compiled with `osacompile`).
- [x] The one-time code never on a command line where the platform allows it (osascript's stdin on macOS; a 0600
  redirect page under WSL2; on Linux `xdg-open`'s command line, since a snap browser cannot read the data folder),
  never logged, and deleted with its page when no browser redeemed it. The installer's own opening skips the tab scan
  (`--no-focus`), so installing raises no Automation prompt.
- [x] The installable app: the manifest (Brain 3, Brain 2's icon at `/icon.png`, standalone, `/`), the service worker that keeps only
  `/parado` and its stylesheets, and the offline page "O Brain está parado", all three open without a session; proved
  in a real Chromium against a stopped and restarted server.
- [x] Review (#236): every tool `brain open` waits on is bounded by its timeout, output included, and `xdg-open` and
  `wslview` run with stdout and stderr on `/dev/null`, so a browser they start never holds `brain open` or the
  installer's last step; voiding a code reads it first and moves it aside only when it is this launch's own, and a newer launch's code is put back before the page goes (#247), so a later launch's code survives and "page gone" means the code is settled; a signed-out tab that
  cannot be sent to the link falls back to the default browser; `brain` is not written when another program on PATH
  has that name.
- [ ] Left to a real machine, tracked in #239: the icon's click on macOS, Linux and Windows with WSL2; the tab and the
  installed window focused in Safari, Chrome and Edge; each browser's install and the installed window's session after
  it (Safari's own cookie store, Chrome's and Edge's shared one); Firefox saying it cannot install; under WSL2 without
  systemd, whether a Brain the shortcut started detached outlives the distribution's idle shutdown once `wsl.exe` exits.
