# Extensões e a loja

[← Guia do Brain](README.md)

Uma extensão é uma parte do Brain que você liga só se usa. Todas ficam em **“Configurações”** › **“Extensões”**.
**Desligar não apaga nada**: os registros dela ficam guardados e voltam quando você liga.

## As que vêm com o Brain

| Extensão | Para que serve |
|---|---|
| **“Relatórios”** | a semana, o mês, um projeto ou uma pessoa em um arquivo para mostrar a alguém |
| **“Foco”** | reserva tempo na semana para as tarefas com prazo |
| **“Oportunidades”** | uma lista de melhorias, com nota e etapa |
| **“Processos”** | como cada trabalho é feito e quantas horas leva |
| **“Pastas no Drive”** | uma pasta no Drive para cada oportunidade |
| **“Google”**, **“Slack”**, **“Jira”**, **“Granola”** | lugares que o seu agente pode ler |
| **“Repositórios git”** | acompanha projetos de código |
| **“Hindsight”** | faz a [memória](memoria.md) funcionar |
| **“Celular pelo Tailscale”** | abre o Brain [no celular](celular.md) |
| **“Importar do Brain 2”** | traz os dados da [versão anterior](brain-2.md) |

Antes de ligar, o Brain mostra o que a extensão lê, o que guarda e se ela pede uma porta. Leia essa lista.

**“Oportunidades”** e **“Processos”** aparecem em **“Portfólio”**. **“Relatórios”** e **“Foco”** aparecem em
**“Mais”**.

## A loja

A aba **“Loja”** tem também extensões feitas por outras pessoas. Para vê-las, aperte **“Ler o catálogo agora”**. É um
pedido ao GitHub, que não leva nada seu.

**Ninguém aprova à mão o que entra no catálogo.** Quem confere é uma verificação automática. Antes de instalar,
pergunte:

- Quem fez?
- O que ela lê? Uma extensão de receitas não precisa ler as suas decisões.
- Ela pede rede? Se pede, os seus dados podem sair. O Brain só a conecta aos endereços que você permitir. As do Modo
  desenvolvedor são a exceção: veja abaixo.

Para instalar, aperte **“Instalar”**, leia o que ela pede e confirme.

Se alguém mandou uma extensão para você, use **“Instalar de uma pasta ou de um endereço Git”** e depois
**“Ler e mostrar”**. Nada é instalado antes do seu sim.

Para tirar, use **“Remover…”**. Não tem **“Desfazer”**. Os registros que ela criou ficam guardados, mas nenhuma tela
os mostra até você a instalar de novo do mesmo lugar. As que vêm com o Brain só se desligam.

## Criar a sua, com o seu agente

Você não precisa programar. Descreva o que quer, e o agente escreve. Na padaria, por exemplo: “Quero registrar
encomendas, com cliente, data de entrega e valor, e ver as da semana.”

Você precisa de um agente conectado. O uso dele conta no seu plano com a empresa que o faz.

1. Em **“Configurações”** › **“Extensões”**, abra **“Criar com seu agente”**.
2. Em **“1. Peça ao seu agente”**, descreva a sua ideia e aperte **“Copiar o pedido”**. Cole na conversa com ele.
3. Em **“2. Validação”**, o Brain confere o que ele escreveu. Se algo é recusado, mostre a mensagem ao agente.
4. Em **“3. Prévia”**, aperte **“Abrir prévia”**. Abre um Brain descartável, com a padaria e a sua extensão. Nada dele
   toca os seus dados.
5. Em **“4. Instalar ou publicar”**, aperte **“Instalar como local”**. Leia o que ela pede e confirme.

Não ficou bom? Diga ao agente o que mudar. A extensão instalada só muda quando você aperta
**“Atualizar a instalada”**.

### Publicar

É opcional. **“Publicar no catálogo…”** explica e prepara o pedido, e o seu agente publica com o seu sim. O que é
publicado fica aberto para qualquer pessoa. Confira se não há nome de cliente, preço ou outro dado seu nos arquivos.

## Modo desenvolvedor

**“Modo desenvolvedor”** aceita extensões que rodam código próprio. Uma extensão assim pode ler e mudar tudo, e se
conectar sozinha à internet. Deixe desligado, a não ser que você saiba exatamente quem escreveu o código.
