"""B: the daily loop. C: Tarefas and Revisão. All Core screens; extension slots are dashed orange."""
from __future__ import annotations

from lib import *  # noqa: F401,F403
from lib import EXT_BG  # noqa: F401

GOALS = [("Abrir o segundo ponto da Forno & Farinha", 31, "em risco", "yellow", "PROJ-2.2 venceu há 1 dia"),
         ("Primeiro ponto sem sustos", 40, "em dia", "green", "último movimento há 4 dias"),
         ("Parceria com produtores locais", 0, "em dia", "green", "último movimento há 6 dias")]


@reg("inicio", "B01", H=930)
def inicio(s, fx, fy):
    H = 930
    with screen(s, "inicio", "B01", fx, fy, H):
        x, y, w = app(s, "inicio", fx, fy, H, "inicio", "Bom dia, Você (demo)",
                      "sexta, 11 de dezembro · turnos 08:00-12:00 e 13:30-17:30", [("Nota rápida  n", False), "Sincronizar agora"])
        y = banner_strip(s, x, y, w, "Segure Shift para ver os atalhos.", "blue", "Entendi")
        lw = 600
        rx, rw = x + lw + GAP, w - lw - GAP
        # Seu dia (brief)
        yy = box(s, x, y, lw, 150, "Seu dia", "brief de hoje · escrito pelo agente 09:02")
        para(s, x + 14, yy, "3 ações abertas, 1 bloqueada. O cardápio venceu ontem e depende de uma aprovação da Marina-demo. "
             "7 itens esperam uma decisão sua.", 88, 12, INK)
        cw3 = (lw - 28) / 3
        for i, (h_, c_, t_) in enumerate([("HOJE", "TASK-0011", "Orçamentos de exaustão"),
                                          ("AGUARDANDO VOCÊ", "PROP-0001", "Prazo da bancada fria"),
                                          ("ME DEVEM", "TASK-0008", "Orçamento · Caio-demo")]):
            s.t(x + 14 + i * cw3, yy + 44, h_, 10, MUTE)
            code(s, x + 14 + i * cw3, yy + 62, c_)
            s.t(x + 14 + i * cw3, yy + 86, t_, 11, TXT2)
        mk(s, x - 14, y + 14, 1)
        y2 = y + 150 + 24
        # Precisa de você
        s.t(x, y2, "PRECISA DE VOCÊ · 7", 10, MUTE)
        mk(s, x - 14, y2 + 6, 2)
        y2 += 20
        y2 += ritem(s, x, y2, lw, "proposta", "PROP-0001", "Dar prazo à compra da bancada fria",
                    "A reunião de números fixou o ponto na galeria. A compra da bancada fria (TASK-0003, sem prazo) pode "
                    "ganhar prazo ligado à reforma (PROJ-1.3)?", src="SRC-0031", effect="TASK-0003 ganha prazo sugerido",
                    acts=[("Aceitar  a", True), "Rejeitar  x", "Abrir"], open_=True, age="há 2 h") + 8
        y2 += ritem(s, x, y2, lw, "pergunta", "ASK-0001", "Quem é o empreiteiro?", "A vistoria cita o empreiteiro duas vezes.",
                    acts=["Responder  r"]) + 12
        xzone(s, x, y2, lw, 132, "focus · opportunity_drive", "itens de revisão")
        y2 += 10
        y2 += ritem(s, x + 8, y2, lw - 16, "porta · foco", "FOCUS-0001", "Plano de foco da semana · 3 blocos",
                    "1h45 em horários livres dos seus turnos.", "blue", acts=["Ver plano"]) + 4
        ritem(s, x + 8, y2, lw - 16, "porta · drive", "OPP-0003", "Tabela do one-pager diverge do Brain",
              "Alguém editou o Resumo no Doc. Quem vale?", "blue", acts=["Responder"])
        # right column
        kw = (rw - 16) / 3
        for i, (v, l_) in enumerate([(5, "Minhas abertas"), (1, "Atrasadas"), (3, "Me devem")]):
            kpi(s, rx + i * (kw + 8), y, kw, v, l_)
        mk(s, rx + rw + 12, y + 14, 4)
        ry = y + 64 + GAP
        yy = box(s, rx, ry, rw, 152, "Hoje e próximos 7 dias")
        rows(s, rx + 12, yy - 4, rw - 24, [("TASK-0011", "Orçamentos de exaustão", "dom 13/12"),
                                         ("TASK-0007", "Receitas · Marina-demo", "dom 13/12"),
                                         ("TASK-0005", "Fechamento · Sônia-demo", "seg 14/12")], rh=34)
        ry += 152 + 24
        xzone(s, rx, ry, rw, 128, "focus", "bloco no Início")
        s.t(rx + 14, ry + 12, "Foco da semana", 13, INK)
        for i, d in enumerate(["seg", "ter", "qua", "qui", "sex"]):
            bx = rx + 14 + i * (rw - 28) / 5
            s.t(bx + 4, ry + 40, d, 10, MUTE)
            s.rect(bx, ry + 58, (rw - 28) / 5 - 6, 26, stroke=LINE, bg=DARK if i in (1, 2) else "#ced4da")
        s.t(rx + 14, ry + 98, "3 blocos propostos · 1h45 · aguardando aprovação", 11, TXT2)
        mk(s, rx + rw + 12, ry + 14, 5)
        ry += 128 + 20
        yy = box(s, rx, ry, rw, 108, "Conquistas recentes")
        rows(s, rx + 12, yy - 4, rw - 24, [("WIN-0002", "Fechamento de setembro conferido"),
                                         ("WIN-0001", "Manual de rotinas v1 publicado")], rh=30)
        ry += 108 + 14
        s.rect(rx, ry, rw, 44, stroke=EDGE, bg=WHITE)
        s.tm(rx + 14, ry + 22, "O que o agente fez sozinho hoje · 4 ações", 12, INK)
        btn(s, rx + rw - 10, ry + 8, "Ver", anchor="r")
        mk(s, rx + rw + 12, ry + 22, 6)
        ry += 44 + 22
        xzone(s, rx, ry, rw, 46, "reports", "bloco no Início")
        s.tm(rx + 14, ry + 23, "Relatório da semana pronto · sex 11/12", 12, INK)
        btn(s, rx + rw - 10, ry + 9, "Abrir", anchor="r")
        # goals strip
        gy = fy + H - 112
        s.t(x, gy - 22, "OBJETIVOS", 10, MUTE)
        mk(s, x - 14, gy - 16, 3)
        gw = (w - 2 * GAP) / 3
        for i, (t_, p_, h_, k_, why) in enumerate(GOALS):
            gx = x + i * (gw + GAP)
            s.rect(gx, gy, gw, 84, stroke=EDGE, bg=WHITE)
            ring(s, gx + 12, gy + 20, p_)
            tt = t_ if len(t_) < 34 else t_[:31] + "..."
            s.t(gx + 64, gy + 14, tt, 12, INK)
            chip(s, gx + 64, gy + 36, h_, k_)
            s.t(gx + 64, gy + 60, why, 10, MUTE)


