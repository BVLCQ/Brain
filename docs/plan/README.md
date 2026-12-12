# The plan

The building agent starts at [`../MASTER-PROMPT.md`](../MASTER-PROMPT.md). This folder is what it works through.

| File | What it is |
|---|---|
| [`roadmap.md`](roadmap.md) | phases, lanes, the critical path, the owner's checkpoints, the definition of done, risks |
| [`phases/`](phases/) | one file per phase, task by task. Each task is one issue and one card; PRs carry one scope of tasks, one commit per task (A-14) |
| [`QUESTIONS.md`](QUESTIONS.md) | open questions for the owner, each with options, a recommendation and the default the builder follows meanwhile |
| [`../MASTER-PROMPT.md`](../MASTER-PROMPT.md) §8 | the ready-to-paste Hermes `/goal` for each phase, in phase order |
| [`jira-cards.md`](jira-cards.md) | a suggested card per task (PT-BR), grouped in one epic per phase, for the owner's tracker (A-03) |

Phase reports go in `docs/reports/phase-N.md` as each phase ends.

Status lives in the phase files, never in a separate tracker file: a task is done when its row or section is ticked
in the PR that finishes it.
