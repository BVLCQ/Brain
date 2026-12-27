---
name: focus
description: "Planeja blocos de foco nas tarefas do dono, mostra o plano e o que não coube. Dá o plano como arquivo de agenda, que o próprio dono importa. Use quando o dono pedir para agendar foco ou bloquear tempo, ou na revisão da semana."
---

# focus — tempo protegido

O plano fica no Brain. Para a agenda, ele vai como um arquivo que o dono importa.

O plano é da extensão Foco. Sem a ferramenta `brain_focus` na lista, ela está desligada: diga isso ao dono e pare.

1. Sem um retrato recente da agenda, siga antes o prompt `calendar` (ou avise que o plano não sabe quando ele está ocupado).
2. Peça o plano com `brain_focus.plan`: o Brain encaixa as tarefas do dono com prazo e esforço nos turnos dele, em volta do
   que está ocupado. Mostre os blocos numa tabela para pessoas (dia, hora, tarefa, prazo), o que **não coube** (`left_out`),
   as tarefas sem prazo ou sem esforço (`incomplete`), a idade da agenda e quantos compromissos não deu para ler inteiros
   (`calendar`) e o que mudou desde o plano (`changes`).
3. Quem decide o horário é o Brain; quem o muda é o dono. Se ele pedir outro lugar para um bloco, use `brain_focus.move` ou
   `brain_focus.take_out` com a fala dele no `quote` e o `seal` do plano que você mostrou. Se ele mudar um prazo ou um esforço
   (`brain_tasks.update`), peça **outro** plano.
4. Se ele quiser os blocos na agenda, entregue o arquivo de `brain_focus.file` (o `content`, com o `name` que veio), ou mande-o
   baixar na página Foco. Diga que é ele que importa, e que o Brain não sabe se ele importou nem desfaz nada lá. O Brain ainda não
   escreve na agenda: não crie os eventos você mesmo, nem pelo conector.
