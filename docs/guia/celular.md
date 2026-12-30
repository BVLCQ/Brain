# O Brain no celular

[← Guia do Brain](README.md)

O Brain continua no computador. O celular abre as páginas dele. **O computador precisa estar ligado, acordado e com a
sua conta aberta.** Sem ele, o celular não mostra nada.

## O que dá para fazer

Do celular você lê as telas principais, cria e conclui tarefas, escreve notas, decisões e conquistas, e responde às
perguntas do agente. Aceitar propostas, mudar o plano, enviar algo para fora e mexer nas configurações é só no
computador.

## Antes de começar

O caminho entre os dois aparelhos é feito pelo Tailscale, um programa de outra empresa. Você precisa de uma conta lá.
Pense em três pontos:

- **O nome do seu computador vira público, para sempre.** Ele entra em uma lista que qualquer pessoa pode ler. Vão o
  nome do computador e o da sua rede no Tailscale, e nada do que está no Brain. Se o nome diz demais, troque no
  Tailscale antes.
- **O plano grátis do Tailscale não é para uso comercial**, segundo a própria empresa. Confira os preços.
- **O celular usa uma VPN por vez.** VPN é uma ligação protegida entre aparelhos. Se você liga a da empresa, a do
  Tailscale desliga, e o Brain não abre.

## Ligar

1. Em **“Configurações”** › **“Extensões”**, ligue **“Celular pelo Tailscale”**.
2. Abra **“Configurações”** › **“Celular”**.
3. Instale o Tailscale neste computador e no celular, com a mesma conta. Depois aperte **“Já instalei”**.
4. Em **“Endereço seguro”**, leia o aviso do nome. Se concorda, marque **“Tudo bem, este nome pode ser público”** e
   aperte **“Ligar o endereço”**.
5. Aperte **“Autorizar um celular”**. Aparece um código, que vale por 2 minutos.
6. Aponte a câmera do celular para o código.
7. Compare o número do celular com o do computador. Se for o mesmo, aperte **“É este, autorizar”**. Se não for, aperte
   **“Não é o meu”**.

No celular, o Início mostra como pôr o Brain na tela de início, com um ícone.

## Tirar o acesso

Perdeu o celular? Faça isto logo, no computador:

1. Abra **“Configurações”** › **“Celular”**.
2. Ao lado do aparelho, aperte **“Tirar o acesso”**. Para todos de uma vez, **“Tirar o acesso de todos”**.

O aparelho para de abrir o Brain na hora. O que já foi lido nele não volta atrás. Isto não tem **“Desfazer”**: para
usar o aparelho de novo, você o autoriza outra vez.

Um celular que passa 30 dias sem uso perde o acesso sozinho. **“Desligar”** fecha o caminho para todos, sem apagar a
lista.

## Se não abrir

Veja se o computador está acordado e se o Tailscale está ligado nos dois aparelhos. Na primeira vez, o endereço pode
demorar um minuto.
