---
name: calendar
description: "Lê a agenda pelo conector (14 dias por padrão) e grava o retrato dela no Brain, que é o que o plano de foco usa como ocupado. Não cria evento: isso é o foco, depois da aprovação."
---

# calendar — ler a agenda

1. Pelo conector da agenda, liste os eventos do calendário principal, de agora até 14 dias à frente (ou o período que o
   dono pediu).
2. Grave a lista como ela veio com `brain_inbox.snapshot_save`, pela chave da agenda.
3. Não extraia tarefas de reunião aqui, a menos que o dono peça o dump desse retrato.
4. Se o dono quer blocos de foco, o prompt `focus` usa este retrato como o tempo ocupado.

Criar, mudar ou apagar um evento é só a porta do foco, com o plano aprovado. Qualquer outra escrita na agenda é proibida.
