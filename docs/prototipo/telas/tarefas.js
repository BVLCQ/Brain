// Tarefas e Planejamento: o quadro (C01), o registro da tarefa (C02), a nova tarefa com a duplicada suspeita (C03),
// o Planejamento (D01) e a página do objetivo com "Exportar goal" (D02).
// Regras: C-02, C-03, C-05 (proveniência), C-06 (um escritor: cada movimento é validado), C-09 (árvore no banco, portão
// estrutural, exportação do goal), D-02, D-04 (goal e projeto só com o dono), E-08 ("Fora do plano"), E-11 (Desfazer),
// E-12 (job em etapas, nunca modal), E-15 (formulário gerado, datas em linguagem natural, envia só o que mudou),
// E-20 (a faixa completa de números vive aqui, como filtro), G-08 (duplicada suspeita), J-03/J-09 (Drive atualizado no
// lugar), L-05 (cada entregável só com os próprios arquivos), U15 (prazo sugerido em roxo).
// Fora: Mensagens (J-02), área Time (I-01), carrossel de faces (E-06), login Google (Q-01: quem grava no Drive é o agente).
// Os chips de Jira/Granola do desenho não aparecem: essas extensões não estão na lista desta instância, e B.ligada()
// não teria como desligá-los.
(function () {
  "use strict";
  var e = Proto.esc;

  Object.assign(window.DADOS_INICIAIS, {
    // O progresso declarado pelo dono (o calculado vem dos pesos dos entregáveis).
    tf_declarado: { "GOAL-1": 35, "GOAL-2": 40, "GOAL-3": 0 },
    // L-05: cada entregável lista só os próprios originais.
    tf_arquivos: { "PROJ-1.1": ["SRC-0024", "SRC-0027"], "PROJ-1.3": ["SRC-0031"], "PROJ-2.1": ["SRC-0029"], "PROJ-4.1": ["SRC-0029"] },
    // Campos que a tarefa tem no app e os dados comuns não trazem.
    tf_extras: {
      "TASK-0002": { entregavel: "PROJ-2.2", notas: "Precificar já com a farinha nova (12% mais cara). As receitas entram só depois da aprovação da Marina-demo." },
      "TASK-0011": { entregavel: "PROJ-1.3", notas: "Pedir aos três o mesmo escopo: coifa, duto do forno a lenha e laudo." },
      "TASK-0004": { entregavel: "PROJ-4.1" },
      "TASK-0010": { sinal: "repositório de processos · mudança mesclada", entregavel: "PROJ-3.1" },
      // De que entregável é cada tarefa (o Planejamento mostra as tarefas debaixo do entregável). TASK-0012 fica só no
      // projeto, sem entregável, e PROJ-1.4 e PROJ-3.2 ficam sem tarefa, para o protótipo mostrar esses dois casos.
      "TASK-0001": { entregavel: "PROJ-1.1" },
      "TASK-0007": { entregavel: "PROJ-2.2" },
      "TASK-0008": { entregavel: "PROJ-1.3" }
    },
    // O histórico de cada tarefa, vindo dos eventos.
    tf_historico: [
      { tarefa: "TASK-0002", dia: -3, hora: "09:02", quem: "agente", o_que: "Abriu a tarefa a partir de SRC-0031", prov: "observado" },
      { tarefa: "TASK-0002", dia: -3, hora: "09:02", quem: "agente", o_que: "Marcou como bloqueada por TASK-0007", prov: "observado" },
      { tarefa: "TASK-0002", dia: -2, hora: "18:10", quem: "você", o_que: "Mudou o prazo", prazo: 4 },
      { tarefa: "TASK-0011", dia: -3, hora: "09:02", quem: "agente", o_que: "Abriu a tarefa a partir de SRC-0031", prov: "observado" },
      { tarefa: "TASK-0011", dia: -1, hora: "10:15", quem: "você", o_que: "Moveu para Fazendo" },
      { tarefa: "TASK-0004", dia: -6, hora: "17:40", quem: "agente", o_que: "Abriu a tarefa a partir de SRC-0029", prov: "observado" },
      { tarefa: "TASK-0004", dia: -6, hora: "17:40", quem: "agente", o_que: "Sugeriu o prazo: antes do entregável PROJ-4.1", prov: "observado" }
    ],
    tf_desfazer: [],
    // O rascunho da nova tarefa (fica guardado entre aberturas). O de exemplo já esbarrou numa duplicada suspeita.
    tf_rascunho: { titulo: "Pedir orçamento de exaustão para a galeria", lista: "minhas", prazo: "sex", esforco: "1h", projeto: "PROJ-1", quem: "", conferido: true },
    // Propostas estruturais do agente (no app, entram também na fila da Revisão, E-09).
    tf_estruturais: [
      { id: "PROP-0005", titulo: "Criar o entregável PROJ-1.5 Contratação temporária", projeto: "PROJ-1", novo: { id: "PROJ-1.5", titulo: "Contratação temporária", situacao: "nao-iniciado", prazo: 70, peso: 2 },
        motivo: "DEC-0004 diz que a contratação temporária só começa depois da licença; hoje ela não tem lugar no plano.", evidencia: "SRC-0031", prov: "observado" }
    ],
    tf_plano_hist: [],
    tf_exportacao: { "GOAL-1": { pasta: "Documentos/Forno e Farinha/GOAL-1", drive: true, drive_pasta: "Forno & Farinha › Objetivos", ultima: -4, etapas: null } }
  });

  var COLUNAS = [["depois", "Depois"], ["a-fazer", "A fazer"], ["fazendo", "Fazendo"], ["bloqueada", "Bloqueada"], ["feita", "Feita (14 dias)"]];
  var NOME = { depois: "Depois", "a-fazer": "A fazer", fazendo: "Fazendo", bloqueada: "Bloqueada", feita: "Feita" };
  var LISTA = { minhas: "Minhas", aguardando: "Me devem", observando: "Observando", descartada: "Descartada" };
  var VAZIO_COL = { depois: "Nada estacionado.", "a-fazer": "Nada a fazer agora.", fazendo: "Nada em andamento.", bloqueada: "Nada travado.", feita: "Nada concluído nos últimos 14 dias." };

  // ---------- utilidades ----------
  function vazio(c) { return c.estado.sessao && c.estado.sessao.pessoa_id === "primeira-vez"; }
  function norm(x) { return String(x == null ? "" : x).toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, ""); }
  function hoje() { var d = new Date(); d.setHours(12, 0, 0, 0); return d; }
  function tarefa(s, id) { return (s.tarefas || []).find(function (t) { return t.id === id; }); }
  function projeto(s, id) { return (s.projetos || []).find(function (p) { return p.id === id; }); }
  function objetivo(s, id) { return (s.objetivos || []).find(function (g) { return g.id === id; }); }
  function entregavel(s, id) { var r = null; (s.projetos || []).forEach(function (p) { p.entregaveis.forEach(function (d) { if (d.id === id) r = d; }); }); return r; }
  function aberta(t) { return t.coluna !== "feita" && t.lista !== "descartada"; }
  function recente(t) { return t.coluna === "feita" && (t.fechada == null || t.fechada >= -14); }
  function atrasada(t) { return t.prazo != null && t.prazo < 0 && aberta(t); }
  function extra(s, t, k) { return t[k] != null ? t[k] : ((s.tf_extras || {})[t.id] || {})[k]; }
  function copia(o) { return JSON.parse(JSON.stringify(o)); }
  function documento(s, id) { return (s.documentos || []).concat(s.dc_pendentes || []).find(function (d) { return d.id === id; }); }
  function proxId(lista, prefixo) {
    var n = 0; lista.forEach(function (x) { var m = String(x.id).match(/-(\d+)$/); if (m && String(x.id).indexOf(prefixo) === 0) n = Math.max(n, Number(m[1])); });
    return prefixo + String(n + 1).padStart(prefixo === "TASK-" ? 4 : 1, "0");
  }
  function rota(c, base, mud) {
    var q = Object.assign({}, c.query, mud || {}); delete q.alt; delete q.solo;
    var ks = Object.keys(q).filter(function (k) { return q[k] != null && q[k] !== ""; });
    return "#/" + base + (ks.length ? "?" + ks.map(function (k) { return encodeURIComponent(k) + "=" + encodeURIComponent(q[k]); }).join("&") : "");
  }

  function fmtEsforco(min) { if (min == null || min === "") return "sem estimativa"; var h = Math.floor(min / 60), r = min % 60; return h ? h + "h" + (r ? String(r).padStart(2, "0") : "") : r + " min"; }
  function lerPrazo(txt) {
    var t = norm(txt).trim().replace(/\s+/g, " ");
    if (!t || t === "sem prazo") return { ok: true, n: null };
    if (t === "hoje") return { ok: true, n: 0 };
    if (t === "amanha") return { ok: true, n: 1 };
    if (t === "depois de amanha") return { ok: true, n: 2 };
    if (t === "semana que vem" || t === "proxima semana") return { ok: true, n: 7 };
    var m = t.match(/(?:^|\s)(\d{1,2})\/(\d{1,2})(?:\/(\d{2,4}))?$/);
    if (m) {
      var h = hoje(), ano = m[3] ? (m[3].length === 2 ? 2000 + Number(m[3]) : Number(m[3])) : h.getFullYear();
      var d = new Date(ano, Number(m[2]) - 1, Number(m[1]), 12);
      if (isNaN(d.getTime()) || d.getDate() !== Number(m[1])) return { ok: false };
      if (!m[3] && (h - d) / 86400000 > 60) d.setFullYear(ano + 1);
      return { ok: true, n: Math.round((d - h) / 86400000) };
    }
    m = t.match(/^(?:em |daqui a )?(\d{1,3}) ?(?:dias?|d)$/) || t.match(/^\+(\d{1,3})$/);
    if (m) return { ok: true, n: Number(m[1]) };
    m = t.match(/^(dom|seg|ter|qua|qui|sex|sab)/);
    if (m) { var n = (["dom", "seg", "ter", "qua", "qui", "sex", "sab"].indexOf(m[1]) - hoje().getDay() + 7) % 7; return { ok: true, n: n === 0 ? 7 : n }; }
    return { ok: false };
  }
  function lerEsforco(txt) {
    var t = norm(txt).replace(/\s+/g, "");
    if (!t) return { ok: true, n: null };
    var m = t.match(/^(\d+)h(?:oras?)?(\d+)?(?:min)?$/); if (m) return { ok: true, n: Number(m[1]) * 60 + Number(m[2] || 0) };
    m = t.match(/^(\d+)(?:min|m|minutos?)$/); if (m) return { ok: true, n: Number(m[1]) };
    return { ok: false };
  }
  function previa(valor, tipo) {
    if (!String(valor || "").trim()) return tipo === "esforco" ? "sem estimativa" : "sem prazo";
    var r = tipo === "esforco" ? lerEsforco(valor) : lerPrazo(valor);
    return !r.ok ? "não entendi" : "→ " + (tipo === "esforco" ? fmtEsforco(r.n) : B.data(r.n));
  }
  // Os ganchos do navegador: prévia do prazo e do esforço enquanto digita (no app, o servidor interpreta), e o arrastar.
  window.TF = {
    previa: function (input, tipo) { var alvo = input.parentNode && input.parentNode.querySelector(".tf-previa"); if (alvo) alvo.textContent = previa(input.value, tipo); },
    arrastar: function (ev, id) { if (ev.dataTransfer) ev.dataTransfer.setData("text/plain", id); },
    soltar: function (ev, coluna) { ev.preventDefault(); var id = ev.dataTransfer && ev.dataTransfer.getData("text/plain"); if (id) Proto.fazer("tf_mover", { id: id, coluna: coluna }); }
  };

  // G-08: semelhança de títulos (coeficiente de Dice sobre palavras sem acento e sem palavras vazias).
  var PARADAS = ["a", "o", "as", "os", "de", "da", "do", "das", "dos", "e", "em", "no", "na", "nos", "nas", "um", "uma", "para", "pra", "com", "por", "que", "tres", "dois", "duas"];
  function palavras(t) {
    var r = []; norm(t).replace(/[^a-z0-9 ]/g, " ").split(/\s+/).forEach(function (w) {
      if (!w || PARADAS.indexOf(w) >= 0 || /^\d+$/.test(w)) return; w = w.length > 3 ? w.replace(/s$/, "") : w; if (r.indexOf(w) < 0) r.push(w);
    }); return r;
  }
  function semelhanca(a, b) { var A = palavras(a), C = palavras(b); if (!A.length || !C.length) return 0; return 2 * A.filter(function (w) { return C.indexOf(w) >= 0; }).length / (A.length + C.length); }
  function candidatos(s, titulo, exceto) {
    return (s.tarefas || []).filter(function (t) { return aberta(t) && t.id !== exceto && ["minhas", "aguardando", "observando"].indexOf(t.lista) >= 0; })
      .map(function (t) { return { t: t, nota: semelhanca(titulo, t.titulo) }; }).filter(function (x) { return x.nota >= 0.6; })
      .sort(function (a, b) { return b.nota - a.nota; });
  }
  function nota(n) { return n.toFixed(2).replace(".", ","); }

  // ---------- progresso e saúde do plano (calculados, nunca do LLM) ----------
  function contaProjeto(p) {
    var tot = 0, feito = 0; p.entregaveis.forEach(function (d) { if (d.situacao === "cancelado") return; tot += d.peso || 1; if (d.situacao === "feito") feito += d.peso || 1; });
    return { tot: tot, feito: feito, pct: tot ? Math.round(100 * feito / tot) : 0 };
  }
  function projetosDe(s, gid) { return (s.projetos || []).filter(function (p) { return p.objetivo === gid; }); }
  function contaObjetivo(s, gid) {
    var tot = 0, feito = 0; projetosDe(s, gid).forEach(function (p) { var c = contaProjeto(p); tot += c.tot; feito += c.feito; });
    return tot ? Math.round(100 * feito / tot) : 0;
  }
  function atrasado(d) { return d.situacao !== "feito" && d.situacao !== "cancelado" && d.prazo != null && d.prazo < 0; }
  function entregaveisAtrasados(s) {
    var r = []; (s.projetos || []).forEach(function (p) { p.entregaveis.forEach(function (d) { if (atrasado(d)) r.push({ d: d, p: p }); }); }); return r;
  }
  function saudeObjetivo(s, gid) {
    var late = null; projetosDe(s, gid).forEach(function (p) { p.entregaveis.forEach(function (d) { if (atrasado(d) && !late) late = d; }); });
    if (late) return { k: "em-risco", nome: "em risco", motivo: late.id + " venceu " + B.relativo(late.prazo) };
    if (contaObjetivo(s, gid) === 100) return { k: "feito", nome: "concluído", motivo: "todos os entregáveis feitos" };
    return { k: "em-dia", nome: "em dia", motivo: (objetivo(s, gid) || {}).motivo || "sem atrasos" };
  }
  function recalcular(s) {
    (s.projetos || []).forEach(function (p) { p.pct = contaProjeto(p).pct; });
    (s.objetivos || []).forEach(function (g) { var h = saudeObjetivo(s, g.id); g.pct = contaObjetivo(s, g.id); g.saude = h.k === "em-risco" ? "em-risco" : "em-dia"; if (h.k === "em-risco") g.motivo = h.motivo; else if (/venceu/.test(g.motivo || "")) g.motivo = "nenhum entregável atrasado"; });
  }

  // ---------- Desfazer (E-11) e histórico ----------
  function guardar(s, item) { s.tf_desfazer = (s.tf_desfazer || []).concat([item]).slice(-10); }
  function anotar(s, id, o_que, extra2) { s.tf_historico = s.tf_historico || []; s.tf_historico.push(Object.assign({ tarefa: id, dia: 0, hora: "agora", quem: "você", o_que: o_que }, extra2 || {})); }
  function atividade(s, o_que, detalhe) { (s.atividade = s.atividade || []).push({ hora: "agora", quem: "você", o_que: o_que, detalhe: detalhe || "" }); }
  function barraDesfazer(s) {
    var pilha = s.tf_desfazer || []; if (!pilha.length) return "";
    var u = pilha[pilha.length - 1];
    return '<div role="status" aria-live="polite" class="alert alert-soft alert-success mb-4 py-2 flex flex-wrap"><span class="flex-1 min-w-0">✓ ' + e(u.texto) + "</span>" +
      '<button class="btn btn-sm" data-acao="tf_desfazer">Desfazer</button><button class="btn btn-ghost btn-sm btn-square" data-acao="tf_ok" aria-label="Fechar o aviso">✕</button></div>';
  }

  // ---------- pedaços da tela Tarefas ----------
  function numeros(s) {
    var ts = s.tarefas || [], minhas = ts.filter(function (t) { return t.lista === "minhas"; }), abertas = minhas.filter(aberta);
    return {
      abertas: abertas.length,
      atrasadas: abertas.filter(atrasada).length + entregaveisAtrasados(s).length,
      bloqueadas: abertas.filter(function (t) { return t.coluna === "bloqueada"; }).length,
      aguardando: ts.filter(function (t) { return t.lista === "aguardando" && aberta(t); }).length,
      observando: ts.filter(function (t) { return t.lista === "observando"; }).length,
      feitas: minhas.filter(recente).length
    };
  }
  var KPIS = [["abertas", "Minhas abertas"], ["atrasadas", "Atrasadas"], ["bloqueadas", "Bloqueadas"], ["aguardando", "Me devem"], ["observando", "Observando"], ["feitas", "Feitas (14 dias)"]];
  function conjunto(s, filtro) {
    var ts = s.tarefas || [];
    var minhas = ts.filter(function (t) { return t.lista === "minhas"; }), abertas = minhas.filter(aberta);
    var ag = ts.filter(function (t) { return t.lista === "aguardando" && aberta(t); }), ob = ts.filter(function (t) { return t.lista === "observando"; });
    var nada = { minhas: [], aguardando: [], observando: [], entregaveis: [], devendo: [] };
    if (filtro === "abertas") return Object.assign(nada, { minhas: abertas });
    if (filtro === "atrasadas") return Object.assign(nada, { minhas: abertas.filter(atrasada), entregaveis: entregaveisAtrasados(s), devendo: ag.filter(atrasada) });
    if (filtro === "bloqueadas") return Object.assign(nada, { minhas: abertas.filter(function (t) { return t.coluna === "bloqueada"; }) });
    if (filtro === "aguardando") return Object.assign(nada, { aguardando: ag });
    if (filtro === "observando") return Object.assign(nada, { observando: ob });
    if (filtro === "feitas") return Object.assign(nada, { minhas: minhas.filter(recente) });
    return { minhas: minhas.filter(function (t) { return aberta(t) || recente(t); }), aguardando: ag, observando: ob, entregaveis: [], devendo: [] };
  }
  function filtroAtual(c) { var f = c.query.filtro; return KPIS.some(function (k) { return k[0] === f; }) ? f : ""; }

  function kpiGrade(c) {
    var n = numeros(c.estado), f = filtroAtual(c);
    return '<div class="grid grid-cols-3 lg:grid-cols-6 gap-2 mb-4" role="group" aria-label="Filtros">' + KPIS.map(function (k) {
      var on = f === k[0], perigo = k[0] === "atrasadas" && n[k[0]] > 0;
      return '<a class="card bg-base-100 border ' + (on ? "border-primary" : "border-base-300") + ' p-3 cursor-pointer hover:bg-base-200" aria-pressed="' + on + '" data-ir="' + e(rota(c, "tarefas", { filtro: on ? "" : k[0] })) + '">' +
        '<span class="text-xs text-muted">' + e(k[1]) + '</span><span class="text-2xl font-bold ' + (perigo ? "text-error" : "") + '">' + n[k[0]] + "</span></a>";
    }).join("") + "</div>";
  }
  function kpiChips(c) {
    var n = numeros(c.estado), f = filtroAtual(c);
    return '<div class="flex flex-wrap gap-1 mb-4" role="group" aria-label="Filtros">' + KPIS.map(function (k) {
      var on = f === k[0];
      return '<a class="btn btn-sm ' + (on ? "btn-active" : "btn-ghost border-base-300") + '" aria-pressed="' + on + '" data-ir="' + e(rota(c, "tarefas", { filtro: on ? "" : k[0] })) + '">' + e(k[1]) +
        ' <span class="badge badge-sm ' + (k[0] === "atrasadas" && n[k[0]] ? "badge-error" : "badge-ghost") + '">' + n[k[0]] + "</span></a>";
    }).join("") + "</div>";
  }
  function kpiMenu(c) {
    var n = numeros(c.estado), f = filtroAtual(c);
    return '<ul class="menu bg-base-100 border border-base-300 rounded-box w-full">' + '<li class="menu-title text-xs uppercase tracking-wider">Filtrar</li>' +
      '<li><a class="' + (!f ? "menu-active" : "") + '" data-ir="' + e(rota(c, "tarefas", { filtro: "" })) + '">Tudo</a></li>' + KPIS.map(function (k) {
        return '<li><a class="' + (f === k[0] ? "menu-active" : "") + '" data-ir="' + e(rota(c, "tarefas", { filtro: f === k[0] ? "" : k[0] })) + '"><span class="flex-1">' + e(k[1]) + '</span><span class="text-lg font-bold ' + (k[0] === "atrasadas" && n[k[0]] ? "text-error" : "") + '">' + n[k[0]] + "</span></a></li>";
      }).join("") + "</ul>";
  }
  function avisoFiltro(c) {
    var f = filtroAtual(c); if (!f) return "";
    var nome = KPIS.find(function (k) { return k[0] === f; })[1];
    return '<div class="alert alert-soft alert-info mb-4 py-2"><span class="flex-1">Mostrando só: <b>' + e(nome) + "</b></span>" + '<a class="btn btn-ghost btn-sm" data-ir="' + e(rota(c, "tarefas", { filtro: "" })) + '">Limpar filtro</a></div>';
  }

  function vence(n) { return n == null ? "sem prazo" : (n < 0 ? "venceu " : "vence ") + B.relativo(n); }
  function prazoHtml(t) {
    if (t.prazo == null) return '<span class="text-muted">sem prazo</span>';
    if (atrasada(t)) return '<span class="text-error">venceu ' + e(B.relativo(t.prazo)) + "</span>";
    if (t.prazo_sugerido) return '<span class="text-sug-date" title="' + e(t.motivo_prazo || "prazo sugerido pelo agente") + '">' + e(B.data(t.prazo)) + " · sugerido</span>";
    return "<span>" + e(B.data(t.prazo)) + ' <span class="text-muted">· ' + e(B.relativo(t.prazo)) + "</span></span>";
  }
  function botoesMover(t) {
    if (t.lista !== "minhas") return "";
    var i = COLUNAS.findIndex(function (k) { return k[0] === t.coluna; }), antes = COLUNAS[i - 1], depois = COLUNAS[i + 1];
    function b(k, seta) { return '<button class="btn btn-ghost btn-xs" data-acao="tf_mover" data-id="' + e(t.id) + '" data-coluna="' + k[0] + '" title="Mover para ' + e(NOME[k[0]]) + '" aria-label="Mover para ' + e(NOME[k[0]]) + '">' + seta + "</button>"; }
    return (antes ? b(antes, "←") : "") + (t.coluna !== "feita" ? '<button class="btn btn-ghost btn-xs" data-acao="tf_concluir" data-id="' + e(t.id) + '" title="Concluir" aria-label="Concluir ' + e(t.id) + '">✓</button>' : "") + (depois ? b(depois, "→") : "");
  }
  function botoesOutros(t) {
    if (t.lista === "aguardando") return '<button class="btn btn-ghost btn-xs" data-acao="tf_chegou" data-id="' + e(t.id) + '">Chegou</button><button class="btn btn-ghost btn-xs" data-acao="tf_para_mim" data-id="' + e(t.id) + '">Para mim</button>';
    if (t.lista === "observando") return '<button class="btn btn-ghost btn-xs" data-acao="tf_para_mim" data-id="' + e(t.id) + '">Para mim</button><button class="btn btn-ghost btn-xs" data-acao="tf_parar" data-id="' + e(t.id) + '">Parar de observar</button>';
    return botoesMover(t);
  }
  // Sinal forte vindo de uma extensão (Repositórios Git): some se ela desligar; o vínculo fica guardado.
  function sinal(s, t) { var x = extra(s, t, "sinal"); return x && B.ligada("git_repos") ? '<p class="text-xs"><span class="badge badge-sm badge-soft badge-info">Git</span> ' + e(x) + "</p>" : ""; }
  function linkTarefa(t, cls) { return '<a class="' + (cls || "link link-hover") + ' cursor-pointer" data-ir="#/tarefa/' + e(t.id) + '">' + e(t.titulo) + "</a>"; }

  function cartao(s, t) {
    return '<div class="card card-sm bg-base-100 border border-base-300' + (t.coluna === "feita" ? " opacity-70" : "") + '" draggable="true" ondragstart="TF.arrastar(event,\'' + e(t.id) + '\')"><div class="card-body gap-1 p-3">' +
      '<div class="flex items-center gap-1">' + B.chip(t.id) + (t.prioridade === "alta" ? '<span class="badge badge-sm badge-soft badge-error">alta</span>' : "") + "</div>" +
      linkTarefa(t, "font-medium link link-hover leading-snug") +
      '<p class="text-xs">' + prazoHtml(t) + (t.esforco ? ' <span class="text-muted">· ' + e(fmtEsforco(t.esforco)) + "</span>" : "") + "</p>" +
      (t.projeto ? "<div>" + B.chip(t.projeto) + "</div>" : "") + sinal(s, t) +
      (t.coluna === "bloqueada" ? '<p class="text-xs text-muted">bloqueada por ' + (t.bloqueada_por || []).map(B.chip).join(" ") + "</p>" : "") +
      '<div class="flex justify-end gap-0.5">' + botoesMover(t) + "</div></div></div>";
  }
  function quadro(s, minhas) {
    return '<div class="overflow-x-auto -mx-4 px-4 lg:mx-0 lg:px-0 mb-4"><div class="grid grid-cols-5 gap-3 min-w-[62rem] xl:min-w-0">' + COLUNAS.map(function (k) {
      var lista = minhas.filter(function (t) { return t.coluna === k[0]; });
      return '<section class="flex flex-col gap-2 min-w-0 rounded-box border border-base-300 bg-base-100/50 p-2" ondragover="event.preventDefault()" ondrop="TF.soltar(event,\'' + k[0] + '\')" aria-label="' + e(k[1]) + '">' +
        '<h2 class="text-xs uppercase tracking-wider text-muted px-1 flex"><span class="flex-1">' + e(k[1]) + "</span><span>" + lista.length + "</span></h2>" +
        (lista.length ? lista.map(function (t) { return cartao(s, t); }).join("") : '<p class="text-xs text-muted px-1 py-6 text-center">' + e(VAZIO_COL[k[0]]) + "</p>") + "</section>";
    }).join("") + "</div></div>";
  }
  function linhaOutro(t) {
    var quem = t.lista === "aguardando" ? '<a class="text-sm link link-hover cursor-pointer" data-ir="#/pessoa/' + e(t.quem) + '">' + e(B.pessoa(t.quem)) + "</a>" : "";
    var idade = t.idade != null ? '<span class="text-xs text-muted">pedida há ' + t.idade + " dias</span>" : "";
    return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft">' + B.chip(t.id) + '<span class="flex-1 min-w-40">' + linkTarefa(t) + "</span>" + quem +
      '<span class="text-xs">' + prazoHtml(t) + "</span>" + idade + '<span class="flex gap-1">' + botoesOutros(t) + "</span></li>";
  }
  function caixaOutros(titulo, sub, lista, vazioTxt) {
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-1"><div class="flex items-baseline gap-2"><h2 class="text-lg font-semibold flex-1">' + e(titulo) + ' <span class="badge badge-sm badge-ghost align-middle">' + lista.length + "</span></h2>" +
      '<span class="text-xs text-muted">' + e(sub) + "</span></div>" + (lista.length ? '<ul class="flex flex-col">' + lista.map(linhaOutro).join("") + "</ul>" : '<p class="text-sm text-muted">' + e(vazioTxt) + "</p>") + "</div></section>";
  }
  function aguardandoCaixa(set) { return caixaOutros("Me devem", "o que outros te devem, com idade", set.aguardando, "Ninguém te deve nada agora. Crie uma tarefa na lista Me devem quando pedir algo a alguém."); }
  function observandoCaixa(set) { return caixaOutros("Observando", "não é seu, mas você acompanha", set.observando, "Nada em observação."); }
  function entregaveisCaixa(set) {
    if (!set.entregaveis.length && !set.devendo.length) return "";
    return '<section class="card bg-base-100 border border-base-300 mb-4"><div class="card-body gap-1">' +
      (set.entregaveis.length ? '<h2 class="text-lg font-semibold">Entregáveis atrasados</h2><ul>' + set.entregaveis.map(function (x) {
        return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft">' + B.chip(x.d.id) + '<span class="flex-1">' + e(x.d.titulo) + ' <span class="text-xs text-muted">· ' + e(x.p.titulo) + '</span></span><span class="text-xs text-error">venceu ' + e(B.relativo(x.d.prazo)) + '</span><a class="btn btn-ghost btn-xs" data-ir="#/goal/' + e(x.p.objetivo) + '">Abrir no plano</a></li>';
      }).join("") + "</ul>" : "") +
      (set.devendo.length ? '<p class="text-xs uppercase tracking-wider text-muted mt-2">Passou do prazo, mas é de outra pessoa (não entra no número)</p><ul>' + set.devendo.map(linhaOutro).join("") + "</ul>" : "") + "</div></section>";
  }
  function semNada(c, set) {
    var f = filtroAtual(c);
    if (!f || set.minhas.length || set.aguardando.length || set.observando.length || set.entregaveis.length || set.devendo.length) return "";
    return '<div class="card bg-base-100 border border-base-300"><div class="card-body"><p>Nada neste filtro.</p><a class="link text-sm" data-ir="' + e(rota(c, "tarefas", { filtro: "" })) + '">Ver todas as tarefas</a></div></div>';
  }
  function vazioTarefas(c) {
    var primeira = vazio(c);
    return '<section class="card bg-base-100 border border-base-300 max-w-2xl"><div class="card-body gap-3"><h2 class="text-lg font-semibold">' + (primeira ? "Nenhuma tarefa ainda" : "Nenhuma tarefa") + "</h2>" +
      "<p>O agente cria tarefas quando lê reuniões e documentos, sempre com a fonte. Você também pode criar uma agora.</p>" +
      '<div class="flex flex-wrap gap-2"><a class="btn btn-primary" data-ir="#/nova-tarefa">Nova tarefa ' + B.kbd("n") + "</a>" + (primeira ? '<a class="btn" data-ir="#/wz-inicio">Conectar o agente</a>' : '<a class="btn" data-ir="#/documentos">Ver documentos</a>') + "</div></div></section>";
  }
  function semTarefas(c) { return vazio(c) || !(c.estado.tarefas || []).some(function (t) { return t.lista !== "descartada"; }); }
  function cabTarefas() { return B.cabecalho("Tarefas", "O que você deve, o que te devem e o que você observa.", '<a class="btn btn-primary btn-sm" data-ir="#/nova-tarefa">Nova tarefa ' + B.kbd("n") + "</a>"); }
  function mostra(c, set, k) { return !filtroAtual(c) || set[k].length > 0; }

  function linhaLista(t, extraCol) {
    return '<tr class="hover:bg-base-200"><td>' + B.chip(t.id) + '</td><td class="min-w-48">' + linkTarefa(t) + (t.prioridade === "alta" ? ' <span class="badge badge-sm badge-soft badge-error">alta</span>' : "") + "</td>" +
      '<td class="text-sm whitespace-nowrap">' + prazoHtml(t) + "</td><td>" + (t.projeto ? B.chip(t.projeto) : '<span class="text-xs text-muted">fora do plano</span>') + "</td>" +
      '<td class="text-sm text-muted whitespace-nowrap">' + (t.lista === "minhas" ? e(fmtEsforco(t.esforco)) : "") + "</td><td>" + extraCol + "</td></tr>";
  }
  function seletorColuna(t) {
    return '<select class="select select-xs w-32" aria-label="Coluna de ' + e(t.id) + '" onchange="Proto.fazer(\'tf_mover\',{id:\'' + e(t.id) + '\',coluna:this.value})">' + COLUNAS.map(function (k) {
      return '<option value="' + k[0] + '"' + (k[0] === t.coluna ? " selected" : "") + ">" + e(NOME[k[0]]) + "</option>";
    }).join("") + "</select>";
  }

  function agendaGrupos(s, set) {
    var todos = set.minhas.concat(set.aguardando, set.observando);
    var g = [["Atrasadas", function (t) { return atrasada(t); }], ["Próximos 3 dias", function (t) { return aberta(t) && t.prazo != null && t.prazo >= 0 && t.prazo <= 3; }],
      ["Até 7 dias", function (t) { return aberta(t) && t.prazo > 3 && t.prazo <= 7; }], ["Mais adiante", function (t) { return aberta(t) && t.prazo > 7; }],
      ["Sem prazo", function (t) { return aberta(t) && t.prazo == null; }], ["Feitas (14 dias)", function (t) { return t.coluna === "feita"; }]];
    return g.map(function (x) { return { nome: x[0], itens: todos.filter(x[1]).sort(function (a, b) { return (a.prazo == null ? 999 : a.prazo) - (b.prazo == null ? 999 : b.prazo); }) }; });
  }
  function selo(t) {
    if (t.lista === "aguardando") return '<span class="badge badge-sm badge-soft badge-info">' + e(B.pessoa(t.quem)) + " me deve</span>";
    if (t.lista === "observando") return '<span class="badge badge-sm badge-ghost">observando</span>';
    return '<span class="badge badge-sm ' + (t.coluna === "bloqueada" ? "badge-soft badge-warning" : "badge-ghost") + '">' + e(NOME[t.coluna] || "") + "</span>";
  }
  function linhaAgenda(t) {
    return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft">' + B.chip(t.id) + '<span class="flex-1 min-w-40">' + linkTarefa(t) + "</span>" + selo(t) +
      (t.projeto ? B.chip(t.projeto) : "") + '<span class="text-xs w-32">' + prazoHtml(t) + '</span><span class="flex gap-0.5">' + botoesOutros(t) + "</span></li>";
  }

  // ---------- registro da tarefa ----------
  function naoEncontrada(c, id) {
    return B.moldura(c, "tarefas", B.cabecalho("Tarefa não encontrada", "") + '<section class="card bg-base-100 border border-base-300 max-w-xl"><div class="card-body gap-3"><p>Não há tarefa com o código ' + e(id || "") + ' nesta instância. Ela pode ter vindo de outro Brain ou o código está errado.</p><div class="flex gap-2"><a class="btn btn-primary btn-sm" data-ir="#/tarefas">Ver as tarefas</a><a class="btn btn-sm" onclick="B.irPara()">Ir para…</a></div></div></section>');
  }
  function subTarefa(s, t) {
    var p = [LISTA[t.lista] || t.lista];
    if (t.lista === "minhas") p.push(NOME[t.coluna] || "");
    if (t.lista === "aguardando") p.push(B.pessoa(t.quem) + (t.coluna === "feita" ? " entregou" : " te deve"));
    if (t.coluna === "bloqueada") p.push("bloqueada por " + (t.bloqueada_por || []).join(", "));
    if (t.projeto) p.push("projeto " + t.projeto);
    return p.filter(Boolean).join(" · ");
  }
  function adiarMenu(t) {
    return '<div class="dropdown dropdown-end"><div tabindex="0" role="button" class="btn btn-sm">Adiar</div><ul tabindex="0" class="dropdown-content menu bg-base-100 border border-base-300 rounded-box z-10 w-56 shadow">' +
      '<li><a data-acao="tf_adiar" data-id="' + e(t.id) + '" data-dias="1">Para amanhã</a></li><li><a data-acao="tf_adiar" data-id="' + e(t.id) + '" data-dias="7">Uma semana</a></li>' +
      (t.lista === "minhas" && t.coluna !== "depois" ? '<li><a data-acao="tf_adiar" data-id="' + e(t.id) + '" data-depois="sim">Estacionar em Depois</a></li>' : "") + "</ul></div>";
  }
  function acoesTarefa(c, t, sem) {
    if (t.lista === "descartada") return '<button class="btn btn-primary btn-sm" data-acao="tf_restaurar" data-id="' + e(t.id) + '">Restaurar</button>';
    var base = "tarefa/" + t.id, principal;
    if (t.coluna === "feita") principal = '<button class="btn btn-primary btn-sm" data-acao="tf_reabrir" data-id="' + e(t.id) + '">Reabrir</button>';
    else if (t.lista === "aguardando") principal = '<button class="btn btn-primary btn-sm" data-acao="tf_chegou" data-id="' + e(t.id) + '">Chegou</button>';
    else if (t.lista === "observando") principal = '<button class="btn btn-primary btn-sm" data-acao="tf_para_mim" data-id="' + e(t.id) + '">Para mim</button>';
    else principal = '<button class="btn btn-primary btn-sm" data-acao="tf_concluir" data-id="' + e(t.id) + '">Concluir ' + B.kbd("d") + "</button>";
    return (sem === "principal" ? "" : principal) + '<a class="btn btn-sm" data-ir="' + e(rota(c, base, { editar: "1", descartar: "" })) + '">Editar ' + B.kbd("e") + "</a>" +
      (t.coluna !== "feita" ? adiarMenu(t) : "") + '<a class="btn btn-ghost btn-sm text-error" data-ir="' + e(rota(c, base, { descartar: "1", editar: "" })) + '">Descartar</a>';
  }
  function campo(rotulo, valor) { return '<div class="min-w-0"><dt class="text-xs text-muted">' + e(rotulo) + '</dt><dd class="text-sm">' + valor + "</dd></div>"; }
  function campos(s, t, colunas) {
    var ent = extra(s, t, "entregavel");
    var lista = [campo("Lista", e(LISTA[t.lista] || t.lista))];
    if (t.lista === "minhas") lista.push(campo("Coluna", e(NOME[t.coluna] || "")));
    if (t.lista === "aguardando") { lista.push(campo("Quem deve", '<a class="link cursor-pointer" data-ir="#/pessoa/' + e(t.quem) + '">' + e(B.pessoa(t.quem)) + "</a>")); lista.push(campo("Pedida há", t.idade != null ? t.idade + " dias" : "não consta")); }
    lista.push(campo("Prazo", prazoHtml(t) + (t.prazo_sugerido && t.motivo_prazo ? '<span class="block text-xs text-muted">' + e(t.motivo_prazo) + "</span>" : "")));
    if (t.lista === "minhas") { lista.push(campo("Esforço", e(fmtEsforco(t.esforco)))); lista.push(campo("Prioridade", e(t.prioridade || "normal"))); }
    lista.push(campo("Projeto / entregável", t.projeto ? B.chip(t.projeto) + (ent ? " " + B.chip(ent) : "") : '<span class="text-muted">fora do plano</span> <a class="link text-xs" data-ir="#/planejamento">ligar</a>'));
    if (t.coluna === "feita" && t.fechada != null) lista.push(campo("Feita", e(B.data(t.fechada))));
    if (sinal(s, t)) lista.push(campo("Sinal", sinal(s, t)));
    return '<dl class="grid ' + (colunas || "grid-cols-2") + ' gap-x-4 gap-y-3">' + lista.join("") + "</dl>";
  }
  function bloqueios(s, t) {
    var bl = (t.bloqueada_por || []).filter(function () { return t.coluna === "bloqueada"; });
    if (!bl.length) return "";
    var prop = (s.revisao || []).find(function (r) { return r.efeito && r.efeito.indexOf(t.id) === 0 && /Bloqueada/.test(r.efeito); });
    return '<section class="rounded-box border border-warning/50 bg-warning/5 p-3 flex flex-col gap-2"><h2 class="text-xs uppercase tracking-wider text-muted">Bloqueada por</h2>' + bl.map(function (id) {
      var b = tarefa(s, id);
      return '<div class="flex flex-wrap items-center gap-2">' + B.chip(id) + "<span class=\"flex-1\">" + (b ? e(b.titulo) : "tarefa não encontrada") + "</span>" +
        (b && b.lista === "aguardando" ? '<span class="text-xs text-muted">' + e(B.pessoa(b.quem)) + " · " + (b.coluna === "feita" ? "entregue" : e(vence(b.prazo))) + "</span>" : "") + "</div>";
    }).join("") + (prop ? '<p class="text-sm">O agente já propôs destravar: ' + B.chip(prop.id) + ' <a class="link" data-ir="#/revisao">abrir na Revisão</a></p>' : "") +
      '<div><button class="btn btn-sm" data-acao="tf_destravar" data-id="' + e(t.id) + '">Destravar mesmo assim</button></div></section>';
  }
  function desbloqueia(s, t) {
    var l = (s.tarefas || []).filter(function (x) { return x.coluna === "bloqueada" && (x.bloqueada_por || []).indexOf(t.id) >= 0; });
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><h2 class="text-xs uppercase tracking-wider text-muted">Desbloqueia</h2>' +
      (l.length ? l.map(function (x) { return '<p class="flex gap-2 items-center">' + B.chip(x.id) + linkTarefa(x) + "</p>"; }).join("") : '<p class="text-sm text-muted">nenhuma tarefa</p>') + "</div></section>";
  }
  function notas(s, t) {
    var n = extra(s, t, "notas");
    return '<section><h2 class="text-xs uppercase tracking-wider text-muted mb-1">Notas</h2><p class="text-sm ' + (n ? "" : "text-muted") + '">' + e(n || "Sem notas.") + "</p></section>";
  }
  function fonteHtml(s, t) {
    if (!t.fonte) return '<p class="text-sm"><span class="badge badge-sm badge-ghost font-mono">[sem-fonte]</span> Não consta de onde esta tarefa veio.</p>';
    if (t.fonte === "chat") return '<p class="text-sm">' + B.prov(t.prov) + " Você disse no chat do agente.</p>";
    if (t.fonte === "você") return '<p class="text-sm">' + B.prov(t.prov) + " Criada por você aqui no Brain.</p>";
    var d = documento(s, t.fonte);
    return '<p class="text-sm">' + B.prov(t.prov) + " " + (d ? "em " + e(d.titulo) : "num original que não está mais nesta instância") + "</p>" +
      '<p class="text-xs text-muted flex flex-wrap gap-1 items-center">' + B.chip(t.fonte) + (d ? " · " + e(d.tipo) + " · " + e(B.data(d.data)) + ' · <a class="link" data-ir="#/leitor/' + e(t.fonte) + '">abrir no leitor</a>' : "") + "</p>";
  }
  function proveniencia(s, t) {
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><h2 class="text-xs uppercase tracking-wider text-muted">Proveniência</h2>' + fonteHtml(s, t) +
      (t.nao_duplicada_de ? '<p class="text-xs text-muted">Você confirmou que não é a mesma que ' + B.chip(t.nao_duplicada_de) + "</p>" : "") + "</div></section>";
  }
  function historicoItens(s, t) {
    var l = (s.tf_historico || []).filter(function (h) { return h.tarefa === t.id; });
    if (!l.length) l = [{ dia: null, hora: "", quem: t.fonte && t.fonte !== "chat" && t.fonte !== "você" ? "agente" : "você", o_que: "Criou a tarefa", prov: t.prov }];
    return l;
  }
  function historico(s, t, titulo) {
    var l = historicoItens(s, t), topo = (s.tf_desfazer || []).slice(-1)[0], pode = topo && topo.id === t.id;
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><h2 class="text-xs uppercase tracking-wider text-muted">' + e(titulo || "Histórico (dos eventos)") + '</h2><ul class="flex flex-col">' +
      l.map(function (h, i) {
        var ultimo = i === l.length - 1;
        return '<li class="flex flex-wrap items-center gap-2 py-1.5 border-t border-line-soft text-sm"><span class="text-xs text-muted w-24">' + (h.dia != null ? e(B.data(h.dia)) + " " + e(h.hora) : "na criação") + "</span>" +
          '<span class="flex-1 min-w-40"><b class="font-medium">' + e(h.quem) + "</b> " + e(h.o_que.charAt(0).toLowerCase() + h.o_que.slice(1)) + (h.prazo != null ? " para " + e(B.data(h.prazo)) : "") + " " + B.prov(h.prov) + "</span>" +
          (ultimo && pode ? '<button class="btn btn-ghost btn-xs" data-acao="tf_desfazer">Desfazer</button>' : "") + "</li>";
      }).join("") + "</ul></div></section>";
  }
  // A linha do tempo da tarefa: de onde veio no topo e cada evento do histórico embaixo (a versão D; a A também usa).
  function linhaDoTempo(s, t) {
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><h2 class="text-xs uppercase tracking-wider text-muted">Linha do tempo</h2><ul class="timeline timeline-vertical timeline-compact">' +
      '<li><div class="timeline-middle text-muted">●</div><div class="timeline-end timeline-box text-sm">' + fonteHtml(s, t) + "</div><hr></li>" +
      historicoItens(s, t).map(function (h, i, l) {
        var topo = (s.tf_desfazer || []).slice(-1)[0], pode = i === l.length - 1 && topo && topo.id === t.id;
        return "<li><hr>" + '<div class="timeline-middle text-muted">●</div><div class="timeline-end py-2 text-sm"><span class="text-xs text-muted">' + (h.dia != null ? e(B.data(h.dia)) + " " + e(h.hora) : "na criação") + "</span><br><b class=\"font-medium\">" + e(h.quem) + "</b> " + e(h.o_que.charAt(0).toLowerCase() + h.o_que.slice(1)) + (h.prazo != null ? " para " + e(B.data(h.prazo)) : "") + " " + B.prov(h.prov) +
          (pode ? ' <button class="btn btn-ghost btn-xs" data-acao="tf_desfazer">Desfazer</button>' : "") + "</div>" + (i < l.length - 1 ? "<hr>" : "") + "</li>";
      }).join("") + "</ul></div></section>";
  }
  function focoCard(s, t) {
    if (!B.ligada("focus") || t.lista !== "minhas") return "";
    var bl = ((s.foco || {}).blocos || []).filter(function (b) { return b.tarefa === t.id; });
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><h2 class="text-xs uppercase tracking-wider text-muted">Foco</h2>' +
      (bl.length ? '<ul class="text-sm">' + bl.map(function (b) { return "<li>" + e(B.data(b.dia)) + " · " + Math.round((b.fim - b.inicio) * 60) + " min</li>"; }).join("") + '</ul><p class="text-xs text-muted">no plano da semana, esperando sua aprovação</p>' : '<p class="text-sm text-muted">Sem bloco planejado.</p>') +
      '<div><a class="btn btn-sm" data-ir="#/foco">' + (bl.length ? "Ver o plano de foco" : "Planejar foco") + "</a></div></div></section>";
  }
  function avisoDescartada(t) {
    if (t.lista !== "descartada") return "";
    return '<div class="alert alert-soft alert-warning mb-4"><span>Descartada ' + e(B.relativo(t.descartada_em || 0)) + ". Motivo: " + e(t.motivo_descarte || "não consta") + ". Estava em " + e(LISTA[t.lista_antes] || "") + ".</span></div>";
  }

  function opcoesProjeto(s, atual, comEntregaveis) {
    return '<option value="">Fora do plano</option>' + (s.projetos || []).map(function (p) {
      return '<option value="' + e(p.id) + '"' + (p.id === atual ? " selected" : "") + ">" + e(p.id + " · " + p.titulo) + "</option>" + (comEntregaveis ? p.entregaveis.filter(function (d) { return d.situacao !== "cancelado"; }).map(function (d) {
        return '<option value="' + e(p.id + "|" + d.id) + '">— ' + e(d.id + " · " + d.titulo) + "</option>";
      }).join("") : "");
    }).join("");
  }
  function fs(rotulo, controle, dica) { return '<fieldset class="fieldset"><legend class="fieldset-legend">' + e(rotulo) + "</legend>" + controle + (dica != null ? '<span class="tf-previa text-xs text-muted">' + e(dica) + "</span>" : "") + "</fieldset>"; }
  function campoPrazo(v) { return fs("Prazo", '<input class="input w-full" name="prazo" value="' + e(v) + '" placeholder="sex, amanhã, em 3 dias, 18/12" oninput="TF.previa(this,\'prazo\')">', previa(v, "prazo")); }
  function campoEsforco(v) { return fs("Esforço", '<input class="input w-full" name="esforco" value="' + e(v) + '" placeholder="30 min, 1h, 1h30" oninput="TF.previa(this,\'esforco\')">', previa(v, "esforco")); }
  function formEditar(c, t, voltar) {
    var s = c.estado, minha = t.lista === "minhas", bl = (t.bloqueada_por || [])[0] || "";
    var outras = (s.tarefas || []).filter(function (x) { return x.id !== t.id && aberta(x) && x.lista !== "observando"; });
    return '<form class="flex flex-col gap-1" data-acao="tf_editar" data-id="' + e(t.id) + '">' +
      fs("Título", '<input class="input w-full" name="titulo" value="' + e(t.titulo) + '" required>') +
      '<div class="grid sm:grid-cols-2 gap-x-3">' + campoPrazo(t.prazo != null ? B.data(t.prazo) : "") + (minha ? campoEsforco(t.esforco ? fmtEsforco(t.esforco) : "") : "") +
      (minha ? fs("Prioridade", '<select class="select w-full" name="prioridade">' + ["baixa", "normal", "alta"].map(function (p) { return "<option" + ((t.prioridade || "normal") === p ? " selected" : "") + ">" + p + "</option>"; }).join("") + "</select>") : "") +
      fs("Projeto", '<select class="select w-full" name="projeto">' + opcoesProjeto(s, t.projeto) + "</select>") + "</div>" +
      (minha ? fs("Bloqueada por", '<select class="select w-full" name="bloqueio"><option value="">nada</option>' + outras.map(function (x) { return '<option value="' + e(x.id) + '"' + (x.id === bl && t.coluna === "bloqueada" ? " selected" : "") + ">" + e(x.id + " · " + x.titulo) + "</option>"; }).join("") + "</select>") : "") +
      fs("Notas", '<textarea class="textarea w-full" name="notas" rows="3">' + e(extra(s, t, "notas") || "") + "</textarea>") +
      '<p class="text-xs text-muted">Só o que você mudar é enviado. Prazo e esforço aceitam linguagem natural.</p>' +
      '<div class="flex gap-2 justify-end mt-2"><a class="btn btn-ghost btn-sm" data-ir="' + e(voltar) + '">Cancelar</a><button class="btn btn-primary btn-sm">Salvar ' + B.kbd("⌘↵") + "</button></div></form>";
  }
  function formDescartar(c, t, voltar) {
    var motivos = ["Não é mais preciso", "É duplicada de outra tarefa", "Outra pessoa vai fazer"];
    return '<form class="flex flex-col gap-2" data-acao="tf_descartar" data-id="' + e(t.id) + '"><p class="font-semibold">Descartar ' + e(t.id) + "?</p>" +
      '<p class="text-sm text-muted">Ela sai do quadro e da contagem. O motivo fica no histórico e você pode desfazer.</p>' +
      motivos.map(function (m) { return '<label class="label text-sm"><input type="radio" class="radio radio-sm" name="motivo" value="' + e(m) + '"> ' + e(m) + "</label>"; }).join("") +
      '<input class="input input-sm w-full" name="outro" placeholder="Outro motivo">' +
      '<div class="flex gap-2 justify-end"><a class="btn btn-ghost btn-sm" data-ir="' + e(voltar) + '">Cancelar</a><button class="btn btn-error btn-sm">Descartar</button></div></form>';
  }

  // ---------- nova tarefa ----------
  function rascunho(s) { return (s.sessao && s.sessao.pessoa_id === "primeira-vez") ? {} : s.tf_rascunho || {}; }
  function avisoDuplicada(s, r) {
    if (!r.conferido || !r.titulo) return "";
    var cs = candidatos(s, r.titulo, r.outra); if (!cs.length) return "";
    var top = cs[0];
    return '<div role="alert" class="alert alert-soft alert-warning flex flex-col items-stretch gap-2"><p class="font-semibold">Parece com uma tarefa aberta</p>' +
      '<p class="text-sm">O Brain não cria até você dizer se é a mesma. O agente recebe a mesma pergunta pela API.</p><ul class="flex flex-col">' + cs.map(function (x) {
        return '<li class="flex flex-wrap items-center gap-2 py-1 border-t border-line-soft">' + B.chip(x.t.id) + '<span class="flex-1">' + e(x.t.titulo) + '</span><span class="text-xs text-muted">' + nota(x.nota) + " de semelhança</span></li>";
      }).join("") + "</ul>" +
      '<div class="flex flex-wrap gap-2"><button type="button" class="btn btn-sm" data-acao="tf_mesma" data-id="' + e(top.t.id) + '">É a mesma: abrir ' + e(top.t.id) + "</button>" +
      '<button class="btn btn-sm" onclick="this.form.outra.value=\'' + e(top.t.id) + '\'">É outra: criar mesmo assim</button></div></div>';
  }
  function camposNova(s, r, layout) {
    var grade = layout === "pilha" ? "flex flex-col" : "grid sm:grid-cols-3 gap-x-3";
    return '<input type="hidden" name="outra" value="">' +
      '<div class="' + grade + '">' +
      fs("Lista", '<select class="select w-full" name="lista">' + [["minhas", "Minhas"], ["aguardando", "Me devem"], ["observando", "Observando"]].map(function (l) { return '<option value="' + l[0] + '"' + ((r.lista || "minhas") === l[0] ? " selected" : "") + ">" + l[1] + "</option>"; }).join("") + "</select>") +
      campoPrazo(r.prazo || "") + campoEsforco(r.esforco || "") + "</div>" +
      '<div class="grid sm:grid-cols-2 gap-x-3">' + fs("Projeto", '<select class="select w-full" name="projeto">' + opcoesProjeto(s, r.projeto) + "</select>") +
      fs("Quem deve (só em Me devem)", '<select class="select w-full" name="quem"><option value="">—</option>' + (s.contatos || []).map(function (p) { return '<option value="' + e(p.id) + '"' + (r.quem === p.id ? " selected" : "") + ">" + e(p.nome) + "</option>"; }).join("") + "</select>") + "</div>";
  }
  function campoTitulo(r) { return fs("Título", '<input class="input w-full" name="titulo" value="' + e(r.titulo || "") + '" placeholder="O que precisa ser feito?" autofocus>'); }
  function rodapeNova(r) {
    return '<div class="flex flex-wrap items-center gap-2 border-t border-base-300 pt-3 mt-2">' + (r.titulo ? '<button type="button" class="btn btn-ghost btn-sm" data-acao="tf_limpar">Descartar rascunho</button>' : "") +
      '<span class="flex-1"></span><a class="btn btn-ghost btn-sm" data-ir="#/tarefas">Cancelar ' + B.kbd("Esc") + '</a><button class="btn btn-primary btn-sm">Criar ' + B.kbd("⌘↵") + "</button></div>";
  }
  function fundoQuadro(c) {
    var s = c.estado;
    return cabTarefas() + (semTarefas(c) ? vazioTarefas(c) : kpiGrade(c) + quadro(s, conjunto(s, "").minhas));
  }
  function dialogo(conteudo, opts) {
    opts = opts || {};
    return '<dialog class="modal ' + (opts.classe || "") + '" open aria-labelledby="tf-dlg-titulo"><div class="modal-box ' + (opts.caixa || "max-w-2xl") + '">' +
      '<div class="flex items-center mb-2"><h2 id="tf-dlg-titulo" class="text-lg font-semibold flex-1">' + e(opts.titulo || "Nova tarefa") + '</h2><a class="btn btn-ghost btn-sm btn-circle" data-ir="' + e(opts.voltar || "#/tarefas") + '" aria-label="Fechar">✕</a></div>' +
      conteudo + '</div><a class="modal-backdrop" data-ir="' + e(opts.voltar || "#/tarefas") + '" aria-label="Fechar">fechar</a></dialog>';
  }

  // ---------- planejamento ----------
  function anel(pct, saude, tam) {
    var cor = saude === "em-risco" ? "text-warning" : saude === "feito" ? "text-success" : "text-success";
    return '<div class="radial-progress ' + cor + ' text-xs shrink-0" style="--value:' + (Number(pct) || 0) + ";--size:" + (tam || "2.75rem") + ';--thickness:4px" role="progressbar" aria-valuenow="' + (Number(pct) || 0) + '">' + (Number(pct) || 0) + "%</div>";
  }
  function seloSaude(h) { return '<span class="badge badge-sm badge-soft ' + (h.k === "em-risco" ? "badge-warning" : "badge-success") + '">' + e(h.nome) + "</span>"; }
  function declarado(s, gid) { var v = (s.tf_declarado || {})[gid]; return v == null ? "não declarado" : "declarado " + v + "%"; }
  function iconeEntregavel(d) {
    if (d.situacao === "feito") return '<span class="text-success" aria-label="feito">✓</span>';
    if (d.situacao === "cancelado") return '<span class="text-muted" aria-label="cancelado">✕</span>';
    return '<span class="text-muted" aria-label="não iniciado">○</span>';
  }
  function prazoEntregavel(d) {
    if (d.situacao === "cancelado") return '<span class="text-xs text-muted">cancelado</span>';
    if (d.prazo == null) return '<span class="text-xs text-muted">sem prazo</span>';
    if (atrasado(d)) return '<span class="text-xs text-error">venceu ' + e(B.relativo(d.prazo)) + "</span>";
    return '<span class="text-xs text-muted">' + e(B.data(d.prazo)) + "</span>";
  }
  function arquivosDe(s, d) { return ((s.tf_arquivos || {})[d.id] || []).map(function (id) { return documento(s, id); }).filter(Boolean); }
  function listaArquivos(s, d) {
    var l = arquivosDe(s, d);
    if (!l.length) return '<p class="text-xs text-muted">Nenhum arquivo deste entregável.</p>';
    return '<ul class="flex flex-col gap-1">' + l.map(function (doc) {
      return '<li class="flex flex-wrap items-center gap-2 text-sm">' + B.chip(doc.id) + '<span class="flex-1 min-w-0 truncate">' + e(doc.titulo) + "</span>" +
        '<a class="link text-xs" data-ir="#/leitor/' + e(doc.id) + '?aba=original">Original</a><span class="text-muted">·</span><a class="link text-xs" data-ir="#/leitor/' + e(doc.id) + '?aba=resumo">Resumo</a></li>';
    }).join("") + "</ul>";
  }
  function botaoEntregavel(d) {
    if (d.situacao === "cancelado") return "";
    return '<button class="btn btn-ghost btn-xs" data-acao="tf_entregavel" data-id="' + e(d.id) + '">' + (d.situacao === "feito" ? "Reabrir" : "Marcar feito") + "</button>";
  }
  function linhaEntregavel(s, d, recuo) {
    var n = arquivosDe(s, d).length;
    return '<li class="py-2 border-t border-line-soft ' + (recuo || "") + '"><div class="flex flex-wrap items-center gap-2">' + iconeEntregavel(d) + B.chip(d.id) +
      '<span class="flex-1 min-w-40 ' + (d.situacao === "cancelado" ? "line-through text-muted" : "") + '">' + e(d.titulo) + ' <span class="text-xs text-muted">· peso ' + (d.peso || 1) + "</span></span>" + prazoEntregavel(d) + botaoEntregavel(d) + "</div>" +
      (n ? '<details class="ml-6 mt-1"><summary class="text-xs link link-hover cursor-pointer">' + n + " arquivo" + (n > 1 ? "s" : "") + "</summary>" + listaArquivos(s, d) + "</details>" : "") + "</li>";
  }
  function linhaProjeto(s, p) {
    var c = contaProjeto(p);
    return '<div class="flex flex-wrap items-center gap-2">' + B.chip(p.id) + '<span class="font-medium flex-1 min-w-40">' + e(p.titulo) + "</span>" +
      '<span class="text-xs text-muted">' + e(B.pessoa(p.dono)) + '</span><progress class="progress progress-primary w-24" value="' + c.pct + '" max="100"></progress><span class="text-xs w-10 text-right">' + c.pct + "%</span></div>";
  }
  function foraDoPlano(s) { return (s.tarefas || []).filter(function (t) { return aberta(t) && !t.projeto && ["minhas", "aguardando", "observando"].indexOf(t.lista) >= 0; }); }
  function caixaForaDoPlano(s) {
    var l = foraDoPlano(s);
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><div class="flex items-baseline"><h2 class="text-lg font-semibold flex-1">Fora do plano</h2><span class="text-xs text-muted">trabalho aberto sem projeto</span></div>' +
      (l.length ? '<ul class="flex flex-col">' + l.map(function (t) {
        return '<li class="py-2 border-t border-line-soft flex flex-col gap-1"><div class="flex flex-wrap items-center gap-2">' + B.chip(t.id) + '<span class="flex-1 min-w-32">' + linkTarefa(t) + '</span><span class="text-xs text-muted">' + e(LISTA[t.lista]) + "</span></div>" +
          '<form class="join w-full" data-acao="tf_ligar" data-id="' + e(t.id) + '"><select class="select select-sm join-item flex-1 min-w-0" name="projeto" aria-label="Ligar ' + e(t.id) + ' a">' + opcoesProjeto(s, null, true).replace('<option value="">Fora do plano</option>', '<option value="">Ligar a…</option>') + '</select><button class="btn btn-sm join-item">Ligar</button></form></li>';
      }).join("") + "</ul>" : '<p class="text-sm text-success">✓ Todo o trabalho aberto está ligado a um projeto.</p>') + "</div></section>";
  }
  function caixaPropostas(s) {
    var l = s.tf_estruturais || []; if (!l.length) return "";
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><h2 class="text-lg font-semibold">Proposta estrutural</h2>' + l.map(function (p) {
      return '<article class="rounded-box bg-base-200 p-3 flex flex-col gap-2"><div class="flex flex-wrap items-center gap-2">' + B.chip(p.id) + '<span class="font-medium">' + e(p.titulo) + "</span>" + B.prov(p.prov) + "</div>" +
        '<p class="text-sm">' + e(p.motivo) + "</p>" + '<pre class="text-xs bg-base-100 border border-base-300 rounded-box p-2 whitespace-pre-wrap font-mono">+ ' + e(p.novo.id + "  " + p.novo.titulo + " · peso " + p.novo.peso + " · prazo " + B.data(p.novo.prazo)) + "\n  em " + e(p.projeto) + "</pre>" +
        '<p class="text-xs text-muted">evidência: ' + B.chip(p.evidencia) + "</p>" +
        '<div class="flex gap-2"><button class="btn btn-primary btn-sm" data-acao="tf_prop_aceitar" data-id="' + e(p.id) + '">Aceitar</button><button class="btn btn-ghost btn-sm" data-acao="tf_prop_rejeitar" data-id="' + e(p.id) + '">Rejeitar</button></div></article>';
    }).join("") + "</div></section>";
  }
  function caixaOportunidades(s) {
    if (!B.ligada("opportunities")) return "";
    var l = (s.oportunidades || []).filter(function (o) { return o.objetivo; });
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><h2 class="text-lg font-semibold">Do Portfólio</h2><p class="text-xs text-muted">Oportunidades ligadas a um objetivo</p>' +
      (l.length ? '<ul class="flex flex-col">' + l.map(function (o) { return '<li class="flex flex-wrap items-center gap-2 py-1 border-t border-line-soft text-sm">' + B.chip(o.id) + '<span class="flex-1">' + e(o.titulo) + "</span>" + B.chip(o.objetivo) + "</li>"; }).join("") + "</ul>" : '<p class="text-sm text-muted">Nenhuma oportunidade ligada a objetivos.</p>') +
      '<a class="link text-sm" data-ir="#/portfolio">Abrir o Portfólio</a></div></section>';
  }
  function cabPlano(s, sem) {
    if (sem) return B.cabecalho("Planejamento", "Objetivos, projetos e entregáveis, com o progresso calculado.", '<a class="btn btn-primary btn-sm" data-ir="#/planejamento?novo=objetivo">Novo objetivo ' + B.kbd("n") + "</a>");
    var np = (s.projetos || []).length, ne = (s.projetos || []).reduce(function (n, p) { return n + p.entregaveis.length; }, 0);
    return B.cabecalho("Planejamento", (s.objetivos || []).length + " objetivos · " + np + " projetos · " + ne + " entregáveis. O progresso é calculado dos pesos; mudar a estrutura passa pelo portão.",
      '<a class="btn btn-primary btn-sm" data-ir="#/planejamento?novo=objetivo">Novo objetivo ' + B.kbd("n") + '</a><a class="btn btn-sm" data-ir="#/goal/' + e(((s.objetivos || [])[0] || {}).id || "GOAL-1") + '?aba=exportar">Exportar goal</a>');
  }
  function planoVazio(c) {
    return '<section class="card bg-base-100 border border-base-300 max-w-2xl"><div class="card-body gap-3"><h2 class="text-lg font-semibold">Nenhum objetivo ainda</h2>' +
      "<p>Objetivos guardam projetos e entregáveis. Crie o primeiro (passa pelo portão, com um motivo) ou traga o plano do Brain 2.</p>" +
      '<div class="flex flex-wrap gap-2"><a class="btn btn-primary" data-ir="#/planejamento?novo=objetivo">Novo objetivo</a><a class="btn" data-ir="#/imp-origem">Importar do Brain 2</a></div></div></section>';
  }
  function semPlano(c) { return vazio(c) || !(c.estado.objetivos || []).length; }
  function formPortao(c, voltar) {
    var s = c.estado, q = c.query, tipo = q.novo === "projeto" ? "projeto" : q.editar && q.editar !== "1" ? "" : "objetivo";
    var g = q.editar ? objetivo(s, (c.params || [])[0]) : null, gid = q.objetivo || (g ? g.id : "");
    var id = g ? g.id : tipo === "projeto" ? proxId(s.projetos || [], "PROJ-") : proxId(s.objetivos || [], "GOAL-");
    var titulo = g ? "Editar " + g.id : tipo === "projeto" ? "Novo projeto" : "Novo objetivo";
    return '<form class="flex flex-col gap-1" data-acao="tf_estrutural" data-tipo="' + (g ? "editar" : tipo) + '" data-id="' + e(g ? g.id : "") + '" data-voltar="' + e(voltar) + '">' +
      '<p class="text-sm text-muted">Mudança estrutural: o portão mostra o que muda e pede um motivo. Fica no histórico do plano e pode ser desfeita.</p>' +
      fs("Título", '<input class="input w-full" name="titulo" value="' + e(g ? g.titulo : "") + '" placeholder="' + (tipo === "projeto" ? "Ex.: Vitrine refrigerada do novo ponto" : "Ex.: Encomendas para festas") + '">') +
      (tipo === "projeto" && !g ? fs("Objetivo", '<select class="select w-full" name="objetivo">' + (s.objetivos || []).map(function (o) { return '<option value="' + e(o.id) + '"' + (o.id === gid ? " selected" : "") + ">" + e(o.id + " · " + o.titulo) + "</option>"; }).join("") + "</select>") :
        '<div class="grid sm:grid-cols-[8rem_1fr] gap-x-3">' + fs("Horizonte (dias)", '<input class="input w-full" name="horizonte" inputmode="numeric" value="' + e(g ? g.horizonte : 90) + '">') + fs("Por quê", '<input class="input w-full" name="porque" value="' + e(g ? g.porque : "") + '">') + "</div>") +
      '<div class="rounded-box bg-base-200 p-2 font-mono text-xs mt-1">' + (g ? "~ " + e(g.id) + " (título, horizonte e porquê como acima)" : "+ " + e(id) + " (novo " + tipo + ")") + "</div>" +
      fs("Motivo (obrigatório)", '<input class="input w-full" name="motivo" placeholder="Por que esta mudança agora?">') +
      '<div class="flex gap-2 justify-end mt-2"><a class="btn btn-ghost btn-sm" data-ir="' + e(voltar) + '">Cancelar</a><button class="btn btn-primary btn-sm">Aplicar ' + B.kbd("⌘↵") + "</button></div></form>";
  }
  function portaoAberto(c) { return c.query.novo === "objetivo" || c.query.novo === "projeto"; }
  function portaoDialogo(c) {
    if (!portaoAberto(c)) return "";
    return dialogo(formPortao(c, "#/planejamento"), { titulo: c.query.novo === "projeto" ? "Novo projeto" : "Novo objetivo", voltar: "#/planejamento", caixa: "max-w-xl" });
  }
  function portaoInline(c) {
    if (!portaoAberto(c)) return "";
    return '<section class="card bg-base-100 border border-primary mb-4"><div class="card-body gap-2"><h2 class="text-lg font-semibold">' + (c.query.novo === "projeto" ? "Novo projeto" : "Novo objetivo") + "</h2>" + formPortao(c, "#/planejamento") + "</div></section>";
  }
  function arvoreObjetivo(s, g, opts) {
    opts = opts || {};
    var h = saudeObjetivo(s, g.id), pct = contaObjetivo(s, g.id);
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2">' +
      '<div class="flex flex-wrap items-center gap-3">' + anel(pct, h.k) + '<div class="flex-1 min-w-48"><a class="font-semibold link link-hover cursor-pointer" data-ir="#/goal/' + e(g.id) + '">' + e(g.id + " · " + g.titulo) + "</a>" +
      '<p class="text-xs text-muted flex flex-wrap gap-1 items-center">' + seloSaude(h) + " " + e(h.motivo) + " · " + e(declarado(s, g.id)) + "</p></div>" +
      '<a class="btn btn-ghost btn-xs" data-ir="#/planejamento?novo=projeto&objetivo=' + e(g.id) + '">Novo projeto</a></div>' +
      projetosDe(s, g.id).map(function (p) {
        return '<div class="ml-2 sm:ml-6 mt-2">' + linhaProjeto(s, p) + '<ul class="ml-2 sm:ml-6">' + p.entregaveis.map(function (d) { return linhaEntregavel(s, d); }).join("") + "</ul></div>";
      }).join("") + (projetosDe(s, g.id).length ? "" : '<p class="text-sm text-muted ml-6">Sem projetos ainda.</p>') + "</div></section>";
  }

  // ---------- objetivo (goal) ----------
  function goalNaoEncontrado(c, id) {
    return B.moldura(c, "planejamento", B.cabecalho("Objetivo não encontrado", "") + '<section class="card bg-base-100 border border-base-300 max-w-xl"><div class="card-body gap-3"><p>Não há objetivo com o código ' + e(id || "") + ".</p><div><a class=\"btn btn-primary btn-sm\" data-ir=\"#/planejamento\">Ver o Planejamento</a></div></div></section>");
  }
  function decisoesDo(s, g) { var ps = projetosDe(s, g.id).map(function (p) { return p.id; }); return (s.decisoes || []).filter(function (d) { return ps.indexOf(d.projeto) >= 0; }); }
  function conquistasDo(s, g) { var ps = projetosDe(s, g.id).map(function (p) { return p.id; }); return (s.conquistas || []).filter(function (w) { return ps.indexOf(w.projeto) >= 0; }); }
  function caixaDecisoes(s, g) {
    var l = decisoesDo(s, g);
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-1"><h2 class="text-lg font-semibold">Decisões ligadas</h2>' +
      (l.length ? '<ul class="flex flex-col">' + l.map(function (d) {
        return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft">' + B.chip(d.id) + '<span class="flex-1 min-w-40 ' + (d.situacao === "substituída" ? "text-muted" : "") + '">' + e(d.titulo) + (d.situacao === "substituída" ? " (substituída)" : "") + "</span>" + B.prov(d.prov) + '<span class="text-xs text-muted">' + e(B.data(d.data)) + "</span></li>";
      }).join("") + "</ul>" : '<p class="text-sm text-muted">Nenhuma decisão ligada a este objetivo. Decisões chegam das reuniões processadas.</p>') + "</div></section>";
  }
  function caixaConquistas(s, g) {
    var l = conquistasDo(s, g);
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-1"><h2 class="text-lg font-semibold">Conquistas ligadas</h2>' +
      (l.length ? '<ul class="flex flex-col">' + l.map(function (w) { return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft">' + B.chip(w.id) + '<span class="flex-1">' + e(w.titulo) + '</span><span class="text-xs text-muted">' + e(w.impacto || "") + "</span></li>"; }).join("") + "</ul>" : '<p class="text-sm text-muted">Nenhuma conquista ainda neste objetivo.</p>') + "</div></section>";
  }
  function caixaProjetosGoal(s, g) {
    var ps = projetosDe(s, g.id);
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><div class="flex items-center"><h2 class="text-lg font-semibold flex-1">Projetos e entregáveis</h2><a class="btn btn-ghost btn-xs" data-ir="#/planejamento?novo=projeto&objetivo=' + e(g.id) + '">Novo projeto</a></div>' +
      (ps.length ? ps.map(function (p) { return '<div class="mt-1">' + linhaProjeto(s, p) + '<ul class="ml-2 sm:ml-4">' + p.entregaveis.map(function (d) { return linhaEntregavel(s, d); }).join("") + "</ul></div>"; }).join("") : '<p class="text-sm text-muted">Sem projetos ainda.</p>') + "</div></section>";
  }
  function porQue(s, g) {
    var h = saudeObjetivo(s, g.id);
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><h2 class="text-xs uppercase tracking-wider text-muted">Por quê</h2><p>' + e(g.porque || "Não consta.") + "</p>" +
      '<p class="text-sm flex flex-wrap gap-2 items-center">' + seloSaude(h) + " " + e(h.motivo) + "</p></div></section>";
  }
  function subGoal(s, g) {
    var h = saudeObjetivo(s, g.id);
    return h.nome + " · " + contaObjetivo(s, g.id) + "% calculado · " + declarado(s, g.id) + " · horizonte " + (g.horizonte != null ? g.horizonte + " dias" : "não definido");
  }
  function cfgExport(s, g) { return (s.tf_exportacao || {})[g.id] || { pasta: "Documentos/Forno e Farinha/" + g.id, drive: false, drive_pasta: "", ultima: null, etapas: null }; }
  function etapasHtml(g, cfg) {
    if (!cfg.etapas) return "";
    return '<ul class="steps steps-vertical text-sm" aria-live="polite">' + cfg.etapas.map(function (x) {
      var cls = x.s === "ok" ? "step-success" : x.s === "erro" ? "step-error" : x.s === "espera" ? "step-warning" : "";
      var marca = x.s === "ok" ? "✓" : x.s === "erro" ? "✕" : x.s === "espera" ? "…" : "";
      return '<li class="step ' + cls + '" data-content="' + marca + '"><div class="text-left py-1"><p>' + e(x.t) + "</p>" + (x.det ? '<p class="text-xs text-muted">' + e(x.det) + "</p>" : "") +
        (x.s === "espera" ? '<div class="flex gap-2 mt-1"><button class="btn btn-primary btn-xs" data-acao="tf_drive_aprovar" data-id="' + e(g.id) + '">Aprovar envio</button><button class="btn btn-ghost btn-xs" data-acao="tf_drive_recusar" data-id="' + e(g.id) + '">Recusar</button></div>' : "") +
        (x.s === "erro" ? '<button class="btn btn-xs mt-1" data-acao="tf_exportar" data-id="' + e(g.id) + '">Tentar de novo</button>' : "") + "</div></li>";
    }).join("") + "</ul>";
  }
  function exportar(c, g, opts) {
    opts = opts || {};
    var s = c.estado, cfg = cfgExport(s, g), google = B.ligada("google");
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-3"><h2 class="text-lg font-semibold">Exportar goal</h2>' +
      '<p class="text-sm">Escreve <span class="font-mono">brain-goal.md</span> e <span class="font-mono">brain-goal.html</span> (interativo, abre sem rede, nos dois temas) para quem não usa o Brain.</p>' +
      '<div class="flex flex-col gap-1"><p class="text-xs uppercase tracking-wider text-muted">Pasta local</p><form class="join w-full" data-acao="tf_pasta" data-id="' + e(g.id) + '"><input class="input input-sm join-item flex-1 min-w-0 font-mono" name="pasta" value="' + e(cfg.pasta) + '" aria-label="Pasta local"><button class="btn btn-sm join-item">Trocar</button></form>' +
      '<p class="text-xs text-muted">O Auto-sync atualiza só a pasta local.</p></div>' +
      (google ? '<div class="flex flex-col gap-1"><label class="label text-sm"><input type="checkbox" class="toggle toggle-sm" data-acao="tf_drive" data-id="' + e(g.id) + '"' + (cfg.drive ? " checked" : "") + "> Também na pasta do Google Drive (pelo agente)</label>" +
        (cfg.drive ? '<p class="text-xs text-muted">' + e(cfg.drive_pasta || "pasta a escolher") + ". Sai da sua máquina: cada envio espera sua aprovação. O arquivo é atualizado no lugar, com o mesmo link.</p>" : "") + "</div>" :
        (cfg.drive ? '<p class="text-xs text-muted">O destino no Drive (' + e(cfg.drive_pasta) + ') está guardado e volta quando a extensão Google pelo agente for religada.</p>' : "")) +
      '<p class="text-xs text-muted">Uma nova exportação substitui a anterior; a anterior fica guardada para o Desfazer.</p>' +
      '<div class="flex flex-wrap items-center gap-2"><button class="btn ' + (opts.semPrimaria ? "" : "btn-primary") + ' btn-sm" data-acao="tf_exportar" data-id="' + e(g.id) + '">Exportar agora</button>' +
      '<span class="text-xs text-muted">' + (cfg.ultima != null ? "Última exportação: " + e(B.relativo(cfg.ultima)) : "Nunca exportado") + "</span></div>" + etapasHtml(g, cfg) + "</div></section>";
  }
  function editarGoalInline(c, g) {
    if (c.query.editar !== "1") return "";
    return '<section class="card bg-base-100 border border-primary mb-4"><div class="card-body gap-2"><h2 class="text-lg font-semibold">Editar ' + e(g.id) + "</h2>" + formPortao(c, "#/goal/" + g.id) + "</div></section>";
  }
  function acoesGoal(c, g) {
    return '<a class="btn btn-sm" data-ir="' + e(rota(c, "goal/" + g.id, { editar: "1" })) + '">Editar ' + B.kbd("e") + "</a>" + (B.ligada("reports") ? '<a class="btn btn-ghost btn-sm" data-ir="#/relatorios">Relatório do objetivo</a>' : "");
  }

  // ---------- ações ----------
  function semTarefa(id) { return { aviso: "Tarefa " + id + " não encontrada", tipo: "erro" }; }
  function abertosBloqueios(s, t) { return (t.bloqueada_por || []).filter(function (id) { var b = tarefa(s, id); return b && aberta(b); }); }

  Proto.acao("tf_mover", function (s, d) {
    var t = tarefa(s, d.id); if (!t) return semTarefa(d.id);
    var para = d.coluna; if (!NOME[para] || para === t.coluna) return {};
    if (t.lista !== "minhas") return { aviso: "Só tarefas suas mudam de coluna. Use “Para mim” primeiro.", tipo: "erro" };
    if (para === "feita") return Proto.acoes.tf_concluir(s, d);
    if (t.coluna === "bloqueada" && abertosBloqueios(s, t).length) return { aviso: t.id + " está bloqueada por " + abertosBloqueios(s, t).join(", ") + ", que ainda está aberta. Use “Destravar” na tarefa para seguir mesmo assim.", tipo: "erro" };
    if (para === "bloqueada" && !(t.bloqueada_por || []).length) return { aviso: "Para bloquear, diga o que bloqueia: abra a tarefa, Editar › Bloqueada por.", tipo: "erro" };
    guardar(s, { tipo: "tarefa", id: t.id, antes: copia(t), texto: t.id + " foi para " + NOME[para] });
    var de = t.coluna; t.coluna = para; if (de === "feita") delete t.fechada;
    anotar(s, t.id, (de === "feita" ? "Reabriu e moveu para " : "Moveu para ") + NOME[para]);
    atividade(s, "Moveu " + t.id + " para " + NOME[para], t.titulo);
    return { aviso: t.id + " em " + NOME[para] };
  });
  Proto.acao("tf_concluir", function (s, d) {
    var t = tarefa(s, d.id); if (!t) return semTarefa(d.id);
    var antes = copia(t), r = Proto.acoes.concluir_tarefa(s, d) || {};
    if (r.tipo === "erro") return r;
    guardar(s, { tipo: "tarefa", id: t.id, antes: antes, texto: t.id + " feita" });
    anotar(s, t.id, "Concluiu a tarefa");
    return { aviso: t.id + " feita" };
  });
  Proto.acao("tf_reabrir", function (s, d) {
    var t = tarefa(s, d.id); if (!t) return semTarefa(d.id);
    if (t.coluna !== "feita") return { aviso: t.id + " já está aberta", tipo: "erro" };
    if (t.lista === "minhas") return Proto.acoes.tf_mover(s, { id: t.id, coluna: "a-fazer" });
    guardar(s, { tipo: "tarefa", id: t.id, antes: copia(t), texto: t.id + " reaberta" });
    delete t.coluna; delete t.fechada; anotar(s, t.id, "Reabriu: ainda não foi entregue");
    return { aviso: t.id + " de volta em " + LISTA[t.lista] };
  });
  Proto.acao("tf_desfazer", function (s) {
    var u = (s.tf_desfazer || []).pop(); if (!u) return { aviso: "Nada para desfazer", tipo: "erro" };
    if (u.tipo === "tarefa") { var i = s.tarefas.findIndex(function (x) { return x.id === u.id; }); if (i >= 0) s.tarefas[i] = u.antes; anotar(s, u.id, "Desfez: " + u.texto); }
    if (u.tipo === "criada") { s.tarefas = s.tarefas.filter(function (x) { return x.id !== u.id; }); }
    if (u.tipo === "plano") { s.projetos = u.antes.projetos; s.objetivos = u.antes.objetivos; if (u.antes.estruturais) s.tf_estruturais = u.antes.estruturais; }
    atividade(s, "Desfez: " + u.texto, "voltou ao estado anterior");
    return { aviso: "Desfeito: " + u.texto };
  });
  Proto.acao("tf_ok", function (s) { s.tf_desfazer = []; return {}; });
  Proto.acao("tf_adiar", function (s, d) {
    var t = tarefa(s, d.id); if (!t) return semTarefa(d.id);
    guardar(s, { tipo: "tarefa", id: t.id, antes: copia(t), texto: t.id + " adiada" });
    if (d.depois) { if (t.coluna === "bloqueada" && abertosBloqueios(s, t).length) { s.tf_desfazer.pop(); return { aviso: t.id + " está bloqueada por " + abertosBloqueios(s, t).join(", ") + ". Destrave antes de estacionar.", tipo: "erro" }; } t.coluna = "depois"; anotar(s, t.id, "Estacionou em Depois"); return { aviso: t.id + " estacionada em Depois" }; }
    var n = Number(d.dias) || 1; t.prazo = Math.max(t.prazo == null ? 0 : t.prazo, 0) + n; t.prazo_sugerido = false;
    anotar(s, t.id, "Adiou o prazo", { prazo: t.prazo });
    return { aviso: t.id + " adiada para " + B.data(t.prazo) };
  });
  Proto.acao("tf_descartar", function (s, d) {
    var t = tarefa(s, d.id); if (!t) return semTarefa(d.id);
    var motivo = (d.outro || "").trim() || d.motivo;
    if (!motivo) return { aviso: "Diga por que descartar: o motivo fica no histórico.", tipo: "erro" };
    guardar(s, { tipo: "tarefa", id: t.id, antes: copia(t), texto: t.id + " descartada" });
    t.lista_antes = t.lista; t.lista = "descartada"; t.motivo_descarte = motivo; t.descartada_em = 0;
    anotar(s, t.id, "Descartou: " + motivo); atividade(s, "Descartou " + t.id, motivo);
    return { aviso: t.id + " descartada", ir: "#/tarefas" };
  });
  Proto.acao("tf_restaurar", function (s, d) {
    var t = tarefa(s, d.id); if (!t) return semTarefa(d.id);
    guardar(s, { tipo: "tarefa", id: t.id, antes: copia(t), texto: t.id + " restaurada" });
    t.lista = t.lista_antes || "minhas"; delete t.motivo_descarte; delete t.descartada_em;
    anotar(s, t.id, "Restaurou a tarefa"); return { aviso: t.id + " de volta em " + LISTA[t.lista] };
  });
  Proto.acao("tf_parar", function (s, d) { return Proto.acoes.tf_descartar(s, { id: d.id, motivo: "Parou de observar" }); });
  Proto.acao("tf_destravar", function (s, d) {
    var t = tarefa(s, d.id); if (!t) return semTarefa(d.id);
    if (t.coluna !== "bloqueada") return { aviso: t.id + " não está bloqueada", tipo: "erro" };
    guardar(s, { tipo: "tarefa", id: t.id, antes: copia(t), texto: t.id + " destravada" });
    var era = (t.bloqueada_por || []).join(", "); t.coluna = "a-fazer"; t.bloqueada_por = [];
    anotar(s, t.id, "Destravou (estava bloqueada por " + era + ")");
    var i = (s.revisao || []).findIndex(function (r) { return r.efeito && r.efeito.indexOf(t.id) === 0 && /Bloqueada/.test(r.efeito); });
    if (i >= 0) { var p = s.revisao.splice(i, 1)[0]; atividade(s, p.id + " resolvida pela sua ação", "você destravou " + t.id); }
    atividade(s, "Destravou " + t.id, "estava bloqueada por " + era);
    return { aviso: t.id + " destravada: agora em A fazer" };
  });
  Proto.acao("tf_para_mim", function (s, d) {
    var t = tarefa(s, d.id); if (!t) return semTarefa(d.id);
    guardar(s, { tipo: "tarefa", id: t.id, antes: copia(t), texto: t.id + " passou para Minhas" });
    t.lista = "minhas"; t.coluna = "a-fazer"; t.prioridade = t.prioridade || "normal";
    anotar(s, t.id, "Trouxe para Minhas"); return { aviso: t.id + " agora é sua, em A fazer" };
  });
  Proto.acao("tf_chegou", function (s, d) {
    var t = tarefa(s, d.id); if (!t) return semTarefa(d.id);
    guardar(s, { tipo: "tarefa", id: t.id, antes: copia(t), texto: t.id + " entregue por " + B.pessoa(t.quem) });
    t.coluna = "feita"; t.fechada = 0;
    anotar(s, t.id, "Marcou como entregue por " + B.pessoa(t.quem)); atividade(s, "Recebeu " + t.id, B.pessoa(t.quem) + " entregou");
    var desbloq = (s.tarefas || []).filter(function (x) { return x.coluna === "bloqueada" && (x.bloqueada_por || []).indexOf(t.id) >= 0; }).map(function (x) { return x.id; });
    return { aviso: t.id + " entregue" + (desbloq.length ? ". " + desbloq.join(", ") + " pode ser destravada." : "") };
  });
  Proto.acao("tf_editar", function (s, d) {
    var t = tarefa(s, d.id); if (!t) return semTarefa(d.id);
    var antes = copia(t), mud = [];
    var titulo = (d.titulo || "").trim(); if (!titulo) return { aviso: "Dê um título à tarefa", tipo: "erro" };
    var pz = lerPrazo(d.prazo); if (!pz.ok) return { aviso: "Não entendi o prazo “" + d.prazo + "”. Tente “sex”, “amanhã”, “em 3 dias” ou “18/12”.", tipo: "erro" };
    if (d.esforco != null) { var ef = lerEsforco(d.esforco); if (!ef.ok) return { aviso: "Não entendi o esforço “" + d.esforco + "”. Tente “30 min”, “1h” ou “1h30”.", tipo: "erro" }; if (ef.n !== (t.esforco == null ? null : t.esforco)) { t.esforco = ef.n; mud.push("esforço"); } }
    if (titulo !== t.titulo) { t.titulo = titulo; mud.push("título"); }
    if (pz.n !== (t.prazo == null ? null : t.prazo)) { t.prazo = pz.n; t.prazo_sugerido = false; mud.push("prazo"); }
    if (d.prioridade && d.prioridade !== (t.prioridade || "normal")) { t.prioridade = d.prioridade; mud.push("prioridade"); }
    if ((d.projeto || null) !== (t.projeto || null)) { t.projeto = d.projeto || null; mud.push("projeto"); }
    if ((d.notas || "") !== (extra(s, t, "notas") || "")) { t.notas = d.notas; mud.push("notas"); }
    if (d.bloqueio != null) {
      var era = t.coluna === "bloqueada" ? (t.bloqueada_por || [])[0] || "" : "";
      if (d.bloqueio !== era) {
        if (d.bloqueio) { t.coluna = "bloqueada"; t.bloqueada_por = [d.bloqueio]; } else { t.coluna = "a-fazer"; t.bloqueada_por = []; }
        mud.push("bloqueio");
      }
    }
    if (!mud.length) return { aviso: "Nada mudou", ir: "#/tarefa/" + t.id };
    guardar(s, { tipo: "tarefa", id: t.id, antes: antes, texto: t.id + " editada (" + mud.join(", ") + ")" });
    anotar(s, t.id, "Editou " + mud.join(", "));
    return { aviso: "Salvo: " + mud.join(", "), ir: "#/tarefa/" + t.id };
  });

  function guardarRascunho(s, d, extra2) {
    s.tf_rascunho = Object.assign({ titulo: (d.titulo || "").trim(), lista: d.lista || "minhas", prazo: d.prazo || "", esforco: d.esforco || "", projeto: d.projeto || "", quem: d.quem || "" }, extra2 || {});
  }
  Proto.acao("tf_criar", function (s, d) {
    var r = rascunho(s);
    var titulo = (d.titulo || "").trim();
    if (!titulo) return { aviso: "Dê um título à tarefa", tipo: "erro" };
    var pz = lerPrazo(d.prazo), ef = lerEsforco(d.esforco);
    if (!pz.ok) { guardarRascunho(s, d); return { aviso: "Não entendi o prazo “" + d.prazo + "”. Tente “sex”, “amanhã”, “em 3 dias” ou “18/12”.", tipo: "erro", ir: "#/nova-tarefa" }; }
    if (!ef.ok) { guardarRascunho(s, d); return { aviso: "Não entendi o esforço “" + d.esforco + "”. Tente “30 min”, “1h” ou “1h30”.", tipo: "erro", ir: "#/nova-tarefa" }; }
    if (d.lista === "aguardando" && !d.quem) { guardarRascunho(s, d); return { aviso: "Diga quem te deve esta tarefa", tipo: "erro", ir: "#/nova-tarefa" }; }
    var cs = candidatos(s, titulo, d.outra);
    if (cs.length && !d.outra) { guardarRascunho(s, d, { conferido: true, etapa: r.etapa }); return { aviso: "Parece com " + cs[0].t.id + ". Diga se é a mesma tarefa ou outra.", tipo: "erro", ir: "#/nova-tarefa" }; }
    var id = proxId(s.tarefas || [], "TASK-");
    var t = { id: id, titulo: titulo, lista: d.lista || "minhas", prazo: pz.n, projeto: d.projeto || null, prov: "declarado", fonte: "você" };
    if (t.lista === "minhas") { t.coluna = "a-fazer"; t.esforco = ef.n; t.prioridade = "normal"; }
    if (t.lista === "aguardando") { t.quem = d.quem; t.idade = 0; }
    if (d.outra) t.nao_duplicada_de = d.outra;
    s.tarefas.unshift(t);
    anotar(s, id, "Criou a tarefa"); if (d.outra) anotar(s, id, "Disse que não é a mesma que " + d.outra);
    atividade(s, "Criou " + id, titulo + (d.outra ? " · não é duplicada de " + d.outra : ""));
    guardar(s, { tipo: "criada", id: id, texto: id + " criada" });
    s.tf_rascunho = null;
    return { aviso: id + " criada", ir: "#/tarefa/" + id };
  });
  Proto.acao("tf_passo", function (s, d) {
    var titulo = (d.titulo || "").trim(); if (!titulo) return { aviso: "Dê um título à tarefa", tipo: "erro" };
    var r = rascunho(s), outra = d.outra || "";
    var cs = candidatos(s, titulo, outra);
    s.tf_rascunho = Object.assign({}, r, { titulo: titulo, conferido: true, outra: outra, etapa: cs.length && !outra ? 1 : 2 });
    if (cs.length && !outra) return { aviso: "Parece com " + cs[0].t.id + ". Diga se é a mesma tarefa ou outra.", tipo: "erro" };
    return {};
  });
  Proto.acao("tf_voltar_passo", function (s) { if (s.tf_rascunho) s.tf_rascunho.etapa = 1; return {}; });
  Proto.acao("tf_mesma", function (s, d) {
    s.tf_rascunho = null; atividade(s, "Não criou: era a mesma que " + d.id, "duplicada evitada");
    return { aviso: "Nada criado: abrindo " + d.id, ir: "#/tarefa/" + d.id };
  });
  Proto.acao("tf_limpar", function (s) { s.tf_rascunho = null; return { aviso: "Rascunho descartado" }; });

  function salvarPlano(s, texto) { guardar(s, { tipo: "plano", antes: { projetos: copia(s.projetos || []), objetivos: copia(s.objetivos || []), estruturais: copia(s.tf_estruturais || []) }, texto: texto }); }
  Proto.acao("tf_entregavel", function (s, d) {
    var ent = entregavel(s, d.id); if (!ent) return { aviso: "Entregável " + d.id + " não encontrado", tipo: "erro" };
    if (ent.situacao === "cancelado") return { aviso: d.id + " está cancelado; reabrir um entregável cancelado passa pelo portão.", tipo: "erro" };
    var feito = ent.situacao !== "feito";
    salvarPlano(s, d.id + (feito ? " feito" : " reaberto"));
    ent.situacao = feito ? "feito" : "nao-iniciado"; recalcular(s);
    atividade(s, (feito ? "Marcou feito " : "Reabriu ") + d.id, ent.titulo);
    return { aviso: d.id + (feito ? " feito" : " reaberto") };
  });
  Proto.acao("tf_ligar", function (s, d) {
    var t = tarefa(s, d.id); if (!t) return semTarefa(d.id);
    if (!d.projeto) return { aviso: "Escolha um projeto ou entregável", tipo: "erro" };
    var p = d.projeto.split("|");
    guardar(s, { tipo: "tarefa", id: t.id, antes: copia(t), texto: t.id + " ligada a " + (p[1] || p[0]) });
    t.projeto = p[0]; if (p[1]) t.entregavel = p[1];
    anotar(s, t.id, "Ligou a " + (p[1] || p[0])); atividade(s, "Ligou " + t.id + " a " + (p[1] || p[0]), t.titulo);
    return { aviso: t.id + " ligada a " + (p[1] || p[0]) };
  });
  Proto.acao("tf_estrutural", function (s, d) {
    var titulo = (d.titulo || "").trim(), motivo = (d.motivo || "").trim();
    if (!titulo) return { aviso: "Dê um título", tipo: "erro" };
    if (!motivo) return { aviso: "Mudança estrutural precisa de um motivo: ele fica no histórico do plano.", tipo: "erro" };
    var hz = d.horizonte != null && d.horizonte !== "" ? Number(d.horizonte) : 90;
    if (d.tipo !== "projeto" && (!isFinite(hz) || hz <= 0)) return { aviso: "O horizonte é um número de dias, como 90", tipo: "erro" };
    var id;
    if (d.tipo === "editar") {
      var g = objetivo(s, d.id); if (!g) return { aviso: "Objetivo não encontrado", tipo: "erro" };
      salvarPlano(s, g.id + " editado"); id = g.id; g.titulo = titulo; g.horizonte = hz; if (d.porque != null) g.porque = d.porque;
    } else if (d.tipo === "projeto") {
      if (!objetivo(s, d.objetivo)) return { aviso: "Escolha o objetivo do projeto", tipo: "erro" };
      id = proxId(s.projetos || [], "PROJ-"); salvarPlano(s, id + " criado");
      s.projetos.push({ id: id, titulo: titulo, objetivo: d.objetivo, dono: "voce", pct: 0, entregaveis: [] });
    } else {
      id = proxId(s.objetivos || [], "GOAL-"); salvarPlano(s, id + " criado");
      s.objetivos.push({ id: id, titulo: titulo, horizonte: hz, pct: 0, saude: "em-dia", motivo: "criado agora", porque: d.porque || "" });
    }
    (s.tf_plano_hist = s.tf_plano_hist || []).push({ dia: 0, id: id, o_que: d.tipo === "editar" ? "editado" : "criado", motivo: motivo });
    atividade(s, (d.tipo === "editar" ? "Editou " : "Criou ") + id + " (portão estrutural)", "motivo: " + motivo);
    return { aviso: id + (d.tipo === "editar" ? " atualizado" : " criado"), ir: d.tipo === "objetivo" || d.tipo === "editar" ? "#/goal/" + id : d.voltar || "#/planejamento" };
  });
  Proto.acao("tf_prop_aceitar", function (s, d) {
    var i = (s.tf_estruturais || []).findIndex(function (p) { return p.id === d.id; }); if (i < 0) return {};
    var p = s.tf_estruturais[i], pr = projeto(s, p.projeto); if (!pr) return { aviso: "O projeto " + p.projeto + " não existe mais", tipo: "erro" };
    salvarPlano(s, p.id + " aceita");
    s.tf_estruturais.splice(i, 1); pr.entregaveis.push(copia(p.novo)); recalcular(s);
    atividade(s, "Aceitou " + p.id, p.titulo);
    return { aviso: p.id + " aceita: " + p.novo.id + " entrou no plano" };
  });
  Proto.acao("tf_prop_rejeitar", function (s, d) {
    var i = (s.tf_estruturais || []).findIndex(function (p) { return p.id === d.id; }); if (i < 0) return {};
    salvarPlano(s, d.id + " rejeitada");
    var p = s.tf_estruturais.splice(i, 1)[0]; atividade(s, "Rejeitou " + p.id, p.titulo);
    return { aviso: p.id + " rejeitada" };
  });
  function cfgDe(s, gid) { s.tf_exportacao = s.tf_exportacao || {}; return s.tf_exportacao[gid] = s.tf_exportacao[gid] || { pasta: "Documentos/Forno e Farinha/" + gid, drive: false, drive_pasta: "Forno & Farinha › Objetivos", ultima: null, etapas: null }; }
  Proto.acao("tf_pasta", function (s, d) {
    var p = (d.pasta || "").trim(); if (!p) return { aviso: "Escolha uma pasta para a exportação", tipo: "erro" };
    cfgDe(s, d.id).pasta = p; return { aviso: "Pasta guardada: " + p };
  });
  Proto.acao("tf_drive", function (s, d) { var c = cfgDe(s, d.id); c.drive = !c.drive; return { aviso: c.drive ? "O Drive entra na próxima exportação" : "Só a pasta local" }; });
  Proto.acao("tf_exportar", function (s, d) {
    var g = objetivo(s, d.id); if (!g) return { aviso: "Objetivo não encontrado", tipo: "erro" };
    var c = cfgDe(s, d.id), drive = c.drive && B.ligada("google");
    c.etapas = [{ t: "Calcular o relatório", s: "ok", det: contaObjetivo(s, g.id) + "% calculado, " + projetosDe(s, g.id).length + " projetos" },
      { t: "Escrever na pasta local", s: "ok", det: c.pasta + "/brain-goal.md e brain-goal.html · substituiu a anterior" }];
    if (drive) c.etapas.push({ t: "Enviar ao Drive pelo agente", s: "espera", det: "Sai da sua máquina: espera sua aprovação. Você pode sair desta tela." });
    c.ultima = 0; atividade(s, "Exportou " + g.id, c.pasta + (drive ? " · Drive esperando aprovação" : ""));
    return { aviso: drive ? "Pasta local atualizada; o Drive espera sua aprovação" : "Exportado na pasta local" };
  });
  Proto.acao("tf_drive_aprovar", function (s, d) {
    var c = cfgDe(s, d.id), x = (c.etapas || []).find(function (k) { return k.s === "espera"; }); if (!x) return {};
    x.s = "ok"; x.det = "Atualizado no lugar em " + (c.drive_pasta || "Drive") + ": mesmo arquivo, mesmo link.";
    atividade(s, "Aprovou o envio de " + d.id + " ao Drive", "o agente gravou no lugar");
    return { aviso: "Drive atualizado pelo agente" };
  });
  Proto.acao("tf_drive_recusar", function (s, d) {
    var c = cfgDe(s, d.id), x = (c.etapas || []).find(function (k) { return k.s === "espera"; }); if (!x) return {};
    x.s = "erro"; x.det = "Você recusou o envio. A pasta local continua atualizada; o Drive ficou com a versão anterior.";
    return { aviso: "Envio ao Drive recusado" };
  });

  // ---------- telas ----------
  function paginaTarefas(c, corpo, largura) { return B.moldura(c, "tarefas", cabTarefas() + barraDesfazer(c.estado) + (semTarefas(c) ? vazioTarefas(c) : corpo), { largura: largura || "max-w-7xl" }); }

  Proto.tela("tarefas", {
    titulo: "Tarefas",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Quadro com a faixa de filtros", porque: "Os seis números no topo filtram o quadro; você arrasta o cartão (ou usa ← →) e vê embaixo o que te devem e o que observa.", render: function (c) {
        var s = c.estado, set = conjunto(s, filtroAtual(c));
        return paginaTarefas(c, kpiGrade(c) + avisoFiltro(c) + semNada(c, set) + entregaveisCaixa(set) + (mostra(c, set, "minhas") ? quadro(s, set.minhas) : "") +
          '<div class="grid md:grid-cols-2 gap-4">' + (mostra(c, set, "aguardando") ? aguardandoCaixa(set) : "") + (mostra(c, set, "observando") ? observandoCaixa(set) : "") + "</div>");
      } },
      b: { nome: "Lista em tabela", porque: "Uma linha por tarefa, agrupada por coluna, com a coluna trocada num seletor: mais tarefas por tela para quem revisa tudo de uma vez.", render: function (c) {
        var s = c.estado, set = conjunto(s, filtroAtual(c));
        var corpo = COLUNAS.map(function (k) {
          var l = set.minhas.filter(function (t) { return t.coluna === k[0]; }); if (!l.length) return "";
          return '<tr><th colspan="6" class="text-xs uppercase tracking-wider text-muted bg-base-200">' + e(k[1]) + " · " + l.length + "</th></tr>" + l.map(function (t) { return linhaLista(t, seletorColuna(t)); }).join("");
        }).join("");
        function tabela(titulo, l) {
          if (!l.length) return "";
          return '<h2 class="text-lg font-semibold mt-6 mb-2">' + e(titulo) + '</h2><div class="overflow-x-auto bg-base-100 border border-base-300 rounded-box"><table class="table table-sm"><tbody>' + l.map(function (t) {
            return linhaLista(t, '<span class="flex gap-1 justify-end">' + botoesOutros(t) + (t.lista === "aguardando" ? '<a class="link text-xs self-center" data-ir="#/pessoa/' + e(t.quem) + '">' + e(B.pessoa(t.quem)) + "</a>" : "") + "</span>");
          }).join("") + "</tbody></table></div>";
        }
        return paginaTarefas(c, kpiChips(c) + avisoFiltro(c) + semNada(c, set) + entregaveisCaixa(set) +
          (corpo ? '<h2 class="text-lg font-semibold mb-2">Minhas</h2><div class="overflow-x-auto bg-base-100 border border-base-300 rounded-box"><table class="table table-sm"><thead><tr><th>Código</th><th>Tarefa</th><th>Prazo</th><th>Projeto</th><th>Esforço</th><th>Coluna</th></tr></thead><tbody>' + corpo + "</tbody></table></div>" : "") +
          tabela("Me devem", set.aguardando) + tabela("Observando", set.observando), "max-w-6xl");
      } },
      c: { nome: "Agrupado por projeto", porque: "Cada projeto num cartão com tudo o que é dele, seu ou dos outros: bom para preparar a conversa de um projeto.", render: function (c) {
        var s = c.estado, set = conjunto(s, filtroAtual(c)), todos = set.minhas.concat(set.aguardando, set.observando);
        var grupos = (s.projetos || []).map(function (p) { return { p: p, l: todos.filter(function (t) { return t.projeto === p.id; }) }; }).filter(function (g) { return g.l.length; });
        var sem = todos.filter(function (t) { return !t.projeto; });
        function bloco(cab, l) {
          return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-1">' + cab + '<ul class="flex flex-col">' + l.map(function (t) {
            return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft">' + selo(t) + B.chip(t.id) + '<span class="flex-1 min-w-40">' + linkTarefa(t) + '</span><span class="text-xs">' + prazoHtml(t) + '</span><span class="flex gap-0.5">' + botoesOutros(t) + "</span></li>";
          }).join("") + "</ul></div></section>";
        }
        return paginaTarefas(c, kpiChips(c) + avisoFiltro(c) + semNada(c, set) + entregaveisCaixa(set) + '<div class="grid lg:grid-cols-2 gap-4">' + grupos.map(function (g) {
          var obj = objetivo(s, g.p.objetivo);
          return bloco('<div class="flex flex-wrap items-center gap-2">' + B.chip(g.p.id) + '<h2 class="font-semibold flex-1">' + e(g.p.titulo) + '</h2><span class="text-xs text-muted">' + e(obj ? obj.id : "") + " · " + contaProjeto(g.p).pct + "%</span></div>", g.l);
        }).join("") + (sem.length ? bloco('<div class="flex items-center gap-2"><h2 class="font-semibold flex-1">Fora do plano</h2><a class="link text-xs" data-ir="#/planejamento">ligar no Planejamento</a></div>', sem) : "") + "</div>", "max-w-6xl");
      } },
      d: { nome: "Três listas em abas", porque: "Minhas, Me devem e Observando separadas como no Brain 2; o número da aba já diz o tamanho de cada uma.", render: function (c) {
        var s = c.estado, f = filtroAtual(c), n = numeros(s);
        var lista = c.query.lista || (f === "aguardando" ? "aguardando" : f === "observando" ? "observando" : "minhas");
        var set = conjunto(s, lista === "minhas" ? (["aguardando", "observando"].indexOf(f) >= 0 ? "" : f) : lista);
        var abas = [["minhas", "Minhas", n.abertas], ["aguardando", "Me devem", n.aguardando], ["observando", "Observando", n.observando]];
        var tabs = '<div role="tablist" class="tabs tabs-border mb-4">' + abas.map(function (a) {
          return '<a role="tab" class="tab gap-2' + (a[0] === lista ? " tab-active" : "") + '" aria-selected="' + (a[0] === lista) + '" data-ir="' + e(rota(c, "tarefas", { lista: a[0], filtro: "" })) + '">' + e(a[1]) + ' <span class="badge badge-sm badge-ghost">' + a[2] + "</span></a>";
        }).join("") + "</div>";
        var corpo;
        if (lista === "minhas") {
          var filtros = '<div class="flex flex-wrap gap-1 mb-4">' + [["", "Tudo"], ["atrasadas", "Atrasadas · " + n.atrasadas], ["bloqueadas", "Bloqueadas · " + n.bloqueadas], ["feitas", "Feitas (14 dias) · " + n.feitas]].map(function (x) {
            return '<a class="btn btn-xs ' + (f === x[0] || (!x[0] && ["", "aguardando", "observando", "abertas"].indexOf(f) >= 0) ? "btn-active" : "btn-ghost") + '" data-ir="' + e(rota(c, "tarefas", { lista: "minhas", filtro: x[0] })) + '">' + e(x[1]) + "</a>";
          }).join("") + "</div>";
          var ordem = ["fazendo", "a-fazer", "bloqueada", "depois", "feita"];
          corpo = filtros + entregaveisCaixa(set) + (ordem.map(function (k) {
            var l = set.minhas.filter(function (t) { return t.coluna === k; }); if (!l.length) return "";
            return '<section class="mb-4"><h2 class="text-xs uppercase tracking-wider text-muted mb-1">' + e(k === "feita" ? "Feita (14 dias)" : NOME[k]) + " · " + l.length + '</h2><ul class="bg-base-100 border border-base-300 rounded-box px-3">' + l.map(function (t) {
              return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft first:border-t-0">' + B.chip(t.id) + '<span class="flex-1 min-w-40">' + linkTarefa(t) + "</span>" + (t.projeto ? B.chip(t.projeto) : "") + '<span class="text-xs w-32">' + prazoHtml(t) + '</span><span class="flex gap-0.5">' + botoesMover(t) + "</span></li>";
            }).join("") + "</ul></section>";
          }).join("") || (set.entregaveis.length ? "" : '<p class="text-sm text-muted">Nada aqui.</p>'));
        } else corpo = lista === "aguardando" ? aguardandoCaixa(set) : observandoCaixa(set);
        return paginaTarefas(c, tabs + corpo, "max-w-4xl");
      } },
      e: { nome: "Agenda por prazo", porque: "Ordena tudo por quando vence: o que passou, os próximos três dias, a semana. Os filtros ficam numa coluna fixa à esquerda.", render: function (c) {
        var s = c.estado, set = conjunto(s, filtroAtual(c)), grupos = agendaGrupos(s, set);
        var late = set.entregaveis.length ? set.entregaveis : (filtroAtual(c) ? [] : entregaveisAtrasados(s));
        var corpo = grupos.map(function (g, i) {
          var extras = i === 0 ? late.map(function (x) { return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft"><span class="badge badge-sm badge-ghost">entregável</span>' + B.chip(x.d.id) + '<span class="flex-1 min-w-40">' + e(x.d.titulo) + '</span><span class="text-xs text-error w-32">venceu ' + e(B.relativo(x.d.prazo)) + '</span><a class="btn btn-ghost btn-xs" data-ir="#/goal/' + e(x.p.objetivo) + '">Abrir no plano</a></li>'; }).join("") : "";
          if (!g.itens.length && !extras) return "";
          return '<section class="mb-4"><h2 class="text-xs uppercase tracking-wider ' + (i === 0 ? "text-error" : "text-muted") + ' mb-1">' + e(g.nome) + '</h2><ul class="bg-base-100 border border-base-300 rounded-box px-3">' + extras + g.itens.map(linhaAgenda).join("") + "</ul></section>";
        }).join("");
        return paginaTarefas(c, '<div class="grid lg:grid-cols-[15rem_minmax(0,1fr)] gap-4 items-start"><div class="lg:sticky lg:top-4">' + kpiMenu(c) + "</div><div>" + avisoFiltro(c) + (corpo || semNada(c, set) || '<p class="text-sm text-muted">Nada aqui.</p>') + "</div></div>", "max-w-6xl");
      } }
    }
  });

  // A página de uma tarefa. ?editar=1 e ?descartar=1 abrem o formulário (estado na rota, para sobreviver ao redesenho).
  function paginaTarefa(c, montar) {
    var s = c.estado, id = (c.params || [])[0], t = tarefa(s, id);
    if (vazio(c) || !t) return naoEncontrada(c, id);
    var volta = "#/tarefa/" + t.id;
    return B.moldura(c, "tarefas", '<a class="link text-sm text-muted" data-ir="#/tarefas">← Tarefas</a>' + montar(s, t, volta), { largura: "max-w-6xl" });
  }
  function cabT(c, s, t, sem) { return B.cabecalho(t.id + " · " + t.titulo, subTarefa(s, t), acoesTarefa(c, t, sem)) + barraDesfazer(s) + avisoDescartada(t); }
  function cartaoDescartar(c, t, volta) { return c.query.descartar === "1" && t.lista !== "descartada" ? '<section class="card bg-base-100 border border-error/50 mb-4"><div class="card-body">' + formDescartar(c, t, volta) + "</div></section>" : ""; }
  function painel(html) { return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-4">' + html + "</div></section>"; }

  Proto.tela("tarefa", {
    titulo: "Tarefa",
    rota_exemplo: "tarefa/TASK-0002",
    recomendada: "d",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Ficha em duas colunas", porque: "Campos, bloqueio, notas e a linha do tempo da tarefa à esquerda; de onde veio, foco e o que ela destrava à direita, tudo à vista sem trocar de aba.", render: function (c) {
        return paginaTarefa(c, function (s, t, volta) {
          var esquerda = c.query.editar === "1" ? painel('<h2 class="text-lg font-semibold">Editar</h2>' + formEditar(c, t, volta)) :
            painel(campos(s, t) + bloqueios(s, t) + notas(s, t)) + linhaDoTempo(s, t);
          return cabT(c, s, t) + cartaoDescartar(c, t, volta) + '<div class="grid lg:grid-cols-[minmax(0,1.6fr)_minmax(0,1fr)] gap-4 items-start"><div class="flex flex-col gap-4">' + esquerda + "</div>" +
            '<div class="flex flex-col gap-4">' + proveniencia(s, t) + focoCard(s, t) + desbloqueia(s, t) + "</div></div>";
        });
      } },
      b: { nome: "Abas: Detalhes · Histórico · Fonte · Foco", porque: "Uma coisa de cada vez: a aba Detalhes abre limpa, e o histórico e a fonte ficam a um clique. Editar abre num diálogo.", render: function (c) {
        return paginaTarefa(c, function (s, t, volta) {
          var aba = c.query.aba || "detalhes";
          var abas = [["detalhes", "Detalhes"], ["historico", "Histórico"], ["fonte", "Fonte"]].concat(B.ligada("focus") && t.lista === "minhas" ? [["foco", "Foco"]] : []);
          var tabs = '<div role="tablist" class="tabs tabs-border mb-4">' + abas.map(function (a) { return '<a role="tab" class="tab' + (a[0] === aba ? " tab-active" : "") + '" aria-selected="' + (a[0] === aba) + '" data-ir="' + e(rota(c, "tarefa/" + t.id, { aba: a[0] })) + '">' + e(a[1]) + "</a>"; }).join("") + "</div>";
          var corpo = aba === "historico" ? historico(s, t) : aba === "fonte" ? proveniencia(s, t) : aba === "foco" ? focoCard(s, t) :
            painel(campos(s, t, "grid-cols-2 md:grid-cols-3") + bloqueios(s, t) + notas(s, t)) + '<div class="mt-4">' + desbloqueia(s, t) + "</div>";
          var dlg = c.query.editar === "1" ? dialogo(formEditar(c, t, rota(c, "tarefa/" + t.id, { editar: "" })), { titulo: "Editar " + t.id, voltar: rota(c, "tarefa/" + t.id, { editar: "" }) }) : "";
          return cabT(c, s, t) + cartaoDescartar(c, t, volta) + tabs + '<div class="max-w-3xl">' + corpo + "</div>" + dlg;
        });
      } },
      c: { nome: "Uma coluna com barra de ações embaixo", porque: "Lê de cima para baixo como uma ficha, e as ações ficam presas no rodapé, perto do polegar no celular.", render: function (c) {
        return paginaTarefa(c, function (s, t, volta) {
          var corpo = c.query.editar === "1" ? painel('<h2 class="text-lg font-semibold">Editar</h2>' + formEditar(c, t, volta)) :
            painel(bloqueios(s, t) + campos(s, t, "grid-cols-2 sm:grid-cols-3") + notas(s, t)) + proveniencia(s, t) + focoCard(s, t) + historico(s, t) + desbloqueia(s, t);
          var barra = '<div class="sticky bottom-0 z-10 bg-base-100 border-t border-base-300 -mx-4 px-4 py-3 mt-4 flex flex-wrap gap-2 justify-end">' + acoesTarefa(c, t) + "</div>";
          return '<header class="mb-4"><h1 class="text-xl font-bold">' + e(t.id + " · " + t.titulo) + '</h1><p class="text-sm text-muted mt-1">' + e(subTarefa(s, t)) + "</p></header>" + barraDesfazer(s) + avisoDescartada(t) + cartaoDescartar(c, t, volta) +
            '<div class="flex flex-col gap-4 max-w-3xl">' + corpo + "</div>" + (c.query.editar === "1" ? "" : barra);
        });
      } },
      d: { nome: "O próximo passo primeiro", porque: "A página abre respondendo o que fazer agora (destravar, concluir, cobrar) e conta a história da tarefa numa linha do tempo; os campos ficam num cartão ao lado.", render: function (c) {
        return paginaTarefa(c, function (s, t, volta) {
          var passo;
          if (t.lista === "descartada") passo = '<p>Esta tarefa foi descartada. Restaure se ela voltou a importar.</p><div><button class="btn btn-primary btn-sm" data-acao="tf_restaurar" data-id="' + e(t.id) + '">Restaurar</button></div>';
          else if (t.coluna === "bloqueada") passo = bloqueios(s, t);
          else if (t.coluna === "feita") passo = '<p class="text-success">✓ ' + (t.lista === "aguardando" ? e(B.pessoa(t.quem)) + " entregou " : "Feita ") + e(B.relativo(t.fechada || 0)) + '.</p><div><button class="btn btn-sm" data-acao="tf_reabrir" data-id="' + e(t.id) + '">Reabrir</button></div>';
          else if (t.lista === "aguardando") passo = "<p>" + e(B.pessoa(t.quem)) + " te deve isto; " + e(vence(t.prazo)) + '.</p><div class="flex gap-2"><button class="btn btn-primary btn-sm" data-acao="tf_chegou" data-id="' + e(t.id) + '">Chegou</button><a class="btn btn-sm" data-ir="#/pessoa/' + e(t.quem) + '">Abrir ' + e(B.pessoa(t.quem)) + "</a></div>";
          else if (t.lista === "observando") passo = '<p>Você só observa esta tarefa.</p><div><button class="btn btn-primary btn-sm" data-acao="tf_para_mim" data-id="' + e(t.id) + '">Trazer para Minhas</button></div>';
          else passo = "<p>" + e(NOME[t.coluna] || "") + " · " + prazoHtml(t).replace(/<[^>]+>/g, "") + '.</p><div class="flex gap-2"><button class="btn btn-primary btn-sm" data-acao="tf_concluir" data-id="' + e(t.id) + '">Concluir ' + B.kbd("d") + "</button>" + (t.coluna !== "fazendo" ? '<button class="btn btn-sm" data-acao="tf_mover" data-id="' + e(t.id) + '" data-coluna="fazendo">Começar agora</button>' : "") + "</div>";
          var linha = linhaDoTempo(s, t);
          var lado = c.query.editar === "1" ? painel('<h2 class="text-lg font-semibold">Editar</h2>' + formEditar(c, t, volta)) :
            painel('<div class="flex items-center"><h2 class="text-xs uppercase tracking-wider text-muted flex-1">Campos</h2><a class="btn btn-ghost btn-xs" data-ir="' + e(rota(c, "tarefa/" + t.id, { editar: "1" })) + '">Editar ' + B.kbd("e") + "</a></div>" + campos(s, t, "grid-cols-2") + notas(s, t));
          return cabT(c, s, t, "principal") + cartaoDescartar(c, t, volta) +
            '<section class="card bg-base-100 border border-primary/40 mb-4"><div class="card-body gap-2"><h2 class="text-lg font-semibold">Próximo passo</h2>' + passo + "</div></section>" +
            '<div class="grid lg:grid-cols-[minmax(0,1.4fr)_minmax(0,1fr)] gap-4 items-start"><div class="flex flex-col gap-4">' + linha + "</div><div class=\"flex flex-col gap-4\">" + lado + focoCard(s, t) + desbloqueia(s, t) + "</div></div>";
        });
      } }
    }
  });

  Proto.tela("nova-tarefa", {
    titulo: "Nova tarefa",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Diálogo com todos os campos", porque: "Abre com n sobre o quadro: título, lista, prazo, esforço e projeto numa tela só; a duplicada suspeita aparece logo acima do Criar.", render: function (c) {
        var s = c.estado, r = rascunho(s);
        var form = '<form class="flex flex-col gap-1" data-acao="tf_criar">' + campoTitulo(r) + camposNova(s, r) + avisoDuplicada(s, r) + rodapeNova(r) + "</form>";
        return B.moldura(c, "tarefas", fundoQuadro(c) + dialogo(form), { largura: "max-w-7xl" });
      } },
      b: { nome: "Em dois passos", porque: "Primeiro só o título, que é conferido contra as tarefas abertas na hora; os detalhes vêm depois, quando já se sabe que não é repetida.", render: function (c) {
        var s = c.estado, r = rascunho(s), etapa = r.etapa === 2 && r.titulo ? 2 : 1;
        var passos = '<ul class="steps w-full mb-3 text-xs"><li class="step step-primary">O quê</li><li class="step' + (etapa === 2 ? " step-primary" : "") + '">Detalhes</li></ul>';
        var form = etapa === 1 ?
          '<form class="flex flex-col gap-2" data-acao="tf_passo">' + campoTitulo(r) + '<input type="hidden" name="outra" value="">' + avisoDuplicada(s, r) +
          '<div class="flex gap-2 justify-end border-t border-base-300 pt-3"><a class="btn btn-ghost btn-sm" data-ir="#/tarefas">Cancelar</a><button class="btn btn-primary btn-sm">Continuar</button></div></form>' :
          '<form class="flex flex-col gap-1" data-acao="tf_criar"><p class="text-sm"><span class="text-muted">Título:</span> <b>' + e(r.titulo) + '</b> <button type="button" class="btn btn-ghost btn-xs" data-acao="tf_voltar_passo">mudar</button></p>' +
          '<input type="hidden" name="titulo" value="' + e(r.titulo) + '">' + camposNova(s, r, "pilha").replace('name="outra" value=""', 'name="outra" value="' + e(r.outra || "") + '"') +
          '<div class="flex gap-2 justify-end border-t border-base-300 pt-3"><button type="button" class="btn btn-ghost btn-sm" data-acao="tf_voltar_passo">Voltar</button><button class="btn btn-primary btn-sm">Criar ' + B.kbd("⌘↵") + "</button></div></form>";
        return B.moldura(c, "tarefas", fundoQuadro(c) + dialogo(passos + form, { caixa: "max-w-lg" }), { largura: "max-w-7xl" });
      } },
      c: { nome: "Painel lateral sobre o quadro", porque: "O formulário desliza da direita e o quadro continua visível à esquerda, para você conferir o que já existe enquanto escreve.", render: function (c) {
        var s = c.estado, r = rascunho(s);
        var form = '<form class="flex flex-col gap-1 h-full" data-acao="tf_criar">' + campoTitulo(r) + avisoDuplicada(s, r) + camposNova(s, r, "pilha") + '<div class="mt-auto">' + rodapeNova(r) + "</div></form>";
        return B.moldura(c, "tarefas", fundoQuadro(c) + dialogo(form, { classe: "modal-end", caixa: "h-full max-h-none w-full max-w-md rounded-none" }), { largura: "max-w-7xl" });
      } },
      d: { nome: "Captura rápida no topo", porque: "Sem diálogo: uma linha no alto da página de Tarefas recebe o título e o prazo; o resto abre em “Mais campos” só se precisar.", render: function (c) {
        var s = c.estado, r = rascunho(s);
        var barra = '<form class="card bg-base-100 border border-primary mb-4" data-acao="tf_criar"><div class="card-body gap-2 p-3">' +
          '<div class="flex flex-wrap items-end gap-2"><label class="flex-1 min-w-56"><span class="sr-only">Título</span><input class="input w-full" name="titulo" value="' + e(r.titulo || "") + '" placeholder="Nova tarefa: o que precisa ser feito?" autofocus></label>' +
          '<label class="w-40"><span class="sr-only">Prazo</span><input class="input w-full" name="prazo" value="' + e(r.prazo || "") + '" placeholder="prazo: sex" oninput="TF.previa(this,\'prazo\')"><span class="tf-previa text-xs text-muted">' + e(previa(r.prazo, "prazo")) + "</span></label>" +
          '<button class="btn btn-primary">Criar ' + B.kbd("⌘↵") + '</button><a class="btn btn-ghost" data-ir="#/tarefas">Fechar</a></div>' + avisoDuplicada(s, r) +
          '<details' + (r.projeto || r.esforco ? " open" : "") + '><summary class="text-sm link link-hover cursor-pointer">Mais campos</summary><input type="hidden" name="outra" value="">' +
          '<div class="grid sm:grid-cols-3 gap-x-3">' + fs("Lista", '<select class="select w-full" name="lista">' + [["minhas", "Minhas"], ["aguardando", "Me devem"], ["observando", "Observando"]].map(function (l) { return '<option value="' + l[0] + '"' + ((r.lista || "minhas") === l[0] ? " selected" : "") + ">" + l[1] + "</option>"; }).join("") + "</select>") +
          campoEsforco(r.esforco || "") + fs("Projeto", '<select class="select w-full" name="projeto">' + opcoesProjeto(s, r.projeto) + "</select>") + "</div>" +
          fs("Quem deve (só em Me devem)", '<select class="select w-full sm:w-64" name="quem"><option value="">—</option>' + (s.contatos || []).map(function (p) { return '<option value="' + e(p.id) + '"' + (r.quem === p.id ? " selected" : "") + ">" + e(p.nome) + "</option>"; }).join("") + "</select>") + "</details>" +
          (r.titulo ? '<div><button type="button" class="btn btn-ghost btn-xs" data-acao="tf_limpar">Descartar rascunho</button></div>' : "") + "</div></form>";
        return B.moldura(c, "tarefas", cabTarefas() + barra + (semTarefas(c) ? vazioTarefas(c) : kpiGrade(c) + quadro(s, conjunto(s, "").minhas)), { largura: "max-w-7xl" });
      } }
    }
  });

  function paginaPlano(c, corpo, opts) {
    opts = opts || {};
    var s = c.estado;
    return B.moldura(c, "planejamento", cabPlano(s, semPlano(c)) + barraDesfazer(s) + (opts.inline ? portaoInline(c) : "") + (semPlano(c) ? planoVazio(c) : corpo) + (opts.inline ? "" : portaoDialogo(c)), { largura: opts.largura || "max-w-6xl" });
  }

  // ---------- planejamento, rodada 2: as colunas encadeadas da D com as tarefas de cada entregável ----------
  // Uma tarefa é de um entregável pelo campo "entregavel" (tf_extras, ou o que "Ligar" grava). ?g= objetivo, ?p= projeto,
  // ?e= entregável: trocar o objetivo limpa projeto e entregável; trocar o projeto limpa o entregável.
  function tarefasDe(s, did) { return (s.tarefas || []).filter(function (t) { return t.lista !== "descartada" && extra(s, t, "entregavel") === did; }); }
  function semEntregavel(s, pid) { return (s.tarefas || []).filter(function (t) { return t.lista !== "descartada" && t.projeto === pid && !extra(s, t, "entregavel"); }); }
  function tarefasDoProjeto(s, pid) { return (s.tarefas || []).filter(function (t) { return t.lista !== "descartada" && t.projeto === pid; }); }
  function ordemTarefas(l) {
    return l.slice().sort(function (a, b) {
      var fa = a.coluna === "feita" ? 1 : 0, fb = b.coluna === "feita" ? 1 : 0;
      return fa - fb || (a.prazo == null ? 999 : a.prazo) - (b.prazo == null ? 999 : b.prazo);
    });
  }
  function contagem(l) {
    return { total: l.length, feitas: l.filter(function (t) { return t.coluna === "feita"; }).length, abertas: l.filter(aberta).length,
      atrasadas: l.filter(atrasada).length, bloqueadas: l.filter(function (t) { return t.coluna === "bloqueada"; }).length };
  }
  function pilulaTarefas(l) {
    if (!l.length) return '<span class="badge badge-sm badge-ghost">sem tarefas</span>';
    var n = contagem(l);
    return '<span class="badge badge-sm badge-ghost">' + n.feitas + "/" + n.total + (n.total === 1 ? " tarefa feita" : " tarefas feitas") + "</span>" +
      (n.atrasadas ? '<span class="badge badge-sm badge-soft badge-error">' + n.atrasadas + (n.atrasadas === 1 ? " atrasada" : " atrasadas") + "</span>" : "") +
      (n.bloqueadas ? '<span class="badge badge-sm badge-soft badge-warning">' + n.bloqueadas + (n.bloqueadas === 1 ? " bloqueada" : " bloqueadas") + "</span>" : "");
  }
  function acaoRapida(t) {
    if (t.coluna === "feita") return "";
    if (t.lista === "aguardando") return '<button class="btn btn-ghost btn-xs" data-acao="tf_chegou" data-id="' + e(t.id) + '">Chegou</button>';
    if (t.lista === "observando") return '<button class="btn btn-ghost btn-xs" data-acao="tf_para_mim" data-id="' + e(t.id) + '">Para mim</button>';
    if (t.coluna === "bloqueada") return '<a class="btn btn-ghost btn-xs" data-ir="#/tarefa/' + e(t.id) + '">Ver bloqueio</a>';
    return '<button class="btn btn-ghost btn-xs" data-acao="tf_concluir" data-id="' + e(t.id) + '" aria-label="Concluir ' + e(t.id) + '">✓ Concluir</button>';
  }
  function linhaTarefaPlano(s, t, opts) {
    opts = opts || {};
    var ent = opts.comEntregavel ? extra(s, t, "entregavel") : null;
    return '<li class="flex flex-wrap items-center gap-x-2 gap-y-1 py-2 border-t border-line-soft' + (t.coluna === "feita" ? " opacity-70" : "") + '">' + B.chip(t.id) +
      '<span class="flex-1 min-w-32">' + linkTarefa(t) + "</span>" + selo(t) + (ent ? B.chip(ent) : "") + '<span class="text-xs">' + prazoHtml(t) + "</span>" + acaoRapida(t) + "</li>";
  }
  function listaTarefasPlano(s, l, opts) { return '<ul class="flex flex-col">' + ordemTarefas(l).map(function (t) { return linhaTarefaPlano(s, t, opts); }).join("") + "</ul>"; }
  // Tarefas abertas sem entregável (fora do plano ou do mesmo projeto): dá para ligar uma delas aqui mesmo (usa a ação "Ligar" do Fora do plano).
  function livres(s) { return (s.tarefas || []).filter(function (t) { return aberta(t) && ["minhas", "aguardando", "observando"].indexOf(t.lista) >= 0 && !extra(s, t, "entregavel"); }); }
  // opts.nomeCompleto (só a F, pedido do dono): o entregável aparece como "título · código", não só o código.
  function formLigarAqui(s, p, dl, opts) {
    var l = livres(s).filter(function (t) { return !t.projeto || t.projeto === p.id; }); if (!l.length || dl.situacao === "cancelado") return "";
    var alvo = opts && opts.nomeCompleto ? dl.titulo + " · " + dl.id : dl.id;
    return '<form class="join w-full mt-2" data-acao="tf_ligar"><input type="hidden" name="projeto" value="' + e(p.id + "|" + dl.id) + '">' +
      '<select class="select select-sm join-item flex-1 min-w-0" name="id" required aria-label="Ligar uma tarefa a ' + e(alvo) + '"><option value="">Ligar uma tarefa a ' + e(alvo) + "…</option>" +
      l.map(function (t) { return '<option value="' + e(t.id) + '">' + e(t.id + " · " + t.titulo) + "</option>"; }).join("") + '</select><button class="btn btn-sm join-item">Ligar</button></form>';
  }
  function tarefasDoEntregavel(s, p, dl, opts) {
    var l = tarefasDe(s, dl.id);
    return (l.length ? listaTarefasPlano(s, l) : '<p class="text-sm text-muted py-2">' + (dl.situacao === "cancelado" ? "Entregável cancelado: nenhuma tarefa." : "Nenhuma tarefa neste entregável ainda.") + "</p>") +
      formLigarAqui(s, p, dl, opts) + (dl.situacao === "cancelado" ? "" : '<a class="link text-xs mt-1 inline-block" data-ir="#/nova-tarefa">Nova tarefa</a>');
  }
  function arquivosResumo(s, dl) {
    var n = arquivosDe(s, dl).length; if (!n) return "";
    return '<details class="mt-2"><summary class="text-xs link link-hover cursor-pointer">' + n + " arquivo" + (n > 1 ? "s" : "") + " deste entregável</summary>" + listaArquivos(s, dl) + "</details>";
  }
  function soltasDoProjeto(s, p) {
    var l = semEntregavel(s, p.id); if (!l.length) return "";
    return '<div class="px-3 pb-3"><p class="text-xs uppercase tracking-wider text-muted mt-2">Do projeto, sem entregável · ' + l.length + "</p>" + listaTarefasPlano(s, l) + "</div>";
  }
  function selecaoPlano(c, semPadrao) {
    var s = c.estado, q = c.query, gs = s.objetivos || [];
    var g = objetivo(s, q.g) || gs[0] || null, ps = g ? projetosDe(s, g.id) : [];
    var p = ps.find(function (x) { return x.id === q.p; }) || ps[0] || null, ds = p ? p.entregaveis : [];
    var dl = ds.find(function (x) { return x.id === q.e; }) || null;
    if (!dl && !semPadrao) dl = ds.find(function (x) { return x.situacao !== "cancelado" && tarefasDe(s, x.id).some(aberta); }) || ds.find(function (x) { return x.situacao !== "cancelado"; }) || ds[0] || null;
    return { s: s, gs: gs, g: g, ps: ps, p: p, ds: ds, dl: dl };
  }
  function rp(c, mud) { return rota(c, "planejamento", Object.assign({ novo: "", objetivo: "" }, mud)); }
  function colPlano(titulo, html, acao, cls) {
    return '<section class="bg-base-100 border border-base-300 rounded-box flex flex-col min-w-0 ' + (cls || "") + '"><div class="flex flex-wrap items-center gap-1 px-3 py-2 border-b border-base-300"><h2 class="text-xs uppercase tracking-wider text-muted flex-1 min-w-0">' + e(titulo) + "</h2>" + (acao || "") + "</div>" + html + "</section>";
  }
  function menuObjetivos(c, x) {
    var s = x.s;
    return '<ul class="menu w-full">' + x.gs.map(function (g) {
      var h = saudeObjetivo(s, g.id);
      return '<li><a class="' + (x.g && g.id === x.g.id ? "menu-active" : "") + '" data-ir="' + e(rp(c, { g: g.id, p: "", e: "", nivel: x.comNivel ? "projetos" : "" })) + '">' + anel(contaObjetivo(s, g.id), h.k, "2rem") +
        '<span class="flex-1 min-w-0"><span class="block truncate">' + e(g.titulo) + '</span><span class="text-xs text-muted">' + e(h.nome) + "</span></span></a></li>";
    }).join("") + "</ul>";
  }
  function menuProjetos(c, x) {
    var s = x.s;
    if (!x.ps.length) return '<p class="p-3 text-sm text-muted">Sem projetos.</p>';
    return '<ul class="menu w-full">' + x.ps.map(function (p) {
      var ab = tarefasDoProjeto(s, p.id).filter(aberta).length;
      return '<li><a class="' + (x.p && p.id === x.p.id ? "menu-active" : "") + '" data-ir="' + e(rp(c, { g: x.g.id, p: p.id, e: "", nivel: x.comNivel ? "entregaveis" : "" })) + '"><span class="flex-1 min-w-0"><span class="block truncate">' + e(p.titulo) + '</span><span class="text-xs text-muted">' +
        e(p.id) + " · " + contaProjeto(p).pct + "% · " + e(B.pessoa(p.dono)) + " · " + ab + (ab === 1 ? " tarefa aberta" : " tarefas abertas") + "</span></span></a></li>";
    }).join("") + "</ul>";
  }
  // Um entregável que se escolhe com um clique (abre as tarefas dele): ícone, título, prazo e a contagem de tarefas.
  function menuEntregaveis(c, x, opts) {
    opts = opts || {};
    var s = x.s;
    if (!x.p) return '<p class="p-3 text-sm text-muted">Escolha um projeto.</p>';
    if (!x.ds.length) return '<p class="p-3 text-sm text-muted">Sem entregáveis.</p>';
    return '<ul class="menu w-full">' + (opts.todos ? '<li><a class="' + (!x.dl ? "menu-active" : "") + '" data-ir="' + e(rp(c, { g: x.g.id, p: x.p.id, e: "" })) + '"><span class="flex-1">Todo o projeto</span>' + pilulaTarefas(tarefasDoProjeto(s, x.p.id)) + "</a></li>" : "") +
      x.ds.map(function (dl) {
        return '<li><a class="items-start ' + (x.dl && dl.id === x.dl.id ? "menu-active" : "") + '" data-ir="' + e(rp(c, { g: x.g.id, p: x.p.id, e: dl.id, nivel: x.comNivel ? "tarefas" : "" })) + '">' + iconeEntregavel(dl) +
          '<span class="flex-1 min-w-0 flex flex-col gap-1"><span class="' + (dl.situacao === "cancelado" ? "line-through text-muted" : "") + '">' + e(dl.titulo) + '</span><span class="flex flex-wrap items-center gap-1">' + prazoEntregavel(dl) + pilulaTarefas(tarefasDe(s, dl.id)) + "</span></span></a></li>";
      }).join("") + "</ul>";
  }
  function cabEntregavel(x) {
    var dl = x.dl, p = x.p;
    return '<div class="flex flex-wrap items-center gap-2">' + iconeEntregavel(dl) + B.chip(dl.id) + '<span class="font-semibold flex-1 min-w-40 ' + (dl.situacao === "cancelado" ? "line-through text-muted" : "") + '">' + e(dl.titulo) + "</span>" + botaoEntregavel(dl) + "</div>" +
      '<p class="text-xs text-muted flex flex-wrap items-center gap-1">' + prazoEntregavel(dl) + " · peso " + (dl.peso || 1) + " · " + e(p.id + " " + p.titulo) + " › " + e(p.objetivo) + "</p>";
  }
  function rodapePlano(s) { return '<div class="grid lg:grid-cols-3 gap-4 items-start">' + caixaForaDoPlano(s) + caixaPropostas(s) + caixaOportunidades(s) + "</div>"; }
  function acoesColProjetos(x) { return x.g ? '<a class="btn btn-ghost btn-xs" data-ir="#/planejamento?novo=projeto&objetivo=' + e(x.g.id) + '">Novo</a>' : ""; }
  function acoesColEntregaveis(x) { return x.g ? '<a class="btn btn-ghost btn-xs" data-ir="#/goal/' + e(x.g.id) + '">Abrir objetivo</a>' : ""; }
  var QUADRO_PLANO = [["A fazer / Depois", function (t) { return t.lista === "minhas" && (t.coluna === "a-fazer" || t.coluna === "depois"); }], ["Fazendo", function (t) { return t.lista === "minhas" && t.coluna === "fazendo"; }],
    ["Bloqueada", function (t) { return t.lista === "minhas" && t.coluna === "bloqueada"; }], ["De outros", function (t) { return t.lista !== "minhas" && aberta(t); }], ["Feita", function (t) { return t.coluna === "feita"; }]];
  function cartaoPlano(s, t, comEntregavel) {
    var ent = comEntregavel ? extra(s, t, "entregavel") : null;
    return '<div class="card card-sm bg-base-100 border border-base-300' + (t.coluna === "feita" ? " opacity-70" : "") + '"><div class="card-body gap-1 p-3"><div class="flex flex-wrap items-center gap-1">' + B.chip(t.id) + (ent ? B.chip(ent) : "") + "</div>" +
      linkTarefa(t, "font-medium link link-hover leading-snug") + '<p class="text-xs">' + prazoHtml(t) + (t.lista === "aguardando" ? ' <span class="text-muted">· ' + e(B.pessoa(t.quem)) + "</span>" : "") + "</p>" +
      (acaoRapida(t) ? '<div class="flex justify-end">' + acaoRapida(t) + "</div>" : "") + "</div></div>";
  }

  // Rodada 2 (2026-12-15): o dono escolheu a D e pediu "adicionar também as tasks relacionadas aos entregáveis".
  // As versões f–j são variações da D com as tarefas de cada entregável; a–e ficam para "Ver rodadas anteriores".
  Proto.tela("planejamento", {
    titulo: "Planejamento",
    recomendada: "f",
    rodada: 2,
    rodada_atual: ["f", "g", "h", "i", "j"],
    alternativas: {
      a: { nome: "Árvore com coluna lateral", porque: "Objetivo › projeto › entregável numa árvore só, com o calculado ao lado do declarado; à direita, o que está fora do plano e o que o agente propõe mudar.", render: function (c) {
        var s = c.estado;
        return paginaPlano(c, '<div class="grid lg:grid-cols-[minmax(0,1.7fr)_minmax(0,1fr)] gap-4 items-start"><div class="flex flex-col gap-4">' + (s.objetivos || []).map(function (g) { return arvoreObjetivo(s, g); }).join("") + "</div>" +
          '<div class="flex flex-col gap-4">' + caixaForaDoPlano(s) + caixaPropostas(s) + caixaOportunidades(s) + "</div></div>");
      } },
      b: { nome: "Cartões por objetivo", porque: "Cada objetivo é um cartão com o anel grande e os projetos em barras; a proposta do agente vem no topo e o fora do plano fecha a página.", render: function (c) {
        var s = c.estado;
        var cards = (s.objetivos || []).map(function (g) {
          var h = saudeObjetivo(s, g.id), pct = contaObjetivo(s, g.id);
          return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-3"><div class="flex items-center gap-3">' + anel(pct, h.k, "4rem") + '<div class="min-w-0"><a class="font-semibold link link-hover cursor-pointer" data-ir="#/goal/' + e(g.id) + '">' + e(g.titulo) + '</a><p class="text-xs text-muted">' + B.chip(g.id) + " " + seloSaude(h) + "</p></div></div>" +
            '<p class="text-xs text-muted">' + e(h.motivo) + " · " + e(declarado(s, g.id)) + "</p>" +
            projetosDe(s, g.id).map(function (p) {
              return '<details class="border-t border-line-soft pt-2"><summary class="cursor-pointer list-none">' + linhaProjeto(s, p) + '</summary><ul class="mt-1">' + p.entregaveis.map(function (d) { return linhaEntregavel(s, d); }).join("") + "</ul></details>";
            }).join("") + '<a class="btn btn-ghost btn-xs self-start" data-ir="#/planejamento?novo=projeto&objetivo=' + e(g.id) + '">Novo projeto</a></div></section>';
        }).join("");
        return paginaPlano(c, '<div class="flex flex-col gap-4">' + caixaPropostas(s) + '<div class="grid md:grid-cols-2 xl:grid-cols-3 gap-4 items-start">' + cards + "</div>" + '<div class="grid md:grid-cols-2 gap-4 items-start">' + caixaForaDoPlano(s) + caixaOportunidades(s) + "</div></div>", { inline: true, largura: "max-w-7xl" });
      } },
      c: { nome: "Entregáveis por prazo", porque: "O plano visto pelo calendário: o que venceu, os próximos 30 dias e o que vem depois, cada entregável com o caminho até o objetivo.", render: function (c) {
        var s = c.estado, todos = [];
        (s.projetos || []).forEach(function (p) { p.entregaveis.forEach(function (d) { todos.push({ d: d, p: p }); }); });
        var grupos = [["Atrasados", function (x) { return atrasado(x.d); }], ["Próximos 30 dias", function (x) { return !atrasado(x.d) && x.d.situacao === "nao-iniciado" && x.d.prazo != null && x.d.prazo <= 30; }],
          ["Mais adiante", function (x) { return x.d.situacao === "nao-iniciado" && x.d.prazo > 30; }], ["Sem prazo", function (x) { return x.d.situacao === "nao-iniciado" && x.d.prazo == null; }], ["Feitos e cancelados", function (x) { return x.d.situacao !== "nao-iniciado"; }]];
        var resumo = '<div class="grid sm:grid-cols-3 gap-2 mb-4">' + (s.objetivos || []).map(function (g) {
          var h = saudeObjetivo(s, g.id);
          return '<a class="card bg-base-100 border border-base-300 p-3 flex-row items-center gap-3 cursor-pointer hover:bg-base-200" data-ir="#/goal/' + e(g.id) + '">' + anel(contaObjetivo(s, g.id), h.k) + '<span class="min-w-0"><span class="block text-sm font-medium truncate">' + e(g.titulo) + '</span><span class="text-xs text-muted">' + e(h.nome) + " · " + e(declarado(s, g.id)) + "</span></span></a>";
        }).join("") + "</div>";
        var corpo = grupos.map(function (gr, i) {
          var l = todos.filter(gr[1]).sort(function (a, b) { return (a.d.prazo == null ? 999 : a.d.prazo) - (b.d.prazo == null ? 999 : b.d.prazo); }); if (!l.length) return "";
          return '<section class="mb-4"><h2 class="text-xs uppercase tracking-wider ' + (i === 0 ? "text-error" : "text-muted") + ' mb-1">' + e(gr[0]) + " · " + l.length + '</h2><ul class="bg-base-100 border border-base-300 rounded-box px-3">' + l.map(function (x) {
            return linhaEntregavel(s, x.d).replace("</span>" + prazoEntregavel(x.d), ' <span class="text-xs text-muted">· ' + e(x.p.id + " › " + x.p.objetivo) + "</span></span>" + prazoEntregavel(x.d));
          }).join("") + "</ul></section>";
        }).join("");
        return paginaPlano(c, resumo + '<div class="grid lg:grid-cols-[minmax(0,1.7fr)_minmax(0,1fr)] gap-4 items-start"><div>' + corpo + '</div><div class="flex flex-col gap-4">' + caixaPropostas(s) + caixaForaDoPlano(s) + caixaOportunidades(s) + "</div></div>");
      } },
      d: { nome: "Colunas encadeadas", porque: "Escolha um objetivo, depois um projeto: cada clique abre a próxima coluna, como no Finder. Bom para mexer num ramo sem ver os outros.", render: function (c) {
        var s = c.estado, gs = s.objetivos || [], gid = c.query.g && objetivo(s, c.query.g) ? c.query.g : (gs[0] || {}).id;
        var ps = projetosDe(s, gid), pid = c.query.p && ps.some(function (p) { return p.id === c.query.p; }) ? c.query.p : (ps[0] || {}).id, p = projeto(s, pid);
        function col(titulo, html, acao) { return '<section class="bg-base-100 border border-base-300 rounded-box flex flex-col min-w-0"><div class="flex items-center px-3 py-2 border-b border-base-300"><h2 class="text-xs uppercase tracking-wider text-muted flex-1">' + e(titulo) + "</h2>" + (acao || "") + "</div>" + html + "</section>"; }
        var c1 = '<ul class="menu w-full">' + gs.map(function (g) { var h = saudeObjetivo(s, g.id); return '<li><a class="' + (g.id === gid ? "menu-active" : "") + '" data-ir="' + e(rota(c, "planejamento", { g: g.id, p: "" })) + '">' + anel(contaObjetivo(s, g.id), h.k, "2rem") + '<span class="flex-1 min-w-0"><span class="block truncate">' + e(g.titulo) + '</span><span class="text-xs text-muted">' + e(h.nome) + "</span></span></a></li>"; }).join("") + "</ul>";
        var c2 = ps.length ? '<ul class="menu w-full">' + ps.map(function (x) { return '<li><a class="' + (x.id === pid ? "menu-active" : "") + '" data-ir="' + e(rota(c, "planejamento", { g: gid, p: x.id })) + '"><span class="flex-1 min-w-0"><span class="block truncate">' + e(x.titulo) + '</span><span class="text-xs text-muted">' + e(x.id) + " · " + contaProjeto(x).pct + "% · " + e(B.pessoa(x.dono)) + "</span></span></a></li>"; }).join("") + "</ul>" : '<p class="p-3 text-sm text-muted">Sem projetos.</p>';
        var c3 = p ? '<ul class="px-3">' + p.entregaveis.map(function (d) { return linhaEntregavel(s, d); }).join("") + "</ul>" + (p.entregaveis.length ? "" : '<p class="p-3 text-sm text-muted">Sem entregáveis.</p>') : '<p class="p-3 text-sm text-muted">Escolha um projeto.</p>';
        return paginaPlano(c, '<div class="grid md:grid-cols-[16rem_16rem_minmax(0,1fr)] gap-3 mb-4">' + col("Objetivos", c1) +
          col("Projetos", c2, gid ? '<a class="btn btn-ghost btn-xs" data-ir="#/planejamento?novo=projeto&objetivo=' + e(gid) + '">Novo</a>' : "") + col(p ? "Entregáveis de " + p.id : "Entregáveis", c3, gid ? '<a class="btn btn-ghost btn-xs" data-ir="#/goal/' + e(gid) + '">Abrir objetivo</a>' : "") + "</div>" +
          '<div class="grid md:grid-cols-3 gap-4 items-start">' + caixaForaDoPlano(s) + caixaPropostas(s) + caixaOportunidades(s) + "</div>", { inline: true, largura: "max-w-7xl" });
      } },
      e: { nome: "Tabela única", porque: "Uma tabela recuada com calculado, declarado, saúde, prazo, arquivos e dono em colunas: o plano inteiro numa leitura densa.", render: function (c) {
        var s = c.estado, linhas = "";
        (s.objetivos || []).forEach(function (g) {
          var h = saudeObjetivo(s, g.id);
          linhas += '<tr class="bg-base-200"><td>' + B.chip(g.id) + ' <a class="font-semibold link link-hover cursor-pointer" data-ir="#/goal/' + e(g.id) + '">' + e(g.titulo) + "</a></td><td>" + contaObjetivo(s, g.id) + "%</td><td>" + e(((s.tf_declarado || {})[g.id] != null ? s.tf_declarado[g.id] + "%" : "—")) + "</td><td>" + seloSaude(h) + '</td><td class="text-xs text-muted">' + (g.horizonte != null ? e(g.horizonte + " dias") : "") + "</td><td></td><td></td><td></td></tr>";
          projetosDe(s, g.id).forEach(function (p) {
            linhas += '<tr><td class="pl-6">' + B.chip(p.id) + " " + e(p.titulo) + "</td><td>" + contaProjeto(p).pct + "%</td><td></td><td></td><td></td><td></td><td>" + e(B.pessoa(p.dono)) + "</td><td></td></tr>";
            p.entregaveis.forEach(function (d) {
              var n = arquivosDe(s, d).length;
              linhas += '<tr><td class="pl-12"><span class="mr-1">' + iconeEntregavel(d) + "</span>" + B.chip(d.id) + ' <span class="' + (d.situacao === "cancelado" ? "line-through text-muted" : "") + '">' + e(d.titulo) + '</span></td><td class="text-xs text-muted">peso ' + (d.peso || 1) + "</td><td></td><td></td><td>" + prazoEntregavel(d) + "</td><td>" +
                (n ? '<a class="link text-xs" data-ir="#/leitor/' + e(((s.tf_arquivos || {})[d.id] || [])[0]) + '">' + n + " arquivo" + (n > 1 ? "s" : "") + "</a>" : '<span class="text-xs text-muted">—</span>') + "</td><td></td><td>" + botaoEntregavel(d) + "</td></tr>";
            });
          });
        });
        return paginaPlano(c, '<div class="overflow-x-auto bg-base-100 border border-base-300 rounded-box mb-4"><table class="table table-sm"><thead><tr><th>Item</th><th>Calculado</th><th>Declarado</th><th>Saúde</th><th>Prazo</th><th>Arquivos</th><th>Dono</th><th></th></tr></thead><tbody>' + linhas + "</tbody></table></div>" +
          '<div class="grid md:grid-cols-3 gap-4 items-start">' + caixaForaDoPlano(s) + caixaPropostas(s) + caixaOportunidades(s) + "</div>", { largura: "max-w-7xl" });
      } },
      // Escolhida pelo dono (2026-12-15): "Tarefas de PROJ-1.3 vira 'Entregável + código'": a quarta coluna e o "Ligar
      // uma tarefa a …" dizem o título do entregável e o código (ex.: "Reforma da galeria · PROJ-1.3").
      f: { nome: "Quatro colunas, até as tarefas", porque: "A D com mais um passo: escolha o entregável e a quarta coluna mostra as tarefas dele, com concluir e ligar tarefa ali mesmo.", render: function (c) {
        var x = selecaoPlano(c), s = x.s;
        var c4 = x.dl ? '<div class="px-3 py-2 flex flex-col gap-1 border-b border-line-soft">' + cabEntregavel(x) + "</div>" + '<div class="px-3 pb-3">' + tarefasDoEntregavel(s, x.p, x.dl, { nomeCompleto: true }) + arquivosResumo(s, x.dl) + "</div>" :
          '<p class="p-3 text-sm text-muted">Escolha um entregável para ver as tarefas dele.</p>';
        return paginaPlano(c, '<div class="grid lg:grid-cols-[13rem_13rem_minmax(0,1fr)] xl:grid-cols-[13rem_13rem_minmax(0,1fr)_minmax(0,1.2fr)] gap-3 mb-4 items-start">' +
          colPlano("Objetivos", menuObjetivos(c, x)) + colPlano("Projetos", menuProjetos(c, x), acoesColProjetos(x)) +
          colPlano(x.p ? "Entregáveis de " + x.p.id : "Entregáveis", menuEntregaveis(c, x) + (x.p ? soltasDoProjeto(s, x.p) : ""), acoesColEntregaveis(x)) +
          colPlano(x.dl ? x.dl.titulo + " · " + x.dl.id : "Tarefas", c4, "", "lg:col-span-3 xl:col-span-1") + "</div>" + rodapePlano(s), { inline: true, largura: "max-w-7xl" });
      } },
      g: { nome: "Tarefas dentro do entregável", porque: "Três colunas como na D, e cada entregável abre no lugar mostrando as tarefas dele; a contagem (feitas, atrasadas, bloqueadas) aparece mesmo fechado.", render: function (c) {
        var x = selecaoPlano(c), s = x.s, todos = c.query.abrir === "todos";
        var c3 = !x.p ? '<p class="p-3 text-sm text-muted">Escolha um projeto.</p>' : !x.ds.length ? '<p class="p-3 text-sm text-muted">Sem entregáveis.</p>' :
          '<div class="flex flex-col">' + x.ds.map(function (dl) {
            var aberto = todos || (x.dl && x.dl.id === dl.id);
            return '<details class="border-t border-line-soft first:border-t-0 px-3 py-2"' + (aberto ? " open" : "") + '><summary class="cursor-pointer flex flex-wrap items-center gap-2">' + iconeEntregavel(dl) + B.chip(dl.id) +
              '<span class="flex-1 min-w-40 ' + (dl.situacao === "cancelado" ? "line-through text-muted" : "") + '">' + e(dl.titulo) + "</span>" + prazoEntregavel(dl) + '<span class="flex flex-wrap gap-1">' + pilulaTarefas(tarefasDe(s, dl.id)) + "</span></summary>" +
              '<div class="ml-2 lg:ml-6 mt-1">' + (dl.situacao === "cancelado" ? "" : '<div class="flex flex-wrap items-center gap-2"><span class="text-xs text-muted flex-1">peso ' + (dl.peso || 1) + "</span>" + botaoEntregavel(dl) + "</div>") +
              tarefasDoEntregavel(s, x.p, dl) + arquivosResumo(s, dl) + "</div></details>";
          }).join("") + "</div>" + soltasDoProjeto(s, x.p);
        var alternar = x.p && x.ds.length ? '<a class="btn btn-ghost btn-xs" data-ir="' + e(rp(c, { g: x.g.id, p: x.p.id, abrir: todos ? "" : "todos" })) + '">' + (todos ? "Fechar todos" : "Abrir todos") + "</a>" : "";
        return paginaPlano(c, '<div class="grid lg:grid-cols-[13rem_13rem_minmax(0,1fr)] gap-3 mb-4 items-start">' + colPlano("Objetivos", menuObjetivos(c, x)) +
          colPlano("Projetos", menuProjetos(c, x), acoesColProjetos(x)) + colPlano(x.p ? "Entregáveis e tarefas de " + x.p.id : "Entregáveis e tarefas", c3, alternar + acoesColEntregaveis(x)) + "</div>" + rodapePlano(s), { inline: true, largura: "max-w-7xl" });
      } },
      h: { nome: "Gaveta do entregável", porque: "As colunas da D ficam como estão, com a contagem de tarefas em cada entregável; um clique abre uma gaveta à direita com as tarefas, os arquivos e o Marcar feito.", render: function (c) {
        var x = selecaoPlano(c, true), s = x.s;
        var gaveta = "";
        if (x.dl) {
          var l = tarefasDe(s, x.dl.id), n = contagem(l);
          var grupos = [["Minhas abertas", l.filter(function (t) { return t.lista === "minhas" && aberta(t); })], ["Me devem e observando", l.filter(function (t) { return t.lista !== "minhas" && aberta(t); })], ["Feitas", l.filter(function (t) { return t.coluna === "feita"; })]];
          var corpo = '<div class="flex flex-col gap-1 mb-3">' + cabEntregavel(x) + "</div>" +
            '<div class="stats stats-horizontal bg-base-200 w-full mb-3"><div class="stat p-3"><div class="stat-title">Abertas</div><div class="stat-value text-xl">' + n.abertas + '</div></div><div class="stat p-3"><div class="stat-title">Atrasadas</div><div class="stat-value text-xl ' + (n.atrasadas ? "text-error" : "") + '">' + n.atrasadas + '</div></div><div class="stat p-3"><div class="stat-title">Feitas</div><div class="stat-value text-xl">' + n.feitas + "</div></div></div>" +
            (l.length ? grupos.map(function (gr) { return gr[1].length ? '<p class="text-xs uppercase tracking-wider text-muted mt-2">' + e(gr[0]) + " · " + gr[1].length + "</p>" + listaTarefasPlano(s, gr[1]) : ""; }).join("") :
              '<p class="text-sm text-muted">' + (x.dl.situacao === "cancelado" ? "Entregável cancelado: nenhuma tarefa." : "Nenhuma tarefa neste entregável ainda.") + "</p>") +
            formLigarAqui(s, x.p, x.dl) + (x.dl.situacao === "cancelado" ? "" : '<a class="link text-xs mt-2 inline-block" data-ir="#/nova-tarefa">Nova tarefa</a>') +
            '<div class="mt-4"><p class="text-xs uppercase tracking-wider text-muted mb-1">Arquivos</p>' + listaArquivos(s, x.dl) + "</div>";
          gaveta = dialogo(corpo, { titulo: "Tarefas de " + x.dl.id, voltar: rp(c, { g: x.g.id, p: x.p.id, e: "" }), classe: "modal-end", caixa: "h-full max-h-none w-full max-w-lg rounded-none" });
        }
        var c3 = !x.p ? '<p class="p-3 text-sm text-muted">Escolha um projeto.</p>' : !x.ds.length ? '<p class="p-3 text-sm text-muted">Sem entregáveis.</p>' :
          '<ul class="px-3">' + x.ds.map(function (dl) {
            var nArq = arquivosDe(s, dl).length;
            return '<li class="py-2 border-t border-line-soft first:border-t-0 flex flex-col gap-1' + (x.dl && x.dl.id === dl.id ? " bg-base-200 -mx-3 px-3" : "") + '"><div class="flex items-center gap-2">' + iconeEntregavel(dl) + B.chip(dl.id) +
              '<span class="flex-1 min-w-0 ' + (dl.situacao === "cancelado" ? "line-through text-muted" : "") + '">' + e(dl.titulo) + "</span>" + botaoEntregavel(dl) + "</div>" +
              '<div class="flex flex-wrap items-center gap-2 ml-6">' + prazoEntregavel(dl) + '<span class="text-xs text-muted">peso ' + (dl.peso || 1) + (nArq ? " · " + nArq + " arquivo" + (nArq > 1 ? "s" : "") : "") + '</span><span class="flex-1"></span>' +
              '<a class="btn btn-ghost btn-xs gap-1" data-ir="' + e(rp(c, { g: x.g.id, p: x.p.id, e: dl.id })) + '" aria-label="Ver as tarefas de ' + e(dl.id) + '">' + pilulaTarefas(tarefasDe(s, dl.id)) + " ›</a></div></li>";
          }).join("") + "</ul>" + soltasDoProjeto(s, x.p);
        return paginaPlano(c, '<div class="grid lg:grid-cols-[14rem_14rem_minmax(0,1fr)] gap-3 mb-4 items-start">' + colPlano("Objetivos", menuObjetivos(c, x)) +
          colPlano("Projetos", menuProjetos(c, x), acoesColProjetos(x)) + colPlano(x.p ? "Entregáveis de " + x.p.id : "Entregáveis", c3, acoesColEntregaveis(x)) + "</div>" + rodapePlano(s) + gaveta, { inline: true, largura: "max-w-7xl" });
      } },
      i: { nome: "Quadro do ramo embaixo", porque: "As colunas escolhem o ramo (o projeto inteiro ou um entregável) e embaixo aparece um quadro com as tarefas dele por situação: a fazer / depois, fazendo, bloqueada, de outros (me devem e observando) e feita.", render: function (c) {
        var x = selecaoPlano(c, true), s = x.s;
        var l = !x.p ? [] : x.dl ? tarefasDe(s, x.dl.id) : tarefasDoProjeto(s, x.p.id);
        var titulo = x.dl ? "Tarefas de " + x.dl.id + " · " + x.dl.titulo : x.p ? "Tarefas de todo o " + x.p.id + " · " + x.p.titulo : "Tarefas";
        var quadroRamo = '<section class="mb-4"><div class="flex flex-wrap items-center gap-2 mb-2"><h2 class="text-lg font-semibold flex-1 min-w-0">' + e(titulo) + '</h2><span class="flex flex-wrap gap-1">' + pilulaTarefas(l) + "</span>" +
          (x.dl ? botaoEntregavel(x.dl) + '<a class="btn btn-ghost btn-xs" data-ir="' + e(rp(c, { g: x.g.id, p: x.p.id, e: "" })) + '">Ver o projeto todo</a>' : "") + "</div>" +
          (l.length ? '<div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-5 gap-3">' + QUADRO_PLANO.map(function (k) {
            var col = ordemTarefas(l.filter(k[1]));
            return '<section class="flex flex-col gap-2 min-w-0 rounded-box border border-base-300 bg-base-100/50 p-2" aria-label="' + e(k[0]) + '"><h3 class="text-xs uppercase tracking-wider text-muted px-1 flex"><span class="flex-1">' + e(k[0]) + "</span><span>" + col.length + "</span></h3>" +
              (col.length ? col.map(function (t) { return cartaoPlano(s, t, !x.dl); }).join("") : '<p class="text-xs text-muted px-1 py-4 text-center">Nada aqui.</p>') + "</section>";
          }).join("") + "</div>" : '<div class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><p class="text-sm text-muted">' + (x.p ? "Nenhuma tarefa neste ramo ainda." : "Escolha um projeto.") + "</p>" + (x.dl ? formLigarAqui(s, x.p, x.dl) : "") + "</div></div>") +
          (l.length && x.dl ? formLigarAqui(s, x.p, x.dl) : "") + (x.dl ? arquivosResumo(s, x.dl) : "") + "</section>";
        return paginaPlano(c, '<div class="grid lg:grid-cols-[14rem_14rem_minmax(0,1fr)] gap-3 mb-4 items-start">' + colPlano("Objetivos", menuObjetivos(c, x)) +
          colPlano("Projetos", menuProjetos(c, x), acoesColProjetos(x)) + colPlano(x.p ? "Entregáveis de " + x.p.id : "Entregáveis", menuEntregaveis(c, x, { todos: true }), acoesColEntregaveis(x)) + "</div>" +
          quadroRamo + rodapePlano(s), { inline: true, largura: "max-w-7xl" });
      } },
      j: { nome: "Um nível por vez, com migalhas", porque: "Pensada para o celular: um nível de cada vez (objetivos, projetos, entregáveis, tarefas) com o caminho no topo para voltar; no computador o nível anterior fica ao lado.", render: function (c) {
        var x = selecaoPlano(c), s = x.s, NIVEIS = ["objetivos", "projetos", "entregaveis", "tarefas"];
        x.comNivel = true;
        var nivel = NIVEIS.indexOf(c.query.nivel) >= 0 ? c.query.nivel : "tarefas";
        if (nivel === "tarefas" && !x.dl) nivel = "entregaveis";
        if (nivel === "entregaveis" && !x.p) nivel = "projetos";
        if (nivel === "projetos" && !x.g) nivel = "objetivos";
        var i = NIVEIS.indexOf(nivel);
        var passos = [["Objetivos", rp(c, { nivel: "objetivos" })], [x.g ? x.g.titulo : "", x.g ? rp(c, { g: x.g.id, p: "", e: "", nivel: "projetos" }) : ""],
          [x.p ? x.p.titulo : "", x.p ? rp(c, { g: x.g.id, p: x.p.id, e: "", nivel: "entregaveis" }) : ""], [x.dl ? x.dl.titulo : "", ""]].slice(0, i + 1);
        var migalhas = '<div class="breadcrumbs text-sm mb-3"><ul>' + passos.map(function (m, k) {
          return k === i ? '<li><span class="font-semibold">' + e(m[0]) + "</span></li>" : '<li><a class="cursor-pointer" data-ir="' + e(m[1]) + '">' + e(m[0]) + "</a></li>";
        }).join("") + "</ul></div>";
        var voltar = i > 0 ? '<a class="btn btn-ghost btn-sm mb-3 lg:hidden" data-ir="' + e(passos[i - 1][1]) + '">← ' + e(passos[i - 1][0]) + "</a>" : "";
        function nivelHtml(k) {
          if (k === 0) return colPlano("Objetivos", menuObjetivos(c, x));
          if (k === 1) return colPlano("Projetos de " + x.g.id, menuProjetos(c, x), acoesColProjetos(x));
          if (k === 2) return colPlano("Entregáveis de " + x.p.id, menuEntregaveis(c, x) + soltasDoProjeto(s, x.p), acoesColEntregaveis(x));
          return colPlano("Tarefas de " + x.dl.id, '<div class="px-3 py-2 flex flex-col gap-1 border-b border-line-soft">' + cabEntregavel(x) + '</div><div class="px-3 pb-3">' + tarefasDoEntregavel(s, x.p, x.dl) + arquivosResumo(s, x.dl) + "</div>");
        }
        var grade = i === 0 ? '<div class="max-w-xl">' + nivelHtml(0) + "</div>" :
          '<div class="grid lg:grid-cols-[18rem_minmax(0,1fr)] gap-3 items-start"><div class="hidden lg:block">' + nivelHtml(i - 1) + "</div>" + nivelHtml(i) + "</div>";
        return paginaPlano(c, migalhas + voltar + '<div class="mb-4">' + grade + "</div>" + rodapePlano(s), { inline: true, largura: "max-w-6xl" });
      } }
    }
  });

  function paginaGoal(c, montar) {
    var s = c.estado, id = (c.params || [])[0], g = objetivo(s, id);
    if (vazio(c) || !g) return goalNaoEncontrado(c, id);
    return B.moldura(c, "planejamento", '<a class="link text-sm text-muted" data-ir="#/planejamento">← Planejamento</a>' + B.cabecalho(g.id + " · " + g.titulo, subGoal(s, g), acoesGoal(c, g)) + barraDesfazer(s) + montar(s, g), { largura: "max-w-6xl" });
  }

  Proto.tela("goal", {
    titulo: "Objetivo",
    rota_exemplo: "goal/GOAL-1",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Duas colunas, exportação ao lado", porque: "O objetivo inteiro à esquerda e a exportação sempre visível à direita, com as etapas resolvendo no lugar.", render: function (c) {
        return paginaGoal(c, function (s, g) {
          return editarGoalInline(c, g) + '<div class="grid lg:grid-cols-[minmax(0,1.5fr)_minmax(0,1fr)] gap-4 items-start"><div class="flex flex-col gap-4">' + porQue(s, g) + caixaProjetosGoal(s, g) + caixaDecisoes(s, g) + caixaConquistas(s, g) + "</div>" +
            '<div class="flex flex-col gap-4 lg:sticky lg:top-4">' + exportar(c, g) + "</div></div>";
        });
      } },
      b: { nome: "Abas: Visão · Projetos · Decisões · Exportar", porque: "A visão abre curta (por quê, saúde, números); projetos, decisões e a exportação ficam cada um na sua aba, sem rolar.", render: function (c) {
        return paginaGoal(c, function (s, g) {
          var aba = c.query.aba || "visao";
          var abas = [["visao", "Visão"], ["projetos", "Projetos"], ["registros", "Decisões e conquistas"], ["exportar", "Exportar"]];
          var tabs = '<div role="tablist" class="tabs tabs-border mb-4">' + abas.map(function (a) { return '<a role="tab" class="tab' + (a[0] === aba ? " tab-active" : "") + '" aria-selected="' + (a[0] === aba) + '" data-ir="' + e(rota(c, "goal/" + g.id, { aba: a[0], editar: "" })) + '">' + e(a[1]) + "</a>"; }).join("") + "</div>";
          var ps = projetosDe(s, g.id), ents = [], late = 0;
          ps.forEach(function (p) { p.entregaveis.forEach(function (d) { ents.push(d); if (atrasado(d)) late++; }); });
          var visao = '<div class="stats stats-vertical sm:stats-horizontal bg-base-100 border border-base-300 w-full mb-4">' +
            '<div class="stat"><div class="stat-title">Calculado</div><div class="stat-value text-2xl">' + contaObjetivo(s, g.id) + "%</div></div>" +
            '<div class="stat"><div class="stat-title">Declarado</div><div class="stat-value text-2xl">' + e((s.tf_declarado || {})[g.id] != null ? s.tf_declarado[g.id] + "%" : "—") + "</div></div>" +
            '<div class="stat"><div class="stat-title">Entregáveis feitos</div><div class="stat-value text-2xl">' + ents.filter(function (d) { return d.situacao === "feito"; }).length + "/" + ents.filter(function (d) { return d.situacao !== "cancelado"; }).length + "</div></div>" +
            '<div class="stat"><div class="stat-title">Atrasados</div><div class="stat-value text-2xl ' + (late ? "text-error" : "") + '">' + late + "</div></div></div>" + porQue(s, g);
          var corpo = aba === "projetos" ? caixaProjetosGoal(s, g) : aba === "registros" ? '<div class="grid md:grid-cols-2 gap-4 items-start">' + caixaDecisoes(s, g) + caixaConquistas(s, g) + "</div>" : aba === "exportar" ? '<div class="max-w-2xl">' + exportar(c, g) + "</div>" : visao;
          return editarGoalInline(c, g) + tabs + corpo;
        });
      } },
      c: { nome: "Como o relatório vai sair", porque: "Uma coluna que lê igual ao brain-goal.html que você exporta; a barra de exportar fica presa no rodapé.", render: function (c) {
        return paginaGoal(c, function (s, g) {
          var cfg = cfgExport(s, g);
          var barra = '<div class="sticky bottom-0 z-10 bg-base-100 border-t border-base-300 -mx-4 px-4 py-3 mt-4 flex flex-wrap items-center gap-2"><span class="text-sm flex-1 min-w-0 truncate">Exportar para <span class="font-mono">' + e(cfg.pasta) + "</span>" + (cfg.drive && B.ligada("google") ? " e o Drive" : "") + "</span>" +
            '<a class="btn btn-ghost btn-sm" data-ir="' + e(rota(c, "goal/" + g.id, { destinos: c.query.destinos ? "" : "1" })) + '">Destinos</a><button class="btn btn-primary btn-sm" data-acao="tf_exportar" data-id="' + e(g.id) + '">Exportar agora</button></div>';
          return editarGoalInline(c, g) + '<article class="max-w-3xl flex flex-col gap-4">' + porQue(s, g) + caixaProjetosGoal(s, g) + caixaDecisoes(s, g) + caixaConquistas(s, g) +
            (c.query.destinos || c.query.aba === "exportar" || cfg.etapas ? exportar(c, g, { semPrimaria: true }) : "") + "</article>" + barra;
        });
      } },
      d: { nome: "Linha do tempo do objetivo", porque: "Entregáveis, decisões e conquistas numa única linha por data, do mais antigo ao prazo final; a exportação fica recolhida no topo.", render: function (c) {
        return paginaGoal(c, function (s, g) {
          var ev = [];
          projetosDe(s, g.id).forEach(function (p) { p.entregaveis.forEach(function (d) { if (d.prazo != null) ev.push({ dia: d.prazo, html: iconeEntregavel(d) + " " + B.chip(d.id) + " " + e(d.titulo) + " " + prazoEntregavel(d) + " " + botaoEntregavel(d) }); }); });
          decisoesDo(s, g).forEach(function (d) { ev.push({ dia: d.data, html: '<span class="badge badge-sm badge-ghost">decisão</span> ' + B.chip(d.id) + " " + e(d.titulo) }); });
          conquistasDo(s, g).forEach(function (w) { ev.push({ dia: w.data, html: '<span class="badge badge-sm badge-soft badge-success">conquista</span> ' + B.chip(w.id) + " " + e(w.titulo) }); });
          if (g.horizonte != null) ev.push({ dia: g.horizonte, html: '<span class="font-semibold">Horizonte do objetivo</span>' });
          ev.sort(function (a, b) { return a.dia - b.dia; });
          var hojeIdx = ev.findIndex(function (x) { return x.dia >= 0; });
          var linha = '<ul class="timeline timeline-vertical timeline-compact">' + ev.map(function (x, i) {
            return (i === hojeIdx ? '<li><hr><div class="timeline-middle text-primary">◆</div><div class="timeline-end text-xs uppercase tracking-wider text-primary py-1">Hoje</div><hr></li>' : "") +
              "<li>" + (i ? "<hr>" : "") + '<div class="timeline-start text-xs text-muted w-20 text-right">' + e(B.data(x.dia)) + '</div><div class="timeline-middle text-muted">●</div><div class="timeline-end py-2 text-sm flex flex-wrap items-center gap-1">' + x.html + "</div>" + (i < ev.length - 1 ? "<hr>" : "") + "</li>";
          }).join("") + "</ul>";
          var cfg = cfgExport(s, g);
          return editarGoalInline(c, g) + '<details class="collapse collapse-arrow bg-base-100 border border-base-300 mb-4"' + (cfg.etapas || c.query.aba === "exportar" ? " open" : "") + '><summary class="collapse-title text-sm"><b>Exportar goal</b> · ' + (cfg.ultima != null ? "última " + e(B.relativo(cfg.ultima)) : "nunca exportado") + '</summary><div class="collapse-content">' + exportar(c, g) + "</div></details>" +
            '<div class="grid lg:grid-cols-[minmax(0,1.6fr)_minmax(0,1fr)] gap-4 items-start"><section class="card bg-base-100 border border-base-300"><div class="card-body">' + (ev.length ? linha : '<p class="text-sm text-muted">Nada com data neste objetivo ainda.</p>') + "</div></section>" + '<div class="flex flex-col gap-4">' + porQue(s, g) + "</div></div>";
        });
      } }
    }
  });
})();