@reg("jump", "B02", H=880)
def jump(s, fx, fy):
    H = 880
    with screen(s, "jump", "B02", fx, fy, H):
        x, y, w = app(s, "jump", fx, fy, H, "tarefas", "Tarefas", "o quadro fica atrás, com escurecimento leve")
        scrim(s, fx + SIDE, fy, FW - SIDE, H)
        dx, dw = x + 90, 760
        yy = dialog(s, dx, fy + 90, dw, 560, "Ir para...", "Esc")
        s.field(dx + 20, yy, dw - 40, "orçamento", size=14, h=38)
        mk(s, dx + dw + 14, yy + 18, 1)
        yy += 54
        s.t(dx + 20, yy, "REGISTROS", 10, MUTE)
        yy = rows(s, dx + 20, yy + 16, dw - 40, [("TASK-0008", "Revisar orçamento da reforma da galeria · Caio-demo", "tarefa · aguardando"),
                                                ("TASK-0011", "Pedir três orçamentos de exaustão", "tarefa · fazendo"),
                                                ("SRC-0031", "Reunião de números do ponto novo", "documento")]) + 14
        s.t(dx + 20, yy, "AÇÕES", 10, MUTE)
        mk(s, dx + dw + 14, yy + 6, 2)
        yy = rows(s, dx + 20, yy + 16, dw - 40, [(None, "Nova tarefa...", "Cmd+Enter"), (None, "Perguntar ao Brain: orçamento", "")]) + 22
        xzone(s, dx + 20, yy, dw - 40, 92, "opportunities · reports", "ações no Ir para")
        mk(s, dx + dw + 14, yy + 14, 3)
        rows(s, dx + 32, yy + 12, dw - 64, [(None, "Nova oportunidade...", "Oportunidades"),
                                           (None, "Gerar relatório do projeto PROJ-1...", "Relatórios")])
        s.t(dx + 20, fy + 90 + 560 - 30, "setas escolhem · Enter abre · Cmd+Enter roda a ação · Esc fecha", 11, MUTE)
        mk(s, dx + dw + 14, fy + 90 + 560 - 24, 4)


