"""I: the setup wizard (Configuração) and the Brain 2 import. K: states, and the team hub (after 3.0)."""
from __future__ import annotations

from lib import *  # noqa: F401,F403
from lib import EXT_BG  # noqa: F401

H_W = 880


@reg("wz-inicio", "I01", H=H_W)
def wz_inicio(s, fx, fy):
    with screen(s, "wz-inicio", "I01", fx, fy, H_W):
        x, y, w = wizard(s, "wz-inicio", fx, fy, H_W, "wz-inicio", "Bem-vindo ao Brain", "Seu segundo cérebro para o trabalho. Fica nesta máquina.")
        cw = (w - 2 * GAP) / 3
        for i, (t_, d_, b_, ext) in enumerate([("Começar do zero", "perfil, agente, o que usar, fontes", "Começar", None),
                                               ("Importar do Brain 2", "traz tudo, com relatório de conferência; o Brain 2 fica intacto", "Importar", "brain2_import"),
                                               ("Ver a demo", "a padaria Forno & Farinha, para conhecer", "Abrir demo", None)]):
            bx = x + i * (cw + GAP)
            if ext:
                xzone(s, bx, y + 10, cw, 180, ext)
            else:
                s.rect(bx, y + 10, cw, 180, stroke=EDGE, bg=WHITE)
            s.t(bx + 14, y + 26, t_, 14, INK)
            para(s, bx + 14, y + 56, d_, int((cw - 28) / 6.6), 12, TXT2)
            btn(s, bx + 14, y + 140, b_, primary=(i == 0))
            mk(s, bx + cw / 2, y + 210, i + 1)


