"""G: Configurações. Core owns the sections; Memória comes from hindsight and Repositórios from git_repos."""
from __future__ import annotations

from lib import *  # noqa: F401,F403
from lib import EXT_BG  # noqa: F401

SRC = [("gmail", "caixa principal", "google", "7d", "hoje 09:00", ("chip", "ok", "green")),
       ("gcal", "agenda principal", "google", "14d", "hoje 09:00", ("chip", "ok", "green")),
       ("drive", "pasta Reforma", "google", "na mudança", "ontem", ("chip", "ok", "green")),
       ("slack", "#expansao-demo", "slack", "3d", "ontem 09:00", ("chip", "2 falhas", "yellow")),
       ("jira", "projeto FORNO", "jira", "7d", "hoje 09:00", ("chip", "ok", "green")),
       ("granola", "reuniões", "granola", "7d", "hoje 09:00", ("chip", "ok", "green")),
       ("github", "forno-site-demo", "git_repos", "na mudança", "hoje 09:00", ("chip", "ok", "green"))]


@reg("cfg-visao", "G01", H=880)
def cfg_visao(s, fx, fy):
    H = 880
    with screen(s, "cfg-visao", "G01", fx, fy, H):
        x, y, w = settings(s, "cfg-visao", fx, fy, H, "Visão geral", "o que está ligado, o que falta e onde mudar")
        cw = (w - GAP) / 2
        cards = [("Você", "Você (demo) · Sócio-padeiro · 2 turnos", None), ("Agente", "Claude Code · leitura e retransmissão", None),
                 ("Memória", "modo embed · local", "hindsight"), ("Fontes", "7 fontes · 1 com aviso · tipos vêm das extensões", None),
                 ("Portas", "5 disponíveis · 3 ligadas", None), ("Extensões", "12 de 12 oficiais ligadas · 1 local", None),
                 ("Configuração guiada", "refazer qualquer passo do wizard", None), ("Privacidade", "o que sai, para onde e por quê", None)]
        for i, (t_, sub, ext) in enumerate(cards):
            bx, by = x + (i % 2) * (cw + GAP), y + (i // 2) * 100
            if ext:
                xzone(s, bx, by, cw, 84, ext)
            else:
                s.rect(bx, by, cw, 84, stroke=EDGE, bg=WHITE)
            s.t(bx + 14, by + 14, t_, 13, INK)
            s.t(bx + 14, by + 40, sub, 11, TXT2)
        mk(s, x + cw * 2 + GAP + 12, y + 330, 1)
        mk(s, x + cw * 2 + GAP + 12, y + 230, 2)


@reg("cfg-saude", "G02", H=900)
def cfg_saude(s, fx, fy):
    H = 900
    with screen(s, "cfg-saude", "G02", fx, fy, H):
        x, y, w = settings(s, "cfg-saude", fx, fy, H, "Saúde", "uma linha por checagem, com o botão que conserta",
                           [("Corrigir tudo o que é seguro", True), "Pacote de suporte"])
        y = banner_strip(s, x, y, w, "Garantias suspensas: a extensão local meu-painel tem acesso total.", "red", "Ver")
        mk(s, x - 14, y - 27, 5)
        czone(s, x, y + 6, w, 220, "CORE · checagens")
        mk(s, x - 14, y + 30, 1)
        rows_ = [("green", "Instância e banco", "íntegro · 1.204 eventos · disco 62% livre", None),
                 ("green", "Agente Claude Code", "registro em dia · login válido", None),
                 ("green", "Rotina diária", "rodou hoje 09:00 · 6 itens", None),
                 ("green", "Serviço de login", "launchd (macOS) · systemd (Linux, WSL2)", None),
                 ("yellow", "Backup", "último há 9 dias", "Fazer backup agora")]
        yy = y + 20
        for k, t_, d_, f_ in rows_:
            dot(s, x + 14, yy + 10, k)
            s.t(x + 30, yy + 4, t_, 12, INK)
            s.t(x + 200, yy + 5, d_, 11, MUTE)
            if f_:
                btn(s, x + w - 12, yy, f_, anchor="r", h=24, size=11)
            rule(s, x + 10, x + w - 10, yy + 32)
            yy += 40
        y += 246
        for ext, t_, d_, k, f_ in [("hindsight", "Memória Hindsight", "servidor no ar · bancos ok · LM Studio com bge-m3", "green", "Reparar"),
                                   ("slack", "Fonte Slack #expansao-demo", "2 leituras seguidas com erro", "yellow", "Abrir Fontes"),
                                   ("google", "Ferramentas Google do agente", "agenda, Drive e Docs disponíveis", "green", None)]:
            xzone(s, x, y, w, 40, ext, "health check")
            dot(s, x + 14, y + 16, k)
            s.t(x + 30, y + 10, t_, 12, INK)
            s.t(x + 260, y + 11, d_, 11, MUTE)
            if f_:
                btn(s, x + w - 12, y + 6, f_, anchor="r", h=24, size=11)
            y += 54
        mk(s, x - 14, y - 130, 2)
        yb = box(s, x, y + 6, w, 150, "Extensões")
        mk(s, x - 14, y + 26, 3)
        yy = yb
        for k, t_, f_ in [("green", "12 oficiais carregadas", None),
                          ("red", "Diário do forno foi desligada: lista de removidas do catálogo (pedia rede sem declarar)", "Detalhes"),
                          ("red", "meu-painel (local) não religou após a atualização 3.0.1", "Tentar de novo")]:
            dot(s, x + 14, yy + 6, k)
            s.t(x + 30, yy, t_, 12, INK)
            if f_:
                btn(s, x + w - 12, yy - 5, f_, anchor="r", h=24, size=11)
            yy += 34
        mk(s, x - 14, yb + 74, 4)


@reg("cfg-perfil", "G03", H=880)
def cfg_perfil(s, fx, fy):
    H = 880
    with screen(s, "cfg-perfil", "G03", fx, fy, H):
        x, y, w = settings(s, "cfg-perfil", fx, fy, H, "Perfil")
        hw = (w - GAP) / 2
        for i, (l_, v) in enumerate([("Nome", "Você (demo)"), ("Como chamar", "Você"), ("Papel", "Sócio-padeiro"), ("E-mail", "voce@example.com")]):
            field(s, x + (i % 2) * (hw + GAP), y + (i // 2) * 62, hw, l_, v)
        yy = field(s, x, y + 130, w, "Sobre você", "Sócio da Forno & Farinha. Cuida da produção e da expansão para o segundo ponto...", h=90)
        mk(s, x - 14, y + 180, 1)
        buttons(s, x, yy, [("Salvar  Cmd+Enter", True), "Propor a partir de um arquivo"])


@reg("cfg-rotina", "G04", H=900)
def cfg_rotina(s, fx, fy):
    H = 900
    with screen(s, "cfg-rotina", "G04", fx, fy, H):
        x, y, w = settings(s, "cfg-rotina", fx, fy, H, "Rotina", "turnos e Auto-sync", [("Sincronizar agora", True)])
        hw = (w - GAP) / 2
        yb = box(s, x, y, hw, 130, "Turnos")
        rows(s, x + 12, yb - 4, hw - 24, [(None, "seg-sex", "08:00-12:00 · 13:30-17:30"), (None, "sáb", "07:00-11:00")])
        s.t(x + 14, yb + 66, "fuso: do sistema, sempre", 11, MUTE)
        mk(s, x - 14, y + 18, 1)
        yb = box(s, x + hw + GAP, y, hw, 130, "Auto-sync")
        field(s, x + hw + GAP + 14, yb - 4, hw - 28, "Horários", "antes do primeiro turno (07:40) · 13:00")
        s.t(x + hw + GAP + 14, yb + 56, "recupera uma vez se a máquina dormiu", 11, MUTE)
        y += 150
        yb = box(s, x, y, w, 330, "Última rodada · hoje 07:40")
        mk(s, x - 14, y + 18, 2)
        steps_ = [("1 serviços", "Core", "ok", ""), ("2 repositórios", "git_repos", "ok", "3 repos"),
                  ("3 agente (restrito)", "Core", "ok", "6 originais · leu 5 de 6 fontes"),
                  ("   rotinas de extensão", "google -> opportunities -> opportunity_drive", "ok", "ordem do grafo"),
                  ("4 foco", "focus", "ok", "2 blocos a remover, para você"), ("5 memória", "hindsight", "ok", "12 docs"),
                  ("6 exportações", "Core", "ok", "1 goal"), ("7 backup", "Core", "wait", "no domingo"), ("8 brief", "Core", "ok", ""),
                  ("9 atualização", "Core", "ok", "3.0.1 disponível · lista de removidas lida")]
        yy = yb
        for t_, owner, st, r_ in steps_:
            steps(s, x + 14, yy, [(st, t_)])
            ext = owner != "Core"
            if ext:
                xchip(s, x + 260, yy, owner)
            else:
                chip(s, x + 260, yy, "Core", "blue")
            if r_:
                s.t(x + w - 14, yy + 2, r_, 11, MUTE, anchor="r")
            yy += 29
        mk(s, x - 14, y + 74, 3)


@reg("cfg-agentes", "G05", H=880)
def cfg_agentes(s, fx, fy):
    H = 880
    with screen(s, "cfg-agentes", "G05", fx, fy, H):
        x, y, w = settings(s, "cfg-agentes", fx, fy, H, "Agentes")
        y = table(s, x, y, [("Agente", 160), ("Detectado", 100), ("Estado", 210), ("Escopos", 180), ("Auto-sync", w - 650)], [
            [("bold", "Claude Code"), "sim", "conectado · testado hoje", "leitura, retransmissão", ("chip", "pode rodar", "green")],
            [("bold", "Codex"), "sim", "-", "-", ""], [("bold", "Cursor"), "não", "-", "-", ""],
            [("bold", "Hermes"), "sim", "-", "-", ""], ["Outro agente", "", "", "", ""]])
        mk(s, x - 14, fy + 140, 1)
        yb = box(s, x, y + 20, w, 210, "Conectando Codex")
        mk(s, x - 14, y + 40, 2)
        yy = steps(s, x + 14, yb, [("ok", "Criar token (leitura + retransmissão)"), ("ok", "Registrar o MCP na config do agente", "bloco marcado"),
                                   ("ok", "Disponibilizar a CLI e instalar a skill do Brain"), ("run", "Instalar o hook de recall"),
                                   ("wait", "Testar agora pelo agente")], w=w - 40)
        buttons(s, x + 14, yy + 2, ["Escrita: desligada", "Pasta de config própria"])
        xzone(s, x, y + 250, w, 50, "hindsight", "capability")
        s.tm(x + 14, y + 275, "O hook de recall vem do contrato de memória (Core) e usa o provedor ativo.", 12, INK)
        mk(s, x - 14, y + 275, 3)


@reg("cfg-memoria", "G06", H=900)
def cfg_memoria(s, fx, fy):
    H = 900
    with screen(s, "cfg-memoria", "G06", fx, fy, H):
        x, y, w = settings(s, "cfg-memoria", fx, fy, H, "Memória", "a tela inteira vem da extensão hindsight")
        xzone(s, x, y, w, 448, "hindsight", "tela inteira")
        x += 12
        w -= 24
        y += 14
        s.t(x, y, "MODO", 10, MUTE)
        mk(s, x - 26, y + 20, 1)
        mw = (w - 24) / 3
        for i, (t_, d_, on) in enumerate([("Nenhum", "nada sai · /ask usa busca", False), ("Embed", "nada sai com embeddings locais", True),
                                          ("Completo", "texto vai ao LLM com sua chave · ok digitado", False)]):
            bx = x + i * (mw + 12)
            s.rect(bx, y + 18, mw, 62, stroke=DARK if on else EDGE, bg=WHITE, sw=2 if on else 1)
            s.t(bx + 12, y + 28, t_ + ("  (atual)" if on else ""), 13, INK)
            s.t(bx + 12, y + 52, d_, 11, MUTE)
        y += 100
        s.t(x, y, "PROVEDORES POR SLOT", 10, MUTE)
        mk(s, x - 26, y + 20, 2)
        y = table(s, x, y + 18, [("Slot", 140), ("Provedor", 150), ("Modelo", 130), ("Onde", 160), ("Chave", w - 700), ("", 120)], [
            ["Embeddings", "LM Studio", "bge-m3", "nesta máquina", "-", ("btn", "testar")],
            ["LLM", "-", "-", "-", "ausente", ""], ["Reranker", "rrf", "-", "nesta máquina", "-", ""]], rh=34)
        y += 18
        hw = (w - GAP) / 2
        yb = box(s, x, y, hw, 150, "Bancos")
        rows(s, x + 12, yb - 4, hw - 24, [(None, "memória · 412 docs · sync há 2 h", "0 pendentes"), (None, "conhecimento · 38 docs", "")])
        buttons(s, x + 14, yb + 70, ["Sincronizar agora", "Reconstruir..."])
        mk(s, x - 26, y + 20, 3)
        yb = box(s, x + hw + GAP, y, hw, 150, "Servidor")
        s.t(x + hw + GAP + 14, yb, "Hindsight 1.3.0 · OrbStack (macOS) / Docker (Linux, WSL2)", 11, TXT2)
        buttons(s, x + hw + GAP + 14, yb + 70, ["Reparar", "Atualizar"])
        mk(s, x + w + 26, y + 20, 4)


@reg("cfg-fontes", "G07", H=880)
def cfg_fontes(s, fx, fy):
    H = 880
    with screen(s, "cfg-fontes", "G07", fx, fy, H):
        x, y, w = settings(s, "cfg-fontes", fx, fy, H, "Fontes", "só o que está aqui é lido", [("Nova fonte  n", True)])
        czone(s, x, y, w, 300, "CORE · framework de Fontes")
        y2 = table(s, x + 10, y + 14, [("Tipo", 100), ("Fonte", 190), ("Janela", 110), ("Última leitura", 130), ("Estado", 120), ("Vem de", w - 670)],
                   [[("x", k), key, win, last, st, ("x", ext)] for k, key, ext, win, last, st in SRC], rh=34)
        mk(s, x - 14, y + 30, 1)
        s.t(x, y2 + 30, "primeira leitura: 7 dias, no máximo 14, com 2 h de sobreposição · drive-doc e github: leitura na mudança", 11, MUTE)
        mk(s, x - 14, y2 + 36, 2)
        yb = box(s, x, y2 + 60, w, 90, "Nova fonte: tipos disponíveis")
        cx = x + 14
        for k in ["gmail", "gcal", "drive", "drive-doc", "slack", "jira", "granola", "github"]:
            cx += xchip(s, cx, yb, k)["width"] + 6
        s.t(x + 14, yb + 30, "os tipos são os das extensões de fonte ligadas", 11, MUTE)
        mk(s, x - 14, y2 + 80, 3)


@reg("cfg-repos", "G08", H=880)
def cfg_repos(s, fx, fy):
    H = 880
    with screen(s, "cfg-repos", "G08", fx, fy, H):
        x, y, w = settings(s, "cfg-repos", fx, fy, H, "Repositórios", "só fetch", [("Adicionar repositório  n", True)])
        xzone(s, x, y, w, 150, "git_repos", "seção inteira")
        table(s, x + 10, y + 14, [("Repositório", 180), ("Caminho", w - 470), ("Ramo padrão", 120), ("Último fetch", 150)],
              [["forno-site-demo", "~/code/forno-site-demo  (Windows: pasta do Linux no WSL2)", "main", "hoje 07:40"]])
        para(s, x + 12, y + 90, "precisa ser um clone ou worktree Git real; nunca a pasta pessoal, a raiz ou a pasta de dados do Brain", 120, 11, MUTE)
        mk(s, x - 14, y + 40, 1)


@reg("cfg-conexoes", "G09", H=880)
def cfg_conexoes(s, fx, fy):
    H = 880
    with screen(s, "cfg-conexoes", "G09", fx, fy, H):
        x, y, w = settings(s, "cfg-conexoes", fx, fy, H, "Conexões")
        xzone(s, x, y, w, 270, "google")
        s.t(x + 14, y + 14, "Google, pelo seu agente", 13, INK)
        para(s, x + 14, y + 40, "O Brain não guarda login, token nem chave do Google. Cada leitura e escrita vai pelo conector Google do seu agente.", 120, 12, TXT2)
        table(s, x + 14, y + 84, [("Ferramentas", 160), ("Na última sondagem", 180), ("Usadas por", w - 368)], [
            ["Gmail", "sim", "fonte gmail"], ["Agenda", "sim", "fonte gcal, porta Foco"], ["Drive", "sim", "fonte drive, destino de exportação, pastas"]], rh=30)
        btn(s, x + 14, y + 222, "Sondar de novo")
        mk(s, x - 14, y + 30, 1)
        yb = box(s, x, y + 294, w, 80, "GitHub")
        dot(s, x + 14, yb + 4, "green")
        s.t(x + 30, yb - 2, "conectado pelo app Brain · só issues deste repositório · para Sugestões", 12, INK)
        mk(s, x - 14, y + 314, 2)
        lzone(s, x, y + 400, w, 64, "team_hub")
        s.t(x + 14, y + 414, "Hub do time", 13, INK)
        s.t(x + 14, y + 438, "extensão futura: conecta a um servidor de time", 11, MUTE)


@reg("cfg-portas", "G10", H=880)
def cfg_portas(s, fx, fy):
    H = 880
    with screen(s, "cfg-portas", "G10", fx, fy, H):
        x, y, w = settings(s, "cfg-portas", fx, fy, H, "Portas", "escritas estreitas para fora; todas começam desligadas")
        y = table(s, x, y, [("Porta", 170), ("O que faz", 220), ("Aprovação", 180), ("Estado", 60), ("Vem de", w - 630)], [
            [("bold", "Backup"), "copia o Brain para a pasta de backup", "nenhuma (local)", ("toggle", True), ("chip", "Core", "blue")],
            [("bold", "Sugestões"), "abre issues no GitHub do Brain", "texto exato", ("toggle", True), ("chip", "Core", "blue")],
            [("bold", "Exportar para o Drive"), "grava relatórios no Drive", "payload exato", ("toggle", False), ("x", "google")],
            [("bold", "Foco na agenda"), "cria blocos na sua agenda", "plano exato", ("toggle", False), ("x", "focus")],
            [("bold", "Pastas de oportunidade"), "mantém pastas e one-pagers", "ao ligar; fechar item a item", ("toggle", True), ("x", "opportunity_drive")]],
            rh=40)
        mk(s, x - 14, fy + 160, 1)
        xzone(s, x, y + 24, w, 150, "opportunity_drive", "porta")
        s.t(x + 14, y + 38, "Pastas de oportunidade · ligar", 13, INK)
        field(s, x + 14, y + 62, w - 28, "Pasta raiz no Drive", "link da pasta Forno & Farinha › Oportunidades")
        s.t(x + 14, y + 128, "Ao ligar, o agente cria e sincroniza sozinho. Fechar e renomear continuam pedindo você.", 11, TXT2)
        mk(s, x - 14, y + 50, 2)


@reg("cfg-privacidade", "G11", H=880)
def cfg_privacidade(s, fx, fy):
    H = 880
    with screen(s, "cfg-privacidade", "G11", fx, fy, H):
        x, y, w = settings(s, "cfg-privacidade", fx, fy, H, "Privacidade", "tudo o que pode sair desta máquina")
        y = banner_strip(s, x, y, w, "Garantias suspensas: a extensão local meu-painel tem acesso total ao processo.", "red")
        mk(s, x - 14, y - 27, 4)
        y = table(s, x, y, [("Destino", 170), ("O que vai", 230), ("Sai?", 70), ("30 dias", 70), ("Liberado por", 150), ("Vem de", w - 690)], [
            ["Memória Hindsight", "texto do vault, p/ indexar", "não", "214", "sempre local", ("x", "hindsight")],
            ["GitHub", "sugestões, sem dado seu", "sim", "2", "porta Sugestões", ("chip", "Core", "blue")],
            ["Atualizações", "versão e lista de removidas", "sim", "30", "sempre", ("chip", "Core", "blue")],
            ["Google, pelo agente", "foco, relatórios, pastas", "sim", "3", "portas", ("x", "google")],
            ["Seu agente", "o que ele ler para trabalhar", "sim", "-", "você escolheu", ("chip", "Core", "blue")],
            ["api.precos-demo", "nomes de insumos", "sim", "0", "ok digitado", ("x", "cardapio_custos")]], rh=36)
        mk(s, x - 14, fy + 190, 1)
        hw = (w - GAP) / 2
        yb = box(s, x, y + 20, hw, 100, "Consentimentos")
        s.t(x + 14, yb, "Memória · modo embed · local", 12, INK)
        mk(s, x - 14, y + 40, 2)
        yb = box(s, x + hw + GAP, y + 20, hw, 100, "Extensões e rede")
        para(s, x + hw + GAP + 14, yb - 4, "Sem rede por padrão. Só hosts https declarados, depois do seu ok, pelo Outbound.", 56, 11, TXT2)
        mk(s, x + w + 12, y + 40, 3)


@reg("cfg-backup", "G12", H=880)
def cfg_backup(s, fx, fy):
    H = 880
    with screen(s, "cfg-backup", "G12", fx, fy, H):
        x, y, w = settings(s, "cfg-backup", fx, fy, H, "Backup", "semanal e sob demanda", [("Fazer backup agora", True)])
        y = field(s, x, y, w, "Pasta de backup", "<pasta de dados do Brain>/backups",
                  "Dica: aponte para uma pasta do Google Drive para desktop e o Google sobe cada cópia, sem credenciais")
        mk(s, x - 14, y - 40, 1)
        hw = (w - GAP) / 2
        field(s, x, y, hw, "Frequência", "semanal, domingo")
        field(s, x + hw + GAP, y, hw, "Manter", "as 8 mais novas")
        y = table(s, x, y + 70, [("Backup", 300), ("Tamanho", 120), ("Verificado", 120), ("", w - 540)], [
            ["brain-backup-2026-12-06", "48 MB", "sim", ("btn", "Restaurar...")], ["brain-backup-2026-11-29", "47 MB", "sim", ("btn", "Restaurar...")]])
        s.t(x, y + 14, "dados de extensões (oficiais, declarativas e locais) entram no mesmo backup", 11, MUTE)
        mk(s, x - 14, y + 20, 2)


@reg("cfg-atualizacao", "G13", H=880)
def cfg_atualizacao(s, fx, fy):
    H = 880
    with screen(s, "cfg-atualizacao", "G13", fx, fy, H):
        x, y, w = settings(s, "cfg-atualizacao", fx, fy, H, "Atualização", "3.0.0 -> 3.0.1", [("Atualizar agora", True)])
        hw = (w - GAP) / 2
        yb = box(s, x, y, hw + 60, 300, "3.0.0 -> 3.0.1")
        yy = steps(s, x + 14, yb, [("ok", "Baixar e verificar o checksum"), ("ok", "Salvar o estado das extensões locais"),
                                   ("ok", "Pré-checar extensões locais", "meu-painel: falhou"), ("ok", "Backup e migrações do Core"),
                                   ("run", "Subir só o Core e checar saúde"), ("wait", "Religar extensões, uma a uma"), ("wait", "Pronto")])
        s.t(x + 14, yy + 6, "a volta automática julga só o Core", 11, MUTE)
        mk(s, x - 14, y + 18, 1)
        mk(s, x + hw + 74, yy + 10, 2)
        rx = x + hw + 60 + GAP
        yb = box(s, rx, y, w - hw - 60 - GAP, 160, "Novidades")
        para(s, rx + 14, yb, "3.0.1 · O Foco agora respeita intervalos de almoço.", 40, 12, INK)
        para(s, rx + 14, yb + 44, "3.0.0 · Extensões: ligue só o que você usa.", 40, 12, INK)
        mk(s, rx + w - hw - 60 - GAP + 12, y + 18, 3)


@reg("cfg-sugestoes", "G14", H=880)
def cfg_sugestoes(s, fx, fy):
    H = 880
    with screen(s, "cfg-sugestoes", "G14", fx, fy, H):
        x, y, w = settings(s, "cfg-sugestoes", fx, fy, H, "Sugestões", "vai para o GitHub público do Brain", [("Nova sugestão  n", True)])
        y = field(s, x, y, 300, "Tipo", "Sugestão")
        y = field(s, x, y, w, "Título", "[Sugestão] Foco respeitar intervalos de almoço")
        y = field(s, x, y, w, "Texto", "Quando o turno tem pausa, o plano de foco coloca bloco no meio dela...", h=90)
        y = banner_strip(s, x, y, w, "Guarda de texto público: linha 3 contém um e-mail.", "red")
        mk(s, x - 14, y - 27, 1)
        buttons(s, x, y, [("Aprovar texto exato e enviar", True), "Salvar rascunho"])
        mk(s, x + 420, y + 14, 2)


@reg("cfg-aparencia", "G15", H=880)
def cfg_aparencia(s, fx, fy):
    H = 880
    with screen(s, "cfg-aparencia", "G15", fx, fy, H):
        x, y, w = settings(s, "cfg-aparencia", fx, fy, H, "Aparência")
        cw = (w - 2 * GAP) / 3
        for i, (t_, bg, on) in enumerate([("Claro", WHITE, False), ("Escuro", "#151922", False), ("Automático (atual)", SOFT, True)]):
            bx = x + i * (cw + GAP)
            s.rect(bx, y, cw, 140, stroke=DARK if on else EDGE, bg=WHITE, sw=2 if on else 1)
            s.t(bx + 12, y + 12, t_, 13, INK)
            s.rect(bx + 12, y + 40, cw - 24, 84, stroke=LINE, bg=bg)
        s.t(x, y + 160, "extensões usam os mesmos tokens; não podem trazer CSS (R1, R10)", 11, MUTE)
        mk(s, x - 14, y + 166, 1)
        yb = box(s, x, y + 200, w, 90, "App")
        s.t(x + 14, yb, "Instalado como app no Chrome · janela própria", 12, INK)
        btn(s, x + w - 14, yb - 6, "Instalar como app...", anchor="r", h=24, size=11)
        mk(s, x - 14, y + 220, 2)


@reg("cfg-instancia", "G16", H=880)
def cfg_instancia(s, fx, fy):
    H = 880
    with screen(s, "cfg-instancia", "G16", fx, fy, H):
        x, y, w = settings(s, "cfg-instancia", fx, fy, H, "Instância")
        yb = box(s, x, y, w, 110, "Esta instalação")
        s.t(x + 14, yb, "Brain 3.0.0 · macOS 15 arm64  |  Windows 11 + WSL2  |  Ubuntu 24.04", 12, INK)
        btn(s, x + 14, yb + 30, "Pacote de suporte")
        mk(s, x - 14, y + 18, 1)
        xzone(s, x, y + 130, w, 100, "brain2_import")
        s.t(x + 14, y + 144, "Brain 2", 13, INK)
        s.t(x + 14, y + 168, "Trocado em seg 30/11. A pasta do Brain 2 está intacta.", 12, TXT2)
        btn(s, x + 14, y + 192, "Voltar para o Brain 2...")
        mk(s, x - 14, y + 160, 2)
        yb = box(s, x, y + 254, w, 130, "Desinstalar")
        para(s, x + 14, yb, "Remove serviço, ícone, CLI, versões e registros nos agentes, perguntando cada um. Mantém seus dados, a menos que "
             "você marque apagar meus dados e digite o nome da pasta.", 120, 12, TXT2)
        btn(s, x + 14, yb + 50, "Desinstalar...", danger=True)
        mk(s, x - 14, y + 274, 3)
