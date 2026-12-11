"""A: the guide frames: how to read the board, the Core, the extensions and their graph, the matrix, the gaps."""
from __future__ import annotations

import lib
from lib import *  # noqa: F401,F403
from lib import EXT_BG, LATER_C  # noqa: F401

DOCS = {
    "a-ler": ("Como ler este board", "A legenda, as notas e de onde vem cada detalhe."),
    "a-core": ("O Core", "O que sempre existe: fronteira de segurança, base compartilhada e loop diário (N-01)."),
    "a-ext": ("As 12 extensões oficiais e o grafo", "O que cada uma faz, onde entra no app e de quem depende (N-02, N-07)."),
    "a-matriz": ("Matriz: extensões × telas", "Calculada: cada tela foi desenhada com e sem cada extensão; se mudou, ela mexe ali."),
    "a-lacunas": ("Lacunas encontradas", "O que apareceu ao desenhar e ainda não tem resposta nos docs, com uma proposta para cada."),
}
for k, (t_, what) in DOCS.items():
    lib.BY_ID[k] = dict(id=k, t=t_, own="doc", ext=None, route="guia", key=None, rulings="", what=what, who="", off="", notes=[], keys=[], points=[])

CODE_OF = {}  # filled by build order; screen id -> code, for the matrix


def doc_frame(s, sid, code_, fx, fy, H):
    return screen(s, sid, code_, fx, fy, H)


@reg("a-ler", "A01", H=900)
def a_ler(s, fx, fy):
    H = 900
    with screen(s, "a-ler", "A01", fx, fy, H):
        x, y, w = fx + 50, fy + 40, FW - 100
        s.t(x, y, "Como ler este board", 26, INK)
        y += 56
        bw = (w - 2 * GAP) / 3
        for i, (t_, col, dashed, body) in enumerate([
                ("CORE", CORE_C, False, "Borda azul na tela e etiqueta azul. Sempre existe: segurança, base compartilhada e o loop diário."),
                ("EXTENSÃO", EXT_C, True, "Borda laranja na tela, caixas tracejadas laranja dentro das telas do Core. Some quando a extensão é desligada, "
                 "sem deixar buraco; os dados ficam guardados."),
                ("DEPOIS DO 3.0", LATER_C, True, "Cinza tracejado. Extensões previstas para depois (N-11): Time, transcrição de mídia, decisor "
                 "local, outros provedores de memória.")]):
            bx = x + i * (bw + GAP)
            s.rect(bx, y, bw, 180, stroke=col, bg=EXT_BG if col == EXT_C else WHITE, dashed=dashed, sw=3)
            tag(s, bx + 14, y - 9, t_, col, anchor="l")
            para(s, bx + 16, y + 24, body, int((bw - 32) / 7), 13, INK)
        y += 220
        s.t(x, y, "Em cada tela", 18, INK)
        y += 34
        bx = x
        s.oval(bx, y, 26, 26, stroke=NOTE, bg=NOTE)
        s.tm(bx + 13, y + 13, "1", 13, WHITE, anchor="c")
        para(s, bx + 40, y + 2, "Marcadores rosa numerados ficam sobre a tela. A nota com o mesmo número fica na coluna à direita da tela; a cor do "
             "círculo da nota diz se o ponto é Core (azul), extensão (laranja) ou depois (cinza).", 150, 13, TXT2)
        y += 60
        para(s, x, y, "Acima de cada tela: o código, o nome, o dono, a rota, a tecla e os rulings, e o que a tela faz e quem usa. Abaixo das notas: "
             "o que acontece sem a extensão, quais extensões inserem algo ali (calculado) e os atalhos.", 160, 13, TXT2)
        y += 70
        s.t(x, y, "Regras de leitura", 18, INK)
        y += 34
        for ln in ["Teclas aparecem como Cmd+K no macOS e Ctrl+K no Windows e no Linux. O Brain 3 funciona igual nos três (N-10).",
                   "Nenhuma tela mostra comando de terminal (L-07). Botões de extensão são tracejados laranja; botões do Core são normais.",
                   "Dados fictícios da padaria Forno & Farinha (A-07). Nenhum dado real.",
                   "Fonte de cada detalhe: spec/04 (telas), spec/11 (extensões), spec/05 a 09, design/keyboard.md, design/ui-style.md e as "
                   "decisões A a N. O que os docs não definem está marcado e listado em A05 · Lacunas."]:
            s.oval(x, y + 6, 6, 6, stroke=INK, bg=INK)
            y = para(s, x + 16, y, ln, 150, 13, INK) + 8


