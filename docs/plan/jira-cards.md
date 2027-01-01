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

## Fase 1 — Núcleo do domínio e das extensões

| Card | Resumo | Pronto quando |
|---|---|---|
| P1-01 | Histórico de eventos, presença e erros | eventos imutáveis; presença vem do token; códigos de erro mapeados |
| P1-02 | Códigos (TASK-…, GOAL-…) e IDs antigos | todos os formatos antigos aceitos; códigos nunca reutilizados |
| P1-03 | Pessoas, identidade e modelos de configuração | resolvedor de pessoas igual ao Brain 2; segredos nunca legíveis |
| P1-04 | Tarefas e suas regras | listas, prazos sugeridos, bloqueios e desfazer, com testes por presença |
| P1-05 | Carregador, manifesto e registro de extensões | extensão de teste registra tipo, comando, item de menu e evento |
| P1-06 | Dependências e ciclo de vida | ligar em cadeia, desligar dependentes antes, remover bloqueado |
| P1-07 | Pontos de extensão de memória e importação | provedor falso responde ao roteador; importação chega à extensão |
| P1-08 | Duplicadas | mesmas notas de similaridade do Brain 2; unificar e desfazer |
| P1-09 | Decisões, conquistas e narrativas | cadeia de substituição; fonte obrigatória para fato do agente |
| P1-10 | Originais e artefatos | deduplicação por conteúdo; entregável lista só os próprios arquivos |
| P1-11 | Revisão: propostas e perguntas com conversa | fila única; pergunta com thread; noturno pergunta mas não responde |
| P1-12 | Busca com acentos | busca sem acento acha com acento; ranking comparado ao Brain 2 |
| P1-13 | Planejamento: goals, projetos e entregáveis | progresso, saúde e atraso iguais ao Brain 2; portão estrutural |
| P1-14 | Portfólio como extensões (processos e oportunidades) | horas/mês e ICE calculados; promoção pelo portão; usa só a API de extensões |
| P1-15 | Autonomia: evidência, aprovações e desfazer | tabela de política testada; toda ação com desfazer declarado |
| P1-16 | Porta de saída única e registro do que sai | com tudo desligado, zero requisição para fora |
| P1-17 | Identidade da extensão | extensão nunca aprova nem rebaixa portão |
| P1-18 | Consultas das telas | dados das telas iguais aos do Brain 2 (diferenças justificadas) |
| P1-19 | Dados de demonstração (padaria) | demo idêntico a cada reset; suíte do domínio em menos de 1 min |
| P1-20 | Importador do Brain 2 (extensão) e paridade | paridade verde no demo e em 10 instâncias geradas |
| P1-21 | (DONO) Primeiro olhar nos próprios dados | o dono rodou a checagem e apontou o que estranhou |
| P1-22 | Originais numa pasta por ano e mês | a pasta abre por ano, mês e tipo no Finder; os antigos foram movidos e conferidos; arquivo sumido aparece na checagem |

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
| P2-09 | Documentos e leitor (Original · Resumo) | leitor abre artefato e original |
| P2-10 | Pessoas, Decisões, Conquistas e Linha do tempo | páginas no demo, nos dois temas |
| P2-11 | Configurações (leitura) | todas as seções; segredo só "definida/ausente" |
| P2-12 | Pontos de extensão na interface | menu, páginas e teclas iguais com extensão ligada e desligada |
| P2-13 | Portfólio (leitura) | visão geral, quadro, processos, matriz e mapa |
| P2-14 | Atualização ao vivo | escrita de outra sessão aparece sem recarregar |
| P2-15 | Passada de qualidade e desempenho | varredura limpa nos dois temas; metas de tempo medidas |
| P2-16 | Quadros de número: contorno ao passar o mouse e escolha de vários | dois quadros juntos mostram a soma, sem repetir |
| P2-17 | O menu de Configurações no lugar do principal | "<" volta à página de antes |

## Fase 3 — App (escrita) e camada de comandos

