// Configurações › Limites dos agentes (prefixo lim; Q-37, resposta do dono de 2026-12-28: "Toggle para tudo que ele
// precisa, uma sessão exclusiva com todas as opções. Me dê 5 opções no protótipo").
// Quando o dono diz sim numa conversa, o agente traz esse sim para o Brain com as palavras dele (D-06, D-07). Aqui ele
// escolhe quais atos um agente pode trazer (ADR-0003, Consequences, item 4). Desligado: o agente ouve não.
// Regras: D-04 e D-10 (o Auto-sync nunca traz um sim), D-11 (sozinho, o agente nunca muda o que o dono decidiu), J e
// spec/06 (porta: um sim por envio, no conteúdo exato, com a chave ligada ou não), E-01/E-02, E-11 (Desfazer), L-07.
//
// ATOS é o catálogo de comandos lido na língua do dono. `cat` diz de quais comandos cada chave cuida (nunca aparece na
// tela): todo owner_act, autonomous e door de test/snapshots/command_catalog.json e dos engine.rb das extensões está
// numa chave ou em SO_VOCE. Um comando seguido de ":dele" é um fato que o agente faz sozinho, menos sobre o que o dono
// decidiu (owner_word): só essa parte precisa do sim. `c` é o que acontece se o sim for engano; dela sai o começo.
(function () {
  "use strict";
  var e = Proto.esc, TELA = "cfg-limites";

  var CLASSES = [
    { id: "volta", t: "Conserta com um clique", d: "Fica dentro do Brain e mexe numa coisa por vez.", chip: "" },
    { id: "plano", t: "Muda os seus objetivos", d: "Cria, muda, fecha ou remove objetivos e projetos.", chip: "muda o plano" },
    { id: "muito", t: "Mexe em muita coisa de uma vez", d: "Um sim só vale para vários registros.", chip: "vale para muita coisa" },
    { id: "config", t: "Muda como o Brain trabalha ou se protege", d: "O que ele lê, quando roda e o que o protege.", chip: "muda o Brain" },
    { id: "naovolta", t: "Não volta, ou gasta", d: "Some de vez, ou usa a sua chave paga.", chip: "não volta" },
    { id: "fora", t: "Mexe fora do Brain", d: "Sua agenda, seu Drive e seus arquivos. Cada envio ainda pede um sim só dele.", chip: "fora do Brain" }];
  var GRUPOS = [
    { id: "tarefas", t: "Tarefas" }, { id: "revisao", t: "Revisão" }, { id: "decisoes", t: "Decisões" },
    { id: "objetivos", t: "Objetivos e projetos" }, { id: "portfolio", t: "Portfólio" }, { id: "documentos", t: "Documentos" },
    { id: "pessoas", t: "Pessoas" }, { id: "rotina", t: "Perfil e rotina" }, { id: "memoria", t: "Fontes e memória" },
    { id: "extensoes", t: "Extensões", nota: "O que uma extensão nova trouxer entra aqui desligado." },
    { id: "portas", t: "Portas", nota: "Agenda e Drive: ligada ou desligada, cada envio pede um sim só dele, com o conteúdo exato na sua frente." }];
  // id, grupo, classe, nome, "Ligado: …", "Desligado: …", comandos
  var ATOS = [
    ["t-concluir", "tarefas", "volta", "Concluir uma tarefa", "ele conclui quando você diz", "você conclui em Tarefas", "actions.close"],
    ["t-prazo", "tarefas", "volta", "Confirmar ou mudar um prazo", "a data que você disse fica firme", "você confirma na tarefa", "actions.confirm_due actions.update:dele actions.open:dele"],
    ["t-depois", "tarefas", "volta", "Deixar para Depois, ou trazer de volta", "ele move quando você diz", "você move em Tarefas", "actions.park actions.unpark"],
    ["t-descartar", "tarefas", "volta", "Descartar uma tarefa", "ele descarta quando você diz", "você descarta na tarefa", "actions.drop"],
    ["t-reabrir", "tarefas", "volta", "Reabrir uma tarefa", "ele reabre quando você diz", "você reabre na tarefa", "actions.reopen"],
    ["t-unir", "tarefas", "volta", "Unir duas tarefas repetidas", "ele une as duas que você apontou", "você une em Revisão", "actions.merge"],
    ["t-foco", "tarefas", "volta", "Mudar ou tirar um bloco do Foco", "ele ajusta o plano da semana", "você ajusta em Foco", "focus.move focus.take_out"],
    ["r-aceitar", "revisao", "volta", "Aceitar uma proposta", "ele aceita a que você aprovou", "você aceita em Revisão", "proposals.accept"],
    ["r-rejeitar", "revisao", "volta", "Rejeitar uma proposta", "ele rejeita com o seu motivo", "você rejeita em Revisão", "proposals.reject"],
    ["r-responder", "revisao", "volta", "Responder uma pergunta dele", "vale a resposta que você deu na conversa", "você responde em Revisão", "questions.answer questions.retract_answer"],
    ["r-lote", "revisao", "muito", "Aceitar várias propostas de uma vez", "um sim seu aceita todas as que ele mostrou", "você aceita em Revisão", "review.accept_batch"],
    ["r-retomar", "revisao", "naovolta", "Responder e já mandar continuar", "ele volta a trabalhar na mesma hora", "você responde e retoma em Revisão", "questions.resume"],
    ["d-vigor", "decisoes", "volta", "Trocar uma decisão sua", "ele troca, e a antiga fica riscada", "você troca em Decisões", "decisions.supersede:dele decisions.add:dele"],
    ["d-voltar", "decisoes", "muito", "Voltar atrás no que você decidiu", "ele desfaz atos seus em qualquer tela", "você desfaz em Atividade", "events.undo:dele people.update:dele people.alias:dele docs.link:dele docs.unlink:dele deliveries.record:dele deliveries.revise:dele inbox.discard:dele inbox.archive:dele inbox.artifact_write:dele settings.area_update:dele actions.not_dup:dele actions.move:dele questions.drop:dele focus.plan:dele opportunities.add:dele opportunities.update:dele opportunities.rename:dele processes.add:dele processes.update:dele"],
    ["o-criar", "objetivos", "plano", "Criar um objetivo ou projeto", "ele cria o que você aprovou", "você cria em Planejamento", "plan.add_goal plan.add_project"],
    ["o-mudar", "objetivos", "plano", "Mudar um objetivo ou projeto", "ele muda título, situação ou dono", "você muda em Planejamento", "plan.revise_goal plan.revise_project"],
    ["o-fechar", "objetivos", "plano", "Fechar um objetivo ou projeto", "ele fecha quando você diz", "você fecha em Planejamento", "plan.close_goal plan.close_project"],
    ["o-remover", "objetivos", "plano", "Remover um objetivo ou projeto", "ele remove, com tudo o que há dentro", "você remove em Planejamento", "plan.remove_goal plan.remove_project"],
    ["o-progresso", "objetivos", "volta", "Dizer quanto já andou", "o seu número fica ao lado do calculado", "você diz em Planejamento", "plan.declare_progress plan.retract_progress"],
    ["o-entregavel", "objetivos", "volta", "Mudar um entregável que você marcou", "ele remarca quando você diz", "você marca em Planejamento", "plan.set_deliverable:dele plan.add_deliverable:dele plan.revise_deliverable:dele"],
    ["f-etapa", "portfolio", "volta", "Mudar a etapa de uma oportunidade", "ele move quando você diz", "você move em Portfólio", "opportunities.status:dele"],
    ["f-notas", "portfolio", "volta", "Confirmar as notas de uma oportunidade", "as notas que você disse ficam firmes", "você confirma na oportunidade", "opportunities.score:dele"],
    ["f-promover", "portfolio", "plano", "Levar uma oportunidade para o plano", "ela vira objetivo, projeto ou entregável", "você promove na oportunidade", "opportunities.promote"],
    ["f-processo", "portfolio", "volta", "Aposentar um processo, ou trazer de volta", "ele muda quando você diz", "você muda no processo", "processes.retire processes.reinstate"],
    ["i-copiar", "documentos", "volta", "Copiar arquivos do computador", "ele copia os que você indicou", "você solta em Documentos", "inbox.capture"],
    ["i-mover", "documentos", "fora", "Mover arquivos do computador", "o arquivo sai da pasta e vem para o Brain", "você move em Documentos", "inbox.move"],
    ["i-processar", "documentos", "volta", "Ler agora o que chegou", "ele lê a caixa de entrada na hora", "você pede em Documentos", "inbox.agent_run"],
    ["i-exportar", "documentos", "volta", "Exportar para a sua pasta", "o arquivo fica neste computador", "você exporta na página dele", "doors.export"],
    ["p-unir", "pessoas", "muito", "Unir duas pessoas", "tarefas, decisões e documentos vão juntos", "você une em Pessoas", "people.merge"],
    ["v-perfil", "rotina", "config", "Mudar o seu perfil", "ele muda como o Brain vê você", "você muda em Perfil", "settings.profile_update settings.profile_apply settings.profile_discard"],
    ["v-turnos", "rotina", "volta", "Mudar os seus turnos", "ele ajusta dias e horas", "você ajusta em Rotina", "settings.shift_add settings.shift_remove"],
    ["v-agora", "rotina", "volta", "Rodar o Auto-sync agora", "ele começa uma rodada", "você começa em Rotina", "settings.auto_sync_run"],
    ["v-horario", "rotina", "config", "Mudar quando o Auto-sync roda", "ele liga, desliga ou troca o horário", "você muda em Rotina", "settings.auto_sync_update settings.auto_sync_time_add settings.auto_sync_time_remove"],
    ["v-tema", "rotina", "volta", "Trocar o tema e as teclas", "ele troca quando você pede", "você troca em Aparência", "settings.theme_set settings.number_key_set settings.number_key_reset"],
    ["m-fontes", "memoria", "config", "Pôr, mudar ou tirar uma fonte", "ele muda o que o Brain lê", "você muda em Fontes", "settings.source_add settings.source_update settings.source_remove"],
    ["m-repos", "memoria", "config", "Seguir ou largar um repositório", "ele muda a lista", "você muda em Repositórios", "settings.repository_add settings.repository_remove"],
    ["m-nome", "memoria", "volta", "Renomear uma conversa com o Brain", "ele troca o título", "você troca na conversa", "memory.conversation_rename"],
    ["m-apagar", "memoria", "naovolta", "Apagar uma conversa com o Brain", "o texto some em segundos", "você apaga na conversa", "memory.conversation_delete"],
    ["m-cuidar", "memoria", "volta", "Sincronizar, testar ou reparar a memória", "ele cuida dela quando você pede", "você cuida em Memória", "memory.sync memory.slot_test memory.repair"],
    ["m-andamento", "memoria", "volta", "Parar ou repetir algo em andamento", "ele para, continua ou tenta de novo", "você usa os botões do andamento", "runs.cancel runs.resume runs.retry"],
    ["m-paginas", "memoria", "naovolta", "Reescrever os resumos da memória", "usa a sua chave paga e troca o texto", "você pede em Memória", "memory.models_refresh memory.models_sync"],
    ["m-chave", "memoria", "naovolta", "Trocar o serviço ou a chave da memória", "a chave antiga some de vez", "você troca em Memória", "memory.mode_set memory.provider_set settings.credential_set"],
    ["m-refazer", "memoria", "naovolta", "Refazer a memória do zero", "ele apaga tudo e manda de novo", "você refaz em Memória", "memory.rebuild"],
    ["m-servidor", "memoria", "naovolta", "Atualizar o programa da memória", "ele instala a versão nova", "você atualiza em Memória", "memory.update"],
    ["x-dev", "extensoes", "config", "Ligar o modo desenvolvedor", "extensões suas rodam sem as garantias", "você liga em Extensões", "settings.developer_mode_on"],
    ["s-agenda", "portas", "fora", "Pôr ou tirar blocos da sua agenda", "ele traz o seu sim, um envio por vez", "você aprova cada envio em Foco", "focus.apply focus.remove"],
    ["s-doc", "portas", "fora", "Enviar um documento ao Drive", "ele traz o seu sim, um envio por vez", "você aprova cada envio em Revisão", "doors.export_send"],
    ["s-pasta", "portas", "fora", "Criar ou desfazer uma pasta no Drive", "ele traz o seu sim, uma pasta por vez", "você aprova na oportunidade", "opportunity_drive.make opportunity_drive.remove"],
    ["s-desistir", "portas", "volta", "Desistir de um envio ao Drive", "ele tira da espera, e nada sai", "você desiste em Revisão", "doors.export_drop"],
    ["s-ligar", "portas", "config", "Ligar uma porta", "ele abre um caminho para fora", "você liga em Portas", "settings.door_on"],
    ["s-backup", "portas", "volta", "Fazer um backup agora", "ele faz uma cópia a mais", "você faz em Backup", "doors.backup"],
    ["s-sembackup", "portas", "config", "Desligar o backup da semana", "o Brain para de se copiar", "você desliga em Portas", "settings.door_off:dele"]
  ].map(function (l) { return { id: l[0], g: l[1], c: l[2], n: l[3], a: l[4], b: l[5], cat: l[6].split(" "), inicio: l[2] === "volta" }; });
  // Só dele, na tela: nenhum agente, nem com as palavras dele. Sem chave, porque uma chave aqui mentiria.
  var SO_VOCE = [
    ["Mexer nestes limites", "aqui", ""],
    ["Conectar, autorizar e desconectar um agente", "Agentes", "cfg-agentes"],
    ["Ligar, desligar, instalar e remover extensões", "Extensões", "ext-instaladas"],
    ["Escolher as pastas do computador e do Drive", "na página de cada uma", ""],
    ["Escolher onde, quando e quantos backups ficam", "Backup", "cfg-backup"],
    ["Voltar para uma cópia do backup", "Backup", "cfg-backup"],
    ["Atualizar ou desinstalar o Brain", "Atualização e Instância", "cfg-atualizacao"],
    ["Trazer tudo do Brain 2", "Instância", "cfg-instancia"],
    ["Testar as conexões e conferir a máquina", "Conexões", "cfg-conexoes"],
    ["Dizer quem é o dono", "na configuração guiada", ""]];
  var SEM_SIM = [
    ["Ler e procurar no Brain", ""], ["Abrir, mudar e mover tarefas", ""],
    ["Concluir uma tarefa com prova", "cartão em Concluído, PR mesclado ou reunião que aconteceu"],
    ["Registrar decisões, conquistas e entregáveis", ""], ["Guardar e resumir documentos", ""],
    ["Acrescentar pessoas e apelidos", ""], ["Registrar oportunidades e processos, e sugerir notas", ""],
    ["Montar o plano da semana no Foco", ""], ["Propor e perguntar a você", "a resposta é sempre sua"],
    ["Fechar uma porta", "menos a do backup; fechar é o lado seguro"]];

  // ---------- dados de exemplo: o que mudou do começo, o que ouviu não e o que foi trazido ----------
  Object.assign(window.DADOS_INICIAIS, {
    lim_mudou: [{ id: "t-descartar", on: false }, { id: "o-criar", on: true }],
    lim_excecoes: [{ id: "t-concluir", ag: "cursor", on: false }, { id: "o-criar", ag: "cursor", on: false }],
    lim_recusas: [
      { id: "n1", quando: "hoje 10:12", ato: "o-fechar", o_que: "fechar o objetivo “Parceria com produtores locais”", frase: "pode fechar esse objetivo", ir: "goal/GOAL-3" },
      { id: "n2", quando: "ontem 17:40", ato: "s-agenda", o_que: "pôr 3 blocos do Foco na sua agenda", frase: "ok, põe na agenda", ir: "foco" },
      { id: "n3", quando: "há 3 dias", ato: "t-descartar", o_que: "descartar “Revisar contrato de aluguel da galeria”", frase: "essa não precisa mais", ir: "tarefa/TASK-0012" }],
    lim_trazidos: [
      { id: "s1", quando: "hoje 09:31", ato: "t-concluir", o_que: "Concluiu “Agendar degustação com os produtores”", frase: "essa já fiz, pode fechar" },
      { id: "s2", quando: "ontem 16:02", ato: "r-responder", o_que: "Respondeu a pergunta sobre a bancada fria", frase: "a de dois metros" },
      { id: "s3", quando: "ontem 11:20", ato: "o-criar", o_que: "Criou o projeto “Fornada de sábado”", frase: "aprovo, cria o projeto" },
      { id: "s4", quando: "há 2 dias", ato: "t-prazo", o_que: "Deixou firme o prazo de “Pedir três orçamentos de exaustão”", frase: "sexta está bom" }],
    lim_novo_mudou: [], lim_novo_excecoes: [], lim_novo_recusas: [], lim_novo_trazidos: []
  });
  (window.LISTAS_ESVAZIAVEIS = window.LISTAS_ESVAZIAVEIS || []).push("lim_mudou", "lim_excecoes", "lim_recusas", "lim_trazidos");

  // ---------- estado ----------
  function novo(s) { return !!(s.sessao && s.sessao.pessoa_id === "primeira-vez"); }
  function k(s, lista) { return (novo(s) ? "lim_novo_" : "lim_") + lista; }
  function L(s, lista) { return s[k(s, lista)] || (s[k(s, lista)] = []); }
  function ato(id) { return ATOS.find(function (a) { return a.id === id; }); }
  function doGrupo(g) { return ATOS.filter(function (a) { return a.g === g; }); }
  function daClasse(c) { return ATOS.filter(function (a) { return a.c === c; }); }
  function excecao(s, id, ag) { return L(s, "excecoes").find(function (x) { return x.id === id && x.ag === ag; }); }
  function ligado(s, a, ag) {
    var x = ag ? excecao(s, a.id, ag) : null; if (x) return x.on;
    var m = L(s, "mudou").find(function (y) { return y.id === a.id; }); return m ? m.on : a.inicio;
  }
  function mudou(s, a) { return ligado(s, a) !== a.inicio; }
  function mudados(s) { return ATOS.filter(function (a) { return mudou(s, a); }); }
  function quantos(s, lista, ag) { return lista.filter(function (a) { return ligado(s, a, ag); }).length; }
  function por(s, a, on, ag) {
    if (ag) {
      s[k(s, "excecoes")] = L(s, "excecoes").filter(function (x) { return !(x.id === a.id && x.ag === ag); });
      if (on !== ligado(s, a)) L(s, "excecoes").push({ id: a.id, ag: ag, on: on });
      return;
    }
    s[k(s, "mudou")] = L(s, "mudou").filter(function (x) { return x.id !== a.id; });
    if (on !== a.inicio) L(s, "mudou").push({ id: a.id, on: on });
    s[k(s, "excecoes")] = L(s, "excecoes").filter(function (x) { return x.id !== a.id || x.on !== on; });
  }
  // Os agentes que o Brain encontrou neste computador (os de Agentes); um ainda não conectado já pode ter a regra dele.
  function agentes(s) { var r = novo(s) ? s.c1_novo : s.c1; return ((r || {}).agentes || []).filter(function (a) { return a.detectado; }); }
  function conectados(s) { return agentes(s).filter(function (a) { return a.estado === "conectado"; }); }
  function nomeAg(s, ag) { var a = agentes(s).find(function (x) { return x.id === ag; }); return a ? a.nome : ""; }
  function plural(n, um, varios) { return n + " " + (n === 1 ? um : varios); }

  // ---------- o que é só desta página: busca, abertos, filtros e o Desfazer ----------
  var UI = { busca: "", abertos: { "a:tarefas": true, "c:tarefas": true }, soMudadas: false, comAgentes: false, assunto: "", lado: "traz", ag: "" }, UNDO = null, RELOGIO = null, ANTES = "";
  function limpo(t) { return String(t).toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, ""); }
  function acha(texto) { return !UI.busca || limpo(UI.busca).split(/\s+/).every(function (p) { return limpo(texto).indexOf(p) >= 0; }); }
  function grupo(id) { return GRUPOS.find(function (g) { return g.id === id; }); }
  function visivel(s, a) { return acha([a.n, a.a, a.b, grupo(a.g).t].join(" ")) && (!UI.soMudadas || mudou(s, a)); }
  function lembrar(s, texto) {
    UNDO = { texto: texto, estado: s, onde: novo(s), mudou: Proto.copiar(L(s, "mudou")), excecoes: Proto.copiar(L(s, "excecoes")) };
    if (RELOGIO) clearTimeout(RELOGIO);
    RELOGIO = setTimeout(function () { UNDO = null; var t = document.getElementById("lim-recado"); if (t) t.remove(); }, 9000);
  }
  // O Desfazer vale para os dados em que foi feito: some com "Dados de exemplo", "Ver tudo vazio" e "Ver como".
  function podeDesfazer() { return !!UNDO && UNDO.estado === Proto.estado && UNDO.onde === novo(Proto.estado); }
  function anotar(s, o_que, detalhe) { (s.atividade = s.atividade || []).push({ hora: "agora", quem: "você", o_que: o_que, detalhe: detalhe }); }

  Proto.acao("lim_ato", function (s, d) {
    var a = ato(d.id); if (!a) return {};
    var ag = d.agente || null, on = !ligado(s, a, ag), quem = ag ? nomeAg(s, ag) : "";
    lembrar(s, (on ? "Ligada" : "Desligada") + (quem ? " para o " + quem : "") + ": " + a.n + "."); por(s, a, on, ag);
    anotar(s, (on ? "Ligou" : "Desligou") + " um limite dos agentes", a.n + (quem ? " · " + quem : ""));
    return {};
  });
  // Um grupo inteiro (assunto ou classe). Misto ou desligado: liga tudo; tudo ligado: desliga tudo.
  Proto.acao("lim_grupo", function (s, d) {
    var lista = d.tipo === "classe" ? daClasse(d.id) : doGrupo(d.id), ag = d.agente || null, on = quantos(s, lista, ag) < lista.length;
    var nome = (d.tipo === "classe" ? CLASSES : GRUPOS).find(function (x) { return x.id === d.id; }).t;
    lembrar(s, nome + ": " + plural(lista.length, "chave", "chaves") + (on ? " ligada" : " desligada") + (lista.length > 1 ? "s" : "") + (ag ? " para o " + nomeAg(s, ag) : "") + ".");
    lista.forEach(function (a) { por(s, a, on, ag); });
    anotar(s, (on ? "Ligou" : "Desligou") + " um grupo de limites dos agentes", nome);
    return {};
  });
  Proto.acao("lim_inicio", function (s, d) {
    if (d.agente) { lembrar(s, nomeAg(s, d.agente) + " segue a regra de todos."); s[k(s, "excecoes")] = L(s, "excecoes").filter(function (x) { return x.ag !== d.agente; }); return {}; }
    if (d.id) { var a = ato(d.id); lembrar(s, a.n + ": de volta ao começo, " + (a.inicio ? "ligada" : "desligada") + "."); por(s, a, a.inicio); return {}; }
    lembrar(s, "Tudo de volta ao começo."); s[k(s, "mudou")] = []; s[k(s, "excecoes")] = []; UI.soMudadas = false;
    anotar(s, "Voltou os limites dos agentes ao começo", "todas as chaves"); return {};
  });
  Proto.acao("lim_permitir", function (s, d) {
    var a = ato(d.id); if (!a || ligado(s, a)) return {};
    lembrar(s, "Permitido: " + a.n + ". Agora peça de novo ao agente."); por(s, a, true);
    anotar(s, "Permitiu que os agentes tragam", a.n); return {};
  });
  var NIVEIS = [
    { id: "nada", t: "Nada", d: "Nenhum sim chega por agente. Você faz tudo no Brain.", c: [] },
    { id: "dia", t: "O dia a dia", d: "Só o que você conserta com um clique. É como começa.", c: ["volta"] },
    { id: "plano", t: "O dia a dia e o plano", d: "Mais os objetivos e o que mexe em muita coisa.", c: ["volta", "plano", "muito"] },
    { id: "tudo", t: "Tudo", d: "Até o que não volta e o que mexe fora do Brain.", c: CLASSES.map(function (c) { return c.id; }) }];
  function nivel(s) { return NIVEIS.find(function (n) { return ATOS.every(function (a) { return ligado(s, a) === (n.c.indexOf(a.c) >= 0); }); }) || null; }
  Proto.acao("lim_nivel", function (s, d) {
    var n = NIVEIS.find(function (x) { return x.id === d.id; }), atual = nivel(s); if (!n || atual === n) return {};
    lembrar(s, "Agora: " + n.t + "."); ATOS.forEach(function (a) { por(s, a, n.c.indexOf(a.c) >= 0); });
    anotar(s, "Mudou os limites dos agentes", n.t); return {};
  });

  var Lim = (window.Limites = {
    ATOS: ATOS,
    // A linha desta seção na Visão geral e em Agentes.
    resumo: function (s) { var n = L(s, "recusas").filter(function (r) { return !ligado(s, ato(r.ato)); }).length; return quantos(s, ATOS) + " de " + ATOS.length + " ligadas" + (n ? " · " + plural(n, "pedido ouviu", "pedidos ouviram") + " não" : ""); },
    buscar: function (v) { UI.busca = v; Proto.render(); },
    limpar: function () { UI.busca = ""; UI.soMudadas = false; UI.assunto = ""; Proto.render(); var b = document.getElementById("lim-busca"); if (b) b.focus(); },
    abrir: function (chave) { UI.abertos[chave] = !UI.abertos[chave]; Proto.render(); },
    ver: function (campo, valor) { UI[campo] = valor; Proto.render(); },
    desfazer: function () {
      if (!podeDesfazer()) return;
      Proto.estado[k(Proto.estado, "mudou")] = UNDO.mudou; Proto.estado[k(Proto.estado, "excecoes")] = UNDO.excecoes;
      UNDO = null; Proto.salvar(); Proto.render(); Proto.aviso("Desfeito");
    }
  });

  // ---------- peças ----------
  var ICONES = {
    busca: "m21 21-5.197-5.197m0 0A7.5 7.5 0 1 0 5.196 5.196a7.5 7.5 0 0 0 10.607 10.607Z", seta: "m8.25 4.5 7.5 7.5-7.5 7.5", ok: "m4.5 12.75 6 6 9-13.5"
  };
  function icone(nome, classe) { return '<svg class="' + (classe || "size-4") + ' shrink-0" fill="none" viewBox="0 0 24 24" stroke-width="1.5" stroke="currentColor" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" d="' + ICONES[nome] + '"/></svg>'; }
  function cartao(corpo, extra, respiro) { return '<section class="card card-border border-base-300 bg-base-100 ' + (extra || "") + '"><div class="card-body gap-2 ' + (respiro || "p-4") + '">' + corpo + "</div></section>"; }
  function h2(t, direita) { return '<div class="flex flex-wrap items-center gap-2"><h2 class="text-lg font-semibold flex-1">' + e(t) + "</h2>" + (direita || "") + "</div>"; }
  function chip(a) { var c = CLASSES.find(function (x) { return x.id === a.c; }); return c.chip ? '<span class="badge badge-sm badge-soft badge-warning text-xs whitespace-nowrap">' + e(c.chip) + "</span>" : ""; }
  function chave(s, a, o) {
    o = o || {}; var on = ligado(s, a, o.ag), id = "lim-" + a.id + (o.suf || "");
    return '<input type="checkbox" role="switch" data-nav id="' + id + '" class="toggle toggle-sm toggle-primary shrink-0" data-acao="lim_ato" data-id="' + a.id + '"' + (o.ag ? ' data-agente="' + e(o.ag) + '"' : "") + (on ? " checked" : "") +
      ' aria-label="' + e(a.n + (o.ag ? ", " + nomeAg(s, o.ag) : "")) + '">';
  }
  function chaveGrupo(s, tipo, g, lista, o) {
    o = o || {}; var n = quantos(s, lista, o.ag), misto = n > 0 && n < lista.length;
    return '<label class="flex items-center justify-center min-h-8 min-w-10 cursor-pointer"><input type="checkbox" data-nav id="lim-g-' + g.id + (o.suf || "") + '" class="toggle toggle-sm toggle-primary shrink-0" data-acao="lim_grupo" data-tipo="' + tipo + '" data-id="' + g.id + '"' + (o.ag ? ' data-agente="' + e(o.ag) + '"' : "") +
      (n === lista.length ? " checked" : "") + (misto ? ' data-misto aria-checked="mixed"' : "") + ' aria-label="' + e(g.t + ", o grupo todo" + (o.ag ? ", " + nomeAg(s, o.ag) : "") + ": " + n + " de " + lista.length + " ligadas") + '"></label>';
  }
  // A frase da chave: as duas metades, com a que vale agora em tinta cheia.
  function frase(on, a) {
    return '<span class="' + (on ? "" : "text-muted") + '">Ligada: ' + e(a.a) + '.</span> <span class="' + (on ? "text-muted" : "") + '">Desligada: ' + e(a.b) + ".</span>";
  }
  function marcaMudou(s, a) {
    return mudou(s, a) ? '<span class="inline-flex items-center whitespace-nowrap"><span class="badge badge-sm badge-soft badge-primary text-xs">você mudou</span><button type="button" class="btn btn-ghost btn-xs text-xs" id="lim-v-' + a.id + '" data-acao="lim_inicio" data-id="' + a.id + '" aria-label="' + e("Voltar ao começo: " + a.n) + '">Voltar</button></span>' : "";
  }
  // Uma linha com a chave: o nome, a frase e, à direita, a chave.
  function linha(s, a, o) {
    o = o || {}; var on = ligado(s, a, o.ag);
    return '<li class="flex items-start gap-3 py-2 border-t border-line-soft first:border-t-0"><div class="flex-1 min-w-0"><div class="flex flex-wrap items-center gap-x-2 gap-y-1"><label class="font-medium cursor-pointer" for="lim-' + a.id + (o.suf || "") + '">' + e(a.n) + "</label>" + (o.semChip ? "" : chip(a)) + (o.ag ? "" : marcaMudou(s, a)) + (o.extra || "") + "</div>" +
      '<p class="text-sm">' + (o.curta ? '<span class="text-muted">' + e((on ? a.a : a.b).replace(/^./, function (c) { return c.toUpperCase(); })) + ".</span>" : frase(on, a)) + '</p></div><span class="flex items-center min-h-8">' + chave(s, a, o) + "</span></li>";
  }
  function vazioBusca() {
    return '<div class="card card-border border-base-300 bg-base-100"><div class="card-body p-4 items-start gap-2"><p>' + (UI.soMudadas && !UI.busca ? "Tudo está como no começo: nenhuma chave mudou." : "Nada com “" + e(UI.busca) + "”. Tente o nome da tela, como Tarefas ou Drive.") + '</p><button type="button" class="btn btn-sm text-sm" onclick="Limites.limpar()">Ver todas</button></div></div>';
  }
  function campoBusca(extra) {
    return '<label class="input input-sm w-full ' + (extra || "sm:w-72") + '">' + icone("busca") + '<input type="search" id="lim-busca" class="grow text-sm" placeholder="Procurar uma chave" aria-label="Procurar uma chave" aria-keyshortcuts="/" title="Procurar (/)" autocomplete="off" value="' + e(UI.busca) + '" oninput="Limites.buscar(this.value)"></label>';
  }
  function botaoInicio(s) {
    var n = mudados(s).length + (UI.comAgentes ? L(s, "excecoes").length : 0);
    return '<button type="button" class="btn btn-sm btn-ghost text-sm" id="lim-inicio" data-acao="lim_inicio" aria-keyshortcuts="r" title="Voltar ao começo (R)"' + (n ? "" : " disabled") + ">Voltar ao começo</button>";
  }
  function filtroMudadas(s) {
    var n = ATOS.filter(function (a) { return mudou(s, a) || (UI.comAgentes && L(s, "excecoes").some(function (x) { return x.id === a.id; })); }).length;
    return '<button type="button" id="lim-mudadas" class="btn btn-sm text-sm ' + (UI.soMudadas ? "btn-primary" : "border-base-300") + '" aria-pressed="' + UI.soMudadas + '" onclick="Limites.ver(\'soMudadas\',' + !UI.soMudadas + ')"' + (n || UI.soMudadas ? "" : " disabled") + ">Mudadas por você · " + n + "</button>";
  }
  function barra(s) {
    return '<div class="flex flex-wrap items-center gap-2">' + campoBusca() + filtroMudadas(s) + botaoInicio(s) + '<span class="text-sm text-muted sm:ml-auto" role="status">' + quantos(s, ATOS) + " de " + ATOS.length + " ligadas</span></div>";
  }
  function recusas(s) { return L(s, "recusas"); }
  function linhaRecusa(s, r, i) {
    var a = ato(r.ato), pode = ligado(s, a);
    return '<li class="flex flex-wrap items-center gap-x-3 gap-y-2 py-2 border-t border-line-soft first:border-t-0"><div class="flex-1 min-w-60"><p>Quis ' + e(r.o_que) + '</p><p class="text-sm text-muted">' + e(r.quando) + " · Claude Code · você disse “" + e(r.frase) + "”</p></div>" +
      '<div class="flex flex-wrap items-center gap-2">' + (pode ? '<span class="flex items-center gap-1 text-sm text-success">' + icone("ok") + "permitido: peça de novo</span>" :
        '<button type="button" class="btn btn-sm border-base-300 text-sm" data-nav id="lim-p-' + r.id + '" data-acao="lim_permitir" data-id="' + a.id + '"' + (i === 0 ? ' aria-keyshortcuts="p" title="Permitir (P)"' : "") + ' aria-label="' + e("Permitir: " + a.n) + '">Permitir</button>') +
      '<a class="btn btn-sm btn-ghost text-sm" href="#/' + e(r.ir) + '" data-ir="#/' + e(r.ir) + '">Fazer no Brain</a></div></li>';
  }
  function listaRecusas(s, max) {
    var pend = 0;
    return '<ul class="flex flex-col">' + recusas(s).slice(0, max || 99).map(function (r) { return linhaRecusa(s, r, ligado(s, ato(r.ato)) ? -1 : pend++); }).join("") + "</ul>";
  }
  function semRecusas() { return '<p class="text-sm text-muted">Nenhum pedido ouviu não. Quando um limite barrar o agente, ele aparece aqui, com Permitir.</p>'; }
  // As recusas numa faixa: fechada, a última que ainda espera, já com Permitir; aberta, todas.
  function faixaRecusas(s, chaveUI) {
    var l = recusas(s), n = l.filter(function (r) { return !ligado(s, ato(r.ato)); }).length, ab = UI.abertos[chaveUI];
    if (!l.length) return cartao(semRecusas(), "", "px-4 py-3");
    var ultima = l.find(function (r) { return !ligado(s, ato(r.ato)); }) || l[0];
    return cartao(cabeca(chaveUI, n ? plural(n, "pedido ouviu", "pedidos ouviram") + " não" : "Nada barrado agora", "últimos 7 dias" + (ab || l.length < 2 ? "" : " · abra para ver todos"), "") +
      '<div class="pl-6">' + (ab ? listaRecusas(s) : '<ul>' + linhaRecusa(s, ultima, 0) + "</ul>") + "</div>", "", "px-4 py-2");
  }
  // O cabeçalho de um bloco que abre e fecha. A chave do grupo fica fora do botão.
  function cabeca(chaveUI, titulo, sub, direita, forcado) {
    var ab = forcado || !!UI.abertos[chaveUI];
    return '<div class="flex items-center gap-2"><h2 class="flex-1 min-w-0"><button type="button" data-nav id="lim-ab-' + chaveUI.replace(":", "-") + '" class="flex items-center gap-2 w-full min-h-8 text-left cursor-pointer" aria-expanded="' + ab + '" onclick="Limites.abrir(\'' + chaveUI + '\')"><span class="transition-transform ' + (ab ? "rotate-90" : "") + '">' + icone("seta") + '</span><span class="min-w-0"><span class="font-semibold">' + e(titulo) + "</span>" +
      (sub ? '<span class="block sm:inline text-sm text-muted sm:ml-2">' + e(sub) + "</span>" : "") + "</span></button></h2>" + (direita || "") + "</div>";
  }
  function listaSoVoce() {
    return '<ul class="grid lg:grid-cols-2 gap-x-6">' + SO_VOCE.filter(function (x) { return acha(x[0] + " " + x[1]); }).map(function (x) {
      return '<li class="flex items-baseline gap-2 py-1.5 border-t border-line-soft"><span class="flex-1">' + e(x[0]) + "</span>" + (x[2] ? '<a class="link link-hover text-sm" href="#/' + e(x[2]) + '" data-ir="#/' + e(x[2]) + '">' + e(x[1]) + "</a>" : '<span class="text-sm text-muted">' + e(x[1]) + "</span>") + "</li>";
    }).join("") + "</ul>";
  }
  function listaSemSim() {
    return '<ul class="grid lg:grid-cols-2 gap-x-6">' + SEM_SIM.filter(function (x) { return acha(x[0] + " " + x[1]); }).map(function (x) {
      return '<li class="py-1.5 border-t border-line-soft">' + e(x[0]) + (x[1] ? '<span class="block text-sm text-muted">' + e(x[1]) + "</span>" : "") + "</li>";
    }).join("") + "</ul>";
  }
  var T_SO = "Só você, sempre", D_SO = "Nenhum agente faz isto, nem com o seu sim. Por isso não há chave.";
  var T_SEM = "Não precisa do seu sim", D_SEM = "Ele faz sozinho, diz de onde tirou e fica em Atividade. O que você já decidiu, sozinho ele não muda.";
  function achaSo() { return SO_VOCE.some(function (x) { return acha(x[0] + " " + x[1]); }); }
  function achaSem() { return SEM_SIM.some(function (x) { return acha(x[0] + " " + x[1]); }); }
  // Os dois blocos sem chave, que abrem; numa busca, só aparecem quando têm o que se procura.
  function fixos(chaveUI) {
    if (UI.soMudadas) return "";
    function bloco(nome, titulo, sub, lista, tem) {
      if (!tem) return ""; var id = chaveUI + nome, ab = UI.busca || UI.abertos[id];
      return cartao(cabeca(id, titulo, sub, "", !!UI.busca) + (ab ? '<div class="pl-6">' + lista + "</div>" : ""), "", "px-4 py-2");
    }
    return bloco("so", T_SO, D_SO, listaSoVoce(), achaSo()) + bloco("sem", T_SEM, D_SEM, listaSemSim(), achaSem());
  }
  function recado() {
    if (!podeDesfazer()) return "";
    return '<div id="lim-recado" class="toast toast-end toast-bottom z-50 max-w-full"><div role="status" class="alert shadow bg-base-100 border-base-300 flex items-center gap-3 sm:max-w-md whitespace-normal"><span class="text-sm">' + e(UNDO.texto) + '</span><button type="button" class="btn btn-sm border-base-300 text-sm" id="lim-desfazer" onclick="Limites.desfazer()" title="Desfazer (⌘Z)">Desfazer</button></div></div>';
  }
  function pagina(c, corpo, regra) {
    var s = c.estado, con = conectados(s);
    var aviso = con.length ? "" : '<div role="status" class="alert alert-info alert-soft"><span>Nenhum agente conectado ainda. O que você deixar aqui já vale para o primeiro.</span><a class="btn btn-sm text-sm" href="#/cfg-agentes" data-ir="#/cfg-agentes">Conectar um agente</a></div>';
    return B.cfg(c, TELA, B.cabecalho("Limites dos agentes", "Quando você diz sim numa conversa, o agente traz esse sim para o Brain. Aqui você escolhe o que ele pode trazer.") +
      '<p class="text-sm text-muted -mt-7">Desligada, ele ouve não e você faz no Brain. ' + (regra || "A regra é a mesma para todos os agentes.") + "</p>" + aviso + corpo + '<div class="h-16" aria-hidden="true"></div>' + recado());
  }

  // ---------- A: por assunto ----------
  function versaoA(c) {
    UI.comAgentes = false;
    var s = c.estado, blocos = GRUPOS.map(function (g) {
      var todos = doGrupo(g.id), vis = todos.filter(function (a) { return visivel(s, a); }); if (!vis.length) return "";
      var filtrando = !!UI.busca || UI.soMudadas, id = "a:" + g.id, ab = filtrando || UI.abertos[id];
      return '<div class="border-t border-base-300 first:border-t-0 px-4 py-2">' + cabeca(id, g.t, quantos(s, todos) + " de " + todos.length, chaveGrupo(s, "grupo", g, todos), filtrando) +
        (ab ? '<div class="pl-6 pb-2">' + (g.nota ? '<p class="text-sm text-muted">' + e(g.nota) + "</p>" : "") + "<ul>" + vis.map(function (a) { return linha(s, a); }).join("") + "</ul></div>" : "") + "</div>";
    }).join(""), fix = fixos("a:");
    return pagina(c, faixaRecusas(s, "a:recusas") + barra(s) + (blocos ? '<section class="card card-border border-base-300 bg-base-100" aria-label="As chaves, por assunto">' + blocos + "</section>" : fix ? "" : vazioBusca()) + fix);
  }

  // ---------- B: por risco, com um nível ----------
  function versaoB(c) {
    UI.comAgentes = false;
    var s = c.estado, n = nivel(s);
    var niveis = '<fieldset><legend class="font-semibold mb-2">Até onde vai o sim que ele traz</legend><div class="grid sm:grid-cols-2 xl:grid-cols-4 gap-2">' + NIVEIS.map(function (x) {
      var on = n === x;
      return '<label class="card card-border bg-base-100 cursor-pointer ' + (on ? "border-primary" : "border-base-300") + '"><span class="card-body p-3 gap-1"><span class="flex items-center gap-2 font-semibold"><input type="radio" data-nav name="lim-nivel" id="lim-n-' + x.id + '" class="radio radio-sm radio-primary" data-acao="lim_nivel" data-id="' + x.id + '"' + (on ? " checked" : "") + ">" + e(x.t) + '</span><span class="text-sm text-muted">' + e(x.d) + "</span></span></label>";
    }).join("") + "</div>" + (n ? "" : '<p class="text-sm mt-2">Do seu jeito: ' + plural(mudados(s).length, "chave diferente", "chaves diferentes") + " do começo.</p>") + "</fieldset>";
    var degraus = CLASSES.map(function (cl) {
      var todos = daClasse(cl.id), vis = todos.filter(function (a) { return visivel(s, a); }); if (!vis.length) return "";
      var filtrando = !!UI.busca || UI.soMudadas, id = "b:" + cl.id, ab = filtrando || UI.abertos[id];
      var corpo = !ab ? "" : '<div class="pl-6 grid xl:grid-cols-2 gap-x-8 gap-y-2">' + GRUPOS.map(function (g) {
        var l = vis.filter(function (a) { return a.g === g.id; }); if (!l.length) return "";
        return '<div><h3 class="text-xs uppercase tracking-wider text-muted pt-1">' + e(g.t) + "</h3><ul>" + l.map(function (a) { return linha(s, a, { semChip: true }); }).join("") + "</ul></div>";
      }).join("") + "</div>";
      return cartao(cabeca(id, cl.t, quantos(s, todos) + " de " + todos.length + " · " + cl.d, chaveGrupo(s, "classe", cl, todos), filtrando) + corpo, "", "px-4 py-2");
    }).join("");
    var fim = fixos("b:");
    return pagina(c, faixaRecusas(s, "b:recusas") + niveis + barra(s) + '<div class="flex flex-col gap-2">' + (degraus || (fim ? "" : vazioBusca())) + fim + "</div>");
  }

  // ---------- C: agente ao lado de agente ----------
  function versaoC(c) {
    UI.comAgentes = true;
    var s = c.estado, ags = agentes(s), cols = [{ id: "", nome: "Todos", sub: "a regra geral" }].concat(ags.map(function (a) { return { id: a.id, nome: a.nome, sub: a.estado === "conectado" ? "conectado" : "quando conectar" }; }));
    var sel = cols.find(function (x) { return x.id === UI.ag; }) || cols[0], filtrando = !!UI.busca || UI.soMudadas;
    function difere(a, ag) { return ag && excecao(s, a.id, ag); }
    function visC(a) { return acha([a.n, a.a, a.b, grupo(a.g).t].join(" ")) && (!UI.soMudadas || mudou(s, a) || ags.some(function (g) { return excecao(s, a.id, g.id); })); }
    var linhas = GRUPOS.map(function (g) {
      var todos = doGrupo(g.id), vis = todos.filter(visC); if (!vis.length) return "";
      var id = "c:" + g.id, ab = filtrando || UI.abertos[id];
      return '<tbody><tr class="bg-base-200"><th scope="rowgroup" class="font-normal text-base">' + cabeca(id, g.t, "", "", filtrando) + "</th>" + cols.map(function (x) {
        return '<td class="text-center"><div class="flex flex-col items-center">' + chaveGrupo(s, "grupo", g, todos, { ag: x.id, suf: "-" + (x.id || "todos") }) + '<span class="text-xs text-muted">' + quantos(s, todos, x.id) + " de " + todos.length + "</span></div></td>";
      }).join("") + "</tr>" + (ab ? vis.map(function (a) {
        return '<tr><th scope="row" class="font-normal pl-10"><span class="flex flex-wrap items-center gap-x-2 gap-y-1 text-base"><span class="font-medium">' + e(a.n) + "</span>" + chip(a) + '</span><span class="text-sm whitespace-normal">' + frase(ligado(s, a), a) + "</span></th>" + cols.map(function (x) {
          return '<td class="text-center"><label class="inline-flex flex-col items-center justify-center min-h-8 min-w-10 cursor-pointer">' + chave(s, a, { ag: x.id, suf: "-" + (x.id || "todos") }) + (difere(a, x.id) ? '<span class="text-xs text-primary font-semibold">diferente</span>' : "") + "</label></td>";
        }).join("") + "</tr>";
      }).join("") : "") + "</tbody>";
    }).join("");
    var iguais = '<tr><td class="text-sm text-muted">Um agente segue a regra de todos até você mudar a chave dele.</td>' + cols.map(function (x) {
      var n = x.id ? L(s, "excecoes").filter(function (y) { return y.ag === x.id; }).length : 0;
      return '<td class="text-center">' + (n ? '<button type="button" class="btn btn-ghost btn-xs text-xs" id="lim-i-' + x.id + '" data-acao="lim_inicio" data-agente="' + e(x.id) + '" title="Tirar ' + plural(n, "diferença", "diferenças") + '">Igualar a todos</button>' : "") + "</td>";
    }).join("") + "</tr>";
    var tabela = '<div class="hidden lg:block card card-border border-base-300 bg-base-100 overflow-hidden"><table class="table table-sm table-fixed"><thead><tr><th scope="col">O que ele pode trazer</th>' + cols.map(function (x) {
      return '<th scope="col" class="w-32 text-center"><span class="block text-sm font-semibold text-base-content">' + e(x.nome) + '</span><span class="block text-xs font-normal">' + e(x.sub) + "</span></th>";
    }).join("") + "</tr></thead>" + linhas + "<tfoot>" + iguais + "</tfoot></table></div>";
    // No celular, um agente por vez: as mesmas chaves, em lista.
    var nDif = sel.id ? L(s, "excecoes").filter(function (y) { return y.ag === sel.id; }).length : 0;
    var lista = '<div class="lg:hidden flex flex-col gap-3"><div class="join w-full" role="group" aria-label="De qual agente">' + cols.map(function (x) {
      return '<button type="button" id="lim-ag-' + (x.id || "todos") + '" class="join-item btn btn-sm text-sm flex-1 ' + (x === sel ? "btn-primary" : "border-base-300") + '" aria-pressed="' + (x === sel) + '" onclick="Limites.ver(\'ag\',\'' + e(x.id) + '\')">' + e(x.nome) + "</button>";
    }).join("") + '</div><p class="text-sm text-muted">' + (sel.id ? e(sel.nome) + ": " + e(sel.sub) + ". " + (nDif ? plural(nDif, "chave diferente", "chaves diferentes") + " da regra de todos." : "Segue a regra de todos.") : "A regra geral, para qualquer agente.") + (nDif ? ' <button type="button" class="link" data-acao="lim_inicio" data-agente="' + e(sel.id) + '">Igualar a todos</button>' : "") + "</p>" +
      '<section class="card card-border border-base-300 bg-base-100">' + GRUPOS.map(function (g) {
        var todos = doGrupo(g.id), vis = todos.filter(visC); if (!vis.length) return "";
        var id = "c:" + g.id, ab = filtrando || UI.abertos[id];
        return '<div class="border-t border-base-300 first:border-t-0 px-4 py-2">' + cabeca(id, g.t, quantos(s, todos, sel.id) + " de " + todos.length, chaveGrupo(s, "grupo", g, todos, { ag: sel.id, suf: "-cel" }), filtrando).replace('id="lim-ab-', 'id="lim-cel-') +
          (ab ? "<ul>" + vis.map(function (a) { return linha(s, a, { ag: sel.id, suf: "-cel", extra: difere(a, sel.id) ? '<span class="badge badge-sm badge-soft badge-primary text-xs">diferente</span>' : "" }); }).join("") + "</ul>" : "") + "</div>";
      }).join("") + "</section></div>";
    var fix = fixos("c:");
    return pagina(c, faixaRecusas(s, "c:recusas") + barra(s) + (linhas ? tabela + lista : fix ? "" : vazioBusca()) + fix, "Cada agente pode ter a regra dele.");
  }

  // ---------- D: dois lados ----------
  function versaoD(c) {
    UI.comAgentes = false;
    var s = c.estado, vis = ATOS.filter(function (a) { return visivel(s, a) && (!UI.assunto || a.g === UI.assunto); });
    var filtro = '<div class="hidden lg:flex flex-wrap gap-1" role="group" aria-label="Assunto">' + [{ id: "", t: "Tudo" }].concat(GRUPOS).map(function (g) {
      return '<button type="button" id="lim-as-' + (g.id || "tudo") + '" class="btn btn-xs text-xs ' + (UI.assunto === g.id ? "btn-primary" : "btn-ghost") + '" aria-pressed="' + (UI.assunto === g.id) + '" onclick="Limites.ver(\'assunto\',\'' + g.id + '\')">' + e(g.t) + "</button>";
    }).join("") + '</div><label class="lg:hidden flex items-center gap-2 text-sm">Assunto<select id="lim-assunto" class="select select-sm text-sm flex-1" onchange="Limites.ver(\'assunto\',this.value)">' + [{ id: "", t: "Tudo" }].concat(GRUPOS).map(function (g) { return '<option value="' + g.id + '"' + (UI.assunto === g.id ? " selected" : "") + ">" + e(g.t) + "</option>"; }).join("") + "</select></label>";
    var gAssunto = UI.assunto ? grupo(UI.assunto) : null;
    var massa = gAssunto ? '<div class="flex items-center gap-2 text-sm"><span>' + e(gAssunto.t) + ", o grupo todo</span>" + chaveGrupo(s, "grupo", gAssunto, doGrupo(gAssunto.id)) + "</div>" + (gAssunto.nota ? '<p class="text-sm text-muted">' + e(gAssunto.nota) + "</p>" : "") : "";
    function lado(on) {
      var l = vis.filter(function (a) { return ligado(s, a) === on; });
      return GRUPOS.map(function (g) {
        var x = l.filter(function (a) { return a.g === g.id; }); if (!x.length) return "";
        return '<div><h3 class="text-xs uppercase tracking-wider text-muted">' + e(g.t) + "</h3><ul>" + x.map(function (a) { return linha(s, a, { curta: true }); }).join("") + "</ul></div>";
      }).join("") || '<p class="text-sm text-muted">' + (UI.busca || UI.assunto || UI.soMudadas ? "Nada deste lado com este filtro." : on ? "Nada. Ligue uma chave do outro lado e ela vem para cá." : "Nada. Desligue uma chave do outro lado e ela vem para cá.") + "</p>";
    }
    var nOn = vis.filter(function (a) { return ligado(s, a); }).length, nOff = vis.length - nOn;
    function rodape(id, t, d, lista, tem) { return tem && !UI.assunto && !UI.soMudadas ? '<div class="border-t border-base-300 pt-2">' + cabeca(id, t, "", "", !!UI.busca) + (UI.busca || UI.abertos[id] ? '<p class="text-sm text-muted">' + e(d) + "</p>" + lista.replace("lg:grid-cols-2 ", "") : "") + "</div>" : ""; }
    var cel = '<div class="join w-full lg:hidden" role="group" aria-label="Qual lado">' + [["traz", "O agente traz · " + nOn], ["voce", "Só você · " + nOff]].map(function (x) {
      return '<button type="button" id="lim-l-' + x[0] + '" class="join-item btn btn-sm text-sm flex-1 ' + (UI.lado === x[0] ? "btn-primary" : "border-base-300") + '" aria-pressed="' + (UI.lado === x[0]) + '" onclick="Limites.ver(\'lado\',\'' + x[0] + '\')">' + x[1] + "</button>";
    }).join("") + "</div>";
    var colunas = '<div class="grid lg:grid-cols-2 gap-4 items-start">' +
      cartao(h2("O agente traz", '<span class="badge badge-soft badge-primary text-xs">' + nOn + "</span>") + lado(true) + rodape("d:sem", T_SEM, D_SEM, listaSemSim(), achaSem()), UI.lado === "traz" ? "" : "hidden lg:flex") +
      cartao(h2("Só você, no Brain", '<span class="badge badge-ghost text-xs">' + nOff + "</span>") + lado(false) + rodape("d:so", T_SO, D_SO, listaSoVoce(), achaSo()), UI.lado === "voce" ? "" : "hidden lg:flex") + "</div>";
    return pagina(c, faixaRecusas(s, "d:recusas") + barra(s) + filtro + massa + cel + colunas);
  }

  // ---------- E: pelo que aconteceu ----------
  function versaoE(c) {
    UI.comAgentes = false;
    var s = c.estado, tr = L(s, "trazidos"), mu = mudados(s), nada = !tr.length && !recusas(s).length;
    var naos = cartao(h2("Ouviu não", '<span class="text-sm text-muted">últimos 7 dias</span>') + (recusas(s).length ? listaRecusas(s) : semRecusas()));
    var sins = cartao(h2("Trouxe o seu sim", '<span class="text-sm text-muted">últimos 7 dias</span>') + (tr.length ? '<ul class="flex flex-col">' + tr.map(function (t) {
      var a = ato(t.ato), on = ligado(s, a);
      return '<li class="flex items-start gap-3 py-2 border-t border-line-soft first:border-t-0"><div class="flex-1 min-w-0"><p>' + e(t.o_que) + '</p><p class="text-sm text-muted">' + e(t.quando) + " · você disse “" + e(t.frase) + '”</p></div><label class="flex items-center gap-2 min-h-8 text-sm cursor-pointer whitespace-nowrap"><span class="hidden sm:inline text-muted">' + (on ? "pode trazer" : "não traz mais") + "</span>" + chave(s, a, { suf: "-" + t.id }) + "</label></li>";
    }).join("") + "</ul>" : '<p class="text-sm text-muted">Nenhum ainda. Diga sim numa conversa e o que foi feito aparece aqui, com as suas palavras.</p>'));
    var difs = cartao(h2("Você mudou do começo", botaoInicio(s)) + (mu.length ? "<ul>" + mu.map(function (a) { return linha(s, a, { suf: "-m" }); }).join("") + "</ul>" : '<p class="text-sm text-muted">Nada. Tudo está como no começo: o que você conserta com um clique está ligado, o resto não.</p>'));
    var procurar = UI.busca ? ATOS.filter(function (a) { return acha([a.n, a.a, a.b, grupo(a.g).t].join(" ")); }) : [];
    var todas = cartao(h2("Todas as chaves", '<span class="text-sm text-muted" role="status">' + quantos(s, ATOS) + " de " + ATOS.length + " ligadas</span>") + campoBusca("sm:max-w-md") +
      (UI.busca ? (procurar.length ? "<ul>" + procurar.map(function (a) { return linha(s, a, { suf: "-t" }); }).join("") + "</ul>" : achaSo() || achaSem() ? "" : '<p class="text-sm text-muted">Nada com “' + e(UI.busca) + "”. Tente o nome da tela, como Tarefas ou Drive.</p>") :
        '<div class="grid lg:grid-cols-2 gap-x-8">' + GRUPOS.map(function (g) {
          var l = doGrupo(g.id), id = "e:" + g.id;
          return '<div class="py-1 border-t border-line-soft ' + (UI.abertos[id] ? "lg:col-span-2" : "") + '">' + cabeca(id, g.t, quantos(s, l) + " de " + l.length, chaveGrupo(s, "grupo", g, l)) + (UI.abertos[id] ? '<div class="pl-6">' + (g.nota ? '<p class="text-sm text-muted">' + e(g.nota) + "</p>" : "") + "<ul>" + l.map(function (a) { return linha(s, a, { suf: "-t" }); }).join("") + "</ul></div>" : "") + "</div>";
        }).join("") + "</div>"));
    UI.soMudadas = false;
    return pagina(c, (nada ? todas + naos + sins : naos + '<div class="grid xl:grid-cols-2 gap-4 items-start">' + sins + difs + "</div>" + todas) + fixos("e:"));
  }

  Proto.tela(TELA, {
    titulo: "Configurações · Limites dos agentes",
    recomendada: "a",
    rodada_atual: ["a", "b", "c", "d", "e"],
    alternativas: {
      a: { nome: "Por assunto", porque: "Melhor para: achar qualquer chave pelo nome das telas que você já usa; cada assunto abre, fecha e liga ou desliga inteiro. Custa: um clique para abrir cada assunto. Uma regra para todos os agentes.", render: versaoA },
      b: { nome: "Pelo risco, com um nível", porque: "Melhor para: resolver tudo com uma escolha só e ver o que acontece se um sim for engano. Custa: tarefas e objetivos ficam espalhados pelos riscos. Uma regra para todos os agentes.", render: versaoB },
      c: { nome: "Agente ao lado de agente", porque: "Melhor para: confiar mais num agente do que em outro, chave por chave. Custa: três vezes mais chaves na tela, e no celular um agente por vez. Cada agente pode ter a sua regra.", render: versaoC },
      d: { nome: "Dois lados", porque: "Melhor para: ver de uma vez o que ele traz e o que é só seu; ao mexer na chave, a linha muda de lado. Custa: a página mais comprida, e a linha sai de onde estava. Uma regra para todos os agentes.", render: versaoD },
      e: { nome: "Pelo que aconteceu", porque: "Melhor para: ajustar com o uso, a partir do que ele trouxe e do que ouviu não. Custa: a lista inteira fica no fim, e no primeiro dia quase não há o que ver. Uma regra para todos os agentes.", render: versaoE }
    }
  });

  // ---------- a página depois de desenhada: estado misto, foco e rolagem ficam onde estavam ----------
  // No celular, a fileira das seções abre na desta página.
  function naAba() {
    var aba = document.querySelector("nav .tab-active"), fila = aba && aba.closest(".overflow-x-auto");
    if (fila) fila.scrollLeft = aba.offsetLeft - (fila.clientWidth - aba.offsetWidth) / 2;
  }
  var desenhar = Proto.render;
  Proto.render = function () {
    var r = Proto.rota(), aqui = r.tela === TELA, agora = aqui ? TELA + Proto.alternativaDe(Proto.telas[TELA], r.query) : "";
    var foco = document.activeElement, id = foco && foco.id, corte = id === "lim-busca" ? foco.selectionStart : null, y = window.scrollY;
    desenhar.apply(Proto, arguments);
    if (aqui) {
      document.querySelectorAll("[data-misto]").forEach(function (x) { x.indeterminate = true; });
      naAba(); if (!ANTES) setTimeout(naAba, 500);   // na primeira vez, o estilo ainda está chegando
      if (agora === ANTES) {
        window.scrollTo(0, y);
        var el = id && document.getElementById(id);
        if (el && !el.disabled && el.offsetParent) { el.focus({ preventScroll: true }); if (corte != null) el.setSelectionRange(corte, corte); }
        else if (/^lim-/.test(id || "")) { var d = document.getElementById("lim-desfazer"); if (d) d.focus({ preventScroll: true }); }
      }
    }
    ANTES = agora;
  };
  // Teclas: j e k (ou as setas, dentro da lista) andam pelas chaves, Espaço liga e desliga, / procura, r volta ao
  // começo, p permite a primeira recusa, ⌘Z desfaz. Cada uma aperta um controle que está na tela (E-02).
  document.addEventListener("keydown", function (ev) {
    if (Proto.rota().tela !== TELA || ev.isComposing || document.querySelector("dialog[open]")) return;
    var alvo = ev.target, texto = /^(TEXTAREA|SELECT)$/.test(alvo.tagName) || (alvo.tagName === "INPUT" && !/^(checkbox|radio)$/.test(alvo.type));
    if (texto) { if (ev.key === "Escape" && alvo.id === "lim-busca" && UI.busca) { ev.preventDefault(); Lim.buscar(""); } return; }
    if ((ev.metaKey || ev.ctrlKey) && ev.key.toLowerCase() === "z" && !ev.shiftKey) { if (podeDesfazer()) { ev.preventDefault(); Lim.desfazer(); } return; }
    if (ev.metaKey || ev.ctrlKey || ev.altKey) return;
    var naLista = alvo.hasAttribute && alvo.hasAttribute("data-nav") && alvo.type !== "radio";
    var passo = ev.key === "j" || (naLista && ev.key === "ArrowDown") ? 1 : ev.key === "k" || (naLista && ev.key === "ArrowUp") ? -1 : 0;
    if (passo) {
      var l = Array.prototype.filter.call(document.querySelectorAll("[data-nav]"), function (x) { return x.offsetParent; }), i = l.indexOf(alvo);
      if (!l.length) return;
      ev.preventDefault(); var p = l[i < 0 ? 0 : Math.max(0, Math.min(l.length - 1, i + passo))]; p.focus(); p.scrollIntoView({ block: "nearest" }); return;
    }
    if (ev.key === "/") { var b = document.getElementById("lim-busca"); if (b) { ev.preventDefault(); b.focus(); } return; }
    var botao = ev.key === "r" ? document.getElementById("lim-inicio") : ev.key === "p" ? document.querySelector('[aria-keyshortcuts="p"]') : null;
    if (botao && !botao.disabled) { ev.preventDefault(); botao.click(); }
  });
})();