@reg("atividade", "B03", H=880)
def atividade(s, fx, fy):
    H = 880
    with screen(s, "atividade", "B03", fx, fy, H):
        x, y, w = app(s, "atividade", fx, fy, H, "inicio", "Início", "a gaveta abre por cima, sem tirar você da página")
        scrim(s, fx + SIDE, fy, FW - SIDE, H)
        dw = 420
        dx = fx + FW - dw
        s.rect(dx, fy, dw, H, stroke=DARK, bg=WHITE, sw=2, r=False, customData={"overlay": True})
        s.t(dx + 20, fy + 20, "Atividade", 18, INK)
        s.t(dx + dw - 20, fy + 24, "ao vivo", 11, MUTE, anchor="r")
        mk(s, dx - 16, fy + 30, 1)
        yy = fy + 64

        def entry(yy, t_, who, what, det, undo=False):
            s.t(dx + 20, yy, t_, 11, MUTE)
            s.t(dx + 64, yy, who, 12, INK)
            if undo:
                btn(s, dx + dw - 16, yy - 4, "Desfazer", anchor="r", h=24, size=11)
            s.t(dx + 20, yy + 22, what, 13, INK)
            s.t(dx + 20, yy + 42, det + " · detalhes", 11, MUTE)
            rule(s, dx + 16, dx + dw - 16, yy + 64)
            return yy + 76

        yy = entry(yy, "09:00", "Auto-sync", "Processou 6 itens da caixa de entrada", "2 reuniões, 3 mensagens, 1 documento")
        yy = entry(yy, "09:02", "agente Claude Code", "Abriu PROP-0001", "fonte: SRC-0031 [observado]", True)
        yy = entry(yy, "09:03", "agente Claude Code", "Fechou TASK-0010", "evidência: reunião com transcrição", True)
        xzone(s, dx + 12, yy, dw - 24, 84, "opportunity_drive")
        mk(s, dx - 16, yy + 20, 2)
        entry(yy + 8, "09:04", "Pastas no Drive", "Criou a pasta e o one-pager de OPP-0001", "pelo agente, ferramentas da porta", True)
        yy += 100
        xzone(s, dx + 12, yy, dw - 24, 70, "hindsight")
        s.t(dx + 24, yy + 12, "09:05   Memória Hindsight", 12, INK)
        s.t(dx + 24, yy + 36, "Sincronizou 12 documentos", 13, INK)
        yy += 90
        entry(yy, "09:06", "sistema", "Atualização 3.0.1 disponível", "aplica ao abrir pelo ícone")
        mk(s, dx - 16, yy + 20, 3)


@reg("atalhos", "B04", H=880)
def atalhos(s, fx, fy):
    H = 880
    with screen(s, "atalhos", "B04", fx, fy, H):
        x, y, w = app(s, "atalhos", fx, fy, H, "tarefas", "Tarefas", "Shift pressionado: cada controle mostra sua tecla",
                      [("Nova tarefa", True)])
        kbd(s, x + w - 52, y - 92, "n")
        board(s, x, y, 420, [("A fazer", [("TASK-0003", "Comprar bancada fria", ["d|gray"])]),
                             ("Fazendo", [("TASK-0011", "Orçamentos de exaustão", ["d|gray"])])])
        mk(s, x - 14, y + 20, 1)
        scrim(s, fx + SIDE, fy, FW - SIDE, H)
        dx, dw = x + 150, 680
        yy = dialog(s, dx, fy + 150, dw, 470, "Atalhos desta página", "Esc")
        mk(s, dx + dw + 14, fy + 170, 2)
        s.t(dx + 24, yy, "GLOBAIS", 10, MUTE)
        s.t(dx + dw / 2 + 10, yy, "TAREFAS", 10, MUTE)
        g = [("Cmd+K", "Ir para..."), ("1-7", "áreas"), ("`", "atividade"), ("n", "novo"), ("Cmd+Z", "desfazer"), ("?", "esta cola")]
        t = [("j / k", "próxima / anterior"), ("setas", "coluna"), ("d", "concluir"), ("e", "editar"), ("m", "para mim"), ("Enter", "abrir")]
        for i, (k, l_) in enumerate(g):
            kbd(s, dx + 24, yy + 22 + i * 30, k)
            s.t(dx + 90, yy + 22 + i * 30, l_, 12, INK)
        for i, (k, l_) in enumerate(t):
            kbd(s, dx + dw / 2 + 10, yy + 22 + i * 30, k)
            s.t(dx + dw / 2 + 76, yy + 22 + i * 30, l_, 12, INK)
        xzone(s, dx + dw / 2 + 4, yy + 212, dw / 2 - 24, 40, "focus")
        kbd(s, dx + dw / 2 + 14, yy + 224, "f")
        s.t(dx + dw / 2 + 44, yy + 224, "planejar foco desta tarefa", 12, INK)
        mk(s, dx + dw + 14, yy + 232, 3)