| Card | Resumo | Pronto quando |
|---|---|---|
| P3-01 | Catálogo de comandos e respostas JSON | catálogo publicado; todos os códigos de erro testados |
| P3-02 | Ponto de extensão de comandos | comandos só aparecem com a extensão ligada |
| P3-03 | Formulários (datas e durações naturais) | formulários de cada família testados no navegador |
| P3-04 | Portões na interface | cada ação com portão recusa sem ele e aceita com ele |
| P3-05 | Desfazer | mudar e desfazer volta ao estado anterior, com histórico |
| P3-06 | Trabalhos ao vivo | passos ao vivo, erro com tentar de novo, sem travar a tela |
| P3-07 | Tarefas (escrita) e arrastar no quadro | dia de tarefas inteiro pelo navegador |
| P3-08 | Revisão (escrita) e aceite em lote de propostas | lote grava um evento por item |
| P3-09 | Planejamento (escrita) com portão estrutural | criar, mudar e fechar goal com diff e motivo |
| P3-10 | Registros (escrita): decisões, conquistas, pessoas, notas | testes por fluxo verdes |
| P3-11 | Portfólio (escrita) | status, ICE e promoção com as recusas do Brain 2 |
| P3-12 | Documentos: trazer arquivos e pastas (copiar) | cada arquivo fica onde está; aviso de duplicado; chaves e links de fora |
| P3-12b | Documentos: nota rápida, descartar com motivo e marcar como visto | testes por fluxo verdes |
| P3-12c | Documentos: mover arquivos para o Brain | a confirmação mostra cada arquivo; nenhum se perde, nem num corte; Desfazer devolve |
| P3-12d | Documentos: trazer arquivos com o mouse | escolher e soltar arquivos trazem cópias; o que não entrou é dito pelo nome; soltar fora da caixa não sai do Brain |
| P3-13 | Configurações (escrita) | perfil, rotina, fontes, repositórios, portas e aparência |
| P3-14 | Tela Extensões (instaladas) | ligar, desligar e permissões somadas |
| P3-15 | "O que o agente fez sozinho" e gaveta completa | cada família de comando gera sua linha em português simples |
| P3-16 | Paridade total e relatório | catálogo, presença e teclado verdes; receitas de uso |
| P3-16b | Ligar e desligar extensões vira comando | o agente liga só o que não pede o olho do dono; nativa só ele liga |
| P3-16c | Editar uma nota rápida | a nota ainda na caixa de entrada muda e volta com Desfazer |
| P3-16d | O Desfazer diz o que faz | os três comandos que põem um job na fila e o Reabrir de uma tarefa unificada dizem a verdade sobre o Desfazer |
| P3-16e | Atualização e Saúde viram comandos | a lista de exceções acaba; paridade e presença verdes |
| P3-17 | Navegar pelos documentos no Brain | todo original se acha sem abrir o Finder |

## Fase 4 — Agentes

| Card | Resumo | Pronto quando |
|---|---|---|
| P4-01 | Tokens, presença e aprovação repassada | aprovação via agente registra a fala do dono |
| P4-02 | CLI `brain` | testes da CLI verdes contra o app |
| P4-03 | Servidor MCP | ferramentas por área; mesmas ações da interface |
| P4-04 | Ferramentas de leitura do Brain 2 | mesmas saídas do Brain 2 no demo |
| P4-05 | Prompts e skill do agente | nenhum prompt manda rodar linha de comando |
| P4-06 | Ferramentas do pipeline e extratores | snapshot, artefato e PDF testados (áudio e vídeo transcritos pelo agente) |
| P4-07 | Fontes e repositórios | janelas e falhas viram aviso de saúde |
| P4-08 | Conectar agentes | conectar, testar agora e desconectar por agente |
| P4-09 | Sinais fortes e fechamento rico | fecha com evidência e desfazer; lista diária |
| P4-10 | Ciclo de perguntas | resposta aplicada no passo 0; retomar quando der |
| P4-11 | Auto-sync | roda restrito e também sem agente; recusas testadas |
| P4-12 | Pontos de extensão de agentes e serviços | rotina, porta e ferramentas só com a extensão ligada |
| P4-13 | Extensões de fontes: Slack, Jira, Granola e Google | cada fonte testada ligada e desligada |
| P4-13h | Portas e sondagem do Google enxergam o conector do seu agente | o agente das portas aprovadas e da sondagem vê o conector; uma sondagem vazia diz o que fazer |
| P4-13i | (DONO) Leitura do Auto-sync pelos conectores, com você olhando | a rodada lê e uma ferramenta de escrita é recusada; depois, liga |
| P4-14 | Matriz de extensões no CI | verde em macOS, Linux e Windows |
| P4-15 | Ponta a ponta com um agente real e relatório | caixa de entrada do demo processada via MCP/CLI |
| P4-16 | Limites do que um agente traz em seu nome | cada chave desligada recusa o repasse; a tela escolhida no protótipo |
| P4-16b | Limites dos agentes: busca, o que você mudou e o que ouviu não | achar uma chave pelo nome, voltar ao começo e permitir a partir de um pedido recusado |
| P4-17 | Um dia sem ano é o que você quis dizer | 15/01 em dezembro é o janeiro que vem; a prévia e a resposta dizem o ano |
| P4-18 | O dia em que uma decisão foi tomada | a decisão de uma reunião entra com o dia da reunião; dia que não chegou é recusado |
| P4-19 | Uma oportunidade parecida com outra é avisada | o agente é recusado com as candidatas; você vê a parecida e decide se registra mesmo assim |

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
| P5-08 | Decisor: MLX no Mac com Apple Silicon, hospedado nos outros sistemas | duplicadas decididas com e sem decisor; job visível com erro visível |
| P5-09 | Medidor de custo | custo do mês por operação |
| P5-10 | Tela de Memória e avaliação | casos L-14 e avaliação verdes |
| P5-11 | Relatório da fase 5 | números de recall e tempos de instalação |
| P5-12 | Memória no Mac com processador Intel | só o que funciona nele é oferecido, com o porquê |
| P5-13 | O modo completo da memória, de verdade | os fatos são extraídos, o preço aparece antes, e "Leitura atual" pode ser ligada |
| P5-14 | Servidor de memória fora do computador | testa antes de usar; diz o que vai para lá; volta ao deste computador |

