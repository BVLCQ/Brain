// Portfólio (área 5): as extensões oficiais `opportunities` (Visão geral, quadro, registro OPP-, Matriz, Mapa),
// `processes` (Processos e as horas) e `opportunity_drive` (Pastas no Drive). Áreas é Core (N-01) e mora aqui como aba.
// Regras: K-02 (7 estágios + em-espera e descartada, que pedem motivo; ICE sugerido e confirmado com rubrica; promoção
// pelo portão estrutural; áreas), K-05, J-03 e E-18 (o mapa é um arquivo datado; um novo substitui o anterior),
// N-01, N-02, N-07 (Core + extensões; Processos "enhances" Oportunidades: o chip PROC- só aparece com ela ligada),
// O-01 (áreas têm um editor só: Configurações › Perfil › Áreas), O-05 (extensão desligada: a página diz e oferece Ligar),
// U15 (ICE sugerido em rosa até você confirmar), J-05, J-08, J-09 (pastas e one-pagers no Drive pelo conector do agente;
// fechar é aprovado item a item, só em sessão interativa; renomear não tem portão próprio; nada é apagado de vez),
// E-21 (quadros rolam na horizontal no celular). Fora, por regra: a área Time (I-01, H-08) e login Google no Brain (Q-01).
// Issue: P2-13.
(function () {
  "use strict";
  var e = Proto.esc;

  // ---------- dados próprios (só chaves novas, prefixo pf_) ----------
  Object.assign(window.DADOS_INICIAIS, {
    // O que o registro OPP- tem além do que dados.js traz: a sugestão, quem está envolvido, as fontes e o motivo do ICE
    // sugerido pelo agente (U15).
    pf_detalhes: [
      { id: "OPP-0001", sugestao: "Uma folha ao lado do forno: farinha usada, pães que saíram e perda, a cada fornada.", pessoas: ["heitor-demo"], fontes: ["SRC-0031"] },
      { id: "OPP-0002", sugestao: "Uma planilha de encomendas com data e hora de retirada, aberta no balcão.", pessoas: ["marina-demo"], fontes: ["SRC-0029"], motivo_ice: "Marina-demo contou três encomendas perdidas no mês; uma planilha sai em uma semana." },
      { id: "OPP-0003", sugestao: "Extrato e caixa conferidos por regra; a Sônia-demo só olha as diferenças.", pessoas: ["sonia-demo"], fontes: [] },
      { id: "OPP-0004", sugestao: "Uma tela no balcão com o cardápio e os preços do dia.", pessoas: ["marina-demo"], fontes: [] },
      { id: "OPP-0005", sugestao: "Um pedido só de farinha para os dois pontos, com desconto de volume.", pessoas: [], fontes: ["SRC-0031"] },
      { id: "OPP-0006", sugestao: "Contar a sobra por tipo de pão no fechamento do dia.", pessoas: ["heitor-demo"], fontes: [] }
    ],
    pf_historico: [
      { opp: "OPP-0003", dia: -20, quem: "você", texto: "Criou em Ideia" },
      { opp: "OPP-0003", dia: -15, quem: "você", texto: "Moveu de Ideia para Priorizada" },
      { opp: "OPP-0003", dia: -10, quem: "você", texto: "Promoveu sob GOAL-2 e moveu para Em andamento" },
      { opp: "OPP-0005", dia: -9, quem: "você", texto: "Criou em Ideia" },
      { opp: "OPP-0002", dia: -6, quem: "agente", texto: "Criou em Ideia, com ICE sugerido 4·3·4", fonte: "SRC-0029" },
      { opp: "OPP-0004", dia: -5, quem: "você", texto: "Criou em Ideia" },
      { opp: "OPP-0004", dia: -4, quem: "você", texto: "Moveu de Ideia para Triagem" },
      { opp: "OPP-0001", dia: -3, quem: "agente", texto: "Criou em Ideia, com ICE sugerido 4·4·3", fonte: "SRC-0031" },
      { opp: "OPP-0005", dia: -3, quem: "você", texto: "Moveu de Triagem para Em espera · motivo: esperando o segundo ponto abrir" },
      { opp: "OPP-0001", dia: -2, quem: "você", texto: "Confirmou o ICE 4·4·3" },
      { opp: "OPP-0001", dia: -1, quem: "você", texto: "Moveu de Triagem para Priorizada e ligou ao objetivo GOAL-2" },
      { opp: "OPP-0001", dia: -1, quem: "você", texto: "Renomeou: “Medir o rendimento da fornada” → “Registrar o rendimento de cada fornada”" },
      { opp: "OPP-0006", dia: -1, quem: "agente", texto: "Criou em Ideia, sem ICE", fonte: "SRC-0031" }
    ],
    // As pastas que o agente criou no Drive (opportunity_drive, J-05). A de OPP-0001 ainda tem o título antigo: renomear.
    pf_pastas: [
      { opp: "OPP-0001", nome: "OPP-0001: Medir o rendimento da fornada", situacao: "aberta", sincronizada: 0, fontes: 2 },
      { opp: "OPP-0003", nome: "OPP-0003: Conciliação automática do caixa", situacao: "aberta", sincronizada: 0, fontes: 1 },
      { opp: "OPP-0004", nome: "OPP-0004: Cardápio digital no balcão", situacao: "aberta", sincronizada: -1, fontes: 0 },
      { opp: "OPP-0005", nome: "OPP-0005: Compra coletiva de insumos", situacao: "aberta", sincronizada: -2, fontes: 1 }
    ],
    // Quem executa cada processo e quantas vezes por mês: entram na fórmula das horas (duração × vezes × executores).
    pf_executores: [
      { id: "PROC-0001", vezes: 21, n: 2, quem: "Heitor-demo e 1 ajudante" },
      { id: "PROC-0002", vezes: 21, n: 1, quem: "Marina-demo" },
      { id: "PROC-0003", vezes: 1, n: 1, quem: "Sônia-demo" }
    ],
    // Documentos ligados (DocLink, Core) a processos e oportunidades.
    pf_doclinks: [
      { alvo: "PROC-0001", tipo: "playbook", titulo: "Manual de rotinas v1 · Fornada" },
      { alvo: "PROC-0002", tipo: "playbook", titulo: "Roteiro do balcão" },
      { alvo: "PROC-0003", tipo: "playbook", titulo: "Roteiro do fechamento" },
      { alvo: "OPP-0001", tipo: "one-pager", titulo: "One-pager OPP-0001" },
      { alvo: "OPP-0003", tipo: "planilha", titulo: "Extrato × caixa (modelo)" },
      { alvo: "OPP-0003", tipo: "one-pager", titulo: "One-pager OPP-0003" }
    ],
    pf_exportacoes: [{ dia: -7, formato: "HTML interativo", destinos: ["Pasta local"], arquivo: "mapa-de-oportunidades.html" }],
    pf_porta: []
  });

  // ---------- constantes de cópia ----------
  var ETAPAS = ["ideia", "triagem", "priorizada", "em-andamento", "piloto", "validando", "entregue"];
  var LATERAIS = ["em-espera", "descartada"];
  var NOME = { ideia: "Ideia", triagem: "Triagem", priorizada: "Priorizada", "em-andamento": "Em andamento", piloto: "Piloto", validando: "Validando", entregue: "Entregue", "em-espera": "Em espera", descartada: "Descartada" };
  var TIPOS = ["Melhoria de processo", "Novo processo", "Estruturante"];
  // A rubrica vem de uma fonte só (Opportunity::Rubric); aqui, a mesma em todas as versões.
  var RUB = {
    i: { nome: "Impacto", niveis: ["quase não se nota", "alivia uma tarefa", "poupa horas de uma pessoa", "muda a rotina de uma área inteira", "muda o resultado do mês"] },
    c: { nome: "Confiança", niveis: ["palpite", "alguém comentou uma vez", "visto mais de uma vez", "medido ou com fonte", "já testado aqui"] },
    e: { nome: "Facilidade", niveis: ["obra ou contratação, meses", "várias pessoas, mais de um mês", "uma pessoa, um mês", "uma pessoa, duas semanas", "uma pessoa, uma semana"] }
  };
  var QUADS = {
    "ganho rápido": { fundo: "bg-success/10", dica: "impacto alto e fácil: faça primeiro" },
    aposta: { fundo: "bg-info/10", dica: "impacto alto, mas difícil: planeje" },
    "preencher depois": { fundo: "bg-base-200", dica: "fácil, impacto baixo: quando sobrar tempo" },
    evitar: { fundo: "bg-error/5", dica: "difícil e impacto baixo: deixe de lado" }
  };
  var ABAS = [["portfolio", "Visão geral", "opportunities"], ["oportunidades", "Oportunidades", "opportunities"], ["processos", "Processos", "processes"],
    ["matriz", "Matriz", "opportunities"], ["mapa", "Mapa", "opportunities"], ["areas", "Áreas", null], ["drive-pastas", "Pastas no Drive", "opportunity_drive"]];

  // ---------- leitura dos dados ----------
  function vazio(c) { return !!(c.estado.sessao && c.estado.sessao.pessoa_id === "primeira-vez"); }
  function opps(c) { return vazio(c) ? [] : (c.estado.oportunidades || []); }
  function procs(c) { return vazio(c) || !B.ligada("processes") ? [] : (c.estado.processos || []); }
  function areas(c) { return vazio(c) ? [] : (c.estado.areas || []); }
  function etapas(s) { return s.etapas_oportunidade && s.etapas_oportunidade.length ? s.etapas_oportunidade : ETAPAS; }
  function acharOpp(s, id) { return (s.oportunidades || []).find(function (o) { return o.id === id; }); }
  function acharProc(s, id) { return (s.processos || []).find(function (p) { return p.id === id; }); }
  function nomeArea(s, id) { var a = (s.areas || []).find(function (x) { return x.id === id; }); return a ? a.nome : "sem área"; }
  function acharObj(s, id) { return (s.objetivos || []).find(function (g) { return g.id === id; }); }
  function det(s, id) { return (s.pf_detalhes || []).find(function (d) { return d.id === id; }) || {}; }
  function execs(s, p) { return (s.pf_executores || []).find(function (x) { return x.id === p.id; }) || { vezes: vezesPor(p.recorrencia), n: 1, quem: B.pessoa(p.dono) }; }
  function vezesPor(r) { return r === "mensal" ? 1 : r === "semanal" ? 4 : 21; }
  function docsDe(s, alvo) { return (s.pf_doclinks || []).filter(function (d) { return d.alvo === alvo; }); }
  function pastaDe(s, id) { return (s.pf_pastas || []).find(function (p) { return p.opp === id; }); }
  function temIce(o) { return !!(o.i && o.c && o.e); }
  function ice(o) { return temIce(o) ? o.i * o.c * o.e : 0; }
  function quadDe(i, f) { return i >= 3 ? (f >= 3 ? "ganho rápido" : "aposta") : (f >= 3 ? "preencher depois" : "evitar"); }
  function quad(o) { return temIce(o) ? quadDe(o.i, o.e) : ""; }
  function fechada(o) { return o.situacao === "entregue" || o.situacao === "descartada"; }
  function promovida(o) { return !!o.promovida || !!o.foi_promovida || ["em-andamento", "piloto", "validando", "entregue"].indexOf(o.situacao) >= 0; }
  function contar(lista, st) { return lista.filter(function (o) { return o.situacao === st; }).length; }
  function sid(id) { return String(id).replace(/[^A-Za-z0-9-]/g, ""); }
  function pessoaLink(id) { return id === "voce" ? "Você" : '<a class="link link-hover" data-ir="#/pessoa/' + e(id) + '">' + e(B.pessoa(id)) + "</a>"; }
  function ranking(lista) { return lista.filter(function (o) { return !fechada(o) && temIce(o); }).sort(function (a, b) { return ice(b) - ice(a); }); }
  function esperado(o) { return o.id + ": " + o.titulo; }

  // ---------- peças de tela ----------
  function badgeEtapa(st) {
    var cor = { entregue: "badge-success", "em-espera": "badge-warning", descartada: "badge-ghost", "em-andamento": "badge-info", piloto: "badge-info", validando: "badge-info" }[st] || "badge-neutral";
    return '<span class="badge badge-sm badge-soft ' + cor + '">' + e(NOME[st] || st) + "</span>";
  }
  function badgeIce(o) {
    if (!temIce(o)) return '<span class="badge badge-sm badge-ghost">sem ICE</span>';
    var t = "ICE " + o.i + "·" + o.c + "·" + o.e + " = " + ice(o);
    return o.sugerida ? '<span class="badge badge-sm badge-outline text-sug-score" title="Sugerido pelo agente: confirme ou mude">' + t + " · sugerido</span>" : '<span class="badge badge-sm badge-ghost">' + t + "</span>";
  }
  function chipProc(o) {
    if (!B.ligada("processes") || !o.processo) return "";
    return '<a class="badge badge-sm badge-dash font-mono cursor-pointer" title="vem de Processos" data-ir="#/processos?proc=' + e(o.processo) + '">' + e(o.processo) + "</a>";
  }
  function confirmar(o, rotulo) { return o.sugerida ? '<button class="btn btn-ghost btn-xs text-sug-score" data-acao="pf_confirmar_ice" data-id="' + e(o.id) + '">' + (rotulo || "Confirmar ICE") + "</button>" : ""; }
  function titulo(o, cls) { return '<a class="link link-hover ' + (cls || "font-medium") + '" data-ir="#/oportunidade/' + e(o.id) + '">' + e(o.titulo) + "</a>"; }
  function rotulo(t) { return '<p class="text-xs uppercase tracking-wider text-muted">' + e(t) + "</p>"; }
  function secao(t, corpo, link) {
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-3"><div class="flex items-center gap-2"><h2 class="text-lg font-semibold flex-1">' + e(t) + "</h2>" + (link || "") + "</div>" + corpo + "</div></section>";
  }
  function vazioCard(t, texto, acoes) {
    return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-3"><h2 class="text-lg font-semibold">' + e(t) + '</h2><p class="text-muted">' + e(texto) + "</p>" + (acoes ? '<div class="flex flex-wrap gap-2">' + acoes + "</div>" : "") + "</div></section>";
  }
  function abrir(id, texto, cls, para) { return '<button type="button" class="btn ' + (cls || "btn-sm") + '" onclick="PF.abrir(\'' + sid(id) + "'" + (para ? ",'" + sid(para) + "'" : "") + ')">' + texto + "</button>"; }
  function btnNova(cls) { return abrir("pf-nova", "Nova oportunidade " + B.kbd("n"), cls || "btn-primary btn-sm"); }
  function semOpps(c) {
    if (vazio(c)) return vazioCard("Seu Portfólio está vazio", "Quando o agente processar reuniões e documentos, ele propõe aqui ideias de melhoria. Você também pode anotar a sua.", btnNova() + '<a class="btn btn-sm" data-ir="#/wz-inicio">Continuar a configuração</a>');
    return vazioCard("Nenhuma oportunidade ainda", "Toda oportunidade nasce em Ideia: o agente propõe a partir das reuniões processadas, ou você anota a sua.", btnNova());
  }

  function abas(c, ativa) {
    return '<div role="tablist" class="tabs tabs-border mb-4 overflow-x-auto flex-nowrap">' + ABAS.filter(function (a) {
      return B.ligada(a[2]) && (a[0] !== "drive-pastas" || B.ligada("google"));
    }).map(function (a) {
      var n = a[0] === "drive-pastas" ? pendencias(c).length : 0;
      return '<a role="tab" class="tab whitespace-nowrap' + (a[0] === ativa ? " tab-active" : "") + '" data-ir="#/' + a[0] + '">' + e(a[1]) + (n ? '<span class="badge badge-xs badge-primary ml-1">' + n + "</span>" : "") + "</a>";
    }).join("") + "</div>";
  }

  function desligada(c, ext) {
    var x = (c.estado.extensoes || []).find(function (y) { return y.id === ext; }) || { nome: ext };
    var drive = ext === "opportunity_drive" || ext === "google";
    return B.moldura(c, "portfolio", B.cabecalho("Portfólio", "Oportunidades de melhoria e os processos que elas tocam") +
      '<section class="card bg-base-100 border border-base-300 max-w-xl"><div class="card-body gap-3"><h2 class="text-lg font-semibold">Esta área vem de uma extensão desligada</h2>' +
      "<p>A extensão “" + e(x.nome) + "” está desligada. Os dados dela continuam guardados: nada foi apagado" + (drive ? ", e nada muda no Drive" : "") + ".</p>" +
      '<div><a class="btn btn-primary btn-sm" data-ir="#/ext-instaladas">Ligar</a></div></div></section>');
  }

  // A página: confere a extensão, monta cabeçalho + abas + corpo + os diálogos comuns.
  function pagina(c, o) {
    if (o.ext && !B.ligada(o.ext)) return desligada(c, o.ext);
    if (o.ext === "opportunity_drive" && !B.ligada("google")) return desligada(c, "google");
    var corpo = o.corpo();
    return B.moldura(c, "portfolio", (o.antes || "") + B.cabecalho(o.titulo || "Portfólio", o.sub || "", o.acoes || "") + (o.semAbas ? "" : abas(c, o.ativa)) + corpo +
      (B.ligada("opportunities") ? dlgNova(c) : ""), { largura: o.largura || "max-w-6xl" });
  }

  // ---------- diálogos ----------
  function dialogo(id, t, corpo) {
    return '<dialog id="' + sid(id) + '" class="modal"><div class="modal-box flex flex-col gap-3"><div class="flex items-center"><h2 class="text-lg font-semibold flex-1">' + e(t) + "</h2>" +
      '<form method="dialog"><button class="btn btn-ghost btn-sm btn-circle" aria-label="Fechar">✕</button></form></div>' + corpo + '</div><form method="dialog" class="modal-backdrop"><button>fechar</button></form></dialog>';
  }
  function campo(rot, html) { return '<label class="flex flex-col gap-1"><span class="text-sm text-muted">' + e(rot) + "</span>" + html + "</label>"; }
  function selArea(c, atual) { return '<select name="area" class="select select-sm w-full">' + (c.estado.areas || []).map(function (a) { return '<option value="' + e(a.id) + '"' + (a.id === atual ? " selected" : "") + ">" + e(a.nome) + "</option>"; }).join("") + "</select>"; }
  function selProc(c, atual) {
    return '<select name="processo" class="select select-sm w-full"><option value="">sem processo</option>' + (c.estado.processos || []).map(function (p) {
      return '<option value="' + e(p.id) + '"' + (p.id === atual ? " selected" : "") + ">" + e(p.id + " · " + p.titulo) + "</option>";
    }).join("") + "</select>";
  }
  function selObj(c, atual, semNenhum) {
    return '<select name="objetivo" class="select select-sm w-full">' + (semNenhum ? "" : '<option value="">sem objetivo</option>') + (c.estado.objetivos || []).map(function (g) {
      return '<option value="' + e(g.id) + '"' + (g.id === atual ? " selected" : "") + ">" + e(g.id + " · " + g.titulo) + "</option>";
    }).join("") + "</select>";
  }
  function dlgNova(c) {
    return dialogo("pf-nova", "Nova oportunidade", '<form class="flex flex-col gap-3" data-acao="pf_nova_oportunidade">' +
      campo("Título", '<input name="titulo" class="input input-sm w-full" required placeholder="Ex.: Etiqueta com validade nos doces">') +
      campo("Problema", '<textarea name="problema" class="textarea textarea-sm w-full" placeholder="O que acontece hoje e incomoda"></textarea>') +
      '<div class="grid sm:grid-cols-2 gap-3">' + campo("Área", selArea(c)) + (B.ligada("processes") ? campo("Processo", selProc(c)) : "") + "</div>" +
      '<p class="text-xs text-muted">Toda oportunidade nasce em Ideia. O ICE você dá depois, com a rubrica.</p><div><button class="btn btn-primary btn-sm">Criar em Ideia</button></div></form>');
  }
  function formMover(c, o) {
    return '<form class="flex flex-col gap-3" data-acao="pf_mover" data-id="' + e(o.id) + '">' +
      campo("Para qual estágio", '<select name="para" class="select select-sm w-full">' + etapas(c.estado).concat(LATERAIS).map(function (st) {
        return '<option value="' + st + '"' + (st === o.situacao ? " selected" : "") + ">" + e(NOME[st]) + (st === "em-andamento" && !promovida(o) ? " (só por promoção)" : "") + "</option>";
      }).join("") + "</select>") +
      campo("Motivo", '<input name="motivo" class="input input-sm w-full" placeholder="Obrigatório para Em espera e Descartada">') +
      '<p class="text-xs text-muted">Em espera e Descartada tiram a oportunidade do fluxo e pedem um motivo. Em andamento só se chega promovendo a projeto.</p>' +
      '<div><button class="btn btn-primary btn-sm">Mover</button></div></form>';
  }
  function proximoProj(s) { return "PROJ-" + ((s.projetos || []).reduce(function (m, p) { return Math.max(m, Number(String(p.id).split("-")[1]) || 0); }, 0) + 1); }
  function formPromover(c, o) {
    var s = c.estado;
    if (!(s.objetivos || []).length) return '<p>Promover cria um projeto sob um objetivo, e você ainda não tem objetivos.</p><div><a class="btn btn-sm" data-ir="#/planejamento">Ir para o Planejamento</a></div>';
    return '<form class="flex flex-col gap-3" data-acao="pf_promover" data-id="' + e(o.id) + '">' +
      '<p class="text-sm text-muted">Portão estrutural: você vê o que muda no plano e diz por quê.</p>' +
      campo("Sob o objetivo", selObj(c, o.objetivo, true)) + campo("Título do projeto", '<input name="titulo" class="input input-sm w-full" value="' + e(o.titulo) + '">') +
      '<div class="rounded-box bg-base-200 p-3 font-mono text-xs flex flex-col gap-1"><span>+ ' + e(proximoProj(s)) + " · projeto novo sob o objetivo escolhido · dono: você</span><span>~ " + e(o.id) + " · " + e(NOME[o.situacao] || o.situacao) + " → Em andamento</span><span>~ " + e(o.id) + " fica ligada ao projeto</span></div>" +
      campo("Motivo", '<textarea name="motivo" class="textarea textarea-sm w-full" required placeholder="Por que vira projeto agora"></textarea>') +
      '<div><button class="btn btn-primary btn-sm">Promover a projeto</button></div></form>';
  }
  function formEditar(c, o) {
    var d = det(c.estado, o.id);
    return '<form class="flex flex-col gap-3" data-acao="pf_editar" data-id="' + e(o.id) + '">' +
      campo("Título", '<input name="titulo" class="input input-sm w-full" value="' + e(o.titulo) + '">') +
      campo("Problema", '<textarea name="problema" class="textarea textarea-sm w-full">' + e(o.problema || "") + "</textarea>") +
      campo("Sugestão", '<textarea name="sugestao" class="textarea textarea-sm w-full">' + e(d.sugestao || "") + "</textarea>") +
      '<div class="grid sm:grid-cols-2 gap-3">' + campo("Área", selArea(c, o.area)) +
      campo("Tipo", '<select name="tipo" class="select select-sm w-full">' + TIPOS.map(function (t) { return '<option' + (t === o.tipo ? " selected" : "") + ">" + e(t) + "</option>"; }).join("") + "</select>") +
      campo("Objetivo", selObj(c, o.objetivo)) + campo("Horas por mês a ganhar", '<input name="horas" type="number" min="0" step="0.5" class="input input-sm w-full" value="' + (o.horas != null ? e(o.horas) : "") + '" placeholder="declarado por você">') +
      (B.ligada("processes") ? campo("Processo", selProc(c, o.processo)) : "") + "</div>" +
      '<p class="text-xs text-muted">Mudar o título renomeia a pasta no Drive (em Pastas no Drive).</p>' +
      '<div><button class="btn btn-primary btn-sm">Salvar</button></div></form>';
  }
  function dialogosOpp(c, o) {
    return dialogo("pf-mover-" + o.id, "Mudar o estágio de " + o.id, formMover(c, o)) +
      (!promovida(o) && !fechada(o) ? dialogo("pf-promover-" + o.id, "Promover " + o.id + " a projeto", formPromover(c, o)) : "");
  }
  function dialogos(c, lista) { return lista.map(function (o) { return dialogosOpp(c, o); }).join(""); }

  // ---------- ICE e rubrica ----------
  function formIce(o) {
    return '<form class="flex flex-col gap-2" data-acao="pf_ice" data-id="' + e(o.id) + '">' + ["i", "c", "e"].map(function (k) {
      return campo(RUB[k].nome, '<select name="' + k + '" class="select select-sm w-full">' + (o[k] ? "" : '<option value="">escolha de 1 a 5</option>') + [1, 2, 3, 4, 5].map(function (n) {
        return '<option value="' + n + '"' + (o[k] === n ? " selected" : "") + ">" + n + " · " + e(RUB[k].niveis[n - 1]) + "</option>";
      }).join("") + "</select>");
    }).join("") + '<div class="flex flex-wrap gap-2"><button class="btn btn-sm">Salvar as notas</button></div></form>';
  }
  function rubrica(compacta) {
    if (compacta) return '<ul class="text-sm flex flex-col gap-1">' + ["i", "c", "e"].map(function (k) {
      return "<li><b>" + e(RUB[k].nome) + "</b> 5: " + e(RUB[k].niveis[4]) + " · 3: " + e(RUB[k].niveis[2]) + " · 1: " + e(RUB[k].niveis[0]) + "</li>";
    }).join("") + "</ul>";
    return '<div class="overflow-x-auto"><table class="table table-xs"><thead><tr><th></th><th>Impacto</th><th>Confiança</th><th>Facilidade</th></tr></thead><tbody>' + [5, 4, 3, 2, 1].map(function (n) {
      return '<tr><td class="font-semibold">' + n + "</td><td>" + e(RUB.i.niveis[n - 1]) + "</td><td>" + e(RUB.c.niveis[n - 1]) + "</td><td>" + e(RUB.e.niveis[n - 1]) + "</td></tr>";
    }).join("") + "</tbody></table></div>";
  }
  function linkRubrica() { return '<a class="link text-sm" data-ir="#/ext-instaladas">Ajustar a rubrica</a>'; }
  function blocoIce(c, o, opts) {
    opts = opts || {};
    var d = det(c.estado, o.id), cor = o.sugerida ? "text-sug-score" : "";
    var notas = opts.semNotas ? (temIce(o) ? "" : '<p class="text-muted">Ainda sem ICE. Dê as três notas com a rubrica.</p>') : temIce(o) ? '<div class="grid grid-cols-3 gap-2">' + ["i", "c", "e"].map(function (k) {
      return '<div class="rounded-box border border-base-300 p-2"><p class="text-xs text-muted">' + RUB[k].nome + '</p><p class="text-2xl font-bold ' + cor + '">' + o[k] + '</p><p class="text-xs text-muted">' + e(RUB[k].niveis[o[k] - 1]) + "</p></div>";
    }).join("") + '</div><p class="text-sm">Nota ' + ice(o) + " de 125 · quadrante <b>" + e(quad(o)) + "</b></p>" : '<p class="text-muted">Ainda sem ICE. Dê as três notas com a rubrica.</p>';
    var sug = o.sugerida ? '<div class="alert alert-soft py-2"><span class="text-sm"><span class="text-sug-score font-semibold">Sugerido pelo agente</span>' + (d.motivo_ice ? ": " + e(d.motivo_ice) : "") + "</span>" + confirmar(o, "Confirmar") + "</div>" : "";
    var form = opts.semForm ? "" : (opts.formAberto ? formIce(o) : '<details class="collapse collapse-arrow border border-base-300"><summary class="collapse-title text-sm">' + (temIce(o) ? "Mudar as notas" : "Dar as notas") + '</summary><div class="collapse-content">' + formIce(o) + "</div></details>");
    return notas + sug + form;
  }

  // ---------- Visão geral ----------
  function kpis(c, lista, vertical) {
    var vivas = lista.filter(function (o) { return !fechada(o); });
    var andamento = lista.filter(function (o) { return ["em-andamento", "piloto", "validando"].indexOf(o.situacao) >= 0; }).length;
    var horas = vivas.reduce(function (n, o) { return n + (Number(o.horas) || 0); }, 0);
    var aguardam = vivas.filter(function (o) { return !temIce(o) || o.sugerida; }).length;
    var itens = [["Oportunidades", lista.length, "#/oportunidades"], ["Em andamento", andamento, "#/oportunidades?etapa=em-andamento"], ["Horas a ganhar", horas + " h/mês", "#/oportunidades"], ["Aguardando ICE", aguardam, "#/matriz"]];
    return '<div class="stats ' + (vertical ? "stats-vertical" : "stats-vertical sm:stats-horizontal") + ' bg-base-100 border border-base-300 w-full">' + itens.map(function (i) {
      return '<a class="stat cursor-pointer hover:bg-base-200" data-ir="' + i[2] + '"><div class="stat-title">' + e(i[0]) + '</div><div class="stat-value text-2xl">' + e(i[1]) + "</div></a>";
    }).join("") + "</div>";
  }
  function laterais(lista) {
    return '<p class="text-xs text-muted">Fora do fluxo: <a class="link" data-ir="#/oportunidades?etapa=em-espera">em espera ' + contar(lista, "em-espera") + '</a> · <a class="link" data-ir="#/oportunidades?etapa=descartada">descartada ' + contar(lista, "descartada") + "</a></p>";
  }
  function funil(c, lista) {
    var et = etapas(c.estado), max = Math.max.apply(null, et.map(function (st) { return contar(lista, st); }).concat([1]));
    return '<ul class="flex flex-col gap-1">' + et.map(function (st) {
      var n = contar(lista, st);
      return '<li><a class="grid grid-cols-[6.5rem_minmax(0,1fr)_1.5rem] items-center gap-2 rounded-field px-2 py-1 hover:bg-base-200 cursor-pointer" data-ir="#/oportunidades?etapa=' + st + '"><span class="text-sm">' + e(NOME[st]) + '</span><progress class="progress progress-primary w-full" value="' + n + '" max="' + max + '"></progress><span class="text-sm text-right font-semibold">' + n + "</span></a></li>";
    }).join("") + "</ul>" + laterais(lista);
  }
  function funilFaixa(c, lista) {
    return '<div class="overflow-x-auto pb-1"><ol class="flex items-stretch gap-1 min-w-max">' + etapas(c.estado).map(function (st, i) {
      return '<li class="flex items-center gap-1">' + (i ? '<span class="text-muted">›</span>' : "") + '<a class="flex flex-col items-center justify-center w-24 rounded-box border border-base-300 bg-base-100 hover:bg-base-200 p-2 cursor-pointer" data-ir="#/oportunidades?etapa=' + st + '"><span class="text-2xl font-bold">' + contar(lista, st) + '</span><span class="text-xs text-muted">' + e(NOME[st]) + "</span></a></li>";
    }).join("") + "</ol></div>" + laterais(lista);
  }
  function porProcesso(c, lista) {
    if (!B.ligada("processes")) return "";
    var ps = procs(c);
    var corpo = ps.length ? '<ul class="flex flex-col">' + ps.map(function (p) {
      var n = lista.filter(function (o) { return o.processo === p.id; }).length;
      return '<li class="flex flex-wrap items-center gap-2 py-1 border-t border-line-soft first:border-0"><a class="badge badge-sm badge-dash font-mono cursor-pointer" data-ir="#/processos?proc=' + e(p.id) + '">' + e(p.id) + '</a><span class="flex-1 min-w-0">' + e(p.titulo) + '</span><span class="text-xs text-muted">' + n + " oport. · </span><b class=\"text-sm\">" + e(p.horas_mes) + " h/mês</b></li>";
    }).join("") + "</ul>" : '<p class="text-muted text-sm">Nenhum processo cadastrado.</p>';
    return secao("Por processo", corpo, '<a class="link text-sm" data-ir="#/processos">Processos</a>');
  }
  function porArea(c, lista) {
    var as = areas(c);
    var corpo = as.length ? '<ul class="flex flex-col">' + as.map(function (a) {
      var da = lista.filter(function (o) { return o.area === a.id; }), h = da.filter(function (o) { return !fechada(o); }).reduce(function (n, o) { return n + (Number(o.horas) || 0); }, 0);
      return '<li><a class="flex items-center gap-2 py-1 cursor-pointer hover:bg-base-200 rounded-field px-1" data-ir="#/oportunidades?area=' + e(a.id) + '"><span class="flex-1">' + e(a.nome) + '</span><span class="text-xs text-muted">' + (h ? h + " h/mês a ganhar · " : "") + '</span><b class="text-sm">' + da.length + "</b></a></li>";
    }).join("") + "</ul>" : '<p class="text-muted text-sm">Nenhuma área ainda.</p>';
    return secao("Por área", corpo, '<a class="link text-sm" data-ir="#/areas">Áreas</a>');
  }
  function porObjetivo(c, lista) {
    var s = c.estado, sem = lista.filter(function (o) { return !o.objetivo; }).length;
    var linhas = (vazio(c) ? [] : s.objetivos || []).map(function (g) {
      var n = lista.filter(function (o) { return o.objetivo === g.id; }).length;
      return '<li class="flex items-center gap-2 py-1">' + B.chip(g.id) + '<a class="flex-1 min-w-0 link link-hover" data-ir="#/goal/' + e(g.id) + '">' + e(g.titulo) + '</a><b class="text-sm">' + n + "</b></li>";
    }).join("");
    return secao("Por objetivo", '<ul class="flex flex-col">' + linhas + '<li class="flex items-center gap-2 py-1 text-muted"><span class="flex-1">sem objetivo ainda</span><b class="text-sm">' + sem + "</b></li></ul>");
  }
  function listaRanking(c, lista, max) {
    var r = ranking(lista).slice(0, max || 99);
    if (!r.length) return '<p class="text-muted text-sm">Nenhuma oportunidade aberta com ICE.</p>';
    return '<ol class="flex flex-col">' + r.map(function (o, i) {
      return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft first:border-0"><span class="w-5 text-muted text-sm">' + (i + 1) + "</span>" + B.chip(o.id) + '<span class="flex-1 min-w-40">' + titulo(o) + "</span>" + badgeEtapa(o.situacao) + badgeIce(o) + confirmar(o) + "</li>";
    }).join("") + "</ol>";
  }

  // ---------- quadro de oportunidades ----------
  function filtrar(c) {
    var lista = opps(c), a = c.query.area;
    return a ? lista.filter(function (o) { return o.area === a; }) : lista;
  }
  function filtroArea(c) {
    if (!c.query.area) return "";
    return '<div class="flex items-center gap-2 mb-3"><span class="text-sm text-muted">Filtrando por área:</span><a class="badge badge-primary badge-soft cursor-pointer" data-ir="#/oportunidades">' + e(nomeArea(c.estado, c.query.area)) + " ✕</a></div>";
  }
  function setas(c, o) {
    var et = etapas(c.estado), i = et.indexOf(o.situacao), h = "";
    if (i < 0) return abrir("pf-mover-" + o.id, "Mover…", "btn-ghost btn-xs");
    if (i > 0) h += '<button class="btn btn-ghost btn-xs" data-acao="pf_mover" data-id="' + e(o.id) + '" data-para="' + et[i - 1] + '" title="Voltar para ' + e(NOME[et[i - 1]]) + '">←</button>';
    if (i < et.length - 1) h += et[i + 1] === "em-andamento" && !promovida(o) ? abrir("pf-promover-" + o.id, "Promover…", "btn-ghost btn-xs") :
      '<button class="btn btn-ghost btn-xs" data-acao="pf_mover" data-id="' + e(o.id) + '" data-para="' + et[i + 1] + '" title="Avançar para ' + e(NOME[et[i + 1]]) + '">→</button>';
    return h + abrir("pf-mover-" + o.id, "Mover…", "btn-ghost btn-xs");
  }
  function cartao(c, o, modo) {
    var arrasta = modo === "quadro" ? ' draggable="true" ondragstart="event.dataTransfer.setData(\'text/plain\',\'' + sid(o.id) + '\')"' : "";
    return '<article class="card card-sm bg-base-100 border border-base-300"' + arrasta + '><div class="card-body gap-2"><div class="flex items-center gap-2">' + B.chip(o.id) + '<span class="text-xs text-muted truncate">' + e(nomeArea(c.estado, o.area)) + "</span></div>" +
      titulo(o) + '<div class="flex flex-wrap gap-1 items-center">' + badgeIce(o) + chipProc(o) + "</div>" +
      (modo === "quadro" ? '<div class="flex flex-wrap gap-1">' + setas(c, o) + confirmar(o) + "</div>" : '<div class="flex flex-wrap gap-1">' + abrir("pf-mover-" + o.id, "Mover…", "btn-ghost btn-xs") + confirmar(o) + "</div>") + "</div></article>";
  }
  function coluna(c, st, lista, modo, larga) {
    var aqui = lista.filter(function (o) { return o.situacao === st; }), on = c.query.etapa === st;
    var solta = modo === "quadro" && LATERAIS.indexOf(st) < 0 ? ' ondragover="event.preventDefault()" ondrop="event.preventDefault();Proto.fazer(\'pf_mover\',{id:event.dataTransfer.getData(\'text/plain\'),para:\'' + st + '\'})"' : "";
    return '<section class="rounded-box border ' + (on ? "border-primary" : "border-base-300") + " bg-base-200 p-2 flex flex-col gap-2 min-h-40 " + (larga || "") + '"' + solta + '><p class="text-xs uppercase tracking-wider text-muted flex items-center gap-1 px-1"><span class="flex-1">' + e(NOME[st]) + '</span><span class="badge badge-xs badge-ghost">' + aqui.length + "</span></p>" +
      (aqui.length ? aqui.map(function (o) { return cartao(c, o, modo); }).join("") : '<p class="text-xs text-muted px-1">vazio</p>') + "</section>";
  }
  function legenda() { return '<p class="text-xs text-muted mt-3">ICE em rosa = sugerido pelo agente, até você confirmar. Chip PROC- tracejado = vem de Processos. O agente só cria em Ideia.</p>'; }
  function linhaOpp(c, o, extra) {
    return '<li class="list-row items-center flex flex-wrap gap-2">' + B.chip(o.id) + '<div class="flex-1 min-w-48">' + titulo(o) + '<p class="text-xs text-muted">' + e(nomeArea(c.estado, o.area)) + (o.motivo ? " · motivo: " + e(o.motivo) : "") + "</p></div>" +
      badgeIce(o) + chipProc(o) + (extra || "") + "</li>";
  }

  // ---------- registro ----------
  function campoLer(rot, valor, nota) { return '<div><p class="text-xs text-muted">' + e(rot) + "</p><p>" + valor + "</p>" + (nota ? '<p class="text-xs text-muted">' + e(nota) + "</p>" : "") + "</div>"; }
  function objetivoHtml(c, o) { var g = acharObj(c.estado, o.objetivo); return g ? B.chip(g.id) + ' <a class="link link-hover" data-ir="#/goal/' + e(g.id) + '">' + e(g.titulo) + "</a>" : '<span class="text-muted">sem objetivo</span>'; }
  function horasHtml(o) { return o.horas != null && o.horas !== "" ? e(o.horas) + " h/mês" : '<span class="text-muted">não declarado</span>'; }
  function processoHtml(c, o) {
    var p = acharProc(c.estado, o.processo);
    return p ? chipProc(o) + " " + e(p.titulo) + ' · <span class="text-muted">' + e(B.pessoa(p.dono)) + " · " + e(p.horas_mes) + " h/mês</span>" : '<span class="text-muted">sem processo ligado</span>';
  }
  function campos(c, o) {
    var d = det(c.estado, o.id);
    return '<div class="flex flex-col gap-3">' + campoLer("Problema", e(o.problema || "—")) + (d.sugestao ? campoLer("Sugestão", e(d.sugestao)) : "") +
      '<div class="grid grid-cols-2 gap-3">' + campoLer("Área", e(nomeArea(c.estado, o.area))) + campoLer("Tipo", e(o.tipo || "—")) +
      campoLer("Objetivo", objetivoHtml(c, o)) + campoLer("Horas por mês a ganhar", horasHtml(o), "declarado; nunca estimado pelo agente") + "</div>" +
      (B.ligada("processes") ? '<div class="rounded-box border border-dashed border-base-300 p-3">' + campoLer("Processo", processoHtml(c, o), "campo de Processos (enhances)") + "</div>" : "") +
      ((d.pessoas || []).length ? campoLer("Pessoas", d.pessoas.map(pessoaLink).join(", ")) : "") +
      ((d.fontes || []).length ? campoLer("Fontes", d.fontes.map(B.chip).join(" ")) : "") + "</div>";
  }
  function historico(c, o) {
    var h = (c.estado.pf_historico || []).filter(function (x) { return x.opp === o.id; }).slice().reverse().sort(function (a, b) { return b.dia - a.dia; });
    if (!h.length) return '<p class="text-muted text-sm">Nada registrado ainda.</p>';
    return '<ul class="flex flex-col">' + h.map(function (x) {
      return '<li class="py-2 border-t border-line-soft first:border-0"><p class="text-xs text-muted">' + e(B.data(x.dia)) + " · " + e(x.quem) + (x.fonte ? " · " : "") + "</p>" + (x.fonte ? B.chip(x.fonte) : "") + "<p>" + e(x.texto) + "</p></li>";
    }).join("") + "</ul>";
  }
  function docsHtml(c, alvo) {
    var ds = docsDe(c.estado, alvo);
    return ds.length ? '<ul class="flex flex-col gap-1">' + ds.map(function (d) { return '<li class="flex items-center gap-2"><span class="badge badge-sm badge-ghost">' + e(d.tipo) + "</span>" + e(d.titulo) + "</li>"; }).join("") + "</ul>" : '<p class="text-muted text-sm">Nenhum documento ligado.</p>';
  }
  function blocoDrive(c, o) {
    if (!B.ligada("opportunity_drive") || !B.ligada("google")) return "";
    var p = pastaDe(c.estado, o.id);
    if (!p) return '<p class="text-sm text-muted">Esta oportunidade ainda não tem pasta no Drive. O Auto-sync cria a pasta e o one-pager pelo seu agente.</p>';
    var renomear = p.situacao === "aberta" && p.nome !== esperado(o) && !fechada(o);
    return '<div class="flex flex-col gap-2"><p class="font-medium">' + e(p.nome) + "</p>" +
      '<p class="text-xs text-muted">one-pager · Fontes (' + e(p.fontes) + " documento" + (p.fontes === 1 ? "" : "s") + ") · " + (p.situacao === "aberta" ? "sincronizado " + e(B.relativo(p.sincronizada)) : p.situacao === "lixeira" ? "na lixeira do Drive (30 dias)" : "fechada") + "</p>" +
      (renomear ? '<div class="alert alert-soft alert-warning py-2 text-sm"><span>O título mudou: a pasta e o one-pager esperam a renomeação.</span><a class="link" data-ir="#/drive-pastas">Pastas no Drive</a></div>' : "") +
      rotulo("Resumo (do Brain)") + '<p class="text-sm">Duas tabelas que o Brain reescreve quando a oportunidade muda: estágio, ICE, horas e objetivo.</p>' +
      rotulo("Detalhamento (dos editores)") + '<p class="text-sm">O agente escreveu uma vez; agora só deixa sugestões no documento.</p>' +
      '<div class="flex flex-wrap gap-2"><button class="btn btn-sm" data-acao="pf_abrir_drive" data-id="' + e(o.id) + '">Abrir no Drive</button><button class="btn btn-ghost btn-sm" data-acao="pf_sincronizar" data-id="' + e(o.id) + '">Sincronizar agora</button></div></div>';
  }
  function blocoPromocao(c, o) {
    if (o.promovida) return '<p class="text-sm">Promovida: virou ' + B.chip(o.promovida) + " no Planejamento.</p>";
    if (promovida(o)) return '<p class="text-sm">Já está em execução no plano.</p>';
    if (fechada(o)) return '<p class="text-sm text-muted">Fechada: não se promove.</p>';
    return '<p class="text-sm">Promover cria um projeto sob ' + (o.objetivo ? e(o.objetivo) : "um objetivo") + ", liga esta oportunidade a ele e a move para Em andamento. Você vê o que muda e dá o motivo.</p>";
  }
  function acoesRegistro(c, o) {
    var pode = !promovida(o) && !fechada(o);
    return (pode ? abrir("pf-promover-" + o.id, "Promover a projeto", "btn-primary btn-sm") : "") + abrir("pf-mover-" + o.id, "Mudar estágio", "btn-sm") + abrir("pf-editar-" + o.id, "Editar " + B.kbd("e"), "btn-ghost btn-sm");
  }
  function migalha(o) { return '<div class="breadcrumbs text-sm py-0 mb-1"><ul><li><a data-ir="#/portfolio">Portfólio</a></li><li><a data-ir="#/oportunidades">Oportunidades</a></li><li>' + e(o ? o.id : "") + "</li></ul></div>"; }
  function subRegistro(c, o) { return (NOME[o.situacao] || o.situacao) + " · " + nomeArea(c.estado, o.area) + (quad(o) ? " · " + quad(o) : "") + (o.motivo ? " · motivo: " + o.motivo : ""); }
  function registro(c, corpo, opts) {
    var id = c.params[0] || "", o = vazio(c) ? null : acharOpp(c.estado, id);
    opts = opts || {};
    if (!o) return pagina(c, { ext: "opportunities", titulo: "Oportunidade", semAbas: true, antes: migalha(null), corpo: function () {
      return vazioCard(id ? id + " não está no Portfólio" : "Nenhuma oportunidade aberta", "Ela pode ter sido criada em outra instalação, ou o Portfólio ainda está vazio.", '<a class="btn btn-sm" data-ir="#/oportunidades">Ver o quadro</a>');
    } });
    return pagina(c, { ext: "opportunities", titulo: o.id + " · " + o.titulo, sub: subRegistro(c, o), semAbas: true, antes: migalha(o), largura: opts.largura,
      acoes: opts.semAcoes ? "" : acoesRegistro(c, o),
      corpo: function () { return corpo(o) + dialogosOpp(c, o) + dialogo("pf-editar-" + o.id, "Editar " + o.id, formEditar(c, o)); } });
  }

  // ---------- matriz ----------
  function ponto(o, href, sel) {
    return '<a class="badge badge-sm font-mono cursor-pointer ' + (o.sugerida ? "badge-outline text-sug-score" : "badge-neutral") + (sel ? " ring-2 ring-primary" : "") + '" title="' + e(o.id + " · " + o.titulo + " · ICE " + ice(o)) + '" data-ir="' + e(href) + '">' + e(o.id) + "</a>";
  }
  function plano(c, lista, hrefDe, sel) {
    var h = '<div class="overflow-x-auto"><div class="min-w-[30rem]"><div class="grid grid-cols-[1.25rem_repeat(5,minmax(0,1fr))] gap-1">';
    var cantos = { "5-1": "aposta", "5-5": "ganho rápido", "1-1": "evitar", "1-5": "preencher depois" };
    for (var i = 5; i >= 1; i--) {
      h += '<div class="text-xs text-muted flex items-center justify-center">' + i + "</div>";
      for (var f = 1; f <= 5; f++) {
        var aqui = lista.filter(function (o) { return o.i === i && o.e === f; }), canto = cantos[i + "-" + f];
        h += '<div class="' + QUADS[quadDe(i, f)].fundo + ' rounded-field min-h-14 p-1 flex flex-col gap-1">' + (canto ? '<span class="text-2xs uppercase tracking-wider text-muted">' + e(canto) + "</span>" : "") +
          '<div class="flex flex-wrap gap-1">' + aqui.map(function (o) { return ponto(o, hrefDe(o), sel === o.id); }).join("") + "</div></div>";
      }
    }
    h += "<div></div>" + [1, 2, 3, 4, 5].map(function (f) { return '<div class="text-xs text-muted text-center">' + f + "</div>"; }).join("") + "</div>";
    return h + '<div class="flex justify-between text-xs text-muted mt-1"><span>↑ impacto</span><span>facilidade →</span></div></div></div>';
  }
  function semIce(c, lista) {
    var s = lista.filter(function (o) { return !fechada(o) && !temIce(o); });
    return s.length ? '<p class="text-sm text-muted">Sem ICE (fora da matriz): ' + s.map(function (o) { return B.chip(o.id); }).join(" ") + "</p>" : "";
  }
  function noPlano(c) { return opps(c).filter(function (o) { return !fechada(o) && temIce(o); }); }

  // ---------- processos ----------
  function formula(c, p) { var x = execs(c.estado, p); return e(p.minutos) + " min × " + e(x.vezes) + " vezes/mês × " + e(x.n) + " executor" + (x.n > 1 ? "es" : "") + " = " + e(p.horas_mes) + " h/mês"; }
  function maturidade(p, botoes) {
    if (!botoes) return '<span class="inline-flex items-center gap-1"><progress class="progress w-12" value="' + e(p.maturidade) + '" max="5"></progress><span class="text-xs text-muted">' + e(p.maturidade) + " de 5</span></span>";
    return '<div class="join">' + [1, 2, 3, 4, 5].map(function (n) {
      return '<button class="join-item btn btn-xs' + (n === p.maturidade ? " btn-neutral" : "") + '" data-acao="pf_maturidade" data-id="' + e(p.id) + '" data-nivel="' + n + '" title="Maturidade ' + n + ' de 5">' + n + "</button>";
    }).join("") + "</div>";
  }
  function oppsDoProc(c, p) {
    if (!B.ligada("opportunities")) return "";
    var os = opps(c).filter(function (o) { return o.processo === p.id; });
    return os.length ? os.map(function (o) { return B.chip(o.id); }).join(" ") : '<span class="text-muted text-sm">nenhuma</span>';
  }
  function detalheProc(c, p) {
    return '<div class="flex flex-col gap-3"><div class="flex flex-wrap items-center gap-2"><span class="badge badge-sm badge-ghost font-mono">' + e(p.id) + '</span><h2 class="text-lg font-semibold">' + e(p.titulo) + "</h2></div>" +
      '<div class="grid grid-cols-2 gap-3">' + campoLer("Área", e(nomeArea(c.estado, p.area))) + campoLer("Dono", pessoaLink(p.dono)) + campoLer("Frequência", e(p.recorrencia) + " · " + e(p.minutos) + " min") + campoLer("Executores", e(execs(c.estado, p).quem)) + "</div>" +
      campoLer("Horas por mês", "<b>" + e(p.horas_mes) + " h</b>", "fórmula da extensão: " + formula(c, p)) +
      '<div><p class="text-xs text-muted mb-1">Maturidade</p>' + maturidade(p, true) + "</div>" +
      '<div><p class="text-xs text-muted mb-1">Documentos</p>' + docsHtml(c, p.id) + "</div>" +
      (B.ligada("opportunities") ? '<div><p class="text-xs text-muted mb-1">Oportunidades</p>' + oppsDoProc(c, p) + "</div>" : "") + "</div>";
  }
  function dlgNovoProc(c) {
    var donos = [["voce", "Você"]].concat((c.estado.contatos || []).map(function (p) { return [p.id, p.nome]; }));
    return dialogo("pf-novo-proc", "Novo processo", '<form class="flex flex-col gap-3" data-acao="pf_novo_processo">' +
      campo("Nome", '<input name="titulo" class="input input-sm w-full" required placeholder="Ex.: Recebimento de insumos">') +
      '<div class="grid sm:grid-cols-2 gap-3">' + campo("Área", selArea(c)) + campo("Dono", '<select name="dono" class="select select-sm w-full">' + donos.map(function (d) { return '<option value="' + e(d[0]) + '">' + e(d[1]) + "</option>"; }).join("") + "</select>") +
      campo("Frequência", '<select name="recorrencia" class="select select-sm w-full"><option>diária</option><option>semanal</option><option>mensal</option></select>') +
      campo("Duração (min)", '<input name="minutos" type="number" min="1" class="input input-sm w-full" value="60">') +
      campo("Executores", '<input name="executores" type="number" min="1" class="input input-sm w-full" value="1">') + "</div>" +
      '<p class="text-xs text-muted">As horas por mês são calculadas: duração × vezes por mês × executores.</p><div><button class="btn btn-primary btn-sm">Criar processo</button></div></form>');
  }
  function btnNovoProc() { return abrir("pf-novo-proc", "Novo processo " + B.kbd("n"), "btn-primary btn-sm"); }
  function semProcs(c) {
    return vazioCard(vazio(c) ? "Nenhum processo ainda" : "Nenhum processo cadastrado", "Processos são as rotinas que se repetem: a fornada, o balcão, o fechamento. Cadastre um e veja para onde o tempo vai.", btnNovoProc());
  }
  function procAtual(c, lista) { return lista.find(function (p) { return p.id === c.query.proc; }); }
  function paginaProc(c, corpo) {
    return pagina(c, { ext: "processes", ativa: "processos", sub: "Onde o tempo vai: as rotinas da operação e as horas por mês", acoes: btnNovoProc(), corpo: function () {
      var ps = procs(c);
      return (ps.length ? corpo(ps) : semProcs(c)) + dlgNovoProc(c);
    } });
  }

  // ---------- mapa ----------
  function chipMapa(o) { return '<a class="flex flex-wrap items-center gap-1 rounded-field border border-base-300 bg-base-100 px-2 py-1 cursor-pointer hover:bg-base-200" data-ir="#/oportunidade/' + e(o.id) + '"><span class="font-mono text-xs">' + e(o.id) + '</span><span class="text-sm">' + e(o.titulo) + "</span>" + badgeEtapa(o.situacao) + "</a>"; }
  function exportar(c, barra) {
    var s = c.estado, ult = (s.pf_exportacoes || [])[(s.pf_exportacoes || []).length - 1], google = B.ligada("google");
    var form = '<form class="flex ' + (barra ? "flex-wrap items-end" : "flex-col") + ' gap-3" data-acao="pf_exportar">' +
      '<fieldset class="fieldset"><legend class="fieldset-legend">Formato</legend><select name="formato" class="select select-sm"><option>HTML interativo</option><option>Markdown</option><option>HTML e Markdown</option></select></fieldset>' +
      '<fieldset class="fieldset"><legend class="fieldset-legend">Destino</legend><label class="label text-sm"><input type="checkbox" class="toggle toggle-sm" name="local" checked> Pasta local</label>' +
      '<label class="label text-sm"><input type="checkbox" class="toggle toggle-sm" name="drive"' + (google ? "" : " disabled") + "> Google Drive (pelo agente)" + (google ? "" : " · ligue Google pelo agente") + "</label></fieldset>" +
      '<div><button class="btn btn-primary btn-sm">Exportar mapa</button></div></form>';
    var info = (ult ? '<p class="text-xs text-muted">Último: ' + e(ult.arquivo) + " · " + e(B.data(ult.dia)) + " · " + e(ult.destinos.join(" e ")) + ' · <button class="link" data-acao="pf_desfazer_exportacao">Desfazer</button></p>' : "") +
      '<p class="text-xs text-muted">Arquivo único, abre sem internet, para quem não usa o Brain: sem jargão, códigos só na seção de fontes. Sem rascunhos, nada de “observando”. Um novo substitui o anterior.</p>';
    return { form: form, info: info };
  }
  function semMapa(c) { return opps(c).length ? "" : semOpps(c); }
  function porAreaMapa(c) {
    var lista = opps(c), ps = procs(c);
    return areas(c).map(function (a) {
      var pa = ps.filter(function (p) { return p.area === a.id; }), oa = lista.filter(function (o) { return o.area === a.id; });
      var soltas = oa.filter(function (o) { return !o.processo || !B.ligada("processes") || !pa.some(function (p) { return p.id === o.processo; }); });
      return { a: a, procs: pa.map(function (p) { return { p: p, os: oa.filter(function (o) { return o.processo === p.id; }) }; }), soltas: soltas, todas: oa };
    });
  }

  // ---------- pastas no Drive ----------
  function pendencias(c) {
    var s = c.estado;
    if (vazio(c) || !B.ligada("opportunity_drive")) return [];
    return (s.pf_pastas || []).map(function (p) {
      var o = acharOpp(s, p.opp);
      if (!o || p.situacao !== "aberta" || p.adiada) return null;
      if (fechada(o)) return { tipo: o.situacao === "entregue" ? "done" : "lixeira", p: p, o: o };
      if (p.nome !== esperado(o)) return { tipo: "renomear", p: p, o: o };
      return null;
    }).filter(Boolean).sort(function (a, b) { return (a.tipo === "renomear") - (b.tipo === "renomear"); });
  }
  function adiadas(c) { return vazio(c) ? [] : (c.estado.pf_pastas || []).filter(function (p) { return p.adiada; }); }
  function pedido(it) {
    var novo = esperado(it.o);
    if (it.tipo === "done") return ["drive.files.update  pasta “" + it.p.nome + "”  name=“[Done] " + novo + "”", "drive.files.update  one-pager “" + it.p.nome + "”  name=“[Done] " + novo + "”", "Desfazer: tirar o prefixo [Done]"];
    if (it.tipo === "lixeira") return ["drive.files.update  pasta “" + it.p.nome + "”  trashed=true", "Desfazer: restaurar da lixeira (até 30 dias)"];
    return ["drive.files.update  pasta “" + it.p.nome + "”  name=“" + novo + "”", "drive.files.update  one-pager “" + it.p.nome + "”  name=“" + novo + "”"];
  }
  function digest(it) { var t = pedido(it).join("|"), h = 0; for (var i = 0; i < t.length; i++) { h = ((h << 5) - h + t.charCodeAt(i)) | 0; } return ("0000000" + (h >>> 0).toString(16)).slice(-8); }
  function oQue(it) {
    return it.tipo === "done" ? "entregue → prefixo [Done] na pasta e no one-pager" : it.tipo === "lixeira" ? "descartada → a pasta vai para a lixeira do Drive (30 dias)" : "o título mudou → renomear a pasta e o one-pager";
  }
  function payload(it) { return '<pre class="rounded-box bg-base-200 p-3 font-mono text-xs whitespace-pre-wrap break-words">' + pedido(it).map(e).join("\n") + "</pre>"; }
  function botoesPedido(it, compacto) {
    var dg = digest(it), base = ' data-opp="' + e(it.o.id) + '" data-digest="' + dg + '"';
    var sim = it.tipo === "renomear" ? '<button class="btn btn-primary btn-sm"' + base + ' data-acao="pf_renomear_pasta">Renomear</button>' : '<button class="btn btn-primary btn-sm"' + base + ' data-acao="pf_fechar_pasta">Aprovar e aplicar agora</button>';
    return (compacto ? "" : '<p class="text-xs text-muted">' + (it.tipo === "renomear" ? "Sem portão próprio: mantém o Drive em linha com o Brain, só em sessão interativa · pedido " + dg : "Porta Pastas no Drive · você aprova exatamente isto (digest " + dg + ")") + "</p>") +
      '<div class="flex flex-wrap gap-2">' + sim + '<button class="btn btn-ghost btn-sm" data-acao="pf_adiar_pasta" data-opp="' + e(it.o.id) + '">Agora não</button></div>';
  }
  function cartaoPedido(it) {
    return '<article class="card bg-base-100 border ' + (it.tipo === "renomear" ? "border-base-300" : "border-primary/40") + '"><div class="card-body gap-2"><div class="flex flex-wrap items-center gap-2">' + B.chip(it.o.id) + titulo(it.o, "font-semibold") + badgeEtapa(it.o.situacao) + "</div>" +
      '<p class="text-sm">' + e(oQue(it)) + "</p>" + payload(it) + botoesPedido(it) + "</div></article>";
  }
  function executor(c) {
    var ult = (c.estado.pf_porta || [])[(c.estado.pf_porta || []).length - 1];
    var passos = ["Iniciar o agente só com as ferramentas desta porta", ult ? ult.acao : "Aplicar o pedido aprovado no Drive", "Ler de volta e comparar com o pedido"];
    return secao("Executor de portas (Core)", '<ul class="steps steps-vertical">' + passos.map(function (p) { return '<li class="step' + (ult ? " step-primary" : "") + '">' + e(p) + "</li>"; }).join("") + "</ul>" +
      '<p class="text-xs text-muted">' + (ult ? "Último pedido: " + e(ult.opp) + " · lido de volta e conferido · " + e(ult.hora) : "A cada aprovação, o Core inicia o agente restrito às ferramentas da porta, grava a saída e guarda o resultado.") + "</p>");
  }
  function cabDrive() { return "Raiz: Drive › Forno & Farinha › Oportunidades · sessão interativa (o Auto-sync nunca fecha pastas)"; }
  function extrasDrive(c) {
    var s = c.estado, ad = adiadas(c), lix = vazio(c) ? [] : (s.pf_pastas || []).filter(function (p) { return p.situacao === "lixeira"; });
    return (ad.length ? '<div class="flex flex-col gap-1">' + rotulo("Para depois") + ad.map(function (p) { return '<p class="flex flex-wrap items-center gap-2 text-sm">' + B.chip(p.opp) + "<span>" + e(p.nome) + '</span><button class="btn btn-ghost btn-xs" data-acao="pf_trazer_pasta" data-opp="' + e(p.opp) + '">Trazer de volta</button></p>'; }).join("") + "</div>" : "") +
      (lix.length ? '<div class="flex flex-col gap-1">' + rotulo("Na lixeira do Drive") + lix.map(function (p) { return '<p class="flex flex-wrap items-center gap-2 text-sm">' + B.chip(p.opp) + "<span>" + e(p.nome) + '</span><button class="btn btn-ghost btn-xs" data-acao="pf_restaurar_pasta" data-opp="' + e(p.opp) + '">Restaurar (Desfazer)</button></p>'; }).join("") + "</div>" : "");
  }
  function nadaDrive(c) {
    if (vazio(c)) return vazioCard("Nenhuma pasta ainda", "Quando houver oportunidades, o seu agente cria uma pasta e um one-pager para cada uma, e o que pedir a sua aprovação aparece aqui.", '<a class="btn btn-sm" data-ir="#/oportunidades">Ver oportunidades</a>');
    return vazioCard("Nada para fechar nem renomear", "Quando você entregar ou descartar uma oportunidade, ou mudar o título dela, o pedido ao Drive aparece aqui para você aprovar.", '<a class="btn btn-sm" data-ir="#/oportunidades">Ir ao quadro</a>');
  }
  function paginaDrive(c, corpo) {
    return pagina(c, { ext: "opportunity_drive", ativa: "drive-pastas", titulo: "Pastas no Drive", sub: cabDrive(), corpo: function () {
      var its = pendencias(c);
      return (its.length ? corpo(its) : nadaDrive(c) + '<div class="mt-4 flex flex-col gap-4">' + extrasDrive(c) + "</div>");
    } });
  }

  // ---------- ações em JS no navegador (abrir diálogos) ----------
  window.PF = {
    abrir: function (id, para) {
      var d = document.getElementById(id); if (!d) return;
      if (para) { var sel = d.querySelector('select[name="para"]'); if (sel) sel.value = para; }
      d.showModal();
    },
    mudou: function (sel, id) {
      var v = sel.value, antes = sel.getAttribute("data-atual") || v;
      if (v === "em-espera" || v === "descartada") { sel.value = antes; PF.abrir("pf-mover-" + id, v); return; }
      if (v === "em-andamento" && document.getElementById("pf-promover-" + id)) { sel.value = antes; PF.abrir("pf-promover-" + id); return; }
      sel.form.requestSubmit();
    }
  };

  // =====================================================================================================
  // Telas
  // =====================================================================================================
  var SUB = "Oportunidades de melhoria e os processos que elas tocam";

  Proto.tela("portfolio", {
    titulo: "Portfólio · Visão geral",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Painel em duas colunas", porque: "Na revisão semanal, o funil à esquerda e os cortes (processo, área, objetivo) à direita: tudo numa olhada, como no desenho.", render: function (c) {
        return pagina(c, { ext: "opportunities", ativa: "portfolio", sub: SUB, acoes: btnNova(), corpo: function () {
          var l = opps(c); if (!l.length) return semOpps(c);
          return '<div class="flex flex-col gap-4">' + kpis(c, l) + '<div class="grid lg:grid-cols-2 gap-4">' + secao("Funil", funil(c, l), '<a class="link text-sm" data-ir="#/oportunidades">Quadro</a>') +
            '<div class="flex flex-col gap-4">' + porProcesso(c, l) + porArea(c, l) + porObjetivo(c, l) + "</div></div></div>";
        } });
      } },
      b: { nome: "Funil na largura toda", porque: "O funil é a pergunta da semana (o que andou, o que travou): vira uma faixa de estágios clicáveis no topo, e os cortes ficam em três cartões iguais abaixo.", render: function (c) {
        return pagina(c, { ext: "opportunities", ativa: "portfolio", sub: SUB, acoes: btnNova(), largura: "max-w-7xl", corpo: function () {
          var l = opps(c); if (!l.length) return semOpps(c);
          return '<div class="flex flex-col gap-4">' + kpis(c, l) + secao("Funil", funilFaixa(c, l), '<a class="link text-sm" data-ir="#/oportunidades">Quadro</a>') +
            '<div class="grid md:grid-cols-2 xl:grid-cols-3 gap-4">' + porArea(c, l) + porObjetivo(c, l) + porProcesso(c, l) + "</div></div>";
        } });
      } },
      c: { nome: "O que atacar primeiro", porque: "Abre no ranking por ICE, com o confirmar ali mesmo: a revisão vira decidir a próxima melhoria; funil e números ficam na lateral.", render: function (c) {
        return pagina(c, { ext: "opportunities", ativa: "portfolio", sub: SUB, acoes: btnNova(), corpo: function () {
          var l = opps(c); if (!l.length) return semOpps(c);
          return '<div class="grid lg:grid-cols-[minmax(0,1.7fr)_minmax(0,1fr)] gap-4"><div class="flex flex-col gap-4">' + secao("Ranking por ICE", listaRanking(c, l) + semIce(c, l), '<a class="link text-sm" data-ir="#/matriz">Matriz</a>') + porObjetivo(c, l) + "</div>" +
            '<div class="flex flex-col gap-4">' + kpis(c, l, true) + secao("Funil", funil(c, l)) + porArea(c, l) + porProcesso(c, l) + "</div></div>";
        } });
      } },
      d: { nome: "Uma faixa por área", porque: "Para quem pensa a operação por área: cada área mostra o próprio funil, os processos e as horas, e as oportunidades dela.", render: function (c) {
        return pagina(c, { ext: "opportunities", ativa: "portfolio", sub: SUB, acoes: btnNova(), corpo: function () {
          var l = opps(c); if (!l.length) return semOpps(c);
          return '<div class="flex flex-col gap-4">' + kpis(c, l) + porAreaMapa(c).map(function (x) {
            var mini = '<div class="flex flex-wrap gap-1">' + etapas(c.estado).concat(LATERAIS).filter(function (st) { return contar(x.todas, st); }).map(function (st) {
              return '<a class="badge badge-sm badge-soft cursor-pointer" data-ir="#/oportunidades?area=' + e(x.a.id) + '">' + e(NOME[st]) + " " + contar(x.todas, st) + "</a>";
            }).join("") + "</div>";
            var hp = x.procs.reduce(function (n, y) { return n + (Number(y.p.horas_mes) || 0); }, 0);
            return secao(x.a.nome, mini + (B.ligada("processes") && x.procs.length ? '<p class="text-sm">' + x.procs.map(function (y) { return '<a class="badge badge-sm badge-dash font-mono cursor-pointer" data-ir="#/processos?proc=' + e(y.p.id) + '">' + e(y.p.id) + "</a> " + e(y.p.titulo); }).join(" · ") + ' · <b>' + hp + " h/mês</b></p>" : "") +
              (x.todas.length ? '<ul class="list">' + x.todas.map(function (o) { return linhaOpp(c, o, badgeEtapa(o.situacao)); }).join("") + "</ul>" : '<p class="text-sm text-muted">Nenhuma oportunidade nesta área.</p>'),
              '<a class="link text-sm" data-ir="#/oportunidades?area=' + e(x.a.id) + '">No quadro</a>');
          }).join("") + porObjetivo(c, l) + "</div>";
        } });
      } },
      e: { nome: "Uma coluna que abre e fecha", porque: "No celular, os números em lista e cada corte numa seção que abre: o funil já vem aberto, o resto só quando precisar.", render: function (c) {
        return pagina(c, { ext: "opportunities", ativa: "portfolio", sub: SUB, acoes: btnNova(), largura: "max-w-3xl", corpo: function () {
          var l = opps(c); if (!l.length) return semOpps(c);
          function dobra(t, html, aberto) { return '<details class="collapse collapse-arrow bg-base-100 border border-base-300"' + (aberto ? " open" : "") + '><summary class="collapse-title font-semibold">' + e(t) + '</summary><div class="collapse-content">' + html + "</div></details>"; }
          return '<div class="flex flex-col gap-3">' + kpis(c, l, true) + dobra("Funil", funil(c, l), true) + dobra("Ranking por ICE", listaRanking(c, l, 5)) + porArea(c, l) + porObjetivo(c, l) + porProcesso(c, l) + "</div>";
        } });
      } }
    }
  });

  Proto.tela("oportunidades", {
    titulo: "Oportunidades (quadro)",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Quadro com faixa lateral", porque: "Os sete estágios lado a lado, com setas e arrastar para mover; em espera e descartada numa faixa embaixo, com o motivo à vista.", render: function (c) {
        return pagina(c, { ext: "opportunities", ativa: "oportunidades", sub: "Quadro por estágio", acoes: btnNova(), largura: "max-w-none", corpo: function () {
          var l = filtrar(c); if (!opps(c).length) return semOpps(c);
          var lat = l.filter(function (o) { return LATERAIS.indexOf(o.situacao) >= 0; });
          return filtroArea(c) + '<div class="overflow-x-auto pb-2"><div class="grid grid-flow-col auto-cols-[15rem] gap-3">' + etapas(c.estado).map(function (st) { return coluna(c, st, l, "quadro"); }).join("") + "</div></div>" +
            secao("Fora do fluxo", lat.length ? '<ul class="list">' + lat.map(function (o) { return linhaOpp(c, o, badgeEtapa(o.situacao) + abrir("pf-mover-" + o.id, "Mover…", "btn-ghost btn-xs")); }).join("") + "</ul>" : '<p class="text-sm text-muted">Nada em espera ou descartado.</p>') +
            legenda() + dialogos(c, l);
        } });
      } },
      b: { nome: "Lista agrupada por estágio", porque: "Mais denso que o quadro e igual no celular: um bloco por estágio, uma linha por oportunidade, o Mover no fim da linha.", render: function (c) {
        return pagina(c, { ext: "opportunities", ativa: "oportunidades", sub: "Quadro por estágio", acoes: btnNova(), largura: "max-w-4xl", corpo: function () {
          var l = filtrar(c); if (!opps(c).length) return semOpps(c);
          return filtroArea(c) + '<div class="flex flex-col gap-4">' + etapas(c.estado).concat(LATERAIS).map(function (st) {
            var aqui = l.filter(function (o) { return o.situacao === st; });
            return '<section class="flex flex-col gap-1"><p class="text-xs uppercase tracking-wider ' + (c.query.etapa === st ? "text-primary" : "text-muted") + '">' + e(NOME[st]) + " · " + aqui.length + "</p>" +
              (aqui.length ? '<ul class="list bg-base-100 rounded-box border border-base-300">' + aqui.map(function (o) { return linhaOpp(c, o, setas(c, o) + confirmar(o)); }).join("") + "</ul>" : "") + "</section>";
          }).join("") + "</div>" + legenda() + dialogos(c, l);
        } });
      } },
      c: { nome: "Laterais como colunas", porque: "Em espera e descartada viram duas colunas à direita, separadas do fluxo; os cartões ficam curtos e tudo se move por um só botão.", render: function (c) {
        return pagina(c, { ext: "opportunities", ativa: "oportunidades", sub: "Quadro por estágio", acoes: btnNova(), largura: "max-w-none", corpo: function () {
          var l = filtrar(c); if (!opps(c).length) return semOpps(c);
          return filtroArea(c) + '<div class="overflow-x-auto pb-2"><div class="flex gap-2 min-w-max">' + etapas(c.estado).map(function (st) { return coluna(c, st, l, "curto", "w-52"); }).join("") +
            '<div class="divider divider-horizontal mx-0"></div>' + LATERAIS.map(function (st) { return coluna(c, st, l, "curto", "w-52 bg-base-100"); }).join("") + "</div></div>" + legenda() + dialogos(c, l);
        } });
      } },
      d: { nome: "Um estágio por vez", porque: "Abas por estágio com a contagem e, no estágio aberto, cartões grandes com o problema e o próximo passo, bom para triar no celular.", render: function (c) {
        return pagina(c, { ext: "opportunities", ativa: "oportunidades", sub: "Quadro por estágio", acoes: btnNova(), largura: "max-w-4xl", corpo: function () {
          var l = filtrar(c); if (!opps(c).length) return semOpps(c);
          var todas = etapas(c.estado).concat(LATERAIS);
          var atual = todas.indexOf(c.query.etapa) >= 0 ? c.query.etapa : (todas.find(function (st) { return contar(l, st); }) || "ideia");
          var aqui = l.filter(function (o) { return o.situacao === atual; });
          return filtroArea(c) + '<div class="overflow-x-auto mb-4"><div role="tablist" class="tabs tabs-box tabs-sm flex-nowrap w-max">' + todas.map(function (st) {
            return '<a role="tab" class="tab whitespace-nowrap' + (st === atual ? " tab-active" : "") + '" data-ir="#/oportunidades?etapa=' + st + (c.query.area ? "&area=" + e(c.query.area) : "") + '">' + e(NOME[st]) + " " + contar(l, st) + "</a>";
          }).join("") + "</div></div>" +
            (aqui.length ? '<div class="flex flex-col gap-3">' + aqui.map(function (o) {
              var et = etapas(c.estado), i = et.indexOf(o.situacao), prox = i >= 0 && i < et.length - 1 ? et[i + 1] : null;
              var avancar = !prox ? "" : prox === "em-andamento" && !promovida(o) ? abrir("pf-promover-" + o.id, "Promover a projeto", "btn-sm") : '<button class="btn btn-sm" data-acao="pf_mover" data-id="' + e(o.id) + '" data-para="' + prox + '">Avançar para ' + e(NOME[prox]) + "</button>";
              return '<article class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><div class="flex flex-wrap items-center gap-2">' + B.chip(o.id) + titulo(o, "font-semibold") + "</div>" +
                '<p class="text-sm"><span class="text-muted">Problema:</span> ' + e(o.problema || "—") + "</p>" + (o.motivo ? '<p class="text-sm"><span class="text-muted">Motivo:</span> ' + e(o.motivo) + "</p>" : "") +
                '<div class="flex flex-wrap items-center gap-1">' + badgeIce(o) + chipProc(o) + '<span class="text-xs text-muted">' + e(nomeArea(c.estado, o.area)) + (o.horas != null ? " · " + e(o.horas) + " h/mês a ganhar" : "") + "</span></div>" +
                '<div class="flex flex-wrap gap-2">' + avancar + abrir("pf-mover-" + o.id, "Mudar estágio…", "btn-ghost btn-sm") + confirmar(o) + "</div></div></article>";
            }).join("") + "</div>" : '<p class="text-muted">Nenhuma oportunidade em ' + e(NOME[atual]) + ".</p>") + legenda() + dialogos(c, l);
        } });
      } },
      e: { nome: "Tabela por ICE", porque: "Para priorizar de uma vez: uma tabela da maior nota para a menor, com o estágio trocado na própria linha.", render: function (c) {
        return pagina(c, { ext: "opportunities", ativa: "oportunidades", sub: "Quadro por estágio", acoes: btnNova(), corpo: function () {
          var l = filtrar(c); if (!opps(c).length) return semOpps(c);
          var ord = l.slice().sort(function (a, b) { return ice(b) - ice(a); }), proc = B.ligada("processes");
          if (c.query.etapa) ord = ord.filter(function (o) { return o.situacao === c.query.etapa; });
          return filtroArea(c) + (c.query.etapa ? '<div class="flex items-center gap-2 mb-3"><span class="text-sm text-muted">Estágio:</span><a class="badge badge-primary badge-soft cursor-pointer" data-ir="#/oportunidades">' + e(NOME[c.query.etapa] || c.query.etapa) + " ✕</a></div>" : "") +
            '<div class="overflow-x-auto bg-base-100 border border-base-300 rounded-box"><table class="table table-sm"><thead><tr><th>Código</th><th>Oportunidade</th><th>Estágio</th><th>Área</th><th>ICE</th>' + (proc ? "<th>Processo</th>" : "") + "<th>Horas/mês</th></tr></thead><tbody>" +
            ord.map(function (o) {
              return "<tr><td>" + B.chip(o.id) + "</td><td>" + titulo(o) + (o.motivo ? '<p class="text-xs text-muted">' + e(o.motivo) + "</p>" : "") + '</td><td><form data-acao="pf_mover" data-id="' + e(o.id) + '"><select name="para" class="select select-xs" data-atual="' + e(o.situacao) + '" onchange="PF.mudou(this,\'' + sid(o.id) + '\')">' +
                etapas(c.estado).concat(LATERAIS).map(function (st) { return '<option value="' + st + '"' + (st === o.situacao ? " selected" : "") + ">" + e(NOME[st]) + "</option>"; }).join("") + "</select></form></td>" +
                "<td>" + e(nomeArea(c.estado, o.area)) + "</td><td>" + badgeIce(o) + confirmar(o, "Confirmar") + "</td>" + (proc ? "<td>" + chipProc(o) + "</td>" : "") + "<td>" + (o.horas != null ? e(o.horas) : "—") + "</td></tr>";
            }).join("") + "</tbody></table></div>" + legenda() + dialogos(c, l);
        } });
      } }
    }
  });

  Proto.tela("oportunidade", {
    titulo: "Oportunidade (registro)",
    rota_exemplo: "oportunidade/OPP-0001",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Ficha com painel lateral", porque: "Os campos, o processo e o ICE à esquerda; a pasta no Drive e a promoção à direita, onde ficam à mão sem atrapalhar a leitura.", render: function (c) {
        return registro(c, function (o) {
          return '<div class="grid lg:grid-cols-[minmax(0,1.5fr)_minmax(0,1fr)] gap-4"><div class="flex flex-col gap-4">' + secao("Ficha", campos(c, o)) + secao("ICE", blocoIce(c, o), linkRubrica()) + secao("Histórico", historico(c, o)) + "</div>" +
            '<div class="flex flex-col gap-4">' + (B.ligada("opportunity_drive") && B.ligada("google") ? secao("Pasta no Drive", blocoDrive(c, o)) : "") + secao("Promoção", blocoPromocao(c, o)) + secao("Documentos ligados", docsHtml(c, o.id)) + "</div></div>";
        });
      } },
      b: { nome: "Abas", porque: "Uma coisa por vez: Ficha, ICE, Drive e Histórico em abas; a página fica curta e as ações no topo.", render: function (c) {
        return registro(c, function (o) {
          function aba(nome, html, on) { return '<input type="radio" name="pf_abas_registro" role="tab" class="tab" aria-label="' + e(nome) + '"' + (on ? " checked" : "") + '><div class="tab-content bg-base-100 border-base-300 p-4">' + html + "</div>"; }
          return '<div class="tabs tabs-lift">' + aba("Ficha", campos(c, o) + '<div class="divider"></div>' + blocoPromocao(c, o), true) + aba("ICE", blocoIce(c, o, { formAberto: true }) + '<div class="divider"></div>' + rubrica()) +
            (B.ligada("opportunity_drive") && B.ligada("google") ? aba("Drive", blocoDrive(c, o)) : "") + aba("Documentos", docsHtml(c, o.id)) + aba("Histórico", historico(c, o)) + "</div>";
        });
      } },
      c: { nome: "Documento para ler", porque: "Lê como um one-pager: o problema em destaque, por que importa numa frase, o ICE explicado pela rubrica; as ações numa barra fixa embaixo.", render: function (c) {
        return registro(c, function (o) {
          var d = det(c.estado, o.id), g = acharObj(c.estado, o.objetivo), p = B.ligada("processes") ? acharProc(c.estado, o.processo) : null;
          var importa = (g ? "Serve ao objetivo " + B.chip(g.id) + " " + e(g.titulo) + ". " : "Ainda sem objetivo. ") + (o.horas != null ? "Devolve " + e(o.horas) + " h por mês" + (p ? " a " + chipProc(o) + " " + e(p.titulo) + " (" + e(p.horas_mes) + " h/mês hoje)" : "") + "." : "Horas a ganhar ainda não declaradas.");
          var iceTxt = temIce(o) ? '<ul class="flex flex-col gap-1">' + ["i", "c", "e"].map(function (k) { return '<li><b class="' + (o.sugerida ? "text-sug-score" : "") + '">' + e(RUB[k].nome) + " " + o[k] + "</b> · " + e(RUB[k].niveis[o[k] - 1]) + "</li>"; }).join("") + "</ul>" : "";
          return '<article class="flex flex-col gap-5 pb-20"><p class="text-lg">' + e(o.problema || "") + "</p>" + (d.sugestao ? "<p>" + e(d.sugestao) + "</p>" : "") +
            '<div class="flex flex-col gap-2">' + rotulo("Por que importa") + "<p>" + importa + "</p></div>" +
            '<div class="flex flex-col gap-2">' + rotulo("ICE") + iceTxt + blocoIce(c, o, { semNotas: true }) + "</div>" +
            (B.ligada("opportunity_drive") && B.ligada("google") ? '<div class="flex flex-col gap-2">' + rotulo("Pasta no Drive") + blocoDrive(c, o) + "</div>" : "") +
            '<div class="flex flex-col gap-2">' + rotulo("Histórico") + historico(c, o) + "</div>" +
            '<div class="sticky bottom-0 bg-base-100 border border-base-300 rounded-box p-3 flex flex-wrap items-center gap-2 shadow"><span class="flex-1 text-sm">' + badgeEtapa(o.situacao) + " " + badgeIce(o) + "</span>" + acoesRegistro(c, o) + "</div></article>";
        }, { largura: "max-w-3xl", semAcoes: true });
      } },
      d: { nome: "Edição no lugar", porque: "A ficha já é o formulário: muda área, objetivo, processo, horas e notas direto na página e salva; sem abrir diálogo.", render: function (c) {
        return registro(c, function (o) {
          return '<div class="grid lg:grid-cols-2 gap-4">' + secao("Ficha", formEditar(c, o)) + '<div class="flex flex-col gap-4">' + secao("ICE", blocoIce(c, o, { formAberto: true }) + '<details class="collapse collapse-arrow border border-base-300"><summary class="collapse-title text-sm">Rubrica</summary><div class="collapse-content">' + rubrica() + "</div></details>") +
            secao("Estágio", formMover(c, o)) + secao("Promoção", blocoPromocao(c, o)) + (B.ligada("opportunity_drive") && B.ligada("google") ? secao("Pasta no Drive", blocoDrive(c, o)) : "") + "</div></div>";
        });
      } },
      e: { nome: "Trilha de estágios", porque: "Mostra onde ela está no caminho de Ideia a Entregue e o que aconteceu em cada passo; os campos viram uma coluna estreita.", render: function (c) {
        return registro(c, function (o) {
          var et = etapas(c.estado), i = et.indexOf(o.situacao);
          var trilha = '<div class="overflow-x-auto"><ul class="steps steps-horizontal w-full min-w-max">' + et.map(function (st, k) { return '<li class="step text-xs' + (i >= 0 && k <= i ? " step-primary" : "") + '">' + e(NOME[st]) + "</li>"; }).join("") + "</ul></div>" +
            (i < 0 ? '<div class="alert alert-soft alert-warning py-2 text-sm">Fora do fluxo: ' + e(NOME[o.situacao]) + (o.motivo ? " · " + e(o.motivo) : "") + "</div>" : "");
          return '<div class="flex flex-col gap-4">' + secao("Onde ela está", trilha) + '<div class="grid lg:grid-cols-[minmax(0,1.6fr)_minmax(0,1fr)] gap-4">' + secao("O que aconteceu", historico(c, o)) +
            '<div class="flex flex-col gap-4">' + secao("Ficha", campos(c, o)) + secao("ICE", blocoIce(c, o), linkRubrica()) + secao("Promoção", blocoPromocao(c, o)) + (B.ligada("opportunity_drive") && B.ligada("google") ? secao("Pasta no Drive", blocoDrive(c, o)) : "") + "</div></div></div>";
        });
      } }
    }
  });

  Proto.tela("matriz", {
    titulo: "Matriz impacto × facilidade",
    recomendada: "d",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Plano com a rubrica ao lado", porque: "O plano 5 × 5 com os quatro quadrantes nomeados e a rubrica sempre à vista, como no desenho: olhar e priorizar.", render: function (c) {
        return pagina(c, { ext: "opportunities", ativa: "matriz", sub: "Impacto × facilidade: o que fazer primeiro", acoes: btnNova(), corpo: function () {
          if (!opps(c).length) return semOpps(c);
          return '<div class="grid lg:grid-cols-[minmax(0,1.6fr)_minmax(0,1fr)] gap-4">' + secao("Matriz", plano(c, noPlano(c), function (o) { return "#/oportunidade/" + o.id; }) + semIce(c, opps(c)) + '<p class="text-xs text-muted">Rosa = ICE sugerido, ainda não confirmado.</p>') +
            secao("Rubrica", rubrica(), linkRubrica()) + "</div>";
        } });
      } },
      b: { nome: "Quatro quadrantes em listas", porque: "Sem gráfico: quatro cartões (ganho rápido, aposta, preencher depois, evitar), cada um com as oportunidades da maior nota para a menor.", render: function (c) {
        return pagina(c, { ext: "opportunities", ativa: "matriz", sub: "Impacto × facilidade: o que fazer primeiro", acoes: btnNova(), corpo: function () {
          if (!opps(c).length) return semOpps(c);
          var l = ranking(opps(c));
          return '<div class="grid md:grid-cols-2 gap-4">' + ["aposta", "ganho rápido", "evitar", "preencher depois"].map(function (q) {
            var aqui = l.filter(function (o) { return quad(o) === q; });
            return '<section class="card border border-base-300 ' + QUADS[q].fundo + '"><div class="card-body gap-2"><p class="text-xs uppercase tracking-wider text-muted">' + e(q) + " · " + aqui.length + '</p><p class="text-sm text-muted">' + e(QUADS[q].dica) + "</p>" +
              (aqui.length ? '<ul class="flex flex-col gap-1">' + aqui.map(function (o) { return '<li class="flex flex-wrap items-center gap-2">' + B.chip(o.id) + '<span class="flex-1 min-w-32">' + titulo(o) + "</span>" + badgeIce(o) + confirmar(o, "Confirmar") + "</li>"; }).join("") + "</ul>" : '<p class="text-sm text-muted">vazio</p>') + "</div></section>";
          }).join("") + "</div>" + '<div class="mt-4">' + semIce(c, opps(c)) + "</div>" + '<details class="collapse collapse-arrow bg-base-100 border border-base-300 mt-4"><summary class="collapse-title font-semibold">Rubrica</summary><div class="collapse-content">' + rubrica() + "</div></details>";
        } });
      } },
      c: { nome: "Ranking com quadrante", porque: "Uma tabela das notas (I, C, E e o produto) com o quadrante na linha: para comparar números exatos e confirmar as sugestões em série.", render: function (c) {
        return pagina(c, { ext: "opportunities", ativa: "matriz", sub: "Impacto × facilidade: o que fazer primeiro", acoes: btnNova(), corpo: function () {
          if (!opps(c).length) return semOpps(c);
          var l = ranking(opps(c));
          return '<div class="overflow-x-auto bg-base-100 border border-base-300 rounded-box"><table class="table table-sm"><thead><tr><th>#</th><th>Oportunidade</th><th>Impacto</th><th>Confiança</th><th>Facilidade</th><th>ICE</th><th>Quadrante</th><th></th></tr></thead><tbody>' +
            l.map(function (o, k) {
              var cor = o.sugerida ? ' class="text-sug-score font-semibold"' : "";
              return "<tr><td>" + (k + 1) + "</td><td>" + B.chip(o.id) + " " + titulo(o) + "</td><td" + cor + ">" + o.i + "</td><td" + cor + ">" + o.c + "</td><td" + cor + ">" + o.e + "</td><td><b" + cor + ">" + ice(o) + "</b></td><td>" +
                '<span class="badge badge-sm ' + QUADS[quad(o)].fundo + '">' + e(quad(o)) + "</span></td><td>" + confirmar(o, "Confirmar") + '<a class="btn btn-ghost btn-xs" data-ir="#/oportunidade/' + e(o.id) + '">Ajustar</a></td></tr>';
            }).join("") + "</tbody></table></div>" + '<div class="mt-3">' + semIce(c, opps(c)) + "</div>" + '<div class="mt-4">' + secao("Rubrica", rubrica(true), linkRubrica()) + "</div>";
        } });
      } },
      d: { nome: "Plano e ajuste lado a lado", porque: "Clique num ponto e ajuste as notas ao lado, com a rubrica de cada nível no próprio campo: o ponto muda de lugar na hora.", render: function (c) {
        return pagina(c, { ext: "opportunities", ativa: "matriz", sub: "Impacto × facilidade: o que fazer primeiro", acoes: btnNova(), corpo: function () {
          if (!opps(c).length) return semOpps(c);
          var vivas = opps(c).filter(function (o) { return !fechada(o); });
          var sel = vivas.find(function (o) { return o.id === c.query.sel; }) || vivas.find(function (o) { return o.sugerida || !temIce(o); }) || vivas[0];
          var painel = sel ? '<div class="flex flex-col gap-3"><div class="flex flex-wrap items-center gap-2">' + B.chip(sel.id) + titulo(sel, "font-semibold") + "</div>" + '<p class="text-sm text-muted">' + e(sel.problema || "") + "</p>" + blocoIce(c, sel, { formAberto: true }) + "</div>" : '<p class="text-muted">Nada aberto para pontuar.</p>';
          var outros = vivas.filter(function (o) { return !temIce(o); });
          return '<div class="grid lg:grid-cols-[minmax(0,1.3fr)_minmax(0,1fr)] gap-4">' + secao("Matriz", plano(c, noPlano(c), function (o) { return "#/matriz?sel=" + o.id; }, sel && sel.id) +
            (outros.length ? '<p class="text-sm text-muted">Sem ICE: ' + outros.map(function (o) { return '<a class="badge badge-sm badge-ghost font-mono cursor-pointer' + (sel && sel.id === o.id ? " ring-2 ring-primary" : "") + '" data-ir="#/matriz?sel=' + e(o.id) + '">' + e(o.id) + "</a>"; }).join(" ") + "</p>" : "") + '<p class="text-xs text-muted">Clique num ponto para ajustar. Rosa = ICE sugerido.</p>') +
            secao("Notas", painel, linkRubrica()) + "</div>";
        } });
      } }
    }
  });

  Proto.tela("processos", {
    titulo: "Processos",
    recomendada: "c",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Tabela com detalhe embaixo", porque: "A tabela do desenho, com todas as colunas; clicar numa linha abre o detalhe (executores, fórmula, documentos) logo abaixo.", render: function (c) {
        return paginaProc(c, function (ps) {
          var sel = procAtual(c, ps) || ps[0], opp = B.ligada("opportunities");
          return '<div class="overflow-x-auto bg-base-100 border border-base-300 rounded-box"><table class="table table-sm"><thead><tr><th>Código</th><th>Processo</th><th>Área</th><th>Dono</th><th>Frequência</th><th>Horas/mês</th><th>Maturidade</th>' + (opp ? "<th>Oportunidades</th>" : "") + "</tr></thead><tbody>" +
            ps.map(function (p) {
              return '<tr class="' + (p.id === sel.id ? "bg-base-200" : "") + '"><td><a class="badge badge-sm badge-ghost font-mono cursor-pointer" data-ir="#/processos?proc=' + e(p.id) + '">' + e(p.id) + '</a></td><td><a class="link link-hover" data-ir="#/processos?proc=' + e(p.id) + '">' + e(p.titulo) + "</a></td><td>" + e(nomeArea(c.estado, p.area)) + "</td><td>" + pessoaLink(p.dono) + "</td><td>" + e(p.recorrencia) + " · " + e(p.minutos) + " min</td><td><b>" + e(p.horas_mes) + " h</b></td><td>" + maturidade(p) + "</td>" + (opp ? "<td>" + oppsDoProc(c, p) + "</td>" : "") + "</tr>";
            }).join("") + "</tbody></table></div>" + '<div class="mt-4">' + secao("Detalhe", detalheProc(c, sel)) + "</div>";
        });
      } },
      b: { nome: "Cartões por área", porque: "Agrupa por área, como a operação se organiza: cada processo é um cartão com as horas em destaque e a maturidade para mudar ali.", render: function (c) {
        return paginaProc(c, function (ps) {
          return '<div class="flex flex-col gap-5">' + areas(c).concat([{ id: null, nome: "Sem área" }]).map(function (a) {
            var aqui = ps.filter(function (p) { return a.id ? p.area === a.id : !(c.estado.areas || []).some(function (x) { return x.id === p.area; }); });
            if (!aqui.length) return a.id ? '<section class="flex flex-col gap-2">' + rotulo(a.nome + " · 0 h/mês") + '<p class="text-sm text-muted">Nenhum processo nesta área.</p></section>' : "";
            var tot = aqui.reduce(function (n, p) { return n + (Number(p.horas_mes) || 0); }, 0);
            return '<section class="flex flex-col gap-2">' + rotulo(a.nome + " · " + tot + " h/mês") + '<div class="grid sm:grid-cols-2 lg:grid-cols-3 gap-3">' + aqui.map(function (p) {
              return '<article class="card bg-base-100 border border-base-300' + (c.query.proc === p.id ? " border-primary" : "") + '"><div class="card-body gap-2"><div class="flex items-center gap-2"><span class="badge badge-sm badge-ghost font-mono">' + e(p.id) + '</span><span class="text-xs text-muted">' + e(p.recorrencia) + " · " + e(p.minutos) + " min</span></div>" +
                '<p class="font-semibold">' + e(p.titulo) + '</p><p class="text-2xl font-bold">' + e(p.horas_mes) + ' h<span class="text-sm font-normal text-muted">/mês</span></p><p class="text-xs text-muted">' + formula(c, p) + "</p>" +
                '<p class="text-sm">Dono: ' + pessoaLink(p.dono) + "</p>" + maturidade(p, true) + (B.ligada("opportunities") ? '<p class="text-sm">Oportunidades: ' + oppsDoProc(c, p) + "</p>" : "") + "</div></article>";
            }).join("") + "</div></section>";
          }).join("") + "</div>";
        });
      } },
      c: { nome: "Barras de onde o tempo vai", porque: "Responde a pergunta da tela, onde o tempo vai: uma barra por processo, do que mais consome para o que menos; clicar abre o detalhe ao lado.", render: function (c) {
        return paginaProc(c, function (ps) {
          var ord = ps.slice().sort(function (a, b) { return b.horas_mes - a.horas_mes; }), max = Math.max.apply(null, ord.map(function (p) { return Number(p.horas_mes) || 0; }).concat([1]));
          var tot = ord.reduce(function (n, p) { return n + (Number(p.horas_mes) || 0); }, 0), sel = procAtual(c, ps) || ord[0];
          var barras = '<p class="text-sm text-muted">Total: <b>' + tot + " h por mês</b> em " + ord.length + " processo" + (ord.length === 1 ? "" : "s") + '.</p><ul class="flex flex-col gap-2">' + ord.map(function (p) {
            return '<li><a class="flex flex-col gap-1 rounded-field p-2 cursor-pointer hover:bg-base-200' + (p.id === sel.id ? " bg-base-200" : "") + '" data-ir="#/processos?proc=' + e(p.id) + '"><span class="flex flex-wrap items-center gap-2"><span class="font-mono text-xs text-muted">' + e(p.id) + '</span><span class="flex-1 font-medium">' + e(p.titulo) + '</span><b>' + e(p.horas_mes) + " h/mês</b></span>" +
              '<progress class="progress progress-primary w-full" value="' + e(p.horas_mes) + '" max="' + max + '"></progress><span class="text-xs text-muted">' + e(nomeArea(c.estado, p.area)) + " · " + e(B.pessoa(p.dono)) + " · " + e(p.recorrencia) + " · maturidade " + e(p.maturidade) + " de 5</span></a></li>";
          }).join("") + "</ul>";
          return '<div class="grid lg:grid-cols-[minmax(0,1.5fr)_minmax(0,1fr)] gap-4">' + secao("Onde o tempo vai", barras) + secao("Detalhe", detalheProc(c, sel)) + "</div>";
        });
      } },
      d: { nome: "Lista e ficha", porque: "Uma lista curta à esquerda e a ficha inteira do processo à direita, sempre aberta: para quem cuida de um processo por vez.", render: function (c) {
        return paginaProc(c, function (ps) {
          var sel = procAtual(c, ps) || ps[0];
          return '<div class="grid md:grid-cols-[16rem_minmax(0,1fr)] gap-4"><ul class="menu bg-base-100 border border-base-300 rounded-box w-full">' + ps.map(function (p) {
            return '<li><a class="' + (p.id === sel.id ? "menu-active" : "") + '" data-ir="#/processos?proc=' + e(p.id) + '"><span class="flex-1">' + e(p.titulo) + '</span><span class="text-xs">' + e(p.horas_mes) + " h</span></a></li>";
          }).join("") + "</ul>" + '<section class="card bg-base-100 border border-base-300"><div class="card-body">' + detalheProc(c, sel) + "</div></section></div>";
        });
      } }
    }
  });

  Proto.tela("mapa", {
    titulo: "Mapa de oportunidades (exportação)",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Mapa em colunas e exportar ao lado", porque: "Áreas, processos e oportunidades em colunas, como os sócios vão ver; o painel de exportação fica ao lado, com o destino lembrado.", render: function (c) {
        return pagina(c, { ext: "opportunities", ativa: "mapa", sub: "O mapa e a exportação", largura: "max-w-7xl", corpo: function () {
          var vz = semMapa(c); if (vz) return vz;
          var ex = exportar(c);
          var mapa = '<div class="grid md:grid-cols-3 gap-3">' + porAreaMapa(c).map(function (x) {
            return '<div class="flex flex-col gap-2 rounded-box bg-base-200 p-2"><p class="rounded-field bg-base-100 border border-base-300 p-2 text-center font-semibold">' + e(x.a.nome) + "</p>" +
              x.procs.map(function (y) { return '<div class="rounded-field border border-base-300 bg-base-100 p-2 flex flex-col gap-1"><a class="text-sm font-medium link link-hover" data-ir="#/processos?proc=' + e(y.p.id) + '">' + e(y.p.id + " · " + y.p.titulo) + "</a>" + (y.os.length ? y.os.map(chipMapa).join("") : '<span class="text-xs text-muted">sem oportunidade</span>') + "</div>"; }).join("") +
              (x.soltas.length ? '<div class="flex flex-col gap-1">' + rotulo("Sem processo") + x.soltas.map(chipMapa).join("") + "</div>" : "") + "</div>";
          }).join("") + "</div>";
          return '<div class="grid lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)] gap-4">' + secao("Mapa", mapa + '<p class="text-xs text-muted">Áreas → ' + (B.ligada("processes") ? "processos → " : "") + "oportunidades, com o estágio.</p>") + secao("Exportar", ex.form + ex.info) + "</div>";
        } });
      } },
      b: { nome: "Prévia do arquivo", porque: "Mostra o arquivo como o sócio vai abrir, em português simples e sem códigos; as opções de exportação numa barra em cima.", render: function (c) {
        return pagina(c, { ext: "opportunities", ativa: "mapa", sub: "O mapa e a exportação", corpo: function () {
          var vz = semMapa(c); if (vz) return vz;
          var ex = exportar(c, true), dono = c.estado.dono || {};
          var corpo = porAreaMapa(c).map(function (x) {
            return '<h3 class="text-lg font-semibold mt-4">' + e(x.a.nome) + '</h3><ul class="list-disc pl-5">' + x.todas.map(function (o) {
              return "<li><b>" + e(o.titulo) + "</b> — " + e(NOME[o.situacao] || o.situacao).toLowerCase() + (o.problema ? "; hoje " + e(o.problema) : "") + (o.horas != null ? "; devolve " + e(o.horas) + " h por mês" : "") + ".</li>";
            }).join("") + (x.todas.length ? "" : '<li class="text-muted">nada por aqui</li>') + "</ul>";
          }).join("");
          var fontes = '<h3 class="text-sm font-semibold mt-6">Fontes</h3><p class="text-xs text-muted">' + opps(c).map(function (o) { return e(o.id); }).join(" · ") + "</p>";
          return '<div class="flex flex-col gap-4">' + secao("Exportar", ex.form + ex.info) +
            '<div class="mockup-browser border border-base-300 bg-base-100"><div class="mockup-browser-toolbar"><div class="input">mapa-de-oportunidades.html</div></div><div class="border-t border-base-300 px-6 py-5"><h2 class="text-xl font-bold">Mapa de oportunidades · ' + e(dono.empresa || "") + '</h2><p class="text-sm text-muted">' + e(B.data(0)) + "</p>" + corpo + fontes + "</div></div></div>";
        } });
      } },
      c: { nome: "Árvore", porque: "Uma árvore que abre e fecha (área › processo › oportunidade), boa no celular; exportar fica numa barra fixa embaixo.", render: function (c) {
        return pagina(c, { ext: "opportunities", ativa: "mapa", sub: "O mapa e a exportação", largura: "max-w-3xl", corpo: function () {
          var vz = semMapa(c); if (vz) return vz;
          var ex = exportar(c, true);
          var arvore = '<ul class="menu w-full bg-base-100 border border-base-300 rounded-box">' + porAreaMapa(c).map(function (x) {
            return '<li><details open><summary class="font-semibold">' + e(x.a.nome) + ' <span class="badge badge-xs badge-ghost">' + x.todas.length + "</span></summary><ul>" +
              x.procs.map(function (y) { return '<li><details open><summary><span class="font-mono text-xs">' + e(y.p.id) + "</span> " + e(y.p.titulo) + "</summary><ul>" + y.os.map(function (o) { return '<li><a data-ir="#/oportunidade/' + e(o.id) + '"><span class="font-mono text-xs">' + e(o.id) + "</span>" + e(o.titulo) + badgeEtapa(o.situacao) + "</a></li>"; }).join("") + "</ul></details></li>"; }).join("") +
              x.soltas.map(function (o) { return '<li><a data-ir="#/oportunidade/' + e(o.id) + '"><span class="font-mono text-xs">' + e(o.id) + "</span>" + e(o.titulo) + badgeEtapa(o.situacao) + "</a></li>"; }).join("") + "</ul></details></li>";
          }).join("") + "</ul>";
          return '<div class="flex flex-col gap-4 pb-4">' + arvore + '<div class="sticky bottom-0 bg-base-100 border border-base-300 rounded-box p-3 shadow">' + ex.form + ex.info + "</div></div>";
        } });
      } },
      d: { nome: "Área × objetivo", porque: "Cruza áreas e objetivos numa grade: mostra aos sócios que melhoria serve a qual objetivo, e o que ainda não serve a nenhum.", render: function (c) {
        return pagina(c, { ext: "opportunities", ativa: "mapa", sub: "O mapa e a exportação", largura: "max-w-7xl", corpo: function () {
          var vz = semMapa(c); if (vz) return vz;
          var ex = exportar(c), gs = (c.estado.objetivos || []).concat([{ id: "", titulo: "sem objetivo" }]);
          var grade = '<div class="overflow-x-auto"><table class="table table-sm"><thead><tr><th>Área</th>' + gs.map(function (g) { return "<th>" + (g.id ? B.chip(g.id) + '<p class="font-normal text-xs">' + e(g.titulo) + "</p>" : e(g.titulo)) + "</th>"; }).join("") + "</tr></thead><tbody>" +
            areas(c).map(function (a) {
              return '<tr><th>' + e(a.nome) + "</th>" + gs.map(function (g) {
                var aqui = opps(c).filter(function (o) { return o.area === a.id && (o.objetivo || "") === g.id; });
                return '<td class="align-top"><div class="flex flex-col gap-1">' + aqui.map(chipMapa).join("") + "</div></td>";
              }).join("") + "</tr>";
            }).join("") + "</tbody></table></div>";
          return '<div class="flex flex-col gap-4">' + secao("Mapa", grade) + secao("Exportar", '<div class="grid md:grid-cols-2 gap-4"><div>' + ex.form + "</div><div>" + ex.info + "</div></div>") + "</div>";
        } });
      } }
    }
  });

  function contagens(c, a) {
    var s = c.estado, ps = (s.processos || []).filter(function (p) { return p.area === a.id; }), os = (s.oportunidades || []).filter(function (o) { return o.area === a.id; });
    var alvos = ps.map(function (p) { return p.id; }).concat(os.map(function (o) { return o.id; }));
    return { procs: ps, opps: os, docs: (s.pf_doclinks || []).filter(function (d) { return alvos.indexOf(d.alvo) >= 0; }).length };
  }
  function cabAreas() { return '<a class="btn btn-primary btn-sm" data-ir="#/cfg-perfil">Editar em Perfil › Áreas</a>'; }
  function notaAreas() { return '<p class="text-xs text-muted mt-3">As áreas são do Core e têm um editor só: Configurações › Perfil › Áreas. As contagens vêm das extensões ligadas.</p>'; }
  function paginaAreas(c, corpo) {
    return pagina(c, { ativa: "areas", sub: "As áreas da operação, com o número de cada uma", acoes: cabAreas(), corpo: function () {
      var as = areas(c);
      if (!as.length) return vazioCard("Nenhuma área ainda", "Áreas organizam processos e oportunidades (Produção, Atendimento, Financeiro). Crie as suas no Perfil.", '<a class="btn btn-sm" data-ir="#/cfg-perfil">Abrir Perfil › Áreas</a>');
      return corpo(as) + notaAreas();
    } });
  }

  Proto.tela("areas", {
    titulo: "Áreas",
    recomendada: "c",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Tabela com contagens", porque: "A tabela do desenho: cada área com quantos processos, oportunidades e documentos tem; os números levam ao que contam.", render: function (c) {
        return paginaAreas(c, function (as) {
          var pr = B.ligada("processes"), op = B.ligada("opportunities");
          return '<div class="overflow-x-auto bg-base-100 border border-base-300 rounded-box"><table class="table"><thead><tr><th>Nº</th><th>Área</th>' + (pr ? "<th>Processos</th>" : "") + (op ? "<th>Oportunidades</th>" : "") + "<th>Documentos</th></tr></thead><tbody>" + as.map(function (a) {
            var k = contagens(c, a);
            return '<tr><td><kbd class="kbd kbd-sm">' + e(a.numero) + '</kbd></td><td class="font-semibold">' + e(a.nome) + "</td>" + (pr ? '<td><a class="link" data-ir="#/processos">' + k.procs.length + "</a></td>" : "") + (op ? '<td><a class="link" data-ir="#/oportunidades?area=' + e(a.id) + '">' + k.opps.length + "</a></td>" : "") + "<td>" + k.docs + "</td></tr>";
          }).join("") + "</tbody></table></div>";
        });
      } },
      b: { nome: "Um cartão por área", porque: "Cada área num cartão com os números grandes e os nomes dos processos e oportunidades: dá para ver o que há em cada uma sem abrir nada.", render: function (c) {
        return paginaAreas(c, function (as) {
          return '<div class="grid md:grid-cols-3 gap-4">' + as.map(function (a) {
            var k = contagens(c, a);
            return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-3"><div class="flex items-center gap-2"><kbd class="kbd kbd-sm">' + e(a.numero) + '</kbd><h2 class="text-lg font-semibold">' + e(a.nome) + "</h2></div>" +
              '<div class="stats stats-horizontal border border-base-300">' + (B.ligada("processes") ? '<a class="stat p-2 cursor-pointer" data-ir="#/processos"><div class="stat-title">Processos</div><div class="stat-value text-2xl">' + k.procs.length + "</div></a>" : "") +
              (B.ligada("opportunities") ? '<a class="stat p-2 cursor-pointer" data-ir="#/oportunidades?area=' + e(a.id) + '"><div class="stat-title">Oport.</div><div class="stat-value text-2xl">' + k.opps.length + "</div></a>" : "") + '<div class="stat p-2"><div class="stat-title">Docs</div><div class="stat-value text-2xl">' + k.docs + "</div></div></div>" +
              (B.ligada("processes") ? '<p class="text-sm">' + (k.procs.map(function (p) { return e(p.titulo); }).join(" · ") || '<span class="text-muted">sem processos</span>') + "</p>" : "") +
              (B.ligada("opportunities") ? '<div class="flex flex-wrap gap-1">' + k.opps.map(function (o) { return B.chip(o.id); }).join("") + "</div>" : "") + "</div></section>";
          }).join("") + "</div>";
        });
      } },
      c: { nome: "Lista curta com números", porque: "A página só lista e leva ao editor: uma linha por área com o número dela e as contagens, e o editar a um clique.", render: function (c) {
        return paginaAreas(c, function (as) {
          return '<ul class="list bg-base-100 border border-base-300 rounded-box max-w-3xl">' + as.map(function (a) {
            var k = contagens(c, a), partes = [];
            if (B.ligada("processes")) partes.push('<a class="link link-hover" data-ir="#/processos">' + k.procs.length + " processo" + (k.procs.length === 1 ? "" : "s") + "</a>");
            if (B.ligada("opportunities")) partes.push('<a class="link link-hover" data-ir="#/oportunidades?area=' + e(a.id) + '">' + k.opps.length + " oportunidade" + (k.opps.length === 1 ? "" : "s") + "</a>");
            partes.push(k.docs + " documento" + (k.docs === 1 ? "" : "s"));
            return '<li class="list-row items-center"><kbd class="kbd">' + e(a.numero) + '</kbd><div><p class="font-semibold">' + e(a.nome) + '</p><p class="text-xs text-muted">' + partes.join(" · ") + '</p></div><a class="btn btn-ghost btn-sm" data-ir="#/cfg-perfil">Editar</a></li>';
          }).join("") + "</ul>";
        });
      } },
      d: { nome: "Área × estágio", porque: "Uma grade com as áreas nas linhas e os estágios nas colunas: mostra onde cada área está parada, e cada número abre o quadro filtrado.", render: function (c) {
        return paginaAreas(c, function (as) {
          if (!B.ligada("opportunities")) return '<ul class="list bg-base-100 border border-base-300 rounded-box">' + as.map(function (a) { return '<li class="list-row"><kbd class="kbd kbd-sm">' + e(a.numero) + "</kbd>" + e(a.nome) + "</li>"; }).join("") + "</ul>";
          var cols = etapas(c.estado).concat(LATERAIS);
          return '<div class="overflow-x-auto bg-base-100 border border-base-300 rounded-box"><table class="table table-sm"><thead><tr><th>Área</th>' + cols.map(function (st) { return '<th class="text-center">' + e(NOME[st]) + "</th>"; }).join("") + "</tr></thead><tbody>" + as.map(function (a) {
            var os = contagens(c, a).opps;
            return '<tr><th><kbd class="kbd kbd-xs">' + e(a.numero) + "</kbd> " + e(a.nome) + "</th>" + cols.map(function (st) {
              var n = contar(os, st);
              return '<td class="text-center">' + (n ? '<a class="badge badge-sm badge-primary badge-soft cursor-pointer" data-ir="#/oportunidades?area=' + e(a.id) + "&etapa=" + st + '">' + n + "</a>" : '<span class="text-muted">·</span>') + "</td>";
            }).join("") + "</tr>";
          }).join("") + "</tbody></table></div>";
        });
      } }
    }
  });

  Proto.tela("drive-pastas", {
    titulo: "Pastas no Drive: fechar e renomear",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Fila e pedido exato embaixo", porque: "Como no desenho: duas filas curtas (fechar, renomear) e, embaixo, o pedido exato do item escolhido com o aprovar.", render: function (c) {
        return paginaDrive(c, function (its) {
          var sel = its.find(function (it) { return it.o.id === c.query.sel; }) || its[0];
          function fila(t, lista) {
            return secao(t + " · " + lista.length, lista.length ? '<ul class="flex flex-col">' + lista.map(function (it) {
              return '<li class="flex flex-wrap items-center gap-2 py-2 border-t border-line-soft first:border-0' + (it === sel ? " font-semibold" : "") + '">' + B.chip(it.o.id) + '<span class="flex-1 min-w-40">' + e(it.o.titulo) + ' · <span class="text-muted font-normal">' + e(oQue(it)) + '</span></span><a class="btn btn-ghost btn-xs" data-ir="#/drive-pastas?sel=' + e(it.o.id) + '">Ver pedido</a></li>';
            }).join("") + "</ul>" : '<p class="text-sm text-muted">Nada aqui.</p>');
          }
          return '<div class="flex flex-col gap-4">' + fila("Para fechar", its.filter(function (it) { return it.tipo !== "renomear"; })) + fila("Para renomear", its.filter(function (it) { return it.tipo === "renomear"; })) +
            secao("Pedido exato · " + sel.o.id, '<p class="text-sm">' + e(oQue(sel)) + "</p>" + payload(sel) + botoesPedido(sel)) + executor(c) + extrasDrive(c) + "</div>";
        });
      } },
      b: { nome: "Um cartão por pedido", porque: "Cada pedido já mostra o que vai ao Drive, palavra por palavra, com o seu botão: aprovar é ler e clicar, um por um, sem passo extra.", render: function (c) {
        return paginaDrive(c, function (its) {
          return '<div class="grid lg:grid-cols-[minmax(0,1.6fr)_minmax(0,1fr)] gap-4"><div class="flex flex-col gap-3">' + its.map(cartaoPedido).join("") + extrasDrive(c) + "</div>" + '<div class="flex flex-col gap-4">' + executor(c) + "</div></div>";
        });
      } },
      c: { nome: "Um de cada vez", porque: "Revisão em sequência: um pedido grande por tela, “1 de 3” no topo, aprovar ou pular e o próximo aparece.", render: function (c) {
        return paginaDrive(c, function (its) {
          var i = Math.min(Math.max(Number(c.query.i) || 0, 0), its.length - 1), it = its[i];
          var nav = '<div class="flex items-center gap-2"><span class="text-sm text-muted flex-1">' + (i + 1) + " de " + its.length + "</span>" + (i > 0 ? '<a class="btn btn-ghost btn-sm" data-ir="#/drive-pastas?i=' + (i - 1) + '">‹ Anterior</a>' : "") + (i < its.length - 1 ? '<a class="btn btn-ghost btn-sm" data-ir="#/drive-pastas?i=' + (i + 1) + '">Próximo ›</a>' : "") + "</div>";
          return '<div class="flex flex-col gap-4 max-w-3xl"><progress class="progress progress-primary w-full" value="' + (i + 1) + '" max="' + its.length + '"></progress>' + nav + cartaoPedido(it) + executor(c) + extrasDrive(c) + "</div>";
        });
      } },
      d: { nome: "Todas as pastas", porque: "Uma tabela com todas as pastas e a situação de cada uma; a que pede algo tem o botão na linha e o pedido abre num diálogo para aprovar.", render: function (c) {
        return pagina(c, { ext: "opportunity_drive", ativa: "drive-pastas", titulo: "Pastas no Drive", sub: cabDrive(), corpo: function () {
          var s = c.estado, its = pendencias(c), pastas = vazio(c) ? [] : (s.pf_pastas || []).filter(function (p) { return acharOpp(s, p.opp); });
          if (!pastas.length) return nadaDrive(c);
          var linhas = pastas.map(function (p) {
            var o = acharOpp(s, p.opp), it = its.find(function (x) { return x.p === p; });
            var sit = p.adiada ? "para depois" : p.situacao === "lixeira" ? "na lixeira (30 dias)" : p.situacao === "fechada" ? "fechada" : "em dia";
            return "<tr><td>" + B.chip(o.id) + '</td><td class="text-sm">' + e(p.nome) + "</td><td>" + badgeEtapa(o.situacao) + '</td><td class="text-sm text-muted">' + e(B.relativo(p.sincronizada)) + "</td><td>" +
              (it ? abrir("pf-pedido-" + o.id, it.tipo === "renomear" ? "Renomear…" : "Fechar…", "btn-sm btn-soft btn-primary") : p.situacao === "lixeira" ? '<button class="btn btn-ghost btn-xs" data-acao="pf_restaurar_pasta" data-opp="' + e(o.id) + '">Restaurar</button>' : p.adiada ? '<button class="btn btn-ghost btn-xs" data-acao="pf_trazer_pasta" data-opp="' + e(o.id) + '">Trazer de volta</button>' : '<span class="text-sm text-muted">' + e(sit) + "</span>") + "</td></tr>";
          }).join("");
          return '<div class="flex flex-col gap-4"><div class="overflow-x-auto bg-base-100 border border-base-300 rounded-box"><table class="table table-sm"><thead><tr><th>Oportunidade</th><th>Pasta no Drive</th><th>Estágio</th><th>Sincronizada</th><th></th></tr></thead><tbody>' + linhas + "</tbody></table></div>" +
            (its.length ? "" : '<p class="text-sm text-muted">Nada para fechar nem renomear agora.</p>') + executor(c) + its.map(function (it) { return dialogo("pf-pedido-" + it.o.id, "Pedido exato · " + it.o.id, '<p class="text-sm">' + e(oQue(it)) + "</p>" + payload(it) + botoesPedido(it)); }).join("") + "</div>";
        } });
      } }
    }
  });

  // =====================================================================================================
  // Ações (prefixo pf_). As regras do produto valem: o que o app recusa, o protótipo recusa com a mesma frase.
  // =====================================================================================================
  function hist(s, id, texto, quem) { s.pf_historico = s.pf_historico || []; s.pf_historico.push({ opp: id, dia: 0, quem: quem || "você", texto: texto }); }
  function ativ(s, o_que, detalhe) { s.atividade = s.atividade || []; s.atividade.push({ hora: "agora", quem: "você", o_que: o_que, detalhe: detalhe || "" }); }
  function proxId(lista, pref) { return pref + "-" + String((lista || []).reduce(function (m, x) { return Math.max(m, Number(String(x.id).split("-")[1]) || 0); }, 0) + 1).padStart(4, "0"); }
  function erro(t) { return { aviso: t, tipo: "erro" }; }

  Proto.acao("pf_nova_oportunidade", function (s, d) {
    var t = (d.titulo || "").trim(); if (!t) return erro("Dê um título à oportunidade");
    s.oportunidades = s.oportunidades || [];
    var id = proxId(s.oportunidades, "OPP");
    s.oportunidades.push({ id: id, titulo: t, area: d.area || ((s.areas || [])[0] || {}).id || null, processo: d.processo || null, tipo: "Melhoria de processo", situacao: "ideia", problema: (d.problema || "").trim() });
    hist(s, id, "Criou em Ideia"); ativ(s, "Criou " + id, t);
    return { aviso: id + " criada em Ideia", ir: "#/oportunidade/" + id };
  });

  Proto.acao("pf_mover", function (s, d) {
    var o = acharOpp(s, d.id); if (!o) return erro("Oportunidade não encontrada");
    var para = d.para; if (!NOME[para]) return erro("Escolha um estágio");
    if (para === o.situacao) return { aviso: o.id + " já está em " + NOME[para] };
    var motivo = (d.motivo || "").trim();
    if (LATERAIS.indexOf(para) >= 0 && !motivo) return erro(NOME[para] + " pede um motivo: diga por que " + o.id + " sai do fluxo.");
    if (para === "em-andamento" && !promovida(o)) return erro("Em andamento só se chega promovendo: use “Promover a projeto” em " + o.id + ".");
    if (promovida(o)) o.foi_promovida = true;
    var de = o.situacao; o.situacao = para;
    if (LATERAIS.indexOf(para) >= 0) o.motivo = motivo; else delete o.motivo;
    hist(s, o.id, "Moveu de " + (NOME[de] || de) + " para " + NOME[para] + (motivo ? " · motivo: " + motivo : ""));
    ativ(s, "Moveu " + o.id, (NOME[de] || de) + " → " + NOME[para]);
    var p = pastaDe(s, o.id), aviso = o.id + " → " + NOME[para];
    if (p && p.situacao === "aberta" && fechada(o) && B.ligada("opportunity_drive")) aviso += " · a pasta no Drive espera você em Pastas no Drive";
    return { aviso: aviso };
  });

  Proto.acao("pf_ice", function (s, d) {
    var o = acharOpp(s, d.id); if (!o) return erro("Oportunidade não encontrada");
    var n = ["i", "c", "e"].map(function (k) { return Number(d[k]); });
    if (n.some(function (x) { return !(x >= 1 && x <= 5 && Math.round(x) === x); })) return erro("Cada nota vai de 1 a 5: veja a rubrica.");
    o.i = n[0]; o.c = n[1]; o.e = n[2]; o.sugerida = false;
    var dt = det(s, o.id); if (dt.motivo_ice) delete dt.motivo_ice;
    hist(s, o.id, "Deu o ICE " + n.join("·") + " (= " + ice(o) + ")"); ativ(s, "Deu ICE a " + o.id, n.join("·"));
    return { aviso: o.id + ": ICE " + n.join("·") + " = " + ice(o) + " · " + quad(o) };
  });

  Proto.acao("pf_confirmar_ice", function (s, d) {
    var o = acharOpp(s, d.id); if (!o) return erro("Oportunidade não encontrada");
    if (!o.sugerida) return { aviso: "O ICE de " + o.id + " já está confirmado" };
    o.sugerida = false; var dt = det(s, o.id); if (dt.motivo_ice) delete dt.motivo_ice;
    hist(s, o.id, "Confirmou o ICE " + o.i + "·" + o.c + "·" + o.e); ativ(s, "Confirmou o ICE de " + o.id, "sugerido pelo agente");
    return { aviso: "ICE de " + o.id + " confirmado" };
  });

  Proto.acao("pf_promover", function (s, d) {
    var o = acharOpp(s, d.id); if (!o) return erro("Oportunidade não encontrada");
    if (promovida(o)) return erro(o.id + " já foi promovida: uma oportunidade é promovida uma vez só.");
    if (fechada(o)) return erro(o.id + " está " + NOME[o.situacao].toLowerCase() + ": não se promove.");
    var g = acharObj(s, d.objetivo); if (!g) return erro("Escolha o objetivo do projeto");
    var motivo = (d.motivo || "").trim(); if (!motivo) return erro("O portão estrutural pede um motivo");
    s.projetos = s.projetos || [];
    var pid = proximoProj(s);
    s.projetos.push({ id: pid, titulo: (d.titulo || o.titulo).trim() || o.titulo, objetivo: g.id, dono: "voce", pct: 0, entregaveis: [] });
    var de = o.situacao; o.situacao = "em-andamento"; o.promovida = pid; o.objetivo = o.objetivo || g.id; delete o.motivo;
    hist(s, o.id, "Promoveu a " + pid + " sob " + g.id + " (" + (NOME[de] || de) + " → Em andamento) · motivo: " + motivo);
    ativ(s, "Promoveu " + o.id, pid + " criado sob " + g.id);
    return { aviso: o.id + " promovida: " + pid + " criado sob " + g.id };
  });

  Proto.acao("pf_editar", function (s, d) {
    var o = acharOpp(s, d.id); if (!o) return erro("Oportunidade não encontrada");
    var t = (d.titulo || "").trim(); if (!t) return erro("O título não pode ficar vazio");
    var h = String(d.horas == null ? "" : d.horas).trim();
    if (h !== "" && !(Number(h) >= 0)) return erro("Horas a ganhar é um número a partir de zero");
    var renomeou = t !== o.titulo, antigo = o.titulo;
    o.titulo = t; o.problema = (d.problema || "").trim(); o.area = d.area || o.area; o.tipo = d.tipo || o.tipo; o.objetivo = d.objetivo || null;
    if (h === "") delete o.horas; else o.horas = Number(h);
    if (B.ligada("processes")) o.processo = d.processo || null;
    var dt = (s.pf_detalhes || []).find(function (x) { return x.id === o.id; });
    if (!dt) { s.pf_detalhes = s.pf_detalhes || []; dt = { id: o.id }; s.pf_detalhes.push(dt); }
    dt.sugestao = (d.sugestao || "").trim();
    hist(s, o.id, renomeou ? "Renomeou: “" + antigo + "” → “" + t + "”" : "Editou a ficha"); ativ(s, "Editou " + o.id, renomeou ? "título novo" : "ficha");
    var p = pastaDe(s, o.id);
    return { aviso: o.id + " salva" + (renomeou && p && p.situacao === "aberta" && B.ligada("opportunity_drive") ? " · a pasta no Drive espera a renomeação" : "") };
  });

  Proto.acao("pf_sincronizar", function (s, d) {
    var p = pastaDe(s, d.id); if (!p) return erro("Esta oportunidade não tem pasta");
    p.sincronizada = 0; ativ(s, "Sincronizou o one-pager de " + d.id, "o agente reescreveu o Resumo (do Brain)");
    return { aviso: "Resumo do one-pager reescrito pelo agente" };
  });
  Proto.acao("pf_abrir_drive", function () { return { aviso: "No app, abre a pasta no Drive numa aba nova" }; });

  Proto.acao("pf_novo_processo", function (s, d) {
    var t = (d.titulo || "").trim(); if (!t) return erro("Dê um nome ao processo");
    var min = Number(d.minutos), n = Number(d.executores);
    if (!(min > 0)) return erro("A duração é um número de minutos maior que zero");
    if (!(n >= 1)) return erro("Pelo menos um executor");
    s.processos = s.processos || [];
    var id = proxId(s.processos, "PROC"), vezes = vezesPor(d.recorrencia);
    s.processos.push({ id: id, titulo: t, area: d.area, dono: d.dono || "voce", recorrencia: d.recorrencia || "diária", minutos: min, horas_mes: Math.round(min / 60 * vezes * n * 10) / 10, maturidade: 1 });
    s.pf_executores = s.pf_executores || []; s.pf_executores.push({ id: id, vezes: vezes, n: n, quem: n + " pessoa" + (n > 1 ? "s" : "") });
    ativ(s, "Criou " + id, t);
    return { aviso: id + " criado", ir: "#/processos?proc=" + id };
  });

  Proto.acao("pf_maturidade", function (s, d) {
    var p = acharProc(s, d.id), n = Number(d.nivel); if (!p) return erro("Processo não encontrado");
    if (!(n >= 1 && n <= 5)) return erro("A maturidade vai de 1 a 5");
    p.maturidade = n; ativ(s, "Mudou a maturidade de " + p.id, n + " de 5");
    return { aviso: p.id + ": maturidade " + n + " de 5" };
  });

  Proto.acao("pf_exportar", function (s, d) {
    var destinos = [];
    if (d.local) destinos.push("Pasta local");
    if (d.drive) { if (!B.ligada("google")) return erro("Para exportar ao Drive, ligue Google pelo agente"); destinos.push("Google Drive (pelo agente)"); }
    if (!destinos.length) return erro("Escolha pelo menos um destino");
    s.pf_exportacoes = s.pf_exportacoes || [];
    var ant = s.pf_exportacoes[s.pf_exportacoes.length - 1];
    var arq = d.formato === "Markdown" ? "mapa-de-oportunidades.md" : d.formato === "HTML e Markdown" ? "mapa-de-oportunidades.html e .md" : "mapa-de-oportunidades.html";
    s.pf_exportacoes.push({ dia: 0, formato: d.formato || "HTML interativo", destinos: destinos, arquivo: arq });
    ativ(s, "Exportou o mapa de oportunidades", arq + " · " + destinos.join(" e "));
    return { aviso: "Mapa exportado" + (ant ? " · substitui o de " + B.data(ant.dia) : "") };
  });
  Proto.acao("pf_desfazer_exportacao", function (s) {
    if (!(s.pf_exportacoes || []).length) return erro("Nada para desfazer");
    s.pf_exportacoes.pop(); ativ(s, "Desfez a última exportação do mapa", "o arquivo anterior voltou");
    return { aviso: "Exportação desfeita: o arquivo anterior voltou" };
  });

  // Pastas no Drive: o pedido é refeito na hora a partir do estado atual e comparado com o que você aprovou (digest).
  function itemDe(s, id) {
    var p = pastaDe(s, id), o = acharOpp(s, id);
    if (!p || !o || p.situacao !== "aberta") return null;
    if (fechada(o)) return { tipo: o.situacao === "entregue" ? "done" : "lixeira", p: p, o: o };
    if (p.nome !== esperado(o)) return { tipo: "renomear", p: p, o: o };
    return null;
  }
  Proto.acao("pf_fechar_pasta", function (s, d) {
    var p = pastaDe(s, d.opp), o = acharOpp(s, d.opp);
    if (!p || !o) return erro("Pasta não encontrada");
    if (p.situacao !== "aberta") return erro("A pasta de " + d.opp + " já foi fechada.");
    var it = itemDe(s, d.opp);
    if (!it || it.tipo === "renomear") return erro("Recusado: " + d.opp + " não está mais entregue nem descartada (agora em " + (NOME[o.situacao] || o.situacao) + "). Nada mudou no Drive.");
    if (digest(it) !== d.digest) return erro("Recusado: o pedido mudou desde que você o viu. Confira de novo.");
    if (it.tipo === "done") { p.nome = "[Done] " + esperado(o); p.situacao = "fechada"; } else { p.situacao = "lixeira"; }
    p.adiada = false;
    s.pf_porta = s.pf_porta || []; s.pf_porta.push({ opp: o.id, acao: it.tipo === "done" ? "Pôr o prefixo [Done] na pasta e no one-pager" : "Mover a pasta para a lixeira", hora: "agora" });
    ativ(s, "Porta Pastas no Drive: fechou a pasta de " + o.id, it.tipo === "done" ? "prefixo [Done]" : "lixeira do Drive, 30 dias");
    return { aviso: "Pasta de " + o.id + (it.tipo === "done" ? " fechada com [Done]" : " na lixeira do Drive (30 dias)") + " · lida de volta e conferida" };
  });
  Proto.acao("pf_renomear_pasta", function (s, d) {
    var it = itemDe(s, d.opp);
    if (!it || it.tipo !== "renomear") return erro("Nada a renomear em " + d.opp);
    if (digest(it) !== d.digest) return erro("Recusado: o pedido mudou desde que você o viu. Confira de novo.");
    it.p.nome = esperado(it.o); it.p.adiada = false;
    s.pf_porta = s.pf_porta || []; s.pf_porta.push({ opp: it.o.id, acao: "Renomear a pasta e o one-pager", hora: "agora" });
    ativ(s, "Renomeou a pasta de " + it.o.id, it.p.nome);
    return { aviso: "Pasta de " + it.o.id + " renomeada" };
  });
  Proto.acao("pf_adiar_pasta", function (s, d) { var p = pastaDe(s, d.opp); if (!p) return {}; p.adiada = true; return { aviso: "Fica para depois: nada foi mudado no Drive" }; });
  Proto.acao("pf_trazer_pasta", function (s, d) { var p = pastaDe(s, d.opp); if (!p) return {}; p.adiada = false; return { aviso: d.opp + " de volta à fila" }; });
  Proto.acao("pf_restaurar_pasta", function (s, d) {
    var p = pastaDe(s, d.opp); if (!p || p.situacao !== "lixeira") return erro("Esta pasta não está na lixeira");
    p.situacao = "aberta"; p.adiada = true;
    ativ(s, "Restaurou da lixeira a pasta de " + d.opp, "Desfazer dentro dos 30 dias");
    return { aviso: "Pasta de " + d.opp + " restaurada da lixeira" };
  });
})();