@reg("mobile", "B05", H=844, W_=390)
def mobile(s, fx, fy):
    H, MW = 844, 390
    with screen(s, "mobile", "B05", fx, fy, H, W_=MW):
        s.rect(fx, fy, MW, 56, stroke=SIDE_BG, bg=SIDE_BG, r=False)
        btn(s, fx + 14, fy + 14, "Menu")
        s.t(fx + 90, fy + 18, "Início", 16, INK)
        mk(s, fx + 76, fy + 28, 1)
        y = fy + 74
        ritem(s, fx + 14, y, MW - 28, "proposta", "PROP-0001", "Prazo da bancada fria",
              "A compra pode ganhar prazo ligado à reforma (PROJ-1.3)?", acts=[("Aceitar", True), "Rejeitar"], open_=True)
        mk(s, fx + MW - 20, y + 150, 2)
        y += 160
        kw = (MW - 28 - 16) / 3
        for i, (v, l_) in enumerate([(5, "Abertas"), (1, "Atrasadas"), (3, "Me devem")]):
            kpi(s, fx + 14 + i * (kw + 8), y, kw, v, l_)
        y += 84
        xzone(s, fx + 14, y, MW - 28, 60, "focus")
        s.t(fx + 26, y + 12, "Foco da semana", 13, INK)
        s.t(fx + 26, y + 34, "3 blocos propostos", 11, TXT2)
        y += 80
        s.rect(fx + 14, y, MW - 28, 300, stroke=EDGE, bg=SIDE_BG)
        s.t(fx + 26, y + 12, "GAVETA DO MENU (mesmo registro da barra lateral)", 10, MUTE)
        mk(s, fx + MW - 26, y + 18, 3)
        yy = y + 34
        for k, n, _, nid in [("1", "Início", 0, "inicio"), ("2", "Tarefas", 0, "t"), ("3", "Revisão", 0, "r"),
                             ("4", "Planejamento", 0, "p"), ("5", "Portfólio", 0, "portfolio"), ("6", "Documentos", 0, "d"),
                             ("7", "Pessoas", 0, "pe")]:
            s.t(fx + 30, yy, n, 13, INK)
            if nid == "portfolio":
                s.line([(fx + 20, yy - 2), (fx + 20, yy + 18)], stroke=EXT_C, sw=3)
                s.t(fx + MW - 30, yy + 2, "ext", 10, EXT_C, anchor="r")
            yy += 32


# --------------------------------------------------------------------------------------------- C: Tarefas, Revisão
@reg("tarefas", "C01", H=900)
def tarefas(s, fx, fy):
    H = 900
    with screen(s, "tarefas", "C01", fx, fy, H):
        x, y, w = app(s, "tarefas", fx, fy, H, "tarefas", "Tarefas", "o que você deve, o que te devem e o que você observa",
                      [("Nova tarefa  n", True), "Quadro", "Lista"])
        kw = (w - 5 * 8) / 6
        for i, (v, l_) in enumerate([(5, "Minhas abertas"), (1, "Atrasadas"), (1, "Bloqueadas"), (3, "Me devem"),
                                     (1, "Observando"), (2, "Feitas (14d)")]):
            kpi(s, x + i * (kw + 8), y, kw, v, l_)
        mk(s, x - 14, y + 20, 1)
        y += 80
        b = board(s, x, y, w, [
            ("Depois", [("TASK-0012", "Revisar contrato de aluguel", ["estacionada|gray"])]),
            ("A fazer", [("TASK-0003", "Comprar bancada fria", []), ("TASK-0004", "Agendar degustação", ["ter 23/12 sugerido|violet"])]),
            ("Fazendo", [("TASK-0011", "Orçamentos de exaustão", ["x:Jira FORNO-42"])]),
            ("Bloqueada", [("TASK-0002", "Montar cardápio", ["alta|red"])]),
            ("Feita (14 dias)", [("TASK-0010", "Entrevistar Heitor-demo", ["x:Granola reunião"]), ("TASK-0001", "Enviar projeto", [])]),
        ])
        mk(s, x - 14, y + 60, 2)
        mk(s, x + w * 0.5, b + 14, 3)
        s.t(x + w * 0.5 + 20, b + 6, "chips tracejados laranja = vêm de extensões (Jira, Granola)", 11, EXT_C)
        y = b + 40
        hw = (w - GAP) / 2
        yy = box(s, x, y, hw, 150, "Aguardando outros", "com idade")
        rows(s, x + 12, yy - 4, hw - 24, [("TASK-0005", "Fechamento mensal · Sônia-demo", "há 6 dias"),
                                         ("TASK-0007", "8 receitas · Marina-demo", "há 6 dias"),
                                         ("TASK-0008", "Orçamento · Caio-demo", "1 dia atrasada")])
        yy = box(s, x + hw + GAP, y, hw, 150, "Observando")
        rows(s, x + hw + GAP + 12, yy - 4, hw - 24, [("TASK-0009", "Novo regulamento de exaustão da prefeitura")])


