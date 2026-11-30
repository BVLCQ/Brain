# v2 setup wizard and config (machine dump, Brain 2.63.4)

`setup.WEB_STEPS` (11):

- ('inicio', 'Boas-vindas', 'Você')
- ('voce', 'Você e sua rotina', 'Você')
- ('sobre', 'Sobre você', 'Você')
- ('agente', 'Seu agente', 'Conexões')
- ('conectores', 'Conectores e fontes', 'Conexões')
- ('memoria', 'Memória', 'Conexões')
- ('chaves', 'Chaves e portas', 'Conexões')
- ('maquina', 'A máquina', 'O cérebro')
- ('planejamento', 'Goals e projetos', 'Começando')
- ('conversa', 'A conversa', 'Começando')
- ('pronto', 'Pronto', 'Começando')

`setup.STEPS`:

- {'id': 'instancia', 'title': 'Instância (vault + config)', 'status': <function _st_instancia at 0x1067505e0>, 'run': <function _run_instancia at 0x106750680>}
- {'id': 'identidade', 'title': 'Identidade do dono (ledger)', 'status': <function _st_identidade at 0x1067507c0>, 'run': <function _run_identidade at 0x106750860>}
- {'id': 'rotina', 'title': 'Rotina (fuso, expediente)', 'status': <function _st_rotina at 0x106750900>, 'run': <function _run_rotina at 0x1067509a0>}
- {'id': 'framework', 'title': 'Framework (git: regra de fetch + hook pre-push)', 'status': <function _st_framework at 0x106750a40>, 'run': <function _run_framework at 0x106750ae0>}
- {'id': 'comando', 'title': 'Comando `brain` no PATH', 'status': <function _st_comando at 0x106750b80>, 'run': <function _run_comando at 0x106750c20>}
- {'id': 'painel', 'title': 'Ícone do painel (clique duplo)', 'status': <function _st_painel at 0x106750cc0>, 'run': <function _run_painel at 0x106750d60>}
- {'id': 'foco', 'title': 'Foco (ics | google)', 'status': <function _st_foco at 0x106750e00>, 'run': <function _run_foco at 0x106750ea0>}
- {'id': 'noturno', 'title': 'Noturno (agendamento)', 'status': <function _st_noturno at 0x106750f40>, 'run': <function _run_noturno at 0x106750fe0>}
- {'id': 'tui', 'title': 'TUI (venv Textual)', 'status': <function _st_tui at 0x106751080>, 'run': <function _run_tui at 0x106751120>}
- {'id': 'memoria', 'title': 'Memória (none | embed | full)', 'status': <function _st_memoria at 0x1067511c0>, 'run': <function _run_memoria at 0x106751800>}
- {'id': 'portas', 'title': 'Portas opcionais (backup, feedback, outbox…)', 'status': <function _st_portas at 0x1067523e0>, 'run': <function _run_portas at 0x106752480>}
- {'id': 'fontes', 'title': 'Fontes observáveis (watch)', 'status': <function _st_fontes at 0x106752520>, 'run': <function _run_fontes at 0x1067525c0>}
- {'id': 'runner', 'title': 'Runner do agente', 'status': <function _st_runner at 0x106752660>, 'run': <function _run_runner at 0x106752700>}
- {'id': 'fechamento', 'title': 'Fechamento (render + doctor)', 'status': <function <lambda> at 0x106752840>, 'run': <function _run_fechamento at 0x1067527a0>}

## `config/brain.toml.example`

