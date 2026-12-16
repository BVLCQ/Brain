// Registros e extensões de leitura (protótipo clicável, P-01): Decisões, Conquistas, Linha do tempo, Foco, Relatórios
// e Encomendas. Cada tela tem 4 ou 5 versões com os mesmos dados e a mesma cópia; só muda a estrutura.
// Regras seguidas:
// - Decisões (C-02): data, código, decisão, quem, projeto, fonte e proveniência; substituir pede motivo (portão
//   reason) e a antiga fica riscada com "→ DEC-…"; nada se apaga.
// - Conquistas (D-02): por semana, resultado e impacto; muitas nascem do fechamento rico do agente.
// - Linha do tempo (C-06): eventos por dia, filtros por tipo, projeto e pessoa; tipos de extensão só ganham filtro
//   com ela ligada, mas os eventos dela continuam listados (imutáveis).
// - Foco (J-01, B-14, D-10, ADR-0007, Q-01): extensão `focus`. O modelo encaixa tarefas com prazo e esforço nos turnos,
//   em volta do ocupado. Aprovar é uma porta: o payload exato e o digest. Mexer cria um rascunho novo. O agente grava
//   pela conexão dele (modo Agente só com `google` ligada); o ICS funciona sem nada. O Brain nunca entra no Google.
// - Relatórios (O-03, N-02, N-03, N-08, J-03): extensão `reports`, em /relatorios sob Mais: a lista, abrir um,
//   exportar em Markdown ou HTML, na pasta local ou no Drive (pelo agente); o novo substitui o anterior.
// - Encomendas (N-03, R1, R3, R5, R10, R14): extensão declarativa feita pelo agente do dono, local e não listada:
//   lista, quadro, detalhe e formulário montados com componentes do Brain; capacidades geradas do manifesto.
// - Extensão desligada (O-05): a página diz que a área está desligada, com "Ligar" (#/ext-instaladas).
// Fora daqui, por regra: Mensagens (J-02), área Time (I-01), qualquer login do Google (Q-01).
(function () {
  "use strict";
  var e = Proto.esc;

  // ---------- dados extras desta tela (chaves novas, prefixo rg_) ----------
  Object.assign(window.DADOS_INICIAIS, {
    rg_fonte_decisao: { "DEC-0005": "SRC-0031", "DEC-0004": "SRC-0031", "DEC-0003": "SRC-0029", "DEC-0002": "SRC-0027", "DEC-0001": "SRC-0024" },
    rg_origem_conquista: {
      "WIN-0001": { por: "agente", de: "PROJ-3.1" },
      "WIN-0002": { por: "voce", de: null }
    },
    // O livro-razão dos dias anteriores (o de hoje vem de `atividade`). cod: o registro do evento.
    rg_eventos: [
      { dia: -1, hora: "16:10", tipo: "tarefas", quem: "voce", texto: "Mudou o prazo de “Montar cardápio com precificação”", cod: "TASK-0002", projeto: "PROJ-2", pessoas: [] },
      { dia: -1, hora: "08:30", tipo: "foco", quem: "agente", texto: "Propôs o plano de foco da semana", cod: "FOCUS-0001", projeto: null, pessoas: [] },
      { dia: -2, hora: "17:40", tipo: "conquistas", quem: "voce", texto: "Registrou “Fechamento de setembro conferido”", cod: "WIN-0002", projeto: null, pessoas: ["sonia-demo"] },
      { dia: -2, hora: "10:05", tipo: "portfolio", quem: "agente", texto: "Sugeriu ICE para “Planilha de pedidos antecipados”", cod: "OPP-0002", projeto: null, pessoas: [] },
      { dia: -3, hora: "15:22", tipo: "tarefas", quem: "agente", texto: "Criou “Revisar orçamento da reforma da galeria” (Caio-demo deve)", cod: "TASK-0008", projeto: "PROJ-1", pessoas: ["caio-demo"] },
      { dia: -3, hora: "15:20", tipo: "decisoes", quem: "agente", texto: "Registrou “Trocar a esquina pelo espaço da galeria” (substitui DEC-0001)", cod: "DEC-0005", projeto: "PROJ-1", pessoas: ["marina-demo"] },
      { dia: -3, hora: "15:20", tipo: "decisoes", quem: "agente", texto: "Registrou “Contratação temporária só depois da licença”", cod: "DEC-0004", projeto: "PROJ-1", pessoas: [] },
      { dia: -3, hora: "15:05", tipo: "documentos", quem: "auto-sync", texto: "Leu “Reunião de números do ponto novo”", cod: "SRC-0031", projeto: "PROJ-1", pessoas: ["marina-demo", "heitor-demo"] },
      { dia: -4, hora: "10:15", tipo: "conquistas", quem: "agente", texto: "Fechou PROJ-3.1 com fechamento rico e registrou “Manual de rotinas v1 publicado”", cod: "WIN-0001", projeto: "PROJ-3", pessoas: ["heitor-demo"] },
      { dia: -5, hora: "18:02", tipo: "planejamento", quem: "marina-demo", texto: "Concluiu o entregável “Testes de receitas”", cod: "PROJ-2.1", projeto: "PROJ-2", pessoas: ["marina-demo"] },
      { dia: -6, hora: "11:02", tipo: "decisoes", quem: "agente", texto: "Registrou “Estreia do cardápio: 70% clássicas, 30% novas”", cod: "DEC-0003", projeto: "PROJ-2", pessoas: ["marina-demo"] },
      { dia: -6, hora: "11:00", tipo: "documentos", quem: "auto-sync", texto: "Leu “1:1 com Marina-demo”", cod: "SRC-0029", projeto: "PROJ-2", pessoas: ["marina-demo"] },
      { dia: -7, hora: "09:30", tipo: "tarefas", quem: "voce", texto: "Concluiu “Entrevistar Heitor-demo sobre fermentação natural”", cod: "TASK-0010", projeto: "PROJ-3", pessoas: ["heitor-demo"] },
      { dia: -8, hora: "14:00", tipo: "decisoes", quem: "voce", texto: "Registrou “Forno principal do novo ponto será a lenha”", cod: "DEC-0002", projeto: "PROJ-1", pessoas: [] },
      { dia: -12, hora: "17:00", tipo: "decisoes", quem: "voce", texto: "Registrou “Ponto novo fica na loja da esquina”", cod: "DEC-0001", projeto: "PROJ-1", pessoas: ["marina-demo", "caio-demo"] }
    ],
    // Foco: o turno da Rotina (B-14) e os blocos futuros de tarefas já fechadas, que o Auto-sync tirou sozinho (P-11);
    // voltou: true quando o dono desfez a remoção.
    rg_foco_turno: { inicio: 8, fim: 18 },
    rg_foco_orfaos: [{ tarefa: "TASK-0010", dia: 3, inicio: 15, fim: 16 }, { tarefa: "TASK-0001", dia: 4, inicio: 9, fim: 10.5 }],
    // Relatórios (extensão reports). ultima: dia da última versão (null = nunca gerado).
    rg_relatorios: [
      { id: "semana", tipo: "Semana", assunto: null, ultima: -4, hora: "18:00", destinos: ["pasta local"], formato: "html" },
      { id: "recap-novembro", tipo: "Recap", assunto: "novembro", ultima: -14, hora: "08:00", destinos: ["pasta local", "Drive"], formato: "html" },
      { id: "projeto-PROJ-1", tipo: "Projeto", assunto: "PROJ-1", ultima: -6, hora: "10:30", destinos: ["pasta local"], formato: "md" },
      { id: "pessoa-marina-demo", tipo: "Pessoa", assunto: "marina-demo", ultima: -10, hora: "17:15", destinos: ["pasta local"], formato: "md" },
      { id: "retrato", tipo: "Retrato do painel", assunto: null, ultima: null, hora: null, destinos: [], formato: "html" }
    ],
    rg_rel_rotina: { ativa: true, quando: "toda sexta, 18:00" },
    // Encomendas (extensão declarativa local, feita pelo agente do dono).
    rg_encomendas: [
      { id: "ENC-0001", cliente: "Dona Lurdes-demo", itens: "Bolo de fubá × 2", retirada: 2, hora: "09:00", sinal: true, valor: 96, etapa: "recebida", obs: "sem erva-doce" },
      { id: "ENC-0002", cliente: "Seu Abílio-demo", itens: "Pão de fermentação natural × 6", retirada: 0, hora: "17:00", sinal: false, valor: 108, etapa: "producao", obs: "" },
      { id: "ENC-0003", cliente: "Freguesa-demo", itens: "Torta de limão grande × 1", retirada: 4, hora: "15:00", sinal: true, valor: 85, etapa: "recebida", obs: "" },
      { id: "ENC-0004", cliente: "Buffet Sabor-demo", itens: "Cento de pão de queijo × 3", retirada: -1, hora: "07:30", sinal: true, valor: 270, etapa: "pronta", obs: "ligar antes de mandar" },
      { id: "ENC-0005", cliente: "Freguesa-demo", itens: "Bolo de aniversário 2 kg", retirada: -3, hora: "10:00", sinal: true, valor: 180, etapa: "retirada", obs: "" }
    ]
  });

  // ---------- comuns ----------
  var HOJE = new Date(); HOJE.setHours(12, 0, 0, 0);
  function pad(n) { return String(n).padStart(2, "0"); }
  function primeiraVez(c) { return !!(c.estado.sessao && c.estado.sessao.pessoa_id === "primeira-vez"); }
  function card(corpo, extra) { return '<section class="card bg-base-100 border border-base-300' + (extra ? " " + extra : "") + '"><div class="card-body gap-3">' + corpo + "</div></section>"; }
  function titulo2(t, dir) { return '<div class="flex flex-wrap items-center gap-2"><h2 class="text-lg font-semibold flex-1">' + e(t) + "</h2>" + (dir || "") + "</div>"; }
  function rotulo(t) { return '<p class="text-xs uppercase tracking-wider text-muted">' + e(t) + "</p>"; }
  function vazioCard(t, texto, acoes) {
    return '<section class="card bg-base-100 border border-base-300 max-w-2xl"><div class="card-body gap-3"><h2 class="text-lg font-semibold">' + e(t) + "</h2><p>" + e(texto) + '</p><div class="flex flex-wrap gap-2">' + (acoes || "") + "</div></div></section>";
  }
  function idSeguro(s) { return String(s).replace(/[^A-Za-z0-9_-]/g, "_"); }
  function abre(id) { return 'type="button" onclick="document.getElementById(\'' + idSeguro(id) + '\').showModal()"'; }
  function dialogo(id, t, corpo) {
    return '<dialog id="' + idSeguro(id) + '" class="modal"><div class="modal-box max-w-xl"><div class="flex items-center mb-3"><h2 class="text-lg font-semibold flex-1">' + e(t) + "</h2>" +
      '<form method="dialog"><button class="btn btn-ghost btn-sm btn-circle" aria-label="Fechar">✕</button></form></div>' + corpo +
      '</div><form method="dialog" class="modal-backdrop"><button>fechar</button></form></dialog>';
  }
  function fechaDialogo() { return '<form method="dialog" class="inline"><button class="btn btn-ghost btn-sm">Cancelar</button></form>'; }
  function campo(legenda, html, dica) { return '<fieldset class="fieldset"><legend class="fieldset-legend">' + e(legenda) + "</legend>" + html + (dica ? '<p class="label text-xs">' + e(dica) + "</p>" : "") + "</fieldset>"; }
  function pessoaLink(id) {
    if (id === "voce" || id === "você") return "Você";
    if (id === "agente") return "agente";
    if (id === "auto-sync") return "Auto-sync";
    return '<a class="link link-hover" data-ir="#/pessoa/' + e(id) + '">' + e(B.pessoa(id)) + "</a>";
  }
  function quem(lista) { return (lista || []).map(pessoaLink).join(", "); }
  function chipOu(cod) { return cod ? B.chip(cod) : '<span class="text-muted">—</span>'; }
  function anotar(s, autor, oQue, detalhe, tipo) { (s.atividade = s.atividade || []).push({ hora: "agora", quem: autor, o_que: oQue, detalhe: detalhe || "", tipo: tipo }); }
  function proximo(lista, prefixo) {
    var n = 0;
    (lista || []).forEach(function (x) { var m = String(x.id || "").match(/-(\d+)$/); if (m) n = Math.max(n, Number(m[1])); });
    return prefixo + "-" + String(n + 1).padStart(4, "0");
  }
  function hm(h) { var H = Math.floor(h + 1e-9), m = Math.round((h - H) * 60); if (m === 60) { H++; m = 0; } return pad(H) + ":" + pad(m); }
  function dur(min) { min = Math.round(min); var h = Math.floor(min / 60), m = min % 60; return h ? h + "h" + (m ? pad(m) : "") : m + " min"; }
  function dinheiro(v) { return "R$ " + Number(v || 0).toFixed(2).replace(".", ","); }
  function diaSemana(n) { var d = new Date(HOJE.getTime() + n * 86400000); return (d.getDay() + 6) % 7; }
  function segunda(n) { return n - diaSemana(n); }
  function rotuloSemana(seg) {
    var s0 = segunda(0), faixa = B.curta(seg) + " a " + B.curta(seg + 6);
    if (seg === s0) return "Esta semana · " + faixa;
    if (seg === s0 - 7) return "Semana passada · " + faixa;
    return "Semana de " + faixa;
  }
  // A área de uma extensão desligada (O-05): o mesmo texto do desenho H08.
  function desligada(c, nav, nome, guardado) {
    return B.moldura(c, nav, B.cabecalho(nome, "") +
      '<section class="card bg-base-100 border border-dashed border-base-300 max-w-xl mx-auto mt-6"><div class="card-body items-center text-center gap-3">' +
      '<h2 class="text-lg font-semibold">Esta área vem da extensão ' + e(nome) + ", que está desligada.</h2><p class=\"text-muted\">" + e(guardado) + "</p>" +
      '<div class="flex flex-wrap justify-center gap-2"><a class="btn btn-primary" data-ir="#/ext-instaladas">Ligar ' + e(nome) + '</a><a class="btn btn-ghost" data-ir="#/inicio">Voltar ao Início</a></div></div></section>');
  }
  // Registra a tela; `guarda` (opcional) roda antes de qualquer versão (extensão desligada).
  function registrar(id, def, guarda) {
    if (guarda) Object.keys(def.alternativas).forEach(function (k) {
      var r = def.alternativas[k].render;
      def.alternativas[k].render = function (c) { return guarda(c) || r(c); };
    });
    Proto.tela(id, def);
  }

  // =====================================================================================================
  // DECISÕES (C-02)
  // =====================================================================================================
  function decs(s) { return (s.decisoes || []).slice().sort(function (a, b) { return b.data - a.data || (a.id < b.id ? 1 : -1); }); }
  function fonteDec(s, d) { return d.fonte || (s.rg_fonte_decisao || {})[d.id] || null; }
  function substituta(s, d) { return (s.decisoes || []).find(function (x) { return x.substitui === d.id; }); }
  function subst(d) { return d.situacao === "substituída"; }
  function tituloDec(s, d) {
    if (!subst(d)) return '<span class="font-medium">' + e(d.titulo) + "</span>";
    var n = substituta(s, d);
    return '<span class="line-through text-muted">' + e(d.titulo) + "</span>" + (n ? ' <a class="link text-sm whitespace-nowrap" data-ir="#/decisoes?id=' + e(n.id) + '">→ ' + e(n.id) + "</a>" : "");
  }
  function fonteHtml(s, d) { var f = fonteDec(s, d); return '<span class="inline-flex items-center gap-1">' + (f ? B.chip(f) : '<span class="text-sm text-muted">você</span>') + " " + B.prov(d.prov) + "</span>"; }
  function situacaoDec(d) { return subst(d) ? '<span class="badge badge-sm badge-ghost">substituída</span>' : '<span class="badge badge-sm badge-soft badge-success">ativa</span>'; }
  function subDec(s) {
    var l = s.decisoes || [], k = l.filter(subst).length;
    return "O que foi decidido, por quem e por quê." + (l.length ? " " + l.length + " decis" + (l.length === 1 ? "ão" : "ões") + " · " + k + " substituída" + (k === 1 ? "" : "s") + "." : "");
  }
  function formNovaDec(s, cancelar) {
    var projs = (s.projetos || []).map(function (p) { return '<option value="' + e(p.id) + '">' + e(p.id + " · " + p.titulo) + "</option>"; }).join("");
    var docs = (s.documentos || []).map(function (d) { return '<option value="' + e(d.id) + '">' + e(d.id + " · " + d.titulo) + "</option>"; }).join("");
    var pessoas = (s.contatos || []).map(function (p) { return '<option value="' + e(p.id) + '">' + e(p.nome) + "</option>"; }).join("");
    return '<form class="flex flex-col gap-1" data-acao="rg_nova_decisao">' +
      campo("Decisão", '<input class="input w-full" name="titulo" required placeholder="O que ficou decidido, numa frase">') +
      '<div class="grid sm:grid-cols-2 gap-x-3">' +
      campo("Quem decidiu", '<select class="select w-full" name="por"><option value="voce">Você</option><option value="voce,marina-demo">Você e Marina-demo</option>' + pessoas + "</select>") +
      campo("Projeto", '<select class="select w-full" name="projeto"><option value="">Sem projeto</option>' + projs + "</select>") + "</div>" +
      campo("Por quê", '<textarea class="textarea w-full" name="razao" rows="2" placeholder="O motivo, para você lembrar daqui a seis meses"></textarea>') +
      campo("Fonte", '<select class="select w-full" name="fonte"><option value="">Declarada por você</option>' + docs + "</select>") +
      '<div class="flex gap-2 mt-2"><button class="btn btn-primary btn-sm">Registrar decisão</button>' + (cancelar || "") + "</div></form>";
  }
  function formSubst(d, cancelar) {
    return '<form class="flex flex-col gap-1" data-acao="rg_substituir" data-id="' + e(d.id) + '">' +
      '<p class="text-sm">Substituir ' + B.chip(d.id) + ' <span class="font-medium">' + e(d.titulo) + "</span>. Ela fica riscada, apontando para a nova; o histórico nunca se perde.</p>" +
      campo("Nova decisão", '<input class="input w-full" name="titulo" required placeholder="O que vale a partir de agora">') +
      campo("Motivo", '<textarea class="textarea w-full" name="motivo" rows="2" required placeholder="Por que mudou?"></textarea>', "Obrigatório: substituir pede motivo.") +
      '<div class="flex gap-2 mt-2"><button class="btn btn-primary btn-sm">Substituir</button>' + (cancelar || "") + "</div></form>";
  }
  function detalheDec(s, d) {
    var n = substituta(s, d), ant = d.substitui ? (s.decisoes || []).find(function (x) { return x.id === d.substitui; }) : null;
    function linha(rot, val) { return '<dt class="text-muted">' + e(rot) + "</dt><dd>" + val + "</dd>"; }
    return '<div class="flex flex-wrap items-center gap-2">' + B.chip(d.id) + situacaoDec(d) + "</div>" +
      '<h2 class="text-lg font-semibold' + (subst(d) ? " line-through text-muted" : "") + '">' + e(d.titulo) + "</h2>" +
      '<dl class="grid grid-cols-[6rem_minmax(0,1fr)] gap-x-3 gap-y-2 text-sm">' +
      linha("Quando", e(B.data(d.data) + " · " + B.relativo(d.data))) + linha("Quem", quem(d.por)) + linha("Projeto", chipOu(d.projeto)) +
      linha("Fonte", fonteHtml(s, d)) + linha("Por quê", d.razao ? e(d.razao) : '<span class="text-muted">Sem motivo registrado.</span>') +
      (ant ? linha("Substitui", B.chip(ant.id) + ' <a class="link line-through text-muted" data-ir="#/decisoes?id=' + e(ant.id) + '">' + e(ant.titulo) + "</a>") : "") +
      (n ? linha("Substituída por", '<a class="link" data-ir="#/decisoes?id=' + e(n.id) + '">→ ' + e(n.id) + " " + e(n.titulo) + "</a>" + (n.razao ? '<p class="text-xs text-muted">motivo: ' + e(n.razao) + "</p>" : "")) : "") +
      "</dl>";
  }
  function vazioDec(c, botao) {
    return primeiraVez(c)
      ? vazioCard("Nenhuma decisão registrada", "Decisões chegam das reuniões processadas ou de você: Nova decisão (n).", botao + '<a class="btn" data-ir="#/wz-inicio">Continuar a configuração</a>')
      : vazioCard("Nenhuma decisão registrada", "Decisões chegam das reuniões processadas ou de você: Nova decisão (n).", botao);
  }
  function dlgNovaDec(s) { return dialogo("rg-dlg-nova-dec", "Nova decisão", formNovaDec(s, fechaDialogo())); }
  function dlgsSubst(s) { return (s.decisoes || []).filter(function (d) { return !subst(d); }).map(function (d) { return dialogo("rg-sub-" + d.id, "Substituir decisão", formSubst(d, fechaDialogo())); }).join(""); }
  function botaoNovaDialogo() { return '<button class="btn btn-primary btn-sm" ' + abre("rg-dlg-nova-dec") + ">Nova decisão " + B.kbd("n") + "</button>"; }
  function botaoNovaLink(href) { return '<a class="btn btn-primary btn-sm" data-ir="' + e(href) + '">Nova decisão ' + B.kbd("n") + "</a>"; }

  Proto.acao("rg_nova_decisao", function (s, d) {
    var t = (d.titulo || "").trim();
    if (!t) return { aviso: "Escreva a decisão numa frase", tipo: "erro" };
    s.decisoes = s.decisoes || [];
    var id = proximo(s.decisoes, "DEC");
    s.decisoes.unshift({ id: id, titulo: t, data: 0, por: String(d.por || "voce").split(","), projeto: d.projeto || null, situacao: "ativa", razao: (d.razao || "").trim(), prov: d.fonte ? "doc" : "declarado", fonte: d.fonte || null });
    anotar(s, "você", "Registrou " + id, t, "decisoes");
    return { aviso: id + " registrada", ir: "#/decisoes?id=" + id };
  });
  Proto.acao("rg_substituir", function (s, d) {
    var velha = (s.decisoes || []).find(function (x) { return x.id === d.id; });
    if (!velha) return {};
    if (subst(velha)) return { aviso: velha.id + " já foi substituída", tipo: "erro" };
    var t = (d.titulo || "").trim(), motivo = (d.motivo || "").trim();
    if (!t) return { aviso: "Escreva a nova decisão", tipo: "erro" };
    if (!motivo) return { aviso: "Substituir pede um motivo", tipo: "erro" };
    var id = proximo(s.decisoes, "DEC");
    velha.situacao = "substituída";
    s.decisoes.unshift({ id: id, titulo: t, data: 0, por: ["voce"], projeto: velha.projeto || null, situacao: "ativa", razao: motivo, substitui: velha.id, prov: "declarado", fonte: null });
    anotar(s, "você", "Substituiu " + velha.id + " por " + id, "motivo: " + motivo, "decisoes");
    return { aviso: velha.id + " substituída por " + id + " · o histórico fica", ir: "#/decisoes?id=" + id };
  });

  Proto.tela("decisoes", {
    titulo: "Decisões",
    recomendada: "c",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Tabela com o porquê na linha", porque: "Para conferir muitas decisões de uma vez: uma linha por decisão, o motivo embaixo do título e substituir num diálogo.", render: function (c) {
        var s = c.estado, l = decs(s), sel = c.query.id;
        var cab = B.cabecalho("Decisões", subDec(s), botaoNovaDialogo());
        if (primeiraVez(c) || !l.length) return B.moldura(c, "decisoes", cab + vazioDec(c, botaoNovaDialogo()) + dlgNovaDec(s));
        var linhas = l.map(function (d) {
          return '<tr class="' + (d.id === sel ? "bg-base-200" : "") + '"><td class="whitespace-nowrap text-sm">' + e(B.data(d.data)) + "</td><td>" + B.chip(d.id) + '</td><td class="min-w-64">' + tituloDec(s, d) +
            (d.razao ? '<p class="text-xs text-muted">' + e(d.razao) + "</p>" : "") + '</td><td class="text-sm">' + quem(d.por) + "</td><td>" + chipOu(d.projeto) + '</td><td class="whitespace-nowrap">' + fonteHtml(s, d) + "</td><td>" +
            (subst(d) ? "" : '<button class="btn btn-ghost btn-xs" ' + abre("rg-sub-" + d.id) + ">Substituir</button>") + "</td></tr>";
        }).join("");
        return B.moldura(c, "decisoes", cab + '<div class="card bg-base-100 border border-base-300 overflow-x-auto"><table class="table table-sm"><thead><tr><th>Data</th><th>Código</th><th>Decisão</th><th>Quem</th><th>Projeto</th><th>Fonte</th><th></th></tr></thead><tbody>' +
          linhas + "</tbody></table></div>" + dlgNovaDec(s) + dlgsSubst(s));
      } },
      b: { nome: "Agrupada por projeto", porque: "Para responder “o que já decidimos na reforma?”: cada projeto com as suas decisões, e o formulário abre na própria página.", render: function (c) {
        var s = c.estado, l = decs(s);
        var cab = B.cabecalho("Decisões", subDec(s), botaoNovaLink("#/decisoes?nova=1"));
        var form = c.query.nova ? card(titulo2("Nova decisão") + formNovaDec(s, '<a class="btn btn-ghost btn-sm" data-ir="#/decisoes">Cancelar</a>')) : "";
        if (primeiraVez(c) || !l.length) return B.moldura(c, "decisoes", cab + '<div class="flex flex-col gap-4">' + form + vazioDec(c, botaoNovaLink("#/decisoes?nova=1")) + "</div>");
        var grupos = (s.projetos || []).map(function (p) { return { id: p.id, titulo: p.titulo, itens: l.filter(function (d) { return d.projeto === p.id; }) }; })
          .concat([{ id: null, titulo: "Sem projeto", itens: l.filter(function (d) { return !d.projeto || !(s.projetos || []).some(function (p) { return p.id === d.projeto; }); }) }])
          .filter(function (g) { return g.itens.length; });
        var html = grupos.map(function (g) {
          return card('<div class="flex flex-wrap items-center gap-2">' + (g.id ? B.chip(g.id) : "") + '<h2 class="text-lg font-semibold flex-1">' + e(g.titulo) + '</h2><span class="text-xs text-muted">' + g.itens.length + " decis" + (g.itens.length === 1 ? "ão" : "ões") + "</span></div>" +
            '<ul class="flex flex-col">' + g.itens.map(function (d) {
              var aberto = c.query.substituir === d.id && !subst(d);
              return '<li class="flex flex-col gap-2 py-2 border-t border-line-soft' + (d.id === c.query.id ? " bg-base-200 rounded-box px-2" : "") + '"><div class="flex flex-wrap items-center gap-2"><span class="text-xs text-muted w-20">' + e(B.data(d.data)) + "</span>" + B.chip(d.id) +
                '<span class="flex-1 min-w-48">' + tituloDec(s, d) + '</span><span class="text-sm">' + quem(d.por) + "</span>" + fonteHtml(s, d) +
                (subst(d) || aberto ? "" : '<a class="btn btn-ghost btn-xs" data-ir="#/decisoes?substituir=' + e(d.id) + '">Substituir</a>') + "</div>" +
                (d.razao ? '<p class="text-sm text-muted sm:pl-24">' + e(d.razao) + "</p>" : "") +
                (aberto ? '<div class="rounded-box border border-base-300 p-3">' + formSubst(d, '<a class="btn btn-ghost btn-sm" data-ir="#/decisoes">Cancelar</a>') + "</div>" : "") + "</li>";
            }).join("") + "</ul>");
        }).join("");
        return B.moldura(c, "decisoes", cab + '<div class="flex flex-col gap-4">' + form + html + "</div>");
      } },
      c: { nome: "Lista e detalhe lado a lado", porque: "Você abre Decisões para lembrar o porquê: a lista fica à esquerda e o motivo, a fonte e a cadeia de substituição ficam abertos à direita.", render: function (c) {
        var s = c.estado, l = decs(s);
        var cab = B.cabecalho("Decisões", subDec(s), botaoNovaLink("#/decisoes?nova=1"));
        if (primeiraVez(c) || !l.length) return B.moldura(c, "decisoes", cab + (c.query.nova ? card(titulo2("Nova decisão") + formNovaDec(s, '<a class="btn btn-ghost btn-sm" data-ir="#/decisoes">Cancelar</a>'), "max-w-2xl") : vazioDec(c, botaoNovaLink("#/decisoes?nova=1"))));
        var sel = l.find(function (d) { return d.id === c.query.id; }) || l.find(function (d) { return !subst(d); }) || l[0];
        var lista = '<ul class="list bg-base-100 border border-base-300 rounded-box">' + l.map(function (d) {
          var on = !c.query.nova && d.id === sel.id;
          return '<li class="list-row cursor-pointer hover:bg-base-200' + (on ? " bg-base-200" : "") + '" data-ir="#/decisoes?id=' + e(d.id) + '"><div class="text-xs text-muted w-16">' + e(B.curta(d.data)) + "</div>" +
            '<div class="min-w-0"><div class="flex flex-wrap items-center gap-2">' + B.chip(d.id) + (d.projeto ? '<span class="text-xs text-muted">' + e(d.projeto) + "</span>" : "") + '</div><div class="mt-1">' + tituloDec(s, d) + "</div></div></li>";
        }).join("") + "</ul>";
        var direita;
        if (c.query.nova) direita = card(titulo2("Nova decisão") + formNovaDec(s, '<a class="btn btn-ghost btn-sm" data-ir="#/decisoes">Cancelar</a>'));
        else {
          var substituindo = c.query.substituir === sel.id && !subst(sel);
          direita = card(detalheDec(s, sel) + (subst(sel) ? "" : substituindo
            ? '<div class="border-t border-line-soft pt-3">' + formSubst(sel, '<a class="btn btn-ghost btn-sm" data-ir="#/decisoes?id=' + e(sel.id) + '">Cancelar</a>') + "</div>"
            : '<div class="flex gap-2"><a class="btn btn-sm" data-ir="#/decisoes?id=' + e(sel.id) + "&substituir=" + e(sel.id) + '">Substituir</a></div>'));
        }
        return B.moldura(c, "decisoes", cab + '<div class="grid lg:grid-cols-[minmax(0,1fr)_minmax(0,1.2fr)] gap-4 items-start">' + lista + direita + "</div>");
      } },
      d: { nome: "Cadeia no tempo", porque: "Mostra a ordem em que as coisas foram decididas e qual decisão trocou qual, como uma linha vertical.", render: function (c) {
        var s = c.estado, l = decs(s);
        var cab = B.cabecalho("Decisões", subDec(s), botaoNovaDialogo());
        if (primeiraVez(c) || !l.length) return B.moldura(c, "decisoes", cab + vazioDec(c, botaoNovaDialogo()) + dlgNovaDec(s));
        var itens = l.map(function (d, i) {
          var ant = d.substitui ? (s.decisoes || []).find(function (x) { return x.id === d.substitui; }) : null;
          return "<li>" + (i ? "<hr>" : "") + '<div class="timeline-start text-xs text-muted whitespace-nowrap">' + e(B.data(d.data)) + "</div>" +
            '<div class="timeline-middle"><span class="status ' + (subst(d) ? "" : "status-primary") + '"></span></div>' +
            '<div class="timeline-end timeline-box w-full max-w-2xl flex flex-col gap-1 mb-3' + (d.id === c.query.id ? " border-primary" : "") + '"><div class="flex flex-wrap items-center gap-2">' + B.chip(d.id) + situacaoDec(d) + chipOu(d.projeto) + "</div>" +
            "<div>" + tituloDec(s, d) + "</div>" + (d.razao ? '<p class="text-sm text-muted">' + e(d.razao) + "</p>" : "") +
            (ant ? '<p class="text-xs">substitui ' + B.chip(ant.id) + ' <span class="line-through text-muted">' + e(ant.titulo) + "</span></p>" : "") +
            '<div class="flex flex-wrap items-center gap-2 text-xs text-muted"><span>' + quem(d.por) + "</span>·" + fonteHtml(s, d) + '<span class="flex-1"></span>' +
            (subst(d) ? "" : '<button class="btn btn-ghost btn-xs" ' + abre("rg-sub-" + d.id) + ">Substituir</button>") + "</div></div>" + (i < l.length - 1 ? "<hr>" : "") + "</li>";
        }).join("");
        return B.moldura(c, "decisoes", cab + '<ul class="timeline timeline-vertical timeline-compact sm:timeline-normal">' + itens + "</ul>" + dlgNovaDec(s) + dlgsSubst(s), { largura: "max-w-4xl" });
      } },
      e: { nome: "Cartões com o porquê", porque: "As decisões em vigor como cartões, com o motivo em destaque; as substituídas descem para uma lista curta no fim.", render: function (c) {
        var s = c.estado, l = decs(s);
        var cab = B.cabecalho("Decisões", subDec(s), botaoNovaDialogo());
        if (primeiraVez(c) || !l.length) return B.moldura(c, "decisoes", cab + vazioDec(c, botaoNovaDialogo()) + dlgNovaDec(s));
        var ativas = l.filter(function (d) { return !subst(d); }), velhas = l.filter(subst);
        var cartoes = ativas.map(function (d) {
          return '<article class="card bg-base-100 border ' + (d.id === c.query.id ? "border-primary" : "border-base-300") + '"><div class="card-body gap-2"><div class="flex flex-wrap items-center gap-2">' + B.chip(d.id) +
            '<span class="text-xs text-muted flex-1">' + e(B.data(d.data)) + "</span>" + chipOu(d.projeto) + "</div>" +
            '<h2 class="font-semibold">' + e(d.titulo) + "</h2>" + rotulo("Por quê") + "<p>" + (d.razao ? e(d.razao) : '<span class="text-muted">Sem motivo registrado.</span>') + "</p>" +
            (d.substitui ? '<p class="text-xs text-muted">substitui ' + B.chip(d.substitui) + "</p>" : "") +
            '<div class="flex flex-wrap items-center gap-2 text-sm mt-auto pt-2 border-t border-line-soft"><span class="flex-1">' + quem(d.por) + "</span>" + fonteHtml(s, d) +
            '<button class="btn btn-ghost btn-xs" ' + abre("rg-sub-" + d.id) + ">Substituir</button></div></div></article>";
        }).join("");
        var historico = velhas.length ? card(titulo2("Substituídas") + '<ul class="flex flex-col gap-2">' + velhas.map(function (d) {
          return '<li class="flex flex-wrap items-center gap-2"><span class="text-xs text-muted w-16">' + e(B.curta(d.data)) + "</span>" + B.chip(d.id) + "<span>" + tituloDec(s, d) + "</span></li>";
        }).join("") + "</ul>") : "";
        return B.moldura(c, "decisoes", cab + '<div class="flex flex-col gap-4"><div class="grid md:grid-cols-2 gap-4">' + cartoes + "</div>" + historico + "</div>" + dlgNovaDec(s) + dlgsSubst(s));
      } }
    }
  });

  // =====================================================================================================
  // CONQUISTAS (D-02)
  // =====================================================================================================
  function wins(s) { return (s.conquistas || []).slice().sort(function (a, b) { return b.data - a.data; }); }
  function porSemana(l) {
    var g = [];
    l.forEach(function (w) { var k = segunda(w.data), x = g.find(function (y) { return y.seg === k; }); if (!x) g.push(x = { seg: k, itens: [] }); x.itens.push(w); });
    return g;
  }
  function origemWin(s, w) {
    var o = (s.rg_origem_conquista || {})[w.id] || { por: w.por || "voce" };
    return o.por === "agente"
      ? '<span class="badge badge-sm badge-soft badge-info">fechamento rico do agente</span>' + (o.de ? " " + B.chip(o.de) : "")
      : '<span class="badge badge-sm badge-ghost">registrada por você</span>';
  }
  function winCorpo(s, w) {
    return '<div class="flex flex-wrap items-center gap-2">' + B.chip(w.id) + '<span class="font-semibold flex-1 min-w-48">' + e(w.titulo) + "</span>" + (w.projeto ? B.chip(w.projeto) : "") + "</div>" +
      '<div class="grid sm:grid-cols-2 gap-3"><div>' + rotulo("Resultado") + "<p>" + e(w.resultado || "—") + "</p></div><div>" + rotulo("Impacto") + "<p>" + e(w.impacto || "—") + "</p></div></div>" +
      '<div class="flex flex-wrap items-center gap-2 text-xs text-muted"><span>' + e(B.data(w.data)) + "</span>·" + origemWin(s, w) + "</div>";
  }
  function formWin(s, cancelar, extra) {
    var projs = (s.projetos || []).map(function (p) { return '<option value="' + e(p.id) + '">' + e(p.id + " · " + p.titulo) + "</option>"; }).join("");
    return '<form class="flex flex-col gap-1" data-acao="rg_registrar_conquista"' + (extra || "") + ">" +
      campo("Conquista", '<input class="input w-full" name="titulo" required placeholder="O que deu certo, numa frase">') +
      campo("Resultado", '<input class="input w-full" name="resultado" required placeholder="O que ficou pronto, em números se der">') +
      campo("Impacto", '<input class="input w-full" name="impacto" placeholder="O que isso muda para o negócio">') +
      campo("Projeto", '<select class="select w-full" name="projeto"><option value="">Sem projeto</option>' + projs + "</select>") +
      '<div class="flex gap-2 mt-2"><button class="btn btn-primary btn-sm">Registrar conquista</button>' + (cancelar || "") + "</div></form>";
  }
  function subWin() { return "Por semana: resultado e impacto, para a avaliação e o recap. Muitas nascem do fechamento rico do agente."; }
  function recapLink() { return B.ligada("reports") ? '<a class="btn btn-ghost btn-sm" data-ir="#/relatorios">Recap em Relatórios</a>' : ""; }
  function vazioWin(c, botao) {
    return vazioCard("Nenhuma conquista ainda", "Quando o agente fechar uma tarefa com resultado, a conquista aparece aqui. Você também pode registrar uma: Registrar (n).",
      botao + (primeiraVez(c) ? '<a class="btn" data-ir="#/wz-inicio">Continuar a configuração</a>' : ""));
  }
  function botaoWinDialogo() { return '<button class="btn btn-primary btn-sm" ' + abre("rg-dlg-win") + ">Registrar " + B.kbd("n") + "</button>"; }
  function dlgWin(s) { return dialogo("rg-dlg-win", "Registrar conquista", formWin(s, fechaDialogo())); }

  Proto.acao("rg_registrar_conquista", function (s, d) {
    var t = (d.titulo || "").trim(), r = (d.resultado || "").trim();
    if (!t) return { aviso: "Diga o que deu certo, numa frase", tipo: "erro" };
    if (!r) return { aviso: "Diga o resultado: o que ficou pronto", tipo: "erro" };
    s.conquistas = s.conquistas || [];
    var id = proximo(s.conquistas, "WIN");
    s.conquistas.unshift({ id: id, titulo: t, data: 0, projeto: d.projeto || null, resultado: r, impacto: (d.impacto || "").trim() });
    anotar(s, "você", "Registrou " + id, t, "conquistas");
    return { aviso: id + " registrada", ir: d.ficar ? null : "#/conquistas?id=" + id };
  });

  Proto.tela("conquistas", {
    titulo: "Conquistas",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Semanas empilhadas", porque: "Na hora da avaliação você rola semana a semana; cada conquista é um cartão com resultado e impacto lado a lado.", render: function (c) {
        var s = c.estado, l = wins(s), cab = B.cabecalho("Conquistas", subWin(), recapLink() + botaoWinDialogo());
        if (primeiraVez(c) || !l.length) return B.moldura(c, "conquistas", cab + vazioWin(c, botaoWinDialogo()) + dlgWin(s));
        return B.moldura(c, "conquistas", cab + '<div class="flex flex-col gap-6">' + porSemana(l).map(function (g) {
          return '<section class="flex flex-col gap-3">' + rotulo(rotuloSemana(g.seg)) + g.itens.map(function (w) { return card(winCorpo(s, w), w.id === c.query.id ? "border-primary" : ""); }).join("") + "</section>";
        }).join("") + "</div>" + dlgWin(s), { largura: "max-w-4xl" });
      } },
      b: { nome: "Tabela para a avaliação", porque: "Uma linha por conquista, pronta para copiar para a avaliação; registrar fica aberto em cima, sem diálogo.", render: function (c) {
        var s = c.estado, l = wins(s), cab = B.cabecalho("Conquistas", subWin(), recapLink());
        var form = card(titulo2("Registrar conquista") + formWin(s, "", ' data-ficar="1"').replace('class="flex flex-col gap-1"', 'class="grid md:grid-cols-[repeat(4,minmax(0,1fr))_auto] gap-x-3 items-end"').replace('<div class="flex gap-2 mt-2">', '<div class="flex gap-2 pb-1">'));
        if (primeiraVez(c) || !l.length) return B.moldura(c, "conquistas", cab + '<div class="flex flex-col gap-4">' + form + vazioWin(c, "") + "</div>", { largura: "max-w-7xl" });
        var linhas = l.map(function (w) {
          return '<tr class="' + (w.id === c.query.id ? "bg-base-200" : "") + '"><td class="whitespace-nowrap text-sm">' + e(rotuloSemana(segunda(w.data)).split(" · ")[0]) + "</td><td>" + B.chip(w.id) + '</td><td class="font-medium min-w-48">' + e(w.titulo) + "</td><td>" + e(w.resultado || "—") + "</td><td>" + e(w.impacto || "—") + "</td><td>" + chipOu(w.projeto) + "</td><td>" + origemWin(s, w) + "</td></tr>";
        }).join("");
        return B.moldura(c, "conquistas", cab + '<div class="flex flex-col gap-4">' + form + '<div class="card bg-base-100 border border-base-300 overflow-x-auto"><table class="table table-sm"><thead><tr><th>Semana</th><th>Código</th><th>Conquista</th><th>Resultado</th><th>Impacto</th><th>Projeto</th><th>Origem</th></tr></thead><tbody>' + linhas + "</tbody></table></div></div>", { largura: "max-w-7xl" });
      } },
      c: { nome: "Linha do tempo das semanas", porque: "As semanas como pontos numa linha vertical: dá para ver de relance quais semanas renderam e quais passaram em branco.", render: function (c) {
        var s = c.estado, l = wins(s), cab = B.cabecalho("Conquistas", subWin(), recapLink() + botaoWinDialogo());
        if (primeiraVez(c) || !l.length) return B.moldura(c, "conquistas", cab + vazioWin(c, botaoWinDialogo()) + dlgWin(s));
        var g = porSemana(l), s0 = segunda(0), ult = g[g.length - 1].seg, semanas = [];
        for (var k = Math.max(s0, g[0].seg); k >= ult; k -= 7) semanas.push(k);
        var itens = semanas.map(function (k, i) {
          var grupo = g.find(function (x) { return x.seg === k; });
          return "<li>" + (i ? "<hr>" : "") + '<div class="timeline-start text-xs text-muted whitespace-nowrap">' + e(rotuloSemana(k).split(" · ")[0]) + "<br>" + e(B.curta(k)) + "</div>" +
            '<div class="timeline-middle"><span class="status ' + (grupo ? "status-success" : "") + '"></span></div><div class="timeline-end w-full mb-4">' +
            (grupo ? '<div class="flex flex-col gap-2">' + grupo.itens.map(function (w) {
              return '<div class="timeline-box flex flex-col gap-1' + (w.id === c.query.id ? " border-primary" : "") + '"><div class="flex flex-wrap items-center gap-2">' + B.chip(w.id) + '<span class="font-semibold">' + e(w.titulo) + "</span></div>" +
                '<p class="text-sm">' + e(w.resultado || "—") + ' <span class="text-muted">→ ' + e(w.impacto || "—") + "</span></p><div class=\"flex flex-wrap gap-2 text-xs\">" + origemWin(s, w) + (w.projeto ? B.chip(w.projeto) : "") + "</div></div>";
            }).join("") + "</div>" : '<p class="text-sm text-muted py-1">Nenhuma conquista nesta semana.</p>') + "</div>" + (i < semanas.length - 1 ? "<hr>" : "") + "</li>";
        }).join("");
        return B.moldura(c, "conquistas", cab + '<ul class="timeline timeline-vertical timeline-compact sm:timeline-normal">' + itens + "</ul>" + dlgWin(s), { largura: "max-w-4xl" });
      } },
      d: { nome: "Uma semana por vez", porque: "Para o fechamento da sexta: você anda de semana em semana e registra ali mesmo, com o formulário sempre ao lado.", render: function (c) {
        var s = c.estado, l = wins(s), cab = B.cabecalho("Conquistas", subWin(), recapLink());
        var s0 = segunda(0), padrao = l.length ? segunda(l[0].data) : s0, seg = c.query.semana != null && !isNaN(Number(c.query.semana)) ? Number(c.query.semana) : padrao;
        if (seg > s0) seg = s0;
        var daSemana = primeiraVez(c) ? [] : l.filter(function (w) { return segunda(w.data) === seg; });
        var pager = '<div class="join"><a class="join-item btn btn-sm" data-ir="#/conquistas?semana=' + (seg - 7) + '">‹ Anterior</a><span class="join-item btn btn-sm btn-active pointer-events-none">' + e(rotuloSemana(seg)) + "</span>" +
          (seg < s0 ? '<a class="join-item btn btn-sm" data-ir="#/conquistas?semana=' + (seg + 7) + '">Próxima ›</a>' : '<span class="join-item btn btn-sm btn-disabled">Próxima ›</span>') + "</div>";
        var corpo = primeiraVez(c) || !l.length ? vazioWin(c, "") : daSemana.length
          ? '<div class="flex flex-col gap-3">' + daSemana.map(function (w) { return card(winCorpo(s, w), w.id === c.query.id ? "border-primary" : ""); }).join("") + "</div>"
          : card('<p class="text-muted">Nenhuma conquista nesta semana. Se algo deu certo, registre ao lado.</p>');
        return B.moldura(c, "conquistas", cab + '<div class="mb-4 overflow-x-auto">' + pager + "</div>" +
          '<div class="grid lg:grid-cols-[minmax(0,1.6fr)_minmax(0,1fr)] gap-4 items-start">' + corpo + card(titulo2("Registrar conquista") + formWin(s, "", ' data-ficar="1"')) + "</div>");
      } }
    }
  });

  // =====================================================================================================
  // LINHA DO TEMPO (C-06)
  // =====================================================================================================
  var TIPOS = [["tarefas", "Tarefas", null], ["decisoes", "Decisões", null], ["conquistas", "Conquistas", null], ["documentos", "Documentos", null],
    ["planejamento", "Planejamento", null], ["revisao", "Revisão", null], ["rotina", "Rotinas", null],
    ["portfolio", "Portfólio", "opportunities"], ["foco", "Foco", "focus"], ["relatorios", "Relatórios", "reports"], ["encomendas", "Encomendas", "encomendas"]];
  function tipoDe(id) { return TIPOS.find(function (t) { return t[0] === id; }) || [id, id, null]; }
  var RE_COD = /\b(TASK|DEC|WIN|PROP|ASK|FOCUS|SRC|PROJ|GOAL|OPP|ENC)-\d+(?:\.\d+)?/;
  function tipoDoCodigo(cod) {
    var p = String(cod).split("-")[0];
    return { TASK: "tarefas", DEC: "decisoes", WIN: "conquistas", PROP: "revisao", ASK: "revisao", FOCUS: "foco", SRC: "documentos", PROJ: "planejamento", GOAL: "planejamento", OPP: "portfolio", ENC: "encomendas" }[p];
  }
  function existe(s, cod) {
    if (!cod) return true;
    var p = cod.split("-")[0];
    function em(l) { return (s[l] || []).some(function (x) { return x.id === cod; }); }
    if (p === "TASK") return em("tarefas");
    if (p === "DEC") return em("decisoes");
    if (p === "WIN") return em("conquistas");
    if (p === "SRC") return em("documentos");
    if (p === "OPP") return em("oportunidades");
    if (p === "FOCUS") return (s.tarefas || []).length > 0;
    return true;
  }
  function projetoDoCodigo(s, cod) {
    if (!cod) return null;
    if (/^PROJ-/.test(cod)) return cod.split(".")[0];
    var listas = ["tarefas", "decisoes", "conquistas"];
    for (var i = 0; i < listas.length; i++) { var x = (s[listas[i]] || []).find(function (y) { return y.id === cod; }); if (x) return x.projeto || null; }
    return null;
  }
  function normQuem(q) { return q === "você" ? "voce" : q === "Auto-sync" ? "auto-sync" : q; }
  function eventos(s) {
    var hoje = (s.atividade || []).map(function (a, i) {
      var m = String(a.o_que || "").match(RE_COD), cod = m ? m[0] : null, autor = normQuem(a.quem);
      return { dia: 0, hora: a.hora, ordem: i, tipo: a.tipo || (cod ? tipoDoCodigo(cod) : autor === "auto-sync" ? "rotina" : "tarefas"), quem: autor, texto: a.o_que, detalhe: a.detalhe, cod: cod, projeto: projetoDoCodigo(s, cod), pessoas: [] };
    });
    var antes = (s.rg_eventos || []).filter(function (ev) { return existe(s, ev.cod); });
    return hoje.concat(antes).sort(function (a, b) {
      if (a.dia !== b.dia) return b.dia - a.dia;
      var ha = a.hora === "agora" ? "99" : a.hora, hb = b.hora === "agora" ? "99" : b.hora;
      return ha === hb ? (b.ordem || 0) - (a.ordem || 0) : (ha < hb ? 1 : -1);
    });
  }
  function filtrar(lista, q) {
    return lista.filter(function (ev) {
      return (!q.tipo || ev.tipo === q.tipo) && (!q.projeto || ev.projeto === q.projeto) && (!q.pessoa || ev.quem === q.pessoa || (ev.pessoas || []).indexOf(q.pessoa) >= 0);
    });
  }
  function hrefLinha(q, mud) {
    var o = {};
    ["tipo", "projeto", "pessoa"].forEach(function (k) { if (q[k]) o[k] = q[k]; });
    Object.keys(mud).forEach(function (k) { if (mud[k]) o[k] = mud[k]; else delete o[k]; });
    var qs = Object.keys(o).map(function (k) { return encodeURIComponent(k) + "=" + encodeURIComponent(o[k]); }).join("&");
    return "#/linha" + (qs ? "?" + qs : "");
  }
  function tiposVisiveis() { return TIPOS.filter(function (t) { return B.ligada(t[2]); }); }
  function rotuloDia(n) { return n === 0 ? "Hoje · " + B.data(0) : n === -1 ? "Ontem · " + B.data(-1) : B.data(n); }
  function porDia(l) { var g = []; l.forEach(function (ev) { var x = g.find(function (y) { return y.dia === ev.dia; }); if (!x) g.push(x = { dia: ev.dia, itens: [] }); x.itens.push(ev); }); return g; }
  function chipsTipo(q) {
    return '<div class="flex flex-wrap gap-1">' + [["", "Todos", null]].concat(tiposVisiveis()).map(function (t) {
      var on = (q.tipo || "") === t[0];
      return '<a class="badge cursor-pointer ' + (on ? "badge-primary" : "badge-ghost") + (t[2] ? " badge-dash" : "") + '" data-ir="' + e(hrefLinha(q, { tipo: t[0] })) + '"' + (t[2] ? ' title="tipo da extensão ' + e(t[2]) + '"' : "") + ">" + e(t[1]) + "</a>";
    }).join("") + "</div>";
  }
  function opcoesProjeto(s, q) {
    return [["", "Todos os projetos"]].concat((s.projetos || []).map(function (p) { return [p.id, p.id + " · " + p.titulo]; })).map(function (o) {
      return '<option value="' + e(hrefLinha(q, { projeto: o[0] })) + '"' + ((q.projeto || "") === o[0] ? " selected" : "") + ">" + e(o[1]) + "</option>";
    }).join("");
  }
  function opcoesPessoa(s, q) {
    return [["", "Todas as pessoas"], ["voce", "Você"], ["agente", "agente"], ["auto-sync", "Auto-sync"]].concat((s.contatos || []).map(function (p) { return [p.id, p.nome]; })).map(function (o) {
      return '<option value="' + e(hrefLinha(q, { pessoa: o[0] })) + '"' + ((q.pessoa || "") === o[0] ? " selected" : "") + ">" + e(o[1]) + "</option>";
    }).join("");
  }
  function selects(s, q, comTipo) {
    var tipo = comTipo ? '<select class="select select-sm w-full sm:w-44" aria-label="Tipo" onchange="Proto.ir(this.value)">' + [["", "Todos os tipos"]].concat(tiposVisiveis()).map(function (t) {
      return '<option value="' + e(hrefLinha(q, { tipo: t[0] })) + '"' + ((q.tipo || "") === t[0] ? " selected" : "") + ">" + e(t[1]) + "</option>";
    }).join("") + "</select>" : "";
    return '<div class="flex flex-wrap gap-2">' + tipo + '<select class="select select-sm w-full sm:w-56" aria-label="Projeto" onchange="Proto.ir(this.value)">' + opcoesProjeto(s, q) + "</select>" +
      '<select class="select select-sm w-full sm:w-48" aria-label="Pessoa" onchange="Proto.ir(this.value)">' + opcoesPessoa(s, q) + "</select>" +
      (q.tipo || q.projeto || q.pessoa ? '<a class="btn btn-ghost btn-sm" data-ir="#/linha">Limpar filtros</a>' : "") + "</div>";
  }
  function tipoBadge(ev) {
    var t = tipoDe(ev.tipo), off = t[2] && !B.ligada(t[2]);
    return '<span class="badge badge-sm ' + (t[2] ? "badge-dash" : "badge-ghost") + '"' + (off ? ' title="extensão desligada: o evento fica, imutável"' : "") + ">" + e(t[1]) + (off ? " · desligada" : "") + "</span>";
  }
  function eventoTexto(ev) {
    return '<span class="inline-flex flex-wrap items-center gap-2">' + (ev.cod ? B.chip(ev.cod) : "") + "<span>" + e(ev.texto) + "</span></span>" + (ev.detalhe ? '<p class="text-xs text-muted">' + e(ev.detalhe) + "</p>" : "");
  }
  function subLinha() { return "Os eventos por dia, em linguagem de gente: a visão bruta do livro-razão."; }
  function preLinha(c, cab, largura) {
    if (primeiraVez(c)) return B.moldura(c, "linha", cab + vazioCard("A linha do tempo ainda está vazia", "Ela começa quando o agente processar a primeira reunião ou você criar a primeira tarefa.", '<a class="btn btn-primary" data-ir="#/wz-inicio">Continuar a configuração</a><a class="btn" data-ir="#/nova-tarefa">Nova tarefa</a>'), largura);
    if (!eventos(c.estado).length) return B.moldura(c, "linha", cab + vazioCard("Nenhum evento ainda", "Cada coisa que você ou o agente fizer aparece aqui, por dia.", '<a class="btn" data-ir="#/nova-tarefa">Nova tarefa</a>'), largura);
    return null;
  }
  function semResultado() { return card('<p class="text-muted">Nenhum evento com esses filtros.</p><div><a class="btn btn-sm" data-ir="#/linha">Limpar filtros</a></div>'); }
  // Filtros em cascata (versão D, pedido do dono): de cima para baixo, tipo › projeto › pessoa. Cada grupo só lista as
  // opções com pelo menos um evento depois dos filtros de cima, com a contagem; uma escolha que ficou sem evento
  // (porque um filtro de cima mudou, ou veio num endereço antigo) cai sozinha.
  function facetasLinha(s) {
    return [
      { chave: "tipo", titulo: "Tipo", todos: "Todos", nenhum: "Nenhum tipo com esses filtros", candidatos: tiposVisiveis().map(function (t) { return [t[0], t[1]]; }) },
      { chave: "projeto", titulo: "Projeto", todos: "Todos", nenhum: "Nenhum projeto nesses eventos", candidatos: (s.projetos || []).map(function (p) { return [p.id, p.id + " · " + p.titulo]; }) },
      { chave: "pessoa", titulo: "Pessoa", todos: "Todas", nenhum: "Ninguém nesses eventos", candidatos: [["voce", "Você"], ["agente", "agente"], ["auto-sync", "Auto-sync"]].concat((s.contatos || []).map(function (p) { return [p.id, p.nome]; })) }
    ];
  }
  function facetar(todos, pedido, grupos) {
    var q = {}, base = todos, saida = [];
    grupos.forEach(function (g) {
      var opcoes = g.candidatos.map(function (o) { var x = {}; x[g.chave] = o[0]; return [o[0], o[1], filtrar(base, x).length]; }).filter(function (o) { return o[2] > 0; });
      saida.push({ base: base, opcoes: opcoes });
      var v = pedido[g.chave];
      if (v && opcoes.some(function (o) { return o[0] === v; })) { q[g.chave] = v; var x = {}; x[g.chave] = v; base = filtrar(base, x); }
    });
    return { q: q, grupos: saida };
  }

  Proto.tela("linha", {
    titulo: "Linha do tempo",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Dia a dia com filtros no topo", porque: "Você abre para saber “o que aconteceu desde ontem”: os dias em ordem, de hoje para trás, com os filtros sempre à vista.", render: function (c) {
        var s = c.estado, q = c.query, cab = B.cabecalho("Linha do tempo", subLinha());
        var pre = preLinha(c, cab, { largura: "max-w-4xl" }); if (pre) return pre;
        var l = filtrar(eventos(s), q);
        var corpo = !l.length ? semResultado() : porDia(l).map(function (g) {
          return '<section class="flex flex-col gap-2">' + rotulo(rotuloDia(g.dia)) + '<ul class="card bg-base-100 border border-base-300 divide-y divide-line-soft">' + g.itens.map(function (ev) {
            return '<li class="flex flex-wrap sm:flex-nowrap items-start gap-3 px-4 py-2"><span class="font-mono text-xs text-muted w-12 pt-1">' + e(ev.hora) + '</span><div class="flex-1 min-w-0">' + eventoTexto(ev) + "</div>" +
              '<div class="flex items-center gap-2 text-xs text-muted">' + tipoBadge(ev) + "<span>" + pessoaLink(ev.quem) + "</span></div></li>";
          }).join("") + "</ul></section>";
        }).join("");
        return B.moldura(c, "linha", cab + '<div class="flex flex-col gap-3 mb-5">' + chipsTipo(q) + selects(s, q, false) + '</div><div class="flex flex-col gap-5">' + corpo + "</div>", { largura: "max-w-4xl" });
      } },
      b: { nome: "Linha vertical", porque: "Cada evento é um marco numa linha contínua; bom para ler uma semana inteira como uma história.", render: function (c) {
        var s = c.estado, q = c.query, cab = B.cabecalho("Linha do tempo", subLinha());
        var pre = preLinha(c, cab, { largura: "max-w-3xl" }); if (pre) return pre;
        var l = filtrar(eventos(s), q);
        var corpo = !l.length ? semResultado() : porDia(l).map(function (g) {
          return '<section class="mb-2"><h2 class="text-lg font-semibold mb-2">' + e(rotuloDia(g.dia)) + '</h2><ul class="timeline timeline-vertical timeline-compact">' + g.itens.map(function (ev, i) {
            return "<li>" + (i ? "<hr>" : "") + '<div class="timeline-middle"><span class="status status-primary"></span></div><div class="timeline-end mb-3 w-full"><p class="text-xs text-muted">' + e(ev.hora) + " · " + pessoaLink(ev.quem) + " · " + tipoBadge(ev) + "</p>" +
              '<div class="timeline-box mt-1">' + eventoTexto(ev) + "</div></div>" + (i < g.itens.length - 1 ? "<hr>" : "") + "</li>";
          }).join("") + "</ul></section>";
        }).join("");
        return B.moldura(c, "linha", cab + '<div class="flex flex-col gap-3 mb-5">' + chipsTipo(q) + selects(s, q, false) + "</div>" + corpo, { largura: "max-w-3xl" });
      } },
      c: { nome: "Tabela do livro-razão", porque: "Densa como um extrato: uma linha por evento, com dia, hora, tipo, quem e projeto em colunas, e os três filtros como seletores.", render: function (c) {
        var s = c.estado, q = c.query, cab = B.cabecalho("Linha do tempo", subLinha());
        var pre = preLinha(c, cab, { largura: "max-w-7xl" }); if (pre) return pre;
        var l = filtrar(eventos(s), q);
        var tabela = !l.length ? semResultado() : '<div class="card bg-base-100 border border-base-300 overflow-x-auto"><table class="table table-sm table-pin-rows"><thead><tr><th>Dia</th><th>Hora</th><th>Tipo</th><th>Quem</th><th>Evento</th><th>Projeto</th></tr></thead><tbody>' +
          l.map(function (ev) {
            return '<tr><td class="whitespace-nowrap">' + e(ev.dia === 0 ? "hoje" : ev.dia === -1 ? "ontem" : B.data(ev.dia)) + '</td><td class="font-mono text-xs">' + e(ev.hora) + "</td><td>" + tipoBadge(ev) + '</td><td class="whitespace-nowrap">' + pessoaLink(ev.quem) + '</td><td class="min-w-64">' + eventoTexto(ev) + "</td><td>" + chipOu(ev.projeto) + "</td></tr>";
          }).join("") + "</tbody></table></div>";
        return B.moldura(c, "linha", cab + '<div class="mb-4">' + selects(s, q, true) + '</div><p class="text-xs text-muted mb-2">' + l.length + " evento" + (l.length === 1 ? "" : "s") + "</p>" + tabela, { largura: "max-w-7xl" });
      } },
      d: { nome: "Filtros na lateral", porque: "Para investigar: tipo, projeto e pessoa ficam numa coluna fixa de menus e o resultado ao lado, sem abrir seletor nenhum. Cada filtro só mostra o que tem evento com os filtros de cima, e os números acompanham.", render: function (c) {
        var s = c.estado, cab = B.cabecalho("Linha do tempo", subLinha());
        var pre = preLinha(c, cab); if (pre) return pre;
        var todos = eventos(s), grupos = facetasLinha(s), f = facetar(todos, c.query, grupos), q = f.q, l = filtrar(todos, q);
        function menu(g, i) {
          var x = f.grupos[i];
          // O número de cada opção é o que a lista vai mostrar depois do clique (os filtros de baixo que ficarem sem evento caem).
          return '<li class="menu-title text-2xs uppercase tracking-wider">' + e(g.titulo) + "</li>" + [["", g.todos]].concat(x.opcoes).map(function (o) {
            var mud = {}; mud[g.chave] = o[0];
            var destino = facetar(todos, Object.assign({}, q, mud), grupos).q, n = filtrar(todos, destino).length;
            return '<li><a class="' + ((q[g.chave] || "") === o[0] ? "menu-active" : "") + '" data-ir="' + e(hrefLinha({}, destino)) + '"><span class="flex-1">' + e(o[1]) + '</span><span class="text-xs text-muted">' + n + "</span></a></li>";
          }).join("") + (x.opcoes.length ? "" : '<li class="px-3 py-1 text-xs text-muted">' + e(g.nenhum) + "</li>");
        }
        var lateral = '<aside class="card bg-base-100 border border-base-300 lg:sticky lg:top-4"><ul class="menu menu-sm w-full">' + grupos.map(menu).join("") + "</ul></aside>";
        var filtrando = q.tipo || q.projeto || q.pessoa;
        var resumo = '<div class="flex flex-wrap items-center gap-2 mb-2"><p class="text-xs text-muted flex-1">' + l.length + " evento" + (l.length === 1 ? "" : "s") + (filtrando ? " com esses filtros" : "") + "</p>" +
          (filtrando ? '<a class="btn btn-ghost btn-xs" data-ir="#/linha">Limpar filtros</a>' : "") + "</div>";
        var feed = !l.length ? semResultado() : '<div class="card bg-base-100 border border-base-300"><ul class="list">' + l.map(function (ev) {
          return '<li class="list-row"><div class="text-xs text-muted w-20">' + e(ev.dia === 0 ? "hoje" : ev.dia === -1 ? "ontem" : B.curta(ev.dia)) + '<br><span class="font-mono">' + e(ev.hora) + "</span></div><div class=\"min-w-0\">" + eventoTexto(ev) +
            '<p class="text-xs text-muted mt-1">' + pessoaLink(ev.quem) + " · " + tipoBadge(ev) + (ev.projeto ? " · " + e(ev.projeto) : "") + "</p></div></li>";
        }).join("") + "</ul></div>";
        return B.moldura(c, "linha", cab + '<div class="grid lg:grid-cols-[16rem_minmax(0,1fr)] gap-4 items-start">' + lateral + "<div>" + resumo + feed + "</div></div>");
      } },
      e: { nome: "Semana em colunas", porque: "Os últimos dias lado a lado, como um quadro: mostra onde a semana se concentrou e quais dias ficaram vazios.", render: function (c) {
        var s = c.estado, q = c.query, cab = B.cabecalho("Linha do tempo", subLinha());
        var pre = preLinha(c, cab, { largura: "max-w-7xl" }); if (pre) return pre;
        var l = filtrar(eventos(s), q), dias = [];
        var inicio = Number(q.ate || 0);
        for (var n = inicio; n > inicio - 7; n--) dias.push(n);
        var colunas = dias.map(function (n) {
          var doDia = l.filter(function (ev) { return ev.dia === n; });
          return '<section class="flex flex-col gap-2 min-w-44"><p class="text-xs uppercase tracking-wider text-muted">' + e(n === 0 ? "Hoje" : n === -1 ? "Ontem" : B.data(n)) + " · " + doDia.length + "</p>" +
            (doDia.length ? doDia.map(function (ev) {
              return '<article class="card card-sm bg-base-100 border border-base-300"><div class="card-body gap-1"><p class="text-xs text-muted">' + e(ev.hora) + " · " + pessoaLink(ev.quem) + "</p>" + eventoTexto(ev) + "<div>" + tipoBadge(ev) + "</div></div></article>";
            }).join("") : '<p class="text-sm text-muted border border-dashed border-base-300 rounded-box p-3">Nada neste dia.</p>') + "</section>";
        }).join("");
        var nav = '<div class="join"><a class="join-item btn btn-sm" data-ir="' + e(hrefLinha(q, {}) + (hrefLinha(q, {}).indexOf("?") < 0 ? "?" : "&") + "ate=" + (inicio - 7)) + '">‹ 7 dias antes</a>' +
          (inicio < 0 ? '<a class="join-item btn btn-sm" data-ir="' + e(hrefLinha(q, {}) + (hrefLinha(q, {}).indexOf("?") < 0 ? "?" : "&") + "ate=" + Math.min(0, inicio + 7)) + '">7 dias depois ›</a>' : '<span class="join-item btn btn-sm btn-disabled">7 dias depois ›</span>') + "</div>";
        return B.moldura(c, "linha", cab + '<div class="flex flex-col gap-3 mb-4">' + chipsTipo(q) + '<div class="flex flex-wrap items-center gap-2">' + selects(s, q, false) + '<span class="flex-1"></span>' + nav + "</div></div>" +
          '<div class="overflow-x-auto pb-2"><div class="grid grid-cols-7 gap-3 min-w-5xl">' + colunas + "</div></div>", { largura: "max-w-7xl" });
      } }
    }
  });

  // =====================================================================================================
  // FOCO (extensão focus: J-01, B-14, D-10, P-11, ADR-0007)
  // =====================================================================================================
  var DIAS = [0, 1, 2, 3, 4];
  function turno(s) { return s.rg_foco_turno || { inicio: 8, fim: 18 }; }
  function tarefa(s, id) { return (s.tarefas || []).find(function (t) { return t.id === id; }); }
  function foco(s) { return s.foco || { id: "FOCUS-0001", situacao: "proposto", blocos: [], ocupado: [] }; }
  function blocos(s) {
    return (foco(s).blocos || []).map(function (b, i) { return { tarefa: b.tarefa, dia: b.dia, inicio: b.inicio, fim: b.fim, i: i, t: tarefa(s, b.tarefa) }; })
      .filter(function (b) { return b.t; })
      .sort(function (a, b) { return a.dia - b.dia || a.inicio - b.inicio; });
  }
  // Blocos de tarefas fechadas: os que o Brain tirou da agenda (P-11) e os que voltaram porque o dono desfez.
  function fechados(s) {
    return (s.rg_foco_orfaos || []).filter(function (o) { var t = tarefa(s, o.tarefa); return t && t.coluna === "feita"; });
  }
  function tirados(s) { return fechados(s).filter(function (o) { return !o.voltou; }); }
  function orfaos(s) { return fechados(s).filter(function (o) { return o.voltou; }); }
  function minutos(l) { return l.reduce(function (n, b) { return n + (b.fim - b.inicio) * 60; }, 0); }
  function digestFoco(s) {
    var b = JSON.stringify(foco(s).blocos || []);
    if (b === JSON.stringify(((window.DADOS_INICIAIS || {}).foco || {}).blocos || [])) return "4b7a0d12";
    var h = 0; for (var i = 0; i < b.length; i++) h = ((h << 5) - h + b.charCodeAt(i)) | 0;
    return ("0000000" + (h >>> 0).toString(16)).slice(-8);
  }
  function modoFoco(s) { var m = foco(s).modo || "agente"; return m === "agente" && !B.ligada("google") ? "ics" : m; }
  function situacaoFoco(s) {
    var f = foco(s);
    if (f.situacao === "aplicado") return '<span class="badge badge-sm badge-soft badge-success">na sua Agenda</span>';
    if (f.situacao === "aprovado") return '<span class="badge badge-sm badge-soft badge-info">aprovado · ICS baixado</span>';
    return '<span class="badge badge-sm badge-soft badge-warning">espera sua aprovação</span>';
  }
  function situacaoTexto(s) { var x = foco(s).situacao; return x === "aplicado" ? "aplicado" : x === "aprovado" ? "aprovado" : "proposto"; }
  function sincronizarRevisao(s) {
    var f = foco(s), bl = blocos(s), dg = digestFoco(s);
    s.revisao = s.revisao || [];
    var item = s.revisao.find(function (x) { return x.id === f.id; });
    var dados = { titulo: "Plano de foco da semana · " + bl.length + " blocos", texto: bl.length + " blocos (" + dur(minutos(bl)) + ") no seu calendário, só em horários livres. O seu agente escreve os eventos; cada um leva a marca brain_focus.", digest: dg };
    if (f.situacao === "proposto" && bl.length) {
      if (item) Object.assign(item, dados);
      else s.revisao.push(Object.assign({ id: f.id, tipo: "foco", extensao: "focus", portao: "exato", porta: "Porta 1 · Foco" }, dados));
    } else if (item) s.revisao.splice(s.revisao.indexOf(item), 1);
  }
  function novoRascunho(s) { var f = foco(s); f.situacao = "proposto"; sincronizarRevisao(s); return digestFoco(s); }
  function ocupadoEm(s, dia, a, b, folga) {
    folga = folga || 0;
    return (foco(s).ocupado || []).some(function (o) { return o.dia === dia && a < o.fim + folga && b + folga > o.inicio; });
  }
  // O modelo calcula (nunca o LLM): tarefas suas com prazo e esforço, prazo mais cedo primeiro, nos turnos,
  // em volta do ocupado com 15 min de folga, teto diário de 3h, blocos de até 2h.
  function calcular(s) {
    var tu = turno(s), usado = {}, novos = [];
    var lista = (s.tarefas || []).filter(function (t) { return t.lista === "minhas" && t.coluna !== "feita" && t.coluna !== "bloqueada" && t.prazo != null && t.esforco; })
      .sort(function (a, b) { return a.prazo - b.prazo; });
    lista.forEach(function (t) {
      var d = Math.min(t.esforco, 120) / 60;
      for (var dia = 1; dia <= 4; dia++) {
        if ((usado[dia] || 0) + d > 3) continue;
        for (var h = tu.inicio; h + d <= tu.fim; h += 0.25) {
          var livre = !ocupadoEm(s, dia, h, h + d, 0.25) && novos.every(function (x) { return x.dia !== dia || h + d <= x.inicio || h >= x.fim; });
          if (livre) { novos.push({ tarefa: t.id, dia: dia, inicio: h, fim: h + d }); usado[dia] = (usado[dia] || 0) + d; return; }
        }
      }
    });
    return novos;
  }
  function payload(s) {
    return blocos(s).map(function (b) { return { quando: B.data(b.dia) + " · " + hm(b.inicio) + "–" + hm(b.fim), titulo: "Foco: " + b.t.titulo, cod: b.tarefa }; });
  }

  Proto.acao("rg_foco_aprovar", function (s, d) {
    var f = foco(s), dg = digestFoco(s), bl = blocos(s);
    if (!bl.length) return { aviso: "Não há blocos para aprovar", tipo: "erro" };
    if (d.digest && d.digest !== dg) return { aviso: "O plano mudou desde que você abriu. Confira de novo.", tipo: "erro" };
    var modo = modoFoco(s);
    f.digest_aprovado = dg;
    f.situacao = modo === "agente" ? "aplicado" : "aprovado";
    sincronizarRevisao(s);
    if (modo === "agente") {
      anotar(s, "agente", "Gravou " + bl.length + " blocos de foco na sua Agenda", "porta Foco · você aprovou o digest " + dg + " · marca brain_focus", "foco");
      return { aviso: "Plano aprovado · o agente gravou " + bl.length + " blocos na sua Agenda" };
    }
    anotar(s, "você", "Aprovou o plano de foco e baixou o arquivo ICS", "digest " + dg, "foco");
    return { aviso: "Plano aprovado · foco-semana.ics baixado (de mentira)" };
  });
  Proto.acao("rg_foco_recalcular", function (s) {
    var f = foco(s);
    f.blocos = calcular(s);
    var dg = novoRascunho(s);
    if (!f.blocos.length) return { aviso: "Nenhuma tarefa sua com prazo e esforço cabe nos turnos desta semana", tipo: "erro" };
    return { aviso: "Plano recalculado: " + f.blocos.length + " blocos · novo rascunho (digest " + dg + ")" };
  });
  Proto.acao("rg_foco_mover", function (s, d) {
    var f = foco(s), b = (f.blocos || [])[Number(d.i)], tu = turno(s);
    if (!b) return {};
    var dia = b.dia + Number(d.dd || 0), ini = b.inicio + Number(d.dh || 0), fim = ini + (b.fim - b.inicio);
    if (DIAS.indexOf(dia) < 0) return { aviso: "O plano vale só para esta semana (" + B.curta(0) + " a " + B.curta(4) + ")", tipo: "erro" };
    if (ini < tu.inicio || fim > tu.fim) return { aviso: "Fora do seu turno (" + hm(tu.inicio) + "–" + hm(tu.fim) + "): o Foco só usa os turnos da Rotina", tipo: "erro" };
    if (ocupadoEm(s, dia, ini, fim)) return { aviso: "Esse horário está ocupado na sua agenda", tipo: "erro" };
    if (f.blocos.some(function (x, j) { return j !== Number(d.i) && x.dia === dia && ini < x.fim && fim > x.inicio; })) return { aviso: "Já tem um bloco de foco nesse horário", tipo: "erro" };
    b.dia = dia; b.inicio = ini; b.fim = fim;
    return { aviso: "Bloco movido · novo rascunho (digest " + novoRascunho(s) + "): aprove de novo" };
  });
  // ---------- arrastar e redimensionar (versão A) ----------
  // O que impede um bloco de ficar em (dia, ini, fim); null se pode. As mesmas regras de rg_foco_mover.
  function q15(h) { return Math.round(h * 4) / 4; }
  function minuto(h) { return Math.round(h * 60) / 60; }
  function impedimento(s, i, dia, ini, fim) {
    var tu = turno(s);
    if (DIAS.indexOf(dia) < 0) return "O plano vale só para esta semana (" + B.curta(0) + " a " + B.curta(4) + ")";
    if (fim - ini < 0.25 - 1e-9) return "Um bloco tem pelo menos 15 min";
    if (ini < tu.inicio - 1e-9 || fim > tu.fim + 1e-9) return "Fora do seu turno (" + hm(tu.inicio) + "–" + hm(tu.fim) + "): o Foco só usa os turnos da Rotina";
    if (ocupadoEm(s, dia, ini + 1e-9, fim - 1e-9)) return "Esse horário está ocupado na sua agenda";
    if ((foco(s).blocos || []).some(function (x, j) { return j !== i && x.dia === dia && ini < x.fim - 1e-9 && fim > x.inicio + 1e-9; })) return "Já tem um bloco de foco nesse horário";
    return null;
  }
  // Grava a nova posição de um bloco (dia, início e fim absolutos, já de 15 em 15 min).
  Proto.acao("rg_foco_ajustar", function (s, d) {
    var f = foco(s), i = Number(d.i), b = (f.blocos || [])[i];
    if (!b) return {};
    // A borda que mexeu já vem de 15 em 15 min; a outra fica onde estava (só tira o ruído de vírgula).
    var dia = Number(d.dia), ini = minuto(Number(d.inicio)), fim = minuto(Number(d.fim));
    if (dia === b.dia && Math.abs(ini - b.inicio) < 1e-9 && Math.abs(fim - b.fim) < 1e-9) return {};
    var erro = impedimento(s, i, dia, ini, fim);
    if (erro) return { aviso: erro, tipo: "erro" };
    var mudouDuracao = Math.abs((fim - ini) - (b.fim - b.inicio)) > 1e-9;
    b.dia = dia; b.inicio = ini; b.fim = fim;
    var dg = novoRascunho(s);
    return { aviso: (mudouDuracao ? "Bloco ajustado: " : "Bloco movido: ") + quandoBloco(dia, ini, fim) + " · novo rascunho (digest " + dg + "): aprove de novo", ir: d.ir || null };
  });
  // Os ouvintes ficam no document, registrados uma vez só: a tela é redesenhada a cada ação e eles continuam valendo.
  (function () {
    if (window.__rgFocoArrasto || typeof document === "undefined" || !document.addEventListener) return;
    window.__rgFocoArrasto = true;
    var ar = null, engolirClique = false;
    function horaEm(y) {
      var col = ar.cols[0].getBoundingClientRect();
      return ar.tu0 + (y - col.top) / col.height * (ar.tu1 - ar.tu0);
    }
    function diaEm(x) {
      var melhor = 0, dist = Infinity;
      ar.cols.forEach(function (c, j) {
        var r = c.getBoundingClientRect(), d = x < r.left ? r.left - x : x > r.right ? x - r.right : 0;
        if (d < dist) { dist = d; melhor = j; }
      });
      return DIAS[melhor];
    }
    function posicao(ev) {
      var dur = ar.fim0 - ar.ini0, t = horaEm(ev.clientY), dia = ar.dia0, ini = ar.ini0, fim = ar.fim0;
      if (ar.modo === "mover") {
        dia = diaEm(ev.clientX);
        ini = Math.min(Math.max(q15(t - ar.pega), ar.tu0), ar.tu1 - dur); fim = ini + dur;
      } else if (ar.modo === "inicio") {
        ini = Math.min(Math.max(q15(t), ar.tu0), ar.fim0 - 0.25);
      } else {
        fim = Math.max(Math.min(q15(t), ar.tu1), ar.ini0 + 0.25);
      }
      return { dia: dia, ini: minuto(ini), fim: minuto(fim) };
    }
    function mostrar(p) {
      var el = ar.el, row = function (h) { return Math.round((h - ar.tu0) * 4) + 2; };
      el.style.gridRow = row(p.ini) + " / " + row(p.fim);
      el.style.gridColumn = String(DIAS.indexOf(p.dia) + 2);
      var txt = el.querySelector("[data-foco-hora-txt]"); if (txt) txt.textContent = hm(p.ini) + "–" + hm(p.fim);
      var painel = document.querySelector('[data-foco-quando="' + ar.i + '"]'); if (painel) painel.textContent = quandoBloco(p.dia, p.ini, p.fim);
      var erro = impedimento(Proto.estado, ar.i, p.dia, p.ini, p.fim);
      el.classList.toggle("opacity-60", !!erro); el.classList.toggle("outline-2", !!erro); el.classList.toggle("outline-error", !!erro);
      el.title = erro || "";
    }
    function terminar(ev, cancelou) {
      var x = ar, p = x.comecou && !cancelou ? posicao(ev) : null;
      ar = null;
      document.documentElement.classList.remove("cursor-grabbing", "cursor-ns-resize", "select-none");
      if (!x.comecou) return;
      engolirClique = true; setTimeout(function () { engolirClique = false; }, 400);
      var y = window.scrollY;
      if (!p) { Proto.render(); window.scrollTo(0, y); return; }
      // O bloco movido fica selecionado, para o painel mostrar o horário novo. Se ele já estava selecionado, o endereço
      // não muda (e não haveria redesenho): aí a ação só redesenha.
      var mesmoBloco = String(Proto.rota().query.bloco) === String(x.i);
      Proto.fazer("rg_foco_ajustar", { i: x.i, dia: p.dia, inicio: p.ini, fim: p.fim, ir: mesmoBloco ? null : "#/foco?manter_rolagem=1&bloco=" + x.i });
      // Sem internet o motor não redesenha: a grade volta ao que está gravado. E o redesenho não pula para o topo.
      if (Proto.offline) Proto.render();
      window.scrollTo(0, y);
    }
    document.addEventListener("pointerdown", function (ev) {
      if (ev.button !== 0 || ar) return;
      var el = ev.target.closest && ev.target.closest("[data-foco-bloco]"), grade = el && el.closest("[data-foco-grade]");
      if (!grade) return;
      // Mover ou mudar a duração vem de onde o dedo/mouse pegou no bloco (não do elemento da borda): num bloco curto
      // as bordas cobririam o bloco inteiro. A faixa da borda cresce com o bloco; abaixo de 30 min só a de baixo vale.
      var rb = el.getBoundingClientRect(), curto = Number(el.dataset.fim) - Number(el.dataset.ini) < 0.5 - 1e-9;
      var faixa = curto ? Math.min(5, rb.height * 0.3) : Math.min(8, rb.height * 0.25), dy = ev.clientY - rb.top;
      var modo = dy >= rb.height - faixa ? "fim" : !curto && dy <= faixa ? "inicio" : "mover";
      ar = { el: el, i: Number(el.dataset.focoBloco), modo: modo, x0: ev.clientX, y0: ev.clientY, comecou: false,
        dia0: Number(el.dataset.dia), ini0: Number(el.dataset.ini), fim0: Number(el.dataset.fim), tu0: Number(grade.dataset.inicio), tu1: Number(grade.dataset.fim),
        cols: Array.prototype.slice.call(grade.querySelectorAll("[data-foco-col]")) };
      if (!ar.cols.length) { ar = null; return; }
      ar.pega = horaEm(ev.clientY) - ar.ini0;
      try { el.setPointerCapture(ev.pointerId); } catch (e2) { /* sem captura: os ouvintes do document bastam */ }
    });
    document.addEventListener("pointermove", function (ev) {
      if (!ar) return;
      if (!ar.comecou) {
        if (Math.abs(ev.clientX - ar.x0) + Math.abs(ev.clientY - ar.y0) < 4) return;
        ar.comecou = true;
        document.documentElement.classList.add(ar.modo === "mover" ? "cursor-grabbing" : "cursor-ns-resize", "select-none");
      }
      ev.preventDefault();
      mostrar(posicao(ev));
    });
    document.addEventListener("pointerup", function (ev) { if (ar) terminar(ev, false); });
    document.addEventListener("pointercancel", function (ev) { if (ar) terminar(ev, true); });
    // O clique que o navegador manda depois de soltar um arrasto não pode abrir o bloco (o motor ouve cliques no document).
    window.addEventListener("click", function (ev) { if (engolirClique) { engolirClique = false; ev.preventDefault(); ev.stopPropagation(); } }, true);
  })();

  Proto.acao("rg_foco_remover", function (s, d) {
    var f = foco(s), i = Number(d.i);
    if (!(f.blocos || [])[i]) return {};
    var b = f.blocos.splice(i, 1)[0];
    return { aviso: b.tarefa + " saiu do plano · novo rascunho (digest " + novoRascunho(s) + ")" };
  });
  Proto.acao("rg_foco_modo", function (s, d) {
    if (d.modo === "agente" && !B.ligada("google")) return { aviso: "O modo Agente precisa da extensão Google ligada; o arquivo ICS funciona sem nada", tipo: "erro" };
    foco(s).modo = d.modo === "agente" ? "agente" : "ics";
    return { aviso: d.modo === "agente" ? "Aplicar pelo agente, na sua Agenda" : "Aplicar com um arquivo ICS, sem agente" };
  });
  Proto.acao("rg_foco_desfazer", function (s) {
    var f = foco(s), n = blocos(s).length, era = f.situacao;
    if (era === "proposto") return {};
    f.situacao = "proposto"; sincronizarRevisao(s);
    if (era === "aplicado") { anotar(s, "agente", "Apagou os " + n + " blocos de foco que tinha gravado", "pedido seu · só eventos com a marca brain_focus", "foco"); return { aviso: "Desfeito: o agente apagou os " + n + " blocos da sua Agenda" }; }
    return { aviso: "Desfeito: o plano voltou a rascunho. Apague o ICS importado no seu calendário." };
  });
  Proto.acao("rg_foco_desfazer_tirados", function (s) {
    var t = tirados(s), n = t.length; if (!n) return {};
    t.forEach(function (o) { o.voltou = true; });
    anotar(s, "agente", "Recriou " + n + " blocos de foco que o Brain tinha tirado", "pedido seu · desfazer", "foco");
    return { aviso: "Desfeito: o agente recriou " + n + " blocos na sua Agenda" };
  });

  function botaoRecalcular() { return '<button class="btn btn-sm" data-acao="rg_foco_recalcular">Recalcular ' + B.kbd("r") + "</button>"; }
  function cabFoco(s, acoes) {
    return B.cabecalho("Foco", "semana de " + B.curta(0) + " a " + B.curta(4) + " · plano " + foco(s).id + " · " + situacaoTexto(s), acoes === undefined ? botaoRecalcular() : acoes);
  }
  function preFoco(c) {
    var s = c.estado;
    if (primeiraVez(c)) return B.moldura(c, "foco", B.cabecalho("Foco", "O plano de foco da semana, nos seus turnos, em volta das reuniões.") +
      vazioCard("O Foco ainda não tem o que planejar", "Ele precisa dos seus turnos (Rotina) e de tarefas suas com prazo e esforço. Depois disso o plano da semana aparece aqui, para você aprovar.",
        '<a class="btn btn-primary" data-ir="#/cfg-rotina">Definir turnos</a><a class="btn" data-ir="#/wz-inicio">Continuar a configuração</a>'));
    if (!blocos(s).length) return B.moldura(c, "foco", cabFoco(s, "") +
      vazioCard("Nenhum bloco nesta semana", "O Foco encaixa tarefas suas com prazo e esforço nos turnos da Rotina; agora não há nenhuma assim.",
        '<button class="btn btn-primary" data-acao="rg_foco_recalcular">Recalcular</button><a class="btn" data-ir="#/nova-tarefa">Nova tarefa</a><a class="btn btn-ghost" data-ir="#/tarefas">Ver tarefas</a>'));
    return null;
  }
  // A grade da semana (CSS grid, linhas de 15 min). hrefBloco(i) → rota que seleciona o bloco.
  // arrastar (só a versão A, pedido do dono): o bloco se arrasta para outro dia ou horário e a borda de cima ou de baixo
  // muda a duração, como no Google Agenda (ver "arrastar e redimensionar" mais abaixo).
  function grade(s, sel, hrefBloco, arrastar) {
    var tu = turno(s), linhas = (tu.fim - tu.inicio) * 4, row = function (h) { return Math.round((h - tu.inicio) * 4) + 2; };
    var html = '<div class="overflow-x-auto"><div class="grid min-w-xl gap-x-1"' + (arrastar ? ' data-foco-grade data-inicio="' + tu.inicio + '" data-fim="' + tu.fim + '"' : "") + ' style="grid-template-columns: 3rem repeat(5, minmax(0, 1fr)); grid-template-rows: auto repeat(' + linhas + ', 0.8rem)">';
    DIAS.forEach(function (d, j) { html += '<div class="text-xs font-semibold text-center pb-1" style="grid-row: 1; grid-column: ' + (j + 2) + '">' + e(B.data(d)) + "</div>"; });
    // As colunas dos dias, por baixo de tudo: dão ao arrasto onde cada dia começa e termina, e as horas do turno.
    if (arrastar) DIAS.forEach(function (d, j) { html += '<div data-foco-col="' + j + '" style="grid-row: 2 / -1; grid-column: ' + (j + 2) + '"></div>'; });
    for (var h = tu.inicio; h < tu.fim; h++) {
      html += '<div class="text-2xs text-muted text-right pr-1 font-mono" style="grid-row: ' + row(h) + " / span 4; grid-column: 1\">" + pad(h) + ":00</div>";
      html += '<div class="border-t border-line-soft" style="grid-row: ' + row(h) + ' / span 4; grid-column: 2 / -1"></div>';
    }
    (foco(s).ocupado || []).forEach(function (o) {
      var j = DIAS.indexOf(o.dia); if (j < 0) return;
      html += '<div class="rounded-field bg-base-300 text-muted text-2xs px-1 overflow-hidden leading-tight" style="grid-row: ' + row(o.inicio) + " / " + row(o.fim) + "; grid-column: " + (j + 2) + '" title="ocupado">' + e(o.titulo) + "</div>";
    });
    orfaos(s).forEach(function (o) {
      var j = DIAS.indexOf(o.dia); if (j < 0) return;
      html += '<div class="rounded-field border border-dashed border-warning text-2xs px-1 overflow-hidden leading-tight" style="grid-row: ' + row(o.inicio) + " / " + row(o.fim) + "; grid-column: " + (j + 2) + '" title="bloco antigo de tarefa fechada">' + e(o.tarefa) + " · fechada</div>";
    });
    blocos(s).forEach(function (b) {
      var j = DIAS.indexOf(b.dia); if (j < 0) return;
      if (arrastar) {
        // Bloco curto (menos de 30 min) só muda a duração pela borda de baixo, e ela é mais fina: sobra lugar para arrastar.
        var curto = b.fim - b.inicio < 0.5 - 1e-9;
        var borda = function (lado) {
          if (curto && lado === "inicio") return "";
          return '<span class="absolute inset-x-0 ' + (lado === "inicio" ? "top-0" : "bottom-0") + (curto ? " h-1" : " h-2") + ' cursor-ns-resize touch-none flex justify-center items-' + (lado === "inicio" ? "start" : "end") + '" data-foco-borda="' + lado + '" title="Arraste para ' + (lado === "inicio" ? "começar mais cedo ou mais tarde" : "terminar mais cedo ou mais tarde") + '"><span class="w-6 h-0.5 my-0.5 rounded-full bg-primary-content/60"></span></span>';
        };
        html += '<a class="relative rounded-field bg-primary text-primary-content text-2xs px-1 py-1.5 overflow-hidden leading-tight cursor-grab touch-none select-none' + (String(sel) === String(b.i) ? " ring-2 ring-offset-1 ring-base-content" : "") + '" data-ir="' + e(hrefBloco(b.i)) + '" data-foco-bloco="' + b.i + '" data-dia="' + b.dia + '" data-ini="' + b.inicio + '" data-fim="' + b.fim + '" style="grid-row: ' + row(b.inicio) + " / " + row(b.fim) + "; grid-column: " + (j + 2) + '" title="' + e(b.tarefa + " · " + b.t.titulo + " · arraste para mover; puxe a borda para mudar a duração") + '">' +
          borda("inicio") + '<span class="block font-mono font-semibold" data-foco-hora-txt>' + e(hm(b.inicio) + "–" + hm(b.fim)) + '</span><span class="font-mono">' + e(b.tarefa) + "</span> " + e(b.t.titulo) + borda("fim") + "</a>";
        return;
      }
      html += '<a class="rounded-field bg-primary text-primary-content text-2xs px-1 overflow-hidden leading-tight cursor-pointer' + (String(sel) === String(b.i) ? " ring-2 ring-offset-1 ring-base-content" : "") + '" data-ir="' + e(hrefBloco(b.i)) + '" style="grid-row: ' + row(b.inicio) + " / " + row(b.fim) + "; grid-column: " + (j + 2) + '" title="' + e(b.tarefa + " · " + b.t.titulo) + '"><span class="font-mono">' + e(b.tarefa) + "</span> " + e(b.t.titulo) + "</a>";
    });
    return html + '</div></div><p class="text-xs text-muted mt-2">' + (arrastar ? "Arraste um bloco para outro dia ou horário; puxe a borda de cima ou de baixo para mudar a duração (de 15 em 15 min). " : "") +
      "cinza: ocupado (último retrato da agenda) · cheio: blocos de foco · tracejado: bloco antigo de tarefa fechada · fora do turno " + e(hm(tu.inicio) + "–" + hm(tu.fim)) + " não entra nada</p>";
  }
  function botoesMover(b, compacto) {
    var x = compacto ? "btn-xs" : "btn-sm";
    function bt(rot, dd, dh, tit) { return '<button class="btn btn-ghost ' + x + '" data-acao="rg_foco_mover" data-i="' + b.i + '" data-dd="' + dd + '" data-dh="' + dh + '" title="' + e(tit) + '">' + e(rot) + "</button>"; }
    return '<div class="flex flex-wrap gap-1">' + bt(compacto ? "←" : "← Dia anterior", -1, 0, "um dia antes") + bt(compacto ? "→" : "Próximo dia →", 1, 0, "um dia depois") +
      bt(compacto ? "−30" : "30 min antes", 0, -0.5, "30 min antes") + bt(compacto ? "+30" : "30 min depois", 0, 0.5, "30 min depois") +
      '<button class="btn btn-ghost ' + x + '" data-acao="rg_foco_remover" data-i="' + b.i + '">' + (compacto ? "Tirar" : "Tirar do plano") + "</button></div>";
  }
  function quandoBloco(dia, ini, fim) { return B.data(dia) + " · " + hm(ini) + "–" + hm(fim) + " · " + dur((fim - ini) * 60); }
  // arrastar (versão A): sem botões de mover; o horário muda arrastando na grade e o texto acompanha ao vivo.
  function blocoSelecionado(s, sel, fechar, arrastar) {
    var b = blocos(s).find(function (x) { return String(x.i) === String(sel); });
    if (!b) return "";
    var corpo = '<div class="flex flex-wrap items-center gap-2">' + B.chip(b.tarefa) + '<a class="link font-medium flex-1" data-ir="#/tarefa/' + e(b.tarefa) + '">' + e(b.t.titulo) + "</a>" + (fechar ? '<a class="btn btn-ghost btn-xs" data-ir="' + e(fechar) + '">Fechar</a>' : "") + "</div>";
    if (arrastar) return card(corpo + '<p class="text-sm"><span data-foco-quando="' + b.i + '">' + e(quandoBloco(b.dia, b.inicio, b.fim)) + "</span>" + (b.t.prazo != null ? ' <span class="text-muted">· prazo ' + e(B.relativo(b.t.prazo)) + "</span>" : "") + "</p>" +
      '<p class="text-xs text-muted">Para mudar, arraste o bloco na grade; para mudar a duração, puxe a borda de cima ou de baixo.</p>' +
      '<div><button class="btn btn-ghost btn-sm" data-acao="rg_foco_remover" data-i="' + b.i + '">Tirar do plano</button></div><p class="text-xs text-muted">Mexer cria um rascunho novo: o plano volta para a sua aprovação.</p>');
    return card(corpo +
      '<p class="text-sm">' + e(B.data(b.dia) + " · " + hm(b.inicio) + "–" + hm(b.fim) + " · " + dur((b.fim - b.inicio) * 60)) + (b.t.prazo != null ? ' <span class="text-muted">· prazo ' + e(B.relativo(b.t.prazo)) + "</span>" : "") + "</p>" +
      botoesMover(b, false) + '<p class="text-xs text-muted">Mexer cria um rascunho novo: o plano volta para a sua aprovação.</p>');
  }
  function cardPlano(s) {
    var bl = blocos(s);
    return card(titulo2("Plano", situacaoFoco(s)) + '<p class="text-sm">' + bl.length + " blocos · " + e(dur(minutos(bl))) + " · prazo mais cedo primeiro, folga entre reuniões, teto diário 3h</p>" +
      '<p class="text-xs text-muted">Calculado pelo modelo, não pelo LLM: tarefas suas com prazo e esforço, dentro dos turnos da <a class="link" data-ir="#/cfg-rotina">Rotina</a>, em volta do ocupado.</p>');
  }
  function escolhaModo(s) {
    var m = modoFoco(s), g = B.ligada("google");
    return '<div class="flex flex-col gap-2">' +
      '<label class="flex items-start gap-2 cursor-pointer' + (g ? "" : " opacity-60") + '"><input type="radio" class="radio radio-sm mt-0.5" name="rg-modo" ' + (m === "agente" ? "checked " : "") + 'data-acao="rg_foco_modo" data-modo="agente"' + (g ? "" : " disabled") + '><span><span class="font-medium">Pelo agente, na sua Agenda</span><br><span class="text-xs text-muted">' +
      (g ? "o agente grava pelo conector de agenda dele; evento sem a marca do Brain nunca é tocado" : "precisa da extensão Google (pelo seu agente), que está desligada") + "</span></span></label>" +
      '<label class="flex items-start gap-2 cursor-pointer"><input type="radio" class="radio radio-sm mt-0.5" name="rg-modo" ' + (m === "ics" ? "checked " : "") + 'data-acao="rg_foco_modo" data-modo="ics"><span><span class="font-medium">Baixar arquivo ICS</span><br><span class="text-xs text-muted">sem agente: você importa no seu calendário</span></span></label></div>';
  }
  function listaPayload(s) {
    return '<ol class="flex flex-col gap-1 font-mono text-xs bg-base-200 rounded-box p-3">' + payload(s).map(function (p) {
      return "<li>" + e(p.quando) + " · " + e(p.titulo) + " (" + e(p.cod) + ") · brain_focus</li>";
    }).join("") + "</ol>";
  }
  function acaoPorta(s) {
    var f = foco(s), dg = digestFoco(s);
    if (f.situacao === "aplicado") return '<div class="flex flex-wrap items-center gap-2"><span class="text-success text-sm flex-1">✓ Na sua Agenda · digest ' + e(f.digest_aprovado || dg) + '</span><button class="btn btn-ghost btn-sm" data-acao="rg_foco_desfazer">Desfazer</button></div><p class="text-xs text-muted">Desfazer apaga os blocos que o agente criou.</p>';
    if (f.situacao === "aprovado") return '<div class="flex flex-wrap items-center gap-2"><span class="text-success text-sm flex-1">✓ Aprovado · ICS baixado · digest ' + e(f.digest_aprovado || dg) + '</span><button class="btn btn-ghost btn-sm" data-acao="rg_foco_aprovar" data-digest="' + e(dg) + '">Baixar de novo</button><button class="btn btn-ghost btn-sm" data-acao="rg_foco_desfazer">Desfazer</button></div>';
    return '<p class="text-xs text-muted">Porta 1 · Foco · você aprova exatamente isto (digest <span class="font-mono">' + e(dg) + "</span>). Nenhum bloco entra na agenda sem você: o Auto-sync só propõe.</p>" +
      '<div class="flex flex-wrap gap-2"><button class="btn btn-primary btn-sm" data-acao="rg_foco_aprovar" data-digest="' + e(dg) + '">Aprovar plano</button></div>';
  }
  function cardAplicar(s, comPayload) {
    return card(titulo2("Aplicar") + escolhaModo(s) + (comPayload ? listaPayload(s) : '<details class="collapse collapse-arrow border border-base-300"><summary class="collapse-title text-sm">Ver o que será gravado (' + blocos(s).length + " eventos)</summary><div class=\"collapse-content\">" + listaPayload(s) + "</div></details>") + acaoPorta(s));
  }
  // P-11: o Auto-sync tira sozinho os blocos futuros, marcados, de tarefas fechadas; aqui só se lê e se desfaz.
  function cardSync(s) {
    var t = tirados(s), o = orfaos(s);
    if (!t.length && !o.length) return card(titulo2("Sincronização") + '<p class="text-sm text-muted">Nenhum bloco de tarefa fechada na sua agenda.</p>');
    if (!t.length) return card(titulo2("Sincronização") + '<p class="text-sm text-muted">' + o.length + " blocos de tarefas fechadas voltaram para a agenda (desfeito).</p>");
    return card(titulo2("Sincronização") + '<p class="text-sm">o Brain tirou ' + t.length + ' blocos · <a class="link" data-acao="rg_foco_desfazer_tirados">desfazer</a></p>' +
      '<ul class="text-xs text-muted">' + t.map(function (x) { return "<li>" + e(B.data(x.dia) + " " + hm(x.inicio)) + " · " + B.chip(x.tarefa) + "</li>"; }).join("") + "</ul>" +
      '<p class="text-xs text-muted">Só blocos futuros com a marca do Brain, de tarefas já fechadas. Os que já começaram ficam.</p>');
  }
  function hrefFoco(extra) { return function (i) { return "#/foco?" + (extra ? extra + "&" : "") + "bloco=" + i; }; }

  registrar("foco", {
    titulo: "Foco",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Grade da semana com painel ao lado", porque: "Uma vez por semana você confere a grade e aprova: a semana inteira à esquerda e plano, aplicar e sincronização à direita, sem rolar. Os blocos se arrastam para outro dia ou horário e a borda muda a duração, como no Google Agenda.", render: function (c) {
        var s = c.estado, pre = preFoco(c); if (pre) return pre;
        // grid-cols-1 no celular: sem ele a coluna única cresce até a largura mínima da grade e a página inteira vaza.
        return B.moldura(c, "foco", cabFoco(s) + '<div class="grid grid-cols-1 lg:grid-cols-[minmax(0,1.7fr)_minmax(0,1fr)] gap-4 items-start"><div class="flex flex-col gap-4 min-w-0">' +
          card(grade(s, c.query.bloco, hrefFoco("manter_rolagem=1"), true)) + blocoSelecionado(s, c.query.bloco, "#/foco?manter_rolagem=1", true) + "</div>" +
          '<div class="flex flex-col gap-4">' + cardPlano(s) + cardAplicar(s, false) + cardSync(s) + "</div></div>", { largura: "max-w-7xl" });
      } },
      b: { nome: "Dia a dia, em lista", porque: "Lê como uma agenda no celular: cada dia com as reuniões e os blocos em ordem, e mover fica na própria linha.", render: function (c) {
        var s = c.estado, pre = preFoco(c); if (pre) return pre;
        var dias = DIAS.map(function (d) {
          var itens = (foco(s).ocupado || []).filter(function (o) { return o.dia === d; }).map(function (o) { return { h: o.inicio, html: '<li class="list-row items-center opacity-70"><span class="font-mono text-xs w-24">' + e(hm(o.inicio) + "–" + hm(o.fim)) + '</span><span class="text-sm">' + e(o.titulo) + '</span><span class="badge badge-sm badge-ghost">ocupado</span></li>' }; })
            .concat(orfaos(s).filter(function (o) { return o.dia === d; }).map(function (o) { return { h: o.inicio, html: '<li class="list-row items-center"><span class="font-mono text-xs w-24">' + e(hm(o.inicio) + "–" + hm(o.fim)) + "</span><span class=\"text-sm\">" + B.chip(o.tarefa) + ' bloco antigo</span><span class="badge badge-sm badge-warning badge-soft">tarefa fechada</span></li>' }; }))
            .concat(blocos(s).filter(function (b) { return b.dia === d; }).map(function (b) {
              return { h: b.inicio, html: '<li class="list-row items-center bg-base-200"><span class="font-mono text-xs w-24 font-semibold">' + e(hm(b.inicio) + "–" + hm(b.fim)) + '</span><div class="min-w-0"><div class="flex flex-wrap items-center gap-2">' + B.chip(b.tarefa) + '<a class="link link-hover font-medium" data-ir="#/tarefa/' + e(b.tarefa) + '">' + e(b.t.titulo) + "</a></div>" + botoesMover(b, true) + '</div><span class="badge badge-sm badge-primary">foco</span></li>' };
            })).sort(function (a, b) { return a.h - b.h; });
          return '<section class="flex flex-col gap-2">' + rotulo(d === 0 ? "Hoje · " + B.data(0) : B.data(d)) + (itens.length ? '<ul class="list bg-base-100 border border-base-300 rounded-box">' + itens.map(function (x) { return x.html; }).join("") + "</ul>" : '<p class="text-sm text-muted">Dia livre, sem blocos.</p>') + "</section>";
        }).join("");
        var barra = '<div class="sticky bottom-0 mt-4 card bg-base-100 border border-base-300 shadow"><div class="card-body gap-2 py-3">' + '<div class="flex flex-wrap items-center gap-2"><span class="font-semibold flex-1">' + blocos(s).length + " blocos · " + e(dur(minutos(blocos(s)))) + "</span>" + situacaoFoco(s) + "</div>" + escolhaModo(s) +
          '<details class="collapse collapse-arrow border border-base-300"><summary class="collapse-title text-sm">Ver o que será gravado</summary><div class="collapse-content">' + listaPayload(s) + "</div></details>" + acaoPorta(s) + "</div></div>";
        return B.moldura(c, "foco", cabFoco(s) + '<div class="flex flex-col gap-4">' + dias + "</div>" + '<div class="mt-4">' + cardSync(s) + "</div>" + barra, { largura: "max-w-3xl" });
      } },
      c: { nome: "A porta primeiro", porque: "A decisão da semana é aprovar ou não: o pedido exato, com digest e modo, vem no topo; a grade fica embaixo para conferir.", render: function (c) {
        var s = c.estado, pre = preFoco(c); if (pre) return pre;
        var porta = '<section class="card bg-base-100 border border-primary/40"><div class="card-body gap-3">' + titulo2("Precisa de você: aprovar o plano da semana", situacaoFoco(s)) +
          '<div class="grid md:grid-cols-[minmax(0,1.4fr)_minmax(0,1fr)] gap-4"><div class="flex flex-col gap-2">' + rotulo("O que será gravado") + listaPayload(s) + '<p class="text-xs text-muted">' + blocos(s).length + " blocos · " + e(dur(minutos(blocos(s)))) + " · prazo mais cedo primeiro, folga entre reuniões, teto diário 3h</p></div>" +
          '<div class="flex flex-col gap-2">' + rotulo("Como aplicar") + escolhaModo(s) + "</div></div>" + acaoPorta(s) + "</div></section>";
        return B.moldura(c, "foco", cabFoco(s) + '<div class="flex flex-col gap-4">' + porta +
          '<div class="grid lg:grid-cols-[minmax(0,1.7fr)_minmax(0,1fr)] gap-4 items-start">' + card(titulo2("A semana") + grade(s, c.query.bloco, hrefFoco())) +
          '<div class="flex flex-col gap-4">' + (blocoSelecionado(s, c.query.bloco, "#/foco") || card('<p class="text-sm text-muted">Clique num bloco da grade para mover ou tirar do plano.</p>')) + cardSync(s) + "</div></div></div>", { largura: "max-w-7xl" });
      } },
      d: { nome: "Faixas por dia e tabela de blocos", porque: "Os dias viram faixas horizontais, como um Gantt, e os blocos viram uma tabela editável; aprovar abre um diálogo com o pedido exato.", render: function (c) {
        var s = c.estado, pre = preFoco(c); if (pre) return pre;
        var tu = turno(s), cols = (tu.fim - tu.inicio) * 4, col = function (h) { return Math.round((h - tu.inicio) * 4) + 2; };
        var g = '<div class="overflow-x-auto"><div class="grid min-w-2xl gap-y-2" style="grid-template-columns: 5.5rem repeat(' + cols + ', minmax(0, 1fr))">';
        for (var h = tu.inicio; h < tu.fim; h += 2) g += '<div class="text-2xs text-muted font-mono border-l border-line-soft pl-1" style="grid-row: 1; grid-column: ' + col(h) + ' / span 8">' + pad(h) + ":00</div>";
        DIAS.forEach(function (d, j) {
          var r = j + 2;
          g += '<div class="text-xs font-semibold self-center" style="grid-row: ' + r + '; grid-column: 1">' + e(B.data(d)) + "</div>";
          g += '<div class="bg-base-200 rounded-field h-9" style="grid-row: ' + r + '; grid-column: 2 / -1"></div>';
          (foco(s).ocupado || []).filter(function (o) { return o.dia === d; }).forEach(function (o) { g += '<div class="bg-base-300 rounded-field text-2xs text-muted px-1 h-9 overflow-hidden leading-tight" style="grid-row: ' + r + "; grid-column: " + col(o.inicio) + " / " + col(o.fim) + '">' + e(o.titulo) + "</div>"; });
          orfaos(s).filter(function (o) { return o.dia === d; }).forEach(function (o) { g += '<div class="border border-dashed border-warning rounded-field text-2xs px-1 h-9 overflow-hidden" style="grid-row: ' + r + "; grid-column: " + col(o.inicio) + " / " + col(o.fim) + '">' + e(o.tarefa) + "</div>"; });
          blocos(s).filter(function (b) { return b.dia === d; }).forEach(function (b) { g += '<a class="bg-primary text-primary-content rounded-field text-2xs px-1 h-9 overflow-hidden leading-tight cursor-pointer" data-ir="#/foco?bloco=' + b.i + '" style="grid-row: ' + r + "; grid-column: " + col(b.inicio) + " / " + col(b.fim) + '" title="' + e(b.t.titulo) + '">' + e(b.tarefa) + "</a>"; });
        });
        g += "</div></div>";
        var tabela = '<div class="overflow-x-auto"><table class="table table-sm"><thead><tr><th>Tarefa</th><th>Dia</th><th>Horário</th><th>Prazo</th><th>Mover</th></tr></thead><tbody>' + blocos(s).map(function (b) {
          return '<tr class="' + (String(b.i) === String(c.query.bloco) ? "bg-base-200" : "") + '"><td class="min-w-48">' + B.chip(b.tarefa) + ' <a class="link link-hover" data-ir="#/tarefa/' + e(b.tarefa) + '">' + e(b.t.titulo) + '</a></td><td class="whitespace-nowrap">' + e(B.data(b.dia)) + '</td><td class="font-mono text-xs whitespace-nowrap">' + e(hm(b.inicio) + "–" + hm(b.fim)) + '</td><td class="whitespace-nowrap">' + e(B.relativo(b.t.prazo)) + "</td><td>" + botoesMover(b, true) + "</td></tr>";
        }).join("") + "</tbody></table></div>";
        var dlg = dialogo("rg-dlg-foco", "Aprovar o plano de foco", '<div class="flex flex-col gap-3">' + escolhaModo(s) + listaPayload(s) + acaoPorta(s) + "</div>");
        var acoes = botaoRecalcular() + (foco(s).situacao === "proposto" ? '<button class="btn btn-primary btn-sm" ' + abre("rg-dlg-foco") + ">Aprovar plano…</button>" : '<button class="btn btn-sm" ' + abre("rg-dlg-foco") + ">Ver o aprovado</button>");
        return B.moldura(c, "foco", cabFoco(s, acoes) + '<div class="flex flex-col gap-4">' + card(titulo2("A semana", situacaoFoco(s)) + g + '<p class="text-xs text-muted">cinza: ocupado · cheio: foco · tracejado: bloco antigo de tarefa fechada</p>') +
          '<div class="grid lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)] gap-4 items-start">' + card(titulo2("Blocos (" + blocos(s).length + " · " + dur(minutos(blocos(s))) + ")") + tabela + '<p class="text-xs text-muted">Mexer cria um rascunho novo: o plano volta para a sua aprovação.</p>') +
          '<div class="flex flex-col gap-4">' + cardPlano(s) + cardSync(s) + "</div></div></div>" + dlg, { largura: "max-w-7xl" });
      } },
      e: { nome: "Em três passos", porque: "Para quem prefere ser guiado: revisar os blocos, escolher como aplicar e aprovar, um passo de cada vez.", render: function (c) {
        var s = c.estado, pre = preFoco(c); if (pre) return pre;
        var p = Math.min(3, Math.max(1, Number(c.query.passo) || 1));
        var passos = '<ul class="steps w-full mb-4">' + [["Revisar blocos", 1], ["Como aplicar", 2], ["Aprovar", 3]].map(function (x) {
          return '<li class="step' + (x[1] <= p ? " step-primary" : "") + '"><a class="cursor-pointer" data-ir="#/foco?passo=' + x[1] + '">' + e(x[0]) + "</a></li>";
        }).join("") + "</ul>";
        var corpo;
        if (p === 1) corpo = '<div class="grid lg:grid-cols-[minmax(0,1.7fr)_minmax(0,1fr)] gap-4 items-start">' + card(grade(s, c.query.bloco, hrefFoco("passo=1"))) + '<div class="flex flex-col gap-4">' +
          (blocoSelecionado(s, c.query.bloco, "#/foco?passo=1") || cardPlano(s)) + cardSync(s) + "</div></div>";
        else if (p === 2) corpo = card(titulo2("Como aplicar") + escolhaModo(s) + '<p class="text-xs text-muted">Se a extensão Google estiver desligada, só o ICS fica disponível. O Brain nunca entra no Google: quem grava é o seu agente.</p>', "max-w-2xl");
        else corpo = card(titulo2("Aprovar", situacaoFoco(s)) + '<p class="text-sm">Modo: <span class="font-medium">' + (modoFoco(s) === "agente" ? "pelo agente, na sua Agenda" : "arquivo ICS") + '</span> · <a class="link" data-ir="#/foco?passo=2">mudar</a></p>' + listaPayload(s) + acaoPorta(s), "max-w-2xl");
        var nav = '<div class="flex gap-2 mt-4">' + (p > 1 ? '<a class="btn btn-sm" data-ir="#/foco?passo=' + (p - 1) + '">‹ Voltar</a>' : "") + (p < 3 ? '<a class="btn btn-sm" data-ir="#/foco?passo=' + (p + 1) + '">Próximo ›</a>' : "") + "</div>";
        return B.moldura(c, "foco", cabFoco(s) + passos + corpo + nav, { largura: "max-w-7xl" });
      } }
    }
  }, function (c) { return B.ligada("focus") ? null : desligada(c, "foco", "Foco", "Seus planos e blocos estão guardados. Ligar de novo traz tudo de volta. Blocos já criados na agenda ficam; o Brain não os apaga sozinho."); });

  // =====================================================================================================
  // RELATÓRIOS (extensão reports: O-03, N-02, N-03, N-08, J-03)
  // =====================================================================================================
  var MESES = ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro"];
  function rels(s) { return s.rg_relatorios || []; }
  function relPorId(s, id) { return rels(s).find(function (r) { return r.id === id; }); }
  function modeloRel(id) {
    if (id === "semana") return { tipo: "Semana", assunto: null };
    // "semana-<n>": a semana de n semanas atrás (só a E oferece; a "semana" sem número é a desta semana).
    var w = String(id).match(/^semana-(\d+)$/);
    if (w) return { tipo: "Semana", assunto: null, semana: segunda(0) - 7 * Number(w[1]) };
    if (id === "retrato") return { tipo: "Retrato do painel", assunto: null };
    var m = String(id).match(/^(recap|projeto|pessoa)-(.+)$/);
    if (!m) return null;
    return { tipo: { recap: "Recap", projeto: "Projeto", pessoa: "Pessoa" }[m[1]], assunto: m[2] };
  }
  function nomeRel(s, r) {
    if (r.tipo === "Recap") return "Recap de " + r.assunto;
    if (r.tipo === "Projeto") { var p = (s.projetos || []).find(function (x) { return x.id === r.assunto; }); return "Projeto " + r.assunto + (p ? " · " + p.titulo : ""); }
    if (r.tipo === "Pessoa") return "Pessoa · " + nomePessoaRel(s, r.assunto);
    if (r.tipo === "Semana") return "Semana de " + B.curta(r.semana != null ? r.semana : segunda(r.ultima == null ? 0 : r.ultima));
    return r.tipo;
  }
  function assuntoHtml(s, r) {
    if (r.tipo === "Projeto") return B.chip(r.assunto);
    if (r.tipo === "Pessoa") return pessoaMapeada(r.assunto) ? e(nomePessoaRel(s, r.assunto)) : pessoaLink(r.assunto);
    if (r.tipo === "Recap") return e(r.assunto);
    return '<span class="text-muted">—</span>';
  }
  function ultimaRel(r) { return r.ultima == null ? "ainda não gerado" : B.data(r.ultima) + (r.hora ? " " + r.hora : ""); }
  function destinoRel(r) { return r.destinos && r.destinos.length ? r.destinos.join(" + ") : "—"; }
  function arquivoRel(r, fmt) { return r.id + "-" + B.curta(0).replace("/", "-") + (fmt === "md" ? ".md" : ".html"); }
  function secoesRel(s, r) {
    function linhas(l, f) { return l.map(f); }
    var narrativa = null, secoes = [];
    var abertas = (s.tarefas || []).filter(function (t) { return t.lista === "minhas" && t.coluna !== "feita"; });
    if (r.tipo === "Semana") {
      // Uma semana passada (r.semana, só da E) lê os dias dela; a de sempre lê os últimos 7 dias.
      var ini = r.semana != null ? r.semana : -7, fim = r.semana != null ? r.semana + 6 : 0;
      function naSemana(n) { return n != null && n >= ini && n <= fim; }
      narrativa = r.semana != null && r.semana < segunda(0) ? null : "Semana da galeria: o ponto novo mudou de endereço e o cardápio ficou para a semana que vem, à espera das receitas da Marina-demo.";
      secoes.push({ h: "Decisões", l: linhas((s.decisoes || []).filter(function (d) { return naSemana(d.data) && !subst(d); }), function (d) { return [d.id, d.titulo, B.data(d.data)]; }) });
      secoes.push({ h: "Conquistas", l: linhas((s.conquistas || []).filter(function (w) { return naSemana(w.data); }), function (w) { return [w.id, w.titulo, w.resultado]; }) });
      secoes.push({ h: "Concluídas", l: linhas((s.tarefas || []).filter(function (t) { return t.coluna === "feita" && naSemana(t.fechada); }), function (t) { return [t.id, t.titulo, B.data(t.fechada)]; }) });
      secoes.push({ h: "Atrasadas e devidas", l: linhas((s.tarefas || []).filter(function (t) { return t.coluna !== "feita" && t.prazo != null && t.prazo < 0; }), function (t) { return [t.id, t.titulo, t.quem ? B.pessoa(t.quem) + " deve" : B.relativo(t.prazo)]; }) });
    } else if (r.tipo === "Recap") {
      narrativa = "O mês em que o segundo ponto deixou de ser ideia: projeto executivo aprovado, forno a lenha decidido e o manual de rotinas publicado.";
      secoes.push({ h: "Decisões", l: linhas(s.decisoes || [], function (d) { return [d.id, d.titulo, subst(d) ? "substituída" : B.data(d.data)]; }) });
      secoes.push({ h: "Conquistas", l: linhas(s.conquistas || [], function (w) { return [w.id, w.titulo, w.impacto]; }) });
    } else if (r.tipo === "Projeto") {
      var p = (s.projetos || []).find(function (x) { return x.id === r.assunto; }) || { entregaveis: [] };
      secoes.push({ h: "Entregáveis", l: linhas(p.entregaveis || [], function (d) { return [d.id, d.titulo, d.situacao.replace("-", " ")]; }) });
      secoes.push({ h: "Decisões", l: linhas((s.decisoes || []).filter(function (d) { return d.projeto === r.assunto; }), function (d) { return [d.id, d.titulo, subst(d) ? "substituída" : B.data(d.data)]; }) });
      secoes.push({ h: "Tarefas abertas", l: linhas((s.tarefas || []).filter(function (t) { return t.projeto === r.assunto && t.coluna !== "feita"; }), function (t) { return [t.id, t.titulo, B.relativo(t.prazo)]; }) });
    } else if (r.tipo === "Pessoa") {
      secoes.push({ h: "Deve a você", l: linhas((s.tarefas || []).filter(function (t) { return t.quem === r.assunto; }), function (t) { return [t.id, t.titulo, B.relativo(t.prazo)]; }) });
      secoes.push({ h: "Decidiram juntos", l: linhas((s.decisoes || []).filter(function (d) { return (d.por || []).indexOf(r.assunto) >= 0; }), function (d) { return [d.id, d.titulo, B.data(d.data)]; }) });
      secoes.push({ h: "Conversas", l: linhas((s.documentos || []).filter(function (d) { return (d.pessoas || []).indexOf(r.assunto) >= 0; }), function (d) { return [d.id, d.titulo, B.data(d.data)]; }) });
    } else {
      secoes.push({ h: "Objetivos", l: linhas(s.objetivos || [], function (g) { return [g.id, g.titulo, g.pct + "% · " + (g.saude === "em-risco" ? "em risco" : "em dia")]; }) });
      secoes.push({ h: "Números", l: [[null, "Minhas abertas", String(abertas.length)], [null, "Me devem", String((s.tarefas || []).filter(function (t) { return t.lista === "aguardando"; }).length)]] });
    }
    return { narrativa: narrativa, secoes: secoes };
  }
  function leitorRel(s, r) {
    if (r.ultima == null) return '<div class="flex flex-col items-start gap-2"><p class="text-muted">Este relatório ainda não foi gerado.</p><button class="btn btn-primary btn-sm" data-acao="rg_rel_gerar" data-id="' + e(r.id) + '" data-ficar="1">Gerar agora</button></div>';
    var x = secoesRel(s, r);
    return '<article class="flex flex-col gap-4 max-w-prose">' + (x.narrativa ? '<div class="flex flex-col gap-1">' + rotulo("Resumo") + "<p>" + e(x.narrativa) + '</p><p class="text-xs text-muted">texto escrito pelo agente</p></div>' : "") +
      x.secoes.map(function (sec) {
        return '<div class="flex flex-col gap-1">' + rotulo(sec.h) + (sec.l.length ? '<ul class="flex flex-col gap-1">' + sec.l.map(function (it) {
          return '<li class="flex flex-wrap items-center gap-2">' + (it[0] ? B.chip(it[0]) : "") + "<span>" + e(it[1]) + '</span><span class="text-xs text-muted">' + e(it[2] || "") + "</span></li>";
        }).join("") + "</ul>" : '<p class="text-sm text-muted">Nada nesta seção.</p>') + "</div>";
      }).join("") + '<p class="text-xs text-muted">Números e listas: do modelo · layout: modelo Liquid com escape automático.</p></article>';
  }
  function formExportar(s, r) {
    var g = B.ligada("google"), drive = (r.destinos || []).indexOf("Drive") >= 0 && g;
    return '<form class="flex flex-wrap items-end gap-3" data-acao="rg_rel_exportar" data-id="' + e(r.id) + '">' +
      campo("Formato", '<div class="join"><input class="join-item btn btn-sm" type="radio" name="formato" value="html" aria-label="HTML interativo"' + (r.formato !== "md" ? " checked" : "") + '><input class="join-item btn btn-sm" type="radio" name="formato" value="md" aria-label="Markdown"' + (r.formato === "md" ? " checked" : "") + "></div>") +
      campo("Destino", '<div class="join"><input class="join-item btn btn-sm" type="radio" name="destino" value="local" aria-label="Pasta local"' + (drive ? "" : " checked") + '><input class="join-item btn btn-sm" type="radio" name="destino" value="local+drive" aria-label="Pasta local e Drive"' + (drive ? " checked" : "") + (g ? "" : " disabled") + "></div>") +
      '<button class="btn btn-primary btn-sm mb-1"' + (r.ultima == null ? " disabled" : "") + ">Exportar</button>" +
      '<p class="text-xs text-muted w-full">' + (g ? "O Drive é gravado pelo conector do seu agente. " : "O Drive precisa da extensão Google (pelo seu agente). ") + "O arquivo novo substitui o anterior no mesmo destino; os destinos ficam lembrados.</p></form>";
  }
  function cardComo() { return card(titulo2("Como é feito") + '<p class="text-sm">Números e listas: do modelo. Texto da semana e do recap: escrito pelo agente. Layout: modelo Liquid com escape automático; a extensão é declarativa, não roda código próprio.</p>'); }
  function cardRotina(s) {
    var r = s.rg_rel_rotina || { ativa: false, quando: "toda sexta, 18:00" };
    return card(titulo2("Rotina") + '<label class="label gap-2 text-sm text-base-content"><input type="checkbox" class="toggle toggle-sm" data-acao="rg_rel_rotina"' + (r.ativa ? " checked" : "") + "> Semana: " + e(r.quando) + "</label>" +
      '<p class="text-xs text-muted">Rotina da extensão, depois do passo do agente no Auto-sync. Rotinas nunca aprovam nem publicam: o arquivo fica na pasta local até você exportar.</p>');
  }
  function opcoesGerar(s) {
    var mesAtual = MESES[HOJE.getMonth()], mesAnt = MESES[(HOJE.getMonth() + 11) % 12];
    var o = [["semana", "Semana (esta)"], ["recap-" + mesAtual, "Recap de " + mesAtual + " (até hoje)"], ["recap-" + mesAnt, "Recap de " + mesAnt]]
      .concat((s.projetos || []).map(function (p) { return ["projeto-" + p.id, "Projeto " + p.id + " · " + p.titulo]; }))
      .concat((s.contatos || []).map(function (p) { return ["pessoa-" + p.id, "Pessoa · " + p.nome]; }))
      .concat([["retrato", "Retrato do painel"]]);
    return o.map(function (x) { return '<option value="' + e(x[0]) + '">' + e(x[1]) + "</option>"; }).join("");
  }
  function formGerar(s, cancelar) {
    return '<form class="flex flex-col gap-1" data-acao="rg_rel_gerar">' + campo("Relatório", '<select class="select w-full" name="id">' + opcoesGerar(s) + "</select>", "Gerado dos dados agora; o texto da semana e do recap vem do agente.") +
      '<div class="flex gap-2 mt-2"><button class="btn btn-primary btn-sm">Gerar</button>' + (cancelar || "") + "</div></form>";
  }
  // ---- E (escolhida pelo dono, 2026-12-15): "Em 'Gerar relatório', pode filtrar o tipo. Se for tipo <> de pessoa, traga
  // um seletor. Se for uma pessoa, traga uma caixa de texto pesquisável que vai auto-preenchendo ao digitar. Podemos ter
  // >100 pessoas mapeadas no Brain". As pessoas mapeadas além dos 4 contatos da demo ficam só aqui (papéis da padaria
  // com número, nunca nomes de gente), para não encher Pessoas, Ir para… e os filtros das outras telas.
  var PAPEIS_MAPEADOS = [["Fornecedor de farinha", "fornecedor"], ["Fornecedora de laticínios", "fornecedora"], ["Produtor de ovos", "produtor local"],
    ["Produtora de frutas", "produtora local"], ["Entregador", "entrega"], ["Cliente de encomendas", "cliente"], ["Atendente do balcão", "equipe"],
    ["Padeiro do turno da noite", "equipe"], ["Confeiteira auxiliar", "equipe"], ["Técnico do forno", "manutenção"],
    ["Representante de embalagens", "fornecedor"], ["Freguês fiel", "cliente"]];
  var MAPEADAS = [];
  PAPEIS_MAPEADOS.forEach(function (p, i) { for (var n = 1; n <= 9; n++) MAPEADAS.push({ id: "mapeada-" + (i * 9 + n), nome: p[0] + " " + n, papel: p[1] }); });
  function pessoaMapeada(id) { return MAPEADAS.find(function (x) { return x.id === id; }) || null; }
  function nomePessoaRel(s, id) { var m = pessoaMapeada(id); return m ? m.nome : B.pessoa(id); }
  function pessoasRel(s) { return (s.contatos || []).map(function (p) { return { id: p.id, nome: p.nome, papel: p.papel }; }).concat(MAPEADAS); }
  var TIPOS_E = [["semana", "Semana"], ["recap", "Recap do mês"], ["projeto", "Projeto"], ["pessoa", "Pessoa"], ["retrato", "Retrato do painel"]];
  function formGerarE(s) {
    var seg = segunda(0), mesAtual = MESES[HOJE.getMonth()], mesAnt = MESES[(HOJE.getMonth() + 11) % 12], pessoas = pessoasRel(s);
    window.RgRel.lista = pessoas;
    function sel(nome, ops) { return '<select class="select w-full" name="id" aria-label="' + e(nome) + '"' + ">" + ops.map(function (o) { return '<option value="' + e(o[0]) + '">' + e(o[1]) + "</option>"; }).join("") + "</select>"; }
    function grupo(tipo, html, on) { return '<div data-rg-tipo="' + tipo + '"' + (on ? "" : ' class="hidden"') + ">" + (on ? html : html.replace(/<(select|input)\b/g, "<$1 disabled")) + "</div>"; }
    var semanas = [0, 1, 2, 3].map(function (n) { return [n ? "semana-" + n : "semana", rotuloSemana(seg - 7 * n) + (n ? "" : " (até hoje)")]; });
    var grupos =
      grupo("semana", campo("Qual semana", sel("Qual semana", semanas)), true) +
      grupo("recap", campo("Qual mês", sel("Qual mês", [["recap-" + mesAtual, mesAtual + " (até hoje)"], ["recap-" + mesAnt, mesAnt]]))) +
      grupo("projeto", campo("Qual projeto", sel("Qual projeto", (s.projetos || []).map(function (p) { return ["projeto-" + p.id, p.id + " · " + p.titulo]; })))) +
      grupo("pessoa", campo("Qual pessoa", '<div class="relative" data-rg-combo><input class="input w-full" type="text" role="combobox" aria-autocomplete="list" aria-expanded="false" aria-controls="rg-pessoas-lista" autocomplete="off" spellcheck="false"' +
        ' placeholder="Digite parte do nome ou do papel" aria-label="Qual pessoa" oninput="RgRel.buscar(this)" onfocus="RgRel.buscar(this)" onkeydown="RgRel.tecla(event, this)" onblur="RgRel.fechar(this)">' +
        '<input type="hidden" name="id" value="pessoa-"><ul id="rg-pessoas-lista" role="listbox" aria-label="Pessoas" class="hidden absolute left-0 right-0 z-20 mt-1 menu w-full flex-nowrap bg-base-100 border border-base-300 rounded-box shadow max-h-72 overflow-y-auto"></ul></div>',
        pessoas.length + " pessoas mapeadas no Brain. ↑ ↓ para mover, Enter ou clique para escolher.")) +
      grupo("retrato", '<input type="hidden" name="id" value="retrato"><p class="text-sm text-muted py-2">O retrato não tem assunto: é o painel inteiro como está agora.</p>');
    return '<form class="flex flex-col gap-1" data-acao="rg_rel_gerar" data-por-semana="1">' +
      campo("Tipo", '<select class="select w-full" aria-label="Tipo de relatório" onchange="RgRel.tipo(this)">' + TIPOS_E.map(function (t) { return '<option value="' + t[0] + '">' + e(t[1]) + "</option>"; }).join("") + "</select>") +
      grupos + '<p class="text-xs text-muted">Gerado dos dados agora; o texto da semana e do recap vem do agente.</p>' +
      '<div class="flex gap-2 mt-2"><button class="btn btn-primary btn-sm">Gerar</button></div></form>';
  }
  // O tipo troca o campo de baixo sem redesenhar a tela; a caixa de pessoa filtra a lista a cada tecla.
  var MAX_SUGESTOES = 8;
  window.RgRel = {
    lista: [],
    norm: function (t) { return String(t || "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase(); },
    tipo: function (sel) {
      sel.form.querySelectorAll("[data-rg-tipo]").forEach(function (g) {
        var on = g.dataset.rgTipo === sel.value; g.classList.toggle("hidden", !on);
        g.querySelectorAll("input, select").forEach(function (x) { x.disabled = !on; });
      });
      if (sel.value === "pessoa") { var i = sel.form.querySelector("[role=combobox]"); if (i) i.focus(); }
    },
    partes: function (inp) { var box = inp.closest("[data-rg-combo]"); return { ul: box.querySelector("[role=listbox]"), hid: box.querySelector("input[type=hidden]") }; },
    buscar: function (inp) {
      var x = RgRel.partes(inp), q = RgRel.norm(inp.value.trim());
      if (inp.value !== inp.dataset.nome) x.hid.value = "pessoa-";
      var achadas = RgRel.lista.filter(function (p) { return !q || RgRel.norm(p.nome + " " + p.papel).indexOf(q) >= 0; });
      var mostrar = achadas.slice(0, MAX_SUGESTOES);
      inp.dataset.ativo = mostrar.length ? "0" : "-1";
      x.ul.innerHTML = mostrar.length ? mostrar.map(function (p, i) {
        return '<li role="option" id="rg-op-' + i + '" data-id="' + e(p.id) + '" data-nome="' + e(p.nome) + '" aria-selected="' + (i === 0) + '" onmousedown="RgRel.clicar(event, this)">' +
          '<a class="flex flex-wrap items-baseline gap-x-2' + (i === 0 ? " menu-active" : "") + '"><span>' + e(p.nome) + '</span><span class="text-xs opacity-70">' + e(p.papel) + "</span></a></li>";
      }).join("") + (achadas.length > mostrar.length ? '<li class="menu-title text-xs font-normal">Mais ' + (achadas.length - mostrar.length) + ": continue digitando para afinar</li>" : "") :
        '<li class="px-3 py-2 text-sm text-muted">Nenhuma pessoa com “' + e(inp.value.trim()) + "”</li>";
      x.ul.classList.remove("hidden"); inp.setAttribute("aria-expanded", "true");
      if (mostrar.length) inp.setAttribute("aria-activedescendant", "rg-op-0"); else inp.removeAttribute("aria-activedescendant");
    },
    mover: function (inp, passo) {
      var ops = RgRel.partes(inp).ul.querySelectorAll("[role=option]"); if (!ops.length) return;
      var i = Math.max(0, Math.min(ops.length - 1, Number(inp.dataset.ativo || 0) + passo));
      ops.forEach(function (li, k) { li.setAttribute("aria-selected", String(k === i)); li.firstChild.classList.toggle("menu-active", k === i); });
      inp.dataset.ativo = String(i); inp.setAttribute("aria-activedescendant", ops[i].id); ops[i].scrollIntoView({ block: "nearest" });
    },
    escolher: function (inp, li) {
      var x = RgRel.partes(inp);
      inp.value = li.dataset.nome; inp.dataset.nome = li.dataset.nome; x.hid.value = "pessoa-" + li.dataset.id;
      RgRel.esconder(inp);
    },
    esconder: function (inp) { RgRel.partes(inp).ul.classList.add("hidden"); inp.setAttribute("aria-expanded", "false"); inp.removeAttribute("aria-activedescendant"); },
    clicar: function (ev, li) { ev.preventDefault(); var inp = li.closest("[data-rg-combo]").querySelector("[role=combobox]"); RgRel.escolher(inp, li); },
    tecla: function (ev, inp) {
      var aberta = !RgRel.partes(inp).ul.classList.contains("hidden");
      if (ev.key === "ArrowDown" || ev.key === "ArrowUp") { ev.preventDefault(); if (!aberta) RgRel.buscar(inp); else RgRel.mover(inp, ev.key === "ArrowDown" ? 1 : -1); return; }
      if (ev.key === "Escape" && aberta) { ev.preventDefault(); RgRel.esconder(inp); return; }
      if (ev.key === "Enter" && aberta) {
        ev.preventDefault();
        var ops = RgRel.partes(inp).ul.querySelectorAll("[role=option]"), i = Number(inp.dataset.ativo || -1);
        if (ops[i]) RgRel.escolher(inp, ops[i]);
      }
    },
    fechar: function (inp) { setTimeout(function () { RgRel.esconder(inp); }, 120); }
  };
  function botaoGerarDialogo() { return '<button class="btn btn-primary btn-sm" ' + abre("rg-dlg-gerar") + ">Gerar relatório " + B.kbd("n") + "</button>"; }
  function dlgGerar(s) { return dialogo("rg-dlg-gerar", "Gerar relatório", formGerar(s, fechaDialogo())); }
  function subRel() { return "Gerados dos dados; narrativas escritas pelo agente. Markdown ou HTML, na pasta local ou no Drive."; }
  function vazioRel(c, botao) {
    return vazioCard("Nenhum relatório ainda", "A rotina gera o da semana toda sexta às 18:00. Você também pode gerar um agora: Gerar relatório (n).", botao + (primeiraVez(c) ? '<a class="btn" data-ir="#/wz-inicio">Continuar a configuração</a>' : ""));
  }
  function detalheRelPagina(c, r, voltar) {
    var s = c.estado;
    if (!r) return B.moldura(c, "relatorios", B.cabecalho("Relatórios", "") + vazioCard("Relatório não encontrado", "Este endereço não aponta para um relatório desta instância.", '<a class="btn" data-ir="#/relatorios">Ver os relatórios</a>'));
    return B.moldura(c, "relatorios", '<a class="link text-sm" data-ir="' + e(voltar || "#/relatorios") + '">← Relatórios</a>' +
      B.cabecalho(nomeRel(s, r), "última versão: " + ultimaRel(r) + " · destino: " + destinoRel(r), r.ultima != null ? '<button class="btn btn-sm" data-acao="rg_rel_gerar" data-id="' + e(r.id) + '" data-ficar="1">Gerar de novo</button>' : "") +
      '<div class="grid lg:grid-cols-[minmax(0,1.6fr)_minmax(0,1fr)] gap-4 items-start">' + card(leitorRel(s, r)) + '<div class="flex flex-col gap-4">' + card(titulo2("Exportar") + formExportar(s, r)) + cardComo() + "</div></div>");
  }

  Proto.acao("rg_rel_gerar", function (s, d) {
    var lista = s.rg_relatorios = s.rg_relatorios || [], r = lista.find(function (x) { return x.id === d.id; });
    if (d.id === "pessoa-") return { aviso: "Escolha uma pessoa da lista: digite parte do nome ou do papel", tipo: "erro" };
    // Do formulário da E (data-por-semana): a semana escolhida é a que vale. Se já há um relatório dessa mesma semana,
    // ele é gerado de novo (o novo substitui o anterior); senão nasce um com id livre. Nunca dois com a mesma segunda.
    if (d.porSemana && /^semana(-\d+)?$/.test(d.id || "")) {
      var alvo = modeloRel(d.id).semana; if (alvo == null) alvo = segunda(0);
      r = lista.find(function (x) { return x.tipo === "Semana" && (x.semana != null ? x.semana : segunda(x.ultima == null ? 0 : x.ultima)) === alvo; }) || null;
      if (!r) {
        var nid = d.id, k = 0;
        if (relPorId(s, nid)) nid = "semana-" + Math.round((segunda(0) - alvo) / 7);
        while (relPorId(s, nid)) nid = "semana-" + Math.round((segunda(0) - alvo) / 7) + "-" + (++k);
        r = { id: nid, tipo: "Semana", assunto: null, destinos: ["pasta local"], formato: "html" }; lista.push(r);
      }
      r.semana = alvo;
    }
    if (!r) { var m = modeloRel(d.id); if (!m) return { aviso: "Escolha um relatório", tipo: "erro" }; r = { id: d.id, tipo: m.tipo, assunto: m.assunto, destinos: ["pasta local"], formato: "html" }; if (m.semana != null) r.semana = m.semana; lista.push(r); }
    r.ultima = 0; r.hora = "agora";
    if (!r.destinos || !r.destinos.length) r.destinos = ["pasta local"];
    anotar(s, "você", "Gerou o relatório " + nomeRel(s, r), "números do modelo · texto do agente · pasta local", "relatorios");
    var aqui = Proto.rota(), mesma = aqui.tela === "relatorios" && aqui.params[0] === r.id;
    return { aviso: nomeRel(s, r) + " gerado", ir: d.ficar || mesma ? null : "#/relatorios/" + r.id };
  });
  Proto.acao("rg_rel_exportar", function (s, d) {
    var r = relPorId(s, d.id); if (!r) return {};
    if (r.ultima == null) return { aviso: "Gere o relatório antes de exportar", tipo: "erro" };
    var drive = d.destino === "local+drive";
    if (drive && !B.ligada("google")) return { aviso: "O Drive precisa da extensão Google ligada; a pasta local funciona sem nada", tipo: "erro" };
    var fmt = d.formato === "md" ? "md" : "html", arq = arquivoRel(r, fmt);
    r.formato = fmt; r.destinos = drive ? ["pasta local", "Drive"] : ["pasta local"];
    anotar(s, "você", "Exportou " + nomeRel(s, r), arq + " · " + r.destinos.join(" + ") + (drive ? " (o agente grava no Drive)" : ""), "relatorios");
    return { aviso: "Exportado: " + arq + " em " + r.destinos.join(" e ") + " · substitui o anterior" };
  });
  Proto.acao("rg_rel_rotina", function (s) {
    var r = s.rg_rel_rotina = s.rg_rel_rotina || { ativa: false, quando: "toda sexta, 18:00" };
    r.ativa = !r.ativa;
    return { aviso: r.ativa ? "Rotina da semana ligada: " + r.quando : "Rotina da semana desligada: o relatório só sai quando você pedir" };
  });

  // Rodada 2 (dono, 2026-12-15: "As opções A, C, E estão iguais"): na rodada 1, A, C e E mandavam todo endereço
  // #/relatorios/<id> para a mesma página de detalhe (detalheRelPagina); como Gerar leva a esse endereço e trocar de
  // versão o mantém, as três ficavam idênticas. Agora cada versão abre e exporta do seu jeito: A em página própria,
  // B lado a lado, C numa janela por cima dos cartões, D em abas e E expandindo no próprio histórico.
  registrar("relatorios", {
    titulo: "Relatórios",
    rodada: 2,
    recomendada: "c",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Tabela e página própria", porque: "Como no desenho: a lista em tabela com a última versão e o destino; abrir leva a uma página só do relatório, com o texto à esquerda e exportar (formato e destino) à direita.", render: function (c) {
        var s = c.estado;
        if (c.params[0] && !primeiraVez(c)) return detalheRelPagina(c, relPorId(s, c.params[0]));
        var cab = B.cabecalho("Relatórios", subRel(), botaoGerarDialogo());
        if (primeiraVez(c) || !rels(s).length) return B.moldura(c, "relatorios", cab + vazioRel(c, botaoGerarDialogo()) + dlgGerar(s));
        var linhas = rels(s).map(function (r) {
          return '<tr><td class="font-medium">' + e(r.tipo) + "</td><td>" + assuntoHtml(s, r) + '</td><td class="whitespace-nowrap">' + e(ultimaRel(r)) + "</td><td>" + e(destinoRel(r)) + '</td><td class="text-right">' +
            (r.ultima == null ? '<button class="btn btn-sm" data-acao="rg_rel_gerar" data-id="' + e(r.id) + '">Gerar</button>' : '<a class="btn btn-sm" data-ir="#/relatorios/' + e(r.id) + '">Abrir</a>') + "</td></tr>";
        }).join("");
        return B.moldura(c, "relatorios", cab + '<div class="flex flex-col gap-4"><div class="card bg-base-100 border border-base-300 overflow-x-auto"><table class="table table-sm"><thead><tr><th>Tipo</th><th>Assunto</th><th>Última versão</th><th>Destino</th><th></th></tr></thead><tbody>' + linhas + "</tbody></table></div>" +
          '<div class="grid md:grid-cols-2 gap-4">' + cardComo() + cardRotina(s) + "</div></div>" + dlgGerar(s));
      } },
      b: { nome: "Lista e leitor lado a lado", porque: "Na revisão da sexta você abre, lê e exporta sem sair da página: a lista à esquerda e o relatório aberto à direita, com exportar (formato e destino) no topo dele.", render: function (c) {
        var s = c.estado, cab = B.cabecalho("Relatórios", subRel(), botaoGerarDialogo());
        if (primeiraVez(c) || !rels(s).length) return B.moldura(c, "relatorios", cab + vazioRel(c, botaoGerarDialogo()) + dlgGerar(s));
        var sel = relPorId(s, c.params[0]) || rels(s).find(function (r) { return r.ultima != null; }) || rels(s)[0];
        var lista = '<div class="flex flex-col gap-4"><ul class="menu bg-base-100 border border-base-300 rounded-box w-full">' + rels(s).map(function (r) {
          return '<li><a class="flex flex-col items-start gap-0' + (r.id === sel.id ? " menu-active" : "") + '" data-ir="#/relatorios/' + e(r.id) + '"><span class="font-medium">' + e(nomeRel(s, r)) + '</span><span class="text-xs opacity-70">' + e(ultimaRel(r)) + " · " + e(destinoRel(r)) + "</span></a></li>";
        }).join("") + "</ul>" + cardRotina(s) + "</div>";
        var leitor = card('<div class="flex flex-wrap items-start gap-2"><div class="flex-1 min-w-0"><h2 class="text-lg font-semibold">' + e(nomeRel(s, sel)) + '</h2><p class="text-xs text-muted">última versão: ' + e(ultimaRel(sel)) + " · " + e(destinoRel(sel)) + "</p></div>" +
          (sel.ultima != null ? '<button class="btn btn-ghost btn-sm" data-acao="rg_rel_gerar" data-id="' + e(sel.id) + '" data-ficar="1">Gerar de novo</button>' : "") + "</div>" +
          (sel.ultima != null ? '<div class="rounded-box border border-base-300 p-3">' + formExportar(s, sel) + "</div>" : "") + leitorRel(s, sel));
        return B.moldura(c, "relatorios", cab + '<div class="grid lg:grid-cols-[18rem_minmax(0,1fr)] gap-4 items-start">' + lista + leitor + "</div>" + dlgGerar(s), { largura: "max-w-7xl" });
      } },
      c: { nome: "Cartões, e o relatório abre por cima", porque: "Cada tipo de relatório num cartão com exportar rápido em Markdown ou HTML. Abrir mostra o relatório numa janela por cima dos cartões (no celular, sobe de baixo), com exportar no rodapé; fechar volta para os cartões.", render: function (c) {
        var s = c.estado;
        var cab = B.cabecalho("Relatórios", subRel(), botaoGerarDialogo());
        if (primeiraVez(c) || !rels(s).length) return B.moldura(c, "relatorios", cab + vazioRel(c, botaoGerarDialogo()) + dlgGerar(s));
        var desc = { Semana: "O que andou, o que travou e o que vem; para a revisão da sexta.", Recap: "O mês em decisões e conquistas; para a avaliação.", Projeto: "Entregáveis, decisões e tarefas de um projeto.", Pessoa: "O que vocês combinaram e o que ela deve; para preparar o 1:1.", "Retrato do painel": "Objetivos e números de hoje, num arquivo para mandar." };
        function destinoDe(r) { return (r.destinos || []).indexOf("Drive") >= 0 && B.ligada("google") ? "local+drive" : "local"; }
        function exportarRapido(r, cls) {
          return '<button class="btn ' + cls + '" data-acao="rg_rel_exportar" data-id="' + e(r.id) + '" data-formato="md" data-destino="' + destinoDe(r) + '">Markdown</button><button class="btn ' + cls + '" data-acao="rg_rel_exportar" data-id="' + e(r.id) + '" data-formato="html" data-destino="' + destinoDe(r) + '">HTML</button>';
        }
        var cartoes = rels(s).map(function (r) {
          var ok = r.ultima != null;
          return '<article class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><div class="flex flex-wrap items-center gap-2"><h2 class="font-semibold flex-1">' + e(nomeRel(s, r)) + "</h2>" + (ok ? "" : '<span class="badge badge-sm badge-ghost">nunca gerado</span>') + "</div>" +
            '<p class="text-sm text-muted">' + e(desc[r.tipo] || "") + '</p><p class="text-xs">' + e(ultimaRel(r)) + " · " + e(destinoRel(r)) + "</p>" +
            '<div class="card-actions mt-auto pt-2">' + (ok ? '<a class="btn btn-sm" data-ir="#/relatorios/' + e(r.id) + '">Abrir</a>' + exportarRapido(r, "btn-ghost btn-sm")
              : '<button class="btn btn-sm" data-acao="rg_rel_gerar" data-id="' + e(r.id) + '">Gerar</button>') + "</div></div></article>";
        }).join("");
        // Aberto: a janela por cima vem do endereço (#/relatorios/<id>), então voltar no navegador também fecha.
        var janela = "";
        if (c.params[0]) {
          var sel = relPorId(s, c.params[0]);
          var corpoJanela = !sel ? '<h2 class="text-lg font-semibold">Relatório não encontrado</h2><p class="text-muted">Este endereço não aponta para um relatório desta instância.</p>' :
            '<div class="flex items-start gap-2"><div class="flex-1 min-w-0"><h2 class="text-lg font-semibold">' + e(nomeRel(s, sel)) + '</h2><p class="text-xs text-muted">última versão: ' + e(ultimaRel(sel)) + " · destino: " + e(destinoRel(sel)) + "</p></div>" +
              '<a class="btn btn-ghost btn-sm btn-circle" data-ir="#/relatorios" aria-label="Fechar">✕</a></div>' +
              '<div class="overflow-y-auto max-h-[60dvh] py-2">' + leitorRel(s, sel) + "</div>" +
              (sel.ultima != null ? '<div class="modal-action flex-wrap items-center justify-start gap-2 border-t border-base-300 pt-3 mt-0"><span class="text-sm text-muted">Exportar para ' + e(destinoRel(sel)) + ":</span>" + exportarRapido(sel, "btn-primary btn-sm") +
                '<span class="flex-1"></span><button class="btn btn-ghost btn-sm" data-acao="rg_rel_gerar" data-id="' + e(sel.id) + '" data-ficar="1">Gerar de novo</button></div>' : "");
          janela = '<div class="modal modal-open modal-bottom sm:modal-middle" role="dialog" aria-modal="true"><div class="modal-box sm:max-w-3xl flex flex-col gap-2">' + corpoJanela + "</div>" +
            '<a class="modal-backdrop" data-ir="#/relatorios" aria-label="Fechar">fechar</a></div>';
        }
        return B.moldura(c, "relatorios", cab + '<div class="flex flex-col gap-4"><div class="grid sm:grid-cols-2 xl:grid-cols-3 gap-4">' + cartoes + '</div><div class="grid md:grid-cols-2 gap-4">' + cardComo() + cardRotina(s) + "</div></div>" + dlgGerar(s) + janela, { largura: "max-w-7xl" });
      } },
      d: { nome: "O relatório da semana já aberto", porque: "Quase sempre você quer o da semana: ele abre direto, os outros ficam em abas no topo e exportar abre num menu no cabeçalho.", render: function (c) {
        var s = c.estado, cab0 = B.cabecalho("Relatórios", subRel(), botaoGerarDialogo());
        if (primeiraVez(c) || !rels(s).length) return B.moldura(c, "relatorios", cab0 + vazioRel(c, botaoGerarDialogo()) + dlgGerar(s));
        var sel = relPorId(s, c.params[0]) || relPorId(s, "semana") || rels(s)[0];
        var abas = '<div role="tablist" class="tabs tabs-border overflow-x-auto flex-nowrap mb-4">' + rels(s).map(function (r) {
          return '<a role="tab" class="tab whitespace-nowrap' + (r.id === sel.id ? " tab-active" : "") + '" data-ir="#/relatorios/' + e(r.id) + '">' + e(r.tipo === "Projeto" || r.tipo === "Pessoa" || r.tipo === "Recap" ? r.tipo + ": " + (r.tipo === "Pessoa" ? B.pessoa(r.assunto) : r.assunto) : r.tipo) + "</a>";
        }).join("") + "</div>";
        var exportar = sel.ultima != null ? '<details class="dropdown dropdown-end"><summary class="btn btn-primary btn-sm">Exportar</summary><div class="dropdown-content z-10 card card-sm bg-base-100 border border-base-300 shadow w-80 mt-1"><div class="card-body">' + formExportar(s, sel) + "</div></div></details>" : "";
        var cab = B.cabecalho(nomeRel(s, sel), "última versão: " + ultimaRel(sel) + " · destino: " + destinoRel(sel), (sel.ultima != null ? '<button class="btn btn-ghost btn-sm" data-acao="rg_rel_gerar" data-id="' + e(sel.id) + '" data-ficar="1">Gerar de novo</button>' : "") + exportar + '<button class="btn btn-ghost btn-sm" ' + abre("rg-dlg-gerar") + ">Outro…</button>");
        return B.moldura(c, "relatorios", abas + cab + card(leitorRel(s, sel)) + '<div class="grid md:grid-cols-2 gap-4 mt-4">' + cardComo() + cardRotina(s) + "</div>" + dlgGerar(s), { largura: "max-w-4xl" });
      } },
      e: { nome: "Gerar primeiro, histórico que abre no lugar", porque: "Quando o relatório é para mandar a alguém: escolher e gerar fica no topo; o que já saiu vira um histórico por data. Abrir expande o relatório ali mesmo, dentro do histórico, com exportar logo abaixo do título.", render: function (c) {
        var s = c.estado;
        var cab = B.cabecalho("Relatórios", subRel());
        // fieldset tem largura mínima = a da opção mais longa do select; no celular isso vazava a página.
        var gerar = card(titulo2("Gerar relatório") + '<div class="[&_fieldset]:min-w-0 [&_fieldset]:grid-cols-1 [&_select]:min-w-0 [&_.label]:whitespace-normal">' + formGerarE(s) + "</div>");
        if (primeiraVez(c) || !rels(s).length) return B.moldura(c, "relatorios", cab + '<div class="flex flex-col gap-4 max-w-2xl">' + gerar + vazioRel(c, "") + "</div>");
        var aberto = c.params[0] || null, sel = aberto ? relPorId(s, aberto) : null;
        var feitos = rels(s).filter(function (r) { return r.ultima != null; }).sort(function (a, b) { return b.ultima - a.ultima; }), nunca = rels(s).filter(function (r) { return r.ultima == null; });
        var hist = '<ul class="timeline timeline-vertical timeline-compact">' + feitos.map(function (r, i) {
          var on = sel && sel.id === r.id;
          var topo = '<div class="flex flex-wrap items-center gap-2 w-full"><div class="flex-1 min-w-0"><p class="text-xs text-muted">' + e(ultimaRel(r)) + "</p>" +
            '<a class="link link-hover font-medium" data-ir="' + (on ? "#/relatorios" : "#/relatorios/" + e(r.id)) + '">' + e(nomeRel(s, r)) + '</a><p class="text-xs text-muted">' + e(destinoRel(r)) + " · " + e(r.formato === "md" ? "Markdown" : "HTML") + "</p></div>" +
            (on ? '<a class="btn btn-ghost btn-sm" data-ir="#/relatorios">Fechar</a>' : '<a class="btn btn-sm" data-ir="#/relatorios/' + e(r.id) + '">Abrir</a>') + "</div>";
          var aberto_ = on ? '<div class="w-full flex flex-col gap-3 border-t border-base-300 pt-3 mt-1"><div class="flex flex-wrap items-end gap-2">' + formExportar(s, r) + "</div>" +
            '<button class="btn btn-ghost btn-sm self-start" data-acao="rg_rel_gerar" data-id="' + e(r.id) + '" data-ficar="1">Gerar de novo</button>' + leitorRel(s, r) + "</div>" : "";
          return "<li>" + (i ? "<hr>" : "") + '<div class="timeline-middle"><span class="status ' + (on ? "status-success" : "status-primary") + '"></span></div><div class="timeline-end timeline-box mb-3 w-full flex flex-col gap-2' + (on ? " border-primary/40" : "") + '">' + topo + aberto_ + "</div>" + (i < feitos.length - 1 ? "<hr>" : "") + "</li>";
        }).join("") + "</ul>";
        var aviso = aberto && !sel ? '<div role="alert" class="alert alert-warning alert-soft mb-2"><span>Este endereço não aponta para um relatório desta instância.</span><a class="btn btn-ghost btn-xs" data-ir="#/relatorios">Fechar</a></div>' : "";
        var pendentes = nunca.length ? '<div class="flex flex-col gap-2 mt-2">' + rotulo("Ainda não gerados") + '<ul class="flex flex-col gap-1">' + nunca.map(function (r) {
          var on = sel && sel.id === r.id;
          return '<li class="flex flex-wrap items-center gap-2' + (on ? " rounded-box border border-primary/40 p-2" : "") + '"><span class="flex-1">' + e(nomeRel(s, r)) + '</span><button class="btn btn-sm" data-acao="rg_rel_gerar" data-id="' + e(r.id) + '">Gerar</button></li>';
        }).join("") + "</ul></div>" : "";
        // Com um relatório aberto, o histórico sobe para o topo no celular (no computador ele já fica à direita).
        return B.moldura(c, "relatorios", cab + '<div class="grid grid-cols-1 lg:grid-cols-[minmax(0,1fr)_minmax(0,1.3fr)] gap-4 items-start"><div class="flex flex-col gap-4 min-w-0">' + gerar + cardRotina(s) + cardComo() + "</div>" +
          card(titulo2("Já gerados") + aviso + hist + pendentes, "min-w-0" + (aberto ? " order-first lg:order-none" : "")) + "</div>", { largura: "max-w-7xl" });
      } }
    }
  }, function (c) { return B.ligada("reports") ? null : desligada(c, "relatorios", "Relatórios", "Seus relatórios estão guardados. Ligar de novo traz a página, as ações em Pessoa e Projeto e a rotina semanal. O brief diário continua."); });

  // =====================================================================================================
  // ENCOMENDAS (extensão declarativa feita pelo agente do dono: N-03, R1, R3, R5, R10, R14)
  // =====================================================================================================
  var ETAPAS = [["recebida", "Recebida"], ["producao", "Em produção"], ["pronta", "Pronta"], ["retirada", "Retirada"]];
  var PROXIMA = { recebida: ["producao", "Começar produção"], producao: ["pronta", "Marcar pronta"], pronta: ["retirada", "Marcar retirada"] };
  function encs(s) { return (s.rg_encomendas || []).slice().sort(function (a, b) { return a.retirada - b.retirada || (a.hora < b.hora ? -1 : 1); }); }
  function encPorId(s, id) { return (s.rg_encomendas || []).find(function (x) { return x.id === id; }); }
  function nomeEtapa(k) { var x = ETAPAS.find(function (t) { return t[0] === k; }); return x ? x[1] : k; }
  function atrasada(x) { return x.retirada < 0 && x.etapa !== "retirada"; }
  function chipEnc(x) { return '<a class="badge badge-sm badge-ghost font-mono cursor-pointer" data-ir="#/encomendas/' + e(x.id) + '">' + e(x.id) + "</a>"; }
  function chipsEnc(x) {
    return (x.sinal ? '<span class="badge badge-sm badge-soft badge-success">sinal pago</span>' : '<span class="badge badge-sm badge-soft badge-warning">sem sinal</span>') +
      (atrasada(x) ? '<span class="badge badge-sm badge-soft badge-error">não retirada</span>' : x.retirada === 0 && x.etapa !== "retirada" ? '<span class="badge badge-sm badge-soft badge-info">retira hoje</span>' : "");
  }
  function quando(x) { return B.data(x.retirada) + " " + x.hora; }
  function botaoAvancar(x, cls) { var p = PROXIMA[x.etapa]; return p ? '<button class="btn ' + (cls || "btn-ghost btn-xs") + '" data-acao="rg_enc_mover" data-id="' + e(x.id) + '" data-etapa="' + p[0] + '">' + e(p[1]) + "</button>" : ""; }
  function formEnc(s, cancelar, extra) {
    var dias = []; for (var n = 0; n <= 7; n++) dias.push('<option value="' + n + '"' + (n === 1 ? " selected" : "") + ">" + e(B.data(n) + " · " + B.relativo(n)) + "</option>");
    return '<form class="flex flex-col gap-1" data-acao="rg_enc_nova"' + (extra || "") + ">" +
      campo("Cliente", '<input class="input w-full" name="cliente" required placeholder="Nome de quem encomendou">') +
      campo("Itens", '<input class="input w-full" name="itens" required placeholder="Ex.: Bolo de fubá × 2">') +
      '<div class="grid grid-cols-2 gap-x-3">' + campo("Retirada", '<select class="select w-full" name="retirada">' + dias.join("") + "</select>") + campo("Hora", '<input class="input w-full" type="time" name="hora" value="10:00">') + "</div>" +
      '<div class="grid grid-cols-2 gap-x-3 items-end">' + campo("Valor (R$)", '<input class="input w-full" type="number" min="0" step="0.01" name="valor" placeholder="0,00">') +
      '<label class="label gap-2 text-sm text-base-content pb-3"><input type="checkbox" class="checkbox checkbox-sm" name="sinal" value="sim"> Sinal pago</label></div>' +
      '<div class="flex gap-2 mt-2"><button class="btn btn-primary btn-sm">Salvar encomenda</button>' + (cancelar || "") + "</div>" +
      '<p class="text-xs text-muted">Formulário gerado do schema da extensão, com os componentes e as teclas do Brain.</p></form>';
  }
  function cardCapacidades() {
    var l = [["lê", "tarefas, pessoas"], ["escreve", "só registros ENC-"], ["rede", "nenhuma"], ["rotinas", "nenhuma"], ["portas", "nenhuma"]];
    return card(titulo2("O que ela pode fazer") + '<p class="text-xs text-muted">Gerado do manifesto: mudar o manifesto muda este resumo.</p>' +
      '<dl class="grid grid-cols-[5rem_minmax(0,1fr)] gap-x-3 gap-y-1 text-sm">' + l.map(function (x) { return '<dt class="text-muted">' + e(x[0]) + "</dt><dd>" + e(x[1]) + "</dd>"; }).join("") + "</dl>" +
      '<p class="text-xs text-muted">Desligar mantém as encomendas guardadas; remover oferece exportar antes.</p><div class="flex flex-wrap gap-2"><a class="btn btn-ghost btn-sm" data-ir="#/ext-instaladas">Gerenciar em Extensões</a><a class="btn btn-ghost btn-sm" data-ir="#/ext-criar">Pedir mudança ao agente</a></div>');
  }
  function cabEnc(acoes) {
    return '<div class="flex flex-wrap gap-2 mb-1"><span class="badge badge-sm badge-dash">extensão local, não listada</span><span class="badge badge-sm badge-ghost">declarativa · feita pelo seu agente</span></div>' +
      B.cabecalho("Encomendas", "Encomendas antecipadas do balcão: cliente, data de retirada, itens e sinal pago.", acoes);
  }
  function botaoEncDialogo() { return '<button class="btn btn-primary btn-sm" ' + abre("rg-dlg-enc") + ">Nova encomenda " + B.kbd("n") + "</button>"; }
  function dlgEnc(s) { return dialogo("rg-dlg-enc", "Nova encomenda", formEnc(s, fechaDialogo())); }
  function preEnc(c, cab) {
    if (primeiraVez(c)) return B.moldura(c, "encomendas", B.cabecalho("Encomendas", "") + vazioCard("Encomendas não está instalada", "É uma extensão que o seu agente monta quando você pede, por exemplo: “quero controlar as encomendas do balcão no Brain”.",
      '<a class="btn btn-primary" data-ir="#/ext-criar">Criar uma extensão com o agente</a><a class="btn" data-ir="#/ext-instaladas">Ver extensões</a>'));
    return null;
  }
  function vazioEnc(botao) { return vazioCard("Nenhuma encomenda ainda", "Anote a primeira quando um cliente pedir no balcão: Nova encomenda (n).", botao); }
  function detalheEnc(c, x) {
    var s = c.estado;
    if (!x) return B.moldura(c, "encomendas", '<a class="link text-sm" data-ir="#/encomendas">← Encomendas</a>' + B.cabecalho("Encomenda não encontrada", "") + vazioCard("Encomenda não encontrada", "Este código não existe nesta instância.", '<a class="btn" data-ir="#/encomendas">Ver as encomendas</a>'));
    var i = ETAPAS.findIndex(function (t) { return t[0] === x.etapa; });
    function linha(r, v) { return '<dt class="text-muted">' + e(r) + "</dt><dd>" + v + "</dd>"; }
    return B.moldura(c, "encomendas", '<a class="link text-sm" data-ir="#/encomendas">← Encomendas</a>' +
      B.cabecalho(x.itens, x.id + " · " + x.cliente, botaoAvancar(x, "btn-primary btn-sm")) +
      '<div class="grid lg:grid-cols-[minmax(0,1.5fr)_minmax(0,1fr)] gap-4 items-start">' +
      card('<ul class="steps w-full">' + ETAPAS.map(function (t, j) { return '<li class="step' + (j <= i ? " step-primary" : "") + '">' + e(t[1]) + "</li>"; }).join("") + "</ul>" +
        '<div class="flex flex-wrap gap-2">' + chipsEnc(x) + "</div>" +
        '<dl class="grid grid-cols-[6rem_minmax(0,1fr)] gap-x-3 gap-y-2 text-sm">' + linha("Cliente", e(x.cliente)) + linha("Itens", e(x.itens)) + linha("Retirada", e(quando(x) + " · " + B.relativo(x.retirada))) +
        linha("Valor", e(dinheiro(x.valor))) + linha("Sinal", x.sinal ? "pago" : 'não pago <button class="btn btn-ghost btn-xs" data-acao="rg_enc_sinal" data-id="' + e(x.id) + '">Marcar sinal pago</button>') + (x.obs ? linha("Observação", e(x.obs)) : "") + "</dl>") +
      cardCapacidades() + "</div>");
  }

  Proto.acao("rg_enc_nova", function (s, d) {
    var cli = (d.cliente || "").trim(), it = (d.itens || "").trim();
    if (!cli) return { aviso: "Diga o nome do cliente", tipo: "erro" };
    if (!it) return { aviso: "Diga o que foi encomendado", tipo: "erro" };
    s.rg_encomendas = s.rg_encomendas || [];
    var id = proximo(s.rg_encomendas, "ENC");
    s.rg_encomendas.push({ id: id, cliente: cli, itens: it, retirada: Number(d.retirada || 0), hora: d.hora || "10:00", sinal: d.sinal === "sim", valor: Number(d.valor) || 0, etapa: "recebida", obs: "" });
    anotar(s, "você", "Criou " + id, cli + " · " + it + " · pela extensão Encomendas", "encomendas");
    return { aviso: id + " salva", ir: d.ficar ? null : "#/encomendas/" + id };
  });
  Proto.acao("rg_enc_mover", function (s, d) {
    var x = encPorId(s, d.id); if (!x) return {};
    if (!ETAPAS.some(function (t) { return t[0] === d.etapa; })) return {};
    x.etapa = d.etapa;
    anotar(s, "você", "Moveu " + x.id + " para " + nomeEtapa(d.etapa), x.cliente + " · " + x.itens, "encomendas");
    return { aviso: x.id + " → " + nomeEtapa(d.etapa) };
  });
  Proto.acao("rg_enc_sinal", function (s, d) {
    var x = encPorId(s, d.id); if (!x) return {};
    x.sinal = true;
    anotar(s, "você", "Marcou o sinal de " + x.id + " como pago", x.cliente, "encomendas");
    return { aviso: "Sinal de " + x.id + " pago" };
  });

  registrar("encomendas", {
    titulo: "Encomendas",
    recomendada: "c",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Quadro por etapa", porque: "Mostra a produção andando: Recebida, Em produção, Pronta e Retirada, com o formulário e as capacidades embaixo, como no desenho.", render: function (c) {
        var s = c.estado, pre = preEnc(c); if (pre) return pre;
        if (c.params[0]) return detalheEnc(c, encPorId(s, c.params[0]));
        var l = encs(s);
        var quadro = l.length ? '<div class="overflow-x-auto pb-2"><div class="grid grid-cols-4 gap-3 min-w-3xl">' + ETAPAS.map(function (t) {
          var col = l.filter(function (x) { return x.etapa === t[0]; });
          return '<section class="flex flex-col gap-2 bg-base-200 rounded-box p-2"><p class="text-xs uppercase tracking-wider text-muted px-1">' + e(t[1]) + " · " + col.length + "</p>" + (col.length ? col.map(function (x) {
            return '<article class="card card-sm bg-base-100 border border-base-300"><div class="card-body gap-1">' + '<div class="flex items-center gap-2">' + chipEnc(x) + '<span class="text-xs text-muted">' + e(quando(x)) + "</span></div>" +
              '<a class="font-semibold link link-hover" data-ir="#/encomendas/' + e(x.id) + '">' + e(x.itens) + '</a><p class="text-sm">' + e(x.cliente) + '</p><div class="flex flex-wrap gap-1">' + chipsEnc(x) + "</div>" + botaoAvancar(x) + "</div></article>";
          }).join("") : '<p class="text-sm text-muted px-1">Nenhuma.</p>') + "</section>";
        }).join("") + "</div></div>" : vazioEnc("");
        return B.moldura(c, "encomendas", cabEnc("") + '<div class="flex flex-col gap-4">' + quadro + '<div class="grid md:grid-cols-2 gap-4 items-start">' + card(titulo2("Nova encomenda") + formEnc(s, "", ' data-ficar="1"')) + cardCapacidades() + "</div></div>", { largura: "max-w-7xl" });
      } },
      b: { nome: "Tabela com detalhe", porque: "Todas as encomendas numa tabela para conferir valores e sinais; a linha abre o detalhe e a nova abre num diálogo.", render: function (c) {
        var s = c.estado, pre = preEnc(c); if (pre) return pre;
        if (c.params[0]) return detalheEnc(c, encPorId(s, c.params[0]));
        var l = encs(s);
        var tabela = l.length ? '<div class="card bg-base-100 border border-base-300 overflow-x-auto"><table class="table table-sm"><thead><tr><th>Código</th><th>Cliente</th><th>Itens</th><th>Retirada</th><th>Valor</th><th>Sinal</th><th>Etapa</th><th></th></tr></thead><tbody>' + l.map(function (x) {
          return '<tr class="hover:bg-base-200"><td>' + chipEnc(x) + '</td><td class="whitespace-nowrap">' + e(x.cliente) + '</td><td class="min-w-48"><a class="link link-hover" data-ir="#/encomendas/' + e(x.id) + '">' + e(x.itens) + '</a></td><td class="whitespace-nowrap">' + e(quando(x)) + (atrasada(x) ? ' <span class="badge badge-sm badge-soft badge-error">não retirada</span>' : "") + "</td>" +
            '<td class="whitespace-nowrap">' + e(dinheiro(x.valor)) + "</td><td>" + (x.sinal ? "pago" : '<button class="btn btn-ghost btn-xs" data-acao="rg_enc_sinal" data-id="' + e(x.id) + '">Marcar pago</button>') + '</td><td class="whitespace-nowrap">' + e(nomeEtapa(x.etapa)) + "</td><td>" + botaoAvancar(x) + "</td></tr>";
        }).join("") + "</tbody></table></div>" : vazioEnc(botaoEncDialogo());
        var total = l.filter(function (x) { return x.etapa !== "retirada"; }).reduce(function (n, x) { return n + Number(x.valor || 0); }, 0);
        return B.moldura(c, "encomendas", cabEnc(botaoEncDialogo()) + '<div class="flex flex-col gap-4"><p class="text-sm text-muted">' + l.filter(function (x) { return x.etapa !== "retirada"; }).length + " em aberto · " + e(dinheiro(total)) + " a receber na retirada</p>" + tabela +
          '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title font-semibold">O que ela pode fazer</summary><div class="collapse-content">' + cardCapacidades() + "</div></details></div>" + dlgEnc(s), { largura: "max-w-7xl" });
      } },
      c: { nome: "Por dia de retirada", porque: "No balcão a pergunta é “o que sai hoje?”: as encomendas agrupadas por quando o cliente vem buscar, com as atrasadas no topo.", render: function (c) {
        var s = c.estado, pre = preEnc(c); if (pre) return pre;
        if (c.params[0]) return detalheEnc(c, encPorId(s, c.params[0]));
        var l = encs(s), abertas = l.filter(function (x) { return x.etapa !== "retirada"; });
        var grupos = [["Não retiradas", abertas.filter(atrasada)], ["Hoje · " + B.data(0), abertas.filter(function (x) { return x.retirada === 0; })], ["Amanhã · " + B.data(1), abertas.filter(function (x) { return x.retirada === 1; })], ["Próximos dias", abertas.filter(function (x) { return x.retirada > 1; })]];
        function linha(x) {
          return '<li class="list-row items-center"><div class="text-xs w-20"><span class="font-mono">' + e(x.hora) + '</span><br><span class="text-muted">' + e(B.curta(x.retirada)) + '</span></div><div class="min-w-0"><div class="flex flex-wrap items-center gap-2">' + chipEnc(x) +
            '<a class="font-medium link link-hover" data-ir="#/encomendas/' + e(x.id) + '">' + e(x.itens) + '</a></div><p class="text-sm text-muted">' + e(x.cliente) + " · " + e(dinheiro(x.valor)) + " · " + e(nomeEtapa(x.etapa)) + '</p><div class="flex flex-wrap gap-1 mt-1">' + chipsEnc(x) + "</div></div>" + botaoAvancar(x, "btn-sm") + "</li>";
        }
        var corpo = !l.length ? vazioEnc("") : grupos.filter(function (g) { return g[1].length || /^Hoje/.test(g[0]); }).map(function (g) {
          return '<section class="flex flex-col gap-2">' + rotulo(g[0] + " · " + g[1].length) + (g[1].length ? '<ul class="list bg-base-100 border border-base-300 rounded-box">' + g[1].map(linha).join("") + "</ul>" : '<p class="text-sm text-muted">Nada para retirar hoje.</p>') + "</section>";
        }).join("") + (l.length - abertas.length ? '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title text-sm">Retiradas · ' + (l.length - abertas.length) + '</summary><div class="collapse-content"><ul class="list">' + l.filter(function (x) { return x.etapa === "retirada"; }).map(linha).join("") + "</ul></div></details>" : "");
        return B.moldura(c, "encomendas", cabEnc("") + '<div class="grid lg:grid-cols-[minmax(0,1.6fr)_minmax(0,1fr)] gap-4 items-start"><div class="flex flex-col gap-4">' + corpo + "</div>" +
          '<div class="flex flex-col gap-4">' + card(titulo2("Nova encomenda", B.kbd("n")) + formEnc(s, "", ' data-ficar="1"')) + cardCapacidades() + "</div></div>", { largura: "max-w-7xl" });
      } },
      d: { nome: "Balcão: formulário primeiro", porque: "Com o cliente na frente, anotar é o que importa: o formulário ocupa o topo e embaixo fica só o que sai hoje e amanhã.", render: function (c) {
        var s = c.estado, pre = preEnc(c); if (pre) return pre;
        if (c.params[0]) return detalheEnc(c, encPorId(s, c.params[0]));
        var l = encs(s), todas = !!c.query.todas, prox = todas ? l : l.filter(function (x) { return x.etapa !== "retirada" && x.retirada <= 1; });
        var lista = prox.length ? '<ul class="flex flex-col divide-y divide-line-soft">' + prox.map(function (x) {
          return '<li class="flex flex-wrap items-center gap-2 py-2"><span class="font-mono text-xs w-24">' + e(B.relativo(x.retirada) + " " + x.hora) + "</span>" + chipEnc(x) + '<span class="flex-1 min-w-40">' + e(x.itens) + ' <span class="text-muted">· ' + e(x.cliente) + "</span></span>" + chipsEnc(x) + botaoAvancar(x) + "</li>";
        }).join("") + "</ul>" : '<p class="text-sm text-muted">Nada para retirar hoje nem amanhã.</p>';
        return B.moldura(c, "encomendas", cabEnc("") + '<div class="flex flex-col gap-4">' + card(titulo2("Nova encomenda", B.kbd("n")) + formEnc(s, "", ' data-ficar="1"').replace('class="flex flex-col gap-1"', 'class="grid md:grid-cols-2 gap-x-4 gap-y-1"'), "border-primary/40") +
          card(titulo2(todas ? "Todas as encomendas" : "Sai hoje e amanhã", todas ? '<a class="link text-sm" data-ir="#/encomendas">Só hoje e amanhã</a>' : '<a class="link text-sm" data-ir="#/encomendas?todas=1">Ver todas (' + l.length + ")</a>") + lista) +
          '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title font-semibold">O que ela pode fazer</summary><div class="collapse-content">' + cardCapacidades() + "</div></details></div>", { largura: "max-w-3xl" });
      } }
    }
  }, function (c) { return B.ligada("encomendas") ? null : desligada(c, "encomendas", "Encomendas", "Suas encomendas estão guardadas. Ligar de novo traz tudo de volta."); });
})();
