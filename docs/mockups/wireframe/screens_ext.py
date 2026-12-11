"""E: Portfólio (processes, opportunities, opportunity_drive). F: Foco, Relatórios, Encomendas. Extension screens."""
from __future__ import annotations

from lib import *  # noqa: F401,F403
from lib import EXT_BG  # noqa: F401

PF_TABS = ["Visão geral", "Oportunidades", "Processos", "Matriz", "Mapa", "Áreas"]
PF_OWN = {"Processos": "processes", "Áreas": None}


def pf_tabs(s, x, y, active):
    cx = x
    for t_ in PF_TABS:
        tw_ = s.tw(t_, 13) + 28
        if t_ == "Áreas":
            s.rect(cx + 2, y - 4, tw_ - 4, 28, stroke=CORE_C, bg="transparent")
        if t_ == active:
            s.rect(cx, y + 25, tw_, 3, stroke=DARK, bg=DARK, r=False)
        s.t(cx + 14, y + 2, t_, 13, INK if t_ == active else MUTE)
        cx += tw_
    s.t(cx + 10, y + 4, "Áreas (borda azul) é Core", 11, CORE_C)
    rule(s, x, x + IW, y + 28)
    return y + 46


@reg("portfolio", "E01", H=880)
def portfolio(s, fx, fy):
    H = 880
    with screen(s, "portfolio", "E01", fx, fy, H):
        x, y, w = app(s, "portfolio", fx, fy, H, "portfolio", "Portfólio", "oportunidades de melhoria e os processos que elas tocam",
                      [("Nova oportunidade  n", True)])
        y = pf_tabs(s, x, y, "Visão geral")
        kw = (w - 24) / 4
        for i, (v, l_) in enumerate([(6, "Oportunidades"), (1, "Em andamento"), ("9h/mês", "Horas a ganhar"), (2, "Aguardando ICE")]):
            kpi(s, x + i * (kw + 8), y, kw, v, l_)
        y += 84
        hw = (w - GAP) / 2
        xzone(s, x, y, hw, 300, "opportunities")
        s.t(x + 14, y + 14, "Funil", 13, INK)
        mk(s, x - 14, y + 20, 1)
        yy = y + 46
        for st, n in [("ideia", 2), ("triagem", 1), ("priorizada", 1), ("em andamento", 1), ("piloto", 0), ("validando", 0), ("entregue", 0)]:
            s.t(x + 14, yy, st, 11, TXT2)
            bar(s, x + 120, yy + 4, hw - 180, n / 2.5)
            s.t(x + hw - 20, yy, str(n), 11, MUTE, anchor="r")
            yy += 30
        s.t(x + 14, yy + 4, "laterais: em espera 1 · descartada 0", 11, MUTE)
        rx = x + hw + GAP
        xzone(s, rx, y, hw, 118, "processes", "enhances")
        s.t(rx + 14, y + 12, "Por processo", 13, INK)
        rows(s, rx + 14, y + 36, hw - 28, [("PROC-0001", "Fornada da manhã", "126h/mês"), ("PROC-0002", "Atendimento no balcão", "42h/mês")])
        mk(s, rx + hw + 12, y + 18, 2)
        czone(s, rx, y + 140, hw, 160, "CORE · áreas")
        s.t(rx + 14, y + 152, "Por área", 13, INK)
        rows(s, rx + 14, y + 176, hw - 28, [(None, "Produção", "2"), (None, "Atendimento", "2"), (None, "Financeiro", "2")])
        mk(s, rx + hw + 12, y + 160, 3)


@reg("oportunidades", "E02", H=880)
def oportunidades(s, fx, fy):
    H = 880
    with screen(s, "oportunidades", "E02", fx, fy, H):
        x, y, w = app(s, "oportunidades", fx, fy, H, "portfolio", "Portfólio", "quadro por estágio", [("Nova oportunidade  n", True)])
        y = pf_tabs(s, x, y, "Oportunidades")
        b = board(s, x, y, w, [
            ("ideia", [("OPP-0002", "Planilha de pedidos", ["ICE 4·3·4|red", "x:PROC-0002"]), ("OPP-0006", "Painel de desperdício", ["sem ICE|gray"])]),
            ("triagem", [("OPP-0004", "Cardápio digital", ["ICE 3·4·5|gray"])]),
            ("priorizada", [("OPP-0001", "Rendimento da fornada", ["ICE 4·4·3|gray", "x:PROC-0001"])]),
            ("em andamento", [("OPP-0003", "Conciliação do caixa", ["ICE 5·3·3|gray"])]),
            ("piloto", []), ("validando", []), ("entregue", [])])
        mk(s, x - 14, y + 50, 1)
        yb = box(s, x, b + 20, w, 76, "Laterais")
        rows(s, x + 12, yb - 4, w - 24, [("OPP-0005", "Compra coletiva de insumos", "em espera · esperando o segundo ponto abrir")])
        mk(s, x - 14, b + 40, 2)
        s.t(x, b + 112, "ICE rosa = sugerido pelo agente, até você confirmar. Chip PROC- tracejado = vem de Processos.", 11, MUTE)
        mk(s, x + 600, b + 118, 3)


