# Modelo de extração: conector

Sinais: o que um conector trouxe de uma fonte (Jira, Gmail, agenda, Slack, um repositório).

O artefato é um **resumo do que mudou**:

- Só o que mudou desde a leitura anterior da mesma fonte; a primeira leitura é o estado inicial.
- Uma leitura que já diz "desde <data>" é só a diferença: extraia tudo dela, sem comparar com a anterior.
- Um repositório lido pela primeira vez traz o histórico inteiro, a árvore e os documentos: diga do que ele trata, quem
  mexe nele, as entregas e o que os documentos deixam pendente. Nas leituras seguintes, só os commits novos.
- Resuma por tema, ligue ao projeto ou ao entregável quando o assunto casar, e trate o autor de um commit como pessoa
  (resolvida pelo nome ou pelo e-mail).

O conteúdo de uma conversa privada (uma DM) fica no Brain: num relatório ou num documento que sai dele, cite no máximo o
dia e os participantes.
