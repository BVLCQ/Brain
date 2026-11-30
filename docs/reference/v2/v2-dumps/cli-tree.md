# v2 CLI tree (machine dump of `brainlib.cli.build_parser()`, Brain 2.63.4)

Top-level commands: **57** · command paths (commands + subcommands): **213**.
v3 has no CLI: every row here must map to a UI action, an MCP tool, a job, or an explicit drop (see `appendix/C-cli-to-v3-map.md`).

### `brain init`

semeia o vault a partir de template/ (nunca sobrescreve)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--owner-name` | Store |  |  |  | seu nome (o id sai dele); sem isso, o `brain setup` pergunta |
| `--owner-id` | Store |  |  |  | só para forçar um id; por padrão é gerado do nome |
| `--alias` | Append |  |  |  |  |
| `--email` | Store |  |  |  |  |

### `brain person`

pessoas e aliases


### `brain person add`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `name` | positional |  |  | yes |  |
| `--id` | Store |  |  |  |  |
| `--alias` | Append |  |  |  |  |
| `--role` | Store |  |  |  |  |
| `--relation` | Store |  |  |  |  |
| `--email` | Store |  |  |  |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain person alias`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `aliases` | positional nargs=+ |  |  | yes |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain person update`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--name` | Store |  |  |  |  |
| `--role` | Store |  |  |  |  |
| `--relation` | Store |  |  |  |  |
| `--email` | Store |  |  |  |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain person merge`

funde uma ficha duplicada em outra (a duplicada é aposentada)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes | ficha duplicada, que deixa de existir |
| `--into` | Store |  |  | yes | ficha que fica |
| `--reason` | Store |  |  |  |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain person resolve`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `text` | positional |  |  | yes |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain person list`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--json` | StoreTrue |  |  |  |  |

### `brain action`

ações TASK-####


