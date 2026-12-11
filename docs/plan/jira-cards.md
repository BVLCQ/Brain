# Suggested Jira cards

The owner asked for suggested cards so he can measure the work and his team can see what he is doing (A-03). The cards
are **suggestions**. The owner creates them; agents never write to the tracker.

How to use them:

- **One epic per phase:** "Brain 3 · Fase N — <nome>".
- **One card per task.** The summary is `[Brain 3] <ID> · <resumo>`. Labels are `brain3` and `fase-N`. The
  description is the "Pronto quando" line plus a link to the task in its phase file.
- **When a card exists**, the builder puts its key in the PR body. When the PR merges, the card can move to Done.
- **Cards marked (DONO)** are tasks the owner does himself.

The text is PT-BR, for the team. It uses no company or personal data, and the bakery when it needs an example.

## Fase 0 — Fundações e provas

| Card | Resumo | Pronto quando |
|---|---|---|
| P0-01 | Repositório, esqueleto Rails, CI e portões de dados | CI verde no esqueleto; portão recusa termo plantado sem mostrar o termo; Bugbot revisando PRs |
| P0-02 | Ferramenta de evidência ao vivo (Playwright) | o próprio PR traz prints em desktop e celular e o vídeo |
| P0-03 | Oráculo do Brain 2 para comparar a importação | JSON canônico do demo e de 10 instâncias geradas, determinístico |
| P0-04 | Prova de instalação sem compilador | relatório com números por plataforma e decisão de empacotamento |
| P0-05 | Prova da memória: container, Hindsight 1.3 e LM Studio | endpoints verificados, digest fixado, LM Studio instalado sem janela, idioma da busca por palavra definido |
| P0-06 | Prova de MCP, CLI e matriz de agentes | 2+ agentes chamando o Brain; modo restrito de cada um registrado |
| P0-07 | Prova do Google pelo conector do agente | ferramentas de cada agente mapeadas; escrita testada com e sem supervisão |
| P0-08 | Relatório da fase 0 | relatório publicado com números e próximos passos |
| P0-09 | Mudança para o pipeline local de entrega | PR revisado e mesclado pelo pipeline local; o mesmo commit no espelho do GitHub; portão de dados barrando o espelho; prévia pronta e desligada |

## Fase 1 — Núcleo do domínio

| Card | Resumo | Pronto quando |
|---|---|---|
| P1-01 | Histórico de eventos, presença e erros | eventos imutáveis; presença vem do token; códigos de erro mapeados |
| P1-02 | Códigos (TASK-…, GOAL-…) e IDs antigos | todos os formatos antigos aceitos; códigos nunca reutilizados |
| P1-03 | Pessoas, identidade e modelos de configuração | resolvedor de pessoas igual ao Brain 2; segredos nunca legíveis |
| P1-04 | Tarefas e suas regras | listas, prazos sugeridos, bloqueios e desfazer, com testes por presença |
| P1-05 | Duplicadas | mesmas notas de similaridade do Brain 2; unificar e desfazer |
| P1-06 | Decisões, conquistas e narrativas | cadeia de substituição; fonte obrigatória para fato do agente |
| P1-07 | Originais e artefatos | deduplicação por conteúdo; entregável lista só os próprios arquivos |
| P1-08 | Revisão: propostas e perguntas com conversa | fila única; pergunta com thread; noturno pergunta mas não responde |
| P1-09 | Busca com acentos | busca sem acento acha com acento; ranking comparado ao Brain 2 |
| P1-10 | Planejamento: goals, projetos e entregáveis | progresso, saúde e atraso iguais ao Brain 2; portão estrutural |
| P1-11 | Portfólio como extensões (processos e oportunidades) | horas/mês e ICE calculados; promoção pelo portão; usa só a API de extensões |
| P1-12 | Autonomia: evidência, aprovações e desfazer | tabela de política testada; toda ação com desfazer declarado |
| P1-13 | Porta de saída única e registro do que sai | com tudo desligado, zero requisição para fora |
| P1-14 | Consultas das telas | dados das telas iguais aos do Brain 2 (diferenças justificadas) |
| P1-15 | Dados de demonstração (padaria) | demo idêntico a cada reset; suíte do domínio em menos de 1 min |
| P1-16 | Importador do Brain 2 (extensão) e paridade | paridade verde no demo e em 10 instâncias geradas |
| P1-17 | (DONO) Primeiro olhar nos próprios dados | o dono rodou a checagem e apontou o que estranhou |

