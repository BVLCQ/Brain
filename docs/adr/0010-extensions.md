# 0010 — Extensions: a Core, official extensions and declarative extensions

**Status:** accepted (owner rulings N-01 … N-12 of 2026-12-11, [QUESTIONS](../plan/QUESTIONS.md) Q-10). The extension-point
list, the manifest's shape, the slugs, the `extension` name in code and the evaluator and template choices are
*interpretations* the owner may overrule. The contract is [spec/11](../spec/11-extensions.md). Amended by issue 288: the last section.

## Context

The owner asked for Brain 3 to work like Hermes: a Core, features as plugins, a store, and users who extend Brain with
their own agents. He wants no approval flow for the store, but hard rules that prevent leaks.

Hermes' catalog ([`plugin-catalog/README.md`](https://github.com/NousResearch/hermes-agent/blob/main/plugin-catalog/README.md))
is one YAML file per plugin in its main repository, with the code in the author's repository at an exact commit.
`hermes plugins validate` checks the manifest, that the declared capabilities match what the plugin registers, and a
security scan. Then **a maintainer reviews and merges by hand** (rule 1). The plugin is Python with full authority,
and Hermes calls its scans "a review aid, not a guarantee". The human review is the safety.

Without that review, arbitrary code cannot be made safe. Ruby has no sandbox: `send`, `eval`, `const_get` and
backticks get past any static scan, and a third party's Rails engine can read `master.key` and the whole database.

## Decision

1. **Core and extensions** (N-01). The Core is the trust boundary, the shared substrate and the daily loop. Every
   other feature is an extension (spec/11 §2).
2. **Three kinds** (N-02, N-03, N-06):
   - **official** extensions are Rails engines in this repository, shipped in the release and limited to the public
     extension API by a static test;
   - **declarative** extensions carry no code: a manifest, schemas, Brain's own components, Liquid templates, safe
     formulas, skills and routines. Everything distributed through the catalog or a URL is declarative. Their outside
     work goes through the owner's agent, which is how Brain already divides labour (G-01);
   - **native local** extensions run the user's own Ruby, in developer mode only, from a local folder only, with the
     guarantees shown as suspended.
3. **The hard rules are enforced by the loader and the runtime, not by a review** (N-05, spec/11 §6). What they cannot
   guarantee is not allowed in a distributed extension.
4. **The catalog is its own public repository** (N-04): validation on a job with no secrets, then an automatic merge.
   This repository cannot host it, because its pull requests go through the private Forgejo (A-11).
5. **Dependencies are public contracts**, one way, and the Core owns the doors (N-07, spec/11 §5).
6. **Build order** (N-08): the Core with its extension points, then the official extensions, then the declarative
   runtime and the agent kit once three official extensions use the API, then the store and the catalog. All of it
   ships in 3.0.

## Consequences

- The extension points start early, from P1-05 on, inside the phases that need them (2026-12-11: the separate
  Phase 11 lane was folded into Phases 1 to 4 and 8, N-13), while there is little code. Each phase that
  builds a subsystem builds its slot.
- Catalog parity, the presence table, keyboard parity and the privacy suite cover extensions on and off. CI runs
  each official extension with its dependencies off.
- The single nav (`lib/nav.rb`) becomes a registry that extensions add entries to.
- The memory contract and the door contract stay in the Core. Hindsight and the Google doors become extensions behind
  them.
- **Risk: the inner-platform effect.** A declarative runtime tends to grow into a poor programming language. It is
  built only to the level its first real users need, and an algorithm (the focus planner, the Hindsight runtime, the
  importer) stays in official native code.
- **Risk: the switch waits longer.** The owner chose to ship the runtime, the kit, the store and the catalog before
  leaving Brain 2 (N-08).
- New dependencies (a Liquid gem, a formula evaluator) are justified in the task that adds them, as STYLE requires.

## Amendment (issue 288, interpretation, 2026-12-29)

What P8-06 built of N-06 covered a native extension that raises, exits or kills the process as it loads. One that hangs did none of these, and Brain never came up.

1. **A start that loads native code has a limit, and past it starts again in its own place.** From the first `require` until the start is done, 90 seconds. The process replaces itself (`exec`) with the
   command, folder, environment and descriptors it began with, read before any code of an extension's ran. The crash marks of P8-06 are on the disk, so that start leaves the extensions out. A terminal, a service manager
   and `brain open` see one process that took longer, and nothing has to restart it.
   - All that were on are left out, as after any crash mark: the one whose `require` hung is named, and of the others nobody can tell. He turns each back on.
   - *Fallback:* the process killed, and the service manager left to start it: in a terminal, and in the demo, nothing would.
2. **A small process beside it ends one that no thread of Ruby's can.** Code in C that keeps Ruby's lock stops the watchdog's thread too. So the thread writes to the process beside it at each tick,
   and ten seconds of silence, at any moment of the start, end the server: the process beside was told its number, and kills it only while it is its parent. A loop of Ruby's makes each tick late (1.1 to 1.5 s), but not silent, so it is
   started again in its place and never killed. launchd and systemd start Brain again; in a terminal the command ends, and the next one comes up without the extension.
   - *Fallback:* the thread alone, and a hang in C that lasts until he kills it.
3. **It counts the time that passed, and no more than five seconds between two ticks,** so a loop ends at the limit however late its ticks are, and a laptop closed in the middle of a start turns nothing off. The process beside counts the
   times it waited, never the clock. The tests stop both for longer than the whole limit and let them go on, as a Mac that sleeps does. The limit comes from real starts in production mode on a busy Mac (load 40 to 110): 3 s from the first `require` to the end, 14 s
   with cold caches, and 68 s with cold caches and the process held back by the system (`taskpolicy -b`), which the service never is. It stays under the 120 s that `brain open` waits. The installed service keeps this
   limit: `BRAIN_NATIVE_START_LIMIT` is for a start by hand and the tests, since `brain open` would give up before a much longer one. Whoever has a sound extension turned off presses Tentar de novo: its check fills the caches the next start reads.
   - *Fallback:* a limit for each extension, which would not see a hang in Rails' own initialization.
4. **`validate` runs a native extension to know whether it loads**, since reading says little of code. It says so before, and says after what that does not promise. It is not a sandbox: the code runs as him and can reach his files, by their paths, and the
   network, by another program. Brain only hands it nothing of its own (an empty data folder, a scratch home, none of the terminal's variables), closes the sockets of Ruby's own library, and loads a copy. So the words say to run only code of one's own, or that one
   trusts. What it runs ends with the command, also when that is interrupted or killed: a small process holds the end of a pipe, and kills the group when it ends. The manifest is read first, by the packages' reader. A folder with code that also declares a package is read as a package, and nothing of it runs.
   - *Fallback:* a flag without which a folder with code is only refused.
