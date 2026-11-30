# v2 event catalogue (machine dump, Brain 2.63.4)

Source: `brainlib/schema.py` `TYPES`, `brainlib/core.py` `FACT_TYPES` / `NIGHT_FORBIDDEN`, `schema.OWNER_ONLY` / `NEVER_AGENT`.

- event types: **65** in **22** namespaces
- `PROV` = ['declarado', 'doc', 'observado', 'sem-fonte', 'sistema'] · `BY` = ['agent', 'owner', 'system']
- `ID_ENTITIES` (14) = ['action', 'decision', 'deliverable', 'delivery', 'doclink', 'feedback', 'focus', 'message', 'opportunity', 'plannode', 'process', 'proposal', 'question', 'share']
- `FACT_TYPES` (12; agent needs `source`) = ['action.closed', 'action.opened', 'artifact.added', 'decision.made', 'deliverable.updated', 'delivery.recorded', 'feedback.added', 'opportunity.added', 'opportunity.evidence', 'process.added', 'proposal.opened', 'question.asked']
- `NIGHT_FORBIDDEN` (14) = ['feedback.approved', 'feedback.pushed', 'feedback.retracted', 'focus.approved', 'ids.migrated', 'message.approved', 'message.sent', 'opportunity.promoted', 'plan.changed', 'proposal.accepted', 'proposal.rejected', 'question.answered', 'share.approved', 'share.published']
- `OWNER_ONLY` (7) = ['feedback.approved', 'focus.approved', 'message.approved', 'opportunity.promoted', 'plan.changed', 'proposal.accepted', 'proposal.rejected']
- `NEVER_AGENT` = {"feedback.approved": ["owner"], "feedback.pushed": ["owner", "system"]}
- `LIST_FIELDS` = ['blocked_by', 'unblocks', 'people', 'people_add', 'decided_by', 'projects', 'aliases', 'aliases_add', 'clear', 'executors', 'executors_add', 'tools', 'tools_add', 'pains', 'pains_add', 'options', 'blocks', 'created', 'removed', 'not_dup', 'not_dup_add']
- `REF_FIELDS` = ['project', 'deliverable', 'goal', 'ref', 'link', 'target', 'blocked_by', 'unblocks', 'supersedes', 'by', 'process', 'projects', 'context', 'not_dup', 'not_dup_add', 'duplicate_of']
- `FIELD_ORDER` = ['seq', 'ts', 'type', 'id', 'date', 'actor', 'by', 'prov', 'source', 'data']