## Fase 2 — App (leitura)

| Card | Resumo | Pronto quando |
|---|---|---|
| P2-01 | Sistema visual: Tailwind + daisyUI com os tokens do Brain 2 | guia de estilo nos dois temas; testes de cor e tipografia verdes |
| P2-02 | Sessão do dono e segurança local | código de uso único; só loopback; CSP e CSRF testados |
| P2-03 | Casca do app: barra lateral, avisos e gaveta de atividade | navegação de fonte única; funciona no celular |
| P2-04 | Base do teclado: atalhos, Shift, ? e ⌘K | todo atalho aperta um controle visível; sem salto de layout |
| P2-05 | Início (Cockpit) | Seu dia, Precisa de você, 3 números, agenda e goals no demo |
| P2-06 | Tarefas (leitura) | quadro, lista, filtros e ficha com histórico |
| P2-07 | Revisão (leitura) | fila única com uma anatomia; pergunta com conversa |
| P2-08 | Planejamento (leitura) | árvore, progresso, saúde e Fora do plano |
| P2-09 | Portfólio (leitura) | visão geral, quadro, processos, matriz e mapa |
| P2-10 | Documentos e leitor (Original · Resumo) | leitor abre artefato e original |
| P2-11 | Pessoas, Decisões, Conquistas e Linha do tempo | páginas no demo, nos dois temas |
| P2-12 | Configurações (leitura) | todas as seções; segredo só "definida/ausente" |
| P2-13 | Atualização ao vivo | escrita de outra sessão aparece sem recarregar |
| P2-14 | Passada de qualidade e desempenho | varredura limpa nos dois temas; metas de tempo medidas |

## Fase 3 — App (escrita) e camada de comandos

| Card | Resumo | Pronto quando |
|---|---|---|
| P3-01 | Catálogo de comandos e respostas JSON | catálogo publicado; todos os códigos de erro testados |
| P3-02 | Formulários (datas e durações naturais) | formulários de cada família testados no navegador |
| P3-03 | Portões na interface | cada ação com portão recusa sem ele e aceita com ele |
| P3-04 | Desfazer | mudar e desfazer volta ao estado anterior, com histórico |
| P3-05 | Trabalhos ao vivo | passos ao vivo, erro com tentar de novo, sem travar a tela |
| P3-06 | Tarefas (escrita) e arrastar no quadro | dia de tarefas inteiro pelo navegador |
| P3-07 | Revisão (escrita) e aceite em lote de propostas | lote grava um evento por item |
| P3-08 | Planejamento (escrita) com portão estrutural | criar, mudar e fechar goal com diff e motivo |
| P3-09 | Registros (escrita): decisões, conquistas, pessoas, notas | testes por fluxo verdes |
| P3-10 | Portfólio (escrita) | status, ICE e promoção com as recusas do Brain 2 |
| P3-11 | Documentos: soltar arquivos e pastas, nota rápida | copiar ou mover; aviso de duplicado |
| P3-12 | Configurações (escrita) | perfil, rotina, fontes, repositórios, portas e aparência |
| P3-13 | "O que o agente fez sozinho" e gaveta completa | cada família de comando gera sua linha em português simples |
| P3-14 | Paridade total e relatório | catálogo, presença e teclado verdes; receitas de uso |

## Fase 4 — Agentes

