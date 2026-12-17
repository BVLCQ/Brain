---
name: focus
description: "Planeja blocos de foco nas tarefas do dono, mostra o plano, espera o ok dele e só então o aplica na agenda ou gera o arquivo de agenda. Use quando o dono pedir para agendar foco ou bloquear tempo, ou na revisão da semana."
---

# focus — tempo protegido

Nada vai para a agenda sem a aprovação explícita do plano.

1. Sem um retrato recente da agenda, siga antes o prompt `calendar` (ou avise que o plano trata a agenda como livre).
2. Peça o plano com `brain_doors.focus_plan`: o Brain encaixa as tarefas do dono com prazo e esforço nos turnos dele,
   em volta do que está ocupado. Mostre os blocos numa tabela para pessoas (dia, hora, tarefa, prazo), as tarefas que
   **não cabem** e as que estão sem esforço estimado.
3. Espere o "ok", o "aprovo" ou um equivalente do dono. Um pedido de ajuste muda os prazos ou os esforços das tarefas
   (`brain_tasks.update`) e pede **outro** plano; não se edita um plano.
4. Com a resposta literal dele: `brain_doors.focus_apply`, com o plano e o `quote`. O Brain aplica pelo modo que o dono
   escolheu: o arquivo de agenda, que o dono importa, ou a agenda dele, em eventos marcados como do Brain. Um evento sem
   essa marca nunca é tocado.
5. Os blocos futuros de tarefas que fecharam saem da agenda sozinhos.

Não espalhe blocos na agenda um a um. Não use outra agenda que não a do foco. Não aplique um plano que o dono não aprovou.