@reg("oportunidade", "E03", H=900)
def oportunidade(s, fx, fy):
    H = 900
    with screen(s, "oportunidade", "E03", fx, fy, H):
        x, y, w = app(s, "oportunidade", fx, fy, H, "portfolio", "OPP-0001 · Registrar o rendimento de cada fornada",
                      "priorizada · Produção · ganho rápido", [("Promover a projeto", True), "Mudar estágio", "Editar  e"])
        lw = 540
        rx, rw = x + lw + GAP, w - lw - GAP
        y0 = y
        y = field(s, x, y, lw, "Problema", "o rendimento varia e ninguém sabe por quê")
        hw = (lw - GAP) / 2
        field(s, x, y, hw, "Área", "Produção")
        field(s, x + hw + GAP, y, hw, "Tipo", "Melhoria de processo")
        field(s, x, y + 60, hw, "Objetivo", "GOAL-2")
        field(s, x + hw + GAP, y + 60, hw, "Horas/mês a ganhar", "3h", "fórmula da extensão")
        mk(s, x - 14, y + 30, 1)
        y += 140
        xzone(s, x, y, lw, 66, "processes", "campo via enhances")
        field(s, x + 12, y + 10, lw - 24, "Processo", "PROC-0001 Fornada da manhã · Heitor-demo · 126h/mês")
        mk(s, x - 14, y + 30, 2)
        y += 88
        yb = box(s, x, y, lw, 130, "ICE")
        mk(s, x - 14, y + 18, 3)
        kw = (lw - 48) / 3
        for i, (v, l_) in enumerate([(4, "Impacto"), (4, "Confiança"), (3, "Facilidade")]):
            kpi(s, x + 12 + i * (kw + 12), yb, kw, v, l_, h=56)
        s.t(x + 14, yb + 66, "rubrica: impacto 4 = muda a rotina de uma área inteira", 11, MUTE)
        xzone(s, rx, y0, rw, 290, "opportunity_drive", "aba Drive")
        s.t(rx + 14, y0 + 14, "Pasta no Drive", 13, INK)
        mk(s, rx + rw + 12, y0 + 18, 4)
        para(s, rx + 14, y0 + 42, "OPP-0001: Registrar o rendimento de cada fornada", 44, 12, INK)
        s.t(rx + 14, y0 + 82, "one-pager · Fontes (2 documentos) · sincronizado hoje 09:04", 11, MUTE)
        s.t(rx + 14, y0 + 110, "RESUMO (DO BRAIN)", 10, MUTE)
        para(s, rx + 14, y0 + 128, "duas tabelas em intervalos nomeados brain:*, reescritas quando o Brain muda", 50, 11, TXT2)
        s.t(rx + 14, y0 + 170, "DETALHAMENTO (DOS EDITORES)", 10, MUTE)
        para(s, rx + 14, y0 + 188, "o agente escreveu uma vez; agora só sugere", 50, 11, TXT2)
        buttons(s, rx + 14, y0 + 240, ["Abrir no Drive", "Sincronizar agora"])
        czone(s, rx, y0 + 316, rw, 100, "CORE · portão structural")
        s.t(rx + 14, y0 + 328, "Promoção", 13, INK)
        para(s, rx + 14, y0 + 354, "Promover cria um projeto sob GOAL-2 e liga esta oportunidade a ele. Diff + motivo.", 48, 11, TXT2)
        mk(s, rx + rw + 12, y0 + 336, 5)