| Card | Resumo | Pronto quando |
|---|---|---|
| P4-01 | Tokens, presença e aprovação repassada | aprovação via agente registra a fala do dono |
| P4-02 | CLI `brain` | testes da CLI verdes contra o app |
| P4-03 | Servidor MCP | ferramentas por área; mesmas ações da interface |
| P4-04 | Ferramentas de leitura do Brain 2 | mesmas saídas do Brain 2 no demo |
| P4-05 | Prompts e skill do agente | nenhum prompt manda rodar linha de comando |
| P4-06 | Ferramentas do pipeline e extratores | snapshot, artefato e PDF testados (mídia fica para depois) |
| P4-07 | Fontes e repositórios | janelas e falhas viram aviso de saúde |
| P4-08 | Conectar agentes | conectar, testar agora e desconectar por agente |
| P4-09 | Sinais fortes e fechamento rico | fecha com evidência e desfazer; lista diária |
| P4-10 | Ciclo de perguntas | resposta aplicada no passo 0; retomar quando der |
| P4-11 | Auto-sync | roda restrito e também sem agente; recusas testadas |
| P4-13 | Extensões de fontes: Slack, Jira, Granola e Google | cada fonte testada ligada e desligada |
| P4-12 | Ponta a ponta com um agente real e relatório | caixa de entrada do demo processada via MCP/CLI |

## Fase 5 — Memória

| Card | Resumo | Pronto quando |
|---|---|---|
| P5-01 | Runtime da memória à prova de erro | instala, sobe, verifica e repara sem terminal |
| P5-02 | Cliente do Hindsight | testes com respostas gravadas |
| P5-03 | Bancos, roteamento e sincronização | documento igual nunca é reenviado |
| P5-04 | Modos, provedores e consentimento | suíte de privacidade por modo verde |
| P5-05 | Busca na memória (recall) | resultados citados; "não consta" quando não há base |
| P5-06 | Gancho de memória para agentes | silencioso e rápido com o app fora |
| P5-07 | Dossiê, reflexão e modelos mentais | casos do Brain 2 verdes |
| P5-08 | Medidor de custo (o decisor fica para depois) | custo do mês por operação |
| P5-09 | Tela de Memória e avaliação | casos L-14 e avaliação verdes |
| P5-10 | Relatório da fase 5 | números de recall e tempos de instalação |

## Fase 6 — Portas

| Card | Resumo | Pronto quando |
|---|---|---|
| P6-01 | Google pelo agente | ferramentas detectadas; cada porta usa só as ferramentas liberadas |
| P6-02 | Extensão Foco: agenda pelo agente (ou ICS) | plano aprovado vira blocos; evento sem marca nunca é tocado |
| P6-03 | Exportações em Markdown e HTML interativo | arquivo abre sem internet; substituir e desfazer |
| P6-04 | Pasta de exportação por goal | goal exportado e atualizado na pasta local |
| P6-05 | Backup e restauração | restaurar o demo dá o mesmo estado |
| P6-06 | Extensão de pastas e one-pagers de oportunidade | Resumo sincronizado; divergência vira pergunta |
| P6-07 | Sugestões e bugs como issues no GitHub (GitHub App) | login por código; guarda pública recusa dado sem ecoar |
| P6-08 | Telas Portas e Privacidade | página lista exatamente os destinos permitidos |
| P6-09 | Relatório da fase 6 | rodada manual com contas reais registrada |

## Fase 7 — Instalação e operação

| Card | Resumo | Pronto quando |
|---|---|---|
| P7-01 | Build de release por plataforma | release gerada para todas as plataformas |
| P7-02 | Instalador de um comando | instala sem compilador e sem sudo; passos no log |
| P7-03 | Ícone do app e "abrir" | foca o Brain aberto; checa atualização ao clicar |
| P7-04 | Assistente de configuração | 10 passos e "O que você quer usar" ao vivo; pular vira tarefa |
| P7-05 | Atualizações e Novidades | atualização ruim volta sozinha |
| P7-06 | Saúde que conserta, suporte e desinstalar | cada verificação com botão de correção |
| P7-07 | Instalação limpa no CI | macOS, Ubuntu e Windows (WSL2) verdes com vídeo do assistente |
| P7-08 | (DONO) Usuário 2: instalação numa máquina limpa | relatório com tempos e vídeo |
| P7-09 | Relatório da fase 7 | publicado |

