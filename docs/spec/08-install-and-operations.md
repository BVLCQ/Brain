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
   Ruby where one exists. P0-04 proves which platforms get a precompiled Ruby and what happens elsewhere.
3. Install the **release**: the per-platform release tarball with prebuilt `vendor/bundle` and precompiled assets
   ([ADR-0008](../adr/0008-packaging-and-distribution.md)), verified by SHA-256, so that no compiler runs on the user's
   machine. Each GitHub Release carries (P8-01, `script/release`, `.github/workflows/release.yml`):
   - `brain-<version>-<platform>.tar.gz` for `macos-arm64`, `linux-x86_64` and `linux-arm64`, each holding one
     top-level directory, `brain-<version>-<platform>/`. Inside: `app/`, `bin/`, `config/`, `db/`, `extensions/`,
     `lib/`, `public/` with the precompiled `public/assets/`, `vendor/bundle/` (production gems only, `.gem` caches
     and compiler logs stripped), `.bundle/config` (`BUNDLE_DEPLOYMENT`, `BUNDLE_PATH: vendor/bundle`,
     `BUNDLE_WITHOUT: development:test`), `Gemfile`, `Gemfile.lock`, `Rakefile`, `config.ru`, `mise.toml`,
     `.ruby-version` and `LICENSE`. Never the tests, the docs, `script/`, the workflows, `storage/`, `tmp/`, `log/`,
     a key, `config/credentials.yml.enc` or an `.env` file: the installer makes the instance's own credentials (step
     4). Start it through `bin/rails`, never `vendor/bundle/bin/*`, whose binstubs hold the builder's paths.
   - `SHA256SUMS`, in the format `shasum -a 256 -c` reads, for every other asset;
   - `SIZES.json`, each tarball's compressed and unpacked size, also shown as a table in the release notes.
   The installer unpacks it under the app folder, `${XDG_DATA_HOME:-~/.local/share}/brain-app/` (on macOS
   `~/.local/share/brain-app/`), as `versions/brain-<version>-<platform>/`, and points `current` at it, so an update
   unpacks beside it and switches (§5). A build already in place is not downloaded again.
4. Create the data directory (mode 0700), `master.key` and the credentials
   ([ADR-0004](../adr/0004-secrets-with-rails-encryption.md)), then prepare the databases. `bin/rails
   brain:install:credentials` writes the `secret_key_base` and the Active Record encryption keys; it keeps a key and
   credentials that work, adds a secret a newer Brain expects, and only when the credentials cannot be read sets them
   aside, with a timestamp, and makes new ones. A running Brain is stopped before `db:prepare`.
5. Register **one login service**: a launchd agent `app.brain.<instance>` on macOS, or a systemd user unit on
   Linux and WSL2. It runs Puma with Solid Queue on `127.0.0.1:8790`, or the next free port, which is recorded
   (B-09, B-10). Until the switch the label is `app.brain3.default` (§7), and the port is recorded in `<data>/port`
   and kept on the next run. Where no service manager answers (a container, WSL2 without systemd), the installer
   starts Brain detached, says so, and says how to turn systemd on in WSL2.
6. Install the **app icon** and the `brain` CLI on PATH (§3).
7. Wait for `/up`, then open the browser on a one-time session link. That leads to the setup wizard on first run.
8. Print one line ("Brain instalado. Abra pelo ícone Brain.") and exit 0.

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
alone, and opens the browser without ever logging the one-time code; a code no browser received is deleted.

## 3. The app icon (B-03)

Brain 2's icon and behaviour are kept:

- **macOS:** `~/Applications/Brain.app`, with Brain 2's icon.
- **Linux:** a `.desktop` entry.
- **Windows (WSL2):** a desktop shortcut that runs `brain open` inside the WSL distribution and opens the Windows
  browser through `wslview` (B-05).

`brain open` is what the icon runs. It does four things, in order:

1. Start the service if it is not running.
2. **Check for an update in the background** and apply it only when one is needed (§5).
3. **Focus the Brain that is already open**, reusing the existing browser tab where the platform allows it.
   Otherwise open a new tab with a one-time session link. On macOS, ask each running browser instance by its process
   ID (JavaScript for Automation, `SBApplication` by pid) and skip headless instances, which have no window. Asking
   by application name (`tell application "Google Chrome"`) reaches whichever instance macOS picks, often an
   agent's automation Chrome, and opens a new tab on every click (Brain 2 2.65.1). Safari and the Chromium family
   are covered.