## Fase 6 — Portas

| Card | Resumo | Pronto quando |
|---|---|---|
| P6-01 | Google pelo agente | ferramentas detectadas; cada porta usa só as ferramentas liberadas |
| P6-02a | Foco: a tabela dos planos | criada e desfeita sem perder nada |
| P6-02b | Foco: o plano da semana e a tela | a semana planejada em volta da agenda; arrastar e redimensionar, com Desfazer |
| P6-02c | Foco: a porta da agenda pelo agente | evento sem marca nunca é tocado; rodar de novo não duplica |
| P6-02d | Foco: o arquivo da agenda (ICS) | funciona sem agente; os blocos do Brain não contam como ocupado |
| P6-02e | Foco: o plano na agenda | plano aprovado vira blocos; mover pede outro sim; Tirar da agenda desfaz |
| P6-02f | Foco: tirar da agenda os blocos de tarefas fechadas | só blocos futuros com a marca do Brain; cada um com Desfazer |
| P6-03 | Exportações em Markdown e HTML interativo | arquivo abre sem internet; substituir e desfazer |
| P6-04 | Pasta de exportação por goal | goal exportado e atualizado na pasta local |
| P6-05a | Backup: a cópia, toda semana e quando você pede | a cópia é conferida antes de ser anunciada; queda ou disco cheio não deixam meia cópia |
| P6-05b | Restauração: o motor da troca e a volta | desligado em qualquer passo, abre um Brain inteiro e diz qual |
| P6-05c | Restauração: a confirmação e a tela | restaurar o demo dá o mesmo estado; "Voltar para a anterior" traz o que estava |
| P6-05d | Restauração: apagar o Brain guardado | some só o que você escolheu, depois de confirmar que é para sempre |
| P6-06a | Pastas de oportunidade: a extensão, a porta e uma pasta por vez | cada pasta com o seu sim; nenhuma repetida; Desfazer só da pasta vazia que o Brain criou |
| P6-06b | Pastas de oportunidade: o sim que fica valendo | o Auto-sync cria as que faltam só com ele, e para quando você o retira |
| P6-06c | One-pager: o documento | criado uma vez, na pasta da oportunidade, com o seu sim ao texto inteiro; Desfazer só do que o Brain criou e ninguém mexeu |
| P6-06d | One-pager: o Resumo sincronizado | só as linhas que o Brain escreveu e ninguém mudou, com o seu sim a cada vez; divergência vira pergunta |
| P6-06e | One-pager: Fontes | só originais que são documento de texto, cada um com o seu sim; nenhum repetido; Desfazer só da cópia que o Brain criou |
| P6-06f | Fechar pastas | uma por vez, com o seu sim ao que há dentro, e com volta |
| P6-06g | One-pager: Evolução da solução e links | a linha sai do histórico, sem nada inventado; uma oportunidade citada leva ao one-pager dela |
| P6-06h | One-pager: sugestões no Detalhamento | o Detalhamento só recebe sugestão, cada uma com o seu sim ao texto dela |
| P6-06i | Renomear pastas | o nome segue o título novo quando você pede; o que você mudou só com o seu sim |
| P6-06j | One-pager: “deixar como está” | a linha que é sua sai da lista, até algo mudar nela |
| P6-06k | One-pager: linhas novas em documento já feito | só no que o Brain fez e ninguém mudou, com o seu sim; os outros dizem por que ficam como estão |
| ~~P6-07~~ | ~~Sugestões e bugs como issues no GitHub (GitHub App)~~ — removida pelo dono em 2026-12-15 (P-07) | login por código; guarda pública recusa dado sem ecoar |
| P6-08 | Telas Portas e Privacidade | página lista exatamente os destinos permitidos |
| P6-09 | Relatório da fase 6 | rodada manual com contas reais registrada |
| P6-10 | O que o relatório da fase 6 achou nas portas | Agenda e Drive saem de Portas; Docs e Foco dizem só o que fazem; nenhum consentimento é pedido de novo |
| P6-10b | Tirar do banco a coluna da nova tentativa | migração sozinha; backup antigo restaura |

