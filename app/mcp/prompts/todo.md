---
name: todo
description: "Abre uma tarefa a partir do que o dono disse ('preciso ler X até quarta'), com o prazo resolvido e as pessoas e o projeto ligados. Sem prazo dito, sugere um pelo contexto, marcado como sugerido até o dono decidir. Também sugere o prazo de uma tarefa que já existe."
argument: "O que o dono disse que precisa fazer, ou o código de uma tarefa sem prazo."
---

# todo — o que o dono diz vira tarefa

Isto é `declarado`: o dono disse. Não passa pelos Documentos.

0. **Olhe as que já existem antes de abrir.** `brain_actions` lista as abertas e, com `include_closed`, as fechadas
   também. Julgue pelo sentido, não pela palavra:
   - **é a mesma:** não abra. Diga ao dono qual é e acrescente nela o que veio de novo (`brain_tasks.update`);
   - **já foi feita** (fechada há pouco): avise, e só abra se o dono disser que é outra rodada;
   - **é outra:** abra. Se o Brain recusar por parecida demais, repita a chamada com os códigos das candidatas em
     `not_duplicate_of`.
1. O prazo: o Brain lê "quarta", "amanhã" ou "15/10" como o dono escreveu (`brain_forms.preview` mostra o que ele
   entendeu). Um dia sem ano é o próximo: «15/01» dito em dezembro é o janeiro que vem, e um que passou há até 30 dias
   fica neste ano, já atrasado. A resposta diz o ano que ele tomou: confira, e diga ao dono. O prazo que o dono disse é
   firme, com o `quote` dele: sem `quote`, toda data é sugestão sua. Ele não disse: siga **Sugerir prazo**, abaixo; não deixe a tarefa sem data se houver base.
2. Resolva as pessoas citadas com `brain_people.resolve`. Ambíguo: pergunte (sem o dono na conversa,
   `brain_review.ask`). Não consta: ofereça `brain_people.add`.
3. Ligue o projeto ou o entregável se for óbvio pela árvore (`brain_planning.tree`); senão, deixe sem.
4. O esforço, se o dono falou um tempo (`90m`, `2h`).
5. A lista: `mine` por padrão (o dono é sempre o do Brain; "eu" é ele). Se a tarefa é de outra pessoa para o dono,
   `waiting`, com o dono da tarefa: `mine` com outra pessoa o Brain recusa.
6. Abra com `brain_tasks.open`, com o `quote` do que o dono disse.
7. Mostre a linha da tarefa (o código, o prazo, o projeto) e uma frase: o que ficou aberto e o que falta.

## Sugerir prazo

Quando a tarefa nasce sem prazo, ou o dono pede um prazo para uma tarefa, você **sugere** uma data pelo contexto. A
sugestão é o seu julgamento: o Brain a guarda marcada como sugerida, e as telas a mostram assim até o dono confirmar ou
escolher outra.

A base, da mais forte à mais fraca (diga em uma frase qual você usou):

1. **O entregável ou o projeto** ligado: o prazo do entregável (a tarefa acaba *antes*, com folga para o que depende
   dela), ou o próximo prazo do projeto (`brain_project`).
2. **Os acordos com pessoas:** o combinado numa reunião, no Slack ou num e-mail ("te mando até sexta"), o prazo de quem
   espera por ela, a tarefa de que ela depende (depois dela).
3. **A agenda e a carga:** reuniões e prazos próximos (`brain_actions`, o plano de foco, o retrato da agenda); não
   empilhe no mesmo dia; considere o esforço.
4. **A prioridade e a idade:** `alta` pede uma data curta; `baixa` sem âncora pode ficar sem sugestão.

As regras: a data é hoje ou depois, de preferência num dia útil; nunca invente uma âncora; **sem base nenhuma, não
sugira** ("não consta": a tarefa fica sem prazo, e você diz o porquê ao dono). `watching` não leva prazo.

A sugestão é sempre sua, nunca do dono: quando é o dono que abre a tarefa sem dizer prazo, abra-a como ele disse e, em
seguida, grave a sugestão como sua (`brain_tasks.update` com `due` e o porquê em `due_reason`, sem `quote`). Depois o
dono decide: outra data, ou confirma a sugerida (`brain_tasks.confirm_due`, com o `quote` e, em `due`, a data que ele
confirmou). Mostre a data sugerida e o porquê.

**O prazo firme é do dono.** Você não o troca nem o tira sozinho: a sua data, com o `due_reason`, espera ao lado dele
como proposta (`due_proposals` na resposta), e ele aceita ou rejeita em Revisão. A data que ele recusou só volta com um
motivo novo.