## Fase 8 — Importação e virada

| Card | Resumo | Pronto quando |
|---|---|---|
| P8-01 | Importar pelo app com relatório de checagem | importação do demo com relatório na tela |
| P8-02 | Configurações e segredos na importação | segredos nunca exibidos; mapeamento testado |
| P8-03 | Virada e volta para o Brain 2 (depois da fase 12) | ensaio de volta no demo |
| P8-04 | (DONO) Usuário 1: importar e virar | dono usando o Brain 3 no dia a dia |
| P8-05 | Relatório da fase 8 | publicado |

## Fase 9 — Cliente do hub do time (bloqueada até a API)

| Card | Resumo | Pronto quando |
|---|---|---|
| P9-01 | Contrato, servidor falso e barreira de privacidade | tabela de exclusões verde |
| P9-02 | Hub como fonte | itens do dono viram "minhas"; resto observando |
| P9-03 | Ligar projeto ao projeto do time | status do time ao lado |
| P9-04 | Porta de publicação para o time | aprovação por item; desfazer |
| P9-05 | Contribuição automática à memória do time | 1:1, nota e ficha de pessoa nunca sobem |
| P9-06 | Memória do time no recall | resultados do time rotulados e depois dos pessoais |

## Fase 10 — Fechamento (3.0)

| Card | Resumo | Pronto quando |
|---|---|---|
| P10-01 | Endurecimento de segurança | achados corrigidos ou registrados |
| P10-02 | Passada de acessibilidade | dia inteiro só no teclado e só no mouse |
| P10-03 | Guia do usuário (sem linha de comando) | guia publicado |
| P10-04 | Desempenho na escala do dono | números contra as metas |
| P10-05 | (DONO) Aposentar o Brain 2 localmente | nota do dono no relatório |
| P10-06 | Relatório final do 3.0 | publicado |

## Fase 11 — Plataforma de extensões

| Card | Resumo | Pronto quando |
|---|---|---|
| P11-01 | Carregador, manifesto e registro de extensões | extensão de teste registra tipo, comando, item de menu e evento |
| P11-02 | Dependências e ciclo de vida | ligar em cadeia, desligar dependentes antes, remover bloqueado |
| P11-03 | Identidade da extensão | extensão nunca aprova nem rebaixa portão |
| P11-04 | Pontos de extensão na interface | menu, páginas e teclas iguais com extensão ligada e desligada |
| P11-05 | Ponto de extensão de comandos | comandos só aparecem com a extensão ligada |
| P11-10 | Pontos de extensão de memória e importação | provedor falso responde ao roteador; importação chega à extensão |
| P11-11 | Pontos de extensão de agentes e serviços | rotina, porta e ferramentas só com a extensão ligada |
| P11-06 | Extensões locais nativas (modo desenvolvedor) | atualização mantém e religa; a que falha fica desligada sozinha |
| P11-07 | Matriz de extensões no CI | verde em macOS, Linux e Windows |
| P11-08 | Tela Extensões (instaladas) | ligar, desligar e permissões somadas |
| P11-09 | Relatório da fase 11 | publicado |

## Fase 12 — Extensões declarativas, kit, loja e catálogo

| Card | Resumo | Pronto quando |
|---|---|---|
| P12-01 | Runtime declarativo | extensão de teste com registros, quadro, fórmula e exportação |
| P12-02 | Relatórios como primeira extensão declarativa | semana, recap e relatórios iguais ao Brain 2 |
| P12-03 | Regras rígidas aplicadas | uma extensão maliciosa recusada por regra |
| P12-04 | Kit para agentes criarem extensões | agente cria uma extensão só com o kit |
| P12-05 | (DONO) Repositório do catálogo | entrada válida entra sozinha; removida desliga |
| P12-06 | Loja de extensões | instala no commit fixado, mostrando o que a extensão faz |
| P12-07 | Ponta a ponta e relatório | agente cria, publica e instala uma extensão nos três sistemas |
