"""H: the extension platform, all Core: installed list, store, install, chains, disable, agent kit, developer mode."""
from __future__ import annotations

from lib import *  # noqa: F401,F403
from lib import EXT_BG  # noqa: F401

TABS = ["Instaladas", "Loja", "Criar com seu agente", "Modo desenvolvedor"]


def ext_tabs(s, x, y, active, w):
    cx = x
    for t_ in TABS:
        tw_ = s.tw(t_, 13) + 28
        if t_ == active:
            s.rect(cx, y + 25, tw_, 3, stroke=DARK, bg=DARK, r=False)
        s.t(cx + 14, y + 2, t_, 13, INK if t_ == active else MUTE)
        cx += tw_
    rule(s, x, x + w, y + 28)
    return y + 44


def behind(s, fx, fy, H):
    """The settings page dimmed under a dialog."""
    scrim(s, fx + SIDE, fy, FW - SIDE, H)


@reg("ext-instaladas", "H01", H=1000)
def ext_instaladas(s, fx, fy):
    H = 1000
    with screen(s, "ext-instaladas", "H01", fx, fy, H):
        x, y, w = settings(s, "ext-instaladas", fx, fy, H, "Extensões", "ligue só o que você usa")
        y = ext_tabs(s, x, y, "Instaladas", w)
        s.t(x, y, "OFICIAIS · VÊM COM O BRAIN", 10, MUTE)
        mk(s, x - 14, y + 6, 1)
        y += 20
        for k in META["order"]:
            e = EXT[k]
            toggle(s, x, y + 4, True)
            s.t(x + 44, y + 2, e["t"], 12, INK)
            s.t(x + 44 + s.tw(e["t"], 12) + 8, y + 3, k, 10, MUTE)
            dep = ", ".join(e.get("requires") or [])
            if dep:
                s.t(x + w, y + 3, "precisa de " + dep, 10, EXT_C, anchor="r")
            t_ = e["one"]
            while s.tw(t_, 10) > w - 60 and len(t_) > 8:
                t_ = t_[:-4].rstrip() + "..."
            s.t(x + 44, y + 19, t_, 10, MUTE)
            rule(s, x, x + w, y + 38)
            y += 42
        y += 14
        s.t(x, y, "DA COMUNIDADE E LOCAIS", 10, MUTE)
        mk(s, x - 14, y + 6, 2)
        y += 20
        for on, name, chip_, kind, sub, act in [
                (True, "Encomendas", "local, não listada", "gray", "declarativa · feita pelo seu agente", "Remover..."),
                (True, "Custo de receitas", "catálogo · comunidade", "blue", "v1.2.0 · fixada em a3f9c1e", "Atualizar para 1.3.0"),
                (False, "Diário do forno", "removida do catálogo", "red", "desligada em todas as máquinas: pedia rede sem declarar", "Exportar e remover"),
                (True, "meu-painel", "nativa local", "red", "acesso total · modo desenvolvedor", None)]:
            toggle(s, x, y + 4, on)
            s.t(x + 44, y + 2, name, 12, INK)
            c = chip(s, x + 44 + s.tw(name, 12) + 8, y, chip_, kind, size=10, h=18)
            s.t(c["x"] + c["width"] + 8, y + 3, sub, 10, MUTE)
            if act:
                btn(s, x + w, y - 2, act, anchor="r", h=24, size=11)
            if name == "Diário do forno":
                mk(s, x - 14, y + 10, 3)
            rule(s, x, x + w, y + 30)
            y += 36