@reg("a-core", "A02", H=900)
def a_core(s, fx, fy):
    H = 900
    with screen(s, "a-core", "A02", fx, fy, H):
        x, y, w = fx + 50, fy + 40, FW - 100
        s.t(x, y, "O Core: sempre presente", 26, INK)
        para(s, x, y + 40, "Uma feature é Core quando faz parte da fronteira de segurança (presença, portões, Outbound, segredos, um escritor), "
             "quando duas ou mais extensões dependem dela, ou quando é o loop diário de todo usuário (N-01).", 150, 13, TXT2)
        y += 100
        bw = (w - GAP) / 2
        boxes = [("Dados e confiança", "um só escritor e eventos · códigos · proveniência · comandos com CLI e MCP · presença e tokens · portões, "
                  "retransmissão e desfazer · Outbound e registro de egress · segredos · busca e Ir para"),
                 ("Interface", "shell, registro de navegação, teclado, temas, celular · atividade e toasts · jobs ao vivo · Início · Revisão · "
                  "perguntas · O que o agente fez sozinho · Configurações e Saúde · leitor e zona de soltar · linha do tempo · Novidades"),
                 ("Trabalho do dia", "tarefas · duplicadas · pessoas · áreas · decisões · conquistas e fechamento rico · planejamento · "
                  "exportações locais (goal incluído) · perfil · turnos · brief diário · /ask"),
                 ("Entrada", "caixa de entrada, originais e artefatos · pipeline · snapshot antes do uso · framework de Fontes · watchers e "
                  "autonomia · doc links · texto de PDF"),
                 ("Agentes", "conectar agentes · skills · Auto-sync · hook de recall · rotinas do usuário"),
                 ("Memória (contrato)", "recall roteado · rótulos · não consta · bancos de memória e conhecimento · modo nenhum · dossiê"),
                 ("Portas (contrato)", "contrato e executor de portas · backup e restauração locais · sugestões no GitHub com guarda de texto público"),
                 ("Plataforma de extensões", "runtime declarativo · registro e pontos de extensão · Loja · kit para agentes · modo desenvolvedor · "
                  "validação · kill switch")]
        for i, (t_, body) in enumerate(boxes):
            bx, by = x + (i % 2) * (bw + GAP), y + (i // 2) * 150
            s.rect(bx, by, bw, 134, stroke=CORE_C, bg=CORE_BG, sw=2)
            s.t(bx + 16, by + 14, t_, 15, INK)
            para(s, bx + 16, by + 42, body, int((bw - 32) / 6.8), 12, TXT2)
        y += 4 * 150 + 10
        para(s, x, y, "Também é Core: instalador, ícone, app instalável (PWA, Q-12), serviço de login, wizard, atualizações, pacote de suporte e "
             "desinstalação, em macOS, Linux e Windows pelo WSL2 (N-10, Q-11).", 150, 13, INK)


@reg("a-ext", "A03", H=1420)
def a_ext(s, fx, fy):
    H = 1420
    with screen(s, "a-ext", "A03", fx, fy, H):
        x, y, w = fx + 50, fy + 40, FW - 100
        s.t(x, y, "As 12 extensões oficiais (vêm com o Brain)", 26, INK)
        y += 56
        bw = (w - 3 * GAP) / 4
        pos = {}
        for i, k in enumerate(META["order"]):
            e = EXT[k]
            bx, by = x + (i % 4) * (bw + GAP), y + (i // 4) * 196
            pos[k] = (bx, by, bw, 180)
            s.rect(bx, by, bw, 180, stroke=EXT_C, bg=EXT_BG, dashed=True, sw=2)
            s.t(bx + 14, by + 12, e["t"], 13, INK)
            s.t(bx + 14, by + 32, k + " · " + e["kind"], 10, EXT_C)
            yy = para(s, bx + 14, by + 52, e["one"], int((bw - 28) / 6.2), 11, TXT2)
            req = e.get("requires") or []
            enh = e.get("enhances") or []
            if req:
                s.t(bx + 14, by + 180 - 44, "precisa de: " + ", ".join(req), 10, INK)
            if enh:
                s.t(bx + 14, by + 180 - 26, "melhor com: " + ", ".join(enh), 10, MUTE)
            if e.get("provides"):
                s.t(bx + 14, by + 180 - 26, "fornece: " + e["provides"], 10, MUTE)
        y += 3 * 196 + 20
        s.t(x, y, "Grafo de dependências", 18, INK)
        y += 36
        # graph: boxes in a row, arrows for requires (solid) and enhances (dashed)
        gw, gh = 190, 44
        nodes = {"processes": (x, y + 70), "opportunities": (x + 260, y + 70), "opportunity_drive": (x + 520, y + 70),
                 "google": (x + 780, y + 70), "focus": (x + 780, y + 180), "reports": (x + 520, y + 180),
                 "hindsight": (x, y + 180), "core_ask": (x + 260, y + 180)}
        for k, (nx, ny) in nodes.items():
            if k == "core_ask":
                s.rect(nx, ny, gw, gh, stroke=CORE_C, bg=CORE_BG, sw=2)
                s.tm(nx + gw / 2, ny + gh / 2, "Core · /ask e hook de recall", 11, INK, anchor="c")
            else:
                s.rect(nx, ny, gw, gh, stroke=EXT_C, bg=EXT_BG, dashed=True, sw=2)
                s.tm(nx + gw / 2, ny + gh / 2, k, 12, INK, anchor="c")

        def edge(a, b, label_, dashed):
            ax, ay = nodes[a]
            bx_, by_ = nodes[b]
            if ay == by_:
                if bx_ < ax:   # target on the left: leave from the left edge, arrive at its right edge
                    x1, y1, x2, y2 = ax, ay + gh / 2, bx_ + gw, by_ + gh / 2
                else:
                    x1, y1, x2, y2 = ax + gw, ay + gh / 2, bx_, by_ + gh / 2
            else:
                x1, y1, x2, y2 = ax + gw / 2, ay, bx_ + gw / 2, by_ + gh
            s.line([(x1, y1), (x2, y2)], stroke=DARK, sw=2, dashed=dashed)
            hx = -1 if x2 < x1 else 1
            if ay == by_:
                s.line([(x2, y2), (x2 - 9 * hx, y2 - 5)], stroke=DARK, sw=2)
                s.line([(x2, y2), (x2 - 9 * hx, y2 + 5)], stroke=DARK, sw=2)
                s.t((x1 + x2) / 2, y1 - 20, label_, 10, TXT2, anchor="c")
            else:
                s.line([(x2, y2), (x2 - 5, y2 + 9)], stroke=DARK, sw=2)
                s.line([(x2, y2), (x2 + 5, y2 + 9)], stroke=DARK, sw=2)
                s.t(x2 + 10, (y1 + y2) / 2 - 6, label_, 10, TXT2)

        edge("opportunity_drive", "opportunities", "requires", False)
        edge("opportunity_drive", "google", "requires", False)
        edge("opportunities", "processes", "enhances", True)
        edge("focus", "google", "enhances", True)
        s.line([(x + 260, y + 202), (x + gw, y + 202)], stroke=DARK, sw=2, dashed=True)
        s.line([(x + gw, y + 202), (x + gw + 9, y + 197)], stroke=DARK, sw=2)
        s.line([(x + gw, y + 202), (x + gw + 9, y + 207)], stroke=DARK, sw=2)
        s.t(x + gw + 8, y + 232, "requires_capability memory.recall (ou modo nenhum)", 10, TXT2)
        s.line([(x + 520 + gw, y + 202), (x + 780, y + 115)], stroke=DARK, sw=2, dashed=True)
        s.t(x + 520 + gw + 10, y + 168, "enhances", 10, TXT2)
        para(s, x, y + 266, "Linha cheia = requires (não liga sem). Tracejada = enhances (a parte extra só aparece com a outra ligada). Rotinas "
             "rodam em ordem topológica: google -> opportunities -> opportunity_drive. brain2_import liga, antes de importar, as extensões que "
             "guardam dados importados.", 170, 11, MUTE)
        y += 320
        s.t(x, y, "Depois do 3.0 e feitas por usuários", 18, INK)
        y += 34
        items = [(v["t"], v["one"], LATER_C) for v in META["later"].values()] + \
                [(v["t"], v["one"] + " (" + v["kind"] + ")", EXT_C) for v in META["community"].values()]
        bw2 = (w - 3 * GAP) / 4
        for i, (t_, one, col) in enumerate(items[:8]):
            bx, by = x + (i % 4) * (bw2 + GAP), y + (i // 4) * 120
            s.rect(bx, by, bw2, 106, stroke=col, bg=WHITE, dashed=True, sw=2)
            s.t(bx + 12, by + 10, t_, 12, INK)
            para(s, bx + 12, by + 32, one, int((bw2 - 24) / 6.2), 10, TXT2)


@reg("a-matriz", "A04", H=700)
def a_matriz(s, fx, fy):
    H = 700
    with screen(s, "a-matriz", "A04", fx, fy, H):
        x, y, w = fx + 50, fy + 40, FW - 100
        s.t(x, y, "Matriz: extensões × telas (calculada)", 26, INK)
        para(s, x, y + 40, "Cada tela foi desenhada com todas as extensões ligadas e, depois, sem uma delas. Se o conteúdo mudou, a extensão mexe "
             "nela. O menu lateral fica fora da comparação. Códigos das telas como neste board.", 150, 13, TXT2)
        y += 96
        names = {sc["id"]: sc["code"] for sc in lib.SCREENS}
        names.update({sid: sid for sid in lib.BY_ID if sid not in names})
        data = []
        for k in META["order"] + ["encomendas"]:
            m = META["matrix"][k]
            own = ", ".join(names.get(i, i) for i in m["own"]) or "-"
            touch = ", ".join(names.get(i, i) for i in m["touch"]) or "-"
            data.append((k, own, touch))
        s.rect(x, y, w, 28, stroke=LINE, bg=BAR, r=False)
        s.t(x + 10, y + 8, "EXTENSÃO", 10, MUTE)
        s.t(x + 200, y + 8, "É DONA DE", 10, MUTE)
        s.t(x + 420, y + 8, "INSERE ALGO EM", 10, MUTE)
        y += 28
        for i, (k, own, touch) in enumerate(data):
            lines_ = wrap(touch, 92)
            ol = wrap(own, 26)
            rh = max(len(lines_), len(ol)) * 18 + 16
            s.rect(x, y, w, rh, stroke=LINE, bg=WHITE if i % 2 == 0 else SOFT, r=False)
            s.t(x + 10, y + 8, k, 12, EXT_C)
            for j, ln in enumerate(ol):
                s.t(x + 200, y + 8 + j * 18, ln, 12, INK)
            for j, ln in enumerate(lines_):
                s.t(x + 420, y + 8 + j * 18, ln, 12, INK)
            y += rh


@reg("a-lacunas", "A05", H=800)
def a_lacunas(s, fx, fy):
    H = 800
    with screen(s, "a-lacunas", "A05", fx, fy, H):
        x, y, w = fx + 50, fy + 40, FW - 100
        s.t(x, y, "Lacunas encontradas ao desenhar", 26, INK)
        para(s, x, y + 40, "Cada lacuna virou uma pergunta aberta em docs/plan/QUESTIONS.md, com a proposta como padrão até você responder. "
             "Decididas em 11/12: Q-11 Windows pelo WSL2; Q-12 ícone + navegador + app instalável (PWA), sem Electron.", 150, 13, TXT2)
        y += 90
        gaps = [
            ("Q-13 Áreas sem lar no Core", "Área é Core (N-01), mas a tela de Áreas é uma aba do Portfólio, que é extensão.",
             "Um só editor em Configurações › Perfil › Áreas; a aba do Portfólio lista e leva até lá.", "D10, G03"),
            ("Q-14 /ask sem tela", "É Core, mas a tabela de áreas do spec 04 não diz onde se pergunta.",
             "Ir para › Perguntar ao Brain, com um painel de resposta rotulado por perna.", "C08"),
            ("Q-15 Relatórios sem rota", "reports registra exportações, mas não diz onde o dono as vê.", "Página /relatorios em Mais, registrada pela extensão.", "F02"),
            ("Q-16 Importar depois do wizard", "Configurações não tem seção para importar mais tarde.",
             "Configurações › Instância › Importar do Brain 2, registrada por brain2_import.", "I13, G16"),
            ("Q-17 Busca e extensão desligada", "Os dados ficam (R14), mas não está dito se aparecem no Ir para.",
             "Ficam fora da busca; um código exato abre a tela de área desligada.", "B02, H08"),
            ("Q-18 Revisão ao desligar", "Itens pendentes da extensão somem da fila sem aviso?",
             "O diálogo de desligar conta os itens; eles somem e voltam ao religar.", "C04, H05"),
            ("Q-19 Porta ao religar", "Volta ligada ou pede o consentimento de novo?", "Pede de novo: consentimento de porta não sobrevive a desligar.", "G10"),
            ("Q-20 Mostrar no Finder", "Texto de macOS no spec 04; N-10 pede OS-agnostic.", "Mostrar na pasta, o mesmo rótulo nos três SOs.", "D03"),
            ("Q-21 Teclas de páginas de extensão", "Só existem 1-7.", "Páginas de extensão nunca tomam número; ficam em Mais e no Ir para.", "F01"),
            ("Q-22 Celular sem caminho", "O Brain escuta só em 127.0.0.1; não está dito como o celular chega.",
             "No 3.0, nenhum: o layout estreito serve janelas pequenas; acesso pelo celular vira extensão futura.", "B05"),
        ]
        cols = [(" #", 40), ("Pergunta", 250), ("O que falta", 330), ("Proposta", 380), ("Onde", w - 1000)]
        s.rect(x, y, w, 28, stroke=LINE, bg=BAR, r=False)
        cx = x
        for lab_, cw in cols:
            s.t(cx + 10, y + 8, lab_.upper(), 10, MUTE)
            cx += cw
        y += 28
        for i, (t_, miss, prop, where) in enumerate(gaps, 1):
            cells = [[str(i)], wrap(t_, 30), wrap(miss, 44), wrap(prop, 52), wrap(where, 14)]
            rh = max(len(c) for c in cells) * 18 + 18
            s.rect(x, y, w, rh, stroke=LINE, bg=WHITE if i % 2 else SOFT, r=False)
            cx = x
            for (lab_, cw), c in zip(cols, cells):
                for j, ln in enumerate(c):
                    s.t(cx + 10, y + 9 + j * 18, ln, 12, INK)
                cx += cw
            y += rh
