# The plan

The building agent starts at [`../MASTER-PROMPT.md`](../MASTER-PROMPT.md). This folder is what it works through.

| File | What it is |
|---|---|
| [`roadmap.md`](roadmap.md) | phases, lanes, the critical path, the owner's checkpoints, the definition of done, risks |
| [`ROADMAP-TASKS.md`](ROADMAP-TASKS.md) | **the work list**: one row per task, with its phase, form, screen pick, dependencies and rulings. A task is done when `main` has a commit with its `Task:` trailer (A-14, amended 2026-12-19) |
| [`phases/`](phases/) | one file per phase, task by task: the spec of each row. Each task is one row and one card; PRs carry one scope of tasks, one commit per task (A-14) |
| [`checklists/`](checklists/) | one acceptance checklist per task (`P2-15.md`), linked from the task's row in its phase file, so parallel lanes never edit the same lines (#216) |
| [`plans/`](plans/) | the build plan of a task that was split before its lane started: the flow for each presence, every write, the rows with each one's count, the tests and mutants, and a survey map of the code it sits on. A planning lane writes it, the driver approves it, and the lane that builds each row reads it |
| [`QUESTIONS.md`](QUESTIONS.md) | open questions for the owner, each with options, a recommendation and the default the builder follows meanwhile |
| [`../MASTER-PROMPT.md`](../MASTER-PROMPT.md) §8 | the ready-to-paste Hermes `/goal` for each phase, in phase order |
| [`jira-cards.md`](jira-cards.md) | a suggested card per task (PT-BR), grouped in one epic per phase, for the owner's tracker (A-03) |

Phase reports go in `docs/reports/phase-N.md` as each phase ends.

Status is read from `main`, never kept in a tracker: a task is done when `main` has a commit with its `Task:` trailer,
which lands with the PR that finishes it and ticks its checklist (or, in the older phases, its row or section).
Forgejo issues are for bugs, exact changes the owner describes, and discussion, not for plan tasks.