@reg("tarefa", "C02", H=900)
def tarefa(s, fx, fy):
    H = 900
    with screen(s, "tarefa", "C02", fx, fy, H):
        x, y, w = app(s, "tarefa", fx, fy, H, "tarefas", "TASK-0002 · Montar cardápio com precificação",
                      "bloqueada por TASK-0007 · projeto PROJ-2", [("Concluir  d", True), "Editar  e", "Estacionar",
                                                                    ("Descartar", "danger")])
        lw = 600
        rx, rw = x + lw + GAP, w - lw - GAP
        tx = x
        for t_, on, ext in [("Detalhes", True, False), ("Histórico", False, False), ("Fontes", False, False),
                            ("Foco", False, True), ("Jira", False, True)]:
            tw_ = s.tw(t_, 13) + 28
            if ext:
                s.rect(tx + 2, y - 4, tw_ - 4, 28, stroke=EXT_C, bg=EXT_BG, dashed=True)
            s.t(tx + 14, y + 2, t_, 13, INK if on else MUTE)
            if on:
                s.rect(tx, y + 25, tw_, 3, stroke=DARK, bg=DARK, r=False)
            tx += tw_
        rule(s, x, x + lw, y + 28)
        s.t(tx + 10, y + 4, "abas tracejadas = extensões", 11, EXT_C)
        y += 46
        fw2 = (lw - GAP) / 2
        yy = y
        for i, (l_, v) in enumerate([("Lista", "Minhas"), ("Status", "Bloqueada"), ("Prazo", "seg 15/12"),
                                     ("Esforço", "3h"), ("Prioridade", "alta"), ("Projeto / entregável", "PROJ-2 · PROJ-2.2")]):
            field(s, x + (i % 2) * (fw2 + GAP), yy + (i // 2) * 60, fw2, l_, v)
        mk(s, x - 14, y + 20, 1)
        yy += 186
        yy = field(s, x, yy, lw, "Bloqueada por", "TASK-0007 Aprovar as 8 receitas novas · Marina-demo")
        yy = field(s, x, yy, lw, "Notas", "-", h=52) + 8
        yy = box(s, x, yy, lw, 120, "Histórico (dos eventos)")
        mk(s, x - 14, yy - 20, 2)
        s.t(x + 14, yy, "ter 08/12 09:02   agente abriu, a partir de SRC-0031 [observado]", 12, INK)
        s.t(x + 14, yy + 30, "qua 09/12   você mudou o prazo para seg 15/12", 12, INK)
        btn(s, x + lw - 14, yy + 24, "Desfazer", anchor="r", h=24, size=11)
        # right
        yy = box(s, rx, y, rw, 100, "Proveniência")
        prov(s, rx + 14, yy, "observado")
        s.t(rx + 104, yy + 2, "na Reunião de números", 12, INK)
        s.t(rx + 14, yy + 30, "SRC-0031 · reunião · ter 08/12 · abrir no leitor", 11, MUTE)
        mk(s, rx + rw + 12, y + 20, 3)
        ry = y + 120
        xzone(s, rx, ry, rw, 96, "focus", "aba e cartão")
        s.t(rx + 14, ry + 14, "Foco", 13, INK)
        s.t(rx + 14, ry + 38, "Sem bloco planejado.", 12, TXT2)
        btn(s, rx + 14, ry + 60, "Planejar foco  f")
        mk(s, rx + rw + 12, ry + 20, 4)
        ry += 116
        xzone(s, rx, ry, rw, 96, "jira", "sinal forte")
        s.t(rx + 14, ry + 14, "Card no Jira", 13, INK)
        chip(s, rx + 14, ry + 38, "FORNO-57 · Em andamento")
        para(s, rx + 14, ry + 64, "em Concluído, o agente fecha a tarefa com evidência", 46, 11, MUTE)
        ry += 116
        yy = box(s, rx, ry, rw, 70, "Desbloqueia")
        s.t(rx + 14, yy, "nenhuma", 12, MUTE)


@reg("nova-tarefa", "C03", H=880)
def nova_tarefa(s, fx, fy):
    H = 880
    with screen(s, "nova-tarefa", "C03", fx, fy, H):
        x, y, w = app(s, "nova-tarefa", fx, fy, H, "tarefas", "Tarefas", "o diálogo abre com n")
        scrim(s, fx + SIDE, fy, FW - SIDE, H)
        dx, dw = x + 120, 680
        yy = dialog(s, dx, fy + 100, dw, 560, "Nova tarefa", "Esc")
        yy = field(s, dx + 20, yy, dw - 40, "Título", "Pedir orçamento de exaustão para a galeria")
        tw3 = (dw - 40 - 32) / 3
        for i, (l_, v) in enumerate([("Lista", "Minhas"), ("Prazo", "sex  ->  sex 18/12"), ("Esforço", "1h")]):
            field(s, dx + 20 + i * (tw3 + 16), yy, tw3, l_, v)
        yy += 60
        yy = field(s, dx + 20, yy, dw - 40, "Projeto", "PROJ-1 Reforma do novo ponto") + 4
        yy = banner_strip(s, dx + 20, yy, dw - 40, "Parece com uma tarefa aberta", "yellow")
        mk(s, dx + dw + 14, yy - 26, 1)
        yy = rows(s, dx + 20, yy, dw - 40, [("TASK-0011", "Pedir três orçamentos de exaustão", "0,86 de semelhança")]) + 12
        buttons(s, dx + 20, yy, ["É a mesma: abrir TASK-0011", "É outra: criar mesmo assim"])
        mk(s, dx + dw + 14, yy + 14, 2)
        rule(s, dx, dx + dw, fy + 100 + 560 - 56)
        buttons(s, dx + dw - 20, fy + 100 + 560 - 44, ["Cancelar", ("Criar  Cmd+Enter", True)], anchor="r")


@reg("revisao", "C04", H=980)
def revisao(s, fx, fy):
    H = 980
    with screen(s, "revisao", "C04", fx, fy, H):
        x, y, w = app(s, "revisao", fx, fy, H, "revisao", "Revisão", "7 itens esperam uma decisão sua",
                      ["Aceitar selecionadas (2)"])
        cx = x
        for t_, k in [("Todas 7", "blue"), ("Propostas 2", "gray"), ("Perguntas 2", "gray"), ("Duplicadas 1", "gray")]:
            cx += chip(s, cx, y, t_, k, size=12, h=24)["width"] + 6
        for t_ in ["Foco 1", "Drive 1", "Portfólio 1"]:
            cx += xchip(s, cx, y + 2, t_)["width"] + 6
        mk(s, cx + 14, y + 12, 1)
        y += 40
        y += ritem(s, x, y, w, "proposta", "PROP-0001", "Dar prazo à compra da bancada fria",
                   "A reunião de números fixou o ponto na galeria. A compra da bancada fria (TASK-0003) pode ganhar prazo "
                   "ligado à reforma (PROJ-1.3)?", src="SRC-0031", effect="TASK-0003 ganha prazo sugerido antes de PROJ-1.3",
                   acts=["Selecionar  Space", ("Aceitar  a", True), "Rejeitar  x", "Abrir"], open_=True, age="há 2 h") + 8
        mk(s, x - 14, y - 120, 2)
        y += ritem(s, x, y, w, "proposta", "PROP-0002", "Destravar Montar cardápio com precificação",
                   "Testes de receitas concluídos.", acts=["Aceitar  a"]) + 6
        y += ritem(s, x, y, w, "pergunta", "ASK-0001", "Quem é o empreiteiro?", "identidade · 2 opções", acts=["Responder  r"]) + 6
        y += ritem(s, x, y, w, "duplicadas", "TASK-0013", "Orçamento exaustão galeria parece TASK-0011", "0,86 de semelhança",
                   acts=["Unir", "Manter as duas"]) + 22
        xzone(s, x, y, w, 220, "focus · opportunity_drive · opportunities", "tipos de item de revisão")
        mk(s, x - 14, y + 20, 3)
        y += 14
        y += ritem(s, x + 10, y, w - 20, "porta · foco", "FOCUS-0001", "Plano de foco da semana · 3 blocos",
                   "payload exato · nunca entra em lote", "blue", acts=["Ver plano"]) + 6
        y += ritem(s, x + 10, y, w - 20, "porta · drive", "OPP-0004", "Fechar pasta de Cardápio digital no balcão",
                   "mover para a lixeira do Drive · recuperável por 30 dias", "blue", acts=["Ver pedido"]) + 6
        y += ritem(s, x + 10, y, w - 20, "ICE sugerido", "OPP-0002", "Pontuar Planilha de pedidos antecipados",
                   "I4 C3 E4 sugerido pelo agente, com motivo", "red", acts=["Confirmar", "Ajustar"]) + 24
        s.t(x, y, "Lote só para propostas (D-08). Itens de porta nunca entram em lote.", 12, MUTE)
        mk(s, x - 14, y + 8, 4)


@reg("pergunta", "C05", H=880)
def pergunta(s, fx, fy):
    H = 880
    with screen(s, "pergunta", "C05", fx, fy, H):
        x, y, w = app(s, "pergunta", fx, fy, H, "revisao", "ASK-0001 · Quem é o empreiteiro?", "identidade · aberta há 1 dia")
        lw = 620
        yy = box(s, x, y, lw, 170)
        prov(s, x + 14, yy, "observado")
        para(s, x + 110, yy + 2, "A transcrição da vistoria cita o empreiteiro duas vezes. É o Caio-demo ou outra pessoa?", 70, 13, INK)
        s.t(x + 14, yy + 44, "contexto: SRC-0019 Vistoria do imóvel da esquina", 11, MUTE)
        buttons(s, x + 14, yy + 74, ["1  É o Caio-demo", "2  É outra pessoa (vou dizer quem)"])
        y += 190
        s.t(x, y, "CONVERSA", 10, MUTE)
        mk(s, x - 14, y + 6, 1)
        y += 22
        for who, text, me in [("Agente", "Em 2 trechos ele fala de trocar o duto. O Caio-demo cuida da reforma, então suponho que seja ele.", False),
                              ("Você", "É o Caio-demo, mas nessa vistoria quem falou do duto foi o Heitor-demo.", True),
                              ("Agente", "Entendido. Dou o alias o empreiteiro ao Caio-demo e atribuo o trecho do duto ao Heitor-demo?", False)]:
            bw = 470
            bx = x + (lw - bw if me else 0)
            s.rect(bx, y, bw, 62, stroke=EDGE, bg=SIDE_BG if me else WHITE)
            s.t(bx + 12, y + 8, who, 11, MUTE)
            para(s, bx + 12, y + 26, text, 72, 12, INK)
            y += 74
        y = field(s, x, y + 6, lw, "Responder", "texto livre...", placeholder=True, h=52)
        buttons(s, x, y, ["Responder  r", ("Responder e retomar", True), "Descartar"])
        mk(s, x + 400, y + 14, 2)
        rx, rw = x + lw + GAP, w - lw - GAP
        yy = box(s, rx, fy + 106, rw, 150, "Como será aplicada")
        para(s, rx + 14, yy, "O passo 0 de toda rodada do agente aplica as respostas e grava como aplicou.", 44, 12, TXT2)
        para(s, rx + 14, yy + 62, "Perguntas do tipo permissão nascem de uma negação registrada.", 44, 12, TXT2)
        mk(s, rx + rw + 12, fy + 126, 3)


@reg("portoes", "C06", H=960)
def portoes(s, fx, fy):
    H = 960
    with screen(s, "portoes", "C06", fx, fy, H):
        x, y, w = app(s, "portoes", fx, fy, H, "revisao", "Os cinco portões", "cinco formas de pedir a decisão do dono")
        cw = (w - GAP) / 2
        ch = 236
        cells = [(0, 0), (1, 0), (0, 1), (1, 1), (0, 2), (1, 2)]
        titles = ["confirm", "exact_payload", "structural", "reason", "typed_consent", "retransmitido pelo agente"]
        for n, ((c_, r_), t_) in enumerate(zip(cells, titles), 1):
            bx, by = x + c_ * (cw + GAP), y + r_ * (ch + GAP)
            yy = box(s, bx, by, cw, ch, t_)
            mk(s, bx + cw - 14, by + 18, n)
            if n == 1:
                s.t(bx + 14, yy, "Dar prazo à bancada fria", 13, INK)
                s.t(bx + 14, yy + 24, "Se aceitar: TASK-0003 ganha prazo sugerido", 12, TXT2)
                buttons(s, bx + 14, yy + 60, [("Aceitar  a", True), "Cancelar"])
            elif n == 2:
                s.t(bx + 14, yy, "destino: Google Agenda (pelo agente) · digest 4b7a0d12", 11, MUTE)
                payload(s, bx + 14, yy + 18, cw - 28, ["seg 14/12 09:00-09:45  TASK-0004", "seg 14/12 11:10-12:40  TASK-0011",
                                                      "ter 15/12 09:00-10:00  TASK-0003"])
                s.t(bx + 14, yy + 96, "editar cancela a aprovação e cria um novo rascunho", 11, MUTE)
                buttons(s, bx + 14, yy + 122, [("Aprovar este payload", True), "Editar  e"])
            elif n == 3:
                s.t(bx + 14, yy, "Fechar PROJ-1.2 Alvenaria da esquina", 13, INK)
                payload(s, bx + 14, yy + 22, cw - 28, ["- PROJ-1.2 Alvenaria da esquina (peso 1)", "  PROJ-1 progresso: 25% -> 29%"])
                field(s, bx + 14, yy + 76, cw - 28, "Motivo (obrigatório)", "", h=30)
                btn(s, bx + 14, yy + 140, "Aplicar mudança", True)
            elif n == 4:
                s.t(bx + 14, yy, "Descartar OPP-0004", 13, INK)
                field(s, bx + 14, yy + 26, cw - 28, "Motivo", "sem preenchimento automático", placeholder=True)
                btn(s, bx + 14, yy + 94, "Descartar", danger=True)
            elif n == 5:
                s.t(bx + 14, yy, "Ligar o modo completo da memória", 13, INK)
                para(s, bx + 14, yy + 24, "Vai sair desta máquina: o texto do seu vault, para api.anthropic.com, com a sua chave.", 62, 12, TXT2)
                field(s, bx + 14, yy + 70, 200, "Digite ok para confirmar", "ok")
                btn(s, bx + 14, yy + 134, "Ligar", True)
            else:
                s.t(bx + 14, yy, "Aprovação registrada com via: mcp e a citação:", 12, INK)
                s.rect(bx + 14, yy + 26, cw - 28, 44, stroke=LINE, bg=SOFT)
                s.tm(bx + 26, yy + 48, "pode mandar o plano de foco como está", 13, TXT2)
                s.t(bx + 14, yy + 86, "Auto-sync nunca aprova (D-10).", 12, MUTE)


@reg("sozinho", "C07", H=880)
def sozinho(s, fx, fy):
    H = 880
    with screen(s, "sozinho", "C07", fx, fy, H):
        x, y, w = app(s, "sozinho", fx, fy, H, "inicio", "O que o agente fez sozinho", "hoje · 4 ações · todas reversíveis")
        y = table(s, x, y, [("Hora", 70), ("Ação", 430), ("Evidência", 368), ("", 120)], [
            ["09:03", "Fechou TASK-0010 e registrou WIN-0003", ("x", "Granola: reunião com transcrição"), ("btn", "Desfazer")],
            ["09:03", "Marcou PROJ-3.1 como feito", ("x", "Git: PR forno-site-demo#12 mesclado"), ("btn", "Desfazer")],
            ["09:04", "Uniu TASK-0014 em TASK-0011", "duplicada, 0,93 de semelhança", ("btn", "Desfazer")],
            ["09:05", "Fechou TASK-0015 Atualizar ficha técnica", ("x", "Jira: FORNO-51 em Concluído"), ("btn", "Desfazer")],
        ], rh=48)
        mk(s, x + 500, fy + 126, 1)
        y += 30
        yy = box(s, x, y, w, 120, "Fechamento rico · TASK-0010")
        mk(s, x - 14, y + 20, 2)
        para(s, x + 14, yy, "Como: entrevista gravada na reunião de sex 04/12. Resultado: receita de fermentação natural documentada. "
             "Conquista: Fermentação natural documentada, ligada a GOAL-2.", 150, 12, INK)


@reg("perguntar", "C08", H=880)
def perguntar(s, fx, fy):
    H = 880
    with screen(s, "perguntar", "C08", fx, fy, H):
        x, y, w = app(s, "perguntar", fx, fy, H, "inicio", "Perguntar ao Brain", "o Brain responde só com o que tem fonte")
        y = field(s, x, y, w, "Pergunta", "por que trocamos a esquina pela galeria?") + 10
        czone(s, x, y, w, 90, "CORE · perna de registros")
        s.t(x + 14, y + 14, "Registros", 13, INK)
        mk(s, x - 14, y + 20, 1)
        rows(s, x + 14, y + 40, w - 28, [("DEC-0005", "Trocar a esquina pela galeria: break-even no 9º mês (contra o 14º), reforma até 25 mil", "[doc]")])
        y += 112
        xzone(s, x, y, w, 128, "hindsight", "perna de memória (memory.recall)")
        s.t(x + 14, y + 14, "Memória", 13, INK)
        mk(s, x - 14, y + 20, 2)
        rows(s, x + 14, y + 40, w - 28, [("SRC-0031", "Na reunião de números, o aluguel da galeria saiu 30% menor que o da esquina", "[observado]"),
                                       ("SRC-0019", "A vistoria da esquina apontou infiltração na parede dos fundos", "[observado]")])
        y += 150
        banner_strip(s, x, y, w, "Sem provedor de memória: o Brain respondeu pela busca, depois pelo documento e pelo original (modo nenhum).", "blue")
        mk(s, x - 14, y + 17, 3)
        y += 60
        s.rect(x, y, w, 50, stroke=EDGE, bg=WHITE)
        s.tm(x + 14, y + 25, "Quando nada tem fonte: Não consta. O Brain não completa com suposição.", 13, INK)
        mk(s, x - 14, y + 25, 4)