@reg("ext-loja", "H02", H=880)
def ext_loja(s, fx, fy):
    H = 880
    with screen(s, "ext-loja", "H02", fx, fy, H):
        x, y, w = settings(s, "ext-loja", fx, fy, H, "Extensões", "o catálogo público BVLCQ/brain-extensions")
        y = ext_tabs(s, x, y, "Loja", w)
        s.field(x, y, 330, "buscar extensões...", size=12, h=30, placeholder=True)
        cx = x + 344
        for i, t_ in enumerate(["Todas", "Fontes", "Portfólio", "Relatórios", "Agenda", "Operação"]):
            cx += chip(s, cx, y + 5, t_, "blue" if i == 0 else "gray", size=11)["width"] + 6
        mk(s, x - 14, y + 15, 1)
        y += 50
        cw = (w - 2 * GAP) / 3
        for i, (t_, tier, kind, one, cap, act) in enumerate([
                ("Custo de receitas", "comunidade", "gray", "Calcula o custo de cada receita a partir dos insumos e avisa quando a margem cai.",
                 "lê: tarefas, pessoas · rede: api.precos-demo · rotina diária", "Instalar"),
                ("Diário do forno", "comunidade", "gray", "Registra temperatura e rendimento de cada fornada.", "lê: nada do Core · rede: nenhuma", "Instalar"),
                ("Pastas de oportunidade", "oficial", "blue", "Pasta e one-pager no Drive para cada oportunidade.",
                 "precisa de Oportunidades e Google · porta no Drive", "Vem com o Brain")]):
            bx = x + i * (cw + GAP)
            s.rect(bx, y, cw, 230, stroke=EDGE, bg=WHITE)
            s.t(bx + 14, y + 14, t_, 13, INK)
            chip(s, bx + cw - 12, y + 12, tier, kind, size=10, h=18, anchor="r")
            para(s, bx + 14, y + 44, one, int((cw - 28) / 6.4), 11, TXT2)
            s.t(bx + 14, y + 120, "CAPACIDADES (GERADAS)", 9, MUTE)
            para(s, bx + 14, y + 136, cap, int((cw - 28) / 6.2), 11, INK)
            btn(s, bx + 14, y + 190, act, primary=(act == "Instalar"))
        mk(s, x + w + 12, y + 140, 2)
        y += 254
        para(s, x, y, "Também dá para instalar uma declarativa de uma pasta local ou de um endereço Git: ela entra como local, não listada.", 120, 12, TXT2)
        btn(s, x, y + 30, "Instalar de pasta ou Git...")
        mk(s, x - 14, y + 8, 3)