```toml
# Copiado para config/brain.toml no `./brain init` (esse arquivo NÃO vai pro git).
# Chaves omitidas herdam o padrão de brainlib/config.py.

[owner]
id = "eu"
name = "Dono do cérebro"

# Fuso usado em prazos, foco e "hoje".
# timezone = "America/Sao_Paulo"

[work]
days = [1, 2, 3, 4, 5]          # ISO: 1=segunda … 7=domingo
start = "09:00"
end = "18:00"
lunch = "12:00-13:00"           # "" desliga

# Folgas / férias: o planejador de foco não agenda nestes dias.
# [[vacations]]
# start = "2026-12-24"
# end = "2027-01-04"

[focus]
mode = "ics"                    # "ics" (arquivo) | "google" (porta do calendário)
calendar = "primary"
horizon_days = 7
block_min = 30
block_max = 120
daily_max_min = 180
buffer_min = 10
default_effort_min = 60
title_prefix = "Foco"
decline_message = "Em bloco de foco planejado."

[outbound]
# Destinatários permitidos: ids de pessoa do ledger ou #canal.
allow = []
daily_max = 10

[publish]
# Destinos do espaço do time. Cada publicação exige aprovação explícita.
# Exemplos: "slack:#seu-canal" · "drive:<folder-id>"
destinations = []

[oppdrive]
# Porta 6: pastas de oportunidade no Google Drive. Ligada, o agente cria uma subpasta por OPP dentro de `root`
# e o one-pager (Google Doc) uma vez. O Resumo (tabelas) segue o Brain: o agente reescreve só os intervalos brain:*;
# o Detalhamento é de quem edita — ali o agente só deixa SUGESTÕES (Docs writeMode=SUGGEST). Cada pasta tem ainda
# uma subpasta "Fontes" com cópia dos documentos-fonte (reunião, Slack e nota nunca sobem).
enabled = false
root = ""                       # id ou URL da pasta-raiz ("Oportunidades")
# Ferramentas MCP da porta para o agente headless (noturno e TUI), no formato `mcp__<servidor>__<ferramenta>`:
# a de criar arquivo do Drive, a de ler/atualizar doc do Docs e a de busca. `brain agent allow` não libera escrita
# externa — só esta lista, editada à mão pelo dono.
tools = []
# sources_skip = ["*.csv"]      # documentos que nunca sobem para a pasta Fontes (glob no nome do arquivo)

# [oppdrive.brand]                # cores e fonte das tabelas do one-pager (hex sem #)
# header = "1F3A5F"
# border = "CCCCCC"
# font = "Arial"

[feedback]
# Porta 7: sugestões e bugs do próprio cérebro viram issues no repo público do framework.
# Título "[Sugestão] Título" / "[Bug] Título" / "[Proposta] Título" (nunca o id local FB-####) + label do tipo. O texto é público: a porta recusa
# título/corpo com dado do dono (mesmas regras da varredura do upstream). No noturno nada é publicado.
# Token (permissão de criar issues no repo) vai em config/.env: GITHUB_TOKEN=…
repo = "BVLCQ/second-brain-framework"
# Hosts além de github.com/example.*/localhost que podem aparecer num link do texto público (padrão: nenhum).
# allow_hosts = []

[memory]
# Modos (guides/memory.md): none · embed (banco único de chunks, zero LLM, nada sai da máquina)
# · full (banco único com extração de fatos, observações e mental models — envia texto do vault
# à API de LLM com a CHAVE DO DONO no config/.env; exige cloud_llm = true).
engine = "none"                 # "hindsight" quando o servidor estiver no ar
url = "http://localhost:8888"
bank = "brain"                  # banco único nos dois modos, embed e full (decisão 8)
recall_hook = false  # hook de recall no Claude Code (true quando `brain harness connect claude-code` roda)
# raw_bank/mem_bank (brain-raw/brain-mem) são legados dos dois bancos antigos do embed:
# nada lê — `brain memory rebuild` os apaga do servidor ao consolidar no `bank`
max_file_mb = 25
recall_half_life_days = 45      # meia-vida (dias) do decaimento temporal no recall (0 = desliga)
extract = false                 # full: extração de fatos do RAW com contexto do ledger
cloud_llm = false               # true = o dono ativou o envio à própria API (plano da memória §4.3)
mental_models = false           # true = liga os mental models (só full; brain memory models)
raw_awaiting_dump = "degraded"  # embed: entra com contexto degradado · full: "hold" (espera o /dump)
degraded_after_days = 7          # embed: RAW sem /dump espera N dias antes de entrar degradado
exclude_types = ["connectors", "github"]   # tipos do RAW que nunca vão ao banco

# Provedores (plano memory-providers.md) — configuráveis no wizard (`brain setup --only memoria`),
# no CLI (`brain memory providers set …`) e na face Configurações da TUI/painel.
# A ESCOLHA mora aqui; a CHAVE mora no config/.env (nunca neste arquivo).
# llm_provider = ""               # "" = não escolhido · anthropic|openai|fireworks|zai|lmstudio|custom (só full)
# llm_models = ""                 # "retain=…,consolidation=…" por operação (vazio = recomendados do provedor)
# embeddings_provider = "local"   # local (LM Studio, zero egress) | fireworks | openai | cohere | custom
# embeddings_model = "text-embedding-bge-m3"
# embeddings_base_url = ""
# embeddings_dimensions = 0       # 0 = não força (fireworks MRL usa 1536)
# cloud_embeddings = false        # true = embeddings fora da máquina (registro de egresso)
# reranker_provider = "off"       # off = fusão RRF (veredito 2026-11-07) | fireworks | cohere | zeroentropy | openrouter | custom
# reranker_model = ""
# reranker_base_url = ""
# reranker_max_candidates = 0
# cloud_reranker = false          # true = pergunta+candidatos vão a uma API externa
# decision_provider = "off"       # off (padrão) | hindsight (hs-decide-1-flash, chave hsk_) | local (/v1/systemone, zero egress)
# decision_model = ""
# decision_base_url = ""
# decision_recall = false         # true = decisor também julga candidatos no recall (só full + hindsight; exige decision_max_candidates)
# decision_max_candidates = 0
# cloud_decision = false          # true = trechos vão à nuvem de inferência do Hindsight para julgamento

[runner]
agent = "auto"                  # auto | cursor | claude | codex | agy | gemini | none
command = ""                    # se preenchido, substitui o preset (use {prompt})
prompt = "/update"
timeout_min = 45
fallback = true   # se o agente escolhido morrer antes de produzir algo (ex.: sem login), o noturno tenta o próximo da ordem automática
schedule = "09:00"              # horário da sincronização diária (HH:MM, ou "off" / "nao-agendar")
model = "claude-haiku-5-5"      # modelo do claude no noturno; vazio = padrão do claude
# Ferramentas nativas: o preset claude já libera todas, sem pergunta — `Bash` inteiro (qualquer comando), Read, Edit, Write,
# Glob, Grep, NotebookEdit, WebFetch, WebSearch e Task. Nada a configurar aqui, e nenhum ASK `permissao` delas.
# Só MCP precisa de lista (abaixo); escrita no mundo exterior segue só pelas portas.
# A mesma lista alimenta o chat do Claude Code: `./brain agent permissions` a copia para .claude/settings.local.json.
# Ferramentas MCP de LEITURA que o agente headless pode usar (noturno e TUI), no formato do claude
# (`mcp__<servidor>__<ferramenta>`). Sem isto o `claude -p` não tem como pedir permissão e as fontes são negadas.
allow = []

[tui]
# Ferramentas EXTRAS que o agente (claude) pode usar só nas ações ⚡ do `brain tui` — por exemplo as
# ferramentas de ESCRITA do MCP do Slack, só para enviar uma mensagem já aprovada. Vazio = só [runner].allow.
# `brain agent allow "<regra>" [--scope tui|runner]` grava aqui (ou em [runner].allow) uma permissão que o agente pediu e foi negada —
# nunca de MCP de escrita no mundo exterior: isso é a porta (/outbox, /publish), com o seu gate.
agent_allow = []
# Modelo e esforço do claude nas ações ⚡ do TUI (o noturno não usa). Vazio = padrão do claude.
model = "claude-haiku-5-5"     # vazio = padrão do claude; alias ("haiku") o claude resolve — pode cair numa geração antiga
effort = ""                    # low | medium | high | xhigh | max

[tui.open]
# Sinônimo antigo de [open]. Extensão sem ponto = nome do app. Vazio = padrão do sistema.
# md = "Cursor"

[open]
# Como o painel abre um arquivo do vault. mode: auto | ide | brain. ide = aplicativo padrão.
# O mapa por extensão fica aqui ou em [tui.open] (o de [open] vence).
mode = "auto"
ide = ""
# md = "Cursor"
# mp4 = "VLC"

[backup]
enabled = false
max_file_mb = 50                # arquivos maiores entram só no manifesto
keep = 8
weekday = 7                     # ISO: 7 = domingo

```

