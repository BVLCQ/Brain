# v2 forms (machine dump of `brainlib/forms.py`, Brain 2.63.4)

Forms: **65**. One spec drives the TUI and the panel; `cmd` is the CLI line template the form emits.


## `goal.new`

```json
{
 "id": "goal.new",
 "title": "Novo goal {nid}",
 "cmd": [
  "plan",
  "add-goal",
  "{title}"
 ],
 "sub": "Criar goal é mudança estrutural: único gate do sistema. Nasce em PLANNING/goals.md, com linha em PLANNING/log.md e no ledger.",
 "gate": true,
 "order": [
  "why",
  "reason",
  "horizon",
  "quote"
 ],
 "where": "both"
}
```
| id | label | ph | req | check | hint | arg | xf | always | auto |
|---|---|---|---|---|---|---|---|---|---|
| title | título | Marketing com IA onde faz sentido | True |  |  |  |  |  |  |
| horizon | horizonte | hoje · amanhã · sex · +3d · 20/10 · 2026-10-20 |  | date | date | --horizon | date |  |  |
| why | por quê | o que isto destrava |  |  |  | --why |  |  |  |
| reason | motivo | opcional: por que agora |  |  |  | --reason |  |  |  |
| quote | sua aprovação | digite a resposta literal, ex.: ok | True |  |  | --approval |  | True | surface |

## `project.new`

```json
{
 "id": "project.new",
 "title": "Novo projeto {nid} em {goal}",
 "cmd": [
  "plan",
  "add-project",
  "{goal}",
  "{title}"
 ],
 "sub": "{goal} · {goal_title}. Criar projeto é mudança estrutural: confirmar aprova a alteração.",
 "gate": true,
 "where": "both"
}
```
| id | label | ph | req | suggest | arg | always | auto |
|---|---|---|---|---|---|---|---|
| title | título | Padronização de métricas | True |  |  |  |  |
| owner | dono | id ou alias da pessoa (opcional) |  | @people | --owner |  |  |
| reason | motivo | opcional: por que agora |  |  | --reason |  |  |
| quote | sua aprovação | digite a resposta literal, ex.: ok | True |  | --approval | True | surface |

## `deliverable.new`

```json
{
 "id": "deliverable.new",
 "title": "Novo entregável {nid} em {project}",
 "cmd": [
  "plan",
  "add-deliverable",
  "{project}",
  "{title}"
 ],
 "sub": "{project} · {project_title}. Entregável não é goal nem projeto: entra no goals.md sem gate (o título não pode ter “·”).",
 "where": "both"
}
```
| id | label | ph | req | check | hint | arg | xf | value | skip |
|---|---|---|---|---|---|---|---|---|---|
| title | título | Manual de rotinas v1 | True | no_dot |  |  |  |  |  |
| due | prazo | hoje · amanhã · sex · +3d · 20/10 · 2026-10-20 |  | date | date | --due | date |  |  |
| weight | peso | 1 · 2 · 3… |  | int:1: |  | --weight |  | 1 | ('', '1') |

## `goal.edit`

```json
{
 "id": "goal.edit",
 "title": "Editar {id}",
 "cmd": [
  "plan",
  "edit",
  "{id}"
 ],
 "sub": "Editar goal é mudança estrutural: confirmar aprova a alteração.",
 "gate": true,
 "edit": true,
 "where": "both"
}
```
| id | label | req | init | arg | choices | ph | check | hint | xf | clear | always | auto |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| title | título | True | title | --title |  |  |  |  |  |  |  |  |
| status | status |  | status | --status | @node_status |  |  |  |  |  |  |  |
| horizon | horizonte |  | horizon | --horizon |  | vazio remove · hoje · amanhã · sex · +3d · 20/10 · 2026-10-20 | date | date | date | ('--horizon', '') |  |  |
| why | por quê |  | why | --why |  | vazio remove |  |  |  | ('--why', '') |  |  |
| reason | motivo |  |  | --reason |  | opcional: por que mudar |  |  |  |  |  |  |
| quote | sua aprovação | True |  | --approval |  | digite a resposta literal, ex.: ok |  |  |  |  | True | surface |

## `project.edit`

```json
{
 "id": "project.edit",
 "title": "Editar {id}",
 "cmd": [
  "plan",
  "edit",
  "{id}"
 ],
 "sub": "Editar projeto é mudança estrutural: confirmar aprova a alteração.",
 "gate": true,
 "edit": true,
 "where": "both"
}
```
| id | label | req | init | arg | choices | ph | suggest | clear | always | auto |
|---|---|---|---|---|---|---|---|---|---|---|
| title | título | True | title | --title |  |  |  |  |  |  |
| status | status |  | status | --status | @node_status |  |  |  |  |  |
| owner | dono |  | owner | --owner |  | id ou alias da pessoa · vazio remove | @people | ('--owner', '') |  |  |
| reason | motivo |  |  | --reason |  | opcional: por que mudar |  |  |  |  |
| quote | sua aprovação | True |  | --approval |  | digite a resposta literal, ex.: ok |  |  | True | surface |

## `deliverable.edit`

```json
{
 "id": "deliverable.edit",
 "title": "Editar {id}",
 "cmd": [
  "plan",
  "edit",
  "{id}"
 ],
 "sub": "Entregável não é goal nem projeto: a edição entra no goals.md sem gate (o estado — feito, em andamento — segue em espaço/s).",
 "edit": true,
 "where": "both"
}
```
| id | label | req | check | init | arg | ph | hint | xf | clear |
|---|---|---|---|---|---|---|---|---|---|
| title | título | True | no_dot | title | --title |  |  |  |  |
| due | prazo |  | date | due | --due | vazio remove · hoje · amanhã · sex · +3d · 20/10 · 2026-10-20 | date | date | ('--due', '') |
| weight | peso |  | int:1: | weight | --weight | 1 · 2 · 3… |  |  |  |

## `plan.log`

```json
{
 "id": "plan.log",
 "title": "Mudança na árvore do plano",
 "cmd": [
  "plan",
  "log"
 ],
 "sub": "Único gate estrutural: criar, renomear ou fechar goal e projeto exige a sua aprovação. Cancelar desfaz a edição do goals.md (e o registro que falhar também).",
 "gate": true,
 "where": "tui",
 "why": "nasce da edição do goals.md no $EDITOR (a TUI mostra o diff); o painel edita a árvore pelos formulários de goal/projeto/entregável"
}
```
| id | label | ph | req | init | arg | always | auto |
|---|---|---|---|---|---|---|---|
| diff | resumo do diff | PROJ-5 nasce sob GOAL-2 | True | @diff | --diff |  |  |
| reason | motivo | nova frente de retenção MX | True | @reason | --reason |  |  |
| ev | evidência | reunião de planejamento |  | @ev | --evidence |  |  |
| quote | sua aprovação | digite a resposta literal, ex.: ok | True |  | --approval | True | surface |

## `deliverable.done`

```json
{
 "id": "deliverable.done",
 "title": "Marcar {id} como feito",
 "cmd": [
  "plan",
  "deliverable",
  "{id}",
  "--status",
  "feito"
 ],
 "sub": "{title}",
 "tail": [
  "--by",
  "owner"
 ],
 "where": "both"
}
```
| id | label | ph | arg |
|---|---|---|---|
| ev | evidência | subiu em produção | --evidence |

## `deliverable.state`

```json
{
 "id": "deliverable.state",
 "title": "Estado de {id}",
 "cmd": [
  "plan",
  "deliverable",
  "{id}",
  "--status",
  "{st}"
 ],
 "sub": "{title}",
 "tail": [
  "--by",
  "owner"
 ],
 "where": "both"
}
```
| id | label | choices | init | ph | arg |
|---|---|---|---|---|---|
| st | estado | (('nao-iniciado', 'não iniciado'), ('em-andamento', 'em andamento'), ('feito', 'feito'), ('cancelado', 'cancelado')) | status |  |  |
| ev | evidência |  |  | opcional | --evidence |