@reg("matriz", "E04", H=880)
def matriz(s, fx, fy):
    H = 880
    with screen(s, "matriz", "E04", fx, fy, H):
        x, y, w = app(s, "matriz", fx, fy, H, "portfolio", "Portfólio", "impacto × facilidade")
        y = pf_tabs(s, x, y, "Matriz")
        mw = 620
        qw, qh = (mw - 40) / 2, 200
        s.t(x, y + qh, "impacto", 11, MUTE)
        for i, (t_, items) in enumerate([("APOSTA", ["OPP-0005"]), ("GANHO RÁPIDO", ["OPP-0001", "OPP-0003", "OPP-0002"]),
                                         ("EVITAR", []), ("PREENCHER", ["OPP-0004"])]):
            qx, qy = x + 40 + (i % 2) * (qw + 8), y + (i // 2) * (qh + 8)
            s.rect(qx, qy, qw, qh, stroke=LINE, bg=SOFT)
            s.t(qx + 12, qy + 10, t_, 10, MUTE)
            cx = qx + 12
            for c in items:
                e = chip(s, cx, qy + 34, c, "red" if c == "OPP-0002" else "gray")
                cx += e["width"] + 6
        mk(s, x + 40 + qw + 20 + 120, y + 16, 1)
        s.t(x + 40 + qw, y + 2 * qh + 20, "facilidade", 11, MUTE, anchor="c")
        rx = x + mw + GAP
        yb = box(s, rx, y, w - mw - GAP, 200, "Rubrica")
        para(s, rx + 14, yb, "Impacto 5: muda o resultado do mês. Impacto 3: poupa horas de uma pessoa. Facilidade 5: uma pessoa, uma semana.", 46, 12, TXT2)
        s.t(rx + 14, yb + 110, "sem ICE: OPP-0006", 11, MUTE)
        mk(s, rx + w - mw - GAP + 12, y + 18, 2)


@reg("processos", "E05", H=880)
def processos(s, fx, fy):
    H = 880
    with screen(s, "processos", "E05", fx, fy, H):
        x, y, w = app(s, "processos", fx, fy, H, "portfolio", "Portfólio", "onde o tempo vai", [("Novo processo  n", True)])
        y = pf_tabs(s, x, y, "Processos")
        y = table(s, x, y, [("Código", 100), ("Processo", 210), ("Área", 110), ("Dono", 130), ("Frequência", 140), ("Horas/mês", 100),
                            ("Oportunidades", 198)], [
            [("code", "PROC-0001"), "Fornada da manhã", "Produção", "Heitor-demo", "diária · 180 min", ("bold", "126h"), ("x", "OPP-0001")],
            [("code", "PROC-0002"), "Atendimento no balcão", "Atendimento", "Marina-demo", "diária · 120 min", ("bold", "42h"), ("x", "OPP-0002")],
            [("code", "PROC-0003"), "Fechamento mensal", "Financeiro", "Sônia-demo", "mensal · 240 min", ("bold", "4h"), ("x", "OPP-0003")]], rh=40)
        mk(s, x + 790, fy + 220, 1)
        yb = box(s, x, y + 24, w, 100, "PROC-0001 · Fornada da manhã")
        tw3 = (w - 52) / 3
        for i, (l_, v) in enumerate([("Executores", "Heitor-demo, 2 ajudantes"), ("Fórmula", "duração × vezes/mês × executores"),
                                     ("Documento", "Manual de rotinas v1 (link)")]):
            field(s, x + 14 + i * (tw3 + 12), yb - 6, tw3, l_, v)
        mk(s, x - 14, y + 44, 2)


@reg("mapa", "E06", H=880)
def mapa(s, fx, fy):
    H = 880
    with screen(s, "mapa", "E06", fx, fy, H):
        x, y, w = app(s, "mapa", fx, fy, H, "portfolio", "Portfólio", "o mapa e a exportação", [("Exportar mapa", True)])
        y = pf_tabs(s, x, y, "Mapa")
        mw = 620
        s.rect(x, y, mw, 300, stroke=EDGE, bg=SOFT)
        for i, a in enumerate(["Produção", "Atendimento", "Financeiro"]):
            ax = x + 20 + i * 200
            s.rect(ax, y + 20, 180, 40, stroke=EDGE, bg=WHITE)
            s.tm(ax + 90, y + 40, a, 12, INK, anchor="c")
            s.rect(ax + 10, y + 90, 160, 36, stroke=EDGE, bg=WHITE)
            s.tm(ax + 90, y + 108, ["PROC-0001", "PROC-0002", "PROC-0003"][i], 11, INK, anchor="c")
            for j in range(2):
                s.rect(ax + 20 + j * 76, y + 160, 64, 30, stroke=EDGE, bg=WHITE)
                s.tm(ax + 52 + j * 76, y + 175, "OPP", 10, MUTE, anchor="c")
        s.t(x + 20, y + 260, "áreas -> processos -> oportunidades, com estágio e ICE", 11, MUTE)
        rx, rw = x + mw + GAP, w - mw - GAP
        yb = box(s, rx, y, rw, 220, "Exportar")
        toggle(s, rx + 14, yb, True, "Pasta local")
        xzone(s, rx + 10, yb + 34, rw - 20, 44, "google")
        toggle(s, rx + 20, yb + 46, False, "Google Drive (pelo agente)")
        mk(s, rx + rw + 12, y + 18, 1)
        para(s, rx + 14, yb + 96, "HTML de arquivo único, offline, para quem não usa o Brain: sem jargão, códigos só na seção de fontes.", 44, 11, MUTE)
        mk(s, rx + rw + 12, yb + 110, 2)


@reg("drive-pastas", "E07", H=900)
def drive_pastas(s, fx, fy):
    H = 900
    with screen(s, "drive-pastas", "E07", fx, fy, H):
        x, y, w = app(s, "drive-pastas", fx, fy, H, "portfolio", "Pastas no Drive", "raiz: Drive › Forno & Farinha › Oportunidades")
        yb = box(s, x, y, w, 110, "Para fechar · 2")
        mk(s, x - 14, y + 18, 1)
        rows(s, x + 12, yb - 4, w - 24, [("OPP-0009", "Etiquetas novas · entregue -> prefixo [Done] na pasta e no one-pager", "Ver pedido"),
                                       ("OPP-0004", "Cardápio digital · descartada -> pasta para a lixeira (30 dias)", "Ver pedido")])
        y += 126
        yb = box(s, x, y, w, 76, "Para renomear · 1")
        mk(s, x - 14, y + 18, 2)
        rows(s, x + 12, yb - 4, w - 24, [("OPP-0001", "título mudou -> renomear pasta e one-pager", "Renomear")])
        y += 92
        yb = box(s, x, y, w, 160, "Pedido exato · OPP-0004")
        payload(s, x + 14, yb, w - 28, ["drive.files.update  pasta OPP-0004: Cardápio digital no balcão  trashed=true",
                                        "Desfazer: restaurar da lixeira (até 30 dias)"])
        buttons(s, x + 14, yb + 66, [("Aprovar e aplicar agora", True), "Agora não"])
        y += 180
        czone(s, x, y, w, 120, "CORE · executor de portas")
        mk(s, x - 14, y + 20, 3)
        steps(s, x + 14, y + 16, [("ok", "Iniciar o agente só com as ferramentas desta porta"), ("run", "Mover para a lixeira"),
                                  ("wait", "Ler de volta e comparar com o pedido")])


# --------------------------------------------------------------------------------------------- F
@reg("foco", "F01", H=900)
def foco(s, fx, fy):
    H = 900
    with screen(s, "foco", "F01", fx, fy, H):
        x, y, w = app(s, "foco", fx, fy, H, "foco", "Foco", "semana de 14/12 · plano FOCUS-0001 · proposto",
                      ["Recalcular", ("Aprovar plano", True)])
        lw = 600
        busy = {(0, 10), (1, 10), (3, 10), (2, 14), (4, 16)}
        focus = {(0, 9): "TASK-0004", (0, 11): "TASK-0011", (1, 9): "TASK-0003"}
        yy = week(s, x, y, lw, busy, focus)
        mk(s, x - 14, y + 40, 1)
        s.t(x, yy + 8, "cinza: ocupado (último snapshot da agenda) · preto: blocos de foco · fora dos turnos não entra nada", 11, MUTE)
        rx, rw = x + lw + GAP, w - lw - GAP
        yb = box(s, rx, y, rw, 96, "Plano")
        para(s, rx + 14, yb, "3 blocos · 1h45 · prazo mais cedo primeiro, folga entre reuniões, teto diário 3h", 44, 12, TXT2)
        mk(s, rx + rw + 12, y + 18, 2)
        yb = box(s, rx, y + 112, rw, 176, "Aplicar")
        xzone(s, rx + 10, yb, rw - 20, 70, "google", "modo Agente")
        toggle(s, rx + 20, yb + 12, True, "Pelo agente, na sua Agenda")
        s.t(rx + 20, yb + 40, "evento sem a marca do Brain nunca é tocado", 11, MUTE)
        toggle(s, rx + 14, yb + 90, False, "Baixar arquivo ICS (sem agente)")
        mk(s, rx + rw + 12, y + 130, 3)
        yb = box(s, rx, y + 304, rw, 110, "Sincronização")
        s.t(rx + 14, yb, "2 blocos futuros de tarefas já fechadas", 12, INK)
        s.t(rx + 14, yb + 22, "o Auto-sync só lista; remover espera você", 11, MUTE)
        btn(s, rx + 14, yb + 44, "Remover os 2")
        mk(s, rx + rw + 12, y + 322, 4)


@reg("relatorios", "F02", H=880)
def relatorios(s, fx, fy):
    H = 880
    with screen(s, "relatorios", "F02", fx, fy, H):
        x, y, w = app(s, "relatorios", fx, fy, H, "relatorios", "Relatórios", "gerados dos dados; narrativas escritas pelo agente",
                      [("Gerar relatório  n", True)])
        y = table(s, x, y, [("Tipo", 180), ("Assunto", 170), ("Última versão", 200), ("Destino", 290), ("", 148)], [
            [("bold", "Semana"), "-", "sex 11/12 18:00", "pasta local", ("btn", "Abrir")],
            [("bold", "Recap"), "novembro", "seg 01/12", "pasta local + Drive", ("btn", "Abrir")],
            [("bold", "Projeto"), ("code", "PROJ-1"), "qua 09/12", "pasta local", ("btn", "Abrir")],
            [("bold", "Pessoa"), "Marina-demo", "sáb 05/12", "pasta local", ("btn", "Abrir")],
            [("bold", "Retrato do painel"), "-", "-", "-", ("btn", "Gerar")]], rh=40)
        mk(s, x - 14, fy + 140, 1)
        hw = (w - GAP) / 2
        yb = box(s, x, y + 24, hw, 130, "Como é feito")
        para(s, x + 14, yb, "Números e listas: do modelo. Texto da semana e do recap: escrito pelo agente. Layout: modelo Liquid com escape automático.", 62, 12, TXT2)
        mk(s, x - 14, y + 44, 2)
        yb = box(s, x + hw + GAP, y + 24, hw, 130, "Rotina")
        s.t(x + hw + GAP + 14, yb, "Semana: toda sexta 18:00", 12, INK)
        para(s, x + hw + GAP + 14, yb + 24, "rotina da extensão, depois do passo do agente no Auto-sync", 60, 11, MUTE)
        mk(s, x + w + 12, y + 44, 3)


@reg("encomendas", "F03", H=880)
def encomendas(s, fx, fy):
    H = 880
    with screen(s, "encomendas", "F03", fx, fy, H):
        x, y, w = app(s, "encomendas", fx, fy, H, "encomendas", "Encomendas", "extensão local, não listada · feita pelo agente de voce",
                      [("Nova encomenda  n", True)])
        b = board(s, x, y, w, [("Recebida", [("ENC-0001", "Bolo de fubá × 2", ["sinal pago|green"])]),
                               ("Em produção", [("ENC-0002", "Pão de fermentação × 6", ["retira hoje|yellow"])]),
                               ("Pronta", []), ("Retirada", [])])
        hw = (w - GAP) / 2
        yb = box(s, x, b + 24, hw, 230, "Formulário gerado do schema")
        mk(s, x - 14, b + 44, 1)
        yy = field(s, x + 14, yb, hw - 28, "Cliente", "nome", placeholder=True)
        yy = field(s, x + 14, yy, hw - 28, "Retirada", "sáb  ->  sáb 12/12")
        field(s, x + 14, yy, hw - 28, "Sinal pago", "sim / não")
        yb = box(s, x + hw + GAP, b + 24, hw, 230, "O que ela pode fazer (gerado do manifesto)")
        for i, ln in enumerate(["lê: tarefas, pessoas", "escreve: só registros ENC-", "rede: nenhuma", "rotinas: nenhuma", "portas: nenhuma"]):
            s.t(x + hw + GAP + 14, yb + i * 26, ln, 12, INK)
        mk(s, x + w + 12, b + 44, 2)
