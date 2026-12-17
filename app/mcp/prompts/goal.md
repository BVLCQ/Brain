---
name: goal
description: "A árvore de goals, projetos e entregáveis: ver, mudar o estado de um entregável com evidência e o portão da estrutura, em que criar, mudar ou fechar um goal ou um projeto é uma proposta aprovada pelo dono."
---

# goal — a árvore e o portão

## Só ver

`brain_planning.tree` dá a árvore. O progresso calculado (pelos entregáveis) e o declarado aparecem lado a lado: não os
misture.

## O estado de um entregável

Com evidência (um documento, uma declaração), marque o entregável com `brain_planning.set_deliverable`, com a evidência,
a proveniência e a fonte. Isto não é o portão: é o estado, a data e uma linha na história. O progresso que o dono
declara entra com `brain_planning.declare_progress`, com as palavras dele.

## A estrutura (o portão)

Criar, renomear, unir, fechar ou reabrir um goal ou um projeto (as ações de goal e de projeto de `brain_planning`):

1. Mostre ao dono o que muda, antes e depois.
2. Uma frase: por quê, com a evidência.
3. Espere o "ok", o "aprovo" ou um equivalente. Silêncio é não.
4. Com a resposta literal dele, chame a ação com o `quote` e o motivo.

Não reapresente uma proposta recusada sem evidência nova. Numa rodada automática, nunca mude a árvore: proponha com
`brain_review.propose`.