@reg("ext-instalar", "H03", H=900)
def ext_instalar(s, fx, fy):
    H = 900
    with screen(s, "ext-instalar", "H03", fx, fy, H):
        x, y, w = settings(s, "ext-instalar", fx, fy, H, "Extensões", "")
        behind(s, fx, fy, H)
        dx, dw = fx + SIDE + 40, FW - SIDE - 80
        yy = dialog(s, dx, fy + 60, dw, 640, "Instalar Custo de receitas · v1.2.0 · comunidade", "Esc")
        cw = (dw - 40 - GAP) / 2
        for i, (t_, lines_, warn) in enumerate([
                ("O que ela lê", ["tarefas · pessoas · originais do tipo documento", "notas, 1:1 e itens privados: nunca (R6)"], "escopo sensível"),
                ("O que ela escreve", ["só registros REC- (dela), pelos comandos dela", "sem SQL, sem tabelas do Core (R5)"], None),
                ("Rede", ["api.precos-demo.example (https)", "envia nomes de insumos · recebe preços"], None),
                ("Rotinas e portas", ["rotina diária depois do Auto-sync · sem portas", "rotinas nunca aprovam nem publicam (R7)"], None)]):
            bx, by = dx + 20 + (i % 2) * (cw + GAP), yy + (i // 2) * 120
            s.rect(bx, by, cw, 104, stroke=EDGE, bg=WHITE)
            s.t(bx + 14, by + 12, t_, 13, INK)
            if warn:
                chip(s, bx + cw - 12, by + 10, warn, "yellow", size=10, h=18, anchor="r")
            s.t(bx + 14, by + 42, lines_[0], 12, INK)
            s.t(bx + 14, by + 68, lines_[1], 11, MUTE)
        mk(s, dx - 14, yy + 20, 1)
        mk(s, dx - 14, yy + 150, 2)
        yy += 250
        s.rect(dx + 20, yy, dw - 40, 96, stroke=ACCENT["green"][0], bg=ACCENT["green"][1])
        s.t(dx + 34, yy + 12, "Checagens que já passaram (por máquina, sem aprovação humana)", 13, INK)
        para(s, dx + 34, yy + 38, "sem código executável · commit fixo + digest · sem dados reais · nomes e prefixo únicos · funciona em "
             "macOS, Linux e Windows · toda escrita tem desfazer · skill sem URLs fora dos hosts", 140, 11, TXT2)
        mk(s, dx - 14, yy + 30, 3)
        yy += 116
        field(s, dx + 20, yy, 260, "Para liberar a rede, digite ok", "ok")
        mk(s, dx - 14, yy + 30, 4)
        rule(s, dx, dx + dw, fy + 60 + 640 - 56)
        buttons(s, dx + dw - 20, fy + 60 + 640 - 44, ["Cancelar", ("Instalar e ligar  Cmd+Enter", True)], anchor="r")


@reg("ext-cadeia", "H04", H=880)
def ext_cadeia(s, fx, fy):
    H = 880
    with screen(s, "ext-cadeia", "H04", fx, fy, H):
        settings(s, "ext-cadeia", fx, fy, H, "Extensões", "")
        behind(s, fx, fy, H)
        dx, dw = fx + SIDE + 130, 760
        yy = dialog(s, dx, fy + 80, dw, 640, "Ligar Pastas de oportunidade no Drive", "Esc")
        s.t(dx + 20, yy, "Ela precisa de outras duas. Vamos ligar nesta ordem:", 13, INK)
        mk(s, dx - 14, yy + 6, 1)
        yy = steps(s, dx + 20, yy + 30, [("ok", "Google (pelo seu agente)", "já ligada"), ("wait", "Oportunidades", "será ligada"),
                                        ("wait", "Pastas de oportunidade no Drive", "será ligada")], w=dw - 40) + 12
        yb = box(s, dx + 20, yy, dw - 40, 90, "Permissões somadas")
        para(s, dx + 34, yb - 4, "lê oportunidades, planejamento e perguntas · usa as ferramentas Drive e Docs do agente · rotina no Auto-sync · porta no Drive", 100, 11, TXT2)
        mk(s, dx - 14, yy + 20, 2)
        yy += 106
        yb = box(s, dx + 20, yy, dw - 40, 140, "Porta: consentimento")
        field(s, dx + 34, yb - 6, dw - 68, "Pasta raiz", "link da pasta no Drive")
        s.t(dx + 34, yb + 58, "Ao ligar, o agente cria e sincroniza sozinho. Fechar e renomear continuam pedindo você.", 11, TXT2)
        mk(s, dx - 14, yy + 20, 3)
        rule(s, dx, dx + dw, fy + 80 + 640 - 56)
        buttons(s, dx + dw - 20, fy + 80 + 640 - 44, ["Cancelar", ("Ligar as 2  Cmd+Enter", True)], anchor="r")


@reg("ext-desligar", "H05", H=880)
def ext_desligar(s, fx, fy):
    H = 880
    with screen(s, "ext-desligar", "H05", fx, fy, H):
        settings(s, "ext-desligar", fx, fy, H, "Extensões", "")
        behind(s, fx, fy, H)
        dx, dw = fx + SIDE + 130, 760
        yy = dialog(s, dx, fy + 80, dw, 560, "Desligar Google (pelo seu agente)?", "Esc")
        s.t(dx + 20, yy, "Estas dependem dela e serão desligadas antes:", 13, INK)
        mk(s, dx - 14, yy + 6, 1)
        yy = rows(s, dx + 20, yy + 24, dw - 40, [(None, "Pastas de oportunidade no Drive", "precisa de Google")]) + 16
        s.t(dx + 20, yy, "Vão continuar ligadas, mas com menos:", 13, INK)
        mk(s, dx - 14, yy + 6, 2)
        yy = rows(s, dx + 20, yy + 24, dw - 40, [(None, "Foco", "só o modo ICS"), (None, "Relatórios", "só a pasta local")]) + 16
        yy = banner_strip(s, dx + 20, yy, dw - 40, "Nenhum dado é apagado. Fontes Google ficam paradas e voltam ao religar.", "blue")
        mk(s, dx - 14, yy - 27, 3)
        rule(s, dx, dx + dw, fy + 80 + 560 - 56)
        buttons(s, dx + dw - 20, fy + 80 + 560 - 44, ["Cancelar", ("Desligar as 2", True)], anchor="r")


@reg("ext-criar", "H06", H=900)
def ext_criar(s, fx, fy):
    H = 900
    with screen(s, "ext-criar", "H06", fx, fy, H):
        x, y, w = settings(s, "ext-criar", fx, fy, H, "Extensões", "o Brain ensina o formato ao seu agente")
        y = ext_tabs(s, x, y, "Criar com seu agente", w)
        hw = (w - GAP) / 2
        yb = box(s, x, y, hw, 190, "1. Peça ao seu agente")
        s.rect(x + 14, yb, hw - 28, 70, stroke=LINE, bg=SOFT)
        para(s, x + 26, yb + 10, "Quero controlar as encomendas do balcão no Brain: cliente, data de retirada, itens e sinal pago.", 52, 12, INK)
        s.t(x + 14, yb + 84, "o agente já tem a skill do formato", 11, MUTE)
        mk(s, x - 14, y + 18, 1)
        yb = box(s, x + hw + GAP, y, hw, 190, "2. Validação")
        steps(s, x + hw + GAP + 14, yb - 4, [("ok", "Manifesto e schemas"), ("ok", "Sem código executável"), ("ok", "Só componentes do Brain"),
                                             ("ok", "Toda ação tem tecla e desfazer"), ("ok", "Sem dados reais · sem caminho de um SO só")])
        mk(s, x + w + 12, y + 18, 2)
        y += 210
        yb = box(s, x, y, hw, 190, "3. Prévia")
        s.rect(x + 14, yb, hw - 28, 90, stroke=EDGE, bg=SOFT, dashed=True)
        s.tm(x + hw / 2, yb + 45, "Encomendas numa instância descartável com a padaria demo", 11, MUTE, anchor="c")
        btn(s, x + 14, yb + 104, "Abrir prévia")
        mk(s, x - 14, y + 18, 3)
        yb = box(s, x + hw + GAP, y, hw, 190, "4. Instalar ou publicar")
        buttons(s, x + hw + GAP + 14, yb, [("Instalar como local", True), "Publicar no catálogo..."])
        para(s, x + hw + GAP + 14, yb + 44, "publicar: o agente abre a PR no catálogo; entra sozinha se a validação passar", 56, 11, MUTE)
        mk(s, x + w + 12, y + 18, 4)


@reg("ext-dev", "H07", H=880)
def ext_dev(s, fx, fy):
    H = 880
    with screen(s, "ext-dev", "H07", fx, fy, H):
        x, y, w = settings(s, "ext-dev", fx, fy, H, "Extensões", "Ruby seu, para uso próprio")
        y = ext_tabs(s, x, y, "Modo desenvolvedor", w)
        y = banner_strip(s, x, y, w, "Garantias suspensas: meu-painel tem acesso total ao processo.", "red")
        yb = box(s, x, y, w, 140, "Modo desenvolvedor")
        toggle(s, x + 14, yb, True, "Ligado")
        para(s, x + 14, yb + 30, "Extensões nativas rodam dentro do Brain com acesso total e não passam pelas regras duras. Use só código seu. "
             "Para ligar: digite ok.", 120, 12, TXT2)
        mk(s, x - 14, y + 18, 1)
        y += 156
        yb = box(s, x, y, w, 90, "Pasta")
        s.t(x + 14, yb, "<pasta de dados do Brain>/extensions-dev/", 12, INK, family=8)
        s.t(x + 14, yb + 24, "não adiciona gems · erro no boot -> modo seguro sem ela", 11, MUTE)
        mk(s, x - 14, y + 18, 2)
        y += 106
        yb = box(s, x, y, w, 76, "Nativas encontradas")
        toggle(s, x + 14, yb, True, "meu-painel")
        s.t(x + 140, yb + 2, "API de extensão 1.0 · 1 aviso de API privada", 11, MUTE)
        mk(s, x - 14, y + 18, 3)
        y += 92
        yb = box(s, x, y, w, 86, "Nas atualizações")
        para(s, x + 14, yb - 4, "estado salvo · pré-carga sem banco e sem rede · o Core sobe sozinho · religam uma a uma · a que falhar fica "
             "desligada com o erro e pedir ao agente para corrigir", 120, 11, TXT2)
        mk(s, x - 14, y + 18, 4)


@reg("ext-off", "H08", H=880)
def ext_off(s, fx, fy):
    H = 880
    with screen(s, "ext-off", "H08", fx, fy, H):
        x, y, w = app(s, "ext-off", fx, fy, H, "inicio", "Foco", "link antigo para /foco com a extensão desligada")
        bx, bw = x + w / 2 - 280, 560
        s.rect(bx, y + 80, bw, 190, stroke=EXT_C, bg=WHITE, dashed=True, sw=2)
        s.tm(bx + bw / 2, y + 116, "Esta área vem da extensão Foco, que está desligada.", 15, INK, anchor="c")
        s.tm(bx + bw / 2, y + 148, "Seus planos e blocos estão guardados. Ligar de novo traz tudo de volta.", 12, TXT2, anchor="c")
        buttons(s, bx + bw / 2 - 130, y + 186, [("Ligar Foco", True), "Voltar ao Início  Esc"])
        mk(s, bx - 14, y + 110, 1)