@reg("wz-voce", "I02", H=H_W)
def wz_voce(s, fx, fy):
    with screen(s, "wz-voce", "I02", fx, fy, H_W):
        x, y, w = wizard(s, "wz-voce", fx, fy, H_W, "wz-voce", "Você e sua rotina")
        hw = (w - GAP) / 2
        for i, (l_, v) in enumerate([("Nome", "Você (demo)"), ("Como chamar", "Você"), ("Papel", "Sócio-padeiro"), ("E-mail", "voce@example.com")]):
            field(s, x + (i % 2) * (hw + GAP), y + (i // 2) * 62, hw, l_, v)
        yb = box(s, x, y + 140, w, 130, "Turnos")
        rows(s, x + 12, yb - 4, w - 24, [(None, "seg-sex", "08:00-12:00   13:30-17:30   +"), (None, "sáb", "07:00-11:00")])
        mk(s, x - 14, y + 160, 1)


@reg("wz-sobre", "I03", H=H_W)
def wz_sobre(s, fx, fy):
    with screen(s, "wz-sobre", "I03", fx, fy, H_W):
        x, y, w = wizard(s, "wz-sobre", fx, fy, H_W, "wz-sobre", "Sobre você")
        y = field(s, x, y, w, "Conte do seu trabalho", "o que você faz, com quem, o que importa agora...", placeholder=True, h=110)
        s.rect(x, y, w, 70, stroke=EDGE, bg=SOFT, dashed=True)
        s.tm(x + w / 2, y + 35, "ou solte um arquivo aqui (CV, descrição de cargo, documento de onboarding)", 12, TXT2, anchor="c")
        mk(s, x - 14, y + 35, 1)
        s.t(x, y + 90, "pular cria uma tarefa visível: Completar seu perfil", 11, MUTE)
        mk(s, x - 14, y + 96, 2)


@reg("wz-agente", "I04", H=H_W)
def wz_agente(s, fx, fy):
    with screen(s, "wz-agente", "I04", fx, fy, H_W):
        x, y, w = wizard(s, "wz-agente", fx, fy, H_W, "wz-agente", "Seu agente", "detectar destaca; quem escolhe é você")
        cw = (w - GAP) / 2
        for i, (a, d_) in enumerate([("Claude Code", "detectado"), ("Codex", "detectado"), ("Cursor", "não encontrado"), ("Hermes", "detectado")]):
            bx, by = x + (i % 2) * (cw + GAP), y + (i // 2) * 76
            s.rect(bx, by, cw, 62, stroke=DARK if i == 0 else EDGE, bg=WHITE, sw=2 if i == 0 else 1)
            s.t(bx + 14, by + 12, a, 13, INK)
            s.t(bx + 14, by + 36, d_, 11, MUTE)
        steps(s, x, y + 170, [("ok", "Criar token"), ("ok", "Registrar o Brain no agente"), ("run", "Testar agora")])
        s.t(x, y + 270, "sem agente, o Brain funciona; o processamento de documentos espera", 11, MUTE)
        mk(s, x - 14, y + 276, 1)


@reg("wz-extensoes", "I05", H=960)
def wz_extensoes(s, fx, fy):
    H = 960
    with screen(s, "wz-extensoes", "I05", fx, fy, H):
        x, y, w = wizard(s, "wz-extensoes", fx, fy, H, "wz-extensoes", "O que você quer usar?",
                         "Dá para mudar a qualquer momento em Configurações › Extensões.")
        pre = {"hindsight", "google", "slack", "jira", "granola"}
        cats = ["Memória", "Fontes", "Portfólio", "Agenda", "Relatórios"]
        mk(s, x - 14, y + 6, 1)
        for cat in cats:
            s.t(x, y, cat.upper(), 10, MUTE)
            y += 18
            for k in [k for k in META["order"] if EXT[k]["cat"] == cat]:
                e = EXT[k]
                s.check(x, y + 4, on=k in pre)
                s.t(x + 26, y + 2, e["t"], 12, INK)
                one = e["one"]
                avail = w - 26 - s.tw(e["t"], 12) - 20 - (120 if k in pre else 0)
                while s.tw(one, 10) > avail and len(one) > 8:
                    one = one[:-4].rstrip() + "..."
                s.t(x + 26 + s.tw(e["t"], 12) + 10, y + 4, one, 10, MUTE)
                if k in pre:
                    s.t(x + w, y + 4, "sugerida", 10, CORE_C, anchor="r")
                if e.get("requires"):
                    s.t(x + 26, y + 20, "precisa de " + " e ".join(e["requires"]) + " (marca junto)", 10, EXT_C)
                    y += 14
                y += 30
            y += 4
        s.t(x, y + 4, "a importação do Brain 2 aparece só no caminho Importar do Brain 2", 11, MUTE)
        mk(s, x - 14, y + 10, 2)


@reg("wz-conectores", "I06", H=H_W)
def wz_conectores(s, fx, fy):
    with screen(s, "wz-conectores", "I06", fx, fy, H_W):
        x, y, w = wizard(s, "wz-conectores", fx, fy, H_W, "wz-conectores", "Conectores e fontes", "o que o agente pode ler")
        for k, key, ext in [("gmail", "caixa principal", "google"), ("gcal", "agenda principal", "google"), ("drive", "pasta Reforma", "google"),
                            ("slack", "#expansao-demo", "slack"), ("jira", "projeto FORNO", "jira"), ("granola", "reuniões", "granola"),
                            ("github", "forno-site-demo", "git_repos")]:
            s.check(x, y + 6, on=True)
            xchip(s, x + 28, y + 4, k)
            s.t(x + 120, y + 6, key, 12, INK)
            s.t(x + w, y + 7, "vem de " + ext, 10, EXT_C, anchor="r")
            rule(s, x, x + w, y + 32)
            y += 38
        s.t(x, y + 6, "a lista depende do passo anterior · só o que está listado é lido", 11, MUTE)
        mk(s, x - 14, y + 12, 1)


@reg("wz-memoria", "I07", H=H_W)
def wz_memoria(s, fx, fy):
    with screen(s, "wz-memoria", "I07", fx, fy, H_W):
        x, y, w = wizard(s, "wz-memoria", fx, fy, H_W, "wz-memoria", "Memória", "aparece só se você escolheu Hindsight")
        xzone(s, x, y, w, 330, "hindsight", "passo do wizard")
        mw = (w - 24 - 24) / 3
        for i, (t_, d_, on) in enumerate([("Nenhum", "", False), ("Embed", "recomendado · nada sai", True), ("Completo", "pede ok digitado", False)]):
            bx = x + 12 + i * (mw + 12)
            s.rect(bx, y + 16, mw, 60, stroke=DARK if on else EDGE, bg=WHITE, sw=2 if on else 1)
            s.t(bx + 12, y + 26, t_, 13, INK)
            if d_:
                s.t(bx + 12, y + 50, d_, 11, MUTE)
        steps(s, x + 14, y + 100, [("ok", "Detectar o runtime de containers", "OrbStack / Docker"), ("ok", "Instalar o LM Studio headless e o bge-m3", "3,5 GB"),
                                   ("run", "Iniciar o Hindsight", "porta local livre"), ("wait", "Verificar: guardar, buscar e apagar um teste")], w=w - 40)
        s.t(x + 14, y + 230, "a janela de senha do sistema é anunciada antes de aparecer · cada passo tem Reparar", 11, MUTE)
        mk(s, x - 14, y + 120, 1)


@reg("wz-chaves", "I08", H=H_W)
def wz_chaves(s, fx, fy):
    with screen(s, "wz-chaves", "I08", fx, fy, H_W):
        x, y, w = wizard(s, "wz-chaves", fx, fy, H_W, "wz-chaves", "Chaves e portas")
        y = field(s, x, y, w, "Chave do LLM (só no modo completo)", "******** definida", "nunca é mostrada de volta")
        mk(s, x - 14, y - 40, 1)
        yb = box(s, x, y, w, 70, "GitHub")
        s.t(x + 14, yb, "Código: WDJB-MJHT · digite em github.com/login/device", 12, INK)
        y += 86
        xzone(s, x, y, w, 70, "google")
        s.t(x + 14, y + 12, "Conector Google do seu agente", 13, INK)
        s.t(x + 14, y + 38, "Agenda, Drive, Docs e Gmail encontrados · se faltar, mostramos como adicionar no agente", 11, TXT2)
        mk(s, x - 14, y + 30, 2)
        y += 90
        yb = box(s, x, y, w, 150, "Portas")
        for i, (on, t_, ext) in enumerate([(False, "Foco na agenda", "focus"), (False, "Pastas de oportunidade", "opportunity_drive"), (True, "Backup", None)]):
            toggle(s, x + 14, yb + i * 34, on, t_)
            if ext:
                xchip(s, x + w - 14, yb + i * 34, ext, anchor="r")
            else:
                chip(s, x + w - 14, yb + i * 34, "Core", "blue", anchor="r")


@reg("wz-maquina", "I09", H=H_W)
def wz_maquina(s, fx, fy):
    with screen(s, "wz-maquina", "I09", fx, fy, H_W):
        x, y, w = wizard(s, "wz-maquina", fx, fy, H_W, "wz-maquina", "A máquina")
        y = field(s, x, y, w, "Auto-sync", "antes do primeiro turno (07:40) · 13:00")
        toggle(s, x, y + 4, True, "Iniciar o Brain com o sistema")
        y += 44
        y = table(s, x, y, [("", 170), ("macOS", 196), ("Linux", 196), ("Windows (WSL2)", 198)], [
            [("bold", "Serviço de login"), "launchd", "systemd do usuário", "systemd no WSL2"],
            [("bold", "Ícone"), "Aplicativos › Brain", "entrada .desktop", "atalho no Windows"],
            [("bold", "App instalado (PWA)"), "Safari, Chrome, Edge", "Chrome, Chromium, Edge", "Edge, Chrome"],
            [("bold", "Container (memória)"), "OrbStack", "Docker", "Docker no WSL2"]], rh=36)
        s.t(x, y + 12, "mesmo comportamento nos três sistemas; muda só o mecanismo por baixo (N-10)", 11, MUTE)
        mk(s, x - 14, y - 60, 1)


@reg("wz-app", "I10", H=H_W)
def wz_app(s, fx, fy):
    with screen(s, "wz-app", "I10", fx, fy, H_W):
        x, y, w = wizard(s, "wz-app", fx, fy, H_W, "wz-app", "Instalar como app",
                         "Uma janela só do Brain, com ícone próprio. Opcional.")
        hw = (w - GAP) / 2
        s.rect(x, y, hw, 230, stroke=EDGE, bg=WHITE)
        s.t(x + 14, y + 14, "No navegador (hoje)", 12, MUTE)
        s.rect(x + 14, y + 40, hw - 28, 26, stroke=LINE, bg=SOFT)
        s.t(x + 24, y + 46, "abas  ·  barra de endereço  ·  o Brain entre as outras", 11, TXT2)
        s.rect(x + 14, y + 74, hw - 28, 140, stroke=LINE, bg=WHITE)
        s.rect(x + hw + GAP, y, hw, 230, stroke=DARK, bg=WHITE, sw=2)
        s.t(x + hw + GAP + 14, y + 14, "Como app", 12, INK)
        s.rect(x + hw + GAP + 14, y + 40, hw - 28, 26, stroke=LINE, bg=BAR)
        s.t(x + hw + GAP + 24, y + 46, "Brain  ·  janela própria, sem barra de endereço", 11, INK)
        s.rect(x + hw + GAP + 14, y + 74, hw - 28, 140, stroke=LINE, bg=WHITE)
        mk(s, x + w + 12, y + 20, 1)
        y += 250
        yb = box(s, x, y, w, 176, "Seu navegador: Chrome")
        yy = steps(s, x + 14, yb, [("ok", "Brain pronto para instalar", "manifesto e ícone"), ("run", "Clique em Instalar na janela do Chrome"),
                                   ("wait", "Conferir: a janela abre já com você dentro")], w=w - 40)
        btn(s, x + 14, yy + 4, "Instalar o Brain como app", True)
        mk(s, x - 14, y + 18, 2)
        mk(s, x - 14, y + 110, 3)
        y += 196
        para(s, x, y, "Safari: Arquivo › Adicionar ao Dock.  Edge: Apps › Instalar o Brain.  Firefox não instala apps: o ícone Brain basta.",
             120, 11, MUTE)
        s.t(x, y + 26, "pular não cria tarefa · volta em Configurações › Aparência", 11, MUTE)
        mk(s, x - 14, y + 30, 4)


@reg("wz-plan", "I11", H=H_W)
def wz_plan(s, fx, fy):
    with screen(s, "wz-plan", "I10", fx, fy, H_W):
        x, y, w = wizard(s, "wz-plan", fx, fy, H_W, "wz-plan", "Goals e projetos")
        y = field(s, x, y, w, "Objetivos", "Abrir o segundo ponto · Primeiro ponto sem sustos", h=60)
        s.rect(x, y, w, 50, stroke=EDGE, bg=SOFT, dashed=True)
        s.tm(x + w / 2, y + 25, "ou solte planos aqui", 12, TXT2, anchor="c")
        y += 66
        yb = box(s, x, y, w, 180, "Proposta do agente")
        payload(s, x + 14, yb, w - 28, ["+ GOAL-1 Abrir o segundo ponto", "  + PROJ-1 Reforma do novo ponto", "  + PROJ-2 Cardápio do novo ponto",
                                        "+ GOAL-2 Primeiro ponto sem sustos"])
        btn(s, x + 14, yb + 100, "Aprovar árvore", True)
        mk(s, x - 14, y + 18, 1)


@reg("wz-pronto", "I12", H=H_W)
def wz_pronto(s, fx, fy):
    with screen(s, "wz-pronto", "I11", fx, fy, H_W):
        x, y, w = wizard(s, "wz-pronto", fx, fy, H_W, "wz-pronto", "Pronto")
        hw = (w - GAP) / 2
        yb = box(s, x, y, hw, 330, "Ligado")
        for i, k in enumerate(META["order"]):
            check_line(s, x + 14, yb + i * 22)
            s.t(x + 34, yb + i * 22, EXT[k]["t"], 11, INK)
        mk(s, x - 14, y + 18, 1)
        yb = box(s, x + hw + GAP, y, hw, 140, "Pendências")
        s.t(x + hw + GAP + 14, yb, "[ ] Completar seu perfil (tarefa criada)", 12, INK)
        s.t(x + hw + GAP + 14, yb + 26, "[ ] Ligar a porta Foco", 12, INK)
        mk(s, x + w + 12, y + 18, 2)
        yb = box(s, x + hw + GAP, y + 160, hw, 170, "Primeiros passos")
        for i, t_ in enumerate(["1. Solte uma reunião em Documentos", "2. Veja Revisão", "3. Segure Shift"]):
            s.t(x + hw + GAP + 14, yb + i * 26, t_, 12, INK)


# --------------------------------------------------------------------------------------------- import (extension)
@reg("imp-origem", "I13", H=880)
def imp_origem(s, fx, fy):
    H = 880
    with screen(s, "imp-origem", "I12", fx, fy, H):
        x, y, w = settings(s, "imp-origem", fx, fy, H, "Instância", "importar do Brain 2")
        xzone(s, x, y, w, 560, "brain2_import", "tela inteira")
        x += 12
        w -= 24
        y = field(s, x, y + 14, w, "Pasta do Brain 2", "~/brain")
        y = table(s, x, y, [("Parte", 300), ("Vira", w - 300)], [
            ["livro-razão (67 tipos de evento)", "os registros + histórico"], ["planejamento", "objetivos, projetos, entregáveis"],
            ["originais", "copiados (o Brain 2 fica intacto)"], ["config", "perfil, turnos, fontes, memória, portas"]], rh=32)
        mk(s, x - 26, y - 80, 1)
        yb = box(s, x, y + 16, w, 100, "Segredos encontrados")
        s.t(x + 14, yb, "só os nomes: ANTHROPIC_API_KEY, GITHUB_TOKEN", 12, INK)
        buttons(s, x + 14, yb + 28, ["Vou digitar de novo", "Importar criptografados"])
        mk(s, x - 26, y + 36, 2)
        yb = box(s, x, y + 132, w, 84, "Extensões que serão ligadas")
        para(s, x + 14, yb - 4, "processes, opportunities, opportunity_drive, focus, git_repos e as fontes encontradas, porque guardam dados importados", 120, 11, TXT2)
        mk(s, x - 26, y + 152, 3)


@reg("imp-relatorio", "I14", H=880)
def imp_relatorio(s, fx, fy):
    H = 880
    with screen(s, "imp-relatorio", "I13", fx, fy, H):
        x, y, w = settings(s, "imp-relatorio", fx, fy, H, "Instância", "relatório de conferência · nunca sai da máquina")
        xzone(s, x, y, w, 470, "brain2_import", "tela inteira")
        x += 12
        w -= 24
        kw = (w - 24) / 4
        for i, (v, l_) in enumerate([("1.204", "eventos lidos"), ("1.204", "importados"), ("0", "conflitos de código"), ("412", "originais copiados")]):
            kpi(s, x + i * (kw + 8), y + 14, kw, v, l_)
        y = table(s, x, y + 96, [("Conferência", 330), ("Brain 2", 140), ("Brain 3", 220), ("", w - 690)], [
            ["Tarefas abertas (minhas)", "5", "5", ("chip", "ok", "green")], ["Aguardando outros", "3", "3", ("chip", "ok", "green")],
            ["GOAL-1 progresso", "31%", "31%", ("chip", "ok", "green")], ["Oportunidades por estágio", "6", "6", ("chip", "ok", "green")],
            ["Arquivos pulados (grandes demais)", "-", "1 · limite 200 MB", ("chip", "aviso", "yellow")]], rh=34)
        mk(s, x - 26, y - 100, 1)
        buttons(s, x, y + 16, ["Rodar de novo", ("Usar o Brain 3...", True)])
        mk(s, x + 300, y + 30, 2)


@reg("imp-troca", "I15", H=880)
def imp_troca(s, fx, fy):
    H = 880
    with screen(s, "imp-troca", "I14", fx, fy, H):
        x, y, w = settings(s, "imp-troca", fx, fy, H, "Instância", "usar o Brain 3")
        xzone(s, x, y, w, 360, "brain2_import", "job ao vivo")
        yy = steps(s, x + 14, y + 16, [("ok", "Backup local e primeiro backup do Brain 3"), ("ok", "Parar as rotinas e a ponte do Brain 2", "arquivos guardados"),
                                       ("ok", "Re-registrar os agentes", "brain3 -> brain"), ("ok", "Renomear o app para Brain"),
                                       ("run", "Reconstruir a memória", "via hindsight; sem provedor: pulado"),
                                       ("wait", "Registrar a troca no histórico")], w=w - 40)
        mk(s, x - 14, y + 150, 1)
        yb = box(s, x + 12, yy + 10, w - 24, 100, "Voltar depois")
        para(s, x + 26, yb - 4, "Configurações › Instância › Voltar para o Brain 2. O Brain 2 roda na pasta intacta; o que você fez no Brain 3 fica "
             "no Brain 3, com exportação JSONL.", 110, 11, TXT2)


# --------------------------------------------------------------------------------------------- K: states, later
@reg("inst-falha", "K01", H=H_W)
def inst_falha(s, fx, fy):
    with screen(s, "inst-falha", "K01", fx, fy, H_W):
        x, y, w = wizard(s, "inst-falha", fx, fy, H_W, "wz-memoria", "Memória", "um passo falhou")
        y = banner_strip(s, x, y, w, "Não deu para iniciar a memória", "red")
        mk(s, x - 14, y - 27, 1)
        y = steps(s, x, y + 6, [("ok", "Detectar o runtime de containers"), ("err", "Iniciar o runtime", "instalado mas parado")], w=w)
        para(s, x, y + 8, "Causa: o runtime de containers está parado. Abriremos o OrbStack (macOS) ou o Docker (Linux, WSL2) para você.", 110, 12, INK)
        buttons(s, x, y + 50, [("Tentar de novo", True), "Copiar diagnóstico", "Pular memória (vira tarefa)"])
        mk(s, x + 420, y + 64, 2)


@reg("estados", "K02", H=900)
def estados(s, fx, fy):
    H = 900
    with screen(s, "estados", "K02", fx, fy, H):
        x, y, w = app(s, "estados", fx, fy, H, "inicio", "Padrões de estado", "um slot de banner; jobs que nunca travam a tela")
        y = banner_strip(s, x, y, w, "Última sincronização há 3 dias: não consta pode ser falso negativo.", "yellow", "Sincronizar agora")
        mk(s, x - 14, y - 27, 1)
        y = banner_strip(s, x, y, w, "O agente está trabalhando: processando 3 originais...", "blue", "Ver")
        xzone(s, x, y + 10, w, 54, "hindsight", "banner")
        banner_strip(s, x + 10, y + 20, w - 20, "A memória está fora do ar.", "red", "Reparar")
        y += 84
        y = banner_strip(s, x, y, w, "Modo seguro: a extensão local meu-painel deu erro ao iniciar e ficou desligada.", "red", "Ver erro")
        mk(s, x - 14, y - 27, 2)
        hw = (w - GAP) / 2
        yb = box(s, x, y + 10, hw, 170, "Job ao vivo")
        steps(s, x + 14, yb, [("ok", "Passo concluído"), ("run", "Passo em andamento"), ("err", "Passo com erro", "Tentar de novo"), ("wait", "Próximo passo")])
        mk(s, x - 14, y + 30, 3)
        yb = box(s, x + hw + GAP, y + 10, hw, 170, "Estado vazio")
        para(s, x + hw + GAP + 14, yb, "Nenhuma decisão registrada. Decisões chegam das reuniões processadas ou de você: Nova decisão (n).", 60, 12, TXT2)
        mk(s, x + w + 12, y + 30, 4)
        toast(s, x + w - 360, fy + H - 70, 360, "TASK-0011 concluída")


@reg("time", "K03", H=880)
def time_(s, fx, fy):
    H = 880
    with screen(s, "time", "K03", fx, fy, H):
        x, y, w = app(s, "time", fx, fy, H, "inicio", "Time", "extensão futura")
        lzone(s, x, y + 10, w, 320, "team_hub")
        s.tm(x + w / 2, y + 60, "Time · Forno & Farinha Expansão", 16, INK, anchor="c")
        s.tm(x + w / 2, y + 92, "projetos vinculados · o que subiu · o que o time decidiu · fronteira do que nunca sai", 12, TXT2, anchor="c")
        s.rect(x + 100, y + 130, w - 200, 150, stroke=EDGE, bg=WHITE, dashed=True)
        s.tm(x + w / 2, y + 205, "layout dos mockups antigos (direção C) fica como referência", 12, MUTE, anchor="c")
        mk(s, x - 14, y + 40, 1)