## `progress.declare`

```json
{
 "id": "progress.declare",
 "title": "Declarar progresso de {id}",
 "cmd": [
  "progress",
  "{id}",
  "{pct}"
 ],
 "sub": "Aparece ao lado do calculado; nunca o substitui.",
 "where": "both"
}
```
| id | label | ph | req | check | arg |
|---|---|---|---|---|---|
| pct | percentual | 0 a 100 | True | int:0:100 |  |
| note | nota | cardápio andou; reforma não |  |  | --note |

## `share.export`

```json
{
 "id": "share.export",
 "title": "Exportar para um colega",
 "cmd": [
  "share",
  "{kind}",
  "{?target}"
 ],
 "sub": "Gera um documento autocontido, sem jargão interno, em vault/reports/share/.",
 "where": "both"
}
```
| id | label | choices | value | init | ph | show | suggest | arg |
|---|---|---|---|---|---|---|---|---|
| kind | tipo | (('project', 'projeto'), ('goal', 'goal'), ('status', 'status'), ('period', 'período')) | status | @kind |  |  |  |  |
| target | alvo |  |  | @target | PROJ-1 · GOAL-1 · 2026-09-01:2026-09-30 | {'kind!': ['status']} | @plan_nodes |  |
| fmt | formato | (('html', 'html'), ('md', 'md')) | html |  |  |  |  | --format |

## `action.new`

```json
{
 "id": "action.new",
 "title": "Nova ação{in_deliv}",
 "cmd": [
  "action",
  "open",
  "{title}"
 ],
 "sub": "Equivalente ao /todo. Sem prazo, o agente oferece uma sugestão (roxa).",
 "tail": [
  "--by",
  "owner"
 ],
 "order": [
  "list",
  "owner",
  "due",
  "effort",
  "project",
  "prio",
  "deliv",
  "people",
  "blocked",
  "unblocks",
  "link"
 ],
 "where": "both"
}
```
| id | label | ph | req | hint | check | arg | xf | choices | value | init | depends | skip | suggest | fill |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| title | título | o que precisa acontecer | True | dup_action |  |  |  |  |  |  |  |  |  |  |
| due | prazo | hoje · amanhã · sex · +3d · 20/10 · 2026-10-20 |  | date | date | --due | date |  |  |  |  |  |  |  |
| effort | esforço | 90m · 2h · 1h30 · 1d |  |  | duration | --effort |  |  |  |  |  |  |  |  |
| goal | goal |  |  |  |  |  |  | @goal_filter | — | :goal_of |  |  |  |  |
| project | projeto |  |  |  |  | --project |  | @projects_of_goal | — | project | goal | ('—', '') |  |  |
| prio | prioridade |  |  |  |  | --priority |  | (('normal', 'normal'), ('alta', 'alta'), ('baixa', 'baixa')) | normal |  |  | ('normal',) |  |  |
| list | lista |  |  |  |  | --list |  | (('mine', 'mine — eu devo'), ('waiting', 'waiting — outra pessoa me deve'), ('watching', 'watching — só contexto')) | mine | @list |  | ('mine',) |  |  |
| owner | dono | eu (ou id/alias da pessoa) |  |  |  | --owner |  |  | eu | @owner |  |  | @people | ('list', 'owner_for_list') |
| deliv | entregável | 9 (do projeto escolhido) ou PROJ-#.# · opcional |  | deliv | deliv | --deliverable | deliv |  |  | @deliv |  |  |  |  |
| people | pessoas | marina-demo, heitor-demo (opcional) |  |  |  | --people |  |  |  |  |  |  | @people |  |
| blocked | bloqueada por | TASK-#### (opcional) |  |  |  | --blocked-by | nospace |  |  |  |  |  | @actions |  |
| unblocks | destrava | TASK-#### (opcional) |  |  |  | --unblocks | nospace |  |  |  |  |  | @actions |  |
| link | link | URL ou arquivo de origem (opcional) |  |  |  | --link |  |  |  |  |  |  |  |  |

## `action.edit`

```json
{
 "id": "action.edit",
 "title": "Editar {id}",
 "cmd": [
  "action",
  "update",
  "{id}"
 ],
 "sub": "{title}",
 "edit": true,
 "tail": [
  "--by",
  "owner"
 ],
 "where": "both"
}
```
| id | label | req | init | arg | ph | check | hint | xf | clear | choices | value | depends | skip | base | suggest | always | fill |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| title | título | True | title | --title |  |  |  |  |  |  |  |  |  |  |  |  |  |
| due | prazo |  | due | --due | vazio remove o prazo | date | date | date | ('--clear-due',) |  |  |  |  |  |  |  |  |
| effort | esforço |  | effort_min:dur | --effort | 90m · 2h · 1h30 · 1d | duration |  |  |  |  |  |  |  |  |  |  |  |
| prio | prioridade |  | priority:prio | --priority |  |  |  |  |  | (('normal', 'normal'), ('alta', 'alta'), ('baixa', 'baixa')) |  |  |  |  |  |  |  |
| goal | goal |  | :goal_of |  |  |  |  |  |  | @goal_filter | — |  |  |  |  |  |  |
| project | projeto |  | project | --project |  |  |  |  |  | @projects_of_goal | — | goal | ('—', '') |  |  |  |  |
| deliv | entregável |  | :deliv_short | --deliverable | só o número, no projeto escolhido (9 → PROJ-1.9), ou PROJ-#.# | deliv | deliv | deliv |  |  |  |  |  | deliverable |  |  |  |
| blocked | bloqueada por |  | blocked_by_all:csvc | --blocked-by | TASK-#### (a CLI não remove bloqueio) |  |  | nospace |  |  |  |  |  |  | @actions |  |  |
| people | pessoas |  |  | --people | adiciona: marina-demo, heitor-demo |  |  | new_people |  |  |  |  |  |  | @people | True |  |
| list | lista |  | list | --list |  |  |  |  |  | (('mine', 'mine — eu devo'), ('waiting', 'waiting — outra pessoa me deve'), ('watching', 'watching — só contexto')) |  |  |  |  |  |  |  |
| owner | dono |  | :owner_shown | --owner | reatribui: eu, id ou alias |  |  | lower_eu |  |  |  |  |  | :owner_base | @people |  | ('list', 'owner_for_list') |
| note | nota |  |  | --note | vai para o histórico da ação |  |  |  |  |  |  |  |  |  |  | True |  |

## `action.close`

