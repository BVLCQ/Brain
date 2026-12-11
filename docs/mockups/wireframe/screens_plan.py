"""D: Planejamento, Documentos, Pessoas, registros and Áreas (Core)."""
from __future__ import annotations

from lib import *  # noqa: F401,F403
from lib import EXT_BG  # noqa: F401


def tree_row(s, x, y, w, level, text, right=None, chips=(), color=None, pct=None):
    ix = x + level * 26
    if pct is not None:
        ring(s, ix, y - 6, pct, d=34)
        ix += 44
    s.t(ix, y + 2, text, 13 if level == 0 else 12, color or INK)
    cx = ix + s.tw(text, 13 if level == 0 else 12) + 10
    for c in chips:
        e = xchip(s, cx, y, c[2:]) if c.startswith("x:") else chip(s, cx, y, c.split("|")[0], c.split("|")[1])
        cx += e["width"] + 6
    if right:
        s.t(x + w, y + 3, right, 11, MUTE, anchor="r")
    rule(s, x, x + w, y + 30)
    return y + 40


@reg("planejamento", "D01", H=900)
def planejamento(s, fx, fy):
    H = 900
    with screen(s, "planejamento", "D01", fx, fy, H):
        x, y, w = app(s, "planejamento", fx, fy, H, "planejamento", "Planejamento", "3 objetivos · 4 projetos · 10 entregáveis",
                      [("Novo objetivo  n", True), "Exportar goal"])
        lw = 640
        rx, rw = x + lw + GAP, w - lw - GAP
        yy = y + 6
        yy = tree_row(s, x, yy, lw, 0, "GOAL-1 Abrir o segundo ponto", "declarado 35%", ["em risco|yellow"], pct=31)
        mk(s, x - 16, y + 14, 1)
        yy = tree_row(s, x, yy, lw, 1, "PROJ-1 Reforma do novo ponto · 25%", None, ["x:veio de OPP-0007"])
        yy = tree_row(s, x, yy, lw, 2, "ok  PROJ-1.1 Projeto executivo aprovado", "2 arquivos")
        mk(s, x + lw - 80, yy - 26, 2)
        yy = tree_row(s, x, yy, lw, 2, "o  PROJ-1.3 Reforma da galeria · sex 22/01 · peso 4")
        yy = tree_row(s, x, yy, lw, 2, "o  PROJ-1.4 Licença de funcionamento · sex 12/02")
        yy = tree_row(s, x, yy, lw, 1, "PROJ-2 Cardápio do novo ponto · 40%")
        yy = tree_row(s, x, yy, lw, 2, "o  PROJ-2.2 Cardápio e precificação · venceu há 1 dia", color=ACCENT["red"][0])
        yy = tree_row(s, x, yy + 8, lw, 0, "GOAL-2 Primeiro ponto sem sustos", None, ["em dia|green"], pct=40)
        yy = tree_row(s, x, yy, lw, 1, "PROJ-3 Padronizar processos · 40%")
        yy = tree_row(s, x, yy + 8, lw, 0, "GOAL-3 Parceria com produtores locais", None, ["em dia|green"], pct=0)
        yb = box(s, rx, y, rw, 140, "Fora do plano", "E-08")
        rows(s, rx + 12, yb - 4, rw - 24, [("TASK-0003", "Comprar bancada fria", "Ligar a..."),
                                         ("TASK-0009", "Regulamento de exaustão", "")])
        mk(s, rx + rw + 12, y + 18, 3)
        ry = y + 160
        yb = box(s, rx, ry, rw, 120, "Proposta estrutural")
        para(s, rx + 14, yb, "Agente propõe criar PROJ-1.5 Contratação temporária", 40, 12, INK)
        btn(s, rx + 14, yb + 44, "Ver diff")
        mk(s, rx + rw + 12, ry + 18, 4)
        ry += 144
        xzone(s, rx, ry, rw, 90, "opportunities", "enhances")
        s.t(rx + 14, ry + 14, "Promovidas do Portfólio", 13, INK)
        rows(s, rx + 14, ry + 40, rw - 28, [("OPP-0007", "virou PROJ-1")])


