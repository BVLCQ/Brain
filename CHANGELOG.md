# Novidades do Brain

Uma seção por versão, a mais nova primeiro, e cada uma abre com uma frase para quem não é técnico: é ela que a tela
Atualização e Novidades mostra. Depois da frase vem a lista completa das mudanças, que fica atrás de um botão. O
formato exato está em `app/models/update/changelog.rb` e em `docs/spec/08-install-and-operations.md` (§5).

## 3.0.1 - 2027-01-01

O Brain fecha uma brecha de segurança na leitura dos seus dados por agentes, e traz telas novas: limites dos agentes, busca em Documentos e os quadros de Tarefas que somam.

- Segurança: um agente com acesso de leitura não alcança mais as tabelas de senhas e chaves, e quem recusa é o próprio banco de dados.
- Segurança: as chaves dos seus provedores de IA só vão nas chamadas da extensão que dá a memória.
- Limites dos agentes: você escolhe, item por item, o que um agente pode trazer em seu nome, com busca e volta ao começo.
- Documentos: uma busca com filtros que se somam acha qualquer original, e um arquivo entra pelo botão ou arrastado.
- Tarefas: os quadros do alto se somam quando você clica em mais de um, e ganham destaque sob o mouse.
- Configurações: o menu dela toma o lugar do principal, com “<” para voltar à página em que você estava.
- Memória: ela pode ficar em um servidor que você escolhe, testado antes, com o aviso do que sai do computador e a volta.
- Memória: o menu, a Visão geral e a conversa dizem quando ela não responde, não está instalada ou ainda não foi conferida.
- Datas: um prazo sem ano olha para a frente, e o dia em que algo foi feito olha para trás.
- Decisões: um agente registra a decisão no dia em que ela foi tomada.
- Oportunidades: uma parecida com outra ainda aberta é mostrada antes de entrar de novo.

## 3.0.0 - 2026-12-31

O Brain 3 chegou: tarefas, decisões, metas, portfólio e os documentos por trás deles, tudo no seu computador.

- Instalação em um comando, com o ícone do app e o serviço que abre o Brain quando você entra.
- Atualizações por versões publicadas, com backup antes de migrar e volta automática se a nova falhar.
- Saúde que conserta o que acha, pacote de suporte e desinstalação que guarda seus dados.
- Importação do Brain 2, com um relatório que confere o que veio, e a troca com volta.
- Extensões oficiais e uma loja, para ligar só o que você usa.
- O Brain no celular, pelo seu próprio Tailscale, depois que você autoriza o aparelho no computador.