```json
{
 "id": "action.close",
 "title": "Fechar {id}",
 "cmd": [
  "action",
  "close",
  "{id}",
  "--how",
  "{how}"
 ],
 "sub": "{title}",
 "tail": [
  "--by",
  "owner"
 ],
 "where": "both"
}
```
| id | label | ph | req | arg |
|---|---|---|---|---|
| how | como foi | enviei o draft, Heitor-demo confirmou | True |  |
| outcome | resultado | opcional: resultado observável (vira entrega WIN-####) |  | --outcome |

## `action.due`

```json
{
 "id": "action.due",
 "title": "Prazo de {id}",
 "cmd": [
  "action",
  "update",
  "{id}"
 ],
 "sub": "{due_sub}",
 "edit": true,
 "tail": [
  "--by",
  "owner"
 ],
 "where": "both"
}
```
| id | label | ph | check | hint | init | arg | xf | clear | always |
|---|---|---|---|---|---|---|---|---|---|
| due | prazo | hoje · amanhã · sex · +3d · 20/10 · 2026-10-20 | date | date | due | --due | date | ('--clear-due',) | True |

## `action.drop`

```json
{
 "id": "action.drop",
 "title": "Descartar {id}",
 "cmd": [
  "action",
  "drop",
  "{id}",
  "--reason",
  "{reason}"
 ],
 "sub": "Não foi feita e não será. O histórico fica no ledger.",
 "tail": [
  "--by",
  "owner"
 ],
 "where": "both"
}
```
| id | label | ph | req |
|---|---|---|---|
| reason | motivo | projeto cancelado | True |

## `action.merge`

```json
{
 "id": "action.merge",
 "title": "Mesclar {id}",
 "cmd": [
  "action",
  "merge",
  "{id}",
  "--into",
  "{into}",
  "--by",
  "owner"
 ],
 "sub": "“{title}” é duplicada: o que ela tem (pessoas, link, prazo, bloqueios) passa para a que fica.",
 "where": "both"
}
```
| id | label | ph | req | check | suggest | arg |
|---|---|---|---|---|---|---|
| into | mesclar em (TASK) | TASK-#### | True | merge_into | @actions |  |
| reason | motivo | opcional |  |  |  | --reason |

## `action.reopen`

```json
{
 "id": "action.reopen",
 "title": "Reabrir {id}",
 "cmd": [
  "action",
  "reopen",
  "{id}",
  "--reason",
  "{reason}"
 ],
 "sub": "{title}",
 "tail": [
  "--by",
  "owner"
 ],
 "where": "both"
}
```
| id | label | ph | req |
|---|---|---|---|
| reason | motivo | faltou a parte do México | True |

## `note.add`

```json
{
 "id": "note.add",
 "title": "Nova nota",
 "cmd": [
  "note",
  "add"
 ],
 "sub": "Cai na inbox como arquivo .md (nome: vínculo-data-note). O /dump arquiva no RAW; até lá e depois, a nota aparece no detalhe do vínculo, abaixo do histórico.",
 "order": [
  "link",
  "text"
 ],
 "where": "both"
}
```
| id | label | ph | req | multi | init | arg | check | hint | suggest | xf |
|---|---|---|---|---|---|---|---|---|---|---|
| text | nota | escreva à vontade: ideias, contexto, o que ouviu… | True | True | @text | --text |  |  |  |  |
| link | vínculo | TASK-#### · GOAL-# · PROJ-# · PROJ-#.# (opcional) |  |  | @link | --link | note_link | note_link | @link_targets | note_link |

## `note.edit`

```json
{
 "id": "note.edit",
 "title": "Editar {name}",
 "cmd": [
  "note",
  "edit",
  "{path}",
  "--text",
  "{text}"
 ],
 "sub": "Reescreve o arquivo na inbox (criada {created}); vínculo e hora de criação ficam. Depois do /dump a nota vira RAW e não se edita mais.",
 "where": "tui",
 "why": "editar a nota de hoje pede o arquivo da inbox aberto; o painel cria notas e as mostra"
}
```
| id | label | req | multi | init |
|---|---|---|---|---|
| text | nota | True | True | @text |

## `proposal.accept`

```json
{
 "id": "proposal.accept",
 "title": "Aceitar {id}",
 "cmd": [
  "proposal",
  "accept",
  "{id}",
  "--quote",
  "{quote}"
 ],
 "sub": "{summary}",
 "gate": true,
 "more": [
  [
   "prop_close",
   [
    "action",
    "close",
    "{@target}",
    "--how",
    "{how}",
    "--by",
    "owner"
   ]
  ],
  [
   "prop_effort",
   [
    "action",
    "update",
    "{@target}",
    "--effort",
    "{effort}",
    "--by",
    "owner"
   ]
  ],
  [
   "prop_merge",
   [
    "action",
    "merge",
    "{@target}",
    "--into",
    "{@into}",
    "--by",
    "owner"
   ]
  ],
  [
   "prop_drop",
   [
    "action",
    "drop",
    "{@target}",
    "--reason",
    "duplicada de {@into}",
    "--duplicate-of",
    "{@into}",
    "--by",
    "owner"
   ]
  ]
 ],
 "where": "both"
}
```
| id | label | ph | req | auto | show | init | check |
|---|---|---|---|---|---|---|---|
| quote | sua resposta | ok, pode fechar | True | surface |  |  |  |
| how | como foi |  | True |  | {'@kind': ['fechar-acao']} | @summary |  |
| effort | novo esforço | 90m · 2h · 1h30 | True |  | {'@kind': ['reestimar']} |  | duration |

## `proposal.reject`

```json
{
 "id": "proposal.reject",
 "title": "Rejeitar {id}",
 "cmd": [
  "proposal",
  "reject",
  "{id}",
  "--quote",
  "{quote}"
 ],
 "sub": "{summary}",
 "where": "both"
}
```
| id | label | ph | req | auto |
|---|---|---|---|---|
| quote | sua resposta | não, ainda falta o México | True | surface |

## `ask.answer`

```json
{
 "id": "ask.answer",
 "title": "Responder {id}",
 "cmd": [
  "ask",
  "answer",
  "{id}",
  "{answer}",
  "--by",
  "owner"
 ],
 "sub": "{text}",
 "where": "both"
}
```
| id | label | ph | req | suggest |
|---|---|---|---|---|
| answer | resposta | texto livre | True | @ask_options |

## `ask.drop`

```json
{
 "id": "ask.drop",
 "title": "Descartar {id}",
 "cmd": [
  "ask",
  "drop",
  "{id}",
  "--reason",
  "{reason}"
 ],
 "sub": "{text}",
 "tail": [
  "--by",
  "owner"
 ],
 "where": "both"
}
```
| id | label | ph | req |
|---|---|---|---|
| reason | motivo | já resolvi / não importa | True |

## `agent.arg`

```json
{
 "id": "agent.arg",
 "title": "{name}",
 "sub": "{desc}",
 "where": "tui",
 "why": "argumento de um comando ⚡ do agente (/gmail, /slack…); o painel dispara as ações ⚡ direto pela ponte, sem formulário intermediário"
}
```
| id | label | ph | req |
|---|---|---|---|
| arg | {arg_label} | {arg_ph} | @arg_req |

## `ask.free`

```json
{
 "id": "ask.free",
 "title": "Resposta livre ao agente",
 "cmd": [
  "note",
  "add",
  "--text",
  "{text}"
 ],
 "sub": "{sub}",
 "where": "tui",
 "why": "retoma a sessão do agente (claude --resume); o painel não roda o agente"
}
```
| id | label | ph | req | multi |
|---|---|---|---|---|
| text | resposta | o que o agente deve saber ou fazer | True | True |

## `outbox.draft`

```json
{
 "id": "outbox.draft",
 "title": "Rascunhar mensagem",
 "cmd": [
  "outbox",
  "draft",
  "--to",
  "{to}",
  "--text",
  "{text}"
 ],
 "sub": "Nada sai sem a sua aprovação do texto exato (porta 2). O agente envia depois, como você; o texto aprovado fica travado por hash.",
 "where": "both"
}
```
| id | label | ph | req | check | suggest | init | arg | choices | value | skip |
|---|---|---|---|---|---|---|---|---|---|---|
| to | para | id da pessoa ou #canal | True | recipient | @recipients | @to |  |  |  |  |
| text | texto | Oi … | True |  |  | @text |  |  |  |  |
| ref | ref | TASK-#### |  |  | @actions | @ref | --ref |  |  |  |
| why | por quê |  |  |  |  | @why | --why |  |  |  |
| channel | canal |  |  |  |  |  | --channel | (('slack', 'slack'), ('email', 'email')) | slack | ('slack',) |

## `outbox.approve`

```json
{
 "id": "outbox.approve",
 "title": "Aprovar {id} → {to_name}",
 "cmd": [
  "outbox",
  "approve",
  "{id}",
  "--quote",
  "{quote}"
 ],
 "sub": "Você aprova este texto exato. Se mudar uma palavra, a aprovação cai.",
 "gate": true,
 "where": "both"
}
```
| id | label | ph | req | auto |
|---|---|---|---|---|
| quote | sua aprovação | enviar {n} | True | surface |

## `outbox.cancel`

```json
{
 "id": "outbox.cancel",
 "title": "Cancelar {id}",
 "cmd": [
  "outbox",
  "cancel",
  "{id}"
 ],
 "sub": "{text}",
 "where": "both"
}
```
| id | label | ph | arg |
|---|---|---|---|
| reason | motivo | opcional | --reason |

## `focus.plan`

```json
{
 "id": "focus.plan",
 "title": "Planejar foco",
 "cmd": [
  "focus",
  "plan",
  "--days",
  "{days}"
 ],
 "sub": "Blocos EDF nas suas ações mine com prazo. Nada vai ao calendário ainda.",
 "where": "both"
}
```
| id | label | req | check | init |
|---|---|---|---|---|
| days | horizonte (dias) | True | int:1:30 | @days |

## `focus.approve`

```json
{
 "id": "focus.approve",
 "title": "Aprovar plano {id}",
 "cmd": [
  "focus",
  "approve",
  "{id}",
  "--quote",
  "{quote}"
 ],
 "sub": "Um ok libera o lote inteiro. Só depois dele o aplicar vira possível.",
 "gate": true,
 "where": "both"
}
```
| id | label | ph | req | auto |
|---|---|---|---|---|
| quote | sua aprovação | ok | True | surface |

## `focus.apply`

```json
{
 "id": "focus.apply",
 "title": "Aplicar {id}",
 "cmd": [
  "focus",
  "apply",
  "{id}",
  "--mode",
  "{mode}"
 ],
 "sub": "google cria só eventos marcados brain_focus=1 no calendário primário. ics gera um arquivo e não toca na API.",
 "gate": true,
 "where": "both"
}
```
| id | label | choices | init |
|---|---|---|---|
| mode | modo | (('ics', 'ics — arquivo local'), ('google', 'google — Calendar')) | @mode |

## `focus.sync`

```json
{
 "id": "focus.sync",
 "title": "Sincronizar o foco",
 "cmd": [
  "focus",
  "sync"
 ],
 "sub": "Blocos futuros de ações já fechadas: no modo google saem do calendário; no ics, o arquivo avisa.",
 "where": "both"
}
```
| id | label | choices | value | flag |
|---|---|---|---|---|
| mode | o que fazer | (('dry', 'só mostrar (dry-run)'), ('apply', 'remover agora')) | dry | {'dry': ['--dry-run']} |

## `publish.request`

```json
{
 "id": "publish.request",
 "title": "Pedir publicação",
 "cmd": [
  "publish",
  "request",
  "{report}",
  "--to",
  "{to}"
 ],
 "sub": "Uma aprovação por publicação. O conteúdo fica travado por hash.",
 "where": "both"
}
```
| id | label | ph | req | suggest | init | choices |
|---|---|---|---|---|---|---|
| report | report | reports/share/… (gere com Exportar) | True | @reports | @report |  |
| to | destino |  | True |  |  | @destinations |

## `publish.approve`

```json
{
 "id": "publish.approve",
 "title": "Aprovar {id}",
 "cmd": [
  "publish",
  "approve",
  "{id}",
  "--quote",
  "{quote}"
 ],
 "sub": "Publicar {report} em {destination}",
 "gate": true,
 "where": "both"
}
```
| id | label | ph | req | auto |
|---|---|---|---|---|
| quote | sua aprovação | ok, publica | True | surface |

## `decision.new`

```json
{
 "id": "decision.new",
 "title": "Registrar decisão",
 "cmd": [
  "decision",
  "add",
  "{title}"
 ],
 "tail": [
  "--by",
  "owner"
 ],
 "order": [
  "by",
  "project",
  "context",
  "why"
 ],
 "where": "both"
}
```
| id | label | ph | req | suggest | arg | many | choices | value | init | depends | skip |
|---|---|---|---|---|---|---|---|---|---|---|---|
| title | título | o que passa a valer | True |  |  |  |  |  |  |  |  |
| by | quem decidiu | marina-demo, sonia-demo | True | @people | --decided-by | True |  |  |  |  |  |
| goal | goal |  |  |  |  |  | @goal_filter | — | :goal_of |  |  |
| project | projeto |  |  |  | --project |  | @projects_of_goal | — | project | goal | ('—', '') |
| context | contexto | com base em quê (opcional) |  |  | --context |  |  |  |  |  |  |
| why | porquê | opcional |  |  | --rationale |  |  |  |  |  |  |

## `decision.supersede`

```json
{
 "id": "decision.supersede",
 "title": "Superar {id}",
 "cmd": [
  "decision",
  "supersede",
  "{id}",
  "--reason",
  "{reason}"
 ],
 "sub": "{title} — decisões são imutáveis: a superada fica no histórico.",
 "tail": [
  "--by",
  "owner"
 ],
 "where": "both"
}
```
| id | label | ph | req | suggest | arg |
|---|---|---|---|---|---|
| reason | motivo | mudou o cenário | True |  |  |
| by_decision | substituída por | DEC-#### (opcional: a decisão nova, registre antes com n) |  | @decisions | --by-decision |

## `delivery.new`

```json
{
 "id": "delivery.new",
 "title": "Registrar entrega",
 "cmd": [
  "delivery",
  "{title}"
 ],
 "sub": "Conquista com resultado, sem precisar fechar uma ação.",
 "tail": [
  "--by",
  "owner"
 ],
 "where": "both"
}
```
| id | label | ph | req | suggest | arg |
|---|---|---|---|---|---|
| title | título | o que saiu | True |  |  |
| ref | ligada a | PROJ-2 · TASK-#### · GOAL-1 |  | @plan_nodes | --ref |
| result | resultado |  |  |  | --result |
| impact | impacto |  |  |  | --impact |
| evidence | evidência | caminho do artefato/RAW (opcional) |  |  | --evidence |

## `person.new`

```json
{
 "id": "person.new",
 "title": "Nova pessoa",
 "cmd": [
  "person",
  "add",
  "{name}"
 ],
 "tail": [
  "--by",
  "owner"
 ],
 "order": [
  "id",
  "alias",
  "role",
  "rel",
  "email"
 ],
 "where": "both"
}
```
| id | label | ph | req | arg | many | choices | value |
|---|---|---|---|---|---|---|---|
| name | nome | Nome Sobrenome | True |  |  |  |  |
| id | id curto | derivado do nome |  | --id |  |  |  |
| alias | aliases | Lu, Lu M. |  | --alias | True |  |  |
| role | papel |  |  | --role |  |  |  |
| rel | relação |  |  | --relation |  | (('par', 'par'), ('gestor', 'gestor'), ('stakeholder', 'stakeholder'), ('time', 'time')) | par |
| email | e-mail |  |  | --email |  |  |  |

## `person.edit`

```json
{
 "id": "person.edit",
 "title": "Editar {id}",
 "cmd": [
  "person",
  "update",
  "{id}"
 ],
 "sub": "Para aliases novos use a. A CLI não apaga campos, só os troca.",
 "edit": true,
 "tail": [
  "--by",
  "owner"
 ],
 "where": "both"
}
```
| id | label | req | init | arg | suggest |
|---|---|---|---|---|---|
| name | nome | True | name | --name |  |
| role | papel |  | role | --role |  |
| rel | relação |  | relation | --relation | @relations |
| email | e-mail |  | email | --email |  |

## `person.alias`

```json
{
 "id": "person.alias",
 "title": "Alias para {id}",
 "cmd": [
  "person",
  "alias",
  "{id}",
  "{*al}"
 ],
 "sub": "Evita uma segunda ficha para a mesma pessoa.",
 "tail": [
  "--by",
  "owner"
 ],
 "where": "both"
}
```
| id | label | ph | req |
|---|---|---|---|
| al | aliases | Mari-demo, M.-demo | True |

## `person.resolve`

```json
{
 "id": "person.resolve",
 "title": "Quem é…?",
 "cmd": [
  "person",
  "resolve",
  "{text}"
 ],
 "sub": "Diz a quem o texto se refere, sem gravar nada. Ambíguo vira erro: a pergunta é sua.",
 "where": "both"
}
```
| id | label | ph | req |
|---|---|---|---|
| text | nome ou alias | a Marina-demo | True |

## `memory.ask`

```json
{
 "id": "memory.ask",
 "title": "Memória: perguntar",
 "cmd": [
  "memory",
  "{mode}",
  "{q}",
  "--bank",
  "{bank}"
 ],
 "sub": "recall devolve trechos; reflect pede uma resposta sintetizada. Confirme no arquivo do vault antes de afirmar.",
 "where": "tui",
 "why": "o painel não fala com o servidor da memória; a busca dele é o índice"
}
```
| id | label | ph | req | choices | arg |
|---|---|---|---|---|---|
| q | pergunta | o que foi decidido sobre o forno? | True |  |  |
| mode | como |  |  | (('recall', 'recall — trechos'), ('reflect', 'reflect — resposta sintetizada')) |  |
| bank | banco |  |  | (('mem', 'mem'), ('raw', 'raw')) |  |
| tags | tags | proj:PROJ-1,pessoa:marina-demo (opcional) |  |  | --tags |

## `feedback.new`

```json
{
 "id": "feedback.new",
 "title": "Sugestão ou bug",
 "cmd": [
  "feedback",
  "add",
  "{title}",
  "--kind",
  "{kind}"
 ],
 "sub": "porta 7 — vira issue pública no repo do framework; sem dados pessoais (a porta recusa)",
 "gate": true,
 "tail": [
  "--by",
  "owner"
 ],
 "where": "both"
}
```
| id | label | choices | value | ph | req | check | multi | arg | flag | show | always | auto |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| kind | tipo | (('sugestao', '💡 sugestão'), ('bug', '🐞 bug')) | sugestao |  |  |  |  |  |  |  |  |  |
| title | título |  |  | curto e claro | True | fb_dup |  |  |  |  |  |  |
| body | descrição |  |  | o que, onde, como reproduzir |  |  | True | --body |  |  |  |  |
| pub | publicar | (('agora', 'agora — cria a issue já'), ('depois', 'depois — só registra (--no-push)')) | agora |  |  |  |  |  | {'depois': ['--no-push']} |  |  |  |
| force | criar mesmo assim | (('nao', 'não'), ('sim', 'sim (--force)')) | nao |  |  |  |  |  | {'sim': ['--force']} | fb_dup |  |  |
| quote | sua aprovação |  |  | digite a resposta literal, ex.: ok | True |  |  | --approval |  | {'pub': ['agora']} | True | surface |

## `feedback.withdraw`

```json
{
 "id": "feedback.withdraw",
 "title": "Retirar {id}",
 "cmd": [
  "feedback",
  "withdraw",
  "{id}"
 ],
 "sub": "{title} — rascunho ainda não publicado; fica no ledger como retirado.",
 "tail": [
  "--by",
  "owner"
 ],
 "where": "both"
}
```
| id | label | ph | req | arg |
|---|---|---|---|---|
| reason | motivo | duplicado, não faz mais sentido… | True | --reason |

## `feedback.retract`

```json
{
 "id": "feedback.retract",
 "title": "Retratar {id}",
 "cmd": [
  "feedback",
  "retract",
  "{id}"
 ],
 "sub": "porta 7 — {title}. Comentário e texto vão para a issue pública no GitHub (sem dados pessoais).",
 "gate": true,
 "tail": [
  "--by",
  "owner"
 ],
 "where": "both"
}
```
| id | label | choices | value | flag | ph | req | arg | multi | show | init | always | auto |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| mode | como retratar | (('withdraw', 'retirar — fecha a issue como não planejada'), ('correct', 'corrigir — atualiza o texto da issue (gate)')) | withdraw | {'withdraw': ['--withdraw'], 'correct': ['--correct']} |  |  |  |  |  |  |  |  |
| reason | motivo |  |  |  | motivo que vai para o comentário público da issue | True | --reason |  |  |  |  |  |
| body | novo corpo |  |  |  | descrição corrigida (sem dados pessoais) | True | --body | True | {'mode': ['correct']} | body |  |  |
| quote | sua aprovação |  |  |  | digite a resposta literal, ex.: ok | True | --approval |  | {'mode': ['correct']} |  | True | surface |

## `process.new`

```json
{
 "id": "process.new",
 "title": "Novo processo",
 "cmd": [
  "process",
  "add",
  "{title}",
  "--by",
  "owner"
 ],
 "sub": "Horas/mês = execuções/mês × duração × nº de executores; quem calcula é o CLI.",
 "where": "both"
}
```
| id | label | ph | req | init | arg | choices | check | suggest | value | skip | xf | always |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| title | título | Fechamento mensal | True | title | --title |  |  |  |  |  |  |  |
| area | área |  |  | area | --area | @areas |  |  |  |  |  |  |
| owner | responsável | id ou alias da pessoa (1) |  | owner | --owner |  | people | @people |  |  |  |  |
| executors | executores | ids ou aliases, vírgula |  | executors:csv | --executor |  | people | @people |  |  |  |  |
| recurrence | recorrência |  |  | recurrence | --recurrence | @recurrence |  |  | — | ('—',) |  |  |
| per_month | execuções/mês | só sob-demanda / por-evento |  | per_month:num | --per-month |  | num |  |  |  | num |  |
| duration | duração | por execução: 45m · 1h30m |  | duration_min:dur | --duration |  | duration_pos |  |  |  |  |  |
| tools | ferramentas | Sheets, Jira |  | tools:csv | --tools |  |  |  |  |  |  |  |
| io | entradas → saídas | planilha de vendas → relatório fechado |  | io | --io |  |  |  |  |  |  |  |
| pain | dor | uma dor a adicionar (opcional) |  |  | --pain |  |  |  |  |  |  | True |
| maturity | maturidade | 1–5 |  | maturity | --maturity |  | int:1:5 |  |  |  |  |  |
| note | nota | opcional |  |  | --note |  |  |  |  |  |  | True |

## `process.edit`

```json
{
 "id": "process.edit",
 "title": "Editar {id}",
 "cmd": [
  "process",
  "update",
  "{id}",
  "--by",
  "owner"
 ],
 "sub": "Só o que mudou vai para a CLI. Executores e ferramentas substituem a lista; dor e nota são acrescentadas.",
 "edit": true,
 "where": "both"
}
```
| id | label | ph | req | init | arg | choices | check | suggest | value | skip | xf | always |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| title | título | Fechamento mensal | True | title | --title |  |  |  |  |  |  |  |
| area | área |  |  | area | --area | @areas |  |  |  |  |  |  |
| owner | responsável | id ou alias da pessoa (1) |  | owner | --owner |  | people | @people |  |  |  |  |
| executors | executores | ids ou aliases, vírgula |  | executors:csv | --executor |  | people | @people |  |  |  |  |
| recurrence | recorrência |  |  | recurrence | --recurrence | @recurrence |  |  | — | ('—',) |  |  |
| per_month | execuções/mês | só sob-demanda / por-evento |  | per_month:num | --per-month |  | num |  |  |  | num |  |
| duration | duração | por execução: 45m · 1h30m |  | duration_min:dur | --duration |  | duration_pos |  |  |  |  |  |
| tools | ferramentas | Sheets, Jira |  | tools:csv | --tools |  |  |  |  |  |  |  |
| io | entradas → saídas | planilha de vendas → relatório fechado |  | io | --io |  |  |  |  |  |  |  |
| pain | dor | uma dor a adicionar (opcional) |  |  | --pain |  |  |  |  |  |  | True |
| maturity | maturidade | 1–5 |  | maturity | --maturity |  | int:1:5 |  |  |  |  |  |
| note | nota | opcional |  |  | --note |  |  |  |  |  |  | True |

## `process.retire`

```json
{
 "id": "process.retire",
 "title": "Aposentar {id}",
 "cmd": [
  "process",
  "retire",
  "{id}",
  "--reason",
  "{reason}"
 ],
 "sub": "{title}",
 "tail": [
  "--by",
  "owner"
 ],
 "where": "both"
}
```
| id | label | ph | req |
|---|---|---|---|
| reason | motivo | deixou de existir | True |

## `opportunity.new`

```json
{
 "id": "opportunity.new",
 "title": "Nova oportunidade",
 "cmd": [
  "opportunity",
  "add",
  "{title}",
  "--by",
  "owner"
 ],
 "sub": "Nasce em 'ideia'. O detector de duplicatas olha título e problema antes de gravar.",
 "where": "both"
}
```
| id | label | ph | req | init | arg | choices | check | suggest | value | xf | always |
|---|---|---|---|---|---|---|---|---|---|---|---|
| title | título | Automatizar a conciliação | True | title | --title |  |  |  |  |  |  |
| area | área |  |  | area | --area | @areas |  |  |  |  |  |
| process | processo | PROC-#### (opcional) |  | process | --process |  | proc | @processes |  |  |  |
| kind | tipo |  |  | kind | --kind | @opp_kinds |  |  | melhoria-de-processo |  |  |
| problem | problema | o que dói hoje |  | problem | --problem |  |  |  |  |  |  |
| suggestion | sugestão | como resolver |  | suggestion | --suggestion |  |  |  |  |  |  |
| gain | ganho esperado | texto livre |  | gain | --gain |  |  |  |  |  |  |
| hours | horas/mês poupadas | declarado por você (opcional) |  | hours_saved:num | --hours-saved |  | num |  |  | num |  |
| goal | goal | GOAL-# (opcional) |  | goal | --goal |  | goal | @goals |  |  |  |
| people | pessoas | ids ou aliases, vírgula (opcional) |  |  | --person |  | people | @people |  |  | True |

## `opportunity.edit`

```json
{
 "id": "opportunity.edit",
 "title": "Editar {id}",
 "cmd": [
  "opportunity",
  "update",
  "{id}",
  "--by",
  "owner"
 ],
 "sub": "Só o que mudou vai para a CLI. Status, ICE e promoção têm teclas próprias (s, i, p).",
 "edit": true,
 "where": "both"
}
```
| id | label | ph | req | init | arg | choices | check | suggest | value | xf | always |
|---|---|---|---|---|---|---|---|---|---|---|---|
| title | título | Automatizar a conciliação | True | title | --title |  |  |  |  |  |  |
| area | área |  |  | area | --area | @areas |  |  |  |  |  |
| process | processo | PROC-#### (opcional) |  | process | --process |  | proc | @processes |  |  |  |
| kind | tipo |  |  | kind | --kind | @opp_kinds |  |  | melhoria-de-processo |  |  |
| problem | problema | o que dói hoje |  | problem | --problem |  |  |  |  |  |  |
| suggestion | sugestão | como resolver |  | suggestion | --suggestion |  |  |  |  |  |  |
| gain | ganho esperado | texto livre |  | gain | --gain |  |  |  |  |  |  |
| hours | horas/mês poupadas | declarado por você (opcional) |  | hours_saved:num | --hours-saved |  | num |  |  | num |  |
| goal | goal | GOAL-# (opcional) |  | goal | --goal |  | goal | @goals |  |  |  |
| people | pessoas | ids ou aliases, vírgula (opcional) |  |  | --person |  | people | @people |  |  | True |

## `opportunity.status`

```json
{
 "id": "opportunity.status",
 "title": "Status de {id}",
 "cmd": [
  "opportunity",
  "status",
  "{id}",
  "{status}"
 ],
 "sub": "{title} · em-espera e descartada pedem motivo; em-andamento só nasce da promoção (p).",
 "tail": [
  "--by",
  "owner"
 ],
 "where": "both"
}
```
| id | label | choices | check | init | ph | req | show | arg |
|---|---|---|---|---|---|---|---|---|
| status | estágio | @opp_status | opp_status | status |  |  |  |  |
| reason | motivo |  |  |  | por que fica assim | True | {'status': ['em-espera', 'descartada']} | --reason |

## `opportunity.score`

```json
{
 "id": "opportunity.score",
 "title": "ICE de {id}",
 "cmd": [
  "opportunity",
  "score",
  "{id}",
  "--impact",
  "{impact}",
  "--confidence",
  "{confidence}",
  "--ease",
  "{ease}"
 ],
 "sub": "Score = impacto × confiança × facilidade (1–125). O CLI calcula e mostra o resultado.{ice_reason}",
 "tail": [
  "--by",
  "owner"
 ],
 "help": "ice",
 "where": "both"
}
```
| id | label | req | choices | hint | init |
|---|---|---|---|---|---|
| impact | @ice:impact | True | @ice:impact | ice_impact | impact |
| confidence | @ice:confidence | True | @ice:confidence | ice:confidence | confidence |
| ease | @ice:ease | True | @ice:ease | ice:ease | ease |

## `opportunity.evidence`

```json
{
 "id": "opportunity.evidence",
 "title": "Evidência de {id}",
 "cmd": [
  "opportunity",
  "evidence",
  "{id}",
  "--source",
  "{source}"
 ],
 "sub": "Artefato ou RAW que reforça esta oportunidade.",
 "tail": [
  "--by",
  "owner"
 ],
 "where": "both"
}
```
| id | label | ph | req | suggest |
|---|---|---|---|---|
| source | fonte | PROCESSED/2026/10/reuniao.md | True | @artifacts |

## `opportunity.promote`

```json
{
 "id": "opportunity.promote",
 "title": "Promover {id}",
 "cmd": [
  "opportunity",
  "promote",
  "{id}",
  "--level",
  "{level}"
 ],
 "sub": "Criar nó do PLANNING (goal, projeto ou entregável) é mudança estrutural: único gate do sistema. Nasce em PLANNING/goals.md, com linha em PLANNING/log.md e no ledger; a oportunidade vira em-andamento.",
 "gate": true,
 "where": "both"
}
```
| id | label | choices | hint | value | show | arg | req | init | base | ph | always | auto |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| level | nível | (('project', 'projeto — num goal'), ('deliverable', 'entregável — num projeto'), ('goal', 'goal novo')) | promote_diff | project |  |  |  |  |  |  |  |  |
| goal | goal alvo | @goals_active |  |  | {'level': ['project']} | --goal |  |  |  |  |  |  |
| project | projeto alvo | @projects_active |  |  | {'level': ['deliverable']} | --project |  |  |  |  |  |  |
| title | título do nó |  |  |  |  | --title | True | title | title |  |  |  |
| reason | motivo |  |  |  |  | --reason |  |  |  | opcional |  |  |
| quote | sua aprovação |  |  |  |  | --approval | True |  |  | digite a resposta literal, ex.: ok | True | surface |

## `area.new`

```json
{
 "id": "area.new",
 "title": "Nova área",
 "cmd": [
  "area",
  "add",
  "{slug}",
  "--by",
  "owner"
 ],
 "sub": "Áreas são do ledger: cadastre quantas quiser.",
 "where": "both"
}
```
| id | label | ph | req | check | arg |
|---|---|---|---|---|---|
| slug | id | operacoes | True | slug |  |
| name | nome | Operações |  |  | --name |
| alias | aliases | Ops, Operacoes (vírgula) |  |  | --alias |
| note | nota |  |  |  | --note |

## `area.edit`

```json
{
 "id": "area.edit",
 "title": "Editar a área {id}",
 "cmd": [
  "area",
  "update",
  "{id}",
  "--by",
  "owner"
 ],
 "sub": "Aliases novos são acrescentados.",
 "edit": true,
 "where": "both"
}
```
| id | label | req | init | arg | ph | always |
|---|---|---|---|---|---|---|
| name | nome | True | name | --name |  |  |
| alias | novo alias |  |  | --alias | vírgula | True |
| note | nota |  | note | --note |  |  |

## `doc.link`

```json
{
 "id": "doc.link",
 "title": "Ligar documento a {target}",
 "cmd": [
  "doc",
  "link",
  "{target}",
  "--kind",
  "{kind}",
  "--ref",
  "{ref}",
  "--by",
  "owner"
 ],
 "sub": "Playbook vigiado do Drive: o /update só relê quando o modifiedTime muda.",
 "where": "both"
}
```
| id | label | req | show | suggest | init | choices | value | ph | arg | check | flag |
|---|---|---|---|---|---|---|---|---|---|---|---|
| target | ligar a | True | no_target_ctx | @doc_targets | @target |  |  |  |  |  |  |
| kind | tipo |  |  |  |  | @doc_kinds | playbook |  |  |  |  |
| ref | ref | True |  |  |  |  |  | URL, id do Drive ou caminho do vault |  |  |  |
| title | título |  |  |  |  |  |  | opcional | --title |  |  |
| watch | vigiar |  |  |  |  | (('não', 'não'), ('sim', 'sim')) | não |  |  | doc_watch | {'sim': ['--watch']} |

## `doc.unlink`

```json
{
 "id": "doc.unlink",
 "title": "Desligar o documento de {target}",
 "cmd": [
  "doc",
  "unlink",
  "{target}",
  "--ref",
  "{ref}",
  "--by",
  "owner"
 ],
 "sub": "{doc_title} — o documento continua onde está; só a ligação sai.",
 "where": "both"
}
```

## `watch.add`

```json
{
 "id": "watch.add",
 "title": "Adicionar fonte ao watch.toml",
 "cmd": [
  "watch",
  "add",
  "{key}",
  "--kind",
  "{kind}"
 ],
 "sub": "Fonte que não está no watch.toml não é puxada pelo /update nem pelo noturno. Os campos mudam com o tipo.",
 "order": [
  "key",
  "kind",
  "window",
  "note",
  "channel",
  "user",
  "query",
  "folder",
  "doc",
  "path",
  "jscope",
  "cloud",
  "mode",
  "exclude",
  "enabled",
  "other"
 ],
 "where": "both"
}
```
| id | label | ph | req | check | init | arg | choices | value | show | set | hint | base | xf | flag |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| key | key | slack-time-dados | True | watch_key | key |  |  |  |  |  |  |  |  |  |
| note | nota | para que serve esta fonte |  |  | note | --note |  |  |  |  |  |  |  |  |
| kind | tipo |  |  |  | kind |  | @source_kinds | gmail |  |  |  |  |  |  |
| channel | canal | #time-dados ou @pessoa | True |  | channel |  |  |  | {'kind': ['slack']} | channel |  |  |  |  |
| user | só de quem | @pessoa (opcional) |  |  | user |  |  |  | {'kind': ['slack']} | user |  |  |  |  |
| exclude | ignorar (DMs) | U12345, @fulano (opcional) |  |  | exclude:csv |  |  |  | {'kind': ['slack-dm']} | exclude |  |  |  |  |
| query | filtro | from:alguem label:x (opcional; busca do Gmail) |  |  | query |  |  |  | {'kind': ['gmail']} | query |  |  |  |  |
| folder | pasta (URL) | https://drive.google.com/drive/folders/… | True | drive | folder |  |  |  | {'kind': ['drive']} | folder | drive |  |  |  |
| doc | doc (URL) | URL do Doc, Planilha ou Slides | True | drive | doc |  |  |  | {'kind': ['drive-doc']} | doc | drive |  |  |  |
| jscope | o quê |  |  |  | jql:jscope |  | (('mine', 'meus cards (atribuído, reporter ou observador)'), ('epic', 'épico (os filhos dele)'), ('project', 'projeto'), ('board', 'board (o projeto do board)'), ('filter', 'filtro salvo'), ('jql', 'JQL livre')) |  | {'kind': ['jira']} | jql |  | jql | jql |  |
| jref | chave / URL | OPS-123 · OPS · URL do épico, board ou filtro · JQL | True | jira | jql |  |  |  | {'kind': ['jira'], 'jscope!': ['mine']} |  | jira | jql |  |  |
| mode | leitura |  |  |  | mode |  | (('', 'só o que mudou (janela)'), ('state', 'estado completo (o que está aberto)')) |  | {'kind': ['jira']} |  |  |  |  | {'state': ['--set', 'mode=state']} |
| cloud | site | <site>.atlassian.net (vem da URL, se colar uma) |  |  | cloud:cloud0 |  |  |  | {'kind': ['jira']} | cloud |  | cloud | jira_cloud |  |
| path | pasta local | ~/Github/ | True |  | path |  |  |  | {'kind': ['github']} | path |  |  |  |  |
| window | janela | auto · 1d · 7d |  |  | window | --window |  |  | {'kind!': ['drive-doc', 'github'], 'mode!': ['state']} |  |  |  |  |  |
| other | outros | campo=valor; campo=valor |  | pairs | :source_other |  |  |  |  | * |  |  |  |  |

## `watch.edit`

```json
{
 "id": "watch.edit",
 "title": "Editar a fonte {key0}",
 "cmd": [
  "watch",
  "edit",
  "{key0}"
 ],
 "sub": "Mudar a key renomeia a fonte; o histórico de pulls fica na key antiga.",
 "edit": true,
 "order": [
  "key",
  "kind",
  "window",
  "note",
  "channel",
  "user",
  "query",
  "folder",
  "doc",
  "path",
  "jscope",
  "cloud",
  "mode",
  "exclude",
  "enabled",
  "other"
 ],
 "where": "both"
}
```
| id | label | ph | req | check | init | arg | clear | choices | value | show | set | hint | base | xf | flag |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| key | key | slack-time-dados | True | watch_key | key | --rename |  |  |  |  |  |  |  |  |  |
| note | nota | para que serve esta fonte |  |  | note | --note | ('--unset', 'note') |  |  |  |  |  |  |  |  |
| kind | tipo |  |  |  | kind | --kind |  | @source_kinds | gmail |  |  |  |  |  |  |
| channel | canal | #time-dados ou @pessoa | True |  | channel |  | ('--unset', 'channel') |  |  | {'kind': ['slack']} | channel |  |  |  |  |
| user | só de quem | @pessoa (opcional) |  |  | user |  | ('--unset', 'user') |  |  | {'kind': ['slack']} | user |  |  |  |  |
| exclude | ignorar (DMs) | U12345, @fulano (opcional) |  |  | exclude:csv |  | ('--unset', 'exclude') |  |  | {'kind': ['slack-dm']} | exclude |  |  |  |  |
| query | filtro | from:alguem label:x (opcional; busca do Gmail) |  |  | query |  | ('--unset', 'query') |  |  | {'kind': ['gmail']} | query |  |  |  |  |
| folder | pasta (URL) | https://drive.google.com/drive/folders/… | True | drive | folder |  | ('--unset', 'folder') |  |  | {'kind': ['drive']} | folder | drive |  |  |  |
| doc | doc (URL) | URL do Doc, Planilha ou Slides | True | drive | doc |  | ('--unset', 'doc') |  |  | {'kind': ['drive-doc']} | doc | drive |  |  |  |
| jscope | o quê |  |  |  | jql:jscope |  | ('--unset', 'jql') | (('mine', 'meus cards (atribuído, reporter ou observador)'), ('epic', 'épico (os filhos dele)'), ('project', 'projeto'), ('board', 'board (o projeto do board)'), ('filter', 'filtro salvo'), ('jql', 'JQL livre')) |  | {'kind': ['jira']} | jql |  | jql | jql |  |
| jref | chave / URL | OPS-123 · OPS · URL do épico, board ou filtro · JQL | True | jira | jql |  |  |  |  | {'kind': ['jira'], 'jscope!': ['mine']} |  | jira | jql |  |  |
| mode | leitura |  |  |  | mode |  | ('--unset', 'mode') | (('', 'só o que mudou (janela)'), ('state', 'estado completo (o que está aberto)')) |  | {'kind': ['jira']} |  |  |  |  | {'state': ['--set', 'mode=state']} |
| cloud | site | <site>.atlassian.net (vem da URL, se colar uma) |  |  | cloud:cloud0 |  | ('--unset', 'cloud') |  |  | {'kind': ['jira']} | cloud |  | cloud | jira_cloud |  |
| path | pasta local | ~/Github/ | True |  | path |  | ('--unset', 'path') |  |  | {'kind': ['github']} | path |  |  |  |  |
| window | janela | auto · 1d · 7d |  |  | window | --window | ('--unset', 'window') |  |  | {'kind!': ['drive-doc', 'github'], 'mode!': ['state']} |  |  |  |  |  |
| enabled | ativa |  |  |  | enabled:bool |  |  | (('true', 'sim — puxar normalmente'), ('false', 'não — desligada')) | true |  | enabled |  |  |  |  |
| other | outros | campo=valor; campo=valor |  | pairs | :source_other |  |  |  |  |  | * |  |  |  |  |

## `watch.remove`

```json
{
 "id": "watch.remove",
 "title": "Remover a fonte {key}",
 "cmd": [
  "watch",
  "remove",
  "{key}"
 ],
 "sub": "O /update e o noturno deixam de puxá-la, e o registro de pulls sai da lista (inclusive o aviso de erro). Fonte avulsa, que não está no watch.toml, só sai da lista. Snapshots já gravados e o ledger ficam.",
 "where": "both"
}
```

## `open.set`

```json
{
 "id": "open.set",
 "title": "Como abrir arquivos",
 "cmd": [
  "files",
  "set"
 ],
 "sub": "Vale para o painel. O mapa por extensão continua em [open] ou [tui.open].",
 "where": "both"
}
```
| id | label | choices | value | arg | ph | skip |
|---|---|---|---|---|---|---|
| mode | modo | (('auto', 'automático — editor se houver, senão aqui'), ('ide', 'sempre no editor'), ('brain', 'sempre aqui')) | auto | --mode |  |  |
| ide | editor |  |  | --ide | Cursor · VS Code · Zed · vazio mantém | ('',) |

## `memory.mode`

```json
{
 "id": "memory.mode",
 "title": "Memória: modo e provedores",
 "cmd": [
  "memory",
  "setup",
  "--mode",
  "{mode}"
 ],
 "sub": "Embeddings local (bge-m3 no LM Studio) ou de nuvem, nos dois modos; o LLM do full é sempre de nuvem (o texto do vault vai a ele). No full, o recomendado dos embeddings é o de nuvem. As chaves vão ao config/.env (nunca voltam em output) e o container é recriado pelo fluxo. No painel: Configurações › Memória.",
 "gate": true,
 "edit": true,
 "where": "tui",
 "why": "o painel tem o passo Memória dedicado (Configurações), com o mesmo resultado"
}
```
| id | label | choices | value | init | show | arg | ph | depends | secret | req |
|---|---|---|---|---|---|---|---|---|---|---|
| mode | modo | (('none', 'nenhuma — busca por palavra'), ('embed', 'embed — semântica; local ou nuvem'), ('full', 'full — fatos; LLM de nuvem')) | embed | mode |  |  |  |  |  |  |
| provider | LLM | @memory_llm |  | provider | {'mode': ['full']} | --provider |  |  |  |  |
| model | modelo do LLM |  |  |  | {'mode': ['full'], 'provider': ['openai']} | --model | gpt-… (exigido no OpenAI) |  |  |  |
| embeddings | embeddings | @memory_embs |  | embeddings | {'mode': ['embed', 'full']} | --embeddings |  | mode |  |  |
| reranker | reranker | @memory_reranker |  | reranker | {'mode': ['embed', 'full']} | --reranker |  |  |  |  |
| key | API key (LLM) |  |  |  | {'mode': ['full']} | --key | vazio = mantém a do .env |  | True |  |
| emb_key | API key (embeddings) |  |  |  | {'mode': ['embed', 'full']} | --emb-key | vazio = mantém a do .env |  | True |  |
| reranker_key | API key (reranker) |  |  |  | {'mode': ['embed', 'full'], 'reranker!': ['', 'off']} | --reranker-key | vazio = mantém (fireworks nos embeddings e no reranker usam a mesma conta) |  | True |  |
| quote | sua aprovação |  |  |  | {'mode': ['full']} | --approval | digite a resposta literal, ex.: ok |  |  | True |

## `memory.provider`

```json
{
 "id": "memory.provider",
 "title": "Provedor da memória",
 "cmd": [
  "memory",
  "providers",
  "set",
  "{slot}",
  "--provider",
  "{provider}"
 ],
 "sub": "A escolha vai ao config/.env (chave nunca volta em output) e ao [memory]. Provedor de LLM por assinatura (claude-code, xai-oauth…) não tem chave de API: autentique com `brain memory auth <provedor>`. Trocou embeddings? vetores antigos ficam incompatíveis — brain memory rebuild. Depois recrie o container (modo full inclui o override): docker compose -f services/compose.yaml -f services/compose.full.yaml --env-file config/.env up -d — no embed, sem o segundo -f. No full, trocar embeddings (local ↔ nuvem) exige o rebuild e repaga a extração; o LLM é sempre de nuvem (embeddings local e decisor local /v1/systemone não mandam texto para fora).",
 "where": "tui",
 "why": "o painel junta modo e provedores numa tela só (Configurações › Memória), com todos os campos deste formulário, e aplica pela rota do passo Memória — que também recria o servidor"
}
```
| id | label | choices | value | depends | init | ph | show | hint | arg | secret | check |
|---|---|---|---|---|---|---|---|---|---|---|---|
| slot | slot | (('llm', 'LLM — só vale no modo full'), ('embeddings', 'embeddings'), ('reranker', 'reranker'), ('decision', 'decisão — opcional (só full): juiz rápido que corta ~40% das chamadas')) | embeddings |  |  |  |  |  |  |  |  |
| provider | provedor | @providers |  | slot | @provider |  |  |  |  |  |  |
| model | modelo |  |  |  |  | vazio = recomendado do provedor | need_model | provider_model | --model |  |  |
| advanced | avançado | (('off', 'não — o Brain instala e preenche'), ('on', 'sim — informar a URL')) | off |  |  |  | {'slot': ['decision'], 'provider': ['local']} |  |  |  |  |
| base_url | base URL |  |  |  |  | custom / openai-wire / local /v1/systemone | need_base_url |  | --base-url |  |  |
| key | API key |  |  |  |  | vazio = mantém a do config/.env | need_provider_key |  | --key | True |  |
| models | modelos por operação |  |  |  |  | retain=…,consolidation=… (vazio = recomendados; auto = segue o mais novo) | {'slot': ['llm']} |  | --models |  |  |
| effort | esforço | (('', 'padrão (o do Brain ou o do modelo)'), ('none', 'none — sem raciocínio'), ('minimal', 'minimal'), ('low', 'low'), ('medium', 'medium'), ('high', 'high'), ('xhigh', 'xhigh'), ('max', 'max')) |  |  |  |  | {'slot': ['llm']} |  | --effort |  |  |
| efforts | esforço por operação |  |  |  |  | retain=low,reflect=high… (vazio = o do padrão) | {'slot': ['llm']} |  | --efforts |  |  |
| recall | usar no recall | (('off', 'off — só consolidação/reflect (padrão)'), ('on', 'on — julga cada candidato no recall (exige top-N; sem fallback)')) | off |  | @recall |  | {'slot': ['decision'], 'provider': ['hindsight', 'openai', 'typesafe']} | recall_note | --recall |  | recall_candidates |
| candidates | top-N candidatos |  |  |  |  | exigido com recall on; vazio = default do reranker | show_candidates |  | --candidates |  | int:1:500 |
