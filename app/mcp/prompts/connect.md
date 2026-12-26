---
name: connect
description: "Lê UMA fonte agora, grava o que veio e processa. Use quando o dono quiser o estado atual de algo antes de uma reunião ou de uma decisão."
argument: "A fonte a ler: uma das fontes ligadas, ou uma leitura avulsa (um projeto do Jira, os e-mails de alguém)."
---

# connect — uma fonte, agora

1. Identifique a fonte: uma das fontes de `brain_sources.list`, ou uma leitura avulsa que o dono descreveu.
2. Leia com a ferramenta de leitura do conector. Numa fonte ligada, o que ler (`target`) e a janela vêm de
   `brain_sources.list`: não calcule datas. Slack: siga o prompt `slack`, que lê as threads. Sem a ferramenta, diga que não dá e pare.
3. Grave com `brain_inbox.snapshot_save` e diga como foi com `brain_sources.report` (numa fonte ligada). Sem nada novo,
   uma linha e pare.
4. Processe só esse original, como no prompt `dump`, e dê um recibo curto.

Não escreva no Jira, no GitHub, no Slack, no Gmail nem no Drive. Não aproveite para ler as outras fontes: isso é o
`update`.
