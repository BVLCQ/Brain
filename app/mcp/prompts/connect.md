---
name: connect
description: "Lê UMA fonte agora, grava o que veio e processa. Use quando o dono quiser o estado atual de algo antes de uma reunião ou de uma decisão."
argument: "A fonte a ler: uma das fontes ligadas, ou uma leitura avulsa (um projeto do Jira, os e-mails de alguém)."
---

# connect — uma fonte, agora

1. Identifique a fonte: uma das fontes de `brain_sources.list`, ou uma leitura avulsa que o dono descreveu.
2. Leia com a ferramenta de leitura do conector. Numa fonte ligada, o que ler (`target`) e a janela vêm de
   `brain_sources.list`: não calcule datas. O `target` pode vir vazio. Sem ele, não invente um: o que há é o nome curto.
   Sem a ferramenta, diga que não dá e pare.
   A extensão que lê essa fonte traz a skill que diz como lê-la: `slack`, `jira`, `granola`, e `gmail`, `calendar` e `drive`,
   as três da extensão Google. Ela só existe com a extensão ligada: siga-a se você a tem. Se o dono
   pedir para ligá-la, use `brain_settings.extension_on`. Sem ela, leia até o fim o que a
   busca trouxer, com os comentários e as respostas (no Slack, as threads).
3. Grave com `brain_inbox.snapshot_save` e diga como foi com `brain_sources.report` (numa fonte ligada). Sem nada novo,
   uma linha e pare.
4. Processe só esse original, como no prompt `dump`, e dê um recibo curto.

Não escreva no Jira, no GitHub, no Slack, no Gmail nem no Drive. Não aproveite para ler as outras fontes: isso é o
`update`.