@reg("goal", "D02", H=880)
def goal(s, fx, fy):
    H = 880
    with screen(s, "goal", "D02", fx, fy, H):
        x, y, w = app(s, "goal", fx, fy, H, "planejamento", "GOAL-1 · Abrir o segundo ponto",
                      "em risco · 31% calculado · horizonte 75 dias", [("Exportar goal", True), "Editar  e"], ["Relatório do projeto..."])
        lw = 540
        rx, rw = x + lw + GAP, w - lw - GAP
        yy = field(s, x, y, lw, "Por quê", "o primeiro ponto esgotou a capacidade; o novo bairro amplia a clientela")
        yb = box(s, x, yy + 6, lw, 130, "Decisões ligadas")
        rows(s, x + 12, yb - 4, lw - 24, [("DEC-0005", "Trocar a esquina pelo espaço da galeria"),
                                        ("DEC-0001", "Ponto novo fica na loja da esquina (substituída)", "-> DEC-0005")])
        czone(s, rx, y, rw, 300, "CORE · exportação do goal")
        s.t(rx + 14, y + 14, "Exportar goal", 13, INK)
        mk(s, rx + rw + 12, y + 18, 1)
        para(s, rx + 14, y + 40, "Escreve brain-goal.md e brain-goal.html (interativo, offline, nos dois temas).", 52, 12, TXT2)
        toggle(s, rx + 14, y + 84, True, "Pasta local · Documentos/Forno/Goal-1")
        xzone(s, rx + 10, y + 124, rw - 20, 76, "google", "destino Drive")
        toggle(s, rx + 22, y + 140, False, "Pasta no Google Drive (pelo agente)")
        s.t(rx + 22, y + 170, "gravar no Drive passa pelo portão da porta", 11, MUTE)
        mk(s, rx + rw + 12, y + 160, 2)
        para(s, rx + 14, y + 214, "Uma nova exportação substitui a anterior; a versão anterior fica guardada para o Desfazer.", 52, 11, MUTE)
        mk(s, rx + rw + 12, y + 224, 3)
        btn(s, rx + 14, y + 258, "Exportar agora", True)
        steps(s, rx, y + 330, [("ok", "Calcular o relatório"), ("ok", "Escrever na pasta local"),
                               ("run", "Enviar ao Drive pelo agente", "aguardando aprovação")])


@reg("documentos", "D03", H=880)
def documentos(s, fx, fy):
    H = 880
    with screen(s, "documentos", "D03", fx, fy, H):
        x, y, w = app(s, "documentos", fx, fy, H, "documentos", "Documentos", "3 na caixa de entrada · 412 originais",
                      [("Enviar arquivos  n", True), "Nota"])
        s.rect(x, y, w, 70, stroke=EDGE, bg=SOFT, dashed=True)
        s.tm(x + w / 2, y + 35, "Solte arquivos ou pastas aqui · copiar ou mover · links simbólicos são ignorados", 13, TXT2, anchor="c")
        mk(s, x - 14, y + 30, 1)
        y += 90
        yb = box(s, x, y, w, 160, "Caixa de entrada · 3")
        mk(s, x - 14, y + 18, 2)
        yy = yb
        for kind, c_, t_, src in [("reunião", "SRC-0044", "Reunião com fornecedor de farinha · ontem", "Granola"),
                                  ("documento", "SRC-0045", "orcamento-exaustao.pdf · texto extraído", None),
                                  ("conector", "SRC-0046", "#expansao-demo · 14 mensagens", "Slack")]:
            e = chip(s, x + 12, yy + 5, kind)
            cc = code(s, e["x"] + e["width"] + 6, yy + 5, c_)
            s.t(cc["x"] + cc["width"] + 8, yy + 7, t_, 12, INK)
            if src:
                xchip(s, x + w - 12, yy + 5, src, anchor="r")
            rule(s, x + 12, x + w - 12, yy + 30)
            yy += 32
        y += 180
        table(s, x, y, [("Tipo", 110), ("Original", 330), ("Data", 100), ("Pessoas", 80), ("Projetos", 130), ("", 238)], [
            [("chip", "reunião"), "Reunião de números do ponto novo", "ter 08/12", "3", "PROJ-1", "Mostrar no Finder / Explorador"],
            [("chip", "documento"), "Pesquisa: forno a lenha vs elétrico", "qui 03/12", "1", "PROJ-1", ""],
            [("chip", "reunião"), "1:1 com Marina-demo", "sáb 05/12", "2", "PROJ-2, PROJ-4", ""]])
        mk(s, x + w - 10, y + 46, 3)
        lzone(s, x, y + 160, w, 54, "media")
        s.tm(x + 14, y + 187, "Áudio e vídeo: hoje ficam na caixa com olhar quadros. A transcrição local será uma extensão futura.", 12, TXT2)
        mk(s, x - 14, y + 187, 4)


