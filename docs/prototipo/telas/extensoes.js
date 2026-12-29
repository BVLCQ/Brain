// Extensões (Configurações › Extensões: instaladas, loja, instalar, ligar com a cadeia, desligar e remover, criar com
// o seu agente, modo desenvolvedor, link para área desligada) e a importação do Brain 2 (origem, relatório de
// conferência, a troca e a volta). Regras: N-01..N-09, spec/11 §5–§10, R1–R17, O-04..O-07, C-07, C-08, E-12, spec/09.
// Tudo funciona sobre os dados falsos: ligar e desligar mexe em estado.extensoes (o menu lateral perde e ganha
// Portfólio, Foco e Relatórios), a cadeia liga na ordem do grafo (requires), desligar conta os itens da Revisão que
// saem da fila (O-06) e religar devolve o consentimento das portas (O-07). A importação é um job ao vivo que nunca
// trava a tela (E-12). Prefixo das ações e dos dados: ex_.
(function () {
  "use strict";
  var e = Proto.esc;

  // ---------------------------------------------------------------------------------------------- dados extras
  Object.assign(window.DADOS_INICIAIS, {
    // As 13 oficiais (N-02, N-14), na ordem do desenho. O estado ligada/desligada fica em estado.extensoes (dados.js);
    // as que faltam lá (slack, jira, granola) entram quando o dono mexe nelas.
    ex_oficiais: [
      { id: "hindsight", nome: "Memória Hindsight", cat: "Memória", one: "O provedor de memória: runtime local, LM Studio com bge-m3, bancos, sincronização, reparo e custo.", requires: [], enhances: [],
        acrescenta: ["Configurações › Memória", "passo Memória do wizard", "passo 5 do Auto-sync", "linhas em Saúde"], perm: ["lê originais e transcrições para a memória (escopo sensível)", "rotina no passo 5 do Auto-sync"] },
      { id: "google", nome: "Google (pelo seu agente)", cat: "Fontes", one: "Gmail, Agenda, Drive e Docs lidos pelo conector Google do seu agente; o Drive como destino de exportação.", requires: [], enhances: [],
        acrescenta: ["fontes gmail, gcal, drive e drive-doc", "Conexões › Google", "destino Drive nas exportações", "ferramentas de porta para Foco e Pastas no Drive"], perm: ["usa as ferramentas Gmail, Agenda, Drive e Docs do seu agente"] },
      { id: "slack", nome: "Slack", cat: "Fontes", one: "Canais e conversas do Slack lidos pelo seu agente, dentro da janela que você define.", requires: [], enhances: [],
        acrescenta: ["fonte slack", "checagem em Saúde"], perm: ["usa a ferramenta Slack do seu agente"] },
      { id: "jira", nome: "Jira", cat: "Fontes", one: "Cards do Jira lidos pelo seu agente; um card em Concluído fecha a tarefa ligada (sinal forte).", requires: [], enhances: [],
        acrescenta: ["fonte jira", "sinal forte “card em Concluído”", "chip do card na tarefa"], perm: ["usa a ferramenta Jira do seu agente"] },
      { id: "granola", nome: "Granola", cat: "Fontes", one: "Notas e transcrições de reunião do Granola, lidas pelo seu agente.", requires: [], enhances: [],
        acrescenta: ["fonte granola", "sinal forte “reunião aconteceu”"], perm: ["usa a ferramenta Granola do seu agente", "lê transcrições (escopo sensível)"] },
      { id: "git_repos", nome: "Repositórios Git", cat: "Fontes", one: "Lê repositórios locais (só fetch): um PR mesclado ou commit que cita uma tarefa vira sinal forte.", requires: [], enhances: [],
        acrescenta: ["Configurações › Repositórios", "fonte github", "passo 2 do Auto-sync", "chip do PR na tarefa"], perm: ["lê repositórios locais, só fetch", "passo 2 do Auto-sync"] },
      { id: "processes", nome: "Processos", cat: "Portfólio", prefixo: "PROC-", one: "Mapeia os processos recorrentes: dono, frequência, executores e horas por mês (calculadas pelo modelo).", requires: [], enhances: [],
        acrescenta: ["Portfólio › Processos", "campo “processo” na oportunidade", "importação do Brain 2"], perm: ["lê pessoas e áreas", "escreve só registros PROC-"] },
      { id: "opportunities", nome: "Oportunidades", cat: "Portfólio", prefixo: "OPP-", one: "Funil de oportunidades: estágios, ICE e rubrica, matriz, mapa exportável e promoção a projeto.", requires: [], enhances: ["processes"],
        acrescenta: ["área Portfólio (5)", "itens de Revisão (promoção, ICE sugerido)", "exportação “mapa de oportunidades”", "⌘K: Nova oportunidade"], perm: ["lê planejamento e perguntas", "escreve só registros OPP-"] },
      { id: "opportunity_drive", nome: "Pastas de oportunidade no Drive", cat: "Portfólio", one: "Cria e mantém uma pasta e um one-pager no Google Drive para cada oportunidade, pelo seu agente.", requires: ["opportunities", "google"], enhances: [],
        porta: { nome: "Porta no Drive", campo: "Pasta raiz", exemplo: "link da pasta no Drive", nota: "Ao ligar, o agente cria e sincroniza sozinho. Fechar e renomear continuam pedindo você." },
        acrescenta: ["aba Drive na oportunidade", "porta em Configurações › Portas", "rotina no Auto-sync", "itens de Revisão (fechar, renomear, conflito de tabela)"], perm: ["lê oportunidades, planejamento e perguntas", "usa as ferramentas Drive e Docs do agente", "rotina no Auto-sync"] },
      { id: "focus", nome: "Foco", cat: "Agenda", prefixo: "FOCUS-", one: "Planeja blocos de foco nos seus turnos e grava na sua agenda pelo agente, ou num arquivo ICS.", requires: [], enhances: ["google"],
        porta: { nome: "Porta 1 · Foco", campo: "Agenda onde gravar os blocos", exemplo: "Agenda principal", nota: "Cada plano ainda pede a sua aprovação, item por item, no conteúdo exato." },
        acrescenta: ["página Foco", "bloco “Foco da semana” no Início", "aba Foco na tarefa", "porta Foco", "passo 4 do Auto-sync"], perm: ["lê tarefas, turnos e a agenda livre", "escreve só registros FOCUS-", "passo 4 do Auto-sync"] },
      { id: "reports", nome: "Relatórios", cat: "Relatórios", one: "Semana, recap, relatórios de pessoa e de projeto, e o retrato do painel, em Markdown e HTML interativo.", requires: [], enhances: ["google"],
        acrescenta: ["página Relatórios", "ação “Relatório” em Pessoa e Projeto", "tipos de exportação", "rotina semanal"], perm: ["lê objetivos, tarefas, decisões, conquistas e pessoas", "rotina semanal"] },
      { id: "tailscale", nome: "Celular pelo Tailscale", cat: "Instalação", one: "Dá ao seu celular um caminho até este computador, pela sua rede do Tailscale. Quem entra, você autoriza no Brain.", requires: [], enhances: [],
        acrescenta: ["o caminho em Configurações › Celular", "checagem em Saúde"], perm: ["usa o Tailscale deste computador, só no endereço do Brain"] },
      { id: "brain2_import", nome: "Importar do Brain 2", cat: "Instalação", one: "Importa uma instância do Brain 2, mostra o relatório de conferência e faz a troca, com volta.", requires: [], enhances: [],
        acrescenta: ["opção no Boas-vindas", "Configurações › Instância › Importar do Brain 2", "Instância › Voltar para o Brain 2"], perm: ["lê a pasta do Brain 2 (nunca escreve nela)", "liga as extensões que guardam dados importados"] }
    ],
    // O que uma extensão perde quando a outra, que só a melhora (enhances), desliga.
    ex_menos: { "focus|google": "só o modo ICS (arquivo de agenda)", "reports|google": "só a pasta local, sem o destino Drive", "opportunities|processes": "sem o campo “processo”" },
    // Da comunidade e locais, já instaladas nesta instância.
    ex_instaladas: [
      { id: "encomendas", nome: "Encomendas", origem: "local", autor: "feita pelo seu agente", versao: "0.2.0", caminho: "~/brain-extensoes/encomendas", prefixo: "ENC-", requires: [], enhances: [], ligada: false, registros: 23,
        one: "Controla encomendas antecipadas do balcão: cliente, data de retirada, itens e sinal pago.", acrescenta: ["página Encomendas", "registros ENC-", "⌘K: Nova encomenda"] },
      { id: "retirada_agenda", nome: "Retirada na agenda", origem: "local", autor: "feita pelo seu agente", versao: "0.1.0", caminho: "~/brain-extensoes/retirada-agenda", prefixo: "", requires: ["encomendas", "google"], enhances: [], ligada: false, registros: 0,
        porta: { nome: "Porta de retirada na Agenda", campo: "Agenda onde gravar", exemplo: "Agenda principal", nota: "Cada evento de retirada pede a sua aprovação." },
        one: "Põe cada encomenda com data de retirada na sua agenda, pelo seu agente.", acrescenta: ["evento de retirada na agenda", "porta de retirada"] },
      { id: "validade_insumos", nome: "Validade dos insumos", origem: "catalogo", autor: "@confeitaria-demo", versao: "0.4.1", commit: "7c21e0b", nova: "0.5.0", nova_commit: "d94a1f3", prefixo: "VAL-", requires: [], enhances: [], ligada: true, registros: 51,
        one: "Avisa dois dias antes de um insumo vencer, a partir das notas de entrada.", acrescenta: ["lista Validade", "registros VAL-", "rotina diária 06:00"], erros: ["última rotina: 1 nota sem data de validade (ignorada)"] },
      { id: "diario_forno", nome: "Diário do forno", origem: "catalogo", autor: "@forneiro-demo", versao: "1.1.0", commit: "0f6c2aa", prefixo: "FOR-", requires: [], enhances: [], ligada: false, registros: 38,
        removida: { motivo: "pedia rede sem declarar o host", dia: -1 },
        one: "Registra temperatura e rendimento de cada fornada e mostra a tendência da semana.", acrescenta: ["página Diário do forno", "registros FOR-"] }
    ],
    // O catálogo público BVLCQ/brain-extensions (só as da comunidade; as oficiais vêm com o Brain).
    ex_loja: [
      { id: "cardapio_custos", nome: "Custo de receitas", autor: "@padaria-aberta-demo", versao: "1.2.0", commit: "a3f9c1e", digest: "sha256:4e1f…b20c", cat: "Operação", prefixo: "REC-", instalacoes: 214, atualizada: -9,
        one: "Calcula o custo de cada receita a partir dos insumos (fórmulas seguras) e avisa quando a margem cai.",
        le: ["tarefas", "pessoas", "originais do tipo documento"], sensivel: ["originais do tipo documento"], escreve: "só registros REC- (dela), pelos comandos dela",
        rede: [{ host: "api.precos-demo.example", envia: "nomes de insumos", recebe: "preços" }], rotinas: ["diária, depois do Auto-sync"], porta: null, requires: [] },
      { id: "escala_equipe", nome: "Escala da equipe", autor: "@gestao-pequena-demo", versao: "2.0.1", commit: "e8b40d7", digest: "sha256:91aa…07d3", cat: "Agenda", prefixo: "ESC-", instalacoes: 88, atualizada: -21,
        one: "Monta a escala semanal da equipe a partir dos turnos e grava os horários na agenda, pelo seu agente.",
        le: ["pessoas", "turnos"], sensivel: [], escreve: "só registros ESC-, pelos comandos dela", rede: [], rotinas: ["semanal, domingo 18:00"],
        porta: { nome: "Porta da escala na Agenda", campo: "Agenda da equipe", exemplo: "Agenda Forno & Farinha", nota: "Cada lote de turnos pede a sua aprovação." }, requires: ["google"] },
      { id: "resumo_socios", nome: "Resumo para sócios", autor: "@sociedade-demo", versao: "1.0.3", commit: "91c2f6a", digest: "sha256:c07e…5f12", cat: "Relatórios", prefixo: "", instalacoes: 132, atualizada: -40,
        one: "Junta objetivos, decisões e conquistas da semana num resumo curto para os sócios, em Markdown e HTML.",
        le: ["objetivos", "decisões", "conquistas"], sensivel: [], escreve: "nada no Brain: gera um arquivo de exportação", rede: [], rotinas: ["semanal, sexta 17:00"], porta: null, requires: ["reports"] },
      { id: "notas_fornecedor", nome: "Notas de fornecedor", autor: "@contabil-demo", versao: "0.9.0", commit: "3b7d55e", digest: "sha256:6d2b…e940", cat: "Fontes", prefixo: "NF-", instalacoes: 57, atualizada: -3,
        one: "Lê as notas fiscais de insumos que chegam como documento e soma o gasto por fornecedor no mês.",
        le: ["originais do tipo documento", "pessoas"], sensivel: ["originais do tipo documento"], escreve: "só registros NF-, pelos comandos dela",
        rede: [{ host: "api.nfe-demo.example", envia: "a chave de acesso da nota", recebe: "itens e valores" }], rotinas: ["diária, depois do Auto-sync"], porta: null, requires: [] },
      { id: "validade_insumos", nome: "Validade dos insumos", autor: "@confeitaria-demo", versao: "0.5.0", commit: "d94a1f3", digest: "sha256:0b9c…a771", cat: "Operação", prefixo: "VAL-", instalacoes: 175, atualizada: -2,
        one: "Avisa dois dias antes de um insumo vencer, a partir das notas de entrada.",
        le: ["originais do tipo documento"], sensivel: ["originais do tipo documento"], escreve: "só registros VAL-, pelos comandos dela", rede: [], rotinas: ["diária 06:00"], porta: null, requires: [] }
    ],
    // O consentimento das portas fica guardado quando a extensão desliga e volta quando religa (O-07).
    ex_portas: {
      focus: { consentida: true, alvo: "Agenda principal, pelo seu agente" },
      opportunity_drive: { consentida: true, alvo: "Drive › Forno & Farinha › Oportunidades" }
    },
    ex_desligada_por: {},
    ex_dev: { ligado: true, pasta: "<pasta de dados do Brain>/extensions-dev/",
      nativas: [{ id: "meu-painel", nome: "meu-painel", ligada: true, api: "1.0", pasta: "extensions-dev/meu-painel", avisos: ["usa Brain::Core::Ledger, uma API privada"] }] },
    ex_criar: { passo: 0, pedido: "", publicado: false },
    // A importação do Brain 2: o job (fase e passo) e os números do relatório de conferência.
    ex_imp: { fase: "relatorio", passo: 0, rodadas: 1, pasta: "~/brain", segredos: "criptografar" },
    ex_imp_dados: {
      partes: [["livro-razão (67 tipos de evento)", "os registros e todo o histórico"], ["planejamento", "objetivos, projetos e entregáveis"], ["perfil", "o seu perfil e os turnos"],
        ["originais (412 arquivos)", "copiados; o Brain 2 fica intacto"], ["config", "fontes, memória e portas"]],
      segredos: ["ANTHROPIC_API_KEY", "GITHUB_TOKEN", "SLACK_BOT_TOKEN"],
      ligar: ["processes", "opportunities", "opportunity_drive", "focus", "git_repos", "slack", "granola"],
      numeros: [["1.204", "eventos lidos"], ["1.204", "importados"], ["0", "conflitos de código"], ["412", "originais copiados"]],
      tipos: [["task.*", 9, 412, 412], ["planning.*", 8, 97, 97], ["opportunity.*", 7, 144, 144], ["proposal.*", 6, 188, 188], ["doc.*", 6, 203, 203],
        ["process.*", 5, 38, 38], ["decision.*", 4, 61, 61], ["message.* (só histórico)", 3, 27, 27], ["outros 19 tipos", 19, 34, 34]],
      abertos: [["Tarefas abertas (minhas)", "5", "5"], ["Aguardando outros", "3", "3"], ["Observando", "1", "1"], ["Atrasadas", "1", "1"], ["Propostas e perguntas abertas", "4", "4"]],
      objetivos: [["GOAL-1 Abrir o segundo ponto", "31% · em risco", "31% · em risco"], ["GOAL-2 Primeiro ponto sem sustos", "40% · em dia", "40% · em dia"], ["GOAL-3 Parceria com produtores", "0% · em dia", "0% · em dia"]],
      codigos: [["TASK", "A-0012", "TASK-0012", "TASK-0013"], ["GOAL", "G3", "GOAL-3", "GOAL-4"], ["PROJ", "P4.1", "PROJ-4.1", "PROJ-5"], ["DEC", "D5", "DEC-0005", "DEC-0006"], ["OPP", "OPP-0006", "OPP-0006", "OPP-0007"], ["PROC", "PROC-0003", "PROC-0003", "PROC-0004"]],
      arquivos: { copiados: 412, faltando: 0, pulados: [["video-vistoria-esquina.mov", "1,3 GB", "limite 200 MB"]] }
    }
  });

  // ---------------------------------------------------------------------------------------------- o registro
  function novo(c) { return !!(c.estado.sessao && c.estado.sessao.pessoa_id === "primeira-vez"); }
  function oficiais(s) { return s.ex_oficiais || []; }
  function instaladasDe(s) { return s.ex_instaladas || []; }
  function regOf(s, id) { return (s.extensoes || []).find(function (x) { return x.id === id; }); }
  function ext(s, id) {
    var o = oficiais(s).find(function (x) { return x.id === id; });
    if (o) { var r = regOf(s, id); return Object.assign({ requires: [], enhances: [], acrescenta: [] }, o, { tipo: "oficial", ligada: !r || !!r.ligada }); }
    var i = instaladasDe(s).find(function (x) { return x.id === id; });
    if (i) return Object.assign({ requires: [], enhances: [], acrescenta: [] }, i, { tipo: i.origem === "local" ? "local" : "comunidade", ligada: !!i.ligada });
    return null;
  }
  function todas(s) { return oficiais(s).map(function (o) { return ext(s, o.id); }).concat(instaladasDe(s).map(function (i) { return ext(s, i.id); })); }
  function loja(s, id) { return (s.ex_loja || []).find(function (x) { return x.id === id; }); }
  function nome(s, id) { var x = ext(s, id) || loja(s, id); return x ? x.nome : id; }
  function ligada(s, id) { var x = ext(s, id); return !!(x && x.ligada); }
  function setLigada(s, id, v, por) {
    s.ex_desligada_por = s.ex_desligada_por || {};
    if (oficiais(s).some(function (o) { return o.id === id; })) {
      var r = regOf(s, id);
      if (!r) { r = { id: id, nome: nome(s, id), ligada: v }; s.extensoes = s.extensoes || []; s.extensoes.push(r); }
      r.ligada = v;
    } else { var i = instaladasDe(s).find(function (x) { return x.id === id; }); if (i) i.ligada = v; }
    if (v) delete s.ex_desligada_por[id]; else if (por && por !== id) s.ex_desligada_por[id] = por;
  }
  // A cadeia para ligar: o que ela exige (requires), na ordem do grafo, terminando nela.
  function cadeia(s, id) {
    var ordem = [];
    (function visitar(x, pilha) {
      if (pilha.indexOf(x) >= 0) return;
      var y = ext(s, x) || loja(s, x);
      ((y && y.requires) || []).forEach(function (r) { visitar(r, pilha.concat([x])); });
      if (ordem.indexOf(x) < 0) ordem.push(x);
    })(id, []);
    return ordem;
  }
  // Quem depende dela (requires, em cadeia), as mais distantes primeiro. Sem "todos": só as ligadas.
  function dependentes(s, id, todos) {
    var out = [], lista = todas(s);
    (function visitar(x, pilha) {
      lista.forEach(function (y) {
        if ((todos || y.ligada) && (y.requires || []).indexOf(x) >= 0 && pilha.indexOf(y.id) < 0) {
          visitar(y.id, pilha.concat([y.id]));
          if (out.indexOf(y.id) < 0) out.push(y.id);
        }
      });
    })(id, [id]);
    return out;
  }
  // As que só são melhoradas (enhances) continuam ligadas, com menos.
  function comMenos(s, ids) {
    return todas(s).filter(function (y) { return y.ligada && ids.indexOf(y.id) < 0 && (y.enhances || []).some(function (h) { return ids.indexOf(h) >= 0; }); })
      .map(function (y) {
        return { id: y.id, nome: y.nome, frase: y.enhances.filter(function (h) { return ids.indexOf(h) >= 0; }).map(function (h) { return (s.ex_menos || {})[y.id + "|" + h] || "sem a parte que vem de " + nome(s, h); }).join("; ") };
      });
  }
  // O-06: os itens da Revisão destas extensões. Saem da fila ao desligar (as telas filtram por B.ligada) e voltam ao ligar.
  function pendentes(s, ids) { return (s.revisao || []).filter(function (it) { return it.extensao && ids.indexOf(it.extensao) >= 0; }); }
  function itensTxt(n) { return n === 1 ? "1 item espera você" : n + " itens esperam você"; }
  function erros(s, x) {
    var l = (x.erros || []).slice();
    (s.saude || []).forEach(function (h) { if (h.nivel !== "ok" && x.tipo === "oficial" && String(h.titulo).toLowerCase().indexOf(x.nome.toLowerCase()) >= 0) l.push(h.titulo + ": " + h.detalhe); });
    return l;
  }
  function registrar(s, o_que, detalhe) { s.atividade = s.atividade || []; s.atividade.push({ hora: "agora", quem: "você", o_que: o_que, detalhe: detalhe }); }
  function lista(nomes) { return nomes.length < 2 ? nomes.join("") : nomes.slice(0, -1).join(", ") + " e " + nomes[nomes.length - 1]; }

  // Ligar com a cadeia: o que falta, na ordem; portas pedem consentimento só na primeira vez (O-07).
  function ligarCadeia(s, id, d) {
    var alvo = ext(s, id);
    if (!alvo) return { erro: "Esta extensão não está instalada." };
    if (alvo.removida) return { erro: alvo.nome + " foi removida do catálogo e não liga mais: " + alvo.removida.motivo + "." };
    var ordem = cadeia(s, id), faltam = ordem.filter(function (x) { return !ext(s, x); });
    if (faltam.length) return { erro: "Falta instalar " + lista(faltam.map(function (x) { return nome(s, x); })) + "." };
    var off = ordem.filter(function (x) { return !ligada(s, x); });
    s.ex_portas = s.ex_portas || {};
    var restauradas = [], novas = [];
    for (var i = 0; i < off.length; i++) {
      var y = ext(s, off[i]);
      if (!y.porta) continue;
      var p = s.ex_portas[y.id];
      if (p && p.consentida) { restauradas.push(y.porta.nome); continue; }
      var v = d && d["porta_" + y.id] != null ? String(d["porta_" + y.id]).trim() : "";
      if (!v) return { erro: "A " + y.porta.nome + " precisa do seu consentimento: preencha “" + y.porta.campo + "”." };
      novas.push([y.id, v]);
    }
    novas.forEach(function (n) { s.ex_portas[n[0]] = { consentida: true, alvo: n[1] }; });
    off.forEach(function (x) { setLigada(s, x, true); registrar(s, "Ligou " + nome(s, x), x === id ? "pedido seu" : "na cadeia de " + alvo.nome); });
    return { ligadas: off, restauradas: restauradas, voltaram: pendentes(s, off).length };
  }
  function avisoLigar(s, r) {
    if (!r.ligadas.length) return "Já estava ligada";
    var t = r.ligadas.length > 1 ? "Ligadas na ordem: " + r.ligadas.map(function (x) { return nome(s, x); }).join(" → ") : nome(s, r.ligadas[0]) + " ligada";
    if (r.restauradas.length) t += " · " + lista(r.restauradas) + " volta com o consentimento de antes";
    if (r.voltaram) t += " · " + (r.voltaram === 1 ? "1 item voltou" : r.voltaram + " itens voltaram") + " para a Revisão";
    return t;
  }
  function desligar(s, id) {
    var deps = dependentes(s, id), ids = deps.concat([id]), pend = pendentes(s, ids).length;
    ids.forEach(function (x) { setLigada(s, x, false, id); registrar(s, "Desligou " + nome(s, x), x === id ? "pedido seu · nenhum dado apagado" : "depende de " + nome(s, id) + " · nenhum dado apagado"); });
    return { ids: ids, pend: pend };
  }
  function avisoDesligar(s, r) {
    var t = (r.ids.length > 1 ? "Desligadas: " + lista(r.ids.map(function (x) { return nome(s, x); })) : nome(s, r.ids[0]) + " desligada") + ". Nenhum dado apagado.";
    if (r.pend) t += " " + (r.pend === 1 ? "1 item saiu" : r.pend + " itens saíram") + " da Revisão e volta quando você ligar.";
    return t;
  }

  // ---------------------------------------------------------------------------------------------- ações
  function erro(t) { return { aviso: t, tipo: "erro" }; }
  // Ir para a rota em que já se está não dispara hashchange: aí o motor precisa redesenhar (ir: null).
  function destino(d) {
    if (!d) return null;
    var atual = Proto.rotaSemAlt(Proto.rota()).replace(/[?&]solo=1/, "");
    return String(d).replace(/^#?\/?/, "").replace(/[?&]alt=[^&]*/, "") === atual ? null : d;
  }
  function acao(nome, fn) { Proto.acao(nome, function (s, d) { var r = fn(s, d) || {}; if (r.ir) r.ir = destino(r.ir); return r; }); }
  acao("ex_alternar", function (s, d) {
    var x = ext(s, d.id); if (!x) return erro("Extensão não encontrada");
    var volta = d.voltar ? "?voltar=" + encodeURIComponent(d.voltar) : "";
    if (x.ligada) {
      var deps = dependentes(s, x.id);
      if (deps.length || pendentes(s, deps.concat([x.id])).length) return { ir: "#/ext-desligar/" + x.id + volta };
      return { aviso: avisoDesligar(s, desligar(s, x.id)), ir: d.voltar || null };
    }
    if (x.removida) return erro(x.nome + " foi removida do catálogo e não liga mais: " + x.removida.motivo + ".");
    var off = cadeia(s, x.id).filter(function (y) { return !ligada(s, y); });
    var portaNova = off.some(function (y) { var z = ext(s, y); return z && z.porta && !((s.ex_portas || {})[y] || {}).consentida; });
    if (off.length > 1 || portaNova) return { ir: "#/ext-cadeia/" + x.id + volta };
    var r = ligarCadeia(s, x.id, {});
    if (r.erro) return erro(r.erro);
    return { aviso: avisoLigar(s, r), ir: d.voltar || null };
  });
  acao("ex_ligar", function (s, d) {
    var r = ligarCadeia(s, d.id, d);
    if (r.erro) return erro(r.erro);
    return { aviso: avisoLigar(s, r), ir: d.voltar || "#/ext-instaladas?sel=" + d.id };
  });
  acao("ex_desligar", function (s, d) {
    var x = ext(s, d.id); if (!x) return erro("Extensão não encontrada");
    if (!x.ligada) return { aviso: x.nome + " já está desligada", ir: d.voltar || "#/ext-instaladas" };
    return { aviso: avisoDesligar(s, desligar(s, x.id)), ir: d.voltar || "#/ext-instaladas?sel=" + d.id };
  });
  acao("ex_remover", function (s, d) {
    var x = ext(s, d.id); if (!x) return erro("Extensão não encontrada");
    if (x.tipo === "oficial") return erro("As oficiais vêm com o Brain e não se removem: dá para desligar.");
    var deps = dependentes(s, x.id, true);
    if (deps.length && d.com_dependentes !== "1") return erro("Remover é recusado enquanto " + lista(deps.map(function (y) { return nome(s, y); })) + " depender dela. Use “Remover os dois”.");
    var ids = deps.concat([x.id]), exportar = d.exportar === "1" || d.exportar === "on", nomes = ids.map(function (y) { return nome(s, y); });
    s.ex_instaladas = instaladasDe(s).filter(function (i) { return ids.indexOf(i.id) < 0; });
    ids.forEach(function (y, k) { if (s.ex_portas) delete s.ex_portas[y]; registrar(s, "Removeu " + nomes[k], exportar ? "registros exportados antes em JSONL · os registros ficaram" : "os registros ficaram"); });
    return { aviso: "Removida" + (ids.length > 1 ? "s: " + lista(nomes) : ": " + x.nome) + (exportar ? " · exportado antes em ~/Downloads/" + x.id + ".jsonl" : "") + " · os registros ficaram", ir: "#/ext-instaladas" };
  });
  acao("ex_atualizar", function (s, d) {
    var i = instaladasDe(s).find(function (x) { return x.id === d.id; }); if (!i) return erro("Extensão não encontrada");
    if (!i.nova) return { aviso: i.nome + " já está na última versão" };
    i.versao = i.nova; i.commit = i.nova_commit; delete i.nova; delete i.nova_commit;
    registrar(s, "Atualizou " + i.nome, "v" + i.versao + " · fixada em " + i.commit);
    return { aviso: i.nome + " atualizada para " + i.versao + " · fixada em " + i.commit };
  });
  acao("ex_instalar", function (s, d) {
    var l = loja(s, d.id); if (!l) return erro("Extensão não encontrada no catálogo");
    var ja = instaladasDe(s).find(function (x) { return x.id === l.id; });
    if (ja && s.sessao && s.sessao.pessoa_id === "primeira-vez" && !ja.agora) { ja.agora = true; ja.ligada = true; return { aviso: l.nome + " instalada e ligada", ir: "#/ext-instaladas?sel=" + l.id }; }
    if (ja) return { aviso: l.nome + " já está instalada", ir: "#/ext-instaladas?sel=" + l.id };
    if ((l.rede || []).length && String(d.ok || "").trim().toLowerCase() !== "ok") return erro("Para liberar a rede, digite ok");
    if (l.porta && !String(d.porta || "").trim()) return erro("A " + l.porta.nome + " precisa do seu consentimento: preencha “" + l.porta.campo + "”");
    var faltam = (l.requires || []).filter(function (r) { return !ext(s, r); });
    if (faltam.length) return erro("Falta instalar " + lista(faltam.map(function (x) { return nome(s, x); })) + " antes.");
    var ligou = [];
    for (var k = 0; k < (l.requires || []).length; k++) {
      if (ligada(s, l.requires[k])) continue;
      var rr = ligarCadeia(s, l.requires[k], d); if (rr.erro) return erro(rr.erro);
      ligou = ligou.concat(rr.ligadas);
    }
    var nova = JSON.parse(JSON.stringify(l));
    s.ex_instaladas = instaladasDe(s).concat([Object.assign(nova, { origem: "catalogo", ligada: true, agora: true, registros: 0, acrescenta: ["registros " + (l.prefixo || "próprios"), "rotina " + (l.rotinas || [""])[0]] })]);
    if (l.porta) { s.ex_portas = s.ex_portas || {}; s.ex_portas[l.id] = { consentida: true, alvo: String(d.porta).trim() }; }
    registrar(s, "Instalou " + l.nome, "v" + l.versao + " · fixada em " + l.commit + ((l.rede || []).length ? " · rede liberada para " + l.rede.map(function (r) { return r.host; }).join(", ") : ""));
    return { aviso: l.nome + " instalada e ligada" + (ligou.length ? " · ligou junto: " + lista(ligou.map(function (x) { return nome(s, x); })) : ""), ir: "#/ext-instaladas?sel=" + l.id };
  });
  acao("ex_instalar_pasta", function (s, d) {
    var v = String(d.origem || "").trim();
    if (!v) return erro("Diga a pasta ou o endereço Git");
    if (/\.zip$/i.test(v)) return erro("Extensões não instalam de zip: use uma pasta ou um endereço Git");
    if (/^http:\/\//i.test(v)) return erro("Só endereços https");
    var base = v.replace(/\/+$/, "").split("/").pop().replace(/\.git$/i, "") || "extensao";
    var id = "local_" + base.toLowerCase().replace(/[^a-z0-9]+/g, "_");
    if (ext(s, id)) return erro(base + " já está instalada");
    var git = /^https:\/\//i.test(v);
    s.ex_instaladas = instaladasDe(s).concat([{ id: id, nome: base, origem: "local", autor: git ? "endereço Git" : "pasta local", caminho: v, versao: "0.1.0", prefixo: "", requires: [], enhances: [], ligada: true, agora: true, registros: 0,
      one: "Declarativa instalada de " + (git ? "um endereço Git" : "uma pasta local") + "; passou na mesma validação do catálogo.", acrescenta: ["o que o manifesto declara"] }]);
    registrar(s, "Instalou " + base, "local, não listada · " + v);
    return { aviso: base + " instalada como local, não listada · validação ok", ir: "#/ext-instaladas?sel=" + id };
  });
  acao("ex_loja_buscar", function (s, d) {
    var q = String(d.q || "").trim(), cat = d.cat || "";
    var partes = []; if (q) partes.push("q=" + encodeURIComponent(q)); if (cat) partes.push("cat=" + encodeURIComponent(cat));
    return { ir: "#/ext-loja" + (partes.length ? "?" + partes.join("&") : "") };
  });
  acao("ex_dev_ligar", function (s, d) {
    if (String(d.ok || "").trim().toLowerCase() !== "ok") return erro("Para ligar o modo desenvolvedor, digite ok");
    s.ex_dev.ligado = true; s.ex_dev.agora = true;
    registrar(s, "Ligou o modo desenvolvedor", "consentimento digitado");
    return { aviso: "Modo desenvolvedor ligado. As nativas da pasta ficam desligadas até você ligar cada uma." };
  });
  acao("ex_dev_desligar", function (s) {
    s.ex_dev.ligado = false; s.ex_dev.agora = false;
    (s.ex_dev.nativas || []).forEach(function (n) { n.ligada = false; });
    registrar(s, "Desligou o modo desenvolvedor", "as nativas desligaram; as garantias voltam");
    return { aviso: "Modo desenvolvedor desligado · as garantias voltam" };
  });
  acao("ex_dev_alternar", function (s, d) {
    if (!s.ex_dev.ligado) return erro("Ligue o modo desenvolvedor antes");
    var n = (s.ex_dev.nativas || []).find(function (x) { return x.id === d.id; }); if (!n) return erro("Nativa não encontrada");
    n.ligada = !n.ligada;
    registrar(s, (n.ligada ? "Ligou " : "Desligou ") + n.nome, "nativa local");
    return { aviso: n.nome + (n.ligada ? " ligada · garantias suspensas enquanto ela estiver ligada" : " desligada") };
  });
  acao("ex_dev_procurar", function (s) {
    var n = (s.ex_dev.nativas || []).length;
    return { aviso: "Pasta lida: " + (n === 1 ? "1 nativa encontrada" : n + " nativas encontradas") + " · validação: " + (n ? "1 aviso de API privada" : "nada a avisar") };
  });
  var PEDIDO = "Quero registrar as sobras de pão no fim do dia: produto, quantidade e destino (doação, ração ou lixo), e ver o total da semana.";
  acao("ex_criar_pedir", function (s, d) {
    var p = String(d.pedido || "").trim(); if (!p) return erro("Escreva o que você quer pedir ao agente");
    s.ex_criar = { passo: 1, pedido: p, publicado: false };
    return { aviso: "Seu agente montou a extensão e a validação rodou" };
  });
  acao("ex_criar_previa", function (s) { if (s.ex_criar.passo < 1) return erro("Peça ao agente primeiro"); s.ex_criar.passo = Math.max(2, s.ex_criar.passo); return { aviso: "Prévia aberta numa instância descartável com a padaria demo" }; });
  acao("ex_criar_instalar", function (s) {
    if (s.ex_criar.passo < 2) return erro("Veja a prévia antes de instalar");
    if (!ext(s, "sobras_do_dia")) s.ex_instaladas = instaladasDe(s).concat([{ id: "sobras_do_dia", nome: "Sobras do dia", origem: "local", autor: "feita pelo seu agente", versao: "0.1.0", caminho: "~/brain-extensoes/sobras-do-dia", prefixo: "SOB-", requires: [], enhances: [], ligada: true, agora: true, registros: 0,
      one: "Registra as sobras de pão no fim do dia (produto, quantidade, destino) e mostra o total da semana.", acrescenta: ["página Sobras do dia", "registros SOB-", "⌘K: Nova sobra"] }]);
    s.ex_criar.passo = 3;
    registrar(s, "Instalou Sobras do dia", "local, não listada · feita pelo seu agente");
    return { aviso: "Sobras do dia instalada como local, não listada" };
  });
  acao("ex_criar_publicar", function (s) {
    if (s.ex_criar.passo < 3) return erro("Instale antes de publicar");
    s.ex_criar.publicado = true;
    return { aviso: "O agente abriu a PR no catálogo; ela entra sozinha quando a validação passar" };
  });
  acao("ex_criar_recomecar", function (s) { s.ex_criar = { passo: 0, pedido: "", publicado: false }; return { aviso: "Pronto para um pedido novo" }; });

  // A importação: um job ao vivo (E-12) que anda sozinho e nunca trava a tela.
  var LER = [["Ler o livro-razão", "1.204 eventos, 67 tipos"], ["Ler o planejamento", "3 objetivos, 4 projetos, 10 entregáveis"], ["Ler o perfil e a config", "turnos, fontes, memória e portas"],
    ["Copiar os originais", "412 arquivos · o Brain 2 fica intacto"], ["Ligar as extensões que guardam dados importados", "antes de escrever os registros delas (N-09)"], ["Montar o relatório de conferência", "num banco novo, que nunca sai da máquina"]];
  function passosTroca(s) {
    var mem = ligada(s, "hindsight");
    return [["Backup local e primeiro backup do Brain 3", ""], ["Parar as rotinas e a ponte do Brain 2", "arquivos guardados à parte"], ["Re-registrar os agentes", "brain3 → brain"],
      ["Renomear o app para Brain", ""], ["Reconstruir a memória", mem ? "via Hindsight · 412 documentos" : "pulado: sem provedor de memória", mem ? null : "skip"], ["Registrar a troca no histórico", ""]];
  }
  function ligarImportadas(s) {
    var ligou = [];
    (s.ex_imp_dados.ligar || []).forEach(function (id) {
      if (ligada(s, id) || !ext(s, id)) return;
      var y = ext(s, id); s.ex_portas = s.ex_portas || {};
      if (y.porta && !(s.ex_portas[id] || {}).consentida) s.ex_portas[id] = { consentida: true, alvo: "da config do Brain 2" };
      var r = ligarCadeia(s, id, {}); if (!r.erro) ligou = ligou.concat(r.ligadas);
    });
    s.ex_imp.ligou = ligou;
  }
  var relogio = null;
  function agendar() { if (!relogio) relogio = setTimeout(tique, 900); }
  function tique() {
    relogio = null;
    var s = Proto.estado; if (!s || !s.ex_imp) return;
    var j = s.ex_imp; if (j.fase !== "lendo" && j.fase !== "trocando") return;
    var total = j.fase === "lendo" ? LER.length : passosTroca(s).length, fim = false, msg = "";
    if (j.fase === "lendo" && j.passo === 4) ligarImportadas(s);
    j.passo++;
    if (j.passo >= total) {
      fim = true;
      if (j.fase === "lendo") { j.fase = "relatorio"; j.rodadas = (j.rodadas || 0) + 1; msg = "Importação pronta: o relatório de conferência está esperando você"; registrar(s, "Importou do Brain 2", "1.204 eventos · rodada " + j.rodadas); }
      else { j.fase = "trocado"; msg = "Troca feita: agora este é o Brain"; registrar(s, "Trocou para o Brain 3", "o Brain 2 fica intacto; a volta continua disponível"); }
    }
    Proto.salvar();
    var tela = Proto.rota().tela;
    if (/^imp-/.test(tela)) { var y = window.scrollY || 0; Proto.render(); window.scrollTo(0, y); }
    if (fim) Proto.aviso(msg); else agendar();
  }
  setTimeout(function retomar() {
    if (!Proto.estado) { setTimeout(retomar, 400); return; }
    var j = Proto.estado.ex_imp; if (j && (j.fase === "lendo" || j.fase === "trocando")) agendar();
  }, 400);

  acao("ex_imp_segredos", function (s, d) {
    if (!d.segredos) return erro("Escolha o que fazer com os segredos");
    s.ex_imp.segredos = d.segredos;
    return { aviso: d.segredos === "criptografar" ? "Os segredos entram criptografados; os valores nunca aparecem" : "Você digita os segredos de novo depois", ir: d.depois || null };
  });
  acao("ex_imp_pasta", function (s, d) {
    var p = String(d.pasta || "").trim(); if (!p) return erro("Aponte a pasta do Brain 2");
    s.ex_imp.pasta = p; return { aviso: "Brain 2 encontrado em " + p, ir: d.depois || null };
  });
  acao("ex_imp_iniciar", function (s, d) {
    if (!ligada(s, "brain2_import")) return erro("Ligue a extensão Importar do Brain 2 antes");
    var j = s.ex_imp;
    if (j.fase === "lendo" || j.fase === "trocando") return erro("Já tem um job rodando: espere ele terminar");
    if (j.fase === "trocado") return erro("A troca já foi feita. Para importar de novo, volte para o Brain 2 antes.");
    var pasta = String(d.pasta || j.pasta || "").trim(), seg = d.segredos || j.segredos;
    if (!pasta) return erro("Aponte a pasta do Brain 2");
    if (!seg) return erro("Escolha o que fazer com os segredos");
    Object.assign(j, { fase: "lendo", passo: 0, pasta: pasta, segredos: seg });
    agendar();
    return { aviso: "Importação começou. Pode sair desta tela: ela continua sozinha.", ir: "#/imp-relatorio" };
  });
  acao("ex_imp_rodar_de_novo", function (s) {
    var j = s.ex_imp; if (j.fase !== "relatorio") return erro("Só dá para rodar de novo com o relatório pronto e antes da troca");
    Object.assign(j, { fase: "lendo", passo: 0 }); agendar();
    return { aviso: "Rodando de novo: esta rodada substitui o banco importado" };
  });
  acao("ex_imp_continuar", function (s) { agendar(); return { aviso: "Continuando o job" }; });
  acao("ex_imp_usar", function (s, d) {
    var j = s.ex_imp; if (j.fase !== "relatorio") return erro("Primeiro importe e confira o relatório");
    if (d.confirmo !== "on") return erro("Marque que você entendeu: as rotinas do Brain 2 param");
    Object.assign(j, { fase: "trocando", passo: 0 }); agendar();
    return { aviso: "A troca começou. Pode sair desta tela.", ir: "#/imp-troca" };
  });
  acao("ex_imp_voltar", function (s, d) {
    var j = s.ex_imp; if (j.fase !== "trocado") return erro("Só dá para voltar depois da troca");
    if (d.confirmo !== "on") return erro("Marque que você entendeu: o que fez no Brain 3 fica no Brain 3");
    j.fase = "voltou"; registrar(s, "Voltou para o Brain 2", "rotinas e registros dos agentes restaurados");
    return { aviso: "De volta ao Brain 2: ele roda na pasta intacta. O que você fez aqui fica aqui." };
  });
  acao("ex_imp_exportar", function () { return { aviso: "Exportação JSONL salva em ~/Downloads/brain3-desde-a-troca.jsonl" }; });
  acao("ex_imp_de_novo", function (s) { if (s.ex_imp.fase !== "voltou") return erro("Nada a refazer"); s.ex_imp.fase = "relatorio"; return { aviso: "O relatório da última rodada está de volta", ir: "#/imp-relatorio" }; });

  // Esc fecha o diálogo (volta para a página de baixo); ⌘↵ confirma.
  document.addEventListener("keydown", function (ev) {
    if (document.querySelector("dialog#ir-para[open], dialog#atividade[open]")) return;
    var d = document.querySelector("[data-ex-esc]"); if (!d) return;
    if (ev.key === "Escape") { ev.preventDefault(); Proto.ir(d.getAttribute("data-ex-esc")); }
    else if (ev.key === "Enter" && (ev.metaKey || ev.ctrlKey)) {
      var f = d.querySelector("form[data-acao]"); if (!f) return;
      ev.preventDefault(); if (f.requestSubmit) f.requestSubmit(); else f.dispatchEvent(new Event("submit", { bubbles: true, cancelable: true }));
    }
  });

  // ---------------------------------------------------------------------------------------------- peças comuns
  function rot(t) { return '<p class="text-xs uppercase tracking-wider text-muted mb-1">' + e(t) + "</p>"; }
  function migalhas(itens) {
    return '<div class="breadcrumbs text-sm text-muted py-0 mb-1"><ul>' + itens.map(function (it) { return "<li>" + (it[1] ? '<a data-ir="' + e(it[1]) + '">' + e(it[0]) + "</a>" : e(it[0])) + "</li>"; }).join("") + "</ul></div>";
  }
  var ABAS = [["ext-instaladas", "Instaladas"], ["ext-loja", "Loja"], ["ext-criar", "Criar com seu agente"], ["ext-dev", "Modo desenvolvedor"]];
  function abas(ativa) {
    return '<div role="tablist" class="tabs tabs-border mb-4 flex-nowrap overflow-x-auto">' + ABAS.map(function (a) {
      return '<a role="tab" class="tab whitespace-nowrap' + (a[0] === ativa ? " tab-active" : "") + '" data-ir="#/' + a[0] + '">' + e(a[1]) + "</a>";
    }).join("") + "</div>";
  }
  function devDe(c) { var d = c.estado.ex_dev || { ligado: false, nativas: [] }; return novo(c) ? { ligado: !!(d.ligado && d.agora), pasta: d.pasta, nativas: d.agora ? d.nativas || [] : [] } : d; }
  function avisoDev(c) {
    var d = devDe(c), on = d.ligado ? (d.nativas || []).filter(function (n) { return n.ligada; }) : [];
    if (!on.length) return "";
    return '<div role="alert" class="alert alert-error alert-soft mb-4"><span>⚠</span><span class="flex-1">Garantias suspensas: ' + e(lista(on.map(function (n) { return n.nome; }))) + " tem acesso total ao processo do Brain.</span>" +
      '<a class="btn btn-sm btn-ghost" data-ir="#/ext-dev">Modo desenvolvedor</a></div>';
  }
  function paginaExt(c, ativa, conteudo, opts) {
    var inicio = novo(c) && ativa === "ext-instaladas" ? '<div role="alert" class="alert alert-info alert-soft mb-4"><span>Instalação nova: as 13 oficiais vêm com o Brain. Ligue só o que você usa; da comunidade, ainda nada.</span></div>' : "";
    return B.moldura(c, "cfg-visao", migalhas([["Configurações", "#/cfg-visao"], ["Extensões", null]]) +
      B.cabecalho("Extensões", "Ligue só o que você usa. Ligar e desligar nunca apaga dados.") + abas(ativa) + avisoDev(c) + inicio + conteudo, opts);
  }
  function outras(c) { var s = c.estado; return instaladasDe(s).filter(function (i) { return !novo(c) || i.agora; }).map(function (i) { return ext(s, i.id); }); }
  function oficiaisV(c) { var s = c.estado; return oficiais(s).map(function (o) { return ext(s, o.id); }); }

  function chave(x, voltar, tam) {
    return '<input type="checkbox" class="toggle ' + (tam || "toggle-sm") + ' toggle-success shrink-0"' + (x.ligada ? " checked" : "") + (x.removida ? " disabled" : "") +
      ' data-acao="ex_alternar" data-id="' + e(x.id) + '"' + (voltar ? ' data-voltar="' + e(voltar) + '"' : "") + ' aria-label="' + e((x.ligada ? "Desligar " : "Ligar ") + x.nome) + '" title="' + (x.ligada ? "Desligar" : "Ligar") + '">';
  }
  function estadoChip(s, x) {
    if (x.removida) return '<span class="badge badge-sm badge-error badge-soft">removida do catálogo</span>';
    if (x.ligada) return '<span class="badge badge-sm badge-success badge-soft">ligada</span>';
    var por = (s.ex_desligada_por || {})[x.id];
    return '<span class="badge badge-sm badge-ghost">' + (por ? "desligada junto com " + e(nome(s, por)) : "desligada") + "</span>";
  }
  function origemChip(x) {
    if (x.tipo === "oficial") return '<span class="badge badge-sm badge-ghost">oficial</span>';
    if (x.tipo === "local") return '<span class="badge badge-sm badge-ghost">local, não listada</span>';
    return '<span class="badge badge-sm badge-info badge-soft">catálogo · comunidade</span>';
  }
  function origemTxt(x) {
    if (x.tipo === "oficial") return "Oficial · vem com o Brain 3.0.0 e atualiza junto";
    if (x.tipo === "local") return "Local, não listada · " + (x.autor || "") + (x.caminho ? " · " + x.caminho : "") + " · v" + (x.versao || "0.1.0");
    return "Catálogo · " + (x.autor || "") + " · v" + (x.versao || "") + " · fixada em " + (x.commit || "");
  }
  function nomesEstado(s, ids) {
    if (!ids.length) return "nada";
    return ids.map(function (i) { return e(nome(s, i)) + ' <span class="text-xs ' + (ligada(s, i) ? "text-success" : "text-muted") + '">(' + (ligada(s, i) ? "ligada" : "desligada") + ")</span>"; }).join(", ");
  }
  function acoesExt(c, x, compacto) {
    var b = [];
    if (x.removida) b.push('<button class="btn btn-sm btn-error btn-soft" data-acao="ex_remover" data-id="' + e(x.id) + '" data-exportar="1" data-com_dependentes="1">Exportar e remover</button>');
    if (x.nova) b.push('<button class="btn btn-sm" data-acao="ex_atualizar" data-id="' + e(x.id) + '">Atualizar para ' + e(x.nova) + "</button>");
    if (x.tipo !== "oficial" && !x.removida) b.push('<a class="btn btn-sm btn-ghost" data-ir="#/ext-desligar/' + e(x.id) + '?remover=1">Remover…</a>');
    if (!compacto && x.ligada && x.tipo === "oficial" && x.id === "brain2_import") b.push('<a class="btn btn-sm btn-ghost" data-ir="#/imp-origem">Abrir a importação</a>');
    return b.length ? '<div class="flex flex-wrap gap-2">' + b.join("") + "</div>" : "";
  }
  function detalhe(c, x, voltar) {
    var s = c.estado;
    var deps = todas(s).filter(function (y) { return (y.requires || []).indexOf(x.id) >= 0; }).map(function (y) { return y.id; });
    var melhora = todas(s).filter(function (y) { return (y.enhances || []).indexOf(x.id) >= 0; }).map(function (y) { return y.id; });
    var err = erros(s, x), p = x.porta ? (s.ex_portas || {})[x.id] : null, pend = pendentes(s, [x.id]).length;
    return '<div class="flex flex-col gap-3">' +
      '<div class="flex flex-wrap items-center gap-2"><h3 class="text-lg font-semibold flex-1 min-w-0">' + e(x.nome) + "</h3>" + estadoChip(s, x) + chave(x, voltar, "toggle-md") + "</div>" +
      '<p class="text-sm">' + e(x.one) + '</p><p class="text-xs text-muted">' + e(origemTxt(x)) + (x.registros != null ? " · " + e(x.registros) + " registros guardados" : "") + "</p>" +
      (x.removida ? '<div role="alert" class="alert alert-error alert-soft text-sm"><span>Removida do catálogo e desligada em todas as máquinas na checagem diária (kill switch): ' + e(x.removida.motivo) + ". Os registros ficaram; exporte antes de remover. Saúde também mostra.</span></div>" : "") +
      "<div>" + rot("O que ela acrescenta ao Brain") + '<ul class="list-disc ml-5 text-sm">' + (x.acrescenta || []).map(function (a) { return "<li>" + e(a) + "</li>"; }).join("") + "</ul></div>" +
      "<div>" + rot("Cadeia") + '<ul class="text-sm flex flex-col gap-1"><li><span class="text-muted">precisa de:</span> ' + nomesEstado(s, x.requires || []) + "</li>" +
      '<li><span class="text-muted">melhora com:</span> ' + nomesEstado(s, x.enhances || []) + "</li>" +
      '<li><span class="text-muted">dependem dela:</span> ' + (deps.length ? nomesEstado(s, deps) : "nenhuma") + "</li>" +
      (melhora.length ? '<li><span class="text-muted">deixa mais completas:</span> ' + nomesEstado(s, melhora) + "</li>" : "") + "</ul></div>" +
      (x.porta ? "<div>" + rot("Porta") + '<p class="text-sm">' + e(x.porta.nome) + " · " + (p && p.consentida ? "consentida: " + e(p.alvo) + (x.ligada ? "" : " (guardada; volta ao ligar)") : "ainda sem consentimento") + "</p></div>" : "") +
      (pend ? '<p class="text-sm">' + e(itensTxt(pend)) + ' na <a class="link" data-ir="#/revisao">Revisão</a>.</p>' : "") +
      "<div>" + rot("Erros") + (err.length ? err.map(function (t) { return '<p class="text-sm text-warning">⚠ ' + e(t) + "</p>"; }).join("") : '<p class="text-sm text-success">✓ Sem erros</p>') + "</div>" +
      acoesExt(c, x) + "</div>";
  }

  // ---------------------------------------------------------------------------------------------- ext-instaladas
  function linhaLista(c, x, sel) {
    var s = c.estado, aberta = sel === x.id, voltar = "#/ext-instaladas" + (aberta ? "?sel=" + x.id : "");
    return '<li class="list-row items-start">' + '<div class="pt-1">' + chave(x, voltar) + "</div>" +
      '<div class="min-w-0 list-col-grow"><div class="flex flex-wrap items-center gap-2"><a class="font-medium link link-hover" data-ir="#/ext-instaladas' + (aberta ? "" : "?sel=" + e(x.id)) + '">' + e(x.nome) + "</a>" +
      '<span class="text-2xs font-mono text-muted">' + e(x.id) + "</span>" + (x.tipo !== "oficial" ? origemChip(x) : "") + estadoChip(s, x) + "</div>" +
      '<p class="text-xs text-muted">' + e(x.one) + "</p>" +
      ((x.requires || []).length ? '<p class="text-xs mt-1">precisa de ' + e(lista(x.requires.map(function (r) { return nome(s, r); }))) + "</p>" : "") +
      (erros(s, x).length && !aberta ? '<p class="text-xs text-warning mt-1">⚠ ' + e(erros(s, x)[0]) + "</p>" : "") +
      (aberta ? '<div class="mt-3 p-3 rounded-box bg-base-200">' + detalhe(c, x, voltar) + "</div>" : "") + "</div>" +
      (aberta ? "" : '<div class="hidden sm:block">' + acoesExt(c, x, true) + "</div>") + "</li>";
  }
  function vazioOutras() {
    return '<div class="p-4 text-sm text-muted">Nada da comunidade ou local ainda. <a class="link" data-ir="#/ext-loja">Ver a loja</a> ou <a class="link" data-ir="#/ext-criar">criar uma com o seu agente</a>.</div>';
  }
  function corpoInstaladasA(c) {
    var sel = c.query.sel, o = outras(c);
    return '<section class="flex flex-col gap-4"><div class="card bg-base-100 border border-base-300"><div class="card-body p-0 sm:p-2">' +
      '<div class="px-4 pt-3">' + rot("Oficiais · vêm com o Brain") + '</div><ul class="list">' + oficiaisV(c).map(function (x) { return linhaLista(c, x, sel); }).join("") + "</ul></div></div>" +
      '<div class="card bg-base-100 border border-base-300"><div class="card-body p-0 sm:p-2"><div class="px-4 pt-3">' + rot("Da comunidade e locais") + "</div>" +
      (o.length ? '<ul class="list">' + o.map(function (x) { return linhaLista(c, x, sel); }).join("") + "</ul>" : vazioOutras()) + "</div></div></section>";
  }
  function cartaoExt(c, x) {
    var s = c.estado;
    return '<article class="card card-sm bg-base-100 border ' + (x.removida ? "border-error/50" : "border-base-300") + '"><div class="card-body gap-2">' +
      '<div class="flex items-start gap-2"><a class="font-semibold flex-1 min-w-0 link link-hover" data-ir="#/ext-instaladas?sel=' + e(x.id) + '">' + e(x.nome) + "</a>" + chave(x) + "</div>" +
      '<div class="flex flex-wrap gap-1">' + origemChip(x) + estadoChip(s, x) + "</div>" +
      '<p class="text-sm text-muted">' + e(x.one) + "</p>" +
      ((x.requires || []).length ? '<p class="text-xs">precisa de ' + nomesEstado(s, x.requires) + "</p>" : "") +
      (x.removida ? '<p class="text-xs text-error">' + e(x.removida.motivo) + "</p>" : "") +
      (erros(s, x).length ? '<p class="text-xs text-warning">⚠ ' + e(erros(s, x)[0]) + "</p>" : "") +
      '<div class="card-actions mt-auto">' + acoesExt(c, x, true) + "</div></div></article>";
  }
  function corpoInstaladasB(c) {
    var grupos = {};
    oficiaisV(c).forEach(function (x) { (grupos[x.cat] = grupos[x.cat] || []).push(x); });
    var o = outras(c);
    return Object.keys(grupos).map(function (g) {
      return '<section class="mb-5">' + rot(g) + '<div class="grid sm:grid-cols-2 xl:grid-cols-3 gap-3">' + grupos[g].map(function (x) { return cartaoExt(c, x); }).join("") + "</div></section>";
    }).join("") + '<section class="mb-5">' + rot("Da comunidade e locais") + (o.length ? '<div class="grid sm:grid-cols-2 xl:grid-cols-3 gap-3">' + o.map(function (x) { return cartaoExt(c, x); }).join("") + "</div>" : '<div class="card bg-base-100 border border-base-300">' + vazioOutras() + "</div>") + "</section>";
  }
  function corpoInstaladasC(c) {
    var s = c.estado, linhas = oficiaisV(c).concat(outras(c));
    return '<div class="overflow-x-auto rounded-box border border-base-300 bg-base-100"><table class="table table-sm"><thead><tr><th></th><th>Extensão</th><th>Origem</th><th>Estado</th><th>Precisa de</th><th>Dependem dela</th><th>Acrescenta</th><th></th></tr></thead><tbody>' +
      linhas.map(function (x) {
        var deps = todas(s).filter(function (y) { return (y.requires || []).indexOf(x.id) >= 0; });
        return "<tr" + (x.removida ? ' class="bg-error/5"' : "") + "><td>" + chave(x) + '</td><td><a class="font-medium link link-hover" data-ir="#/ext-instaladas?sel=' + e(x.id) + '">' + e(x.nome) + '</a><div class="text-2xs font-mono text-muted">' + e(x.id) + "</div></td>" +
          "<td>" + origemChip(x) + "</td><td>" + estadoChip(s, x) + (erros(s, x).length ? ' <span class="text-warning" title="' + e(erros(s, x)[0]) + '">⚠</span>' : "") + "</td>" +
          '<td class="text-xs">' + ((x.requires || []).length ? e(lista(x.requires.map(function (r) { return nome(s, r); }))) : '<span class="text-muted">—</span>') + "</td>" +
          '<td class="text-xs">' + (deps.length ? e(lista(deps.map(function (y) { return y.nome; }))) : '<span class="text-muted">—</span>') + "</td>" +
          '<td class="text-xs">' + e((x.acrescenta || []).length) + " pontos</td><td>" + acoesExt(c, x, true) + "</td></tr>";
      }).join("") + "</tbody></table></div>" + (outras(c).length ? "" : '<p class="text-sm text-muted mt-2">Da comunidade ou locais: nada ainda. <a class="link" data-ir="#/ext-loja">Ver a loja</a>.</p>');
  }
  function noMapa(c, x, pai) {
    var s = c.estado, filhos = todas(s).filter(function (y) { return (y.requires || []).indexOf(x.id) >= 0 && (!novo(c) || y.tipo === "oficial" || y.agora); });
    var melh = todas(s).filter(function (y) { return (y.enhances || []).indexOf(x.id) >= 0; });
    var outros = (x.requires || []).filter(function (r) { return r !== pai; });
    return '<li class="flex flex-col gap-1"><div class="flex flex-wrap items-center gap-2 rounded-box border ' + (x.ligada ? "border-base-300 bg-base-100" : "border-dashed border-base-300 bg-base-200") + ' px-3 py-2">' +
      chave(x) + '<a class="font-medium link link-hover" data-ir="#/ext-instaladas?sel=' + e(x.id) + '">' + e(x.nome) + "</a>" + (x.tipo !== "oficial" ? origemChip(x) : "") + estadoChip(s, x) +
      (pai && outros.length ? '<span class="text-xs text-muted">também precisa de ' + e(lista(outros.map(function (r) { return nome(s, r); }))) + "</span>" : "") +
      (melh.length ? '<span class="text-xs text-muted">· melhora ' + e(lista(melh.map(function (y) { return y.nome; }))) + "</span>" : "") + "</div>" +
      (filhos.length ? '<ul class="ml-5 pl-4 border-l-2 border-base-300 flex flex-col gap-2 pt-2">' + filhos.map(function (y) { return noMapa(c, y, x.id); }).join("") + "</ul>" : "") + "</li>";
  }
  function corpoInstaladasD(c) {
    var raizes = oficiaisV(c).concat(outras(c)).filter(function (x) { return !(x.requires || []).length; });
    return '<p class="text-sm text-muted mb-3">Cada extensão fica embaixo do que ela precisa. Desligar uma de cima desliga as de baixo antes; ligar uma de baixo liga a cadeia de cima.</p>' +
      '<ul class="flex flex-col gap-2">' + raizes.map(function (x) { return noMapa(c, x, null); }).join("") + "</ul>";
  }
  function corpoInstaladasE(c) {
    var s = c.estado, todasV = oficiaisV(c).concat(outras(c)), sel = ext(s, c.query.sel) ? c.query.sel : todasV[0].id, x = ext(s, sel);
    function item(y) {
      return '<li><a class="' + (y.id === sel ? "menu-active" : "") + '" data-ir="#/ext-instaladas?sel=' + e(y.id) + '"><span class="status ' + (y.removida ? "status-error" : y.ligada ? "status-success" : "status-neutral") + '"></span><span class="flex-1">' + e(y.nome) + "</span>" +
        (erros(s, y).length ? '<span class="text-warning">⚠</span>' : "") + "</a></li>";
    }
    var o = outras(c);
    return '<div class="grid lg:grid-cols-[minmax(0,18rem)_minmax(0,1fr)] gap-4"><nav class="card bg-base-100 border border-base-300"><ul class="menu w-full">' +
      '<li class="menu-title text-2xs uppercase tracking-wider">Oficiais</li>' + oficiaisV(c).map(item).join("") +
      '<li class="menu-title text-2xs uppercase tracking-wider mt-2">Comunidade e locais</li>' + (o.length ? o.map(item).join("") : '<li class="text-sm text-muted px-3 py-1">nada ainda</li>') + "</ul></nav>" +
      '<section class="card bg-base-100 border border-base-300"><div class="card-body">' + detalhe(c, x, "#/ext-instaladas?sel=" + sel) + "</div></section></div>";
  }
  function instalarDePasta() {
    return '<form class="flex flex-wrap gap-2 items-end mt-4" data-acao="ex_instalar_pasta"><label class="flex flex-col gap-1 flex-1 min-w-60"><span class="text-sm">Instalar uma declarativa de uma pasta local ou de um endereço Git (entra como local, não listada)</span>' +
      '<input class="input input-sm w-full" name="origem" placeholder="~/brain-extensoes/cardapio-do-dia ou https://…"></label><button class="btn btn-sm">Instalar de pasta ou Git</button></form>';
  }

  Proto.tela("ext-instaladas", {
    titulo: "Extensões · Instaladas",
    recomendada: "e",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Lista com interruptores", porque: "Uma linha por extensão com o interruptor à esquerda: você liga e desliga sem sair da lista e abre o detalhe na própria linha.", render: function (c) { return paginaExt(c, "ext-instaladas", corpoInstaladasA(c) + instalarDePasta(), { largura: "max-w-4xl" }); } },
      b: { nome: "Cartões por categoria", porque: "Fontes, Portfólio, Agenda… em grupos de cartões: bom para achar pelo assunto quando você não lembra o nome.", render: function (c) { return paginaExt(c, "ext-instaladas", corpoInstaladasB(c) + instalarDePasta()); } },
      c: { nome: "Tabela densa", porque: "Todas numa tabela, com origem, estado e dependências em colunas: confere tudo de uma vez.", render: function (c) { return paginaExt(c, "ext-instaladas", corpoInstaladasC(c) + instalarDePasta(), { largura: "max-w-7xl" }); } },
      d: { nome: "Mapa de dependências", porque: "Cada extensão embaixo do que ela precisa: dá para ver antes de clicar o que desliga junto.", render: function (c) { return paginaExt(c, "ext-instaladas", corpoInstaladasD(c) + instalarDePasta(), { largura: "max-w-4xl" }); } },
      e: { nome: "Lista e detalhe", porque: "A lista curta à esquerda e, à direita, tudo da escolhida (o que acrescenta, cadeia, porta, erros): a pergunta “o que esta faz?” se responde sem abrir nada.", render: function (c) { return paginaExt(c, "ext-instaladas", corpoInstaladasE(c) + instalarDePasta()); } }
    }
  });

  // ---------------------------------------------------------------------------------------------- ext-loja
  function itensLoja(c) {
    var s = c.estado;
    var of = oficiais(s).map(function (o) { var x = ext(s, o.id); return { id: x.id, nome: x.nome, tier: "oficial", autor: "Brain", cat: x.cat, one: x.one, oficial: x, requires: x.requires || [] }; });
    var com = (s.ex_loja || []).map(function (l) { return Object.assign({ tier: "comunidade" }, l); });
    return com.concat(of);
  }
  function filtrarLoja(c) {
    var q = String(c.query.q || "").toLowerCase(), cat = c.query.cat || "";
    return itensLoja(c).filter(function (i) {
      return (!cat || i.cat === cat) && (!q || (i.nome + " " + i.one + " " + i.autor + " " + i.cat).toLowerCase().indexOf(q) >= 0);
    });
  }
  function capResumo(s, i) {
    if (i.tier === "oficial") return (i.oficial.perm || []).join(" · ") + (i.requires.length ? " · precisa de " + lista(i.requires.map(function (r) { return nome(s, r); })) : "") + (i.oficial.porta ? " · " + i.oficial.porta.nome.toLowerCase() : "");
    return "lê: " + (i.le.length ? i.le.join(", ") : "nada do Core") + " · rede: " + (i.rede.length ? i.rede.map(function (r) { return r.host; }).join(", ") : "nenhuma") + " · " + (i.rotinas[0] ? "rotina " + i.rotinas[0] : "sem rotina") +
      (i.porta ? " · " + i.porta.nome.toLowerCase() : "") + (i.requires.length ? " · precisa de " + lista(i.requires.map(function (r) { return nome(s, r); })) : "");
  }
  function botaoLoja(c, i, voltar) {
    var s = c.estado;
    if (i.tier === "oficial") return '<span class="text-xs text-muted">Vem com o Brain</span>' + (i.oficial.ligada ? ' <span class="badge badge-sm badge-success badge-soft">ligada</span>' : ' <button class="btn btn-sm" data-acao="ex_alternar" data-id="' + e(i.id) + '" data-voltar="' + e(voltar || "#/ext-loja") + '">Ligar</button>');
    var inst = ext(s, i.id) && (!novo(c) || ext(s, i.id).agora);
    if (inst) return '<a class="btn btn-sm btn-ghost" data-ir="#/ext-instaladas?sel=' + e(i.id) + '">Instalada · ver</a>';
    return '<a class="btn btn-sm btn-primary" data-ir="#/ext-instalar/' + e(i.id) + '">Instalar</a>';
  }
  function tierChip(i) { return '<span class="badge badge-sm ' + (i.tier === "oficial" ? "badge-primary badge-soft" : "badge-ghost") + '">' + e(i.tier) + "</span>"; }
  function buscaLoja(c) {
    var q = c.query.q || "", cat = c.query.cat || "", cats = ["Todas"];
    itensLoja(c).forEach(function (i) { if (cats.indexOf(i.cat) < 0) cats.push(i.cat); });
    return '<div class="flex flex-col gap-2 mb-4"><form class="join w-full max-w-md" data-acao="ex_loja_buscar" data-cat="' + e(cat) + '"><input class="input input-sm join-item flex-1" name="q" value="' + e(q) + '" placeholder="buscar extensões…" aria-label="Buscar extensões"><button class="btn btn-sm join-item">Buscar</button></form>' +
      '<div class="flex flex-wrap gap-1">' + cats.map(function (k) {
        var on = (k === "Todas" && !cat) || k === cat, alvo = "#/ext-loja" + (k === "Todas" ? (q ? "?q=" + encodeURIComponent(q) : "") : "?cat=" + encodeURIComponent(k) + (q ? "&q=" + encodeURIComponent(q) : ""));
        return '<a class="badge cursor-pointer ' + (on ? "badge-primary" : "badge-ghost") + '" data-ir="' + e(alvo) + '">' + e(k) + "</a>";
      }).join("") + "</div></div>";
  }
  function semResultado(c) { return '<div class="card bg-base-100 border border-base-300"><div class="card-body"><p>Nada encontrado' + (c.query.q ? " para “" + e(c.query.q) + "”" : "") + '.</p><a class="link text-sm" data-ir="#/ext-loja">Limpar a busca</a></div></div>'; }
  function rodapeLoja() {
    return '<p class="text-sm text-muted mt-6">O catálogo é o repositório público BVLCQ/brain-extensions. Uma extensão entra sozinha quando a validação passa, sem aprovação humana; as capacidades de cada cartão são geradas pela validação, não escritas pelo autor. Nativas nunca instalam por aqui.</p>' + instalarDePasta();
  }
  function cartaoLoja(c, i) {
    return '<article class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><div class="flex items-start gap-2"><h3 class="font-semibold flex-1">' + e(i.nome) + "</h3>" + tierChip(i) + "</div>" +
      '<p class="text-xs text-muted">' + e(i.tier === "oficial" ? "oficial · " + i.cat : i.autor + " · v" + i.versao + " · " + i.cat) + "</p><p class=\"text-sm\">" + e(i.one) + "</p>" +
      '<div class="mt-1">' + rot("Capacidades (geradas)") + '<p class="text-sm">' + e(capResumo(c.estado, i)) + "</p></div>" +
      '<div class="card-actions mt-auto pt-2 items-center">' + botaoLoja(c, i) + "</div></div></article>";
  }
  function corpoLojaA(c) {
    var l = filtrarLoja(c);
    return buscaLoja(c) + (l.length ? '<div class="grid sm:grid-cols-2 xl:grid-cols-3 gap-3">' + l.map(function (i) { return cartaoLoja(c, i); }).join("") + "</div>" : semResultado(c)) + rodapeLoja();
  }
  function capBadges(s, i) {
    if (i.tier === "oficial") return (i.requires.length ? '<span class="badge badge-sm badge-ghost">precisa de ' + e(lista(i.requires.map(function (r) { return nome(s, r); }))) + "</span>" : "") + (i.oficial.porta ? '<span class="badge badge-sm badge-ghost">porta</span>' : "");
    return '<span class="badge badge-sm badge-ghost">lê ' + e(i.le.length) + "</span>" + (i.sensivel.length ? '<span class="badge badge-sm badge-warning badge-soft">escopo sensível</span>' : "") +
      '<span class="badge badge-sm ' + (i.rede.length ? "badge-warning badge-soft" : "badge-ghost") + '">' + (i.rede.length ? "rede: " + e(i.rede[0].host) : "sem rede") + "</span>" +
      (i.porta ? '<span class="badge badge-sm badge-ghost">porta</span>' : "") + (i.requires.length ? '<span class="badge badge-sm badge-ghost">precisa de ' + e(lista(i.requires.map(function (r) { return nome(s, r); }))) + "</span>" : "");
  }
  function corpoLojaB(c) {
    var l = filtrarLoja(c), s = c.estado;
    return buscaLoja(c) + (l.length ? '<ul class="list bg-base-100 border border-base-300 rounded-box">' + l.map(function (i) {
      return '<li class="list-row items-center"><div class="min-w-0 list-col-grow"><div class="flex flex-wrap items-center gap-2"><span class="font-medium">' + e(i.nome) + "</span>" + tierChip(i) + '<span class="text-xs text-muted">' + e(i.tier === "oficial" ? i.cat : i.autor + " · v" + i.versao) + "</span></div>" +
        '<p class="text-sm text-muted">' + e(i.one) + '</p><div class="flex flex-wrap gap-1 mt-1">' + capBadges(s, i) + "</div></div><div class=\"flex items-center gap-2\">" + botaoLoja(c, i) + "</div></li>";
    }).join("") + "</ul>" : semResultado(c)) + rodapeLoja();
  }
  function corpoLojaC(c) {
    var l = filtrarLoja(c), grupos = {};
    l.forEach(function (i) { (grupos[i.cat] = grupos[i.cat] || []).push(i); });
    return buscaLoja(c) + (l.length ? Object.keys(grupos).map(function (g) {
      return '<section class="mb-5"><div class="flex items-baseline gap-2 mb-2"><h2 class="text-lg font-semibold">' + e(g) + '</h2><span class="text-xs text-muted">' + e(grupos[g].length) + (grupos[g].length === 1 ? " extensão" : " extensões") + "</span></div>" +
        '<div class="grid sm:grid-cols-2 lg:grid-cols-4 gap-3">' + grupos[g].map(function (i) {
          return '<article class="card card-sm bg-base-100 border border-base-300"><div class="card-body gap-1"><div class="flex items-center gap-2"><h3 class="font-semibold flex-1">' + e(i.nome) + "</h3>" + tierChip(i) + '</div><p class="text-sm text-muted">' + e(i.one) + '</p><div class="card-actions pt-2 items-center">' + botaoLoja(c, i) + "</div></div></article>";
        }).join("") + "</div></section>";
    }).join("") : semResultado(c)) + rodapeLoja();
  }
  function fichaCompleta(c, i, comBotao) {
    var s = c.estado;
    if (i.tier === "oficial") return '<div class="flex flex-col gap-3"><div class="flex items-center gap-2"><h3 class="text-lg font-semibold flex-1">' + e(i.nome) + "</h3>" + tierChip(i) + '</div><p class="text-sm">' + e(i.one) + "</p>" +
      "<div>" + rot("O que ela faz no Brain") + '<ul class="list-disc ml-5 text-sm">' + (i.oficial.perm || []).map(function (p) { return "<li>" + e(p) + "</li>"; }).join("") + "</ul></div>" +
      (i.requires.length ? '<p class="text-sm"><span class="text-muted">precisa de:</span> ' + nomesEstado(s, i.requires) + "</p>" : "") + '<div class="flex items-center gap-2">' + botaoLoja(c, i, "#/ext-loja?sel=" + i.id) + "</div></div>";
    return '<div class="flex flex-col gap-3"><div class="flex items-center gap-2"><h3 class="text-lg font-semibold flex-1">' + e(i.nome) + "</h3>" + tierChip(i) + "</div>" +
      '<p class="text-xs text-muted">' + e(i.autor + " · v" + i.versao + " · fixada em " + i.commit + " · " + i.digest + " · " + i.instalacoes + " instalações · atualizada " + B.relativo(i.atualizada)) + '</p><p class="text-sm">' + e(i.one) + "</p>" +
      quadrosCap(s, i, "grid-cols-1 sm:grid-cols-2") + (comBotao ? '<div class="flex items-center gap-2">' + botaoLoja(c, i) + "</div>" : "") + "</div>";
  }
  function corpoLojaD(c) {
    var l = filtrarLoja(c), sel = l.find(function (i) { return i.id === c.query.sel; }) || l[0];
    return buscaLoja(c) + (l.length ? '<div class="grid lg:grid-cols-[minmax(0,20rem)_minmax(0,1fr)] gap-4"><ul class="menu bg-base-100 border border-base-300 rounded-box w-full">' + l.map(function (i) {
      var alvo = "#/ext-loja?sel=" + i.id + (c.query.q ? "&q=" + encodeURIComponent(c.query.q) : "") + (c.query.cat ? "&cat=" + encodeURIComponent(c.query.cat) : "");
      return '<li><a class="' + (i.id === sel.id ? "menu-active" : "") + '" data-ir="' + e(alvo) + '"><span class="flex-1">' + e(i.nome) + '</span><span class="text-2xs text-muted">' + e(i.tier) + "</span></a></li>";
    }).join("") + '</ul><section class="card bg-base-100 border border-base-300"><div class="card-body">' + fichaCompleta(c, sel, true) + "</div></section></div>" : semResultado(c)) + rodapeLoja();
  }
  function corpoLojaE(c) {
    var l = filtrarLoja(c).filter(function (i) { return i.tier !== "oficial"; }), of = filtrarLoja(c).filter(function (i) { return i.tier === "oficial"; }), s = c.estado;
    return buscaLoja(c) + rot("Da comunidade: o que cada uma pode fazer") + (l.length ? '<div class="overflow-x-auto rounded-box border border-base-300 bg-base-100 mb-4"><table class="table table-sm"><thead><tr><th>Extensão</th><th>Lê</th><th>Escreve</th><th>Rede</th><th>Rotinas</th><th>Portas</th><th></th></tr></thead><tbody>' + l.map(function (i) {
      return '<tr><td><div class="font-medium">' + e(i.nome) + '</div><div class="text-xs text-muted">' + e(i.autor + " · v" + i.versao) + "</div></td>" +
        '<td class="text-xs">' + e(i.le.join(", ") || "nada do Core") + (i.sensivel.length ? ' <span class="badge badge-xs badge-warning badge-soft">sensível</span>' : "") + '</td><td class="text-xs">' + e(i.escreve) + "</td>" +
        '<td class="text-xs">' + (i.rede.length ? e(i.rede.map(function (r) { return r.host; }).join(", ")) : '<span class="text-muted">nenhuma</span>') + '</td><td class="text-xs">' + e(i.rotinas.join(", ")) + "</td>" +
        '<td class="text-xs">' + (i.porta ? e(i.porta.nome) : '<span class="text-muted">—</span>') + "</td><td>" + botaoLoja(c, i) + "</td></tr>";
    }).join("") + "</tbody></table></div>" : '<p class="text-sm text-muted mb-4">Nenhuma da comunidade nesta busca.</p>') +
      (of.length ? rot("Oficiais: vêm com o Brain") + '<ul class="list bg-base-100 border border-base-300 rounded-box">' + of.map(function (i) {
        return '<li class="list-row items-center"><div class="list-col-grow min-w-0"><span class="font-medium">' + e(i.nome) + '</span> <span class="text-xs text-muted">' + e(i.cat) + '</span><p class="text-xs text-muted">' + e(capResumo(s, i)) + '</p></div><div class="flex items-center gap-2">' + botaoLoja(c, i) + "</div></li>";
      }).join("") + "</ul>" : "") + rodapeLoja();
  }

  Proto.tela("ext-loja", {
    titulo: "Extensões · Loja",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Cartões com capacidades", porque: "Cada cartão já diz o que a extensão lê, para onde fala e quando roda: você decide se vale abrir antes de clicar em Instalar.", render: function (c) { return paginaExt(c, "ext-loja", corpoLojaA(c)); } },
      b: { nome: "Lista compacta", porque: "Uma linha por extensão com as capacidades em selos: cabe muita coisa na tela e o que fala com a rede salta à vista.", render: function (c) { return paginaExt(c, "ext-loja", corpoLojaB(c), { largura: "max-w-4xl" }); } },
      c: { nome: "Prateleiras por categoria", porque: "Uma prateleira por assunto (Operação, Agenda, Fontes…): bom para passear quando você não sabe o que procura.", render: function (c) { return paginaExt(c, "ext-loja", corpoLojaC(c), { largura: "max-w-7xl" }); } },
      d: { nome: "Lista e ficha", porque: "Escolha à esquerda, ficha completa à direita com os quatro quadros de capacidades: decide sem abrir o diálogo.", render: function (c) { return paginaExt(c, "ext-loja", corpoLojaD(c)); } },
      e: { nome: "Tabela comparativa", porque: "Lê, escreve, rede, rotinas e portas em colunas: compara duas extensões parecidas lado a lado.", render: function (c) { return paginaExt(c, "ext-loja", corpoLojaE(c), { largura: "max-w-7xl" }); } }
    }
  });

  // ---------------------------------------------------------------------------------------------- diálogos
  function dialogo(voltar, titulo, corpo, largura) {
    return '<dialog class="modal modal-bottom sm:modal-middle" open data-ex-esc="' + e(voltar) + '"><div class="modal-box ' + (largura || "sm:max-w-2xl") + '">' +
      '<div class="flex items-start gap-2 mb-3"><h2 class="text-lg font-semibold flex-1">' + e(titulo) + '</h2><a class="btn btn-ghost btn-sm btn-circle" data-ir="' + e(voltar) + '" aria-label="Fechar (Esc)">✕</a></div>' + corpo +
      '</div><a class="modal-backdrop" data-ir="' + e(voltar) + '">fechar</a></dialog>';
  }
  function acoesDialogo(voltar, rotulo, extra) {
    return '<div class="modal-action flex-wrap items-center">' + (extra || "") + '<a class="btn btn-ghost" data-ir="' + e(voltar) + '">Cancelar <kbd class="kbd kbd-xs hidden sm:inline-flex">Esc</kbd></a><button class="btn btn-primary">' + e(rotulo) + ' <kbd class="kbd kbd-xs hidden sm:inline-flex">⌘↵</kbd></button></div>';
  }

  // ---------------------------------------------------------------------------------------------- ext-instalar
  function quadro(t, linhas, aviso) {
    return '<div class="rounded-box border border-base-300 bg-base-100 p-3"><div class="flex items-center gap-2 mb-1"><p class="font-semibold flex-1">' + e(t) + "</p>" + (aviso ? '<span class="badge badge-sm badge-warning badge-soft">' + e(aviso) + "</span>" : "") + "</div>" +
      linhas.map(function (l, k) { return '<p class="' + (k === linhas.length - 1 && linhas.length > 1 ? "text-xs text-muted" : "text-sm") + '">' + l + "</p>"; }).join("") + "</div>";
  }
  function capQuadros(s, i) {
    return [
      ["O que ela lê", [e(i.le.join(" · ") || "nada do Core"), "notas, 1:1 e itens privados: nunca (R6)"], i.sensivel.length ? "escopo sensível" : null],
      ["O que ela escreve", [e(i.escreve), "sem SQL, sem tabelas do Core (R5)"], null],
      ["Rede", i.rede.length ? i.rede.map(function (r) { return e(r.host) + " (https) · envia " + e(r.envia) + " · recebe " + e(r.recebe); }).concat(["pelo gateway Outbound, propósito extension." + e(i.id) + ", listada em Privacidade"]) : ["nenhuma", "zero pedidos para fora (R4)"], i.rede.length ? "pede o seu ok" : null],
      ["Rotinas e portas", [e(i.rotinas.join(", ") || "sem rotina") + " · " + (i.porta ? e(i.porta.nome) : "sem portas"), "rotinas nunca aprovam nem publicam (R7)"], null]
    ];
  }
  function quadrosCap(s, i, grade) { return '<div class="grid ' + (grade || "sm:grid-cols-2") + ' gap-3">' + capQuadros(s, i).map(function (q) { return quadro(q[0], q[1], q[2]); }).join("") + "</div>"; }
  var CHECAGENS = "sem código executável · commit fixo e digest · sem dados reais · nomes e prefixo únicos · funciona em macOS, Linux e Windows · toda escrita tem desfazer · skill sem URLs fora dos hosts";
  function checagens() { return '<div role="status" class="alert alert-success alert-soft text-sm items-start"><span>✓</span><div><p class="font-medium">Checagens que já passaram (por máquina, sem aprovação humana)</p><p class="text-xs">' + e(CHECAGENS) + "</p></div></div>"; }
  function precisaLinha(s, i) {
    if (!i.requires.length) return "";
    var off = i.requires.filter(function (r) { return !ligada(s, r); });
    return '<p class="text-sm"><span class="text-muted">Precisa de:</span> ' + nomesEstado(s, i.requires) + (off.length ? " · " + e(lista(off.map(function (r) { return nome(s, r); }))) + " liga junto" : "") + "</p>";
  }
  function camposConsent(i) {
    return (i.rede.length ? '<label class="flex flex-col gap-1"><span class="text-sm">Para liberar a rede, digite <b>ok</b></span><input class="input input-sm w-40" name="ok" autocomplete="off" placeholder="ok"></label>' : "") +
      (i.porta ? '<label class="flex flex-col gap-1"><span class="text-sm">' + e(i.porta.nome) + ": " + e(i.porta.campo) + '</span><input class="input input-sm w-full max-w-sm" name="porta" placeholder="' + e(i.porta.exemplo) + '"><span class="text-xs text-muted">' + e(i.porta.nota) + "</span></label>" : "");
  }
  function itemInstalar(c) {
    var s = c.estado, id = c.params[0] || "cardapio_custos", l = loja(s, id);
    return l ? Object.assign({ tier: "comunidade" }, l) : null;
  }
  function telaInstalar(c, corpoFn, largura) {
    var s = c.estado, i = itemInstalar(c), fundo = paginaExt(c, "ext-loja", corpoLojaA(Object.assign({}, c, { query: {} })));
    if (!i) return fundo + dialogo("#/ext-loja", "Extensão não encontrada", '<p>Esta extensão não está no catálogo.</p><div class="modal-action"><a class="btn" data-ir="#/ext-loja">Voltar à loja</a></div>');
    if (ext(s, i.id) && (!novo(c) || ext(s, i.id).agora)) return fundo + dialogo("#/ext-loja", i.nome + " já está instalada", '<p class="text-sm">Ela está em Instaladas, v' + e(ext(s, i.id).versao) + '.</p><div class="modal-action"><a class="btn btn-ghost" data-ir="#/ext-loja">Voltar</a><a class="btn btn-primary" data-ir="#/ext-instaladas?sel=' + e(i.id) + '">Ver em Instaladas</a></div>');
    return fundo + dialogo("#/ext-loja", "Instalar " + i.nome + " · v" + i.versao + " · comunidade", '<form class="flex flex-col gap-3" data-acao="ex_instalar" data-id="' + e(i.id) + '">' + corpoFn(c, i) + "</form>", largura);
  }
  function rotuloInstalar(s, i) { var off = i.requires.filter(function (r) { return !ligada(s, r); }); return off.length ? "Instalar e ligar com " + lista(off.map(function (r) { return nome(s, r); })) : "Instalar e ligar"; }

  Proto.tela("ext-instalar", {
    titulo: "Instalar: resumo de capacidades",
    rota_exemplo: "ext-instalar/cardapio_custos",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Quatro quadros", porque: "Lê, escreve, rede e rotinas em quatro quadros iguais: o olho compara os quatro de uma vez antes do ok.", render: function (c) {
        return telaInstalar(c, function (c, i) { return '<p class="text-xs text-muted">' + e(i.autor + " · fixada em " + i.commit + " · " + i.digest) + "</p>" + quadrosCap(c.estado, i) + precisaLinha(c.estado, i) + checagens() + camposConsent(i) + acoesDialogo("#/ext-loja", rotuloInstalar(c.estado, i)); }, "sm:max-w-3xl");
      } },
      b: { nome: "Perguntas em sequência", porque: "Uma coluna de perguntas (o que lê? escreve? fala com quem? quando roda?) que se lê de cima a baixo, também no celular.", render: function (c) {
        return telaInstalar(c, function (c, i) {
          return '<ul class="flex flex-col divide-y divide-line-soft">' + capQuadros(c.estado, i).map(function (q) {
            return '<li class="py-2 flex gap-3"><span class="' + (q[2] ? "text-warning" : "text-success") + '">' + (q[2] ? "⚠" : "✓") + '</span><div class="flex-1"><p class="font-medium">' + e(q[0]) + "?</p>" + q[1].map(function (l) { return '<p class="text-sm">' + l + "</p>"; }).join("") + "</div></li>";
          }).join("") + "</ul>" + precisaLinha(c.estado, i) + '<p class="text-xs text-muted">' + e("✓ " + CHECAGENS) + "</p>" + camposConsent(i) + acoesDialogo("#/ext-loja", rotuloInstalar(c.estado, i));
        });
      } },
      c: { nome: "Em três passos", porque: "Primeiro as capacidades, depois as checagens, por fim o consentimento: uma decisão por vez.", render: function (c) {
        var p = Number(c.query.passo) || 1;
        return telaInstalar(c, function (c, i) {
          var base = "#/ext-instalar/" + i.id + "?passo=";
          var passos = '<ul class="steps w-full mb-2"><li class="step step-primary">Capacidades</li><li class="step' + (p >= 2 ? " step-primary" : "") + '">Checagens</li><li class="step' + (p >= 3 ? " step-primary" : "") + '">Consentir</li></ul>';
          var corpo = p === 1 ? quadrosCap(c.estado, i) : p === 2 ? checagens() + precisaLinha(c.estado, i) : (camposConsent(i) || '<p class="text-sm">Ela não fala com a rede nem declara porta: não há o que consentir além de instalar.</p>');
          var nav = p < 3 ? '<div class="modal-action"><a class="btn btn-ghost" data-ir="' + (p === 1 ? "#/ext-loja" : base + (p - 1)) + '">' + (p === 1 ? "Cancelar" : "Voltar") + '</a><a class="btn btn-primary" data-ir="' + base + (p + 1) + '">Continuar</a></div>' : acoesDialogo("#/ext-loja", rotuloInstalar(c.estado, i), '<a class="btn btn-ghost" data-ir="' + base + "2" + '">Voltar</a>');
          return passos + corpo + nav;
        });
      } },
      d: { nome: "Ficha ao lado das capacidades", porque: "Quem fez, versão, commit e o que ela faz à esquerda; o que ela pode fazer e o seu ok à direita: tudo numa vista larga.", render: function (c) {
        return telaInstalar(c, function (c, i) {
          return '<div class="grid md:grid-cols-[minmax(0,1fr)_minmax(0,1.6fr)] gap-4"><div class="flex flex-col gap-2"><p class="text-sm">' + e(i.one) + '</p><dl class="text-sm grid grid-cols-[auto_1fr] gap-x-3 gap-y-1">' +
            [["autor", i.autor], ["versão", i.versao], ["commit", i.commit], ["digest", i.digest], ["categoria", i.cat], ["instalações", i.instalacoes], ["atualizada", B.relativo(i.atualizada)]].map(function (r) { return '<dt class="text-muted">' + e(r[0]) + '</dt><dd class="font-mono text-xs self-center">' + e(r[1]) + "</dd>"; }).join("") +
            "</dl>" + precisaLinha(c.estado, i) + '</div><div class="flex flex-col gap-3">' + quadrosCap(c.estado, i, "grid-cols-1") + checagens() + camposConsent(i) + "</div></div>" + acoesDialogo("#/ext-loja", rotuloInstalar(c.estado, i));
        }, "sm:max-w-5xl");
      } },
      e: { nome: "Resumo numa frase, detalhes recolhidos", porque: "Uma frase diz o essencial e destaca só o que pede atenção (rede, escopo sensível); o resto abre se você quiser.", render: function (c) {
        return telaInstalar(c, function (c, i) {
          var frase = "Lê " + i.le.length + (i.le.length === 1 ? " tipo de registro" : " tipos de registro") + ", escreve " + (i.prefixo ? "só os registros " + i.prefixo : "nada no Brain") + ", " + (i.rede.length ? "fala com " + i.rede.map(function (r) { return r.host; }).join(", ") : "não fala com a rede") + " e roda " + (i.rotinas[0] || "nada") + ".";
          var atencao = (i.sensivel.length ? '<li class="text-warning">⚠ escopo sensível: ' + e(i.sensivel.join(", ")) + "</li>" : "") + (i.rede.length ? '<li class="text-warning">⚠ rede: ' + e(i.rede[0].host) + " recebe " + e(i.rede[0].envia) + "</li>" : "") + (i.porta ? '<li class="text-warning">⚠ ' + e(i.porta.nome) + "</li>" : "");
          return '<p class="text-base">' + e(frase) + "</p>" + (atencao ? '<ul class="text-sm flex flex-col gap-1">' + atencao + "</ul>" : '<p class="text-sm text-success">✓ Nada que peça atenção especial.</p>') + precisaLinha(c.estado, i) +
            '<details class="collapse collapse-arrow border border-base-300"><summary class="collapse-title text-sm">Ver as capacidades completas</summary><div class="collapse-content">' + quadrosCap(c.estado, i) + "</div></details>" +
            '<details class="collapse collapse-arrow border border-base-300"><summary class="collapse-title text-sm">Ver as checagens</summary><div class="collapse-content">' + checagens() + "</div></details>" + camposConsent(i) + acoesDialogo("#/ext-loja", rotuloInstalar(c.estado, i));
        });
      } }
    }
  });

  // ---------------------------------------------------------------------------------------------- ext-cadeia
  function dadosCadeia(c) {
    var s = c.estado, id = c.params[0] || "retirada_agenda", x = ext(s, id);
    if (!x) return { x: null };
    var ordem = cadeia(s, id), off = ordem.filter(function (y) { return !ligada(s, y); });
    var soma = [], portas = [];
    (off.length ? off : ordem).forEach(function (y) {
      var z = ext(s, y); if (!z) return;
      (z.perm || z.acrescenta || []).forEach(function (p) { if (soma.indexOf(p) < 0) soma.push(p); });
      if (z.porta) portas.push({ id: z.id, porta: z.porta, nome: z.nome, consent: (s.ex_portas || {})[z.id] });
    });
    return { x: x, ordem: ordem, off: off, soma: soma, portas: portas, voltam: pendentes(s, off).length, voltar: c.query.voltar || "#/ext-instaladas" };
  }
  function portaBloco(k, compacto) {
    var p = k.porta, v = k.consent;
    if (v && v.consentida) return '<div class="rounded-box border border-base-300 p-3"><p class="font-medium">' + e(p.nome) + ' <span class="badge badge-sm badge-success badge-soft">consentimento de antes volta</span></p><p class="text-sm text-muted">' + e(v.alvo) + " · cada execução ainda pede você, no conteúdo exato (O-07)</p></div>";
    return '<label class="rounded-box border border-warning/50 p-3 flex flex-col gap-1"><span class="font-medium">' + e(p.nome) + ": consentimento</span><span class=\"text-sm\">" + e(p.campo) + '</span><input class="input input-sm w-full" name="porta_' + e(k.id) + '" placeholder="' + e(p.exemplo) + '">' + (compacto ? "" : '<span class="text-xs text-muted">' + e(p.nota) + "</span>") + "</label>";
  }
  function somaBloco(d) { return '<div class="rounded-box bg-base-200 p-3">' + rot("Permissões somadas") + '<ul class="list-disc ml-5 text-sm">' + d.soma.map(function (p) { return "<li>" + e(p) + "</li>"; }).join("") + "</ul></div>"; }
  function voltamTxt(d) { return d.voltam ? '<p class="text-sm">' + e(d.voltam === 1 ? "1 item volta para a Revisão." : d.voltam + " itens voltam para a Revisão.") + "</p>" : ""; }
  function passosCadeia(c, d) {
    var s = c.estado;
    return '<ul class="steps steps-vertical w-full">' + d.ordem.map(function (y) {
      var on = ligada(s, y);
      return '<li class="step ' + (on ? "step-success" : "step-primary") + '" data-content="' + (on ? "✓" : "→") + '"><span class="text-left flex flex-col"><span>' + e(nome(s, y)) + '</span><span class="text-xs text-muted">' + (on ? "já ligada" : y === d.x.id ? "será ligada por último" : "será ligada") + "</span></span></li>";
    }).join("") + "</ul>";
  }
  function jaLigada(c, d) {
    var s = c.estado, req = (d.x.requires || [])[0];
    return '<div role="status" class="alert alert-success alert-soft"><span>✓ ' + e(d.x.nome) + " já está ligada, com tudo de que precisa.</span></div>" + passosCadeia(c, d) +
      (req ? '<p class="text-sm text-muted">Para ver a cadeia ligando na ordem, desligue ' + e(nome(s, req)) + ": " + e(d.x.nome) + ' desliga junto e esta tela mostra as duas.</p><div class="modal-action"><a class="btn btn-ghost" data-ir="' + e(d.voltar) + '">Fechar</a><button class="btn" data-acao="ex_alternar" data-id="' + e(req) + '" data-voltar="#/ext-cadeia/' + e(d.x.id) + '">Desligar ' + e(nome(s, req)) + "</button></div>" : '<div class="modal-action"><a class="btn" data-ir="' + e(d.voltar) + '">Fechar</a></div>');
  }
  function telaCadeia(c, corpoFn, largura) {
    var d = dadosCadeia(c), fundo = paginaExt(c, "ext-instaladas", corpoInstaladasA(Object.assign({}, c, { query: {} })), { largura: "max-w-4xl" });
    if (!d.x) return fundo + dialogo("#/ext-instaladas", "Extensão não encontrada", '<div class="modal-action"><a class="btn" data-ir="#/ext-instaladas">Voltar</a></div>');
    if (d.x.removida) return fundo + dialogo(d.voltar, d.x.nome + " não liga mais", '<p class="text-sm">' + e("Removida do catálogo: " + d.x.removida.motivo + ".") + '</p><div class="modal-action"><a class="btn" data-ir="' + e(d.voltar) + '">Voltar</a></div>');
    var titulo = "Ligar " + d.x.nome;
    if (!d.off.length) return fundo + dialogo(d.voltar, titulo, jaLigada(c, d), largura);
    return fundo + dialogo(d.voltar, titulo, '<form class="flex flex-col gap-3" data-acao="ex_ligar" data-id="' + e(d.x.id) + '" data-voltar="' + e(d.voltar) + '">' + corpoFn(c, d) + "</form>", largura);
  }
  function rotuloLigar(d) { return d.off.length > 1 ? "Ligar as " + d.off.length : "Ligar"; }
  function introCadeia(c, d) { return '<p class="text-sm">' + (d.off.length > 1 ? "Ela precisa de outras. Vamos ligar nesta ordem:" : "Só ela, e a porta pede o seu consentimento:") + "</p>"; }

  Proto.tela("ext-cadeia", {
    titulo: "Ligar com dependências",
    rota_exemplo: "ext-cadeia/retirada_agenda",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Passos na ordem", porque: "A cadeia como passos de cima para baixo, na ordem em que ligam, e embaixo a soma das permissões e a porta: lê como uma receita.", render: function (c) {
        return telaCadeia(c, function (c, d) { return introCadeia(c, d) + passosCadeia(c, d) + somaBloco(d) + d.portas.map(function (k) { return portaBloco(k); }).join("") + voltamTxt(d) + acoesDialogo(d.voltar, rotuloLigar(d)); });
      } },
      b: { nome: "Cadeia em linha", porque: "As extensões numa linha com setas (Google → Oportunidades → Pastas), e cada permissão marcada com de onde vem.", render: function (c) {
        return telaCadeia(c, function (c, d) {
          var s = c.estado;
          var linha = '<div class="flex flex-wrap items-center gap-2">' + d.ordem.map(function (y, k) {
            var on = ligada(s, y);
            return (k ? '<span class="text-muted">→</span>' : "") + '<span class="badge ' + (on ? "badge-success badge-soft" : "badge-primary") + '">' + (on ? "✓ " : "") + e(nome(s, y)) + "</span>";
          }).join("") + '</div><p class="text-xs text-muted">verde: já ligada · azul: liga agora, nesta ordem</p>';
          var tabela = '<div class="overflow-x-auto"><table class="table table-sm"><thead><tr><th>Permissão</th><th>Vem de</th></tr></thead><tbody>' + (d.off.length ? d.off : d.ordem).map(function (y) {
            var z = ext(s, y); return (z.perm || []).map(function (p) { return "<tr><td>" + e(p) + '</td><td class="text-xs">' + e(z.nome) + "</td></tr>"; }).join("");
          }).join("") + "</tbody></table></div>";
          return linha + tabela + d.portas.map(function (k) { return portaBloco(k, true); }).join("") + voltamTxt(d) + acoesDialogo(d.voltar, rotuloLigar(d));
        }, "sm:max-w-3xl");
      } },
      c: { nome: "Tabela da cadeia", porque: "Uma linha por extensão da cadeia: estado, o que ela soma e a porta, tudo alinhado para conferir.", render: function (c) {
        return telaCadeia(c, function (c, d) {
          var s = c.estado;
          return '<div class="overflow-x-auto"><table class="table table-sm"><thead><tr><th>#</th><th>Extensão</th><th>Agora</th><th>O que ela soma</th><th>Porta</th></tr></thead><tbody>' + d.ordem.map(function (y, k) {
            var z = ext(s, y), on = ligada(s, y), p = z.porta ? ((s.ex_portas || {})[y] || {}).consentida ? "consentimento volta" : "pede consentimento" : "—";
            return "<tr><td>" + (k + 1) + '</td><td class="font-medium">' + e(z.nome) + "</td><td>" + (on ? '<span class="badge badge-sm badge-success badge-soft">ligada</span>' : '<span class="badge badge-sm badge-primary">liga agora</span>') + '</td><td class="text-xs">' + e(on ? "—" : (z.perm || []).join(" · ")) + '</td><td class="text-xs">' + e(p) + "</td></tr>";
          }).join("") + "</tbody></table></div>" + d.portas.filter(function (k) { return !(k.consent && k.consent.consentida); }).map(function (k) { return portaBloco(k, true); }).join("") + voltamTxt(d) + acoesDialogo(d.voltar, rotuloLigar(d));
        }, "sm:max-w-3xl");
      } },
      d: { nome: "Um passo por vez", porque: "Cadeia, depois permissões, depois portas, cada uma numa tela do diálogo: nada passa batido.", render: function (c) {
        var p = Number(c.query.passo) || 1;
        return telaCadeia(c, function (c, d) {
          var base = "#/ext-cadeia/" + d.x.id + "?voltar=" + encodeURIComponent(d.voltar) + "&passo=";
          var topo = '<ul class="steps w-full"><li class="step step-primary">Cadeia</li><li class="step' + (p >= 2 ? " step-primary" : "") + '">Permissões</li><li class="step' + (p >= 3 ? " step-primary" : "") + '">Portas</li></ul>';
          var corpo = p === 1 ? introCadeia(c, d) + passosCadeia(c, d) : p === 2 ? somaBloco(d) : (d.portas.length ? d.portas.map(function (k) { return portaBloco(k); }).join("") : '<p class="text-sm">Nenhuma porta nesta cadeia.</p>') + voltamTxt(d);
          var nav = p < 3 ? '<div class="modal-action"><a class="btn btn-ghost" data-ir="' + e(p === 1 ? d.voltar : base + (p - 1)) + '">' + (p === 1 ? "Cancelar" : "Voltar") + '</a><a class="btn btn-primary" data-ir="' + e(base + (p + 1)) + '">Continuar</a></div>' : acoesDialogo(d.voltar, rotuloLigar(d), '<a class="btn btn-ghost" data-ir="' + e(base + "2") + '">Voltar</a>');
          return topo + corpo + nav;
        });
      } }
    }
  });

  // ---------------------------------------------------------------------------------------------- ext-desligar
  function dadosDesligar(c) {
    var s = c.estado, id = c.params[0] || "google", x = ext(s, id);
    if (!x) return { x: null };
    var deps = x.ligada ? dependentes(s, id) : [], ids = deps.concat([id]);
    return { x: x, deps: deps, ids: ids, menos: x.ligada ? comMenos(s, ids) : [], pend: x.ligada ? pendentes(s, ids) : [], voltar: c.query.voltar || "#/ext-instaladas", remover: c.query.remover === "1" };
  }
  function blocoRemover(c, d) {
    var s = c.estado, x = d.x;
    if (x.tipo === "oficial") return '<p class="text-xs text-muted">Oficiais vêm com o Brain: desligam, não se removem.</p>';
    var deps = dependentes(s, x.id, true), regs = x.registros != null ? x.registros + " registros " + (x.prefixo || "") : "os registros";
    return '<form class="rounded-box border border-base-300 p-3 flex flex-col gap-2" data-acao="ex_remover" data-id="' + e(x.id) + '" data-com_dependentes="' + (deps.length ? "1" : "0") + '">' + rot("Remover") +
      (deps.length ? '<p class="text-sm">Remover sozinha é recusado: ' + e(lista(deps.map(function (y) { return nome(s, y); }))) + " depende dela. Dá para remover " + (deps.length === 1 ? "as duas" : "todas") + ".</p>" : '<p class="text-sm">Remover tira a extensão; ' + e(regs) + " ficam guardados. Para ter de novo, instale outra vez.</p>") +
      '<label class="label text-sm"><input type="checkbox" class="checkbox checkbox-sm" name="exportar" checked> Exportar os registros antes (JSONL)</label>' +
      '<div><button class="btn btn-sm btn-error btn-soft">' + (deps.length ? (deps.length === 1 ? "Remover os dois" : "Remover os " + (deps.length + 1)) : "Remover " + e(x.nome)) + "</button></div></form>";
  }
  function telaDesligar(c, corpoFn, largura) {
    var d = dadosDesligar(c), fundo = paginaExt(c, "ext-instaladas", corpoInstaladasA(Object.assign({}, c, { query: {} })), { largura: "max-w-4xl" });
    if (!d.x) return fundo + dialogo("#/ext-instaladas", "Extensão não encontrada", '<div class="modal-action"><a class="btn" data-ir="#/ext-instaladas">Voltar</a></div>');
    if (d.remover && d.x.tipo !== "oficial") return fundo + dialogo(d.voltar, "Remover " + d.x.nome + "?", '<p class="text-sm mb-3">' + e(d.x.one) + "</p>" + blocoRemover(c, d) + '<div class="modal-action"><a class="btn btn-ghost" data-ir="' + e(d.voltar) + '">Cancelar</a></div>', largura);
    if (!d.x.ligada) return fundo + dialogo(d.voltar, d.x.nome + " já está desligada", '<p class="text-sm">Os dados dela continuam guardados.</p>' + (d.x.tipo !== "oficial" ? blocoRemover(c, d) : "") +
      '<div class="modal-action"><a class="btn btn-ghost" data-ir="' + e(d.voltar) + '">Fechar</a>' + (d.x.removida ? "" : '<button class="btn btn-primary" data-acao="ex_alternar" data-id="' + e(d.x.id) + '" data-voltar="' + e(d.voltar) + '">Ligar</button>') + "</div>", largura);
    var rotulo = d.ids.length > 1 ? "Desligar as " + d.ids.length : "Desligar";
    return fundo + dialogo(d.voltar, "Desligar " + d.x.nome + "?", '<form class="flex flex-col gap-3" data-acao="ex_desligar" data-id="' + e(d.x.id) + '" data-voltar="' + e(d.voltar) + '">' + corpoFn(c, d) + acoesDialogo(d.voltar, rotulo) + "</form>" + (d.x.tipo !== "oficial" ? '<div class="mt-3">' + blocoRemover(c, d) + "</div>" : ""), largura);
  }
  function nadaApagado() { return '<div role="status" class="alert alert-info alert-soft text-sm"><span>Nenhum dado é apagado. Fontes paradas e itens guardados voltam ao religar; as que dependem ficam desligadas até você religá-las, e então recuperam o que perderam.</span></div>'; }
  function revisaoTxt(d) {
    return d.pend.length ? '<div class="rounded-box border border-warning/50 p-3"><p class="font-medium">' + e(itensTxt(d.pend.length)) + ' na Revisão</p><ul class="text-sm mt-1">' + d.pend.map(function (it) { return '<li class="flex flex-wrap gap-2 items-center">' + B.chip(it.id) + e(it.titulo) + "</li>"; }).join("") + '</ul><p class="text-xs text-muted mt-1">Saem da fila agora e voltam quando você ligar.</p></div>'
      : '<p class="text-sm text-muted">Nenhum item da Revisão depende delas.</p>';
  }

  Proto.tela("ext-desligar", {
    titulo: "Desligar ou remover uma dependência",
    rota_exemplo: "ext-desligar/google",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Três blocos", porque: "O que desliga antes, o que continua com menos e o que sai da Revisão, em blocos separados: cada consequência no seu lugar.", render: function (c) {
        return telaDesligar(c, function (c, d) {
          var s = c.estado;
          return (d.deps.length ? '<div><p class="text-sm font-medium">Estas dependem dela e serão desligadas antes:</p><ul class="list">' + d.deps.map(function (y) { return '<li class="list-row py-2"><span class="font-medium">' + e(nome(s, y)) + '</span><span class="text-xs text-muted">precisa de ' + e(nome(s, d.x.id)) + "</span></li>"; }).join("") + "</ul></div>" : '<p class="text-sm">Nenhuma extensão depende dela.</p>') +
            (d.menos.length ? '<div><p class="text-sm font-medium">Vão continuar ligadas, mas com menos:</p><ul class="list">' + d.menos.map(function (m) { return '<li class="list-row py-2"><span class="font-medium">' + e(m.nome) + '</span><span class="text-xs text-muted">' + e(m.frase) + "</span></li>"; }).join("") + "</ul></div>" : "") +
            revisaoTxt(d) + nadaApagado();
        });
      } },
      b: { nome: "Antes e depois", porque: "Duas colunas: como está agora e como fica. A diferença aparece sem precisar ler frase por frase.", render: function (c) {
        return telaDesligar(c, function (c, d) {
          var s = c.estado, afetadas = d.ids.concat(d.menos.map(function (m) { return m.id; }));
          function col(t, depois) {
            return '<div class="rounded-box border border-base-300 p-3"><p class="font-medium mb-2">' + e(t) + '</p><ul class="flex flex-col gap-1 text-sm">' + afetadas.map(function (y) {
              var m = d.menos.find(function (k) { return k.id === y; }), off = d.ids.indexOf(y) >= 0;
              return '<li class="flex items-center gap-2"><span class="status ' + (!depois ? "status-success" : off ? "status-neutral" : "status-warning") + '"></span><span class="flex-1">' + e(nome(s, y)) + '</span><span class="text-xs text-muted">' + (!depois ? "ligada" : off ? "desligada" : e(m ? m.frase : "")) + "</span></li>";
            }).join("") + '</ul><p class="text-xs text-muted mt-2">Revisão: ' + e(!depois ? (d.pend.length ? d.pend.length + " na fila" : "nada delas") : (d.pend.length ? "guardados até religar" : "nada delas")) + "</p></div>";
          }
          return '<div class="grid sm:grid-cols-2 gap-3">' + col("Agora", false) + col("Depois", true) + "</div>" + nadaApagado();
        }, "sm:max-w-3xl");
      } },
      c: { nome: "Uma tabela de efeitos", porque: "Cada extensão afetada numa linha com o que acontece com ela: desliga, continua com menos ou guarda itens.", render: function (c) {
        return telaDesligar(c, function (c, d) {
          var s = c.estado;
          var linhas = d.deps.map(function (y) { return [nome(s, y), "desliga antes", "precisa de " + d.x.nome]; }).concat([[d.x.nome, "desliga", "pedido seu"]]).concat(d.menos.map(function (m) { return [m.nome, "continua com menos", m.frase]; }))
            .concat(d.pend.map(function (it) { return [it.id, "sai da Revisão", "volta ao religar"]; }));
          return '<div class="overflow-x-auto"><table class="table table-sm"><thead><tr><th>O quê</th><th>Acontece</th><th>Por quê</th></tr></thead><tbody>' + linhas.map(function (l) {
            return '<tr><td class="font-medium">' + e(l[0]) + '</td><td><span class="badge badge-sm ' + (l[1].indexOf("desliga") === 0 ? "badge-neutral" : "badge-warning badge-soft") + '">' + e(l[1]) + '</span></td><td class="text-xs text-muted">' + e(l[2]) + "</td></tr>";
          }).join("") + "</tbody></table></div>" + (d.pend.length ? "" : '<p class="text-sm text-muted">Nenhum item da Revisão depende delas.</p>') + nadaApagado();
        });
      } },
      d: { nome: "Confirmação curta", porque: "Uma frase com o essencial e a contagem; os detalhes ficam recolhidos para quando você quiser conferir.", render: function (c) {
        return telaDesligar(c, function (c, d) {
          var s = c.estado;
          var frase = (d.deps.length ? lista(d.deps.map(function (y) { return nome(s, y); })) + " desliga" + (d.deps.length > 1 ? "m" : "") + " junto. " : "") + (d.menos.length ? lista(d.menos.map(function (m) { return m.nome; })) + " continua" + (d.menos.length > 1 ? "m" : "") + " com menos. " : "") + (d.pend.length ? itensTxt(d.pend.length) + "." : "Nenhum item da Revisão depende delas.");
          return '<p class="text-base">' + e(frase) + '</p><p class="text-sm text-muted">Nenhum dado é apagado.</p>' +
            '<details class="collapse collapse-arrow border border-base-300"><summary class="collapse-title text-sm">Ver os detalhes</summary><div class="collapse-content text-sm flex flex-col gap-1">' +
            d.deps.map(function (y) { return "<p>" + e(nome(s, y)) + ': <span class="text-muted">desliga antes (precisa de ' + e(d.x.nome) + ")</span></p>"; }).join("") +
            d.menos.map(function (m) { return "<p>" + e(m.nome) + ': <span class="text-muted">' + e(m.frase) + "</span></p>"; }).join("") +
            d.pend.map(function (it) { return '<p class="flex flex-wrap gap-2 items-center">' + B.chip(it.id) + e(it.titulo) + ' <span class="text-muted">volta ao religar</span></p>'; }).join("") + "</div></details>";
        }, "sm:max-w-lg");
      } }
    }
  });

  // ---------------------------------------------------------------------------------------------- ext-criar
  var CHECKS = ["Manifesto e schemas", "Sem código executável", "Só componentes do Brain", "Toda ação tem tecla e desfazer", "Sem dados reais · sem caminho de um SO só"];
  var PREVIA = [["SOB-0001", "Pão francês", "14 un.", "doação"], ["SOB-0002", "Baguete", "6 un.", "ração"], ["SOB-0003", "Sonho", "3 un.", "lixo"]];
  function criarDe(c) { return c.estado.ex_criar || { passo: 0, pedido: "", publicado: false }; }
  function blocoPedir(c, compacto) {
    var k = criarDe(c);
    if (k.passo >= 1) return '<blockquote class="rounded-box bg-base-200 p-3 text-sm">' + e(k.pedido) + '</blockquote><p class="text-xs text-muted">o agente já tem a skill do formato (brain-extension)</p>';
    return '<form class="flex flex-col gap-2" data-acao="ex_criar_pedir"><textarea class="textarea w-full" rows="' + (compacto ? 3 : 4) + '" name="pedido" aria-label="O que você quer pedir ao agente">' + e(PEDIDO) + '</textarea>' +
      '<p class="text-xs text-muted">Escreva como falaria com o seu agente. Nada de comandos: ele usa as ferramentas por trás.</p><div><button class="btn btn-primary btn-sm">Pedir ao agente</button></div></form>';
  }
  function blocoValidar(c) {
    var k = criarDe(c);
    if (k.passo < 1) return '<p class="text-sm text-muted">Roda aqui mesmo, igual à do catálogo, quando o agente terminar.</p>';
    return '<ul class="flex flex-col gap-1 text-sm">' + CHECKS.map(function (t) { return '<li class="flex gap-2"><span class="text-success">✓</span>' + e(t) + "</li>"; }).join("") + "</ul>";
  }
  function blocoPrevia(c) {
    var k = criarDe(c);
    if (k.passo < 1) return '<p class="text-sm text-muted">Uma instância descartável com a padaria demo, sem tocar os seus dados.</p>';
    if (k.passo < 2) return '<div class="rounded-box border border-dashed border-base-300 p-4 text-sm text-muted text-center">Sobras do dia numa instância descartável com a padaria demo</div><div><button class="btn btn-sm" data-acao="ex_criar_previa">Abrir prévia</button></div>';
    return '<div class="rounded-box border border-dashed border-base-300 p-3"><p class="text-xs text-muted mb-1">prévia · padaria demo · nada aqui toca os seus dados</p><div class="overflow-x-auto"><table class="table table-xs"><thead><tr><th>Código</th><th>Produto</th><th>Qtd.</th><th>Destino</th></tr></thead><tbody>' +
      PREVIA.map(function (r) { return '<tr><td class="font-mono">' + e(r[0]) + "</td><td>" + e(r[1]) + "</td><td>" + e(r[2]) + "</td><td>" + e(r[3]) + "</td></tr>"; }).join("") + "</tbody></table></div><p class=\"text-xs mt-1\">Semana: 23 unidades · 61% doação</p></div>";
  }
  function blocoInstalar(c) {
    var k = criarDe(c);
    if (k.passo < 2) return '<p class="text-sm text-muted">Instala como local, não listada. Publicar no catálogo é opcional.</p>';
    if (k.passo < 3) return '<div class="flex flex-wrap gap-2"><button class="btn btn-primary btn-sm" data-acao="ex_criar_instalar">Instalar como local</button></div><p class="text-xs text-muted">Uma extensão só sua nunca precisa ir ao catálogo.</p>';
    return '<p class="text-sm text-success">✓ Sobras do dia instalada como local, não listada. <a class="link" data-ir="#/ext-instaladas?sel=sobras_do_dia">Ver em Instaladas</a></p>' +
      (k.publicado ? '<p class="text-sm text-success">✓ O agente abriu a PR no catálogo; ela entra sozinha quando a validação passar.</p>' : '<div class="flex flex-wrap gap-2"><button class="btn btn-sm" data-acao="ex_criar_publicar">Publicar no catálogo…</button></div><p class="text-xs text-muted">publicar: o agente abre a PR no catálogo; entra sozinha se a validação passar</p>') +
      '<div><button class="btn btn-ghost btn-sm" data-acao="ex_criar_recomecar">Pedir outra</button></div>';
  }
  var ETAPAS = [["1. Peça ao seu agente", blocoPedir], ["2. Validação", blocoValidar], ["3. Prévia", blocoPrevia], ["4. Instalar ou publicar", blocoInstalar]];
  function etapaAtual(c) { var k = criarDe(c); return k.passo >= 3 ? 3 : k.passo; }

  Proto.tela("ext-criar", {
    titulo: "Criar com seu agente",
    recomendada: "b",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Quatro quadros", porque: "As quatro etapas sempre à vista em dois por dois: você vê o caminho inteiro e onde está.", render: function (c) {
        return paginaExt(c, "ext-criar", '<p class="text-sm text-muted mb-3">O Brain ensina o formato ao seu agente, valida, mostra uma prévia e instala.</p><div class="grid md:grid-cols-2 gap-4">' + ETAPAS.map(function (t, k) {
          return '<section class="card bg-base-100 border ' + (k === etapaAtual(c) ? "border-primary" : "border-base-300") + '"><div class="card-body gap-2"><h2 class="font-semibold">' + e(t[0]) + "</h2>" + t[1](c, true) + "</div></section>";
        }).join("") + "</div>");
      } },
      b: { nome: "Linha do tempo", porque: "As etapas descem em ordem e só a atual fica aberta: você faz uma coisa de cada vez sem perder o caminho.", render: function (c) {
        var at = etapaAtual(c);
        return paginaExt(c, "ext-criar", '<ul class="timeline timeline-vertical timeline-compact">' + ETAPAS.map(function (t, k) {
          var feito = k < at || (k === 3 && criarDe(c).passo >= 3);
          return "<li>" + (k ? "<hr" + (k <= at ? ' class="bg-primary"' : "") + ">" : "") + '<div class="timeline-middle"><span class="badge badge-sm ' + (feito ? "badge-success" : k === at ? "badge-primary" : "badge-ghost") + '">' + (feito ? "✓" : k + 1) + "</span></div>" +
            '<div class="timeline-end timeline-box w-full mb-3 ' + (k === at ? "" : "opacity-80") + '"><p class="font-semibold mb-2">' + e(t[0]) + "</p>" + (k === at || feito ? t[1](c) : '<p class="text-sm text-muted">' + (k > at ? "Depois da etapa anterior." : "") + "</p>") + "</div>" + (k < 3 ? "<hr" + (k < at ? ' class="bg-primary"' : "") + ">" : "") + "</li>";
        }).join("") + "</ul>", { largura: "max-w-3xl" });
      } },
      c: { nome: "Relato do agente", porque: "O que você pediu e o que o agente fez aparecem como uma conversa, na ordem em que aconteceu; as ações ficam na última mensagem.", render: function (c) {
        var k = criarDe(c), msgs = [];
        if (k.passo < 1) msgs.push(["agente", '<p class="text-sm">Me diga o que você quer guardar no Brain. Eu monto a extensão no formato certo e o Brain confere.</p>' + blocoPedir(c, true)]);
        else {
          msgs.push(["voce", '<p class="text-sm">' + e(k.pedido) + "</p>"]);
          msgs.push(["agente", '<p class="text-sm">Montei “Sobras do dia”. A validação do Brain passou:</p>' + blocoValidar(c) + (k.passo < 2 ? blocoPrevia(c) : "")]);
          if (k.passo >= 2) msgs.push(["agente", '<p class="text-sm">Prévia com a padaria demo:</p>' + blocoPrevia(c) + blocoInstalar(c)]);
        }
        return paginaExt(c, "ext-criar", '<p class="text-sm text-muted mb-3">O agente conversa no lugar dele (Claude Code); aqui o Brain mostra o que ele fez e o que a validação achou.</p><div class="flex flex-col gap-1">' + msgs.map(function (m) {
          return '<div class="chat ' + (m[0] === "voce" ? "chat-end" : "chat-start") + '"><div class="chat-header text-xs text-muted">' + (m[0] === "voce" ? "você" : "seu agente") + '</div><div class="chat-bubble ' + (m[0] === "voce" ? "chat-bubble-primary" : "bg-base-100 text-base-content border border-base-300") + ' max-w-full sm:max-w-xl flex flex-col gap-2">' + m[1] + "</div></div>";
        }).join("") + "</div>", { largura: "max-w-3xl" });
      } },
      d: { nome: "Abas por etapa", porque: "Uma aba por etapa, com as seguintes travadas até a anterior terminar: a tela fica curta e focada.", render: function (c) {
        var at = etapaAtual(c), ab = c.query.etapa != null ? Math.min(Number(c.query.etapa) || 0, at) : at;
        return paginaExt(c, "ext-criar", '<div role="tablist" class="tabs tabs-box mb-3 flex-nowrap overflow-x-auto">' + ETAPAS.map(function (t, k) {
          return k <= at ? '<a role="tab" class="tab whitespace-nowrap' + (k === ab ? " tab-active" : "") + '" data-ir="#/ext-criar?etapa=' + k + '">' + e(t[0]) + "</a>" : '<span role="tab" class="tab tab-disabled whitespace-nowrap">' + e(t[0]) + "</span>";
        }).join("") + '</div><section class="card bg-base-100 border border-base-300"><div class="card-body gap-3">' + ETAPAS[ab][1](c) + (ab < at ? '<div><a class="btn btn-sm" data-ir="#/ext-criar?etapa=' + (ab + 1) + '">Próxima etapa</a></div>' : "") + "</div></section>", { largura: "max-w-3xl" });
      } }
    }
  });

  // ---------------------------------------------------------------------------------------------- ext-dev
  function devChave(c) {
    var d = devDe(c);
    if (d.ligado) return '<div class="flex flex-wrap items-center gap-3"><input type="checkbox" class="toggle toggle-error" checked data-acao="ex_dev_desligar" aria-label="Desligar o modo desenvolvedor"><span class="font-medium">Ligado</span><span class="text-xs text-muted">desligar volta as garantias e desliga as nativas</span></div>';
    return '<form class="flex flex-wrap items-end gap-2" data-acao="ex_dev_ligar"><label class="flex flex-col gap-1"><span class="text-sm">Para ligar, digite <b>ok</b></span><input class="input input-sm w-32" name="ok" autocomplete="off" placeholder="ok"></label><button class="btn btn-sm">Ligar o modo desenvolvedor</button></form><p class="text-xs text-muted">Desligado por padrão.</p>';
  }
  var DEV_TXT = "Extensões nativas rodam dentro do Brain com acesso total e não passam pelas regras duras. Use só código seu.";
  function devPasta(c) {
    var d = devDe(c);
    return '<p class="font-mono text-sm break-all">' + e(d.pasta || "<pasta de dados do Brain>/extensions-dev/") + '</p><p class="text-xs text-muted">macOS: ~/Library/Application Support/Brain · Linux: ~/.local/share/brain · Windows: a pasta do Linux no WSL2</p>' +
      '<p class="text-xs text-muted">Carrega só desta pasta: nunca da loja, de URL ou zip · não adiciona gems · erro no boot → modo seguro sem ela</p>';
  }
  function devNativas(c, tabela) {
    var d = devDe(c), n = d.nativas || [];
    if (!n.length) return '<p class="text-sm text-muted">Nenhuma nativa na pasta. Peça ao seu agente para criar uma ali e clique em Procurar de novo.</p><div><button class="btn btn-sm btn-ghost" data-acao="ex_dev_procurar">Procurar de novo</button></div>';
    var linhas = n.map(function (x) {
      var t = '<input type="checkbox" class="toggle toggle-sm toggle-error"' + (x.ligada && d.ligado ? " checked" : "") + (d.ligado ? "" : " disabled") + ' data-acao="ex_dev_alternar" data-id="' + e(x.id) + '" aria-label="Ligar ou desligar ' + e(x.nome) + '">';
      if (tabela) return "<tr><td>" + t + '</td><td class="font-mono">' + e(x.nome) + "</td><td>API " + e(x.api) + '</td><td class="text-xs text-warning">' + e(x.avisos.join("; ")) + '</td><td class="font-mono text-xs">' + e(x.pasta) + "</td></tr>";
      return '<li class="list-row items-center">' + t + '<div class="list-col-grow"><p class="font-mono">' + e(x.nome) + '</p><p class="text-xs text-muted">API de extensão ' + e(x.api) + " · " + e(x.pasta) + "</p>" + x.avisos.map(function (a) { return '<p class="text-xs text-warning">⚠ ' + e(a) + " (aviso, não bloqueia)</p>"; }).join("") + "</div></li>";
    }).join("");
    return (tabela ? '<div class="overflow-x-auto"><table class="table table-sm"><thead><tr><th></th><th>Nativa</th><th>Versão da API</th><th>Avisos da validação</th><th>Pasta</th></tr></thead><tbody>' + linhas + "</tbody></table></div>" : '<ul class="list">' + linhas + "</ul>") +
      (d.ligado ? "" : '<p class="text-xs text-muted">Ligue o modo desenvolvedor para ligar uma nativa.</p>') + '<div><button class="btn btn-xs btn-ghost" data-acao="ex_dev_procurar">Procurar de novo</button></div>';
  }
  var ATUALIZA = ["o estado de cada nativa é salvo antes", "pré-carga sem banco e sem rede", "o Core sobe sozinho e a volta automática julga só o Core", "religam uma a uma", "a que falhar fica desligada, com o erro e “pedir ao agente para corrigir”"];
  function devAtualiza() { return '<ol class="list-decimal ml-5 text-sm">' + ATUALIZA.map(function (t) { return "<li>" + e(t) + "</li>"; }).join("") + "</ol>"; }
  function secao(t, corpo) { return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><h2 class="font-semibold">' + e(t) + "</h2>" + corpo + "</div></section>"; }

  Proto.tela("ext-dev", {
    titulo: "Modo desenvolvedor (nativas locais)",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Seções empilhadas", porque: "Interruptor, pasta, nativas e atualizações, uma seção embaixo da outra: o risco vem primeiro, os detalhes depois.", render: function (c) {
        return paginaExt(c, "ext-dev", '<div class="flex flex-col gap-4">' + secao("Modo desenvolvedor", '<p class="text-sm">' + e(DEV_TXT) + "</p>" + devChave(c)) + secao("Pasta", devPasta(c)) + secao("Nativas encontradas", devNativas(c)) + secao("Nas atualizações", devAtualiza()) + "</div>", { largura: "max-w-3xl" });
      } },
      b: { nome: "Painel em duas colunas", porque: "À esquerda o interruptor e a pasta; à direita a tabela das nativas e o que acontece nas atualizações: tudo de uma vez numa tela larga.", render: function (c) {
        return paginaExt(c, "ext-dev", '<div class="grid lg:grid-cols-[minmax(0,1fr)_minmax(0,1.6fr)] gap-4"><div class="flex flex-col gap-4">' + secao("Interruptor", '<p class="text-sm">' + e(DEV_TXT) + "</p>" + devChave(c)) + secao("Pasta", devPasta(c)) + "</div>" +
          '<div class="flex flex-col gap-4">' + secao("Nativas", devNativas(c, true)) + secao("Nas atualizações", devAtualiza()) + "</div></div>");
      } },
      c: { nome: "O que muda nas garantias", porque: "Uma tabela compara declarativas e nativas regra por regra: você vê exatamente o que perde antes de digitar ok.", render: function (c) {
        var G = [["Código rodando dentro do Brain", "nunca (R1)", "sim, Ruby seu"], ["Escreve só pelos próprios comandos", "sempre (R5)", "não garantido"], ["Presença e portões intactos", "sempre (R7)", "não garantido"], ["Rede só para hosts declarados", "sempre (R4)", "não garantido"], ["De onde instala", "loja, pasta ou Git", "só da pasta local"], ["Privacidade e Saúde avisam", "—", "“garantias suspensas”"]];
        return paginaExt(c, "ext-dev", '<div class="flex flex-col gap-4">' + secao("O que muda", '<div class="overflow-x-auto"><table class="table table-sm"><thead><tr><th>Garantia</th><th>Declarativas</th><th>Nativas</th></tr></thead><tbody>' + G.map(function (g) {
          return "<tr><td>" + e(g[0]) + '</td><td class="text-success">' + e(g[1]) + '</td><td class="text-error">' + e(g[2]) + "</td></tr>";
        }).join("") + "</tbody></table></div>" + devChave(c)) + '<div class="grid md:grid-cols-2 gap-4">' + secao("Nativas", devNativas(c)) + secao("Pasta e atualizações", devPasta(c) + devAtualiza()) + "</div></div>", { largura: "max-w-4xl" });
      } },
      d: { nome: "Interruptor primeiro, resto recolhido", porque: "Só o interruptor e as nativas à vista; pasta e atualizações abrem quando você precisa. Para quem entra aqui uma vez por mês.", render: function (c) {
        var d = devDe(c);
        return paginaExt(c, "ext-dev", '<section class="card bg-base-100 border ' + (d.ligado ? "border-error/50" : "border-base-300") + ' max-w-xl mx-auto"><div class="card-body items-center text-center gap-3"><h2 class="text-xl font-semibold">Modo desenvolvedor ' + (d.ligado ? "ligado" : "desligado") + '</h2><p class="text-sm">' + e(DEV_TXT) + "</p>" + devChave(c) + '</div></section><div class="max-w-xl mx-auto mt-4 flex flex-col gap-2">' + secao("Nativas", devNativas(c)) +
          '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title font-medium">Pasta</summary><div class="collapse-content">' + devPasta(c) + "</div></details>" +
          '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title font-medium">Nas atualizações</summary><div class="collapse-content">' + devAtualiza() + "</div></details></div>");
      } }
    }
  });

  // ---------------------------------------------------------------------------------------------- ext-off
  var AREA = { foco: "focus", portfolio: "opportunities", relatorios: "reports", processos: "processes", encomendas: "encomendas" };
  var PREFIXO = { FOCUS: "focus", OPP: "opportunities", PROC: "processes", ENC: "encomendas", VAL: "validade_insumos", FOR: "diario_forno" };
  function dadosOff(c) {
    var s = c.estado, p = c.params[0] || "focus", cod = /^[A-Z]+-\d/.test(p) ? p : null;
    var id = cod ? PREFIXO[p.split("-")[0]] : AREA[p] || p, x = ext(s, id);
    var guardado = id === "focus" ? "o plano " + ((s.foco && s.foco.id) || "FOCUS-0001") + " e " + ((s.foco && s.foco.blocos) || []).length + " blocos de foco" : id === "opportunities" ? (s.oportunidades || []).length + " oportunidades" : id === "processes" ? (s.processos || []).length + " processos" : x && x.registros != null ? x.registros + " registros" : "os registros dela";
    var rota = { focus: "#/foco", opportunities: "#/portfolio", reports: "#/relatorios", processes: "#/processos" }[id] || "";
    if (!rota || !Proto.telas[Proto.rotaTela(rota)]) rota = "#/ext-instaladas?sel=" + id;
    return { x: x, cod: cod, guardado: guardado, rota: cod && id === "opportunities" ? "#/oportunidade/" + cod : rota, pend: x ? pendentes(s, [id]).length : 0 };
  }
  function avisoLigadaAgora(c, d) {
    if (!d.x || !d.x.ligada) return "";
    return '<div role="status" class="alert alert-info alert-soft mb-4 text-sm"><span class="flex-1">' + e(d.x.nome) + " está ligada agora: esta é a página que aparece quando ela está desligada.</span>" +
      '<button class="btn btn-sm" data-acao="ex_alternar" data-id="' + e(d.x.id) + '" data-voltar="#/ext-off/' + e(c.params[0] || "focus") + '">Desligar ' + e(d.x.nome) + " para ver</button></div>";
  }
  function botoesOff(c, d, centro) {
    if (!d.x) return '<a class="btn" data-ir="#/inicio">Voltar ao Início</a>';
    return '<div class="flex flex-wrap gap-2 ' + (centro ? "justify-center" : "") + '">' + (d.x.ligada ? '<a class="btn btn-primary" data-ir="' + e(d.rota) + '">Abrir ' + e(d.x.nome) + "</a>" : d.x.removida ? "" : '<button class="btn btn-primary" data-acao="ex_alternar" data-id="' + e(d.x.id) + '" data-voltar="' + e(d.rota) + '">Ligar ' + e(d.x.nome) + "</button>") +
      '<a class="btn btn-ghost" data-ir="#/inicio">Voltar ao Início <kbd class="kbd kbd-xs hidden sm:inline-flex">Esc</kbd></a></div>';
  }
  function fraseOff(d) { return d.x ? "Esta área vem da extensão " + d.x.nome + ", que está desligada." : "Esta área vem de uma extensão que não está instalada."; }
  function fraseGuardado(d) { return "Seus dados estão guardados (" + d.guardado + "). Ligar de novo traz tudo de volta" + (d.pend ? ", e " + itensTxt(d.pend).replace("espera", "volta a esperar").replace("esperam", "voltam a esperar") + " na Revisão" : "") + "."; }
  function paginaOff(c, conteudo, opts) { return B.moldura(c, "inicio", '<div data-ex-esc="#/inicio">' + conteudo + "</div>", opts); }

  Proto.tela("ext-off", {
    titulo: "Link para uma área desligada",
    rota_exemplo: "ext-off/focus",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Página inteira, centrada", porque: "No lugar da página, um aviso calmo no meio da tela com Ligar e Voltar: nunca um erro seco.", render: function (c) {
        var d = dadosOff(c);
        return paginaOff(c, avisoLigadaAgora(c, d) + '<section class="card bg-base-100 border-2 border-dashed border-base-300 max-w-xl mx-auto mt-6 lg:mt-16"><div class="card-body items-center text-center gap-3">' +
          (d.cod ? '<p class="text-xs text-muted">você abriu ' + B.chip(d.cod) + "</p>" : "") + '<h1 class="text-lg font-semibold">' + e(fraseOff(d)) + '</h1><p class="text-sm text-muted">' + e(fraseGuardado(d)) + "</p>" + botoesOff(c, d, true) + "</div></section>");
      } },
      b: { nome: "Aviso com o que está guardado", porque: "O título da área continua, e embaixo uma lista do que está guardado e de onde ligar: você sabe que nada se perdeu.", render: function (c) {
        var d = dadosOff(c), s = c.estado;
        return paginaOff(c, avisoLigadaAgora(c, d) + B.cabecalho(d.x ? d.x.nome : "Área desligada", d.x ? d.x.one : "") + '<div role="alert" class="alert alert-warning alert-soft mb-4"><span>' + e(fraseOff(d)) + "</span></div>" +
          '<div class="grid md:grid-cols-2 gap-4"><section class="card bg-base-100 border border-base-300"><div class="card-body gap-2">' + rot("Guardado") + '<p class="text-sm">' + e(d.guardado) + "</p>" + (d.pend ? '<p class="text-sm">' + e(itensTxt(d.pend)) + " (fora da fila até religar)</p>" : "") + '<p class="text-xs text-muted">Desligar nunca apaga dados (R14).</p></div></section>' +
          '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2">' + rot("Como ligar") + '<p class="text-sm">Aqui mesmo, ou em Configurações › Extensões.' + (d.x && d.x.requires.length ? " Ela precisa de " + e(lista(d.x.requires.map(function (r) { return nome(s, r); }))) + ", que liga junto." : "") + "</p>" + botoesOff(c, d) + "</div></section></div>", { largura: "max-w-4xl" });
      } },
      c: { nome: "Diálogo sobre o Início", porque: "Você cai no Início com um diálogo por cima: fecha e já está num lugar útil, ou liga e vai direto à área.", render: function (c) {
        var d = dadosOff(c);
        var fundo = B.cabecalho("Início", "Hoje, " + B.data(0) + ".") + '<div class="grid md:grid-cols-3 gap-4 opacity-50" aria-hidden="true">' + ["Seu dia", "Precisa de você", "Objetivos"].map(function (t) { return '<section class="card bg-base-100 border border-base-300 h-40"><div class="card-body"><p class="font-semibold">' + e(t) + "</p></div></section>"; }).join("") + "</div>";
        return B.moldura(c, "inicio", avisoLigadaAgora(c, d) + fundo + '<dialog class="modal modal-bottom sm:modal-middle" open data-ex-esc="#/inicio"><div class="modal-box"><h2 class="text-lg font-semibold mb-2">' + e(fraseOff(d)) + '</h2><p class="text-sm text-muted">' + e(fraseGuardado(d)) + '</p><div class="modal-action">' + botoesOff(c, d) + '</div></div><a class="modal-backdrop" data-ir="#/inicio">fechar</a></dialog>');
      } },
      d: { nome: "Faixa no topo, área esmaecida", porque: "Uma faixa diz que está desligada e a página aparece apagada por baixo: dá para lembrar o que tinha ali antes de decidir ligar.", render: function (c) {
        var d = dadosOff(c), s = c.estado, blocos = (s.foco && s.foco.blocos) || [];
        var esboco = d.x && d.x.id === "focus" ? '<ul class="flex flex-col gap-2">' + blocos.map(function (b) { var t = (s.tarefas || []).find(function (x) { return x.id === b.tarefa; }) || {}; return '<li class="rounded-box border border-base-300 bg-base-100 p-3 flex gap-2 items-center"><span class="text-xs text-muted w-20">' + e(B.data(b.dia)) + '</span><span class="font-mono text-xs">' + e(b.tarefa) + "</span><span>" + e(t.titulo || "") + "</span></li>"; }).join("") + "</ul>"
          : '<div class="grid sm:grid-cols-3 gap-3">' + [1, 2, 3].map(function () { return '<div class="rounded-box border border-base-300 bg-base-100 h-24"></div>'; }).join("") + "</div>";
        return paginaOff(c, avisoLigadaAgora(c, d) + '<div role="alert" class="alert alert-warning mb-4 flex-wrap"><span class="flex-1">' + e(fraseOff(d)) + " " + e(fraseGuardado(d)) + "</span>" + botoesOff(c, d) + "</div>" +
          B.cabecalho(d.x ? d.x.nome : "Área", "") + '<div class="opacity-40 pointer-events-none select-none" aria-hidden="true">' + esboco + "</div>", { largura: "max-w-4xl" });
      } }
    }
  });

  // ---------------------------------------------------------------------------------------------- importação
  function impDe(c) { return c.estado.ex_imp || { fase: "nada", passo: 0 }; }
  function impDados(c) { return c.estado.ex_imp_dados; }
  var IMP_ABAS = [["imp-origem", "1. Origem e segredos"], ["imp-relatorio", "2. Relatório de conferência"], ["imp-troca", "3. A troca e a volta"]];
  function paginaImp(c, ativa, sub, conteudo, opts) {
    var s = c.estado;
    var topo = migalhas([["Configurações", "#/cfg-visao"], ["Instância", "#/cfg-instancia"], ["Importar do Brain 2", null]]) + B.cabecalho("Importar do Brain 2", sub);
    if (!ligada(s, "brain2_import")) {
      return B.moldura(c, "cfg-visao", topo + '<section class="card bg-base-100 border-2 border-dashed border-base-300 max-w-xl"><div class="card-body gap-3"><h2 class="font-semibold">A importação vem da extensão Importar do Brain 2, que está desligada.</h2><p class="text-sm text-muted">Sem a extensão, a importação não aparece em Instância. Ligar não importa nada sozinho.</p>' +
        '<div><button class="btn btn-primary" data-acao="ex_alternar" data-id="brain2_import" data-voltar="#/' + e(ativa) + '">Ligar Importar do Brain 2</button></div></div></section>', opts);
    }
    var abas = '<div role="tablist" class="tabs tabs-border mb-4 flex-nowrap overflow-x-auto">' + IMP_ABAS.map(function (a) { return '<a role="tab" class="tab whitespace-nowrap' + (a[0] === ativa ? " tab-active" : "") + '" data-ir="#/' + a[0] + '">' + e(a[1]) + "</a>"; }).join("") + "</div>";
    var nova = novo(c) && ativa === "imp-origem" ? '<div role="alert" class="alert alert-info alert-soft mb-4 text-sm"><span>Instalação nova: este é o caminho para trazer o que você já tem no Brain 2. Ele fica intacto.</span></div>' : "";
    return B.moldura(c, "cfg-visao", topo + abas + nova + jobFaixa(c, ativa) + conteudo, opts);
  }
  // A faixa do job (E-12): aparece em qualquer passo enquanto algo roda, com o andamento e o link.
  function jobFaixa(c, ativa) {
    var j = impDe(c);
    if (j.fase !== "lendo" && j.fase !== "trocando") return "";
    var lendo = j.fase === "lendo", total = lendo ? LER.length : passosTroca(c.estado).length, alvo = lendo ? "imp-relatorio" : "imp-troca";
    if (ativa === alvo) return "";
    return '<div role="status" class="alert alert-info alert-soft mb-4 flex-wrap"><span class="loading loading-spinner loading-sm"></span><span class="flex-1">' + (lendo ? "Importando do Brain 2" : "Trocando para o Brain 3") + " · passo " + Math.min(j.passo + 1, total) + " de " + total + " · pode sair desta tela, ele continua sozinho</span>" +
      '<a class="btn btn-sm" data-ir="#/' + alvo + '">Ver o andamento</a></div>';
  }
  function passos(lista, feito, rodando) {
    return '<ul class="steps steps-vertical w-full">' + lista.map(function (p, i) {
      var st = p[2] || (i < feito ? "ok" : i === feito && rodando ? "run" : "wait");
      if (p[2] === "skip" && i >= feito) st = i === feito && rodando ? "run" : "wait";
      var cls = st === "ok" ? " step-success" : st === "run" ? " step-primary" : st === "skip" && i < feito ? " step-neutral" : "";
      var marca = st === "ok" ? "✓" : st === "skip" && i < feito ? "–" : String(i + 1);
      return '<li class="step' + cls + '" data-content="' + marca + '"><span class="text-left flex flex-col"><span>' + e(p[0]) + (st === "run" ? ' <span class="loading loading-dots loading-xs align-middle"></span>' : "") + "</span>" + (p[1] ? '<span class="text-xs text-muted">' + e(p[1]) + "</span>" : "") + "</span></li>";
    }).join("") + "</ul>";
  }
  function continuar() { return '<button class="btn btn-ghost btn-xs" data-acao="ex_imp_continuar" title="Se o navegador recarregou no meio, o job continua daqui">Não está andando? Continuar</button>'; }

  // ---------- imp-origem
  function tabelaPartes(c) {
    return '<div class="overflow-x-auto"><table class="table table-sm"><thead><tr><th>Parte do Brain 2</th><th>Vira no Brain 3</th></tr></thead><tbody>' + impDados(c).partes.map(function (p) { return "<tr><td>" + e(p[0]) + '</td><td class="text-sm">' + e(p[1]) + "</td></tr>"; }).join("") + "</tbody></table></div>";
  }
  function segredosCampos(c, modoForm) {
    var j = impDe(c), d = impDados(c);
    return '<p class="text-sm">Só os nomes: <span class="font-mono text-xs">' + e(d.segredos.join(", ")) + '</span></p><p class="text-xs text-muted">Os valores nunca aparecem nem vão para logs. Por padrão não são lidos.</p>' +
      '<div class="flex flex-col gap-1">' + [["digitar", "Vou digitar de novo"], ["criptografar", "Importar criptografados (um clique)"]].map(function (o) {
        return '<label class="label text-sm"><input type="radio" class="radio radio-sm" name="segredos" value="' + o[0] + '"' + (j.segredos === o[0] ? " checked" : "") + (modoForm === "agora" ? ' data-acao="ex_imp_segredos" data-segredos="' + o[0] + '"' : "") + "> " + e(o[1]) + "</label>";
      }).join("") + "</div>";
  }
  function extensoesLigar(c) {
    var s = c.estado;
    return '<ul class="flex flex-wrap gap-1">' + impDados(c).ligar.map(function (id) { return '<li class="badge badge-sm ' + (ligada(s, id) ? "badge-success badge-soft" : "badge-ghost") + '">' + e(nome(s, id)) + (ligada(s, id) ? " · já ligada" : " · será ligada") + "</li>"; }).join("") +
      '</ul><p class="text-xs text-muted">Porque guardam dados importados: antes de escrever os registros de uma extensão, o Brain liga essa extensão (N-09).</p>';
  }
  function statusImp(c) {
    var j = impDe(c);
    if (j.fase === "relatorio") return '<div role="status" class="alert alert-success alert-soft mb-4"><span class="flex-1">✓ Importado (rodada ' + e(j.rodadas || 1) + '). O relatório de conferência está pronto.</span><a class="btn btn-sm" data-ir="#/imp-relatorio">Ver o relatório</a></div>';
    if (j.fase === "trocado") return '<div role="status" class="alert alert-success alert-soft mb-4"><span class="flex-1">✓ A troca já foi feita: este é o Brain.</span><a class="btn btn-sm" data-ir="#/imp-troca">A troca e a volta</a></div>';
    if (j.fase === "voltou") return '<div role="status" class="alert alert-info alert-soft mb-4"><span class="flex-1">Você voltou para o Brain 2. O relatório da última rodada continua aqui.</span><a class="btn btn-sm" data-ir="#/imp-troca">Ver</a></div>';
    return "";
  }
  function botaoImportar(c) {
    var j = impDe(c), ocupado = j.fase === "lendo" || j.fase === "trocando" || j.fase === "trocado";
    return '<div class="flex flex-wrap gap-2 items-center"><button class="btn btn-primary"' + (ocupado ? " disabled" : "") + ">" + (j.rodadas ? "Importar de novo e conferir" : "Importar e conferir") + '</button><span class="text-xs text-muted">Roda num banco novo; o Brain 2 nunca é modificado.</span></div>';
  }
  function campoPasta(c) { return '<label class="flex flex-col gap-1"><span class="text-sm font-medium">Pasta do Brain 2</span><input class="input w-full max-w-md font-mono" name="pasta" value="' + e(impDe(c).pasta || "~/brain") + '"><span class="text-xs text-muted">Encontrado: 1.204 eventos · 412 originais · config e perfil</span></label>'; }

  Proto.tela("imp-origem", {
    titulo: "Importar: origem e segredos",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Uma página em seções", porque: "Pasta, o que vira o quê, segredos e extensões numa página só, de cima para baixo, com um botão no fim: você confere tudo e importa.", render: function (c) {
        return paginaImp(c, "imp-origem", "Importa uma vez, num banco novo. O Brain 2 fica intacto: é o arquivo e o caminho de volta.", statusImp(c) + '<form class="flex flex-col gap-4" data-acao="ex_imp_iniciar">' +
          secao("Origem", campoPasta(c) + tabelaPartes(c)) + secao("Segredos encontrados", segredosCampos(c)) + secao("Extensões que serão ligadas", extensoesLigar(c)) + botaoImportar(c) + "</form>", { largura: "max-w-3xl" });
      } },
      b: { nome: "Três passos", porque: "Pasta, depois segredos, depois extensões: uma pergunta por tela, para quem faz isso uma vez na vida.", render: function (c) {
        var p = Number(c.query.passo) || 1, j = impDe(c);
        var topo = '<ul class="steps w-full mb-4">' + ["Pasta", "Segredos", "Extensões"].map(function (t, k) { return '<li class="step' + (k < p ? " step-primary" : "") + '">' + e(t) + "</li>"; }).join("") + "</ul>";
        var corpo = p === 1 ? '<form class="flex flex-col gap-3" data-acao="ex_imp_pasta" data-depois="#/imp-origem?passo=2">' + campoPasta(c) + tabelaPartes(c) + '<div><button class="btn btn-primary">Continuar</button></div></form>'
          : p === 2 ? '<form class="flex flex-col gap-3" data-acao="ex_imp_segredos" data-depois="#/imp-origem?passo=3">' + segredosCampos(c) + '<div class="flex gap-2"><a class="btn btn-ghost" data-ir="#/imp-origem?passo=1">Voltar</a><button class="btn btn-primary">Continuar</button></div></form>'
          : '<form class="flex flex-col gap-3" data-acao="ex_imp_iniciar">' + extensoesLigar(c) + '<p class="text-sm">Pasta: <span class="font-mono">' + e(j.pasta) + "</span> · segredos: " + e(j.segredos === "criptografar" ? "importar criptografados" : j.segredos === "digitar" ? "digitar de novo" : "ainda não escolhido") + '</p><div class="flex flex-wrap gap-2"><a class="btn btn-ghost" data-ir="#/imp-origem?passo=2">Voltar</a>' + botaoImportar(c) + "</div></form>";
        return paginaImp(c, "imp-origem", "Importa uma vez, num banco novo. O Brain 2 fica intacto.", statusImp(c) + topo + secao(["Onde está o Brain 2?", "O que fazer com os segredos?", "Extensões que serão ligadas"][p - 1] || "", corpo), { largura: "max-w-2xl" });
      } },
      c: { nome: "Brain 2 ao lado do Brain 3", porque: "A pasta do Brain 2 à esquerda e o que cada parte vira no Brain 3 à direita: a correspondência fica visível.", render: function (c) {
        var d = impDados(c);
        var esq = '<ul class="flex flex-col gap-2 font-mono text-xs sm:text-sm">' + d.partes.map(function (p) { return '<li class="rounded-box bg-base-200 px-3 py-2">' + e(p[0]) + "</li>"; }).join("") + '<li class="rounded-box border border-dashed border-warning/60 px-3 py-2">config/.env · só os nomes</li></ul>';
        var dir = '<ul class="flex flex-col gap-2 text-xs sm:text-sm">' + d.partes.map(function (p) { return '<li class="rounded-box border border-base-300 px-3 py-2">→ ' + e(p[1]) + "</li>"; }).join("") + '<li class="rounded-box border border-dashed border-warning/60 px-3 py-2">→ você escolhe abaixo</li></ul>';
        return paginaImp(c, "imp-origem", "Importa uma vez, num banco novo. O Brain 2 fica intacto.", statusImp(c) + '<form class="flex flex-col gap-4" data-acao="ex_imp_iniciar">' + campoPasta(c) +
          '<div class="grid grid-cols-2 gap-3"><div>' + rot("Brain 2 (só leitura)") + esq + "</div><div>" + rot("Brain 3 (banco novo)") + dir + "</div></div>" +
          '<div class="grid md:grid-cols-2 gap-4">' + secao("Segredos", segredosCampos(c)) + secao("Extensões que serão ligadas", extensoesLigar(c)) + "</div>" + botaoImportar(c) + "</form>");
      } },
      d: { nome: "Lista de conferência", porque: "Cada item com o seu estado (✓ ou falta você): o botão só faz sentido quando a lista está toda verde.", render: function (c) {
        var j = impDe(c), s = c.estado, off = impDados(c).ligar.filter(function (id) { return !ligada(s, id); });
        var itens = [["✓", "Pasta do Brain 2 encontrada", e(j.pasta) + " · 1.204 eventos · 412 originais"], ["✓", "Livro-razão legível", "67 tipos de evento, todos com tradução"], ["✓", "O Brain 2 fica intacto", "nada é escrito na pasta dele"],
          [j.segredos ? "✓" : "⚠", "Segredos", j.segredos ? (j.segredos === "criptografar" ? "importar criptografados" : "digitar de novo") : "escolha abaixo"], ["✓", "Extensões", off.length ? off.length + " serão ligadas antes de importar os dados delas" : "todas já ligadas"]];
        return paginaImp(c, "imp-origem", "Importa uma vez, num banco novo. O Brain 2 fica intacto.", statusImp(c) + '<form class="flex flex-col gap-4" data-acao="ex_imp_iniciar"><input type="hidden" name="pasta" value="' + e(j.pasta) + '"><ul class="list bg-base-100 border border-base-300 rounded-box">' + itens.map(function (it) {
          return '<li class="list-row items-center"><span class="' + (it[0] === "✓" ? "text-success" : "text-warning") + '">' + it[0] + '</span><div class="list-col-grow"><p class="font-medium">' + e(it[1]) + '</p><p class="text-xs text-muted">' + it[2] + "</p></div></li>";
        }).join("") + '</ul><div class="card bg-base-100 border border-base-300"><div class="card-body gap-2">' + segredosCampos(c, "agora") + "</div></div>" + botaoImportar(c) + "</form>", { largura: "max-w-2xl" });
      } }
    }
  });

  // ---------- imp-relatorio
  function rodandoLer(c) {
    var j = impDe(c);
    return secao("Importando do Brain 2", '<p class="text-sm text-muted">Num banco novo. Pode sair desta tela: o job continua e avisa quando o relatório estiver pronto.</p>' + passos(LER, j.passo, true) + '<div class="flex flex-wrap gap-2"><a class="btn btn-sm btn-ghost" data-ir="#/inicio">Ir para o Início enquanto isso</a>' + continuar() + "</div>");
  }
  function relatorioVazio() { return secao("Ainda não rodou", '<p class="text-sm">O relatório aparece depois da importação. Ela roda num banco novo e não muda nada no Brain 2.</p><div><a class="btn btn-primary btn-sm" data-ir="#/imp-origem">Ir para Origem e segredos</a></div>'); }
  function numerosImp(c) { return '<div class="stats stats-vertical sm:stats-horizontal bg-base-100 border border-base-300 w-full">' + impDados(c).numeros.map(function (n) { return '<div class="stat"><div class="stat-title">' + e(n[1]) + '</div><div class="stat-value text-2xl">' + e(n[0]) + "</div></div>"; }).join("") + "</div>"; }
  function okChip(a, b) { return a === b ? '<span class="badge badge-sm badge-success badge-soft">ok</span>' : '<span class="badge badge-sm badge-error badge-soft">diferente</span>'; }
  function tabela(cab, linhas) { return '<div class="overflow-x-auto"><table class="table table-sm"><thead><tr>' + cab.map(function (h) { return "<th>" + e(h) + "</th>"; }).join("") + "</tr></thead><tbody>" + linhas.join("") + "</tbody></table></div>"; }
  function tabTipos(c) { return tabela(["Tipo de evento", "Tipos", "Brain 2", "Brain 3", ""], impDados(c).tipos.map(function (t) { return '<tr><td class="font-mono text-xs">' + e(t[0]) + "</td><td>" + e(t[1]) + "</td><td>" + e(t[2]) + "</td><td>" + e(t[3]) + "</td><td>" + okChip(t[2], t[3]) + "</td></tr>"; })); }
  function tabAbertos(c) { return tabela(["Itens abertos", "Brain 2", "Brain 3", ""], impDados(c).abertos.map(function (t) { return "<tr><td>" + e(t[0]) + "</td><td>" + e(t[1]) + "</td><td>" + e(t[2]) + "</td><td>" + okChip(t[1], t[2]) + "</td></tr>"; })); }
  function tabObjetivos(c) { return tabela(["Objetivo", "Brain 2", "Brain 3", ""], impDados(c).objetivos.map(function (t) { return "<tr><td>" + e(t[0]) + "</td><td>" + e(t[1]) + "</td><td>" + e(t[2]) + "</td><td>" + okChip(t[1], t[2]) + "</td></tr>"; })); }
  function tabCodigos(c) { return tabela(["Prefixo", "Maior no Brain 2", "Vira", "Próximo"], impDados(c).codigos.map(function (t) { return '<tr><td class="font-mono">' + e(t[0]) + '</td><td class="font-mono text-xs">' + e(t[1]) + '</td><td class="font-mono text-xs">' + e(t[2]) + '</td><td class="font-mono text-xs">' + e(t[3]) + "</td></tr>"; })) + '<p class="text-xs text-muted">0 conflitos de código · formas antigas traduzidas (A-0012 → TASK-0012)</p>'; }
  function tabArquivos(c) {
    var a = impDados(c).arquivos;
    return tabela(["Arquivos", "Quantos", ""], ['<tr><td>Originais copiados</td><td>' + e(a.copiados) + '</td><td><span class="badge badge-sm badge-success badge-soft">ok</span></td></tr>', '<tr><td>Faltando</td><td>' + e(a.faltando) + '</td><td><span class="badge badge-sm badge-success badge-soft">ok</span></td></tr>'].concat(a.pulados.map(function (p) {
      return '<tr><td>Pulado: <span class="font-mono text-xs">' + e(p[0]) + "</span></td><td>" + e(p[1]) + '</td><td><span class="badge badge-sm badge-warning badge-soft">aviso · ' + e(p[2]) + "</span></td></tr>";
    })));
  }
  function acoesRelatorio(c) {
    var j = impDe(c);
    if (j.fase === "trocado") return '<div role="status" class="alert alert-success alert-soft"><span class="flex-1">✓ A troca foi feita com este relatório.</span><a class="btn btn-sm" data-ir="#/imp-troca">A troca e a volta</a></div>';
    if (j.fase === "voltou") return '<div class="flex flex-wrap gap-2"><a class="btn btn-sm" data-ir="#/imp-troca">Ver a volta</a></div>';
    return '<div class="flex flex-wrap gap-2 items-center"><button class="btn" data-acao="ex_imp_rodar_de_novo">Rodar de novo</button><a class="btn btn-primary" data-ir="#/imp-troca">Usar o Brain 3…</a><span class="text-xs text-muted">Cada rodada substitui o banco importado. “Usar o Brain 3” só aparece quando tudo bate.</span></div>';
  }
  function veredito(c) { return '<div role="status" class="alert alert-success alert-soft"><span>✓</span><div><p class="font-medium">Tudo bate: 1.204 de 1.204 eventos, itens abertos e objetivos iguais nos dois Brains.</p><p class="text-xs">1 aviso: um arquivo grande demais ficou de fora (está intacto no Brain 2). Este relatório nunca sai da máquina.</p></div></div>'; }
  function telaRelatorio(c, corpoFn, opts) {
    var j = impDe(c), sub = "Relatório de conferência · nunca sai da máquina";
    if (j.fase === "nada") return paginaImp(c, "imp-relatorio", sub, relatorioVazio(), { largura: "max-w-3xl" });
    if (j.fase === "lendo") return paginaImp(c, "imp-relatorio", sub, rodandoLer(c), { largura: "max-w-3xl" });
    return paginaImp(c, "imp-relatorio", sub + " · rodada " + (j.rodadas || 1), corpoFn(c), opts);
  }

  Proto.tela("imp-relatorio", {
    titulo: "Relatório de conferência",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Números e uma tabela", porque: "Quatro números no topo e uma tabela que você reconhece (tarefas, aguardando, objetivos, arquivos); tipos e códigos abrem se quiser conferir fundo.", render: function (c) {
        return telaRelatorio(c, function (c) {
          return '<div class="flex flex-col gap-4">' + numerosImp(c) + secao("Conferência", tabAbertos(c) + tabObjetivos(c) + tabArquivos(c)) +
            '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title font-medium">Eventos por tipo (67 tipos)</summary><div class="collapse-content">' + tabTipos(c) + "</div></details>" +
            '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title font-medium">Códigos</summary><div class="collapse-content">' + tabCodigos(c) + "</div></details>" + acoesRelatorio(c) + "</div>";
        }, { largura: "max-w-4xl" });
      } },
      b: { nome: "Abas por assunto", porque: "Eventos, itens abertos, objetivos, códigos e arquivos em abas: cada conferência inteira numa tela, sem rolar.", render: function (c) {
        var A = [["abertos", "Itens abertos", tabAbertos], ["objetivos", "Objetivos", tabObjetivos], ["tipos", "Eventos por tipo", tabTipos], ["codigos", "Códigos", tabCodigos], ["arquivos", "Arquivos", tabArquivos]];
        var ab = A.find(function (a) { return a[0] === c.query.aba; }) || A[0];
        return telaRelatorio(c, function (c) {
          return '<div class="flex flex-col gap-4">' + numerosImp(c) + '<div role="tablist" class="tabs tabs-box flex-nowrap overflow-x-auto">' + A.map(function (a) { return '<a role="tab" class="tab whitespace-nowrap' + (a === ab ? " tab-active" : "") + '" data-ir="#/imp-relatorio?aba=' + a[0] + '">' + e(a[1]) + "</a>"; }).join("") + "</div>" +
            '<section class="card bg-base-100 border border-base-300"><div class="card-body">' + ab[2](c) + "</div></section>" + acoesRelatorio(c) + "</div>";
        }, { largura: "max-w-4xl" });
      } },
      c: { nome: "Brain 2 ao lado do Brain 3", porque: "Dois cartões espelhados com os mesmos números: você compara como quem confere um extrato.", render: function (c) {
        var d = impDados(c);
        function lado(t, k) {
          return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-2"><h2 class="font-semibold">' + e(t) + '</h2><dl class="grid grid-cols-[1fr_auto] gap-x-3 gap-y-1 text-sm">' +
            [["Eventos", k === 1 ? "1.204" : "1.204"]].concat(d.abertos.map(function (a) { return [a[0], a[k]]; })).concat(d.objetivos.map(function (o) { return [o[0], o[k]]; })).concat([["Originais", k === 1 ? "413" : "412 + 1 pulado"]]).map(function (r) { return "<dt>" + e(r[0]) + '</dt><dd class="text-right font-medium">' + e(r[1]) + "</dd>"; }).join("") + "</dl></div></section>";
        }
        return telaRelatorio(c, function (c) {
          return '<div class="flex flex-col gap-4">' + veredito(c) + '<div class="grid md:grid-cols-2 gap-4">' + lado("Brain 2 (pasta intacta)", 1) + lado("Brain 3 (banco importado)", 2) + "</div>" +
            '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title font-medium">Eventos por tipo e códigos</summary><div class="collapse-content">' + tabTipos(c) + tabCodigos(c) + "</div></details>" + acoesRelatorio(c) + "</div>";
        }, { largura: "max-w-4xl" });
      } },
      d: { nome: "Veredito primeiro", porque: "Uma frase diz se bate e mostra só o aviso; as tabelas ficam recolhidas. Para quando você só quer saber se pode trocar.", render: function (c) {
        return telaRelatorio(c, function (c) {
          return '<div class="flex flex-col gap-3">' + veredito(c) + acoesRelatorio(c) + [["Itens abertos", tabAbertos], ["Objetivos", tabObjetivos], ["Arquivos (1 aviso)", tabArquivos], ["Eventos por tipo", tabTipos], ["Códigos", tabCodigos]].map(function (a) {
            return '<details class="collapse collapse-arrow bg-base-100 border border-base-300"><summary class="collapse-title font-medium">' + e(a[0]) + '</summary><div class="collapse-content">' + a[1](c) + "</div></details>";
          }).join("") + "</div>";
        }, { largura: "max-w-3xl" });
      } }
    }
  });

  // ---------- imp-troca
  var HORAS = ["14:02", "14:02", "14:03", "14:03", "14:05", "14:06"];
  function confirmarTroca(c, compacto) {
    var s = c.estado;
    return '<form class="flex flex-col gap-3" data-acao="ex_imp_usar">' + (compacto ? "" : '<p class="text-sm">A troca é um job ao vivo. Ela vai:</p>' + passos(passosTroca(s).map(function (p) { return [p[0], p[1]]; }), 0, false)) +
      '<label class="label text-sm items-start whitespace-normal"><input type="checkbox" class="checkbox checkbox-sm mt-0.5" name="confirmo"> Entendi: as rotinas e a ponte do Brain 2 param, e daqui em diante este é o Brain. O Brain 2 continua intacto na pasta dele.</label>' +
      '<div class="flex flex-wrap gap-2"><a class="btn btn-ghost" data-ir="#/imp-relatorio">Voltar ao relatório</a><button class="btn btn-primary">Usar o Brain 3</button></div></form>';
  }
  function voltaBloco(c) {
    return '<form class="flex flex-col gap-2" data-acao="ex_imp_voltar"><p class="text-sm">Configurações › Instância › Voltar para o Brain 2. O Brain 2 roda na pasta intacta; o que você fez no Brain 3 fica no Brain 3, com exportação JSONL.</p>' +
      '<label class="label text-sm items-start whitespace-normal"><input type="checkbox" class="checkbox checkbox-sm mt-0.5" name="confirmo"> Entendi: o que fiz no Brain 3 depois da troca fica no Brain 3.</label>' +
      '<div class="flex flex-wrap gap-2"><button class="btn btn-sm" type="button" data-acao="ex_imp_exportar">Exportar JSONL</button><button class="btn btn-sm btn-warning btn-soft">Voltar para o Brain 2</button></div></form>';
  }
  function antesDaTroca(c) {
    var j = impDe(c);
    if (j.fase === "nada") return secao("Primeiro importe e confira", '<p class="text-sm">A troca só aparece depois de um relatório de conferência que bate.</p><div><a class="btn btn-primary btn-sm" data-ir="#/imp-origem">Ir para Origem e segredos</a></div>');
    if (j.fase === "lendo") return secao("A importação ainda está rodando", '<p class="text-sm">Quando o relatório ficar pronto e bater, a troca aparece aqui.</p><div><a class="btn btn-sm" data-ir="#/imp-relatorio">Ver o andamento</a></div>');
    if (j.fase === "voltou") return secao("Você voltou para o Brain 2", '<p class="text-sm">Ele roda na pasta intacta, com as rotinas e os registros dos agentes restaurados. O que você fez no Brain 3 ficou aqui, com exportação JSONL.</p><div class="flex flex-wrap gap-2"><button class="btn btn-sm" data-acao="ex_imp_exportar">Exportar JSONL</button><button class="btn btn-sm btn-primary" data-acao="ex_imp_de_novo">Conferir e trocar de novo</button></div>');
    return null;
  }
  function telaTroca(c, corpoFn, opts) {
    var sub = "A troca é um job ao vivo, com volta.", a = antesDaTroca(c);
    return paginaImp(c, "imp-troca", sub, a || corpoFn(c, impDe(c), passosTroca(c.estado)), opts || { largura: "max-w-3xl" });
  }

  Proto.tela("imp-troca", {
    titulo: "A troca (e a volta)",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d"],
    alternativas: {
      a: { nome: "Passos ao vivo", porque: "Os seis passos com ✓ aparecendo um a um, e embaixo, sempre visível, como voltar: você assiste sem medo.", render: function (c) {
        return telaTroca(c, function (c, j, P) {
          if (j.fase === "relatorio") return secao("Usar o Brain 3", confirmarTroca(c));
          var rodando = j.fase === "trocando";
          return '<div class="flex flex-col gap-4">' + secao(rodando ? "Trocando…" : "✓ Troca feita", passos(P, rodando ? j.passo : P.length, rodando) + (rodando ? '<div class="flex flex-wrap gap-2"><a class="btn btn-sm btn-ghost" data-ir="#/inicio">Ir para o Início enquanto isso</a>' + continuar() + "</div>" : "")) +
            secao("Voltar depois", rodando ? '<p class="text-sm text-muted">Disponível quando a troca terminar: Configurações › Instância › Voltar para o Brain 2.</p>' : voltaBloco(c)) + "</div>";
        });
      } },
      b: { nome: "Linha do tempo com registro", porque: "Cada passo com a hora e uma linha do que aconteceu, como um extrato: bom para conferir depois o que foi feito.", render: function (c) {
        return telaTroca(c, function (c, j, P) {
          var antes = j.fase === "relatorio", rodando = j.fase === "trocando", feito = antes ? 0 : rodando ? j.passo : P.length;
          return '<ul class="timeline timeline-vertical timeline-compact">' + P.map(function (p, k) {
            var ok = k < feito, pulado = p[2] === "skip" && ok;
            return "<li>" + (k ? "<hr" + (k <= feito ? ' class="bg-success"' : "") + ">" : "") + '<div class="timeline-middle"><span class="badge badge-sm ' + (pulado ? "badge-neutral" : ok ? "badge-success" : k === feito && rodando ? "badge-primary" : "badge-ghost") + '">' + (pulado ? "–" : ok ? "✓" : k + 1) + "</span></div>" +
              '<div class="timeline-end timeline-box mb-2"><p class="text-xs text-muted font-mono">' + (ok ? e(HORAS[k]) : k === feito && rodando ? "agora" : antes ? "a fazer" : "—") + '</p><p class="font-medium">' + e(p[0]) + (k === feito && rodando ? ' <span class="loading loading-dots loading-xs align-middle"></span>' : "") + "</p>" + (p[1] ? '<p class="text-xs text-muted">' + e(p[1]) + "</p>" : "") + "</div>" + (k < P.length - 1 ? "<hr" + (k < feito ? ' class="bg-success"' : "") + ">" : "") + "</li>";
          }).join("") + "</ul>" + (antes ? secao("Começar", confirmarTroca(c, true)) : rodando ? continuar() : secao("Voltar depois", voltaBloco(c)));
        });
      } },
      c: { nome: "Barra de progresso", porque: "Uma barra e o passo de agora em letra grande; a lista completa fica recolhida. Calmo para acompanhar de longe.", render: function (c) {
        return telaTroca(c, function (c, j, P) {
          if (j.fase === "relatorio") return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-3"><h2 class="text-xl font-semibold">Pronto para usar o Brain 3</h2><p class="text-sm">Backup, parar o Brain 2, re-registrar os agentes, renomear, reconstruir a memória e registrar: seis passos, cerca de 4 minutos.</p>' + confirmarTroca(c, true) + "</div></section>";
          var rodando = j.fase === "trocando", feito = rodando ? j.passo : P.length, atual = P[Math.min(feito, P.length - 1)];
          return '<section class="card bg-base-100 border border-base-300"><div class="card-body gap-3"><progress class="progress progress-primary w-full" value="' + feito + '" max="' + P.length + '"></progress>' +
            '<p class="text-xs text-muted">' + (rodando ? "passo " + (feito + 1) + " de " + P.length : "6 de 6") + '</p><p class="text-xl font-semibold">' + (rodando ? e(atual[0]) + "…" : "✓ Agora este é o Brain") + "</p>" + (rodando && atual[1] ? '<p class="text-sm text-muted">' + e(atual[1]) + "</p>" : "") +
            '<details class="collapse collapse-arrow border border-base-300"><summary class="collapse-title text-sm">Todos os passos</summary><div class="collapse-content">' + passos(P, feito, rodando) + "</div></details>" + (rodando ? continuar() : "") + "</div></section>" +
            (rodando ? "" : '<div class="mt-4">' + secao("Voltar depois", voltaBloco(c)) + "</div>");
        });
      } },
      d: { nome: "Antes, durante, depois", porque: "Três colunas: o que já foi garantido (backup), o que está mudando e como voltar. A volta nunca sai da vista.", render: function (c) {
        return telaTroca(c, function (c, j, P) {
          var rodando = j.fase === "trocando", feito = j.fase === "relatorio" ? 0 : rodando ? j.passo : P.length;
          var antes = passos(P.slice(0, 2), Math.min(feito, 2), rodando && feito < 2), durante = passos(P.slice(2).map(function (p) { return p; }), Math.max(0, feito - 2), rodando && feito >= 2);
          return '<div class="grid lg:grid-cols-3 gap-4">' + secao("Antes", '<p class="text-xs text-muted">o que garante a volta</p>' + antes) + secao("Durante", '<p class="text-xs text-muted">o que muda</p>' + durante + (rodando ? continuar() : "")) +
            secao("Depois", j.fase === "relatorio" ? confirmarTroca(c, true) : rodando ? '<p class="text-sm text-muted">A volta fica disponível quando a troca terminar.</p>' : voltaBloco(c)) + "</div>";
        }, { largura: "max-w-7xl" });
      } }
    }
  });
})();