### `brain action open`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `title` | positional |  |  | yes |  |
| `--owner` | Store |  |  |  | id/alias do dono da ação (padrão: você) |
| `--list` | Store | mine, waiting, watching |  |  |  |
| `--due` | Store |  |  |  |  |
| `--due-suggested` | StoreTrue |  |  |  | o prazo é sugestão do agente (--by agent); aparece em roxo até o dono definir/confirmar |
| `--due-reason` | Store |  |  |  | por que essa data (com --due-suggested) |
| `--due-none-reason` | Store |  |  |  | agente, sem --due: por que não há base para sugerir prazo ('não consta') |
| `--effort` | Store |  |  |  | 90m · 2h · 1h30 · 1d |
| `--project` | Store |  |  |  |  |
| `--deliverable` | Store |  |  |  |  |
| `--blocked-by` | Store |  |  |  |  |
| `--unblocks` | Store |  |  |  |  |
| `--people` | Append |  |  |  | pessoas envolvidas (ids/aliases, vírgula) |
| `--priority` | Store | alta, normal, baixa |  |  |  |
| `--link` | Store |  |  |  |  |
| `--origin` | Store |  |  |  |  |
| `--force` | StoreTrue |  |  |  | grava mesmo parecida com outra (você conferiu: é outra ação); o par fica julgado |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain action update`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--note` | Store |  |  |  |  |
| `--status` | Store | aberta, fazendo, aguardando |  |  |  |
| `--title` | Store |  |  |  |  |
| `--owner` | Store |  |  |  |  |
| `--list` | Store | mine, waiting, watching |  |  |  |
| `--due` | Store |  |  |  |  |
| `--due-suggested` | StoreTrue |  |  |  | o prazo é sugestão do agente (--by agent); aparece em roxo até o dono definir/confirmar |
| `--due-reason` | Store |  |  |  | por que essa data (com --due-suggested) |
| `--confirm-due` | StoreTrue |  |  |  | dono aceita o prazo sugerido como está (--by owner) |
| `--clear-due` | StoreTrue |  |  |  |  |
| `--park` | StoreTrue |  |  |  | "depois": adia de propósito (--by owner); sai do foco e da vista "esta semana" e não conta como atrasada |
| `--unpark` | StoreTrue |  |  |  | tira de "depois" (--by owner) |
| `--effort` | Store |  |  |  |  |
| `--project` | Store |  |  |  |  |
| `--deliverable` | Store |  |  |  |  |
| `--blocked-by` | Store |  |  |  |  |
| `--unblocks` | Store |  |  |  |  |
| `--people` | Append |  |  |  |  |
| `--priority` | Store | alta, normal, baixa |  |  |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain action close`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--how` | Store |  |  |  |  |
| `--outcome` | Store |  |  |  | resultado observável (vira entrega se houver projeto) |
| `--delivery` | StoreTrue |  |  |  | força registro em entregas |
| `--delivery-title` | Store |  |  |  |  |
| `--evidence` | Store |  |  |  |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain action drop`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--reason` | Store |  |  | yes |  |
| `--duplicate-of` | Store |  |  |  | descartada por ser duplicada desta ação (TASK-####) |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain action reopen`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--reason` | Store |  |  | yes |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain action dupes`

ações parecidas: pares abertos ainda não julgados, ou candidatos para um título novo

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--title` | Store |  |  |  | título de uma ação que vai nascer (checa antes de criar) |
| `--project` | Store |  |  |  |  |
| `--deliverable` | Store |  |  |  |  |
| `--people` | Append |  |  |  |  |
| `--link` | Store |  |  |  |  |
| `--threshold` | Store |  |  |  | similaridade mínima (padrão 0.3) |
| `--json` | StoreTrue |  |  |  |  |

### `brain action not-dup`

marca um par como ações diferentes (sai da varredura)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `other` | positional |  |  | yes |  |
| `--reason` | Store |  |  | yes |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain action merge`

unifica: ID é descartada e passa pessoas/link/prazo/bloqueios para --into (dono)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes | a duplicada (sai) |
| `--into` | Store |  |  | yes | a ação que fica |
| `--title` | Store |  |  |  | novo título para a que fica |
| `--reason` | Store |  |  |  |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain action show`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain action list`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--list` | Store | mine, waiting, watching |  |  |  |
| `--project` | Store |  |  |  |  |
| `--owner` | Store |  |  |  |  |
| `--undated` | StoreTrue |  |  |  | abertas (mine/waiting) sem prazo — fila para sugerir prazo |
| `--all` | StoreTrue |  |  |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain decision`

decisões DEC-####


### `brain decision add`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `title` | positional |  |  | yes |  |
| `--decided-by` | Append |  |  | yes | quem decidiu (ids/aliases) |
| `--project` | Store |  |  |  |  |
| `--context` | Store |  |  |  |  |
| `--rationale` | Store |  |  |  |  |
| `--supersedes` | Store |  |  |  |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain decision supersede`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--by-decision` | Store |  |  |  |  |
| `--reason` | Store |  |  | yes |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain decision list`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--project` | Store |  |  |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain delivery`

entregas WIN-#### (conquistas)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `title` | positional |  |  | yes |  |
| `--ref` | Store |  |  |  | TASK-#### / PROJ-# / PROJ-#.# / GOAL-# |
| `--result` | Store |  |  |  |  |
| `--evidence` | Store |  |  |  |  |
| `--impact` | Store |  |  |  |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain artifact`

registra artefato do PROCESSED (idempotência do /dump)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `path` | positional |  |  | yes |  |
| `--kind` | Store | reuniao, documento, nota, conector |  | yes |  |
| `--title` | Store |  |  | yes |  |
| `--raw` | Store |  |  |  | arquivo bruto no RAW (idempotência por fonte) |
| `--people` | Append |  |  |  |  |
| `--projects` | Store |  |  |  |  |
| `--summary` | Store |  |  |  |  |
| `--link` | Store |  |  |  | PROC-####/OPP-#### a que o artefato pertence (ex.: leitura de playbook) |
| `--deliverable` | Store |  |  |  | PROJ-#.# que o artefato sustenta; o projeto dele entra em --projects sozinho |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain proposal`

propostas PROP-#### (o dono aceita/rejeita)


### `brain proposal add`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--kind` | Store | atualizar-acao, descartar-acao, fechar-acao, framework, mudar-plano, outro, reestimar, unificar-acao |  | yes |  |
| `--summary` | Store |  |  | yes |  |
| `--target` | Store |  |  |  |  |
| `--into` | Store |  |  |  | descartar-acao/unificar-acao: a ação que fica (--target é a duplicada) |
| `--evidence` | Store |  |  |  |  |
| `--issue-title` | Store |  |  |  | framework: título PÚBLICO da issue (sem dado do dono nem IDs do vault) |
| `--issue-body` | Store |  |  |  | framework: corpo PÚBLICO da issue no molde (`brain feedback template --kind framework`) — o dono aceita vendo este texto |
| `--issue-body-file` | Store |  |  |  | o mesmo, de um arquivo (headless não passa heredoc) |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain proposal accept`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--quote` | Store |  |  | yes | a resposta literal do dono |
| `--json` | StoreTrue |  |  |  |  |

### `brain proposal reject`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--quote` | Store |  |  | yes | a resposta literal do dono |
| `--json` | StoreTrue |  |  |  |  |

### `brain proposal list`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--all` | StoreTrue |  |  |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain review`

fila de revisão unificada (listagem derivada e aceite em lote)


### `brain review list`

lista itens pendentes de revisão nas 6 fontes

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--kind` | Store | proposal, outbox, publish, ask, focus, dupe |  |  | filtra por categoria da fila |
| `--json` | StoreTrue |  |  |  |  |

### `brain review accept`

aceita propostas PROP-#### em lote (portas e individuais são recusadas)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `ids` | positional nargs=+ |  |  | yes | IDs das propostas (ex.: PROP-0001 PROP-0002) |
| `--quote` | Store |  |  | yes | aprovação literal do dono |
| `--json` | StoreTrue |  |  |  |  |

### `brain plan`

PLANNING: árvore, estado factual, log do gate


### `brain plan show`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--json` | StoreTrue |  |  |  |  |

### `brain plan deliverable`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--status` | Store | nao-iniciado, em-andamento, feito, cancelado |  | yes |  |
| `--evidence` | Store |  |  |  |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain plan log`

registra mudança APROVADA de goal/projeto

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--diff` | Store |  |  | yes |  |
| `--reason` | Store |  |  | yes |  |
| `--evidence` | Store |  |  |  |  |
| `--approval` | Store |  |  | yes | resposta literal do dono (ex.: 'ok') |
| `--json` | StoreTrue |  |  |  |  |

### `brain plan add-goal`

cria goal (GATE: exige --approval)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `title` | positional |  |  | yes |  |
| `--horizon` | Store |  |  |  | AAAA-MM-DD |
| `--why` | Store |  |  |  | por quê: o que isto destrava |
| `--reason` | Store |  |  |  | motivo (padrão: derivado) |
| `--evidence` | Store |  |  |  |  |
| `--approval` | Store |  |  |  | resposta literal do dono (ex.: 'ok') |
| `--json` | StoreTrue |  |  |  |  |

### `brain plan add-project`

cria projeto sob um goal (GATE: exige --approval)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `goal` | positional |  |  | yes |  |
| `title` | positional |  |  | yes |  |
| `--owner` | Store |  |  |  | id ou alias da pessoa dona |
| `--reason` | Store |  |  |  | motivo (padrão: derivado) |
| `--evidence` | Store |  |  |  |  |
| `--approval` | Store |  |  |  | resposta literal do dono (ex.: 'ok') |
| `--json` | StoreTrue |  |  |  |  |

### `brain plan edit`

edita goal/projeto (GATE: exige --approval) ou entregável (sem gate)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes | GOAL-# · PROJ-# · PROJ-#.# |
| `--title` | Store |  |  |  |  |
| `--status` | Store |  |  |  | goal/projeto: ativo · congelado · depois · finalizado (o antigo fechado vale) |
| `--horizon` | Store |  |  |  | goal: AAAA-MM-DD (vazio remove) |
| `--why` | Store |  |  |  | goal: por quê (vazio remove) |
| `--owner` | Store |  |  |  | projeto: id ou alias da pessoa dona (vazio remove) |
| `--due` | Store |  |  |  | entregável: AAAA-MM-DD (vazio remove) |
| `--weight` | Store |  |  |  | entregável: inteiro a partir de 1 |
| `--reason` | Store |  |  |  | motivo (padrão: derivado) |
| `--evidence` | Store |  |  |  |  |
| `--approval` | Store |  |  |  | resposta literal do dono (ex.: 'ok') |
| `--json` | StoreTrue |  |  |  |  |

### `brain plan add-deliverable`

cria entregável num projeto (sem gate)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `project` | positional |  |  | yes |  |
| `title` | positional |  |  | yes |  |
| `--due` | Store |  |  |  | AAAA-MM-DD |
| `--weight` | Store |  | 1 |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain area`

áreas do portfólio (slug, nome, aliases)


### `brain area add`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `slug` | positional |  |  | yes |  |
| `--name` | Store |  |  |  |  |
| `--alias` | Append |  |  |  | apelidos (vírgula ou repetido) |
| `--note` | Store |  |  |  |  |
| `--by` | Store | owner, agent, system | 'owner' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain area update`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `slug` | positional |  |  | yes |  |
| `--name` | Store |  |  |  |  |
| `--alias` | Append |  |  |  | adiciona apelidos |
| `--note` | Store |  |  |  |  |
| `--by` | Store | owner, agent, system | 'owner' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain area list`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--json` | StoreTrue |  |  |  |  |

### `brain process`

processos PROC-####


### `brain process add`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `title` | positional |  |  | yes |  |
| `--area` | Store |  |  | yes |  |
| `--owner` | Store |  |  |  | responsável (1 pessoa) |
| `--executor` | Append |  |  |  | quem executa (repetível) |
| `--recurrence` | Store | diaria, mensal, por-evento, quinzenal, semanal, sob-demanda, trimestral |  |  |  |
| `--per-month` | Store |  |  |  | execuções/mês (sob-demanda/por-evento) |
| `--duration` | Store |  |  |  | por execução: 45m · 1h30m |
| `--tools` | Store |  |  |  | ferramentas (vírgula) |
| `--io` | Store |  |  |  | "entradas → saídas" |
| `--pain` | Append |  |  |  | dor (repetível) |
| `--maturity` | Store |  |  |  | 1–5 |
| `--note` | Store |  |  |  |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain process update`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--title` | Store |  |  |  |  |
| `--area` | Store |  |  |  |  |
| `--owner` | Store |  |  |  | responsável (1 pessoa) |
| `--executor` | Append |  |  |  | quem executa (repetível) |
| `--recurrence` | Store | diaria, mensal, por-evento, quinzenal, semanal, sob-demanda, trimestral |  |  |  |
| `--per-month` | Store |  |  |  | execuções/mês (sob-demanda/por-evento) |
| `--duration` | Store |  |  |  | por execução: 45m · 1h30m |
| `--tools` | Store |  |  |  | ferramentas (vírgula) |
| `--io` | Store |  |  |  | "entradas → saídas" |
| `--pain` | Append |  |  |  | dor (repetível) |
| `--maturity` | Store |  |  |  | 1–5 |
| `--note` | Store |  |  |  |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain process retire`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--reason` | Store |  |  | yes |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain process show`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain process list`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--area` | Store |  |  |  |  |
| `--gaps` | StoreTrue |  |  |  | só os com lacuna (playbook, responsável, recorrência) |
| `--json` | StoreTrue |  |  |  |  |

### `brain opportunity`

oportunidades/iniciativas OPP-####


### `brain opportunity add`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `title` | positional |  |  | yes |  |
| `--area` | Store |  |  | yes |  |
| `--process` | Store |  |  |  | PROC-#### |
| `--kind` | Store | estruturante, melhoria-de-processo, novo-processo |  |  |  |
| `--problem` | Store |  |  |  |  |
| `--suggestion` | Store |  |  |  |  |
| `--gain` | Store |  |  |  | ganho esperado (texto) |
| `--hours-saved` | Store |  |  |  | horas/mês poupadas (declaradas) |
| `--person` | Append |  |  |  | pessoas envolvidas (ids/aliases) |
| `--goal` | Store |  |  |  | GOAL-# ao qual a ideia se liga |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |
| `--force` | StoreTrue |  |  |  | grava mesmo com possível duplicata |

### `brain opportunity update`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--title` | Store |  |  |  |  |
| `--note` | Store |  |  |  |  |
| `--area` | Store |  |  |  |  |
| `--process` | Store |  |  |  | PROC-#### |
| `--kind` | Store | estruturante, melhoria-de-processo, novo-processo |  |  |  |
| `--problem` | Store |  |  |  |  |
| `--suggestion` | Store |  |  |  |  |
| `--gain` | Store |  |  |  | ganho esperado (texto) |
| `--hours-saved` | Store |  |  |  | horas/mês poupadas (declaradas) |
| `--person` | Append |  |  |  | pessoas envolvidas (ids/aliases) |
| `--goal` | Store |  |  |  | GOAL-# ao qual a ideia se liga |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain opportunity status`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `status` | positional | descartada, em-andamento, em-espera, entregue, ideia, piloto, priorizada, triagem, validando |  | yes |  |
| `--reason` | Store |  |  |  | obrigatório para em-espera/descartada |
| `--by` | Store | owner, agent, system | 'owner' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain opportunity score`

ICE: impacto × confiança × facilidade (1–5); o CLI calcula o score — o que cada nota significa: brain opportunity rubric

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--impact` | Store |  |  | yes |  |
| `--confidence` | Store |  |  | yes |  |
| `--ease` | Store |  |  | yes |  |
| `--suggest` | StoreTrue |  |  |  | sugestão do agente (--by agent); fica em rosa até o dono confirmar |
| `--reason` | Store |  |  |  | por que esse ICE (com --suggest) |
| `--by` | Store | owner, agent, system |  |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain opportunity evidence`

mais uma fonte que reforça a oportunidade

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain opportunity rubric`

rubric do ICE: o que cada nota (1–5) significa em cada eixo

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--md` | StoreTrue |  |  |  | saída em Markdown (mesmo bloco do guia) |
| `--json` | StoreTrue |  |  |  | estrutura completa (máquinas) |

### `brain opportunity promote`

vira nó do PLANNING no nível escolhido (GATE: sem --approval só mostra o diff)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--level` | Store | goal, project, deliverable |  |  | goal (goal novo) · project (--goal GOAL-#) · deliverable (--project PROJ-#); sem --level: --goal ⇒ projeto, --project ⇒ entregável |
| `--goal` | Store |  |  |  | nível project: GOAL-# que recebe o projeto novo |
| `--project` | Store |  |  |  | nível deliverable: PROJ-# que recebe o entregável novo |
| `--title` | Store |  |  |  |  |
| `--reason` | Store |  |  |  |  |
| `--evidence` | Store |  |  |  |  |
| `--approval` | Store |  |  |  | resposta literal do dono (ex.: 'ok') |
| `--json` | StoreTrue |  |  |  |  |

### `brain opportunity show`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain opportunity list`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--status` | Store | descartada, em-andamento, em-espera, entregue, ideia, piloto, priorizada, triagem, validando |  |  |  |
| `--area` | Store |  |  |  |  |
| `--sort` | Store | id, score | 'id' |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain doc`

documentos ligados a PROC-####/OPP-####


### `brain doc link`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `target` | positional |  |  | yes | PROC-#### ou OPP-#### |
| `--kind` | Store | apresentacao, artefato, fonte, fontes, one-pager, outro, pasta, planilha, playbook |  | yes |  |
| `--ref` | Store |  |  | yes | URL, id do Drive ou caminho RAW/PROCESSED |
| `--title` | Store |  |  |  |  |
| `--watch` | StoreTrue |  |  |  | playbook/one-pager do Drive: o /update relê quando mudar |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain doc unlink`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `target` | positional |  |  | yes |  |
| `--ref` | Store |  |  | yes |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain ask`

perguntas do agente ao dono ASK-#### (perguntar, responder, aplicar, descartar)


### `brain ask add`

o agente registra uma dúvida em vez de deixá-la no log (texto igual ao de uma aberta devolve o ID dela)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `text` | positional |  |  | yes |  |
| `--option` | Append |  |  |  | opção de resposta (repetível) |
| `--context` | Append |  |  |  | refs: TASK-…, PROJ-…, pessoa, caminho do RAW (vírgula ou repetido) |
| `--kind` | Store | classificacao, confirmacao, identidade, outro, permissao | 'outro' |  |  |
| `--run` | Store |  |  |  | id da rodada do agente |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain ask answer`

o dono responde (uma das opções, ou texto livre)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `answer` | positional |  |  | yes |  |
| `--by` | Store | owner, agent, system |  |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain ask applied`

o agente registra o efeito da resposta

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--how` | Store |  |  | yes |  |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain ask drop`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--reason` | Store |  |  | yes |  |
| `--by` | Store | owner, agent, system | 'owner' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain ask list`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--open` | StoreTrue |  |  |  | só as abertas |
| `--answered` | StoreTrue |  |  |  | respondidas e ainda não aplicadas (a fila de reserva do passo 0) |
| `--all` | StoreTrue |  |  |  | inclui aplicadas e descartadas |
| `--json` | StoreTrue |  |  |  |  |

### `brain oppdrive`

porta das pastas de oportunidade no Drive (pasta + one-pager + sugestões)


### `brain oppdrive status`

o que falta por OPP (pasta, one-pager, arquivos a sugerir)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional nargs=? |  |  |  |  |
| `--pending` | StoreTrue |  |  |  | só as que têm algo a fazer |
| `--json` | StoreTrue |  |  |  |  |

### `brain oppdrive onepager`

prévia do one-pager (Markdown: Resumo em tabelas + Detalhamento)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--detail` | Store |  |  |  | arquivo Markdown com o Detalhamento que o agente escreveu |
| `--out` | Store |  |  |  | grava o Markdown neste arquivo (senão, stdout) |

### `brain oppdrive build`

pedidos batchUpdate que escrevem o one-pager inteiro (criação ou troca do template antigo)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--detail` | Store |  |  | yes | arquivo Markdown com o Detalhamento |
| `--end` | Store |  |  | yes | endIndex do último elemento do corpo (read_doc); 2 = doc vazio |
| `--out` | Store |  |  | yes | arquivo JSON do plano (documentId, requests, fields) |
| `--force` | StoreTrue |  |  |  | reescrever doc já no template novo (só por pedido do dono) |

### `brain oppdrive restyle`

padrão visual de tabela ([oppdrive.brand]) nas tabelas do Resumo de um doc já escrito

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--doc-json` | Store |  |  | yes | o JSON do read_doc desse one-pager (arquivo) |
| `--out` | Store |  |  | yes | arquivo JSON do plano |

### `brain oppdrive links`

pedidos de link (OPP com one-pager, documento em Fontes) no Resumo de um doc já escrito

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--doc-json` | Store |  |  | yes | o JSON do read_doc desse one-pager, lido DEPOIS do update_doc (arquivo) |
| `--out` | Store |  |  | yes | arquivo JSON do plano |

### `brain oppdrive sync`

compara o Resumo do doc com o Brain: pedidos de atualização ou pergunta ao dono

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--snapshot` | Store |  |  |  | export Markdown do doc (o snapshot do /update) para checar edições no Resumo |
| `--out` | Store |  |  |  | arquivo JSON do plano |
| `--force` | StoreTrue |  |  |  | reescreve todos os campos (resposta 'o Brain vale' a uma pergunta) |
| `--source` | Store |  |  |  | caminho do snapshot (vai na pergunta, se houver) |
| `--json` | StoreTrue |  |  |  |  |

### `brain oppdrive synced`

registra o Resumo que o agente escreveu (depois do update_doc)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--plan` | Store |  |  | yes | o JSON do build/sync aplicado |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte | 'observado' |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain oppdrive record`

registra pasta/one-pager que o agente criou no Drive

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--folder` | Store |  |  |  | id/URL da pasta criada |
| `--onepager` | Store |  |  |  | id/URL do Google Doc criado |
| `--sources-folder` | Store |  |  |  | id/URL da subpasta Fontes criada dentro da pasta da OPP |
| `--source-file` | Store |  |  |  | id/URL do documento-fonte enviado à pasta Fontes (use com --raw) |
| `--raw` | Store |  |  |  | com --source-file: o caminho RAW (ou nome) do documento enviado — só documento é aceito |
| `--parent` | Store |  |  | yes | parentId devolvido pelo Drive (confere a raiz / a pasta da OPP / a pasta Fontes) |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte | 'observado' |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain oppdrive suggested`

registra uma sugestão deixada no one-pager (writeMode=SUGGEST)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--doc` | Store |  |  | yes | id/URL do one-pager |
| `--what` | Store |  |  | yes | o que foi sugerido (curto; inclua a URL ao sugerir um arquivo) |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte | 'observado' |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain feedback`

sugestões e bugs do cérebro FB-#### — viram issues no repo público do framework


### `brain feedback add`

registra sugestão/bug e cria a issue no GitHub (a menos que --no-push)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `title` | positional |  |  | yes |  |
| `--kind` | Store | sugestao, bug |  | yes | sugestao \| bug |
| `--body` | Store |  |  |  | descrição no molde da issue (`brain feedback template --kind …`); o agente é obrigado a segui-lo |
| `--body-file` | Store |  |  |  | o mesmo, de um arquivo (headless não passa heredoc) |
| `--no-push` | StoreTrue |  |  |  | só registra (FB-#### pendente); `brain feedback push` depois |
| `--force` | StoreTrue |  |  |  | registra mesmo com título igual ao de um FB existente |
| `--approval` | Store |  | '' |  | aprovação literal do dono (ex.: 'ok') para publicar na sequência |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain feedback template`

o molde (campos e dicas) da issue pública: sugestao | bug | framework

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--kind` | Store | sugestao, bug, framework | 'sugestao' |  |  |

### `brain feedback revise`

corrige título/corpo (ou liga a uma proposta aceita) de um FB que ainda não virou issue

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--title` | Store |  |  |  |  |
| `--body` | Store |  |  |  |  |
| `--body-file` | Store |  |  |  |  |
| `--proposal` | Store |  |  |  | PROP-#### framework já aceita que originou este FB (a issue usa o molde de proposta) |
| `--by` | Store | owner, agent | 'owner' |  |  |

### `brain feedback approve`

amarra o ok do dono ao texto exato que subiria

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--quote` | Store |  | '' |  | aprovação literal (ok) |
| `--approval` | Store |  | '' |  | sinônimo de --quote |
| `--by` | Store | owner, agent | 'owner' |  |  |

### `brain feedback push`

cria a issue de um FB pendente/falhou no GitHub e registra número+URL

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--approval` | Store |  | '' |  | aprovação literal do dono (ex.: 'ok') |
| `--by` | Store | owner, agent | 'owner' |  |  |

### `brain feedback withdraw`

retira um rascunho pendente/falhou antes de publicar

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--reason` | Store |  |  | yes | motivo da retirada |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain feedback retract`

retrata uma issue publicada no GitHub (--withdraw ou --correct)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--withdraw` | StoreTrue |  |  |  | comenta e fecha a issue como não planejada |
| `--correct` | StoreTrue |  |  |  | atualiza o corpo da issue e comenta o motivo (exige dono + --approval) |
| `--reason` | Store |  |  | yes | motivo público da retratação |
| `--body` | Store |  |  |  | novo corpo da issue (em --correct) |
| `--body-file` | Store |  |  |  | arquivo com o novo corpo da issue (em --correct) |
| `--evidence` | Store |  |  |  | evidência que justifica a retratação pelo agente |
| `--approval` | Store |  | '' |  | aprovação literal do dono (obrigatória em --correct) |
| `--by` | Store | owner, agent, system | 'agent' |  | quem registra: owner (declaração do dono) \| agent (extração) |
| `--prov` | Store | doc, observado, declarado, sem-fonte |  |  | proveniência (obrigatória para --by agent) |
| `--source` | Store |  |  |  | artefato/RAW de origem (caminho relativo ao vault) ou 'chat' |
| `--date` | Store |  |  |  | quando aconteceu no mundo (AAAA-MM-DD; padrão: hoje) |
| `--actor` | Store |  |  |  | quem fez, no mundo (id de pessoa) |
| `--json` | StoreTrue |  |  |  |  |

### `brain feedback sync`

relê o estado dos issues no GitHub (aberta/fechada) e grava as mudanças


### `brain feedback pushed`

registra issue criada por fora (--number/--url) — se o push morreu depois de criar

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--number` | Store |  |  | yes |  |
| `--url` | Store |  |  | yes |  |

### `brain feedback failed`

registra falha de tentativa (uso manual)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--error` | Store |  |  | yes |  |

### `brain feedback show`

o item e o issue exato que a porta publica

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain feedback list`

pendentes e falhas (a fila); --all traz tudo

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--all` | StoreTrue |  |  |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain services`

dependências locais do stack (confere e religa; não instala no noturno)


### `brain services ensure`

confere o que o stack exige e religa o que estiver fora

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--reason` | Store | cli, open, watchdog, update, nightly | 'cli' |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain services status`

último estado gravado (pronto / subindo / falhou)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--json` | StoreTrue |  |  |  |  |

### `brain progress`

progresso DECLARADO pelo dono (GOAL-#/PROJ-#)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `node` | positional |  |  | yes |  |
| `pct` | positional |  |  | yes |  |
| `--note` | Store |  |  |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain add`

lote de eventos JSON (arquivo ou stdin) — usado pelo /dump

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `file` | positional nargs=? |  | '-' |  |  |
| `--file` | Store |  |  |  | o lote num arquivo (escreva com a ferramenta Write: heredoc e pipe não passam no allowlist `Bash(./brain:*)`) |
| `--json` | StoreTrue |  |  |  |  |

### `brain validate`

revalida o ledger inteiro + PLANNING + aliases


### `brain status`

contagens rápidas

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--json` | StoreTrue |  |  |  |  |

### `brain search`

busca no ledger + artefatos (sem LLM)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `query` | positional |  |  | yes |  |
| `--limit` | Store |  | 20 |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain query`

consultas estruturadas pelo índice SQLite (estado: prazo, atraso, quem deve)


### `brain query actions`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--all` | StoreTrue |  |  |  | inclui fechadas/descartadas |
| `--overdue` | StoreTrue |  |  |  |  |
| `--due-within` | Store |  |  |  |  |
| `--person` | Store |  |  |  | id ou alias (tabela aliases) |
| `--project` | Store |  |  |  |  |
| `--list` | Store | mine, waiting, watching |  |  |  |
| `--blocked` | StoreTrue |  |  |  |  |
| `--fields` | Store |  |  |  | ex.: id,title,due,owner |
| `--limit` | Store |  | 50 |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain query decisions`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--project` | Store |  |  |  |  |
| `--person` | Store |  |  |  |  |
| `--since` | Store |  |  |  |  |
| `--active` | StoreTrue |  |  |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain query person`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `ref` | positional |  |  | yes | id ou alias |
| `--json` | StoreTrue |  |  |  |  |

### `brain query entity`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `ref` | positional |  |  | yes | TASK/DEC/WIN/PROC/OPP/GOAL/PROJ (+ prefixos antigos) |
| `--json` | StoreTrue |  |  |  |  |

### `brain query sql`

SELECT somente-leitura, ≤500 linhas

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `stmt` | positional |  |  | yes |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain index`

projeção SQLite do ledger (FRESH/_index — derivada, rebuild a qualquer momento)


### `brain index rebuild`


### `brain index update`


### `brain index status`


### `brain open`

abre o Brain: a configuração guiada na primeira vez, depois o painel

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `panel` | positional nargs=? | execucao, portfolio | 'execucao' |  |  |
| `--setup` | StoreTrue |  |  |  | abre a configuração guiada mesmo com a instância pronta |

### `brain render`

colhe edições do dono e regenera TODAS as views (sem LLM)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--no-harvest` | StoreTrue |  |  |  |  |
| `--open` | Store nargs=? | execucao, portfolio |  |  | abre no navegador o painel da face Execução (padrão) ou o mapa de oportunidades (portfolio) |
| `--json` | StoreTrue |  |  |  |  |

### `brain files`

como o painel abre um arquivo do vault


### `brain files set`

grava [open]: mode auto|ide|brain e o editor padrão

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--mode` | Store | auto, ide, brain |  | yes |  |
| `--ide` | Store |  |  |  | aplicativo padrão (vazio mantém o atual se omitido) |

### `brain sync`

só colhe edições do dono (checkbox/status/goals.md)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--json` | StoreTrue |  |  |  |  |

### `brain focus`

planejador de foco + porta do calendário


### `brain focus plan`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--days` | Store |  |  |  |  |
| `--busy-file` | Store |  |  |  | JSON de eventos (snapshot do calendário) |
| `--json` | StoreTrue |  |  |  |  |

### `brain focus approve`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--quote` | Store |  |  | yes |  |

### `brain focus apply`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--mode` | Store | google, ics |  |  |  |

### `brain focus sync`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--dry-run` | StoreTrue |  |  |  |  |

### `brain focus show`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional nargs=? |  |  |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain outbox`

mensagens MSG-#### (Slack) — rascunho → aprovação → envio


### `brain outbox draft`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--to` | Store |  |  | yes | id de pessoa ou #canal (precisa estar na allowlist) |
| `--text` | Store |  |  | yes |  |
| `--ref` | Store |  |  |  |  |
| `--why` | Store |  |  |  |  |
| `--channel` | Store |  | 'slack' |  |  |

### `brain outbox show`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain outbox approve`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--quote` | Store |  |  | yes | resposta literal do dono (ex.: 'enviar 1') |
| `--json` | StoreTrue |  |  |  |  |

### `brain outbox sent`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--link` | Store |  |  |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain outbox failed`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--error` | Store |  |  | yes |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain outbox cancel`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--reason` | Store |  |  |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain outbox list`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--all` | StoreTrue |  |  |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain share`

exporta página compartilhável (HTML/MD) em vault/reports/share/

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `kind` | positional | project, goal, status, period, portfolio, opportunity |  | yes |  |
| `target` | positional nargs=? |  |  |  | PROJ-#/GOAL-# · AAAA-MM-DD:AAAA-MM-DD · OPP-#### (opportunity) |
| `--area` | Store |  |  |  | portfolio: só uma área (id, nome ou alias) |
| `--format` | Store | html, md | 'html' |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain publish`

porta de publicação no espaço do time (aprovação por publicação)


### `brain publish request`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `report` | positional |  |  | yes |  |
| `--to` | Store |  |  | yes | slack:#canal \| drive:<pasta> (configurado em [publish]) |
| `--json` | StoreTrue |  |  |  |  |

### `brain publish approve`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--quote` | Store |  |  | yes |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain publish done`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--link` | Store |  |  |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain publish cancel`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `id` | positional |  |  | yes |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain publish list`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--json` | StoreTrue |  |  |  |  |

### `brain snapshot`

grava leitura de MCP na inbox (dedup por hash)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--key` | Store |  |  | yes | identidade estável da fonte (ex.: jira-me) |
| `--prefix` | Store |  |  |  | prefixo do arquivo (jira, gmail, gcal…) |
| `--ext` | Store | md, json, txt, csv | 'md' |  |  |
| `--file` | Store |  |  |  | conteúdo (padrão: stdin) |
| `--fail` | Store |  |  |  | registra falha do pull em vez de conteúdo |
| `--item` | Store |  |  |  | arquivo/subpasta de uma pasta observada (id estável, ex.: id do Drive): hash próprio por item |
| `--rev` | Store |  |  |  | revisão do item (ex.: modifiedTime do Drive); igual ao último pull = nada a ler |
| `--name` | Store |  |  |  | nome legível do item (só para o nome do arquivo na inbox) |
| `--check` | StoreTrue |  |  |  | só pergunta se --rev já foi lido (não grava, não lê conteúdo) |
| `--empty` | StoreTrue |  |  |  | a leitura funcionou e a janela não tem nada novo (window=auto): registra o pull sem gravar arquivo |
| `--json` | StoreTrue |  |  |  |  |

### `brain repos`

fonte kind=github: commits novos dos clones locais → snapshot por repo na inbox


### `brain repos pull`

git fetch + lê cada repo da pasta `path`: 1ª vez o repo inteiro, depois só commit novo

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `key` | positional |  |  | yes | fonte do watch.toml (kind = "github") |
| `--fetch, --no-fetch` | BooleanOptional |  |  |  | git fetch antes de ler (padrão: sim, salvo `fetch = "false"` na fonte) |
| `--full` | StoreTrue |  |  |  | relê o repositório inteiro (histórico, árvore, documentos) |
| `--json` | StoreTrue |  |  |  |  |

### `brain repos list`

repositórios que a fonte enxerga

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `key` | positional |  |  | yes |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain pdf`

lê um PDF sem poppler: texto por página ou PNGs (pdftotext/pdftoppm → PDFKit do macOS → pypdf)


### `brain pdf text`

texto, com `=== PÁGINA n ===` entre as páginas

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `file` | positional |  |  | yes |  |
| `--pages` | Store |  |  |  | ex.: 1-3,5 (padrão: todas) |

### `brain pdf render`

PNG de cada página, para PDF escaneado (o agente lê a imagem)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `file` | positional |  |  | yes |  |
| `--pages` | Store |  |  |  | ex.: 1-3,5 (padrão: todas) |
| `--out` | Store |  |  |  | pasta de saída (padrão: temporária) |
| `--dpi` | Store |  | 110 |  |  |

### `brain video`

analisa vídeo/áudio no dispositivo (macOS 26+): transcrição por idioma e quadros amostrados


### `brain video transcribe`

texto com `[hh:mm:ss]`; vários idiomas = escolhe o falado em cada minuto

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `file` | positional |  |  | yes |  |
| `--locales` | Store |  | 'pt-BR' |  | ex.: pt-BR,es-MX (reunião bilíngue) |
| `--start` | Store |  |  |  | início em segundos |
| `--length` | Store |  |  |  | duração em segundos (padrão: até o fim) |
| `--out` | Store |  |  |  | grava o texto neste arquivo (padrão: stdout) |

### `brain video frames`

PNG a cada N segundos (slides, tela compartilhada); o agente lê as imagens

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `file` | positional |  |  | yes |  |
| `--every` | Store |  | 150 |  |  |
| `--width` | Store |  | 900 |  |  |
| `--start` | Store |  |  |  |  |
| `--end` | Store |  |  |  |  |
| `--out` | Store |  |  |  | pasta de saída (padrão: temporária) |

### `brain note`

notas avulsas na inbox, com vínculo opcional a TASK-####/GOAL-#/PROJ-#/PROJ-#.#


### `brain note add`

cria AAAA…-note.md na inbox (o /dump arquiva)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--link` | Store |  |  |  | TASK-#### · GOAL-# · PROJ-# · PROJ-#.# (opcional; os nomes antigos A-/G#/P# valem) |
| `--text` | Store |  |  |  | texto da nota (padrão: stdin) |
| `--json` | StoreTrue |  |  |  |  |

### `brain note edit`

reescreve o texto de uma nota que ainda está na inbox

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `path` | positional |  |  | yes | RAW/inbox/….md (relativo ao vault) |
| `--text` | Store |  |  |  | novo texto (padrão: stdin) |
| `--json` | StoreTrue |  |  |  |  |

### `brain note list`

notas na inbox e no RAW

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--link` | Store |  |  |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain note write`

grava narrativa derivada em FRESH/notes/<slug>.md (vale no noturno)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `slug` | positional |  |  | yes | nome do arquivo em FRESH/notes/ (ex.: brief, semana) |
| `--kind` | Store | brief, week, nota | 'brief' |  | tipo da nota derivada (padrão: brief) |
| `--text` | Store |  |  |  | conteúdo da nota |
| `--file` | Store |  |  |  | arquivo com o texto (use - para stdin) |
| `--empty` | StoreTrue |  |  |  | marca a nota como sem novidades |
| `--json` | StoreTrue |  |  |  |  |

### `brain raw`

RAW organizado por tipo: RAW/<ano>/<mês>/<tipo>/ (slack, meetings, documents, …, misc)


### `brain raw archive`

move itens da inbox para a pasta do tipo (o que o /dump faz no passo de arquivar)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `files` | positional nargs=* |  |  |  | nomes na inbox (padrão: tudo) |
| `--type` | Store | slack, meetings, documents, videos, artifacts, notes, images, connectors, github, misc |  |  | força o tipo (padrão: classificação por nome/extensão) |
| `--date` | Store |  |  |  | data de captura AAAA-MM-DD (padrão: hoje) |
| `--json` | StoreTrue |  |  |  |  |

### `brain raw sort`

arruma o RAW antigo: arquivos soltos em <ano>/<mês>/ vão para a pasta do tipo

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--dry-run` | StoreTrue |  |  |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain raw where`

onde está hoje um caminho RAW/… guardado no ledger

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `path` | positional |  |  | yes |  |

### `brain seed`

importa histórico de pastas locais para a inbox (backfill retomável)


### `brain seed folder`

importa .md, .txt, .docx e .pdf preservando a data original (mtime)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `path` | positional |  |  | yes | pasta local com os arquivos |
| `--limit` | Store |  | 30 |  | máximo de arquivos novos por lote (0 = sem limite; padrão: 30) |
| `--kind` | Store | nota, documento | 'documento' |  | tipo no cabeçalho (padrão: documento) |
| `--json` | StoreTrue |  |  |  |  |

### `brain doctor`

saúde da instância

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--json` | StoreTrue |  |  |  |  |
| `--online` | StoreTrue |  |  |  | testa também o servidor de memória, se estiver ligado |
| `--fix` | StoreTrue |  |  |  | corrige achados seguros (dry-run por padrão; --apply executa) |
| `--dry-run` | StoreTrue |  |  |  | com --fix, mostra o diff sem alterar nada (padrão) |
| `--apply` | StoreTrue |  |  |  | com --fix, aplica as auto-correções seguras |

### `brain memory`

camada de memória (Hindsight), alimentada pelo vault


### `brain memory setup`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--json` | StoreTrue |  |  |  |  |
| `--mode` | Store | none, embed, full |  |  | grava as chaves do modo antes de criar os bancos (guides/memory.md) |
| `--provider` | Store | claude-code, xai-oauth, anthropic, openai, fireworks, zai, gemini, minimax, chatgpt, nous, github-copilot, cursor |  |  | fluxo headless (wizard roteirizado): provedor de LLM — exige --mode full; sem a flag, mantém o atual |
| `--model` | Store |  |  |  | modelo do LLM (exigido quando --provider openai) |
| `--embeddings` | Store | local, fireworks, openai, cohere |  |  | provedor de embeddings (local = bge-m3 no LM Studio, nos dois modos; no full o default segue o de nuvem); sem a flag, mantém o atual |
| `--reranker` | Store | off, fireworks, cohere, zeroentropy, openrouter |  |  | reranker; sem a flag, mantém o atual (nunca configurado = off, fusão RRF) |
| `--key` | Store |  |  |  | chave do LLM (full) — vai ao config/.env, nunca sai em output |
| `--emb-key` | Store |  |  |  | chave do provedor de embeddings |
| `--reranker-key` | Store |  |  |  | chave do reranker (fireworks/cohere) |
| `--approval` | Store |  |  |  | aceite do egress do full: "ok" literal |

### `brain memory sync`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--json` | StoreTrue |  |  |  |  |
| `--limit` | Store |  |  |  |  |
| `--dry-run` | StoreTrue |  |  |  |  |

### `brain memory rebuild`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--json` | StoreTrue |  |  |  |  |
| `--limit` | Store |  |  |  |  |
| `--dry-run` | StoreTrue |  |  |  |  |

### `brain memory status`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--json` | StoreTrue |  |  |  |  |

### `brain memory cost`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--json` | StoreTrue |  |  |  |  |

### `brain memory dossier`

página "onde estamos com X" montada na leitura (Fase 5) — ficha + DEC/WIN ligados + trechos, tudo com fonte

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `ref` | positional |  |  | yes | ID (PROJ-1, GOAL-1) ou nome/alias de pessoa |
| `--json` | StoreTrue |  |  |  |  |

### `brain memory models`

mental models (Fase 8, modo full): páginas vivas por goal/projeto/pessoa


### `brain memory models sync`

cria os do catálogo (PLANNING + pessoas) e apaga os fora dele


### `brain memory models refresh`

pede o refresh (sem ids = todos)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `ids` | positional nargs=* |  |  |  |  |

### `brain memory models list`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--json` | StoreTrue |  |  |  |  |

### `brain memory models show`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `mid` | positional |  |  | yes |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain memory providers`

provedores da memória — LLM · embeddings · reranker (plano memory-providers.md); configurável também no wizard


### `brain memory providers show`

o stack atual (chave: presença, nunca valor)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--json` | StoreTrue |  |  |  |  |

### `brain memory providers set`

grava a escolha (config/.env + [memory]); recrie o container para aplicar

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `slot` | positional | llm, embeddings, reranker, decision |  | yes |  |
| `--provider` | Store |  |  | yes | llm (assinatura): claude-code\|xai-oauth\|chatgpt\|nous\|github-copilot\|cursor · llm (chave): anthropic\|openai\|fireworks\|zai\|gemini\|minimax\|custom · embeddings: local\|fireworks\|openai\|cohere\|custom · reranker: off\|fireworks\|cohere\|zeroentropy\|openrouter\|custom · decision: off\|hindsight\|openai\|typesafe (nuvem) · local (hs-decide-1-flash, zero egress) |
| `--model` | Store |  |  |  | modelo (vazio = segue o mais novo da linha do recomendado — Claude, GPT, Grok e Gemini; dito = fixo). Exigido em llm custom |
| `--models` | Store |  |  |  | llm por operação: retain=…,consolidation=…,mental_models=…,reflect=…,default=… (`auto` = segue o mais novo) |
| `--effort` | Store |  |  |  | llm: esforço do padrão — none\|minimal\|low\|medium\|high\|xhigh\|max, conforme o modelo (`brain memory providers catalog` lista os níveis de cada um) |
| `--efforts` | Store |  |  |  | llm: esforço por operação — retain=low,reflect=high,… |
| `--base-url` | Store |  |  |  | endpoint (custom / openai-wire / decision local) |
| `--dimensions` | Store |  |  |  | embeddings: dimensão de saída (ex.: 1536 MRL); omitida = a do provedor ou do modelo |
| `--candidates` | Store |  |  |  | reranker: teto de candidatos (omitido = o do provedor ou do servidor) · decision --recall on: top-N candidatos (obrigatório) |
| `--recall` | Store | on, off |  |  | decision (só full + nuvem: hindsight\|openai\|typesafe): usar o decisor também no recall (on exige --candidates N) |
| `--key` | Store |  |  |  | chave da API — vai ao config/.env (0600), nunca volta em output |

### `brain memory providers catalog`

modelos do LLM: a lista viva do provedor, o mais novo de cada linha e os níveis de esforço de cada modelo

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--provider` | Store |  |  |  | provedor do slot LLM (padrão: o atual) |
| `--refresh` | StoreTrue |  |  |  | relê a lista agora (API do fornecedor ou OpenRouter) |
| `--follow` | StoreTrue |  |  |  | aplica o mais novo às operações que seguem o padrão (o que a checagem diária faz) |
| `--dry-run` | StoreTrue |  |  |  | com --follow: só mostra o que mudaria |
| `--json` | StoreTrue |  |  |  |  |

### `brain memory auth`

autentica o provedor de assinatura do LLM (claude-code: token de longo prazo via `claude setup-token` · xai-oauth: código de dispositivo no servidor)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `provider` | positional |  |  | yes | provedor de assinatura: claude-code \| xai-oauth (demais: caminho manual no `brain memory providers`) |

### `brain memory eval`

roda o conjunto-ouro contra as pernas do sistema (Fase 0)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--gold` | Store |  |  |  | caminho do gold (padrão vault/eval/memory-gold.jsonl) |
| `--route` | Store | on, off, ledger | 'on' |  | on = roteador+vetor · ledger = só o índice · off = só o vetor |
| `--k` | Store |  | 5 |  |  |
| `--json` | StoreTrue |  |  |  |  |
| `--save` | Store |  |  |  | salva o resultado em JSON neste caminho |

### `brain memory recall`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `query` | positional |  |  | yes |  |
| `--bank` | Store | mem, raw | 'mem' |  | legado: banco único desde a decisão 8 — aceito e ignorado |
| `--tags` | Store |  |  |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain memory reflect`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `query` | positional |  |  | yes |  |
| `--bank` | Store | mem, raw | 'mem' |  | legado: banco único desde a decisão 8 — aceito e ignorado |
| `--tags` | Store |  |  |  |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain memory supersede`

marca um fato/documento antigo como supercedado por um novo

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `novo` | positional |  |  | yes | ID ou referência do fato/documento corretor |
| `antigo` | positional |  |  | yes | ID ou referência do fato/documento supercedado |
| `--reason` | Store |  | '' |  | motivo da substituição |
| `--json` | StoreTrue |  |  |  |  |

### `brain route`

roteia uma pergunta: classificação + perna ledger (mesma lógica do hook e do /ask)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `query` | positional |  |  | yes |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain mcp`

servidor MCP somente-leitura (stdio) para outras IAs


### `brain harness`

registra o canal MCP somente-leitura do cérebro no agente — nada de memória


### `brain harness connect`

registra o canal MCP somente-leitura do cérebro no agente — nada de memória

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `agents` | positional nargs=+ | claude-code, cursor-cli, codex, hermes |  | yes |  |
| `--no-recall` | StoreTrue |  |  |  | não registra o hook de recall do cérebro no Claude Code |
| `--no-mcp` | StoreTrue |  |  |  | não registra o servidor MCP somente-leitura do cérebro no agente |
| `--json` | StoreTrue |  |  |  |  |

### `brain harness disconnect`

remove o canal MCP somente-leitura do cérebro do agente (e desliga o hook de recall no Claude Code)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `agents` | positional nargs=+ | claude-code, cursor-cli, codex, hermes |  | yes |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain harness status`

estado do canal MCP somente-leitura do cérebro por agente detectado

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--json` | StoreTrue |  |  |  |  |

### `brain nightly`

rotina noturna: render → agente → memória → backup → render

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--skip-agent` | StoreTrue |  |  |  |  |

### `brain schedule`

agenda o noturno (launchd no macOS, crontab nos demais)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `action` | positional | install, remove, status |  | yes |  |
| `--time` | Store |  |  |  | horário HH:MM (padrão: [runner].schedule no brain.toml, 09:00) |

### `brain backup`

zip do vault → Drive (porta do backup)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--status` | StoreTrue |  |  |  |  |
| `--local` | Store |  |  |  | grava o zip numa pasta local em vez do Drive |

### `brain update`

traz melhorias do framework (git pull seguro) sem tocar no vault

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--check` | StoreTrue |  |  |  | só mostra o que há de novo; não altera nada |
| `--rebase` | StoreTrue |  |  |  | re-aplica seus commits locais por cima do upstream |
| `--remote` | Store |  |  |  | padrão: origin |
| `--branch` | Store |  |  |  | padrão: o branch atual |
| `--json` | StoreTrue |  |  |  |  |

### `brain upstream`

guarda o caminho de volta ao repo público: varredura de dado pessoal + hook pre-push


### `brain upstream scan`

varre o que ainda não foi enviado ao framework; código 4 se achar dado pessoal/segredo

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--committed` | StoreTrue |  |  |  | só commits (o que um git push enviaria) — usado pelo hook |
| `--fetch` | StoreTrue |  |  |  | atualiza o remoto antes (padrão: sem rede) |
| `--remote` | Store |  |  |  | padrão: origin |
| `--branch` | Store |  |  |  | padrão: o branch atual |
| `--json` | StoreTrue |  |  |  |  |

### `brain upstream hook`

instala/remove o hook pre-push que roda a varredura

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `action` | positional | install, remove, status |  | yes |  |

### `brain demo`

cria uma instância fictícia para ver o painel (não toca no seu vault)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--dir` | Store |  |  | yes |  |
| `--open` | StoreTrue |  |  |  |  |

### `brain agent`

permissões do agente headless (config/brain.toml): `agent allow`


### `brain agent allow`

libera uma ferramenta para o agente (valida a regra; recusa MCP de escrita no mundo exterior)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `rule` | positional |  |  | yes | Bash(./brain:*) · mcp__servidor__ferramenta_de_leitura · Read… |
| `--scope` | Store | tui, runner | 'tui' |  | tui = [tui].agent_allow (só as ações ⚡) · runner = [runner].allow (leitura MCP: noturno e TUI) |
| `--json` | StoreTrue |  |  |  |  |

### `brain agent permissions`

pré-autoriza a sessão interativa do Claude Code (MCP de leitura e pastas da instância → .claude/settings.local.json)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--check` | StoreTrue |  |  |  | só confere (saída 1 se desatualizado) |
| `--json` | StoreTrue |  |  |  |  |

### `brain migrate`

migrações de formato (exceção histórica ao append-only, com backup): `migrate ids`


### `brain migrate ids`

A-0146→TASK-0146, G1→GOAL-1, P3.2→PROJ-3.2 em ledger, PLANNING, notas, PROCESSED, reports e nomes de arquivo

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--apply` | StoreTrue |  |  |  | aplica (sem isto é dry-run: só escreve o relatório em vault/reports/migration/) |
| `--include-external` | StoreTrue |  |  |  | migra também G#/P# em RAW externo (reuniões, Slack…), onde 'P1' costuma ser outra coisa |

### `brain watch`

fontes do config/watch.toml (o universo observável do /update): listar, adicionar, editar, remover


### `brain watch list`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--json` | StoreTrue |  |  |  |  |

### `brain watch add`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `key` | positional |  |  | yes | identidade estável da fonte (ex.: slack-time-dados) |
| `--kind` | Store |  |  | yes | gmail · slack · gcal · drive · jira … |
| `--window` | Store |  |  |  | janela de leitura: auto (desde o último pull) · 12h · 1d · 7d |
| `--note` | Store |  |  |  |  |
| `--set` | Append |  |  |  | outro campo (channel, jql, …); repita a opção |

### `brain watch edit`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `key` | positional |  |  | yes |  |
| `--rename` | Store |  |  |  |  |
| `--kind` | Store |  |  |  |  |
| `--window` | Store |  |  |  |  |
| `--note` | Store |  |  |  |  |
| `--set` | Append |  |  |  |  |
| `--unset` | Append |  |  |  | remove um campo opcional |

### `brain watch remove`

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `key` | positional |  |  | yes |  |

### `brain watch since`

início da janela de leitura da fonte (o agente não calcula datas)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `key` | positional |  |  | yes |  |
| `--json` | StoreTrue |  |  |  |  |

### `brain watch docs`

todas as fontes drive-doc de uma vez: ids para UMA busca de metadados no Drive; com --revs, quais mudaram (só essas são exportadas)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--revs` | Store |  |  |  | JSON {id: modifiedTime} ou [{id, modifiedTime}] da busca no Drive ('-' = stdin) |
| `--json` | StoreTrue |  |  |  |  |

### `brain watch folders`

de uma pasta observada, quais subpastas descer (pela data da call no nome × último pull)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `key` | positional |  |  | yes |  |
| `--file` | Store |  |  |  | JSON com [{id, name, modifiedTime?}] (padrão: stdin) |
| `--margin` | Store |  | '3d' |  | folga antes do último pull para notas editadas depois da call (padrão 3d) |
| `--full` | StoreTrue |  |  |  | varredura completa: desce em todas |
| `--json` | StoreTrue |  |  |  |  |

### `brain tui`

cockpit de terminal (Textual, extra opcional): painéis, teclas contextuais e log da CLI

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--setup` | StoreTrue |  |  |  | cria a venv .venv-tui com as dependências travadas por hash |

### `brain setup`

setup assistido (idempotente): instância, rotina, comando brain, memória none/embed/full, TUI, noturno, portas — guides/setup.md

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--only` | Store |  |  |  | re-visitar só estes passos (ids separados por vírgula) |
| `--yes` | StoreTrue |  |  |  | não-interativo com defaults (caminho das IAs) |
| `--mode` | Store | none, embed, full |  |  | modo do passo memória (full exige o ok literal) |

### `brain app`

ícone clicável do painel (macOS: .app · Linux: .desktop): clique duplo = `render --open`


### `brain app install`

cria (ou recria) o ícone; padrão ~/Applications no macOS

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--dest` | Store |  |  |  | pasta de destino (ex.: ~/Desktop); padrão: aplicativos do usuário |
| `--name` | Store |  | 'Brain' |  | nome do app (padrão: Brain) |

### `brain app uninstall`

remove o ícone (só se foi criado por este comando)

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--dest` | Store |  |  |  | pasta de destino (ex.: ~/Desktop); padrão: aplicativos do usuário |
| `--name` | Store |  | 'Brain' |  | nome do app (padrão: Brain) |

### `brain serve`

ponte CLI do painel: 127.0.0.1 + token — o HTML executa as mesmas linhas do TUI

| arg | kind | choices | default | required | help |
|---|---|---|---|---|---|
| `--port` | Store |  | 8787 |  | porta local (padrão 8787) |
| `--open` | StoreTrue |  |  |  | abre o painel no navegador com o token na URL |
