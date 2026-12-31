# Agentes e Auto-sync

[← Guia do Brain](README.md)

Um agente é um programa de inteligência artificial que roda no seu computador. O Brain não tem um agente próprio. Ele
trabalha com o que você já usa.

**Antes de ligar, saiba:** o que o agente lê, no Brain também, vai para a empresa que o faz. No Claude Code, a cada
mensagem sua o Brain entrega trechos ligados ao assunto, mesmo sem você pedir. O uso do agente conta no plano que você
tem com ela. O Brain não cobra e não vê essa conta.

## Conectar

1. Abra **“Configurações”** › **“Agentes”**.
2. Escolha o seu: Claude Code, Codex, Cursor ou Hermes. Para qualquer outro, há **“Outro agente…”**.
3. Olhe **“Escopos”**, que é o que ele pode fazer.
4. Aperte **“Conectar”**.
5. Aperte **“Testar agora”** para ter certeza.

Se o agente estava aberto, feche e abra de novo. Ele só vê o Brain depois disso.

### Os escopos

- **“Leitura (sempre)”**: ele lê o que está no Brain.
- **“Escrita”**: ele cria e muda registros, propõe e pergunta. Começa desligada.
- **“Retransmitir o que você aprova”**: você diz sim na conversa com ele, e ele passa esse sim ao Brain com as suas
  palavras. Só funciona junto com a **“Escrita”**.

Com a escrita desligada, na conversa ele só consulta: não cria tarefa e não manda proposta para a Revisão. Um bom
começo é deixar assim nos primeiros dias, e ligar quando quiser que ele trabalhe com você. Quase tudo o que ele grava
tem **“Desfazer”**.

### O que ele pode trazer em seu nome

Em **“Configurações”** › **“Limites dos agentes”** há uma chave para cada coisa que um agente pode trazer com o seu sim,
separadas por assunto. Ligada, o sim que você dá na conversa vale. Desligada, ele ouve não, e você faz no Brain. A regra é a
mesma para todos os agentes.

Começa ligado o que é do dia a dia e se desfaz com um clique, como concluir uma tarefa. Começa desligado o que custa mais caro se
for engano: mudar o plano, mexer no próprio Brain, o que não volta e o que sai para a sua agenda ou o seu Drive. Mudar uma chave
tem **“Desfazer”**, e só você muda, no computador.

Há uma resposta sua que deixa o agente usar um comando sem perguntar de novo. Ela tem chave própria, que começa desligada:
**“Liberar um comando para o agente, sempre”**.

Quando um agente ouve não, o pedido aparece no alto da página por sete dias. **“Permitir”** liga a chave daquele pedido, mas não faz o
que ele queria: peça de novo ao agente. **“Fazer no Brain”** leva você à tela onde você mesmo faz.

Para achar uma chave, escreva em **“Procurar uma chave”**: a busca também mostra o que não tem chave, e por quê. **“Mudadas por você · 2”**
deixa só as duas que você mudou, e **“Voltar ao começo”** desfaz todas de uma vez. Enquanto a página mostra só uma parte das chaves de um
assunto, a chave do assunto inteiro não funciona.

No fim da página está o que nenhum agente faz, nem com o seu sim, e o que ele faz sozinho, sem precisar dele.

### Outro agente

**“Outro agente…”** cria um token, que é uma senha feita para um programa. Ele aparece uma vez só, na hora em que é
criado. Copie e cole no agente. Se perder, crie outro e tire o antigo.

## O que pedir a ele

Converse com o agente como você já faz. Por exemplo:

- “O que eu tenho atrasado, e quem me deve o quê?”
- “Prepare a minha conversa com Sônia-demo sobre os números do segundo ponto.”
- “Leia a ata da vistoria e me proponha as tarefas.” Este pede a escrita ligada.

O que ele não tem certeza chega na [Revisão](dia-a-dia.md#revisão).

## O que ele faz sozinho

Nas rodadas dele, e na conversa com a escrita ligada, o agente pode guardar tarefas, decisões e conquistas dentro do
Brain. Cada uma aparece em **“Atividade”**.

Para fechar uma tarefa sem o seu sim, ele precisa de um sinal forte: uma reunião que aconteceu, um card marcado como
concluído, um trabalho de código entregue ou a sua palavra. Essas mudanças ficam em **“O que o agente fez sozinho”**,
com a evidência e, quando dá, **“Desfazer”**.

## Fontes

Fonte é um lugar que o agente lê para o Brain. Para o Brain, ele só lê o que você listar. O que você pedir a ele fora
do Brain é entre você e ele.

1. Ligue a extensão do lugar em **“Configurações”** › **“Extensões”**: Google, Slack, Jira ou Granola.
2. Conecte a sua conta desse lugar no próprio agente. O Brain não entra em conta nenhuma e não guarda a senha.
3. Em **“Configurações”** › **“Fontes”**, aperte **“Nova fonte”**.
4. Diga o que ler. Seja específico: um canal, e não todos.
5. Aperte **“Pôr na lista”**.

O nome curto da fonte não muda depois. Escolha um que você vá reconhecer.

Para acompanhar um projeto de código, ligue a extensão **“Repositórios git”** e use **“Configurações”** ›
**“Repositórios”**.

## Auto-sync

O Auto-sync é uma rodada que acontece sem você na frente do computador. Ele processa o que está na caixa de entrada,
propõe, pergunta e prepara o resumo do seu dia. Começa desligado.

Para ligar:

1. Abra **“Configurações”** › **“Rotina”**.
2. Confira os seus turnos. Para incluir um, use **“Acrescentar turno”**.
3. Ligue **“Auto-sync ligado”**.
4. Se quiser um horário certo, use **“Acrescentar horário”**. Sem horário, ele roda 20 minutos antes do seu primeiro
   turno.

O computador precisa estar ligado. Se ele estava dormindo na hora, **“Recupera uma vez se a máquina dormiu”** faz a
rodada quando ele acorda.

Para rodar na hora, use **“Sincronizar agora”**. Funciona mesmo com o Auto-sync desligado.

### O que ele não faz

- Ele não aprova nada por você e não responde às perguntas da Revisão.
- Ele não envia, não publica e não põe nada na sua agenda. Duas exceções estão previstas, com a porta ligada: tirar da
  agenda os blocos de foco de tarefas já fechadas e, se você deixou esse sim valendo, criar pastas de oportunidade no
  seu Drive. Por enquanto, elas podem não acontecer sozinhas.
- **Hoje, ele ainda não lê as fontes que dependem do seu agente**, como Google, Slack, Jira e Granola. Essas o agente
  lê quando você está com ele e pede.

### Quais agentes rodam sozinhos

Só Claude Code e Hermes. O Brain consegue limitar os dois às ferramentas do Brain. Codex e Cursor não têm esse limite,
por isso só trabalham com você presente.

## Desconectar

Em **“Configurações”** › **“Agentes”**, abra o agente e aperte **“Desconectar”**. Isso não tem **“Desfazer”**, mas
você pode conectar de novo quando quiser. O que ele já fez no Brain continua lá.

- **Se você mudou à mão o que o Brain pôs no agente:** o registro dele e o que o agente roda a cada mensagem saem
  mesmo assim, e o Brain diz quais tinham mudança. Uma skill que você mudou fica.
- **Se você tem dois Brains no computador:** vale o último que conectou o agente. No outro, **“Desconectar”** encerra o
  acesso do agente àquele Brain e deixa os arquivos do agente como estão.
- **Se o Brain disser que não consegue provar que o registro é dele** e não houver outro Brain: aperte **“Conectar”** e
  depois **“Desconectar”**.
