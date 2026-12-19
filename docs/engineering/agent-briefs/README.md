# Agent briefs

The briefs the build driver hands to its subagents. They live in the repository so the rules survive a change of
machine or Claude account: the driver reads them from here and does not depend on its own memory or on `/tmp` files.

| Brief | For | Model and effort |
|---|---|---|
| [`builder.md`](builder.md) | a lane's builder, and a fixer after a review | most capable model; effort high for security, owner data, command layer and extension runtime, lighter for UI and docs |
| [`reviewer.md`](reviewer.md) | the reviewer of one PR | most capable model for the same sensitive work; a lighter model (Sonnet) for small PRs |
| [`evidence.md`](evidence.md) | the light agent that captures the browser evidence once a review approves | Haiku 5.5 high; Sonnet after two failures |

- The driver hands the matching brief to **every** subagent it starts, with the task's own inputs on top: the task id
  (its row in [`ROADMAP-TASKS.md`](../../plan/ROADMAP-TASKS.md)), or the issue number for a bug, and the PR, branch
  and worktree.
- This folder is the source of truth. Change a rule here, in a PR, and the next subagent gets it. The owner's
  rulings in [`decisions.md`](../../product/decisions.md) (A-16 … A-19) win every conflict with a brief.
- The driver's own rules (lane order, agent cap, models) are in [`workflow.md`](../workflow.md) §1.
- `fj` is the platform's Forgejo client (`scripts/fj` in the build-nuvem-app skill). The briefs name it so; they
  carry no machine-specific path.
