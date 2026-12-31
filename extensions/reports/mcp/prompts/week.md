---
name: week
description: "A revisão da semana: os próximos 14 dias, o radar dos goals, as tarefas envelhecendo, o foco sugerido e a hora das propostas de mudança no plano. Use às sextas, ou quando o dono pedir 'minha semana'."
---

# week — a semana

1. Leia `brain_overview`, a árvore (`brain_planning.tree`), as conquistas (`brain_wins`) e as tarefas (`brain_actions`).
2. Escreva o texto da semana no mesmo Markdown mínimo do brief (o prompt `brief`: `##` por seção, `-` por item, códigos
   soltos que viram etiquetas) e grave com `brain_records.write` (`kind` `week`, `date` um dia da semana de que ele fala):
   - os próximos 14 dias (do dono e o que devem a ele);
   - o radar por goal (o progresso calculado e o declarado, a saúde, o próximo marco);
   - as tarefas envelhecendo (abertas, sem movimento há mais tempo do que o Brain considera);
   - as conquistas da semana (as entregas e os entregáveis);
   - o foco: sem um plano aprovado em vigor, **proponha** o prompt `focus` (não o aplique);
   - as propostas de mudança no plano: só com evidência nova, uma de cada vez;
   - as duplicadas: `brain_review.queue` com `kind` `dupe`, cada par julgado como no prompt `dump`, e as propostas de unir ou descartar
     abertas, para o dono decidir de uma vez.
3. Com o dono na conversa, faça o relatório da semana com `brain_reports.generate` (`tipo` `semana`, `semana` o mesmo dia):
   os números e as listas são do Brain, e o seu texto entra nele como seu. Numa rodada automática, pare no texto gravado: o
   relatório fica para quando o dono pedir.
4. Na conversa: a revisão em até 20 linhas e o código do relatório. Ofereça o `focus` e o `share` do status, se fizer
   sentido.
5. Várias tarefas que o dono disse que acabou: confirme as ambíguas juntas e feche as claras (o prompt `done`).