## `config/watch.toml.example`

```toml
# Universo observável do /update e do noturno.
# Fonte não listada aqui NÃO é puxada — sem exceção.
# Leituras passam pelos MCPs do agente; o resultado cai na inbox via:
#   ./brain snapshot --key <key> --prefix <kind>
# Hash idêntico ao último pull da mesma key = silêncio (nada escrito).

# [[source]]
# key = "gcal-primary"
# kind = "gcal"
# window = "14d"
# note = "agenda ocupada — alimenta o planejador de foco"

# [[source]]
# key = "gmail-today"
# kind = "gmail"
# window = "1d"
# note = "digest do dia"

# [[source]]
# key = "slack-time-dados"
# kind = "slack"
# channel = "#time-dados"
# window = "1d"

# DMs e DMs em grupo do dono (opt-in; conteúdo fica só no vault local, nunca vai para share/publish/oppdrive).
# Use `enabled = false` em qualquer fonte para pausá-la sem apagar do arquivo.
# [[source]]
# key = "slack-dms"
# kind = "slack-dm"
# window = "1d"
# exclude = ["U00000000"]
# note = "DMs e grupos ativos"

# Pasta do Drive: cada arquivo e subpasta tem hash próprio (`snapshot --item … --rev …`);
# só o que mudou entra na inbox. Ver commands/drive/SKILL.md.
# [[source]]
# key = "drive-reunioes"
# kind = "drive"
# folder = "<id da pasta>"
# window = "1d"

# Jira pelo MCP do Atlassian (OAuth do conector). `cloud` = o site, usado como cloudId.
# Janela: só o que mudou desde o último pull (comentários inclusos).
# [[source]]
# key = "jira-me"
# kind = "jira"
# cloud = "<site>.atlassian.net"
# jql = "assignee = currentUser() AND updated >= -1d"
# window = "auto"
#
# Estado completo (mode = "state"): tudo que bate na jql, sem janela; hash igual = silêncio.
# [[source]]
# key = "jira-assigned"
# kind = "jira"
# cloud = "<site>.atlassian.net"
# mode = "state"
# jql = "assignee = currentUser() AND statusCategory != Done ORDER BY key"

# Granola (notas e transcrições de reunião) pelo MCP https://mcp.granola.ai/mcp. Cada reunião é um item
# (id da reunião + `updated_at` como rev): só entra na inbox o que é novo ou mudou. Ver commands/update/SKILL.md.
# [[source]]
# key = "granola-reunioes"
# kind = "granola"
# window = "auto"
# note = "notas e transcrições das reuniões"

# Clones git locais: o CLI lê (`./brain repos pull github-repos`), não o MCP. `git fetch` em cada repo antes
# (só baixa; `fetch = "false"` desliga); 1ª leitura = o repo inteiro, depois só commit novo → RAW/…/github/.
# [[source]]
# key = "github-repos"
# kind = "github"
# path = "~/Github/"

# Playbook de um processo (Portfólio): o /update só relê o doc quando o modifiedTime muda.
# Normalmente criada por `./brain doc link PROC-0001 --kind playbook --ref <url|id> --watch`.
# [[source]]
# key = "playbook-proc-0001"
# kind = "drive-doc"
# doc = "<id do doc no Drive>"
# link = "PROC-0001"

```

