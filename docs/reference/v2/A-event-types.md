# Appendix A — the 67 v2 event types and their v3 destination

Generated from `appendix/v2-dumps/events.md` (`brainlib/schema.py` `TYPES`, Brain 2.63.4). Rows 66 and 67 were added by Brain 2.67.0 and read at `cedf8dd`, the oracle pin since 2026-12-09 (Q-08). Required fields, enums and field lists are in that dump; validation and fold rules with `file:line` are in `v2-inventory/01-ledger-core.md`.

Every type is **kept**: same name, same required fields, same validation, same fold. "Team band" is the default class of the event for door 8 (`spec/08-team-instance.md`): **X** never leaves the machine; **A** only its *state projection* may go up, and only when the entity sits in a linked project or area.

Unattended column: `refused` = the writer refuses the type for a token with presence `unattended` (v2 `NIGHT_FORBIDDEN`). Independently, every event with `by: owner` is refused unattended.

| # | Type | Entity | Creates (prefix) | Required `data` | Agent needs `source` | Unattended | Owner only | Written by (v3 command) | Reducer | Team band |
|---:|---|---|---|---|---|---|---|---|---|---|
| 1 | `person.added` | person | yes | `name` |  |  |  | `people.add` | `State::People` | X — never leaves |
| 2 | `person.updated` | person |  | — |  |  |  | `people.update, people.alias` | `State::People` | X |
| 3 | `person.merged` | person |  | `into` |  |  |  | `people.merge` | `State::People` | X |
| 4 | `action.opened` | action | yes TASK | `title`, `owner` | yes |  |  | `actions.open` | `State::Actions` | A when in a linked project and not `mine`-personal (state only: id, title, status, due) |
| 5 | `action.updated` | action |  | — |  |  |  | `actions.update, actions.not_dup` | `State::Actions` | A (status/due changes of projected actions) |
| 6 | `action.closed` | action |  | `how` | yes |  |  | `actions.close` | `State::Actions` | A |
| 7 | `action.dropped` | action |  | `reason` |  |  |  | `actions.drop, actions.merge` | `State::Actions` | A |
| 8 | `action.reopened` | action |  | `reason` |  |  |  | `actions.reopen` | `State::Actions` | A |
| 9 | `decision.made` | decision | yes DEC | `title`, `decided_by` | yes |  |  | `decisions.add` | `State::Decisions` | A when its project is linked |
| 10 | `decision.superseded` | decision |  | `reason` |  |  |  | `decisions.supersede` | `State::Decisions` | A |
| 11 | `delivery.recorded` | delivery | yes WIN | `title` | yes |  |  | `deliveries.record` | `State::Deliveries` | A when its ref is in a linked project |
| 12 | `deliverable.updated` | deliverable |  | `status` | yes |  |  | `plan.set_deliverable, harvest` | `State::Deliverables + GoalsFile` | A |
| 13 | `artifact.added` | artifact | yes | `kind`, `title` | yes |  |  | `artifacts.add (via `artifact_write`)` | `State::Artifacts` | X (the artifact); B/C facts are extracted from collective ones |
| 14 | `proposal.opened` | proposal | yes PROP | `kind`, `summary` | yes |  |  | `proposals.add` | `State::Proposals` | X |
| 15 | `proposal.accepted` | proposal |  | `quote` |  | refused | yes | `proposals.accept, review.accept_batch` | `State::Proposals` | X |
| 16 | `proposal.rejected` | proposal |  | `quote` |  | refused | yes | `proposals.reject` | `State::Proposals` | X |
| 17 | `proposal.superseded` | proposal |  | `reason` |  |  |  | `writer sweep (system)` | `State::Proposals` | X |
| 18 | `progress.declared` | plannode |  | `pct` |  |  |  | `progress.declare` | `State::Progress` | A for a linked project (declared value, labelled) |
| 19 | `plan.changed` | — |  | `diff`, `reason`, `approval` |  | refused | yes | `plan.add_goal, plan.add_project, plan.edit, plan.log_change, opportunities.promote` | `State::PlanChanges` | X (local tree); a linked node's rename is not pushed |
| 20 | `onboarding.finished` | — |  | — |  |  |  | `Onboarding.finish` | `State::Meta` | X |
| 21 | `message.drafted` | message | yes MSG | `to`, `text` |  |  |  | `outbox.draft` | `State::Messages` | X |
| 22 | `message.approved` | message |  | `quote`, `text_sha` |  | refused | yes | `outbox.approve` | `State::Messages` | X |
| 23 | `message.sent` | message |  | `text_sha` |  | refused |  | `outbox.sent` | `State::Messages` | X |
| 24 | `message.failed` | message |  | `error` |  |  |  | `outbox.failed` | `State::Messages` | X |
| 25 | `message.cancelled` | message |  | — |  |  |  | `outbox.cancel` | `State::Messages` | X |
| 26 | `share.requested` | share | yes PUB | `report`, `destination`, `content_sha` |  |  |  | `publish.request` | `State::Shares` | X |
| 27 | `share.approved` | share |  | `quote`, `content_sha` |  | refused |  | `publish.approve` | `State::Shares` | X |
| 28 | `share.published` | share |  | — |  | refused |  | `publish.done` | `State::Shares` | X |
| 29 | `share.cancelled` | share |  | — |  |  |  | `publish.cancel` | `State::Shares` | X |
| 30 | `focus.planned` | focus | yes FOCUS | `plan_file`, `sha`, `blocks` |  |  |  | `focus.plan` | `State::Focus` | X |
| 31 | `focus.approved` | focus |  | `quote`, `sha` |  | refused | yes | `focus.approve` | `State::Focus` | X |
| 32 | `focus.applied` | focus |  | `mode`, `created` |  |  |  | `focus.apply` | `State::Focus` | X |
| 33 | `focus.removed` | focus |  | `removed` |  |  |  | `focus.remove, focus.sync` | `State::Focus` | X |
| 34 | `connector.pulled` | connector |  | `changed` |  |  |  | `snapshots.save, connectors.pulled, repos.pull` | `State::Connectors` | X |
| 35 | `connector.failed` | connector |  | `error` |  |  |  | `connectors.failed` | `State::Connectors` | X |
| 36 | `connector.forgotten` | connector |  | — |  |  |  | `connectors.forget, watch.remove` | `State::Connectors` | X |
| 37 | `run.completed` | run |  | `ok` |  |  |  | `DailyRoutineJob` | `State::Runs` | X |
| 38 | `question.asked` | question | yes ASK | `text` | yes |  |  | `questions.ask` | `State::Questions` | X |
| 39 | `question.answered` | question |  | `answer` |  | refused |  | `questions.answer` | `State::Questions` | X |
| 40 | `question.applied` | question |  | `how` |  |  |  | `questions.applied` | `State::Questions` | X |
| 41 | `question.dropped` | question |  | `reason` |  |  |  | `questions.drop` | `State::Questions` | X |
| 42 | `feedback.added` | feedback | yes FB | `kind`, `title` | yes |  |  | `feedback.add` | `State::Feedback` | X (the issue itself is public by door 7) |
| 43 | `feedback.revised` | feedback |  | — |  |  |  | `feedback.revise` | `State::Feedback` | X |
| 44 | `feedback.approved` | feedback |  | `quote`, `text_sha` |  | refused | yes | `feedback.approve` | `State::Feedback` | X |
| 45 | `feedback.pushed` | feedback |  | `number`, `url` |  | refused |  | `feedback.push, feedback.pushed` | `State::Feedback` | X |
| 46 | `feedback.synced` | feedback |  | `state` |  |  |  | `Doors::Feedback::SyncJob` | `State::Feedback` | X |
| 47 | `feedback.failed` | feedback |  | `error` |  |  |  | `feedback.push (failure)` | `State::Feedback` | X |
| 48 | `feedback.withdrawn` | feedback |  | `reason` |  |  |  | `feedback.withdraw` | `State::Feedback` | X |
| 49 | `feedback.retracted` | feedback |  | `mode`, `reason`, `number`, `url` |  | refused |  | `feedback.retract` | `State::Feedback` | X |
| 50 | `ids.migrated` | — |  | `map`, `backup_sha` |  | refused |  | `ids.migrate` | `State::Meta` | X |
| 51 | `area.added` | area | yes | `name` |  |  |  | `areas.add` | `State::Areas` | A when the area is linked to a team |
| 52 | `area.updated` | area |  | — |  |  |  | `areas.update` | `State::Areas` | A |
| 53 | `process.added` | process | yes PROC | `title`, `area` | yes |  |  | `processes.add` | `State::Processes` | A when its area is linked (title, recurrence, playbook link; never executors' names) |
| 54 | `process.updated` | process |  | — |  |  |  | `processes.update` | `State::Processes` | A |
| 55 | `process.retired` | process |  | `reason` |  |  |  | `processes.retire` | `State::Processes` | A |
| 56 | `opportunity.added` | opportunity | yes OPP | `title`, `area` | yes |  |  | `opportunities.add` | `State::Opportunities` | A when its area or project is linked |
| 57 | `opportunity.updated` | opportunity |  | — |  |  |  | `opportunities.update` | `State::Opportunities` | A |
| 58 | `opportunity.status` | opportunity |  | `status` |  |  |  | `opportunities.status, harvest` | `State::Opportunities` | A |
| 59 | `opportunity.scored` | opportunity |  | `impact`, `confidence`, `ease` |  |  |  | `opportunities.score` | `State::Opportunities` | A (firm scores only; suggestions stay local) |
| 60 | `opportunity.evidence` | opportunity |  | `source` | yes |  |  | `opportunities.evidence` | `State::Opportunities` | X (evidence points at local sources) |
| 61 | `opportunity.promoted` | opportunity |  | `goal` |  | refused | yes | `opportunities.promote` | `State::Opportunities + GoalsFile` | A |
| 62 | `doc.linked` | doclink |  | `target`, `kind`, `ref` |  |  |  | `docs.link, oppdrive.record` | `State::DocLinks` | X |
| 63 | `doc.unlinked` | doclink |  | `target`, `ref` |  |  |  | `docs.unlink` | `State::DocLinks` | X |
| 64 | `doc.suggested` | doclink |  | `target`, `ref`, `what` |  |  |  | `oppdrive.suggested` | `State::DocLinks` | X |
| 65 | `doc.synced` | doclink |  | `target`, `ref`, `fields` |  |  |  | `oppdrive.synced` | `State::DocLinks` | X |
| 66 | `doc.close_approved` | doclink |  | `target`, `ref`, `action` (`rename` \| `trash`) |  | refused | yes | `oppdrive.close` (approval per opportunity, J-08) | `State::DocLinks` (`close_approved`; cleared when the status changes) | X |
| 67 | `doc.closed` | doclink |  | `target`, `ref`, `action`; `name` starting `[Done] ` for `rename` |  | refused |  | `oppdrive.closed` (needs the matching approval) | `State::DocLinks` (`closed`; for `rename`, `name` becomes the link's title) | X |

## New in v3 (additive)

| Type | Entity | Required `data` | Written by | Unattended | Owner only |
|---|---|---|---|---|---|
| `team.enabled` | team | `server`, `rule`, `quote` | `team.enable` | refused | yes |
| `team.linked` | teamlink | `local`, `team`, `node` | `team.link` | refused | yes |
| `team.unlinked` | teamlink | `local`, `reason` | `team.unlink` | refused | yes |
| `team.queued` | teamitem (`TEAM`) | `band`, `kind`, `text`, `text_sha`, `node`, `reason` | `team.queue` | allowed | |
| `team.shared` | teamitem | `band`, `text_sha`, `remote_id` | `team.share` | A and due B allowed; C refused | C: yes |
| `team.held` | teamitem | `reason` | `team.hold` | refused | yes |
| `team.retracted` | teamitem | `remote_id`, `reason` | `team.retract` | allowed | |
| `team.disabled` | team | `reason` | `team.disable` | refused | yes |

New provenance value: `equipe` (only on events written by the team importer; such an event is never projected back: "what comes from the team never goes back to the team").