| # | type | entity | creates | id prefix | required `data` | fact (source req.) | nightly-forbidden | owner-only |
|---:|---|---|---|---|---|---|---|---|
| 1 | `person.added` | person | yes |  | `name` |  |  |  |
| 2 | `person.updated` | person |  |  | — |  |  |  |
| 3 | `person.merged` | person |  |  | `into` |  |  |  |
| 4 | `action.opened` | action | yes | TASK | `title`, `owner` | yes |  |  |
| 5 | `action.updated` | action |  |  | — |  |  |  |
| 6 | `action.closed` | action |  |  | `how` | yes |  |  |
| 7 | `action.dropped` | action |  |  | `reason` |  |  |  |
| 8 | `action.reopened` | action |  |  | `reason` |  |  |  |
| 9 | `decision.made` | decision | yes | DEC | `title`, `decided_by` | yes |  |  |
| 10 | `decision.superseded` | decision |  |  | `reason` |  |  |  |
| 11 | `delivery.recorded` | delivery | yes | WIN | `title` | yes |  |  |
| 12 | `deliverable.updated` | deliverable |  |  | `status` | yes |  |  |
| 13 | `artifact.added` | artifact | yes |  | `kind`, `title` | yes |  |  |
| 14 | `proposal.opened` | proposal | yes | PROP | `kind`, `summary` | yes |  |  |
| 15 | `proposal.accepted` | proposal |  |  | `quote` |  | yes | yes |
| 16 | `proposal.rejected` | proposal |  |  | `quote` |  | yes | yes |
| 17 | `proposal.superseded` | proposal |  |  | `reason` |  |  |  |
| 18 | `progress.declared` | plannode |  |  | `pct` |  |  |  |
| 19 | `plan.changed` | — |  |  | `diff`, `reason`, `approval` |  | yes | yes |
| 20 | `onboarding.finished` | — |  |  | — |  |  |  |
| 21 | `message.drafted` | message | yes | MSG | `to`, `text` |  |  |  |
| 22 | `message.approved` | message |  |  | `quote`, `text_sha` |  | yes | yes |
| 23 | `message.sent` | message |  |  | `text_sha` |  | yes |  |
| 24 | `message.failed` | message |  |  | `error` |  |  |  |
| 25 | `message.cancelled` | message |  |  | — |  |  |  |
| 26 | `share.requested` | share | yes | PUB | `report`, `destination`, `content_sha` |  |  |  |
| 27 | `share.approved` | share |  |  | `quote`, `content_sha` |  | yes |  |
| 28 | `share.published` | share |  |  | — |  | yes |  |
| 29 | `share.cancelled` | share |  |  | — |  |  |  |
| 30 | `focus.planned` | focus | yes | FOCUS | `plan_file`, `sha`, `blocks` |  |  |  |
| 31 | `focus.approved` | focus |  |  | `quote`, `sha` |  | yes | yes |
| 32 | `focus.applied` | focus |  |  | `mode`, `created` |  |  |  |
| 33 | `focus.removed` | focus |  |  | `removed` |  |  |  |
| 34 | `connector.pulled` | connector |  |  | `changed` |  |  |  |
| 35 | `connector.failed` | connector |  |  | `error` |  |  |  |
| 36 | `connector.forgotten` | connector |  |  | — |  |  |  |
| 37 | `run.completed` | run |  |  | `ok` |  |  |  |
| 38 | `question.asked` | question | yes | ASK | `text` | yes |  |  |
| 39 | `question.answered` | question |  |  | `answer` |  | yes |  |
| 40 | `question.applied` | question |  |  | `how` |  |  |  |
| 41 | `question.dropped` | question |  |  | `reason` |  |  |  |
| 42 | `feedback.added` | feedback | yes | FB | `kind`, `title` | yes |  |  |
| 43 | `feedback.revised` | feedback |  |  | — |  |  |  |
| 44 | `feedback.approved` | feedback |  |  | `quote`, `text_sha` |  | yes | yes |
| 45 | `feedback.pushed` | feedback |  |  | `number`, `url` |  | yes |  |
| 46 | `feedback.synced` | feedback |  |  | `state` |  |  |  |
| 47 | `feedback.failed` | feedback |  |  | `error` |  |  |  |
| 48 | `feedback.withdrawn` | feedback |  |  | `reason` |  |  |  |
| 49 | `feedback.retracted` | feedback |  |  | `mode`, `reason`, `number`, `url` |  | yes |  |
| 50 | `ids.migrated` | — |  |  | `map`, `backup_sha` |  | yes |  |
| 51 | `area.added` | area | yes |  | `name` |  |  |  |
| 52 | `area.updated` | area |  |  | — |  |  |  |
| 53 | `process.added` | process | yes | PROC | `title`, `area` | yes |  |  |
| 54 | `process.updated` | process |  |  | — |  |  |  |
| 55 | `process.retired` | process |  |  | `reason` |  |  |  |
| 56 | `opportunity.added` | opportunity | yes | OPP | `title`, `area` | yes |  |  |
| 57 | `opportunity.updated` | opportunity |  |  | — |  |  |  |
| 58 | `opportunity.status` | opportunity |  |  | `status` |  |  |  |
| 59 | `opportunity.scored` | opportunity |  |  | `impact`, `confidence`, `ease` |  |  |  |
| 60 | `opportunity.evidence` | opportunity |  |  | `source` | yes |  |  |
| 61 | `opportunity.promoted` | opportunity |  |  | `goal` |  | yes | yes |
| 62 | `doc.linked` | doclink |  |  | `target`, `kind`, `ref` |  |  |  |
| 63 | `doc.unlinked` | doclink |  |  | `target`, `ref` |  |  |  |
| 64 | `doc.suggested` | doclink |  |  | `target`, `ref`, `what` |  |  |  |
| 65 | `doc.synced` | doclink |  |  | `target`, `ref`, `fields` |  |  |  |

## Enumerations

- `ACTION_LISTS` = ['mine', 'waiting', 'watching']
- `ACTION_STATUS` = ['aberta', 'aguardando', 'fazendo']
- `PRIORITIES` = ['alta', 'baixa', 'normal']
- `DELIVERABLE_STATUS` = ['cancelado', 'em-andamento', 'feito', 'nao-iniciado']
- `ARTIFACT_KINDS` = ['conector', 'documento', 'nota', 'reuniao']
- `QUESTION_KINDS` = ['classificacao', 'confirmacao', 'identidade', 'outro', 'permissao']
- `FEEDBACK_KINDS` = ['bug', 'sugestao']
- `PROPOSAL_KINDS` = ['atualizar-acao', 'descartar-acao', 'fechar-acao', 'framework', 'mudar-plano', 'outro', 'reestimar', 'unificar-acao']
- `RECURRENCE` = ['diaria', 'mensal', 'por-evento', 'quinzenal', 'semanal', 'sob-demanda', 'trimestral']
- `RECURRENCE_NEEDS_COUNT` = ['por-evento', 'sob-demanda']
- `OPP_STATUS` = ['descartada', 'em-andamento', 'em-espera', 'entregue', 'ideia', 'piloto', 'priorizada', 'triagem', 'validando']
- `OPP_REASON_STATUS` = ['descartada', 'em-espera']
- `OPP_KINDS` = ['estruturante', 'melhoria-de-processo', 'novo-processo']
- `DOC_KINDS` = ['apresentacao', 'artefato', 'fonte', 'fontes', 'one-pager', 'outro', 'pasta', 'planilha', 'playbook']
- `WATCH_KINDS` = ['one-pager', 'playbook']

## ID prefixes (`brainlib/ids.py` `PREFIXES`)

{"action": ["TASK", 4], "decision": ["DEC", 4], "delivery": ["WIN", 4], "feedback": ["FB", 4], "focus": ["FOCUS", 4], "goal": ["GOAL", 0], "message": ["MSG", 4], "opportunity": ["OPP", 4], "process": ["PROC", 4], "project": ["PROJ", 0], "proposal": ["PROP", 4], "question": ["ASK", 4], "share": ["PUB", 4]}