## Fase 7 — Extensões declarativas, kit, loja e catálogo

| Card | Resumo | Pronto quando |
|---|---|---|
| P7-01 | Runtime declarativo | extensão de teste com registros, quadro, fórmula e exportação |
| P7-02 | Relatórios como primeira extensão declarativa | semana, recap e relatórios iguais ao Brain 2 |
| P7-03 | Regras rígidas aplicadas | uma extensão maliciosa recusada por regra |
| P7-04 | Kit para agentes criarem extensões | agente cria uma extensão só com o kit |
| P7-07b | Extensões e demonstração no Brain instalado | abrem de verdade no Mac, no Linux e no Windows |
| P7-04b | O kit diz o que está errado no pacote | cada recusa diz o que falta e como consertar |
| P7-05 | Repositório do catálogo | entrada válida entra sozinha; removida desliga |
| P7-06 | Loja de extensões | instala no commit fixado, mostrando o que a extensão faz |
| P7-06b | Extensão de uma pasta ou de um endereço Git | instala marcada como local, não listada |
| P7-06c | Atualizar uma extensão instalada | atualiza sem perder o sim dado; o que ela pede a mais espera por ele |
| P7-06e | Remover uma extensão | remove oferecendo antes a exportação dos registros |
| P7-06g | Exportar os registros antes de atualizar uma extensão | se a atualização tira um tipo de registro, oferece antes a exportação |
| P7-06d | Acompanhar na tela a extensão que o agente cria | validação e instalação na mesma página |
| P7-06f | Abrir a prévia do rascunho na tela | prévia descartável, uma por vez, com o rascunho ligado |
| P7-07 | Ponta a ponta e relatório | agente cria, publica e instala uma extensão nos três sistemas |

## Fase 8 — Instalação e operação