4. Return immediately. The update never blocks opening.

**The installable app (Q-12).** Brain is also a PWA, so the owner can install it from the browser and get a window of
its own, with no address bar and its own icon in the Dock, the Start menu or the launcher. It is Rails' own PWA
support (`rails/pwa#manifest` and `#service_worker`), served by the same `127.0.0.1` service. There is no Electron and
no native shell, and there is nothing to package per platform.

- The manifest names the app Brain (Brain 3 before the switch, B-10), with Brain 2's icon, `display: standalone` and
  `start_url: /`.
- The service worker caches nothing of the owner's. It only serves an offline page, "O Brain está parado", with
  the way back through the icon, for when the service is down.
- Installing is the owner's own click in the browser. Brain offers it in the wizard step "Instalar como app" (§4) and
  in Configurações › Aparência, with each browser's path: Safari "Adicionar ao Dock", Chrome and Edge "Instalar".
  A browser that cannot install web apps (Firefox) gets that said plainly, and the icon still works.
- The icon stays. It is still what starts the service and applies updates (§5). When the installed app exists,
  `brain open` focuses or opens its window instead of a tab, where the platform allows it.
- The installed window must keep the owner signed in. Some browsers give an installed app its own cookie store
  (Safari), so P8-03 proves, per browser, how the window gets its session without a password.

## 4. The setup wizard (B-13)

The setup wizard is called "Configuração", never onboarding. It is a page per step, and each step that does work is
a live job (E-12). Skipping a step that carries information creates a visible task (U6). Every step stays reachable
later from Configurações › Visão geral (U9).

These are Brain 2's steps (`brainlib/setup.py`, `WEB_STEPS`), with the same ids, names and groups, minus "A
conversa" (B-13):

