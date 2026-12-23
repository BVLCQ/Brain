# 0020 — The readings of the local decider

**Status:** accepted (interpretation of N-11, L-15, H-07 and G-08, spec/05 §6, P5-08 part 2).
The owner may overrule any item, and each one names its fallback.

## Context

The phase row asks for "a local decider on MLX, installed, started, verified and repaired as live jobs like P5-01, a
visible job with visible errors", and spec/05 §6 asks that its models and packages be "pinned to a reviewed
revision/digest (never floating branches, runtime `pip install` or `trust_remote_code`)". Brain 2 ran the decider under
a LaunchAgent whose errors nobody saw (defect 15). The exact package versions and hashes can only be resolved and
reviewed on an Apple Silicon Mac, against the model's own `serving/` package, which no build of this lane has run.

## Decision

1. **A lock that pins nothing keeps the local decider refused.** `config/brain/decider/requirements.lock` ships with no
   package; `MemorySetup#configure` refuses `local` with a plain reason, and every install step refuses before running a
   command, until the owner's real-machine run fills the lock with `name==version --hash=sha256:…` lines (the build
   backend of the `serving/` package included, as it installs with `--no-build-isolation`).
   - *Fallback:* a lock resolved on any Mac by the next lane, reviewed in its PR.
2. **The watch starts a stopped local decider by itself**, as the system, once per stop, as it does Brain's own memory
   server (ADR-0003: starting what the owner installed installs, downloads and asks nothing). A restart of the Mac stops
   it, and until it runs every agent merge becomes a proposal. A decider not installed is left for Saúde.
   - *Fallback:* the decider's start only from Saúde's Reparar, by the owner.
3. **A running decider job keeps the watch and Saúde's memory fix out**, as a memory job does, so two jobs never race on
   one venv and one port. A long model download therefore holds back a memory-server restart until it ends.
   - *Fallback:* separate busy checks for the server's jobs and the decider's.
4. **Brain's server is the one that holds `decider/server.lock`, and any HTTP answer on its port counts as serving.**
   The launcher takes the lock before the key and the model, for its whole life, so a start never spawns a second
   server beside one still loading (it waits, then says it is still loading), and a port that answers while nobody
   holds the lock is another program's: the start takes the next free port. The server's own probe is unknown until
   the real-machine run; the jobs' last step, a real judgement, is what checks it. Between a restart of the Mac and the
   watch's start, the Core still sends to the recorded port, so a program that took it would get Brain's own decider
   key and two task titles, on loopback; the PR that fills the lock adds the probe first (the checklist).
   - *Fallback:* a probe of the server's own (a health or models route) once the manual run pins it.
5. **No port repair until a stop exists.** Moving the decider to another port left the old server running, with a
   second copy of the model in memory and Brain's key, until a reboot. Brain never signals the server by a pid, and it
   has no stop yet, so `decider_repair_port` is not offered; a busy port at start already takes the next free one.
   - *Fallback:* the port repair, with the stop that the Memória screen (P5-10) brings.
6. **pip and Hugging Face's CLI download outside `Outbound`**, from PyPI and huggingface.co, as `docker pull` and LM
   Studio's `lms get` already do: subprocesses the owner's install starts, sending nothing of his, checked against the
   pins (hashes, a full commit). These are hosts no Outbound purpose lists.
   - *Fallback:* downloads through `Outbound` (`install.runtime`), with pip pointed at files Brain fetched and checked.
7. **A decider is asked about whole titles only** (added 2026-12-22, #80; the hosted one too). G-08 lets an agent merge
   alone on the decider's yes, and an agent writes the titles. A title with a tag, a mark of Brain's or an invisible
   character cannot go into the question as it is, and without them it may read like another task's ("Comprar <farinha>"
   and "Comprar <sal>" both as "Comprar"). So the decider is not asked, and the pair becomes a proposal to the owner,
   which says why. A title that legitimately holds `<…>`, or an invisible character it was pasted with, asks him too.
   - *Fallback:* send the title on one line with its tags kept, and rely on the decider to read them as text.

## Consequences

- The local decider is built, tested on a fake MLX runtime, and dark until the lock is pinned.
- A decider that stopped comes back without the owner, and one that cannot is a warning on Saúde with its repair.
- Nothing stops the decider when the owner turns it off or uninstalls Brain yet; that comes with the Memória screen
  (P5-10) and Desinstalar (P8-07), and the port repair comes back with that stop.
- A decider that hangs while loading holds its lock until the Mac restarts: its start says so, and never doubles it.