## `config/.env.example`

```
# Copiado para config/.env no `./brain init` (permissão 600). NUNCA commitar.
# O agente não imprime estes valores. Guia: guides/google-oauth.md

# OAuth Google — só as portas de escrita (foco + backup). Leituras usam MCP.
# GOOGLE_CLIENT_ID=
# GOOGLE_CLIENT_SECRET=
# GOOGLE_REFRESH_TOKEN=
# GOOGLE_BACKUP_FOLDER_ID=

# Hindsight (opcional). Se o servidor exigir token:
# HINDSIGHT_API_TOKEN=

# ── Memória modo full (opcional — plano da memória §4.3) ─────────────────────
# O modo full envia texto do vault (reuniões, Slack, documentos) à API de LLM
# configurada AQUI, com a SUA chave, para extração de fatos e consolidação.
# O compose lê estas variáveis pelo --env-file (services/compose.full.yaml).
# Provider: assinatura (claude-code · chatgpt · cursor · github-copilot · xai-oauth · nous)
# ou chave (anthropic · openai · fireworks · zai · gemini · custom). LLM local não é suportado no full.
# HINDSIGHT_API_LLM_PROVIDER=anthropic
# HINDSIGHT_API_LLM_API_KEY=
# HINDSIGHT_API_LLM_MODEL=
# Base URL só para provider OpenAI-compatível (custom / fireworks / zai):
# HINDSIGHT_API_LLM_BASE_URL=
# Por operação (opcional — extração/consolidação num modelo barato, mental models num maior):
# HINDSIGHT_API_RETAIN_LLM_MODEL=
# HINDSIGHT_API_RETAIN_LLM_MAX_CONCURRENT=3
# HINDSIGHT_API_CONSOLIDATION_LLM_MODEL=
# HINDSIGHT_API_MENTAL_MODEL_REFRESH_LLM_MODEL=

```