| Group | Step (Brain 2 id) | The owner | Brain |
|---|---|---|---|
| Você | Boas-vindas (`inicio`) | chooses: new Brain · import from Brain 2 ([`09`](09-import-from-v2.md); the option exists only once `brain2_import` registers it as a wizard-step entry, P9-01, with no placeholder before, N-13) · look at the demo | "look at the demo" opens a separate, throwaway instance with the bakery data, never mixed with the owner's, deleted when closed (P-17) |
| Você | Você e sua rotina (`voce`) | name, how to be called, role, e-mail; **work shifts**, several per day if needed (B-14) | creates the owner `Person`; time zone from the machine, always (B-14) |
| Você | Sobre você (`sobre`) | free text, **or an uploaded file** (an onboarding document, a CV, a role description) | the file becomes an original; the agent proposes the profile; the owner applies it (C-10) |
| Conexões | Seu agente (`agente`) | picks a detected agent or "outro" | Conectar + "testar agora" ([`07`](07-agents-and-pipeline.md) §6) |
| Conexões | O que você quer usar (`extensoes`, new) | picks the official extensions, one sentence each, with Hindsight and the agent's sources checked (N-09) | turns the chosen extensions on with their chains; the steps after it show only what the choice needs (U7) |
| Conexões | Conectores e fontes (`conectores`) | picks what the agent may read | `Source` rows; the read tools allowed |
| Conexões | Memória (`memoria`, shown when `hindsight` is chosen) | none / embed / full; providers; models per operation; **the provider keys, on the line of the provider that needs one** (P-09: the old "Chaves e portas" step is merged here, with Configurações › Memória's layout). Choosing a cloud provider is the consent (P-10) | the error-proof runtime contract ([`05`](05-memory.md) §1); keys are `Credential` rows, write-only. The Google connector check lives in Configurações › Conexões and the doors in Configurações › Portas (both start off) |
| O cérebro | A máquina (`maquina`) | Auto-sync times; start Brain at login | recurring schedule; login service and container runtime checks |
| O cérebro | Instalar como app (`app`, new) | installs Brain as an app from the browser, or skips | detects the browser and shows its path; checks that the installed window opens signed in (§3, Q-12). Skipping creates no task: the step carries no information |
| Começando | Goals e projetos (`planejamento`) | three ways, as in Brain 2: **describe** the goals in words, **upload a file** (one-pagers, plans) for the agent to read, or **build by hand** in Brain 2's tree editor (goal → project → deliverable, with the legend on every way) | files become originals; the agent's draft is shown before it lands in the tree; the owner approves the tree (structural gate) |
| Começando | Pronto (`pronto`) | shows the backup recovery key once, with "Copiar" and "Guardei"; the setup ends only after "Guardei" (P-16) | what is on and what is off, and the first three things to do |

Onboarding in the sense of teaching the app is a separate feature and is not in this plan.

## 5. Updates (B-08, B-15)

- The release feed is GitHub Releases of this repository. The check runs daily and on every icon click (purpose
  `update.check`). Opening the installed app does not check: a found update shows in Configurações › Atualização.
- An apply runs as a live job: download, verify the SHA-256 checksum (and release signature when configured), unpack
  beside the current version, run migrations (after a backup), switch `current`, restart the service, run the health
  check. **On failure it switches back automatically** and says so.
- Migrations must be reversible, or paired with the pre-update backup.
- **Novidades** shows one sentence per version, for non-technical readers, from the changelog's summary line, with
  the full changelog behind a toggle.
- Auto-sync only checks; applying is the icon's job, or "Atualizar agora" in Configurações › Atualização.
- **Extensions.** Official extensions update with the release. Catalog extensions move to a new pin from
  Configurações › Extensões. Native local extensions keep their state across the update and come back on by
  themselves; the switch-back judges the Core only ([`11`](11-extensions.md) §8).

## 6. Health that fixes (B-07)

- Configurações › Saúde shows one row per check:
  - instance, database integrity, disk;
  - missing originals: a file renamed or moved by hand in the originals folder (`Original.with_missing_file`,
    `Health::Checks#originals`, [ADR-0006](../adr/0006-originals-in-active-storage.md) Amendment). The check exists
    since P1-22; this page shows it from P2-11;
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

## 7. Coexistence with Brain 2 (B-10)

- Until the switch, the new app is labelled **"Brain 3"**, uses port 8790 (Brain 2 uses 8787) and the login
  service label `app.brain3.<instance>`, and registers its MCP server as `brain3`.
- Its Hindsight uses its own Compose project, container name and port. It never takes over Brain 2's `hindsight`
  container.
- At the switch ([`09`](09-import-from-v2.md) §4) it becomes `brain`, and Brain 2's services are stopped. They are
  not removed, so the owner can still go back.

## 8. Platforms and CI

| Platform | Status |
|---|---|
| macOS 14+ arm64 (Apple silicon) | supported; the tarball is built on `macos-15` with `MACOSX_DEPLOYMENT_TARGET=14.0` |
| macOS 14+ x86_64 (Intel) | a follow-up (P8-11): mise has no precompiled Intel macOS Ruby ([ADR-0008](../adr/0008-packaging-and-distribution.md), Amendment) |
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
  - the **macOS clean install** (B-06);
  - the release workflow, which builds the per-platform artifacts on a version tag, smokes each one with no
    compiler, and publishes them; a dispatch builds and smokes without publishing.

Each **clean-install job** runs `script/install` to a healthy `/up` and the wizard's first screen, and uploads the
install log.

## 9. Operations

- **Logs:** `<data>/log/` (rotated); Auto-sync run logs are kept per run.
- **Support bundle:** one button. It zips the logs and the Health results (no data, no secrets) for
  troubleshooting.
- **Uninstall** (Configurações › Instância):
  - removes the service, the icon, the CLI link, the app versions and the agent registrations, asking about each;
  - keeps the data directory, unless the owner ticks "apagar meus dados" and types the folder name.
- **A developer who also uses Brain** (A-09) runs two instances:
  - the installed Brain, for real data, on port 8790;
  - a development checkout (`bin/dev`, port 3000) with the demo data in the repository's `storage/`.

  A development checkout never points at real data. To test with realistic volume, use the generated scale
  fixture, never a copy of the owner's data in the repository.
