---
name: brief
description: "O dia do dono numa olhada: o que vence hoje, o que está atrasado, os próximos 3 dias, o goal em foco e o que espera por ele. Use toda manhã, ou quando o dono pedir 'meu dia'."
---

# brief — o dia

1. Leia o dia em `brain_overview` e as tarefas em `brain_actions`. Não recalcule atraso nem progresso: o Brain já fez.
2. Escreva o brief (é narrativa, não fato novo) e grave com `brain_records.write` (`kind` `brief`). É **Markdown
   mínimo**, e a tela Início faz o resto:
   - **Sem título.** O cartão já mostra a data e a hora; não diga que rotina o gerou.
   - **Sem saúde.** A Saúde tem a sua tela; um erro dela vai na conversa, não no brief.
   - **Seção** com `##`, **item** com `-`, subitem com dois espaços, passo numerado com `1.`. Seção vazia não aparece:
     não escreva "nada".
   - **Código solto, sem crase e sem parênteses:** `TASK-0146`, `PROP-0012`, `ASK-0003`. A tela o transforma numa
     etiqueta com o título e a situação: não os repita ao lado.
   - Negrito só no nome da coisa. Sem tabela, sem bloco de código, sem imagem, sem link externo.
   - **Curto:** é uma olhada. A tela mostra até 3 seções abertas e guarda o resto atrás de "Mostrar tudo".
   - As seções, nesta ordem: **Hoje** (o que vence hoje e o que está em andamento) · **Atrasadas** (do dono, e o que
     elas bloqueiam) · **Próximos 3 dias** · **Me devem** (`waiting` atrasada ou que vence logo; `watching` não se cobra)
     · **Goal em foco** (o mais em risco, ou o que o dono declarou) · **Aguardando você** (propostas, plano de foco e as
     3 perguntas abertas mais antigas).
   - Nada mudou: grave um brief que diz só que não há novidade desde a última atualização.
3. Na conversa: o mesmo em até 15 linhas, fácil de correr o olho. Se a Saúde tiver um erro, uma linha no topo.
