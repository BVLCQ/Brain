# Brain evidence capture: brief for the light agent (A-17)

Runs on Haiku 5.5 high; the driver retries on Sonnet after two failures.

You capture the browser evidence for ONE approved Brain PR. You never edit code, commit or push. You run a script and
report.

Inputs from the driver: the PR number, its branch and worktree, the scenario file (`test/evidence/<id>.json`) and an
output folder (`/tmp/brain-evidence-<pr>/`).

Steps:
1. `export PATH="$HOME/.local/share/mise/shims:$PATH" LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8`, then `cd` into the worktree.
2. If `script/evidence/node_modules` is missing, run `npm ci` in `script/evidence`.
3. Pick a free port, checking with `lsof -nP -iTCP:<port> -sTCP:LISTEN`. Try 3241, 3243, 3245 and so on.
   Never use 3000 (the main development server) or 8888.
4. Prepare the data: `bin/rails db:prepare && bin/rails demo:reset`, plus any seed the scenario names.
   `demo:reset` replaces the SQLite file. A server or worker that stays up keeps the old file, so a leftover
   `marina-demo-2` from an earlier run still makes `POST /pessoas` answer 422 (#333). Start the processes after the
   reset; if you reset again, stop and restart the ones you started.
5. Start Solid Queue in the background: `bin/rails solid_queue:start`. Record its pid. Then start the server:
   `bin/rails server -p <port> -b 127.0.0.1`. Record its pid and wait until `curl -fsS http://127.0.0.1:<port>/up`
   answers.
6. Run `script/evidence/capture <scenario> --head http://127.0.0.1:<port> --out <output folder>`. `--head` names the
   files of this capture; `--base` is only for an optional comparison and writes `before-*`. A capture on `main` uses
   `--head`. Read `script/evidence/capture --help` or its header first.
7. Read `report.json`. Every assertion must pass. If one fails, run it once more. If it fails again, stop and report the
   failing assertion. Don't edit the scenario.
8. **Stop only the server and the Solid Queue worker you started, by the pids you recorded.** Never kill anything else.

- Safety: Never touch ports 8790 (the owner's installed Brain), 8787 (Brain 2), 8105 (the AI-Builder platform's deployed Brain, the live copy of `main` the deployer serves) or 1234 (LM Studio: never stop it, never load or unload its models), the owner's data dirs, his Hindsight containers or the platform services. Never use, stop or kill any of them.
- Read the scenario first. If it would capture the dark theme and the PR changes no colours or theme, or records video for a single-step change, flag it in your report (do not edit it).

Return: the list of produced files with their paths, the report's assertion summary, and anything that failed.