@reg("leitor", "D04", H=880)
def leitor(s, fx, fy):
    H = 880
    with screen(s, "leitor", "D04", fx, fy, H):
        x, y, w = app(s, "leitor", fx, fy, H, "documentos", "SRC-0031 · Reunião de números do ponto novo",
                      "reunião · ter 08/12 · 3 participantes", ["Mostrar no Finder", "Descartar com motivo"])
        lw = 640
        rx, rw = x + lw + GAP, w - lw - GAP
        s.t(x + 14, y, "Original", 14, MUTE)
        s.t(x + 104, y, "Resumo", 14, INK)
        s.rect(x + 92, y + 24, 70, 3, stroke=DARK, bg=DARK, r=False)
        rule(s, x, x + lw, y + 28)
        mk(s, x + 180, y + 10, 1)
        yy = para(s, x, y + 46, "A galeria sai 30% mais barata que a esquina e o break-even cai do 14º para o 9º mês. Decidido trocar "
                  "(DEC-0005). Contratação temporária só depois da licença (DEC-0004).", 92, 13, INK)
        yy = label(s, x, yy + 18, lw, "Fatos extraídos")
        mk(s, x - 14, yy - 14, 2)
        rows(s, x, yy, lw, [("DEC-0005", "decisão", "[doc]"), ("TASK-0011", "tarefa · Pedir três orçamentos de exaustão", "[observado]"),
                            ("TASK-0002", "tarefa · Montar cardápio", "[observado]")])
        yb = box(s, rx, y, rw, 110, "Ligações")
        s.t(rx + 14, yb, "Pessoas: Você, Marina-demo, Heitor-demo", 12, INK)
        s.t(rx + 14, yb + 26, "Projetos: PROJ-1", 12, INK)
        xzone(s, rx, y + 136, rw, 80, "hindsight")
        s.t(rx + 14, y + 150, "Memória", 13, INK)
        s.t(rx + 14, y + 176, "no banco memória · sincronizado", 12, TXT2)
        mk(s, rx + rw + 12, y + 160, 3)


@reg("pessoas", "D05", H=880)
def pessoas(s, fx, fy):
    H = 880
    with screen(s, "pessoas", "D05", fx, fy, H):
        x, y, w = app(s, "pessoas", fx, fy, H, "pessoas", "Pessoas", "5 pessoas", [("Nova pessoa  n", True)])
        table(s, x, y, [("Pessoa", 200), ("Papel", 270), ("Relação", 140), ("Última interação", 160), ("Eu devo", 100), ("Me devem", 118)], [
            [("bold", "Você (demo)"), "Sócio-padeiro", "dono do cérebro", "-", "-", "-"],
            [("bold", "Marina-demo"), "Sócia, chef de confeitaria", "sócia", "há 6 dias", "0", "1"],
            [("bold", "Heitor-demo"), "Padeiro-chefe", "par", "há 7 dias", "0", "0"],
            [("bold", "Sônia-demo"), "Contadora (externa)", "fornecedora", "há 2 dias", "0", "1"],
            [("bold", "Caio-demo"), "Empreiteiro da reforma (externo)", "fornecedor", "há 3 dias", "0", "1"]], rh=40)
        mk(s, x - 14, y + 50, 1)


@reg("pessoa", "D06", H=880)
def pessoa(s, fx, fy):
    H = 880
    with screen(s, "pessoa", "D06", fx, fy, H):
        x, y, w = app(s, "pessoa", fx, fy, H, "pessoas", "Marina-demo", "Sócia, chef de confeitaria · última interação há 6 dias",
                      ["Editar  e"], ["Relatório da pessoa"])
        hw = (w - GAP) / 2
        yb = box(s, x, y, hw, 90, "Me deve")
        rows(s, x + 12, yb - 4, hw - 24, [("TASK-0007", "Aprovar as 8 receitas novas", "dom 13/12")])
        yb = box(s, x, y + 110, hw, 120, "Decisões juntos")
        rows(s, x + 12, yb - 4, hw - 24, [("DEC-0005", "Trocar a esquina pela galeria"), ("DEC-0003", "Estreia 70/30")])
        rx = x + hw + GAP
        czone(s, rx, y, hw, 90, "CORE · dossiê")
        s.t(rx + 14, y + 14, "Dossiê", 13, INK)
        s.t(rx + 14, y + 42, "Registros: 2 decisões, 1 tarefa aguardando, dona de PROJ-2.", 12, TXT2)
        mk(s, rx + hw + 12, y + 18, 1)
        xzone(s, rx, y + 116, hw, 90, "hindsight")
        s.t(rx + 14, y + 130, "Da memória", 13, INK)
        rows(s, rx + 14, y + 154, hw - 28, [("SRC-0027", "Prefere decidir o cardápio com teste no balcão", "[observado]")])
        xzone(s, rx, y + 232, hw, 76, "reports", "ação no registro")
        s.t(rx + 14, y + 246, "Relatório da pessoa", 13, INK)
        s.t(rx + 14, y + 272, "Markdown + HTML, para preparar o 1:1", 11, MUTE)
        mk(s, rx + hw + 12, y + 256, 2)