| Card | Resumo | Pronto quando |
|---|---|---|
| P8-01 | Build de release por plataforma | release gerada para todas as plataformas |
| P8-02 | Instalador de um comando | instala sem compilador e sem sudo; passos no log |
| P8-03 | Ícone do app, "abrir" e app instalável (PWA) | foca o Brain aberto; checa atualização ao clicar |
| P8-03b | A janela instalada liga o Brain parado | com o Brain parado, "Ligar o Brain" o liga e a janela volta sozinha |
| P8-03c | A instalação limpa prova o endereço da janela | macOS, Ubuntu e Windows (WSL2) param o Brain e o ligam pelo endereço |
| P8-04a | Assistente: moldura, primeiro uso, Boas-vindas e Você e sua rotina | sem dono, abre no assistente; o dono é criado uma vez |
| P8-04b | Assistente: Sobre você, e pular vira tarefa | pular cria uma tarefa só; cartão na Visão geral |
| P8-04c | Assistente: Seu agente e O que você quer usar | a cadeia de extensões liga junta |
| P8-04d | Assistente: Conectores e fontes | só a fonte marcada entra |
| P8-04e | Assistente: Memória | a chave não aparece em nenhum registro |
| P8-04f | Assistente: A máquina | desligar o início com o sistema resiste a uma nova instalação |
| P8-04g | Assistente: Instalar como app | o caminho de cada navegador, aqui e em Aparência |
| P8-04h | Assistente: Goals e projetos à mão | a árvore entra inteira ou não entra |
| P8-04i | Assistente: Goals e projetos pelo agente | o rascunho não escreve na árvore |
| P8-04j | Assistente: o motor da demonstração | nada dos dados do dono muda e nada da demo sobra |
| P8-04k | Assistente: Pronto | os 11 passos alcançáveis |
| P8-04l | Assistente: Ver a demo | abre, entra e fecha a demonstração pelo assistente |
| P8-05 | Atualizações e Novidades | atualização ruim volta sozinha |
| P8-06 | Extensões locais nativas (modo desenvolvedor) | atualização mantém e religa; a que falha fica desligada sozinha |
| P8-07 | Saúde que conserta, suporte e desinstalar | cada verificação com botão de correção |
| P8-08 | Instalação limpa no CI | macOS, Ubuntu e Windows (WSL2) verdes com vídeo do assistente |
| P8-09 | (DONO) Usuário 2: instalação numa máquina limpa | relatório com tempos e vídeo |
| P8-10 | Relatório da fase 8 | publicado |
| P8-11 | Release para Mac Intel | `macos-x86_64` gerado e instalado sem compilador |
| P8-12a | Versões assinadas e o comando que cria a chave | uma versão sem assinatura válida não é publicada |
| P8-12 | Primeira execução da release | execução manual verde em todas as plataformas, com link |
| P8-13 | Celular: as tabelas dos aparelhos | migração vai e volta limpa |
| P8-14 | Celular: a entrada própria, fechada, e o ponto de extensão que dá o endereço | a porta do celular não responde a nada |
| P8-14b | Celular: a autorização e a sessão do aparelho | só o aparelho autorizado entra; o acesso tirado cai na hora |
| P8-15 | Celular: o que ele pode fazer | o que não está na lista responde "Faça no computador" |
| P8-15b | Celular: o que aparece nele e o nome dele no histórico | no celular só há botão que funciona, e o histórico diz qual aparelho foi |
| P8-16 | Celular: a tela para autorizar, ver e tirar aparelhos | autorizar, recusar, código vencido e tirar o acesso, na tela |
| P8-17 | Extensão oficial do Tailscale | liga e desliga o endereço nos três sistemas; exposição pública recusada |
| P8-17b | Celular: o endereço sai quando o Brain para e volta quando ele inicia | parar e iniciar mantém o acesso; ninguém recebe o celular no lugar do Brain |
| P8-18 | Celular: as telas vistas no aparelho | sem nada cortado em 360, 390 e 430 px; nada do dono guardado no celular |
| P8-19 | (DONO) Usar o Brain no seu celular | dono usando fora de casa, ou a lista do que faltou |
| P8-20 | Desinstalar tira, ou diz, tudo o que o Brain deixou fora das pastas dele | o servidor de memória e o que ele registrou nos agentes saem; o que fica é dito, com o lugar |
| P8-21 | Poder trocar a chave que assina as versões (antes da primeira versão pública, que já precisa saber o caminho) | um Brain com a chave antiga chega a uma versão assinada pela nova; sem a passagem, recusa |
| P8-22 | A atualização traz também o arquivo do serviço de login | uma versão que muda o arquivo chega inteira pela atualização, e volta inteira quando falha |
| P8-22b | A página Atualização diz quando o arquivo do serviço de login muda | a frase aparece antes do clique só quando a versão muda o arquivo, e o resultado diz o que aconteceu |

## Fase 9 — Importação e virada

| Card | Resumo | Pronto quando |
|---|---|---|
| P9-01a | Ler uma pasta do Brain 2 sem tocar nela | a pasta fica igual, até nas datas |
| P9-01b | Importar pelo app, num Brain novo, com relatório de conferência | importação do demo com relatório na tela |
| P9-01c | Importar num Brain que já tem dados, e importar de novo | o Brain de antes fica guardado e dá para voltar |
| P9-01d | Números do próprio Brain 2 no relatório | progresso e saúde lado a lado |
| P9-02 | Configurações e segredos na importação | segredos nunca exibidos; mapeamento testado |
| P9-03a | Virada: parar o Brain 2, com a volta | ensaio de ida e volta no demo |
| P9-03b | Virada: os agentes passam a usar o nome `brain` | registros de antes voltam iguais |
| P9-03c | Virada: nome do app, ícone, comando e celular | tudo volta com a volta |
| P9-03d | Virada: memória refeita, com a prévia de custo, e o ensaio inteiro | ensaio de volta no demo |
| P9-04 | (DONO) Usuário 1: importar e virar | dono usando o Brain 3 no dia a dia |
| P9-05 | Relatório da fase 9 | publicado |

## Fase 10 — Fechamento (3.0)

| Card | Resumo | Pronto quando |
|---|---|---|
| P10-01 | Endurecimento de segurança | achados corrigidos ou registrados |
| P10-02 | Passada de acessibilidade | dia inteiro só no teclado e só no mouse |
| P10-03 | Guia do usuário (sem linha de comando) | guia publicado |
| P10-04a | Desempenho em escala, com dados gerados | números contra as metas |
| P10-04b | Desempenho na escala do dono | números dele ao lado dos gerados |
| P10-05 | (DONO) Aposentar o Brain 2 localmente | nota do dono no relatório |
| P10-06 | Relatório final do 3.0 | publicado |
