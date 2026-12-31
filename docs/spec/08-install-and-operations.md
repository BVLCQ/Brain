# 08 — Install, setup, updates and operations

This file exists to make one sentence false: a second user tried to install Brain 2, could not finish the setup,
and needed an AI assistant to complete it (L-03).

## 1. Acceptance: user 2 (A-06)

A fresh install on a **second, clean machine** (macOS), done by the owner as a non-developer would do it:

- no Homebrew, no Command Line Tools, no Ruby beyond the system's;
- no agent helping;
- the same run on a clean Ubuntu 24.04 and on Windows 11 + WSL2.

| Milestone | Target |
|---|---|
| From the install command to the setup wizard's first screen | **≤ 3 minutes** (P0-04 measured ~68s cold on macOS arm64 and ~10–14s on Ubuntu 24.04 excluding tarball download; [`docs/reports/install-spike.md`](../reports/install-spike.md)) |
| To a working first day: profile, one goal, one note processed, memory in embed mode with the runtime installed | **≤ 12 minutes** (P0-04 app install + P0-05 memory stack: `llmster` `42 s` / `3.5 GB`, `bge-m3` `635 MB`, `hindsight:1.3.0-slim` `538–558 MB` compressed / `8 s` cold boot; [`docs/reports/hindsight.md`](../reports/hindsight.md)) |
| Prompts that are not Brain's | only the OS password (container runtime) and the Apple or OrbStack windows, each announced before it appears |
| Failure | every failure names the step and its message, has a "tentar de novo" that resumes, and needs no log reading (B-06) |

Each run is recorded in `docs/reports/install-<platform>-<date>.md` with timings, a screen recording and the step
log.

## 2. One command (B-03)

```
curl -fsSL https://raw.githubusercontent.com/BVLCQ/Brain/main/script/install | sh
```

The installer is `script/install`. It never asks a question that is Brain's own, never needs `sudo`, and is
idempotent: running it again checks and repairs.

1. Detect the OS, the architecture and WSL.
   - Native Windows is refused with the WSL2 guide (B-05).
   - Under WSL2 it prepares the Windows side as well (§3).
2. Install **mise** if it is missing (into `~/.local/bin`), then the pinned **Ruby**. mise installs a precompiled
   Ruby where one exists. P0-04 proves which platforms get a precompiled Ruby and what happens elsewhere. An Intel Mac
   has none in mise: there no mise is installed, and Ruby is a file of the release (step 3), unpacked into
   `<app folder>/ruby/<pin>/` once its SHA-256 matches (P8-11). The processor decides, not the shell: Apple Silicon under
   Rosetta gets Apple Silicon's. An Intel Mac older than macOS 14 is refused in plain words.
3. Install the **release**: the per-platform release tarball with prebuilt `vendor/bundle` and precompiled assets
   ([ADR-0008](../adr/0008-packaging-and-distribution.md)), verified by SHA-256, so that no compiler runs on the user's
   machine. Each GitHub Release carries (P8-01, `script/release`, `.github/workflows/release.yml`):
   - `brain-<version>-<platform>.tar.gz` for `macos-arm64`, `macos-x86_64`, `linux-x86_64` and `linux-arm64`, each holding one
     top-level directory, `brain-<version>-<platform>/`. Inside: `app/`, `bin/`, `config/`, `db/`, `extensions/`,
     `lib/`, `public/` with the precompiled `public/assets/`, `vendor/bundle/` (production gems only, `.gem` caches
     and compiler logs stripped), `.bundle/config` (`BUNDLE_DEPLOYMENT`, `BUNDLE_PATH: vendor/bundle`,
     `BUNDLE_WITHOUT: development:test`), `Gemfile`, `Gemfile.lock`, `Rakefile`, `config.ru`, `mise.toml`,
     `.ruby-version`, `LICENSE` and `CHANGELOG.md` (Novidades reads it, §5). Never the tests, the docs, `script/`, the workflows, `storage/`, `tmp/`, `log/`,
     a key, `config/credentials.yml.enc` or an `.env` file: the installer makes the instance's own credentials (step
     4). Start it through `bin/rails`, never `vendor/bundle/bin/*`, whose binstubs hold the builder's paths.
   - `ruby-<pin>-macos-x86_64.tar.gz`, the Ruby an Intel Mac installs (`script/release-ruby`), with the licences of what is in it;
   - `SHA256SUMS`, in the format `shasum -a 256 -c` reads, for every other asset, `CHANGELOG.md` included (P8-05), but its own signature and
     the papers of passage below, which carry theirs;
   - `SHA256SUMS.sig`, which `release.yml`'s `sign` job makes with `script/release sign` (B-18, §5);
   - `release_signing_passages.txt`, once the signing key has changed: the papers that lead from each earlier key to the one in force (§5);
   - `SIZES.json`, each tarball's compressed and unpacked size, also shown as a table in the release notes.
   The installer unpacks it under the app folder, `${XDG_DATA_HOME:-~/.local/share}/brain-app/` (on macOS
   `~/.local/share/brain-app/`), as `versions/brain-<version>-<platform>/`, and points `current` at it, so an update
   unpacks beside it and switches (§5). A build already in place is not downloaded again.
