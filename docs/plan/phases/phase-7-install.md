# Phase 7 — Install, setup and operations

**Goal:** a non-developer installs Brain 3 with one command and reaches a working first day alone (L-03). Updates
apply themselves safely, and Health fixes what it finds. Spec:
[`../../spec/08-install-and-operations.md`](../../spec/08-install-and-operations.md). Brain 2 cases: `test_install_*.py`,
`test_launcher.py`, `test_open_*.py`, `test_opener_windows.py`, `test_update_*.py`, `test_doctor_fix.py`,
`test_setup.py`, `test_wizard_stale_step.py`, `test_eng_onboard_later_task.py`.

**Lane note:** P7-01 … P7-03 can start right after P0-04, in their own lane.

**Exit:** user 2's acceptance run (A-06) meets the targets set in P0-04, or the gaps are listed with fixes planned.
The clean-install jobs are green on macOS, Ubuntu and Windows with WSL2 (N-10).

| ID | Task | Do | Done when | Rulings | Depends |
|---|---|---|---|---|---|
| P7-01 | Release build | per-platform artifacts as decided in ADR-0008 (P0-04); checksums; `release.yml`; `script/release` | the release workflow builds every platform; sizes recorded | B-08 | P0-04 |
| P7-02 | The installer | `script/install`: detect the OS, architecture and WSL; mise and Ruby; the release; the data directory, `master.key` and credentials; `db:prepare`; the login service (launchd or systemd user unit); port 8790 or the next free one (B-10 names); every step logged with stderr tails; idempotent; no `sudo`; `BRAIN_INSTALL_NO_OPEN`; the failure card | Brain 2's install cases; clean-container smoke | B-03, B-05, B-06, B-09, B-10 | P7-01 |
| P7-03 | App icon and `brain open` | macOS `Brain.app` with Brain 2's icon; Linux `.desktop`; a WSL2 Windows shortcut (`wslview`); `brain open` starts the service, checks for an update in the background, focuses the open Brain (reusing the tab where the platform allows: on macOS, each browser instance by process ID, headless ones skipped; Brain 2 2.65.1) or opens a one-time session link; the installable app (Q-12): Rails' PWA manifest and service worker with only an offline page, `brain open` focusing the installed window where it exists, and the installed window's session proved per browser (Safari, Chrome, Edge; Firefox says it cannot install) | Brain 2's launcher and opener cases, including two instances of one browser with the tab in the second and a headless one skipped; the manifest and offline-page tests; a manual install per browser and platform | B-03, Q-12 | P7-02 |
| P7-04 | Setup wizard | the 10 steps (Brain 2's `WEB_STEPS` minus "A conversa") plus "O que você quer usar" (N-09: the official extensions, Hindsight and the agent's sources checked; later steps show only what the choice needs) and "Instalar como app" (Q-12), each with live jobs; import and demo paths from Boas-vindas; "Sobre você" and "Goals e projetos" accept files; skipping a step that carries information creates a task; every step reachable later | a system test per step; skip → task test | B-13, N-09, Q-12, U6, U9 | P7-02, P7-03, P5-01, P4-08, P11-08 |
| P7-05 | Updates and Novidades | daily check plus check on icon click; apply as a live job (download, verify SHA-256 checksum and signature when configured, unpack beside the current version, back up, migrate, switch, restart, health; **automatic switch-back on failure**, judged on the Core alone; official extensions update with the release, and native local ones are handled by P11-06); Novidades (one sentence per version, the full changelog behind a toggle); the `CHANGELOG.md` convention | a test with two fake releases (bad checksum/signature refused, broken release switched back) | B-08, B-15 | P7-03 |
| P7-06 | Health that fixes, support and uninstall | every check with level, cause, last check and a fix button; "Corrigir tudo o que é seguro"; `brain health --json` and `brain_health`; the support bundle (no data, no secrets); uninstall that keeps the data unless the owner types the folder name | a failing-state test per check | B-07 | P7-02 |
| P7-07 | Clean-install CI | `install.yml`: a clean `ubuntu:24.04` container, a macOS runner and a Windows runner with WSL2 (N-10) → `script/install` → `/up` → Playwright opens the wizard → install log and video as artifacts | the three jobs green | B-06 | P7-04 |
| P7-08 | **OWNER**: user 2 acceptance | the owner installs on the second, clean machine as a newcomer would: no Homebrew, no agent help; timings, video and the step log in `docs/reports/install-macos-<date>.md` (demo data only) | the report merged; gaps turned into tasks | A-06, L-03 | P7-07 |
| P7-09 | Report | `docs/reports/phase-7.md` | merged | — | P7-08 |