@reg("decisoes", "D07", H=880)
def decisoes(s, fx, fy):
    H = 880
    with screen(s, "decisoes", "D07", fx, fy, H):
        x, y, w = app(s, "decisoes", fx, fy, H, "decisoes", "Decisões", "5 decisões · 1 substituída", [("Nova decisão  n", True)])
        table(s, x, y, [("Data", 90), ("Código", 100), ("Decisão", 370), ("Quem", 170), ("Projeto", 90), ("Fonte", 168)], [
            ["ter 08/12", ("code", "DEC-0005"), "Trocar a esquina pelo espaço da galeria", "Você, Marina-demo", "PROJ-1", "SRC-0031 [doc]"],
            ["ter 08/12", ("code", "DEC-0004"), "Contratação temporária só depois da licença", "Você", "PROJ-1", "SRC-0031 [obs]"],
            ["sáb 05/12", ("code", "DEC-0003"), "Estreia do cardápio: 70% clássicas", "Marina-demo", "PROJ-2", "SRC-0027 [obs]"],
            ["qui 03/12", ("code", "DEC-0002"), "Forno principal será a lenha", "Você", "PROJ-1", "SRC-0022 [doc]"],
            ["dom 29/11", ("code", "DEC-0001"), ("muted", "Ponto novo na esquina (substituída -> DEC-0005)"), "Você, Marina-demo", "PROJ-1", "SRC-0019 [obs]"]], rh=40)
        mk(s, x - 14, fy + 290, 1)


@reg("conquistas", "D08", H=880)
def conquistas(s, fx, fy):
    H = 880
    with screen(s, "conquistas", "D08", fx, fy, H):
        x, y, w = app(s, "conquistas", fx, fy, H, "conquistas", "Conquistas", "por semana", [("Registrar  n", True)])
        y = label(s, x, y, w, "Semana de 07/12")
        yb = box(s, x, y, w, 70, "WIN-0002 · Fechamento de setembro conferido")
        s.t(x + 14, yb, "conferido, 2 ajustes · livra a abertura de multa", 12, TXT2)
        y = label(s, x, y + 90, w, "Semana de 30/11")
        yb = box(s, x, y, w, 70, "WIN-0001 · Manual de rotinas v1 publicado", "PROJ-3")
        s.t(x + 14, yb, "14 páginas, 6 rotinas · treino da equipe nova sai 3 semanas mais rápido", 12, TXT2)


@reg("linha", "D09", H=880)
def linha(s, fx, fy):
    H = 880
    with screen(s, "linha", "D09", fx, fy, H):
        x, y, w = app(s, "linha", fx, fy, H, "linha", "Linha do tempo", "os eventos, em linguagem de gente")
        cx = x
        for t_, k in [("todos", "blue"), ("tarefas", "gray"), ("decisões", "gray"), ("planejamento", "gray")]:
            cx += chip(s, cx, y, t_, k, size=12, h=24)["width"] + 6
        for t_ in ["portfólio", "foco"]:
            cx += xchip(s, cx, y + 2, t_)["width"] + 6
        mk(s, cx + 14, y + 12, 1)
        y = label(s, x, y + 44, w, "Hoje")
        y = rows(s, x, y, w, [(None, "09:03   agente fechou TASK-0010"), (None, "09:02   agente abriu PROP-0001")])
        y = label(s, x, y + 16, w, "Ontem")
        rows(s, x, y, w, [(None, "16:10   você mudou o prazo de TASK-0002")])


@reg("areas", "D10", H=880)
def areas(s, fx, fy):
    H = 880
    with screen(s, "areas", "D10", fx, fy, H):
        x, y, w = app(s, "areas", fx, fy, H, "portfolio", "Portfólio · Áreas", "Área e doc links são Core; as contagens vêm das extensões",
                      [("Nova área  n", True)])
        table(s, x, y, [("Área", 300), ("Processos", 200), ("Oportunidades", 240), ("Documentos", 248)], [
            [("bold", "Produção"), ("x", "1"), ("x", "2"), "3"], [("bold", "Atendimento"), ("x", "1"), ("x", "2"), "1"],
            [("bold", "Financeiro"), ("x", "1"), ("x", "2"), "2"]], rh=40)
        mk(s, x - 14, y + 50, 1)
        banner_strip(s, x, y + 180, w, "Lacuna: com o Portfólio desligado, onde a área é editada? Proposta: Configurações › Perfil › Áreas.", "blue")
        mk(s, x - 14, y + 197, 2)