4. Create the data directory (mode 0700), `master.key` and the credentials
   ([ADR-0004](../adr/0004-secrets-with-rails-encryption.md)), then prepare the databases. `bin/rails
   brain:install:credentials` writes the `secret_key_base` and the Active Record encryption keys; it keeps a key and
   credentials that work, adds a secret a newer Brain expects, and only when the credentials cannot be read sets them
   aside, with a timestamp, and makes new ones. A running Brain is stopped before anything of the data moves; one still
   alive after `BRAIN_INSTALL_STOP_WAIT` (20 s) stops the install there, with nothing changed. A Brain that exited but
   is still a zombie (started detached in a container whose PID 1 never reaps it, issue #277) counts as stopped: it holds
   no file, lock or port.
   The databases live in `<data>/storage/` (spec/01 §3). The order of the steps is: stop Brain, «Escolher a porta»,
   «Mover o banco de dados para storage», «Preparar o banco de dados», «Ativar a versão». A Brain installed before issue
   #218 kept them at the data folder's root, so the move (`bin/rails brain:install:storage`, `Brain::StorageLocation`)
   runs between the port and `db:prepare`, and Puma runs the same move when it starts, before the app opens a
   database. Each of the four sets moves by a rename on the same disk, its `-journal`, `-wal` and `-shm` first and the
   main file last, so a move cut short finishes on the next run. A set whose main file is in both places is left in
   both: Brain uses `storage/`'s, the installer warns, and Saúde reports the other (§6). A side file in `storage/` with
   no main file to explain it makes the move, and so Puma, refuse to start with a message, and moves nothing. Nothing
   is ever deleted or written over.
   **Failure rollback.** `current` still names the version that ran until «Ativar a versão», and that version reads
   the root. So when «Preparar o banco de dados» or «Ativar a versão» fails after a move, or the install is
   interrupted, the installer renames each moved set back to the root (`bin/rails brain:install:storage_back`, also
   rename-only, the main file first and the side files after, never over a file there) before it prints the failure card, and says so. Once
   `current` moved, nothing goes back. A move that fails partway (a rename refused after some sets moved) is rolled
   back the same way: the task prints `moving: <set>`, flushed, before it renames the first file of each set, and the
   installer reads those lines even when the task failed. The task's output goes to a file in the installer's work
   folder, not to a command substitution, so an interrupt (Ctrl-C, a closed terminal) that kills the task mid-move
   still leaves the lines for the exit trap, which gives the sets back before it removes the folder. So a set moved
   whole and the one cut short (its `-wal` moved, its main file not) both go back, the main file first, and never over
   a file at the root (issue #253). A move or a rollback nobody finishes is the same cut state, and the next run ends it
   (the main file moves last going forward, first going back).
5. Register **one login service**: a launchd agent `app.brain.<instance>` on macOS, or a systemd user unit on
   Linux and WSL2. It runs Puma with Solid Queue on `127.0.0.1:8790`, or the next free port, which is recorded
   (B-09, B-10). launchd is asked for twenty-five seconds for a stop (`ExitTimeOut`), in which the phone's address goes and the queue ends
   ([ADR-0035](../adr/0035-brain-from-the-phone.md)). What the file and `service.env` hold is said by the version being installed, through its
   `bin/service-files` (§5, "The interface"), so an earlier version installed again by hand gets its own; a release without that program is refused.
   Until the switch the label is `app.brain3.default` for the standard data folder and `app.brain3.<12 hex digits>`,
   made from the folder's address, for any other (§7, #383), and the port is recorded in `<data>/port`
   and kept on the next run. Where no service manager answers (a container, WSL2 without systemd), the installer
   starts Brain detached, says so, and says how to turn systemd on in WSL2. **Starting with the system** is on, unless the
   owner turned it off in the step A máquina (§4, P8-04f). His choice is `<data>/login-start` (`on` or `off`; no file is on),
   beside the databases and read without them. The installer, a new version included, starts Brain now and leaves the service
   as he chose: `launchctl disable` on macOS (launchd loads no disabled service, so the installer enables it for the start),
   the unit left disabled under systemd. When the system refuses, or the choice cannot be read (the login then stays as the
   system has it), the installer warns. When the system does not say how it has it either, no start changes the login. Under WSL2 it is WSL's start that opens Brain, not Windows' (Q-78).

   **Each data folder has its own service** (#383), and whose a service is, is told by the data folder its file names. The installer
   never takes another folder's: where that one has the default name, the standard folder gets a name from its address too. A name
   other than the default is recorded in `<data>/service.env` (`BRAIN_SERVICE`), for the launcher.
   - *The move.* Before #383 every folder had the default name. An update inside Brain keeps the service's name, and the launcher
     goes on using it; the next install stops it, takes its file away just before the new one takes its place (so no login finds two), and keeps
     the login as he chose. Cut in between, Brain opens by the icon, and the next install ends the move. A version from before the
     names, installed again, gets the default name back, or runs with no service where another folder has it, and this folder's own goes
     then too: that version's launcher could neither stop it nor keep it from login.
   - *A service of the default name that is loaded with its file gone*, met by another folder that has no name of its own yet, is this Brain's
     or another's: nothing tells. The installer stops before it moves anything and asks for a restart of the computer; an update, a restore and Desinstalar
     refuse, as below. With a file there that names no folder, it names the file and asks him to delete it first. A file another program
     saved again (tabs in the plist, `Environment=` with no quotes) still names its folder, to the installer and the launcher alike.
   - *Two files that name one folder* (an installer from before the names, saved and run again): Desinstalar removes both, and never one that
     names another folder or cannot be read.
   - *A service of a folder that is not there now* (he moved it, or its disk is away) is left as it is, and the installer says so.

   Nothing touches a service whose file names another folder, or cannot be read: the icon, an update and Desinstalar start and stop their own Brain
   with no service, and where the file cannot be read a stop and a restart refuse; an update, a restore or Desinstalar then
   refuses before it touches anything, and says why.
6. Install the **app icon** and the CLI on PATH (§3): `~/.local/bin/brain3`, and `~/.local/bin/brain` too when no other
   program holds that name, there or anywhere on PATH (Brain 2's CLI does, B-10). Each is a small script that runs the
   release's `bin/brain` with the service's Ruby, so no Ruby on PATH and nothing of the owner's shell is needed.
7. Wait for `/up`, then run `brain3 open`, which opens the browser on a one-time session link (§3). That leads to the
   setup wizard on first run.
8. Print one line ("Brain 3 instalado. Abra pelo ícone Brain 3.", or "Brain" in both places after the switch, B-10)
   and exit 0. The release says which (`brain3 icon name`), from the switch's journal in the data folder.

**Every step is logged** (B-06) with start, end, the command, the exit code and the tail of stderr:

- macOS: `~/Library/Logs/Brain/install-<date>.log`;
- Linux and WSL2: `${XDG_STATE_HOME:-~/.local/state}/brain/install-<date>.log`.

Beside the log, `last-install.txt` holds the run's status for the wizard's card: the result, the step, its message,
the version, the system, the architecture and each step with its state and seconds, with the home folder written as
`~`, the user's name left out, and nothing from the environment.

On failure the installer prints the step that stopped, its last error line, the log path and the one command to
retry. The wizard shows the same card, with "copiar diagnóstico". The diagnostic replaces the home path with `~`,
leaves out the environment and secrets, and includes the version, OS, architecture, each step with its state and
duration, and the error.

`BRAIN_INSTALL_NO_OPEN=1` finishes without opening a browser, for CI and agent-assisted installs. `BRAIN_DATA_DIR`
and `BRAIN_APP_DIR` move the two folders, `BRAIN_VERSION` picks a release, and `BRAIN_RELEASE_URL` names a folder
holding one release's assets (`file://` included): the clean-install jobs build a release from the commit under test
and install from it, so they never wait on a published release.

Brain is served over plain HTTP on loopback, so production forces TLS only with the preview switch
(`BRAIN_PREVIEW=1`); the installed Brain reads its credentials from the data directory, and Bootsnap caches there
too. The installer ignores an exported `PORT`, `BINDING` or `BRAIN_PREVIEW`, writes its log and files for the owner
alone, and opens the browser without ever logging the one-time code; a code no browser received is deleted. The service's
environment sets `BRAIN_PREVIEW` and `BRAIN_PREVIEW_HOSTS` empty, and is also kept in `<data>/service.env` (0600) for the
icon's start where no service manager answers.

## 3. The app icon (B-03)

Brain 2's icon and behaviour are kept. Until the switch every name is Brain 3's (B-10, §7), because Brain 2's own icon
is `Brain.app` and its CLI is `brain`; after it the icon is **"Brain"**, and "Brain 3" again after the way back
([`09`](09-import-from-v2.md) §4). What the app is called now is read from one place, the newest journal of the switch
(`Brain::AppName`): by the icon, the messages, the manifest and, through the release's own command, the installer. So an
install or an update after the switch keeps "Brain", and one on a computer that never switched never takes it. Before the
switch:

- **macOS:** `~/Applications/Brain 3.app`, with Brain 2's icon.
- **Linux:** a `brain3.desktop` entry in `${XDG_DATA_HOME:-~/.local/share}/applications`.
- **Windows (WSL2):** a "Brain 3" shortcut on the Windows desktop that runs `wsl.exe -d <distribution> -e
  ~/.local/bin/brain3 open`, with Brain 2's icon beside it in `%LOCALAPPDATA%\Brain 3`; the Windows browser opens through
  `wslview` (B-05).

Each icon carries a mark of Brain 3's (the bundle ID `app.brain3.launcher`, `X-Brain3-Launcher=true`, the shortcut's
description). The installer rewrites its own icon on every run and leaves one of the same name without the mark, with a
warning; after the switch the icon is then "Brain 3", so one of ours always opens. There is one at a time: once the icon
of the name of now is in its place, ours of the other name goes. It is written where he keeps it: in the system's
Applications if he dragged it there, or on his Linux desktop (the XDG folder, whatever its language), and in its usual
place when there is none. A folder closed to Brain keeps the icon as it is, and an install warns. One that leaves is
renamed out of sight first and deleted after, so a kill never leaves half an app that nobody knows. The marks, the file `brain3.desktop`, the folder in
`%LOCALAPPDATA%`, the service's label, the bundle IDs and the command `brain3` are no names, and never change. The art is
the release's `public/icon.png` (the `.icns` is built from it at install), plus a prebuilt `.ico` for Windows in
`lib/brain/launcher/icons/`.

`brain open` (the `brain3` command) is what the icon runs. It reads the port the installer recorded in `<data>/port`,
and does four things, in order:

1. **Start the service** if `/up` does not answer: `launchctl kickstart` (or `bootstrap`, if the agent was booted out),
   `systemctl --user start`, or, with no service manager, Brain started detached with the environment the installer
   recorded in `<data>/service.env` and nothing of the caller's. A restart there first stops the Brain its pid file
   names; as in the installer, one that exited but is still a zombie, which nothing reaps in a container with no init
   (issue #277), counts as stopped. With "Iniciar com o sistema" off (§2 step 5) the icon starts Brain all the same, for this
   session, and the choice stays off (Q-64); so do an update's and a restore's restart.
2. **Ask for an update check in the background** (§5): the release's `bin/rails brain:update:check`, detached, when the
   release has it (P8-05 adds it). Opening never waits for it, and its failure changes nothing. The installer's own
   `brain3 open` skips it (`--no-update-check`), and skips asking the browsers for their tabs too (`--no-focus`):
   that takes macOS's Automation consent, a prompt §1 does not allow during the install. The icon asks, as Brain 2's
   did, and macOS names Brain 3 in the prompt.
3. **Focus the Brain that is already open**, reusing the existing browser tab where the platform allows it.
   Otherwise open a new tab with a one-time session link. On macOS, ask each running browser instance by its process
   ID (JavaScript for Automation, `SBApplication` by pid) and skip headless instances, which have no window. Asking
   by application name (`tell application "Google Chrome"`) reaches whichever instance macOS picks, often an
   agent's automation Chrome, and opens a new tab on every click (Brain 2 2.65.1). Safari and the Chromium family
   are covered. The default browser is asked first, and a browser that is not running is never launched.
   - A Brain tab that shows the sign-in page (its session is gone) gets the one-time link in that same tab.
   - With no tab, the installed app's window (below) gets the link, through Launch Services; without one, the default
     browser does.
   - Linux and WSL2 have no way to ask a browser for its tabs, so `brain open` opens the link there every time.
4. Return immediately. The update never blocks opening, and neither does a browser an opener started: every tool
   `brain open` runs is bounded by its timeout, and `xdg-open` and `wslview` run with their output and errors on
   `/dev/null`, so the browser they start inherits no pipe to hold, `brain open`'s or its caller's.

**The one-time code** is handed over out of sight (spec/01 §8). It is minted into `<data>/launch-code` (0600), never
printed or logged, and never put on a command line where the platform allows it:

- On macOS the link travels inside the script osascript reads from its stdin, and Launch Services passes it to the
  browser by Apple Event, so no process list ever shows it.
- Under WSL2, `wslview` and the Windows browser take what they open on their command line. They get the path of a page
  in the data folder, the owner's alone (0600), that sends the browser on to the link; the command line shows only that
  path.
- On Linux the link goes on `xdg-open`'s command line, as P8-02's installer did. A page would keep it off, but the
  browsers Ubuntu ships are snaps, and a snap reads no hidden folder of the home (snapd's `home` interface), so it could
  not open a page in `~/.local/share/brain`; there is no place that is both the owner's alone and visible to a
  confined browser. The code is good for one attempt and is voided when unused.
- Once the browser redeems the code, or after 120 seconds, `brain open` deletes the page and the code, unless a later
  launch already minted another.

**The installable app (Q-12).** Brain is also a PWA, so the owner can install it from the browser and get a window of
its own, with no address bar and its own icon in the Dock, the Start menu or the launcher. It is Rails' own PWA
support (`rails/pwa#manifest` and `#service_worker`), served by the same `127.0.0.1` service. There is no Electron and
no native shell, and there is nothing to package per platform.

- The manifest names the app Brain 3 until the switch and Brain after it (B-10), with Brain 2's icon (`/icon.png`,
  512 px, also the favicon and the `apple-touch-icon` Safari reads), `display: standalone`, and `/` as its `start_url`, `scope` and `id`. It sets no colours.
  Those three never change, so the window he installed is the same app after the switch, on the computer and on the
  phone. Its name there is the browser's to change: Chrome and Edge read the manifest again when the app opens, and may
  take the new name by themselves, ask him, or leave it in the app's menu, by their version; Safari's Dock app and the
  iPhone's home screen keep the name they were added with. Brain says so before the switch, and asks for no second
  install.
- The service worker caches nothing of the owner's. It keeps only the offline page, "O Brain está parado" (`/parado`),
  and the stylesheets that page links, and shows it only when a page cannot reach the service at all: every answer the
  service gives, a 401 included, passes through. The page says how to start Brain (**The window starts Brain**, below) and asks
  for Brain every five seconds, so the window comes back by itself once Brain is up. Until then nothing on it moves: it reloads by the clock only where scripts are off
  (WCAG 2.2.1). Each release names a
  new cache and drops the old one, and so does a computer that gains or loses the window's address.
- The manifest, the service worker and `/parado` answer without a session. A browser fetches the manifest without
  cookies, the worker fetches the offline page the same way, and an installed window with its own cookie store has no
  session yet when it reads them. None of them shows anything of the owner's.
- Installing is the owner's own click in the browser. Brain offers it in the wizard step "Instalar como app" (§4) and
  in Configurações › Aparência, with each browser's path: Safari "Adicionar ao Dock", Chrome and Edge "Instalar".
  Firefox installs web apps on Windows only (since 143, "Adicionar aba à barra de tarefas"; its window keeps the address in
  sight); on macOS and Linux it cannot, which is said plainly, and the icon still works. Another browser first needs Brain open in it, signed
  in, so the list of the others begins with that: default browser, Brain's tabs closed, the icon. Safari's window gets its session
  the same way, since `brain open` brings an open tab forward before it looks for the app, and finds the app by the name Brain 3, and by Brain too after the switch. Both places render one
  panel (P8-04g): the two windows side by side, the way of the browser that asks (its brands, else its user agent; one
  Brain does not know gets general words), the others closed below. Where the browser offers its own window (Chrome, Edge),
  "Instalar o Brain como app" (`i`) opens it, and is on the page only while there is an offer; the browser makes one once per full load, so
  it is kept while the document lives. The panel says when he is already in the app's window, when the browser says it is
  installed (the manifest names itself in `related_applications`, which Chrome and Edge 140 answer), and when he closed the
  browser's window. Brain stores none of it. Safari and older browsers do not say whether the app is there, so the words do.
- The icon stays. It is still what starts the service and applies updates (§5). When the installed app exists,
  `brain open` focuses or opens its window instead of a tab, where the platform allows it. On macOS it finds Chrome's
  and Edge's web apps by their start URL (`CrAppModeShortcutURL` in `~/Applications/Chrome Apps.localized/` and
  `Edge Apps.localized/`), and Safari's by its bundle ID and name, and opens the session link in that app.
- **One icon is enough (B-19).** The owner's session outlives the browser: 400 days from the last answer that changed it. So the installed
  window opens signed in by its own icon, and starts Brain when it is stopped. The installer's icon is for who uses a tab, and the
  way out when the window's own does not work: it also says why Brain does not open.
- The installed window must keep the owner signed in. Chrome's and Edge's web apps share the browser profile's cookies.
  Safari gives an installed app its own cookie store, so `brain open` hands that window its own one-time link. Each
  browser's install, and the window's session after it, is checked by hand on a real machine (P8-03's checklist).

**The window starts Brain (B-19, P8-03b).** "O Brain está parado" has one control, **"Ligar o Brain"**: a plain link to an address
that this computer's system hands to a program of Brain's (`Brain::Launcher::StartLink`; the readings are in
[ADR-0008](../adr/0008-packaging-and-distribution.md)'s P8-03b Amendment). The page is served with nothing behind it and the worker keeps no script but the
few lines in the page that ask for Brain, so its control is a link. It takes the focus, so Enter presses it.

- **The address** is `brain-` and 12 letters made from the data folder's place (and, under WSL2, the distribution's name): two data
  folders have two, and each window starts its own Brain.
- **What the press runs** is `brain start`: this Brain's service, started as the icon starts it (step 1), and nothing else. It opens no
  tab or window and mints no code. Any site may call the address, so the program reads nothing of what comes with it, and none of it reaches a
  path, a log line or another command. It does nothing when Brain answers, when another start is on its way (the icon and the window share one
  lock, `<data>/tmp/start.lock`), and while an update, a restore, an import (§5) or a reinstall holds Brain closed. It shows nothing on the screen: a
  failure is a line in `<data>/log/launcher.log`, and the page sends him to the icon, which explains.
- **A reinstall holds that lock too**, from before `script/install` stops Brain until Brain answers (`hold_starts`): a press or a click on the
  icon in between would bring the old Brain back, on the port the installer is choosing or over `db:prepare`. The window waits on its page, and
  the icon waits for Brain up to its two minutes. The lock is a descriptor of the installer's own shell, so it goes with the installer, however
  that ends, and never locks him out: after one that failed or was killed, the icon and the window start Brain as before. A start that is
  on its way ends before the installer stops Brain; if it does not in 130 seconds, the installer says so and changes nothing. A disk
  with no locks (some network homes) holds nothing back, for anyone.
- **Where it is registered**, in the user's own account and with no `sudo`. Everything is in `<data>/start-link/`:
  - macOS: a small `Brain 3.app` there (`Brain.app` after the switch, with the same address and bundle ID), told to Launch Services (`lsregister`), with no Dock icon. It is not the icon's app;
  - Linux: `~/.local/share/applications/<address>.desktop`, hidden from the menus, made the address' default with `xdg-mime`;
  - Windows (WSL2): `HKCU\Software\Classes\<address>`, which runs `wsl.exe -d <distribution> -e <data>/start-link/start`.
- **When:** at the installer's step «Instalar o ícone e o comando», a second run included, and each time the installed Brain starts, since an update
  inside Brain runs no step of the installer. Under WSL2 the service may not reach Windows: then the icon registers it at its next click.
- **The page offers the press only where it was registered** (`<data>/start-link/address`, written last). In a checkout, in the demo, in the
  preview and where the system refused, it has the words it had: open Brain by the icon. An installed window learns of the change the next time it
  opens with Brain up.
- **After the press** the browser may ask whether to open another program. The words under the control say so, that Brain takes some
  seconds, that during an update or a restore he only waits, and that the installer's icon is the way out if a minute goes by.
  The link opens in a frame nobody sees: a browser that does not know the address would leave the page for its own error, and he would stay
  there with Brain up.

## 4. The setup wizard (B-13)

The setup wizard is called "Configuração", never onboarding. It is a page per step, and each step that does work is
a live job (E-12). Skipping a step that carries information creates a visible task (U6). Every step stays reachable
later from Configurações › Visão geral (U9).

These are Brain 2's steps (`brainlib/setup.py`, `WEB_STEPS`), with the same ids, names and groups, minus "A
conversa" (B-13):

| Group | Step (Brain 2 id) | The owner | Brain |
|---|---|---|---|
| Você | Boas-vindas (`inicio`) | chooses: new Brain · import from Brain 2 ([`09`](09-import-from-v2.md); `brain2_import`'s wizard-step entry, which Continuar turns on; it leads to Importar do Brain 2, P9-01b) · look at the demo | "look at the demo" opens a separate, throwaway instance with the bakery data, never mixed with the owner's, deleted when closed (P-17) |
| Você | Você e sua rotina (`voce`) | name, how to be called, role, e-mail; **work shifts**, several per day if needed (B-14) | creates the owner `Person`; time zone from the machine, always (B-14) |
| Você | Sobre você (`sobre`) | free text, **or an uploaded file** (an onboarding document, a CV, a role description) | the file becomes an original; the agent proposes the profile; the owner applies it (C-10) |
| Conexões | Seu agente (`agente`) | picks a detected agent or "outro" | Conectar + "testar agora" ([`07`](07-agents-and-pipeline.md) §6) |
| Conexões | O que você quer usar (`extensoes`, new) | picks the official extensions, one sentence each, with Hindsight and the agent's sources checked (N-09) | turns the chosen extensions on with their chains; the steps after it show only what the choice needs (U7) |
| Conexões | Conectores e fontes (`conectores`) | picks what the agent may read | `Source` rows; the read tools allowed |
| Conexões | Memória (`memoria`, shown when `hindsight` is chosen) | none / embed / full; providers; models per operation; **the provider keys, on the line of the provider that needs one** (P-09: the old "Chaves e portas" step is merged here, with Configurações › Memória's layout). Choosing a cloud provider is the consent (P-10) | the error-proof runtime contract ([`05`](05-memory.md) §1); keys are `Credential` rows, write-only. The Google connector check lives in Configurações › Conexões and the doors in Configurações › Portas (both start off) |
| O cérebro | A máquina (`maquina`) | Auto-sync times; start Brain at login | recurring schedule; login service and container runtime checks |
| O cérebro | Instalar como app (`app`, new) | installs Brain as an app from the browser, or skips | detects the browser and shows its path; checks that the installed window opens signed in (§3, Q-12). Skipping creates no task: the step carries no information |
| Começando | Objetivos e projetos (`planejamento`) | three ways, as in Brain 2: **describe** the goals in words, **upload a file** (one-pagers, plans) for the agent to read, or **build by hand** in Brain 2's tree editor (goal → project → deliverable, with the legend on every way) | files become originals; the agent's draft is shown before it lands in the tree; the owner approves the tree (structural gate) |
| Começando | Pronto (`pronto`) | no key card and no "Guardei": the backup has no recovery key (P-20) | what is on and what is off, and the first three things to do |

**How it opens, and where it resumes** (P8-04a, [ADR-0031](../adr/0031-the-readings-of-the-setup-wizard.md)):

- The launcher's link opens it while Brain has no owner `Person`, and Início otherwise. Atualização, when the launcher names
  it, wins. Início never redirects, so "Sair e continuar depois" leaves. A database that cannot be read opens Início.
- While Brain has no owner, every page of the shell has "Continuar a configuração" (`q`) in the sidebar's foot, where the owner's
  name goes later; the icon only brings an open tab forward.
- `/configuracao/<id>` is a step. `/configuracao` goes to the step the owner saw last in his browser's session, which the
  launcher's new session keeps; without one, to Boas-vindas while Brain has no owner and no work in it (a person, task, goal,
  decision, win or original), and otherwise to the first step that still lacks what only he knows.
- Nothing stores that a step is done. `voce` is settled when the owner, his profile and one shift exist; `inicio` asks for
  nothing. Each later step adds its own line here. A step is listed once it is built (N-13).
- `app` asks for nothing, so it is always settled: "Agora não" (`u`) and Continuar both go on, with no task. An extension's
  step comes after the connections and before the steps about this computer.
- `voce` needs a name, how to be called and one shift, and an e-mail that is one, if he gives it. Continuar writes his
  `Person` (how he is called, with the full name as an alias) and his `Profile` together. Only he may, in person, and it is no
  command. Sent again, it corrects both. Shifts are saved as he adds them, by `settings.shift_add` and `settings.shift_remove`.
- `maquina` (P8-04f, the owner's pick B of `wz-maquina`) asks for nothing he alone knows, so it is never missing. It has:
  - the Auto-sync's switches and times, by Rotina's own commands, over a drawing of his first working day: its shifts, and
    each time, dimmed while the Auto-sync is off;
  - "Iniciar o Brain com o sistema" (§2 step 5): his in person, no command, in the history with an undo. Brain changes only the
    service whose file names its own data folder. Anywhere else (a checkout, a preview, a second data folder, no service
    manager) it draws no switch and says why: "Neste computador o Brain não liga sozinho: abra pelo ícone.", or that another
    folder's Brain has the service and the icon, or that the service's file cannot be read. The switch shows what
    the system will do at the next login, and the card says so when he had turned it off; turning it off again asks the system
    again. Under WSL2 the card and the answer say that it is WSL2's opening that starts Brain;
  - "Conferir a máquina": a live job, one at a time, that reads the login service, the memory's container (skipped while memory
    is off), the disk and the clock, in Saúde's words, and changes nothing.

**Sobre você, and Pular** (P8-04b):

- `sobre` is settled when the profile has its "about", or when he gave the step an original that he did not discard.
- It asks three short questions, takes up to five documents of 32 MB, or both. Continuar keeps the answers as one original
  and each document as another, with the source "configuração: sobre". One event (`setup_given`, with an undo) names every
  original he gave, one Brain already had included, since the same bytes record nothing when they come again: the step's
  list, whether it is settled, the documents of the task it closes and what the agent reads all come from it. Nothing here
  writes the profile. A refusal says everything at once and keeps what he typed.
- "Pedir a proposta" (`p`) keeps the same form and starts the live job `setup_draft`: the first connected agent Brain can
  restrict, unattended, with a token of its own that ends with the step. It follows the prompt `profile` on the newest 20
  originals of the step, which asks for a proposal and nothing else; its token is any unattended run's, so it could write
  what such a run may, and never an act of the owner's. A second one waits until the agent of a canceled one ends. The
  proposal shows on the step, as on Configurações › Perfil, and he applies (`a`) or discards (`x`) it there, by the same
  commands. With no agent, the step says so and what he wrote stays kept.
- **Pular** (`u`) is on every step that carries what only he knows, but `voce`, whom the task needs. It leaves one task of
  his (`mine`, origin "Configuração", `link` to the step: "Completar seu perfil" for `sobre`). While that task is open, a
  second press or tab finds it, its page has the step as a link, the step says which task it became, and the resume passes
  over the step. Doing the step and Continuar closes the task, with the newest 20 originals as its documents; Pular after
  that opens a new one. An agent's task with that link, or one he linked by hand, is not the skip's and is never closed by
  it. With no owner yet, Pular is refused.
- **Configuração guiada**, on Configurações › Visão geral, lists every step with where it stands (feito, falta preencher,
  pulado with its task, nada a preencher) and a link. **Início** has a banner, "A configuração não terminou", while there is
  no owner (Q-60 A).

**Seu agente, and O que você quer usar** (P8-04c):

- `agente` has three stages, one open at a time: Procurar, Escolher, Conectar e testar. Detection highlights and never picks,
  not even the only agent here (U4). An agent Brain already works with is his earlier pick, and the step opens on it.
- Conectar and Testar agora are Configurações › Agentes' own acts, with the same scopes and skills on the form; `return_to`
  brings him back to the step, a refusal too. "Outro agente" gives the address and a token, as there.
- `agente` is settled while an agent is connected, or while a token he made at "Outro agente" is active; the token's record
  says it came from there, and one from a terminal does not count. Visão geral, the list of steps and the resume read this.
- The last stage's ✓ and words, and Continuar, read the agent he picked. Once that one is connected (for "Outro agente", its
  token made), Continuar closes the task a skip left ("Conectar seu agente"). While it is connecting he may go on, and that
  task stays open until he comes back. Otherwise Continuar says what is missing.
- `extensoes` shows a card for each official extension of the release, but the import, which Boas-vindas offers; a package or a
  native extension is not there. It informs nothing, so it cannot be skipped.
- On the first visit the memory and the sources the agent reads come ticked, but for one he turned on or off before.
  Repositórios git, which Brain reads itself, does not. Once he answered, with nothing too, nothing is ticked for him again.
- Ticking one ticks what it requires and says so. Continuar turns the choice on in one act: the server works the chain out
  again, all of it goes on or none, one Desfazer takes it back, and doors stay closed. The answer is on record
  (`setup_extensions_chosen`).
- An extension that is on goes off by the dialog of Extensões alone (Q-63 A), and one that would take another memory
  provider's place, or bring a text he has to read, goes on by its own. Both come back to the step.

**Conectores e fontes** (P8-04d, ADR-0031 items 33 to 37):

- `conectores` shows a card for each kind of source of the extensions that are on, with an example of what would arrive, and none
  ticked (Q-62 A). The document a record links to is not among them: its link lists it.
- Ticking one and Continuar lists it, by what to read there, in his words, and its short name, as Nova fonte does, or a repository by its folder, as Repositórios does: their
  rules, their words, one Desfazer for the press. All that he ticked is listed or none, with each refusal beside its card. What he typed
  and not ticked is refused in words. What he has already is shown, and changes on Fontes and on Repositórios.
- The step says that his agent reads, by its own connectors, and that he connects each account there; Brain signs in to none (ADR-0007).
  It says that Auto-sync does not read by those connectors yet (Q-70): the agent reads them when he is with it. It names the kinds whose
  reading tools Brain does not know for any agent of his, by Fontes' own rule: they may be listed, and nobody reads them until he names
  the tools on Fontes. With Repositórios git alone it says none of this, since Brain fetches those itself.
- While Google is on, Conexões' own Sondar is here too, and comes back here. It says which agent answered, when, and of each kind whether
  every tool that reads it was there; that the one that answered is not connected now; or why no agent can answer. The answer is of that agent's connectors: with another one
  connected too, it says that the other may have others. A check that failed, was canceled or named no tool of Google's takes no earlier answer away.
  Nothing it says holds what he lists. The other connectors have no check.
- An extension that is off is named with what it reads, what of his stopped with it, and the way to turn it on, which comes back here.
- The step is settled once he has one source of an extension that is on, read or not, or a repository while Repositórios git is on.
  Otherwise Continuar asks for one, or for Pular ("Escolher o que o agente pode ler"). With no such extension on it asks nothing: no Pular, and
  Visão geral says there is nothing to fill in.
- What he typed and ticked stays in that tab until it is listed, through Voltar, Sair, a dialog, a refusal and another's write.

**Memória, and the failure card** (P8-04e, ADR-0031's items about memory):

- `memoria` is there only while a memory extension is on. It is Configurações › Memória's own cards (mode, providers, keys, what
  leaves the machine), with the same commands; `return_to` brings him back, a refusal too. No mode is his before he picks one.
- On an Intel Mac it offers no memory, or the cloud's embeddings, with the local ones off and why (spec/05 §3, P5-12).
- Until this computer has had the server, a change made here is only saved, and Instalar a memória puts it to work. From then on,
  and always on Memória, a change starts the job that applies it. A change while a memory job runs is refused before anything is saved.
- Instalar is the owner's press on this page, never a command: the system may ask for his password. It is a live job, one at a time.
- The step is settled when he chose none, or when the last job that changes the server ended well on this computer. The page and
  Continuar ask more, whether the server answers now: not chosen, off, not installed, under way, stopped halfway, failed, canceled,
  ready, not answering. Ready or off, Continuar closes the task a skip left. Under way, not answering, failed, stopped or canceled, he goes
  on, told so, and the step and that task wait. With no mode chosen, or nothing installed, Continuar says what is missing.
- A failed update (Atualizar) is not the step's: the server it found is back, and Memória tells it. Another memory job at work is named
  on the step with a link, since it keeps his changes, but turning memory off, waiting.
- A job that failed shows the failure card: what happened, what to do now, what was not lost, and Copiar diagnóstico, whose
  text he can read first (`Setup::Diagnosis`, Q-68 A): version, system, architecture, each step with its end and seconds, the
  error, and the installer's last run from `last-install.txt` when there is one. It leaves out every key Brain keeps, whatever
  is shaped like a key, addresses, e-mails, home folders, the computer's user and the owner's name.
- After a failure he may always install again, a new job from the first step. Tentar de novo, which resumes the failed job at its step,
  is there only while his choice is the one that job began with, a key included, and what failed is not an earlier step's to install
  (no containers' runtime, no LM Studio). Neither is offered over a server of another version, which only Atualizar moves (spec/05
  §1): the step sends him to it.

**The demo** (P-17, P8-04j, P8-04l, ADR-0031's items about the demo):

- `bin/brain-demo`, a process of its own, makes and serves it: a whole Brain in production mode with the bakery's data, on a
  free loopback port between 20000 and 32000. The owner's Brain only starts that program, reads what it says and asks it to
  close. Only the owner may, in person; there is no command, and one demo runs at a time.
- **All of it is in one folder**, `brain-demo-<whose>-<random>` in the system's temporary folder, closed to other users: its data,
  home, scratch and log. Its programs start with none of the owner's Brain's environment, only the few variables
  `Brain::Demo::Environment` names, so no key, token, data folder, memory server or agent of his reaches it.
- **It ends** when he closes it, after four hours, when it stops by itself or when its program is told to end; the folder is then
  deleted. But for a draft's preview (below), it outlives a restart of the owner's Brain, but under systemd, which ends all a service
  started: the next start then deletes it. If its program is killed, the demo's Brain ends with it.
- **Only a proven folder is deleted**: the name, a real folder of this user closed to the others, and a mark inside with that name
  and that folder's inode. One in use never is: two locks, which the system drops when their processes die, say so, never a pid.
  A leftover is deleted when the next demo opens, when he closes it, or when Brain starts.
- **One that died is told** (`Demo#state`), whatever ended it, a full disk or a kill included: `failed`, with the step, when it never got
  ready, and `ended` when it was ready. One that cannot be made ready gives its room back before it says so. Closing needs no
  room: it takes a file away. A folder that will not go after a closing is a leftover, not a failure to open.
- **A Brain that is the demo** (`BRAIN_DEMO=1`, set only by that program) refuses what reaches past its folder (`Demo.refuse_inside`):
  every call out, loopback included, every live job, Trazer para o Brain, another folder for the copies, extensions other than
  the bakery's, developer mode and Mostrar na pasta. It is no installed Brain, so it has no update, restore, uninstall or login
  service.
- **The demo cannot reach the login service**, whose name every Brain of a computer shares, so a call from it would stop or restart
  the owner's. Its PATH is a folder with `df` and `ps` alone, so there is no `launchctl`, `systemctl` or `schtasks` to be found,
  whichever code asks for one by name; none is asked for by its whole path, but `open`, which starts OrbStack in a live job.
  `Brain::Launcher::Runner` and the updater's and the uninstaller's spawner refuse too, and a native
  extension's restart leaves the release's `tmp/restart.txt`, which the owner's Brain follows.
- **A preview of an extension** (`brain extensions preview`, [`11`](11-extensions.md) §10) is this demo with one step more,
  `package`: the package that was judged, in the demo's own folder, turned on after the bakery is there. Besides the
  bakery's, a demo has only it and the official extensions it requires. It has a name of its own, so it is neither the card's demo nor closed by it, and it ends with its command.
  One opened on Criar com seu agente (P7-06f) is the card's demo with the draft on: one or the other at a time, and either page enters and closes it. Unlike the bakery's own, it ends with the Brain that opened it, stopped, restarted or killed, and the card and the band say so.
- **The card**, "Ver a demo", is the last on Boas-vindas, but in a demo and in the preview. With no demo it has Escolher, and Continuar
  opens one. Then it says where the demo stands (`Demo#state`), and its buttons follow: the step it is at, with Cancelar (`x`); ready,
  until when it lives, with Abrir a demo (the card's letter) and Fechar e apagar (`x`); closing; the step it failed on, or that it
  stopped by itself, with Tentar de novo or Abrir outra (the letter) and Apagar o que sobrou (`x`). It follows the demo by itself, and
  Continuar goes on with the setup meanwhile. Where there is no built release it says so and offers nothing; with no room
  to begin, a toast says so and the card still offers it.
- **The way in.** Abrir a demo answers, in a new tab, a page that takes that tab to the demo by itself: the policy's `form-action
  'self'` stops a form whose answer leads to another port. The link has a one-time code (`LaunchCode`, in the demo's folder), at the
  name he reached his Brain by; the page is kept nowhere, sends no referrer, and the code is in no log. Two presses before the first is
  used give the same code, and who is already in stays in. If the browser blocks the tab, the card says what to do.
- **The band**, "Esta é a demonstração. Nada aqui é seu.", begins every page of the demo, the setup's and the signed-out one included,
  with until when it lives, in his own time zone, and Fechar e apagar, which asks once (Apagar agora) and whose answer is the demo's last page. It stays at the
  top of the window, and what the page scrolls to stops below it. Every tab of the demo is named "Demonstração · " and its page. The
  demo has no manifest and no service worker, so no app and no "O Brain está parado" stays behind it.
- `script/install` clears `BRAIN_DEMO` from its own shell and sets it empty in the service, as it does the preview's switch.

**Objetivos e projetos, by hand** (P8-04h):

- `planejamento` is settled when the plan has a goal. The step lists what the plan has already, each goal with a link; changing it
  is Planejamento's.
- The editor is a tree of lines: goals (title, why, by when), their projects (title) and their deliverables (title, by when).
  Nothing the model computes is a field, and one sent anyway is refused. Blank lines are left out. A line with something in it or under it
  and no title is refused, as is a title a goal that is not finished has already, or a sibling in the tree, whatever the case
  and the accents. Limits: 20 goals, 20 projects a goal, 50 deliverables a project, 200 lines in all, and the lengths of
  `plan.add_goal` and its kin.
- Aprovar e criar (`c`) and Continuar open **one structural gate** with every line that will be written, each date as Brain read
  it. His yes binds those lines, and is judged again as they are written: a title that another tab gave a goal meanwhile
  is refused beside its line. The tree is created whole or not at all, by the same methods as the commands, with one
  `PlanChange` for each goal and project, all with his reason. An agent has `plan.add_goal`, `plan.add_project` and
  `plan.add_deliverable`, and no command for the tree.
- One Desfazer takes back the tree, his approval and the closing of the skip's task, together. It is refused, whole, once
  anything in the tree changed or anything rests on it, whoever did it, and the toast names each code and what happened to it
  (spec/02, "Undoing on the plan"). Later, each goal and project has its own undo, and a goal taken back comes back whole.
- What he typed stays through a refusal, Cancelar, another's change and leaving the step, in that browser tab, until the tree is made.
- Continuar with nothing typed goes on when there is a goal; with none, it asks for one or for Pular.

**Objetivos e projetos, drafted by his agent** (P8-04i, ADR-0031 items 28 to 32):

- Three cards begin the step, none picked for him: Descrever, Subir um arquivo and Fazer à mão, which is picked by itself when there
  are lines of his in the editor. Only the owner, in person, asks; there is no command.
- **What he has not sent stays in that browser tab**, through every way out of the step, until it is sent. Of a file only the name can stay,
  and the page says it was not sent. Continuar stops once when there is something not sent, and pressed again goes on without it.
- **What he gives is kept first**, as an original of this step, and the page says so whatever stops the request. It may be his words,
  a PDF or a text file, of up to 7,000 characters of text, read whole or not at all. An empty file, another kind and a description too
  long are refused before anything is kept. A text file may be UTF-8, UTF-16 or Windows-1252. One whose text turns out too long, or has
  letters Brain cannot read, stays in Documentos, and the page says why
  no agent was asked. The last five things he gave are listed, each with Pedir o rascunho deste.
- **The agent has no tool and no way to Brain**: no MCP server, no token, and his own hooks are off (`Harness::Restriction::NO_TOOLS`, as the
  probe of a connection). His text is in the prompt, as data between two marks drawn for that prompt. Only an agent
  that Brain can run with no tool is asked (Claude Code today). With none, what he gives is kept to be asked about later, and
  Fazer à mão is there.
- **Its answer is data.** One JSON document, or no draft: one cut short, unreadable, empty, over 200 lines or over 100,000 characters
  ends the job with words. A "por quê" or a day that is not written in what he gave is left out and shown as missing; a title that is
  not is marked "palavras do agente", and one he only says after a "não", "nem", "sem" or the like, "depois de um “não”". He is asked to check
  each line, since a true day may be on the wrong one.
- **The draft waits on its job, and is only shown.** Aceitar e ajustar à mão (`a`) adds its lines after his own in the editor, whose gate is
  still the only way into the plan; the marked titles are named over it. Pedir de novo (`o`) keeps it until another comes. Descartar (`x`) puts it out of sight, and it can be
  brought back. Once a tree is made after he took it, it is gone, though he looked at it again.
- Canceled, stopped, without an answer in time, signed out, over his account's limit and with no agent are each said in words.

**The frame's foot and its toasts** (P8-04k): every step has Voltar and Continuar in one place; on a phone they share the first line, and
Pular or Agora não goes under them. A toast stands beside the step, in the column of the steps, and on a phone at the end of the page with
room of its own, so a step's control is never left under one.

**Pronto** (P8-04k, ADR-0031 items 38 to 40):

- A line for each step but Boas-vindas, with what its records say now (`Setup::Summary`) and Alterar, which opens the step. The setup keeps
  nothing of its own for it: a step undone, a skip whose task was closed, an agent disconnected, an extension turned off, a source
  stopped or with no tools, or a memory server that went quiet is told as it is, whenever the page is opened. A job still at work is
  followed, and the page changes when it ends.
- **It says only what was seen to work.** An agent "respondeu ao teste em" a day, or no test of it ended; another agent's token was used on a
  day, or nobody used it; a source was never read; memory answered now, or did not. Whether Brain is installed as an app only the
  browser knows. What does not work yet is told as to come: text "vai sair" of the machine until memory answers.
- **Pendências**: each skipped step with its task, each one missing, what waits for him inside a step (a proposal, a draft, a failure), and
  the task of a step that went away with its extension. Each leads to the page that shows what it speaks of: an agent's to that agent,
  a source that failed or has no tools to Fontes. Portas and Conexões are named as things for later, never as pending.
- **Primeiros passos**: Documentos, whose words say whether his agent reads by itself, when he asks, or not at all yet; Revisão; and
  "Segure Shift", or Início where there are no keys (below 900 px).
- It has no key card and nothing to confirm (P-20), and asks nothing, so it holds nothing. Abrir o Brain (`⌘↵`) goes to Início. Nothing marks
  the setup as finished: Início's notice and the sidebar's Continuar a configuração last while Brain has no owner (Q-60), and
  Visão geral lists every step, this one as "o resumo dos outros".

Onboarding in the sense of teaching the app is a separate feature and is not in this plan.

## 5. Updates (B-08, B-15)

Configurações › **Atualização e Novidades** (the owner's pick B of `cfg-atualizacao`, "Versão em destaque"): the
installed and the available versions in big numbers, "Procurar atualização" (`p`) and "Atualizar agora" (`a`) beside
them, the live job's steps, how the last update ended, and Novidades.

- **The feed** is GitHub Releases of the public mirror, `https://api.github.com/repos/BVLCQ/Brain/releases`, read through
  Outbound (purpose `update.check`; assets `update.download`). `BRAIN_UPDATE_URL` names another feed of the same shape
  (https, or loopback for a fixture server, whose host and port are then the only loopback an update call may reach). The
  policy lets an update call reach only the feed's host, plus GitHub's own
  asset hosts (`github.com`, `objects.githubusercontent.com`, `release-assets.githubusercontent.com`) when the feed is
  GitHub's, over https; a redirect is followed by hand, each hop its own listed call, so a redirect to `http` or to any
  other host is refused. There is no setting to turn the daily check off, and it sends nothing of the owner's.
- **The check** runs daily (`Update::CheckJob`, unattended) and on every icon click (`bin/rails brain:update:check`, which
  `brain open` starts in the background, §3), and when the owner presses "Procurar atualização" or an agent
  calls `settings.update_check`, which any presence may. His press and the command are answered by the last look while it is under a
  minute old, and say so, unless that one did not reach the feed. It records what it found in
  `<data>/update/state.json`, never downloads a package, and says why in plain words when it cannot look: with no connection, or with a feed
  that answers with an error or with what is no list of releases.
- **An apply** is the owner's act, in person (no CLI verb, no MCP tool, no agent, no unattended run), from "Atualizar agora"
  on a Brain that `script/install` set up (a checkout has no `versions/` to switch). It is a live job (E-12) kept in
  `<data>/update/job.json`, not a table: the update restores databases, and a row would be restored with them. The page
  shows the steps resolving to ✓ or ✗, polls while it runs, and never locks; leaving the page leaves the job running.
  1. **Download** the platform's tarball, `SHA256SUMS` and, when they exist, `SHA256SUMS.sig` and `release_signing_passages.txt`, into `<data>/update/downloads/`.
  2. **Verify** `SHA256SUMS`' signature when a public key is configured (`BRAIN_UPDATE_PUBLIC_KEY`, a PEM file, else
     `config/release_signing_key.pem` of the running version, so each release's key vouches for the next): Ed25519 over the
     bytes of `SHA256SUMS`, raw or base64; with a key configured, a missing or bad signature refuses the release. When the key changed, the papers of passage say
     which key to ask for (below). Then the tarball's SHA-256 against that list. Any failure refuses the release with nothing unpacked and nothing changed.
  3. **Unpack** beside the current version, into `versions/.unpack.<id>` and renamed to `versions/<name>`: one top-level
     folder, no entry outside it, no link that leaves it, a `bin/rails`, the version the release names, the Ruby this
     Brain runs (a release that pins another Ruby is refused, plainly: installing a Ruby is not an update's job), and the
     key and papers that vouched for it, since they are all the new version will judge the next one by. A folder of
     that name already there is renamed aside, never written over.
  4. The rest is `bin/brain-updater`, started detached (in its own systemd unit under systemd) from the running version,
     which has to outlive the Brain it stops. The same program switches a restore ([`06`](06-doors.md) §6), and holds
     `updater.lock` while it does. Six rules, in this order, and nothing else is allowed on the owner's data:
     1. **Never migrate the live files.** With Brain stopped, each SQLite file of `<data>/storage/` is copied by SQLite's own
        `VACUUM INTO` (read-only on the source; no `-wal` comes with the copy) into `<data>/update/staging-<job>/storage/`,
        and the whole copy is kept as `<data>/update/backup-<job>/`. The new release's `bin/rails db:prepare` runs on the
        staging copy with `BRAIN_DATA_DIR` set to the staging folder, so the live path is not even named to the migration.
        If the migration fails, only the staging folder is removed (it is ours), `current` and `storage/` were never
        touched, the old Brain starts again, and the job ends `failed` with the reason in plain words. Nothing to recover.
     2. **fsync before going live.** Each migrated staging file, then the staging folders, are flushed before any rename that
        makes them live. On macOS a flush is `F_FULLFSYNC` (plain `fsync` only where a file system refuses it), for the
        data and for the journal alike.
     3. **Go live by renames only, journaled and flushed** (file and folder), in this order: `staged` → `storage_swapped`
        (`storage/` becomes `<data>/update/previous-<job>/storage`, the staging copy becomes `storage/`) →
        `current_swapped` (the relative link, renamed over the old one) → `started` → `done`. Each state is written after the
        renames it names. No copy and no delete is on this path.
     4. **Boot reconciliation only renames** (`Brain::Updater::Reconciliation`, run in Puma's config before the #218
        relocation and before any database opens). A journal between `staged` and `done`, whose updater is gone, is settled.
        Once the updater has taken the job over, gone means it no longer holds `<data>/update/updater.lock`: the system
        drops the lock when the process dies, and with a reboot. Before that (the app downloads and unpacks), gone means
        another boot (macOS `sysctl -n kern.boottime`, Linux `/proc/sys/kernel/random/boot_id`), or a pid that is gone, is
        a zombie (a dead Puma that nothing reaps in a container with no init, issue #286), or is this very process: a pid
        alone never says an updater lives. From `current_swapped` on, with the folders as the
        forward renames left them (`previous-<job>/storage` there, `failed-<job>/storage` not), it **goes forward**: the new
        code and the migrated storage agree, nothing moves; any other shape is not forward, and is refused (rule 6). At
        `storage_swapped` (or at `staged` with something moved) it **goes back by renames**: it journals `rolling_back`
        first, then `storage/` to `<data>/update/failed-<job>/storage`, the kept storage back, `current` back. At
        `rolling_back` (a way back, the updater's or its own, cut short) it goes on going back by the same renames, which
        see from the folders what is left; every way back ends the job `rolled_back`. Earlier, nothing live moved: the
        staging folder is set aside as `discarded-<job>`. It never copies, never deletes, never restores a backup. While
        the updater is alive and has Brain stopped (copying, with no journal yet, `staged`, `storage_swapped`,
        `rolling_back`), a Brain that starts opens nothing and exits cleanly; the updater ends those states before it
        starts a Brain itself. Settling takes `updater.lock` without waiting, once the job is judged abandoned, and reads
        the job again under it (#270): an updater that comes to adopt the job meanwhile gets nothing, one that holds the
        lock makes Brain wait, and the lock is let go before Puma goes on. A disk that refuses a rename or a write now
        (`SystemCallError`) leaves the journal as it stands for the next start, and is no refusal.
     5. **After health passes the job is `done`** and reconciliation never touches it again; a done job blocks no later
        update. If health fails inside the updater, it stops the new version, journals `rolling_back` before the first
        rename of the way back (not before the stop: a version still serving may take the owner's writes, and a kill there
        leaves `started`, which goes forward), goes back by the same renames (what the new version wrote in those seconds stays in
        `failed-<job>/`), ends the job `rolled_back`, and only then starts the old version, which boots on a job that has
        ended; if that version never answers, the outcome stays (the renames are done) and `start_failed` records it, which
        Atualização words and Saúde shows as an error until the owner has read it. A new version that will not stop, or a
        disk that refuses a rename on the way back, is no refusal either (#270): the journal stays as it stands (`started`, or
        `rolling_back`) with the updater's reason in `failure`, the lock is let go, and Reconciliation settles it (after a
        refused rename, or a way back it could not journal, the updater starts Brain for that, once its lock is gone). A
        job going forward that the updater judged failed is closed by the app like any other once this Brain is the plan's
        version and sound, keeping `failure`, which Atualização tells beside "Atualizado"; Saúde shows an error for any
        switch left open with its updater gone that the app would not close. If the updater dies after
        `started` and the new version is the one serving, the running app (`Update::Outcome.settle`) closes the job as
        `done` when its own version is the plan's and its Core is sound: what the owner wrote on the new version is never
        rolled back. The app does this only when the updater is gone, and the updater stands down when it finds the job done.
     6. **A refused boot never loops.** A state renames cannot settle (a folder is missing) ends the job `failed` with
        rollback `incomplete` and its shape in `refused` (`no_storage`, `occupied`, `mismatch`), and Puma exits 0, so launchd
        (`KeepAlive SuccessfulExit=false`) and systemd (`Restart=on-failure`) do not start it again; so does an error the
        settling itself raises (a disk that refuses even the job's file). `brain open` then says, in plain words, why Brain
        did not open and which folders hold the data, one text per shape (`update.refused.<shape>` in
        `config/locales/pt-BR.yml`), without a command to run; while an updater that holds its lock has gone quiet (past
        `STALE_AFTER`, which never overrides the lock), it says an update holds Brain closed; the icon
        shows it: on macOS the dialog carries the last line `brain open` wrote, on a Linux desktop a notification
        (`notify-send`, else a `zenity` dialog; with neither, only the log).

     Before it stops anything the updater checks that the unpacked release says the version the plan names. It restarts the
     service on the file as it is now (`launchctl bootout`, then `bootstrap`; `systemctl --user daemon-reload`, then `restart`) and requires the answering Brain to say, in
     `X-Brain-Version` on `/up`, the version it installed, and `brain:update:health` of the new version checks
     `BRAIN_UPDATE_EXPECT_VERSION` too, so an old Brain that stayed up never counts as a success. One that never
     answers ends the job as not started (`service`), not as a failed check (`health`). A service that will not
     stop, or a package that is not a release, changes nothing and does not stop Brain. `brain open` does not start the
     service while an update runs: it says so, and when Brain already answers it opens Atualização.
  5. **The journal** is the job's file, `<data>/update/job.json`: `journal` (the states above, `rolling_back` while a way
     back runs, or `rolled_back`, `discarded`, `refused` once it ended without going forward), the version `current` was (`previous_target`), the boot and pid of the
     updater, and each step as it starts and ends. It is separate from the visible steps. Every write is flushed to the disk,
     file and folder, before the work it vouches for goes on. No second update starts while a switch has begun and has no
     ending, and the updater takes over only a job that is still running with no updater and no journal: any other (one that
     ended, or that another updater took) it leaves exactly as it is. Saúde shows an error, in plain words, until the owner has read an interrupted or unsettled outcome on Atualização.
     **The extra copy**: `backup-<job>/` is a whole, flushed copy taken before the migration; nothing restores it by itself.
     **Pruning the update's folders.** After a later success, of the `backup-*`, `previous-*`, `staging-*` and `service-*` folders the
     newest two of each kind stay (this update's among them) and older ones go. `failed-*` and `discarded-*` are never
     pruned, and neither is any folder of an update that ended refused: that job leaves `<data>/update/refused-<job>`,
     which outlives its file, and keeps its folders.
  6. After a success `versions/` keeps the version now current and the one it replaced; older releases the installer or the
     updater made, and the leftovers of an unpack, go. In `versions/` only code is pruned; the data folders follow item 5.
- **The outcome** is told once, as an event, when Brain next reads the job: `update_applied`, `update_rolled_back` or
  `update_failed`; the owner's "Atualizar agora" is `update_started`, irreversible (going back would lose what he wrote
  after the update, so it is the owner's restore, not an undo).
- **Signing happens in GitHub Actions** (B-18, 2026-12-17, decides B-17), and must be on before the first public
  release (P8-12). The owner makes an Ed25519 key pair with one command (below); the private half is a secret of
  `release.yml` on the public mirror, which signs each release's `SHA256SUMS` with `script/release sign` and uploads
  `SHA256SUMS.sig`; the public half ships as `config/release_signing_key.pem` (or a file named in `BRAIN_UPDATE_PUBLIC_KEY`, which refuses
  the update when it names a file that cannot be read). From then on an update with no valid signature is refused,
  and each release's key vouches for the next. **A first installation has no key yet**: `script/install` checks the package against `SHA256SUMS` alone, signed or not. Until the key ships, `SHA256SUMS` comes from the same release as the
  package: SHA-256 guards against a damaged download and TLS against a network attacker. Even signed, whoever takes
  over the GitHub account, the repository or a workflow can sign a release, a risk the owner accepted over signing
  on his Mac.
  - The `sign` job alone sees the key, in one step, and cannot write; `publish` can write, and sees no key: it checks the signature
    against the public half, as an installed Brain will, before it makes the draft. **A tag with no key, with one that is not Ed25519, or
    with one that is not the pair of `config/release_signing_key.pem` in its own tree publishes nothing.** A dispatch proves the signing and throws
    the signature away; while neither half of the key exists it says so and stays green.
  - **`mise exec -- script/release-key`** makes the pair, once, in the owner's terminal. The private half goes through pipes to his Keychain and to
    the secret, in that order, and the public half to the project last; it is never shown, written to a file or put on a command line. With a
    key already in the project, the Keychain or the secret, it refuses. `continuar` finishes from the Keychain's copy what stopped half-way, or gives GitHub
    back a lost secret. `trocar` makes another key: before the first release it only takes the old one's place; after it, the old one signs the passage (below). Neither the
    command alone nor `trocar` begins while a draft or a `v*` tag has not gone out, since it may still go out with the old key: the refusal gives the owner the words to ask the agent
    to clear it. `continuar` does not ask: a change already begun is finished, and a tag made in the middle of it stops in `sign`, or goes out with the old key, which installed Brains take.
  - **The Keychain's copy matters** because GitHub never shows a secret again: were the secret lost too, no one could sign for the Brains already installed. Installed Brains accept only what the key they hold signs, or one that a paper
    of passage leads to from it. macOS asks for his password each time the copy is read.
- **Passing from one key to another** (P8-21). A **paper of passage** says which key is left and which one comes after it, both whole, and is signed once, by the private half
  of the one that is left. `config/release_signing_passages.txt` holds all of them, oldest first, and goes in every release from then on, in the package and beside it.
  - **What an installed Brain does**: from the key it holds it walks paper by paper to the last key, and asks for the release's signature by that one. So it reaches a release
    signed by the third key while it holds the first, whatever releases it missed. The papers alone let nothing in.
  - **What it refuses**, whole and with nothing changed: a file that is not exactly papers, one after the other (a byte changed, another line end, something before or after); a paper that
    the key it leaves did not sign; one that does not leave the key the last one went to, so two from one key too; one that goes to a key already named, so a loop too; more than 32, or a file over
    their size; papers that do not name the key it holds; and a release signed by a later key that brings none.
  - **A key that was left is never taken again.** The release's papers must begin with the Brain's own, byte for byte, and no key may be named twice. So neither an old key, nor the one in
    force, can lead back.
  - **What it remembers** is only what the version that runs ships: its key and its papers. The package is refused unless it holds the very key that signed it and the very papers that led there.
    An update that fails and goes back brings back the old version with its old key, and the next one is reached by the same papers. A key named in `BRAIN_UPDATE_PUBLIC_KEY` follows
    papers too, and is his to keep up to date: nothing of it is remembered.
  - **On the way out**, `script/release sign` signs with a new key only when the tree's papers lead to it from the key and the papers of every version already tagged, read in each tag's own tree, and
    signs no `SHA256SUMS` that holds anything but checksums, since the same key signs the papers. `publish` walks the papers from the first key, checks the
    signature by the last, and compares the key and the papers in each package.
  - **When to change it**: there is no date. The owner changes the key when he wants the old one out of use **and nobody else can have it**, for example before he passes this Mac on. He types
    `mise exec -- script/release-key trocar`, gives the Mac's password twice (the old key, then the new one), and tells the agent "a chave das versões foi trocada". Stopped half-way,
    `continuar` goes on with the same new key, and only with it: the new key's item in the Keychain holds its paper, which must lead there from the project's own key. The steps, with what he sees, are in [P8-21's checklist](../plan/checklists/P8-21.md).
  - **If the key was lost or stolen, there is no safe passage.** Lost, nobody can sign the paper; stolen, the thief can sign one too. Then `trocar` is not used: a new key starts a new line, from the version in `KEYS_SINCE` (`lib/brain/updater/passages.rb`), and **each person
    installs Brain again** with the installer's one command (§2), over what is there; their data stay. Until then their Brain refuses the new versions and, if the key was stolen, would take one signed by the thief.
    The order of a new line is in the checklist, and begins by deleting **every** `brain-release-signing-key*` item from the Keychain. `script/release-key` makes the first key of the new line only once nothing of the
    old one is left there, in the project or in the secret, and never takes up an item made for another line: it names the item and says what to do.
- **An update brings the files that start Brain** (P8-22, [ADR-0008](../adr/0008-packaging-and-distribution.md) Amendment): the launchd agent or the systemd unit,
  and `service.env`. The updater that runs is the version that leaves, so it asks the version that comes for the text.
  - **The interface**, a promise of every release to every updater already installed. It is kept for as long as Brain updates itself; a new
    need gets a new fact with a default, or a program beside this one, never a change here:
    1. `<ruby> --disable-gems <release>/bin/service-files <role> <name>=<value>…`, with `role` `service` or `environment`, prints the whole text of that file on
       standard output and ends with 0. When it cannot, it prints nothing there and ends with another code. It writes nothing and needs no gem. It runs in the
       release's folder with `PATH`, `LANG` and `HOME` alone in its environment, and has 60 seconds and 256 KiB for its answer.
    2. Six facts are required, and these six only, for ever: `system` (`macos` or `linux`, WSL2 included), `label`, `data_dir`, `app_dir`, `port` and `ruby` (the
       program's path). A name it does not know is ignored. **Any fact a later version adds has a default when it is not sent**, since the updaters already installed never send it.
    3. The service's file starts `<app_dir>/current/bin/rails server` with that Ruby, and says `BRAIN_DATA_DIR` as today's does; `service.env` has
       `BRAIN_DATA_DIR`, `PORT` and a `PATH` that begins with Ruby's folder. Only settings change. So any version starts under any version's file, which
       is what a kill between the two moves, or a file that stays, leaves for a while.
    4. `SIZES.json` has `service_files`: for each system, for each role, the SHA-256 of that text for the facts of `Brain::Launcher::ServiceFiles::SAMPLE`, which never change.
    5. **What the updater leaves on the disk**, since after a kill past `current_swapped` it is the version that comes that settles what the version that left wrote, and its page reads it:
       - in the journal, `service_files`: `starts` (the role that counts on this machine), `changed` (by role: `path`, and `old` and `new`, the SHA-256 of each text), `left`
         (by role, why it stays: `other`, `closed`, `unsaid` or `unread`, below) and, when a text is still to be put in place, `owed` (`old` or `new`);
       - both texts, in `<data>/update/service-<job>/<role>.old` and `.new`;
       - beside each file, `<file>.<job>.partial` (the text that waits) and `<file>.<job>.trial.partial` (gone at once).
  - **Before Brain is stopped** the updater asks for both texts, keeps the old and the new, writes the change in the journal and the new text beside each file. A full disk ends the
    update there, `service_file`, with nothing stopped or changed. **Then it tries the rename to come**, over a second name (a hard link) of the very same file: a lock of the Finder's or `chattr`'s, an
    access list, a folder closed or of somebody else's, or a disk that is only read answers there as it would later. That file is left alone, `closed`, and the update goes on.
  - **Right after `current`** the new text takes the file's place by a rename, and **right before `current` goes back** the old one does. What is in the place decides, so
    each move is right after a cut, and Reconciliation runs the same ones. When it goes back and the disk refuses, the data go back and Brain opens all the same: the
    journal says which text is `owed`, and each start tries again, only under the version that text belongs to.
  - **Whose the file is.** It is replaced only when it names this data folder and is, byte by byte, what this version or an installer from before P8-22 wrote for the same facts, which
    are read from what is there (the port, the name, the Ruby, the folders). A missing file is not made. One that stays never stops the update, and the job says why in `left`:
    - `other`: it is not as this version writes it. He changed it, it is a link, or it is Brain's own from another version, left behind by an update that could not replace it;
    - `closed`: it, or its folder, is closed to changes;
    - `unsaid`: the version that comes gave no text this Brain could still find itself by;
    - `unread`: `service.env` is gone, or open to others, so this Brain cannot tell what it was installed with.
  - **The restart reads the file again.** launchd keeps the definition it loaded, and `kickstart -k` only ends what runs and starts that same one (launchctl(1)), so the agent is
    taken out and loaded again, once launchd has let it go; systemd is told to read its units before every start. A Brain that settles a cut update at its own start has
    been started already: the file is right, and its settings count from the next time the service is loaded. The login choice (`<data>/login-start`) is not in the file.
  - **The updater outlives the service it stops**: on macOS it is in a process group of its own, and launchd ends only the job's group (launchd.plist(5), `AbandonProcessGroup`);
    under systemd it is a unit of its own (`systemd-run --user`).
  - **Atualização says it before the press**, comparing the digest of the one file that counts here (`SIZES.json`, read only when `SHA256SUMS` vouches for it) with this version's: that the way the system
    starts Brain changes too, or that it changes and the file here will stay, and why (`other`, `closed` or `unread`). A release that does not say, or whose `SIZES.json` cannot be had, gets no sentence there and is
    found all the same. The outcome then says what happened, whatever the reason in `left`, and how to get this version's file, only while the one here is not as this version writes it.
- **Limits.** The package download stops at 1 GB and the feed at 5 MB as the bytes arrive, not after.
- **Migrations** must be reversible, or paired with the pre-update backup, which every update takes.
- **Novidades** shows one sentence per version, for non-technical readers, from the changelog's summary line, with the
  full changelog behind a toggle ("Todas as mudanças"). The `CHANGELOG.md` convention: one `## <version> - <date>`
  section per release, newest first; the first paragraph is the one sentence, then the list of changes. The file ships in
  the tarball (the versions installed) and as a release asset covered by `SHA256SUMS` (the version waiting; it is read only
  if the list vouches for it). A release's text is untrusted: plain text, control characters dropped, never markup. The
  version at the foot of the sidebar opens `/configuracoes/novidades`, the same list, with Atualização e Novidades marked in
  the menu of Configurações, which has one entry for both, as the owner's prototype does.
- **Saúde** has an `update` check: a warning while a newer version waits or the last update was switched back, an error
  when the switch-back itself could not finish.
- Auto-sync and the icon's click only check (B-16, Q-36); applying is the owner's, from "Atualizar agora".
- **Extensions.** Official extensions update with the release. Catalog extensions move to a new pin from
  Configurações › Extensões. Native local extensions keep their state across the update and come back on by
  themselves; the switch-back judges the Core only ([`11`](11-extensions.md) §8, P8-06).

## 6. Health that fixes (B-07)

- Configurações › Saúde shows one row per check:
  - instance, database integrity, disk;
  - missing originals: a file renamed or moved by hand in the originals folder (`Original.with_missing_file`,
    `Health::Checks#originals`, [ADR-0006](../adr/0006-originals-in-active-storage.md) Amendment). The check exists
    since P1-22; this page shows it from P2-11. A file there that no original has, an hour after it came, is named with
    no fix: a save a kill cut may have left it, or the owner put it there (#109);
  - the Hindsight runtime, server, banks and sync;
  - the agent registrations and their logins;
  - sources with failures;
  - the agent's Google tools (from the last probe);
  - the update and the backup age;
  - clock and time zone;
  - the login service.
- Each row shows a level (ok, aviso or erro), the cause in plain words, when it was last checked, and a **button**
  ("Reparar", "Agendar", "Abrir Fontes", "Entrar de novo no agente").
- **"Corrigir tudo o que é seguro"** applies the fixes that carry no risk and shows the result.
- The same checks are available as JSON: `brain health --json` and `brain_health.checks`. A fix that changes
  settings shows its effect first.
- No screen ever shows a terminal command.
- **As built (P8-07).** `Health::Checks` runs the Core's checks in this order, each reading the machine through
  `Health::Machine`:
  - instance: the data folder is there and the owner's alone (0700);
  - database: SQLite's quick check of each database, but for a fault of the search's table;
  - search (issue #112): how many saved records the search misses or finds by an old text, entries of records that are gone,
    or, as an error, a search that does not hold together or that Brain could not count;
  - a check that cannot read what it needs is an error in its own row, and Saúde and Configurações open all the same: so do
    Revisão's count and the statuses around every page (`Shell`), left out when their table cannot be read;
  - storage: a database left both at the data folder's root and in `storage/` (issue #218, §2 step 4);
  - disk: free space on the data folder's disk (aviso under 2 GB, erro under 500 MB);
  - originals;
  - moves (P3-12c): a file of the owner's folders that a cut move, or its undo, left under a name of Brain's (aviso, with
    the file's name and the one it has now, never the folder). One that is still under way is not named. His own file is
    said to be whole, and Brain's draft of one to be a draft. On exFAT and FAT, where Brain has no safe way to give a
    file its name back, he is asked to rename it, and no fix is offered for it;
  - agents: connected, each read back from its home as Conectar left it, its token, Brain's server, the CLI and the
    skill, with what drifted worded per agent and a link to Agentes (P4-08d, spec/07 §6); a daily job runs the checks
    too (`Harness::DriftCheckJob`);
  - sources (failing reads in a row, as Visão geral counts them);
  - auto-sync (P4-11b): the round that read nothing — the last round's agent step failed on the pull accounting
    (spec/07 §5) — a warning naming the sources it missed, whose card offers Sincronizar agora, never an agent probe,
    and sends the owner to Rotina;
  - clock and time zone (the machine's own, never a fallback);
  - the login service (when its file is gone there is no fix: the row sends the owner to the icon, and to his agent to
    reinstall). One the owner keeps from opening Brain at login (§2 step 5) is ok, and the safe fix leaves it so; one the
    system opens all the same, and one of another data folder, are warnings with no fix here;
  - the update (P8-05): a newer version waits, or the last update was switched back (a warning), or its switch-back could
    not finish (an error); it reads the files the check and the updater keep, never the network.

  The backup's row (P6-05a, [`06`](06-doors.md) §6) warns when the last copy did not end or misses originals, the weekly
  one is over eight days old, waits for the owner's consent or was turned off by somebody else, its folder takes none, or a
  disk kept what Brain deleted; the weekly copy being off by the owner is said, not warned. All that hold are said,
  in the one row.
  The last restore's row (P6-05b) is there only once there was one: an error while a switch is left open or could not be
  settled, a warning for a week when one went back or did not go on, and which Brain this is when it ended well, with a warning
  until the memory server is in step with it.

  Then come the extensions' checks. The Hindsight and Google-tools rows arrive with the tasks that build those
  parts, through the same list or an extension's `health_check`.
- A run is kept for 15 minutes (`Health::Report`). The page, Visão geral, the CLI and MCP read that run, and each row
  shows when it ran. "Checar de novo" (`health.recheck`) runs the checks again, and so does every fix.
- A fix (`Health::Fix`) is an owner act (ADR-0003), but the search's, a fact anybody may run. The owner, or an agent relaying him, runs it; an agent alone or an
  unattended run is refused before anything changes. By command (`health.fix`, `health.fix_safe`, P3-16e) a relay runs only the
  fixes marked safe: the others are his, on the card that says what they do, and so is their undo. Each fix records its event, `health_<check>_repaired`, and
  declares its undo or why it has none:
  - instance, «Reparar»: makes the folder 0700;
  - database, «Reparar»: first keeps a copy of each database that failed, made by SQLite's online backup, in
    `storage-set-aside/<time>/`, then rebuilds its indexes. The copy is one moment of the database, with every row
    committed before it, and carries the fault that made the check fail; the card says so. When SQLite refuses the copy,
    or the copy does not open, nothing is kept and nothing is rebuilt, and the owner reads why: the file no longer reads
    as a database, another program holds it, the disk is full, or the system refused. The live files are never copied
    another way (issue #89, [ADR-0001](../adr/0001-active-record-is-the-truth.md)'s amendment). REINDEX on a
    structurally damaged database can overwrite live pages, so this fix is not safe, and it is irreversible: a file put
    back under a running Brain is unsafe, so the kept copy is the way back, with Brain closed, and Saúde's text says
    where it is;
  - search, «Refazer a busca»: `Search.repair` ([`02`](02-domain-model.md) §5), in batches and in no transaction of its own;
    safe, and irreversible, as nothing of anybody's changes. In the bulk fix, one that is refused leaves the others to go on,
    and is named at the end;
  - originals, «Procurar e devolver»: finds the renamed file by its bytes and puts it back; its undo moves it back;
  - moves, «Devolver o nome»: gives a file on its way out its own name back, unless another file has it, and removes
    Brain's draft of one on its way back. It is not safe, as it changes names in the owner's folders, and
    irreversible: the file is where he left it and Brain keeps its copy;
  - service, «Ligar de novo»: enables a systemd unit turned off;
  - storage, «Guardar o antigo à parte»: moves the root's copy into `storage-set-aside/<time>/`; its undo brings it
    back.

  Safe means the fix deletes nothing, writes over nothing of the owner's and needs no decision of his. Every fix above
  is safe except database's, storage's and moves', and "Corrigir tudo o que é seguro" runs only the safe fixes of the
  checks that ask for one.
  A check with no fix of its own (agents, sources) links to the screen that fixes it. The disk's and the clock's fixes
  are the owner's system's own (free space, the zone setting), so their rows say so: a cache Brain cleared would free
  no disk. A fix the system refuses (a folder's permissions, a rename) says so in plain words, and nothing is deleted.

## 7. Coexistence with Brain 2 (B-10)

- Until the switch, the new app is labelled **"Brain 3"**, uses port 8790 (Brain 2 uses 8787) and the login
  service label `app.brain3.<instance>` (§2 step 5), and registers its MCP server as `brain3`.
- Its Hindsight uses its own Compose project, container name and port. It never takes over Brain 2's `hindsight`
  container.
- At the switch ([`09`](09-import-from-v2.md) §4) it becomes `brain`, and Brain 2's services are stopped. They are
  not removed, so the owner can still go back. The app and its icon become "Brain". The port, the service's label and
  the Compose project stay: they are no names.

## 8. Platforms and CI

| Platform | Status |
|---|---|
| macOS 14+ arm64 (Apple silicon) | supported; the tarball is built on `macos-15` with `MACOSX_DEPLOYMENT_TARGET=14.0` |
| macOS 14+ x86_64 (Intel) | supported; the tarball and its Ruby are built on `macos-15-intel` with `MACOSX_DEPLOYMENT_TARGET=14.0`, with no JIT ([ADR-0008](../adr/0008-packaging-and-distribution.md), P8-11 Amendment). GitHub ends that runner on 2027-11-29 (Q-147) |
| Linux glibc 2.35+ (x86_64, arm64), Ubuntu 22.04/24.04 and Debian 12 first | supported; the tarballs are built on `ubuntu-22.04` and `ubuntu-22.04-arm`, so glibc 2.35 is the baseline |
| Windows 11 + WSL2 (Ubuntu) | supported through WSL2 (B-05); the Windows browser opens the app |
| native Windows | not supported; the installer explains WSL2 (Q-11: WSL2 is the Windows path) |

CI ([`testing.md`](../engineering/testing.md) §8; A-12) runs:

- on every PR, on Brain's Forgejo runner:
  - the tests and the system tests in headless Chromium;
  - the data gate;
  - the clean Ubuntu arm64 install;
- after the merge, on the public GitHub mirror:
  - the tests on `macos-latest`;
  - the tests and the clean install on Windows with WSL2 (N-10, Q-11);
  - the **macOS clean install** (B-06), on Apple Silicon and on Intel;
  - the release workflow, which builds the per-platform artifacts on a version tag, smokes each one with no
    compiler, and publishes them; a dispatch builds and smokes without publishing.

Each **clean-install job** but Intel's, which installs twice and stops there, does what follows. It runs `script/install` to a healthy `/up`, with no Node within its reach. On Ubuntu and under WSL2
there is no compiler either; a Mac runner has Apple's in `/usr/bin`, which cannot go, so there `CC` and `CXX` point nowhere. It
then installs again, which must keep the key and the port, and the link the installer hands the browser goes through the
whole setup. On macOS and under WSL2, Brain must then be running as the system's login service. Then Brain is stopped and the window's
address is called through the system (§3), which must start it and mint no code (P8-03c). Last, an extension goes from the installed command to the
records it leaves (P7-07b, [`11`](11-extensions.md) §10): made, judged and previewed by `brain3 extensions`, which must leave no process running, and the installed Brain's rows and files the same but for what an idle one writes by itself; then "Ver a
demo", and the extension installed from its folder, used, removed and found again with its record, on the pages, also after Brain stops and starts. The job uploads the install
log, a picture of each step and the video, once no sign-in code, session or instance's key is found in them. That check reads
text: what a picture or the video shows is not searched. The browser has no address bar, so no address can be seen there.

## 9. Operations

- **The phone** (N-14). An official extension, `tailscale`, off by default, gives the owner's phone a way to this Brain. The computer has to be on, awake and
  signed in: Brain does not wake it nor keep it awake. On Linux, Tailscale asks once for the administrator's permission, which Brain never uses; the page leads him to Tailscale's own instructions. On Windows,
  Tailscale runs on Windows and not inside WSL2. Each minute Brain asks how the address stands (`Phone::WatchJob`): one the open internet can reach closes the door, makes Saúde red and is said in History, and one that
  could not be taken back is asked for again. As Brain stops, the address goes down, and the next start puts the same one up again (`Phone::Way.rest`, `settle`), or a minute's look does, when Tailscale starts after Brain. Uninstalling takes the address back first, and says so when it cannot. The facts and their sources: [`../reference/tailscale.md`](../reference/tailscale.md).
  When the computer is off, asleep or out of reach, the phone's own copy of `/parado` says so, what to look at first, and tries again each five seconds (P8-18). Its worker takes eight seconds of silence for no answer to a page, and twenty to an act, since a computer that sleeps
  refuses nothing. It shows a page once all of it is here, and never a part (ADR-0035). `/celular/icone` says how to put Brain on the home screen of an iPhone and of an Android; that window comes in by the phone's cookie, or asks for a code of its own.
- **Logs:** `<data>/log/` (rotated); Auto-sync run logs are kept per run.
- **Support bundle:** one button. It zips the logs and the Health results (no data, no secrets) for
  troubleshooting.
  - It is his in person (P3-16e): no command makes it, and nothing of it goes through MCP.
  - It is on Saúde and on Instância, and the browser downloads it as `brain-suporte-<time>.zip`
    (`Health::SupportBundle`).
  - It holds only what provably carries neither data nor secrets:
    - the version, the system, the official extensions on (never a declarative or local one, which its owner
      named) and the environment's name;
    - each check's level, the key of its cause and its fix, never the cause, which may name a file; an extension's
      check only when the extension is official;
    - an installed Brain's `last-install.txt` lines, by their keys, the step and the result of each but never the
      `message=` (the installer's last error line, which can carry a path or a value), without the home folder (a
      checkout never reads them);
    - the log read down to the count of answers per status and the names of known exception classes.
  - Never a log line, a database, an original, the environment, a key or the credentials.
- **Uninstall** (Configurações › Instância):
  - removes the service, the icon, the CLI link, the app versions and the agent registrations, asking about each;
  - keeps the data directory, unless the owner ticks "apagar meus dados" and types the folder name.
  - As built (P8-07, P8-20), the gate lists the service, the icon, the command, the versions, the memory server and what Brain registered
    in his agents, all ticked to start; the last two only where there is something of theirs. Removing the versions, the memory server or
    the data takes the service too, and deleting the data takes the memory server.
  - **The memory server** (`Uninstall::MemoryServer`): its container goes, by its id. The volumes, with the texts it read, stay while he keeps
    his data, and go with "Apagar também meus dados". Every Brain of a computer uses one Compose project, so the name proves nothing: a container
    is this Brain's when Compose's label names its data folder, and a volume when that container mounts it or the runtime's state file
    names it. The volumes stay, and are named, wherever another Brain may be on the computer (what keeps the versions) or has a
    container there. The page asks Docker as it opens, and says so when it does not answer. It waits for a job of the memory.
  - **His agents** (`Uninstall::Agents`): Desconectar's own code and its judgment of whose the files are (spec/07 §6), for each agent, the skill the terminal wrote included. The files have one path
    for every Brain of a computer, so an agent whose files are another Brain's, or that this one cannot prove to be its own, is left whole, and named. What Brain put
    goes even where he changed it, since it would call a program that is gone: the page says so before the press, and the last page names each
    thing that was not as Brain writes it. A skill he changed stays, and so does an entry he made his own; both are named. Agents alone are
    Configurações › Agentes' to disconnect. The terminal's authorization (`~/.config/brain/cli.json`), when it has this Brain's token and port, goes with
    the command and stays with it, and the page says which.
  - The local decider, a program that outlives Brain, is stopped with the service.
  - These run in the page's own request, before the ticket, since only Brain can prove what is its own, and only that page can say what
    stayed: the agents first, the event, then the decider and the memory. Nothing goes before every check that could refuse has passed, the
    uninstaller's own included (`Uninstaller#refusal`), and a ticket is proved writable. A cut leaves Brain and his data in place, and a second
    press goes on from what is there. Nothing that could not be removed stops the rest: the last page names it, with where it is and why, and so
    does `o-que-ficou.txt` (his alone, 0600), written beside the installer's logs before anything of the data goes, with what went changed, the
    phones' address and the container and volumes of a server he was not asked about. One with nothing to say takes the old note away.
  - **The last page stays.** It has no live stream, and while the uninstaller may still start (its ticket's time) a reload, a way back or a second
    press shows it again and starts nothing. It says what he left unticked and what that means, and, when the service stays, that Brain goes on.
  - The copies of the backup inside the data folder go with the data, and the page says so under that box only when there are any; those in a
    folder of his stay, and are named.
  - What stays whatever is ticked is said before the press: mise and its Ruby, OrbStack or Docker with the downloaded image, LM Studio with
    `bge-m3`, the window he installed, the installer's logs, and what he pasted himself in "Outro agente".
  - What another data folder's Brain has, or may be using, stays, and the page says what and why before the press (P8-04f): the
    service when its file names another folder (its box then stops this Brain alone); the icon and the command when `brain3`
    names another folder or cannot be read; and the versions in any of these cases, or when the app folder may serve a second
    Brain (`<app>/shared`, which the installer writes when it meets another data folder's service or command, or one whose
    owner it cannot tell, or an installed Brain in the standard data folder). Folders are compared resolved: a
    slash at the end or a link is no other folder. In doubt, the versions stay; the mark is never cleared, so the page says
    that Brain is not certain, and where the versions are, to be deleted by hand.
  - While the service's file cannot be read, nothing is removed at all, and the page asks for a reinstall first, which writes
    that file again: the system could start this Brain over deleted data. The uninstaller refuses by itself too.
  - With the service goes the address by which the installed window starts Brain (§3), before anything else: this folder's own, its line in the
    user's `mimeapps.list` included, and never another's. What the disk does not let go of stays, starts nothing, and stops nothing of the
    removal. No start of this Brain gets in until the removal is done. The installed window
    itself is the browser's, and he removes it there.
  - It removes only what carries Brain 3's mark, so Brain 2's `brain` stays. The data folder goes only when its exact
    name is typed (spaces around it aside), and never when it is the home folder, one above it, or one right under
    the root.
  - While something of a Brain 2 that he switched from is kept only in that folder, the page says what, and the folder goes only with a yes of its own to that
    ([`09`](09-import-from-v2.md) §4).
  - It is the owner's alone, in person (`Uninstall`): an agent, even relaying him, is refused. Its event,
    `uninstall_started`, is irreversible.
  - It waits for a restore, or an import into this Brain, that is under way (P9-01c).
  - The page writes a one-time ticket in the data folder (0600, good for two minutes) and answers. Then
    `lib/brain/launcher/uninstaller.rb` runs detached (as a systemd unit of its own under systemd), since it stops the
    Brain that served the page. It reads the ticket once and refuses to run without it. A Brain started with no service
    manager is stopped as the launcher stops it (issue #286): only a pid file that names Brain's Puma is signalled, and
    it waits up to 20 seconds for that Brain to stop (a zombie counts as stopped) before it goes on. There is no CLI verb or MCP tool
    for it, so no agent starts an uninstall.
- **A developer who also uses Brain** (A-09) runs two instances:
  - the installed Brain, for real data, on port 8790;
  - a development checkout (`bin/dev`, port 3000) with the demo data in the repository's `storage/`.

  A development checkout never points at real data. To test with realistic volume, use the generated scale
  fixture, never a copy of the owner's data in the repository.
