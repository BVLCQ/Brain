// O que cada botão faz, sobre os dados falsos. Ações comuns a várias telas; cada arquivo de tela pode registrar as
// suas com Proto.acao(...). As regras do produto valem aqui: o que o app recusa, o protótipo recusa com a mesma frase.
Proto.acao("aceitar", function (estado, d) {
  var i = estado.revisao.findIndex(function (x) { return x.id === d.id; }); if (i < 0) return {};
  var item = estado.revisao.splice(i, 1)[0];
  if (item.id === "FOCUS-0001" && estado.foco) estado.foco.situacao = "aprovado";
  if (item.id === "PROP-0002") { var t = estado.tarefas.find(function (x) { return x.id === "TASK-0002"; }); if (t) t.coluna = "a-fazer"; }
  if (item.id === "PROP-0001") { var b = estado.tarefas.find(function (x) { return x.id === "TASK-0003"; }); if (b) { b.prazo = 40; b.prazo_sugerido = true; } }
  estado.atividade.push({ hora: "agora", quem: "você", o_que: "Aceitou " + item.id, detalhe: item.efeito || item.titulo });
  return { aviso: item.id + " aceito · Desfazer em Atividade" };
});
Proto.acao("rejeitar", function (estado, d) {
  var i = estado.revisao.findIndex(function (x) { return x.id === d.id; }); if (i < 0) return {};
  var item = estado.revisao.splice(i, 1)[0];
  estado.atividade.push({ hora: "agora", quem: "você", o_que: "Rejeitou " + item.id, detalhe: item.titulo });
  return { aviso: item.id + " rejeitado" };
});
Proto.acao("responder", function (estado, d) {
  if (!d.resposta) return { aviso: "Escolha uma resposta", tipo: "erro" };
  var i = estado.revisao.findIndex(function (x) { return x.id === d.id; }); if (i >= 0) estado.revisao.splice(i, 1);
  estado.atividade.push({ hora: "agora", quem: "você", o_que: "Respondeu " + d.id, detalhe: d.resposta });
  return { aviso: "Resposta registrada; o agente aplica", ir: d.voltar || null };
});
Proto.acao("concluir_tarefa", function (estado, d) {
  var t = estado.tarefas.find(function (x) { return x.id === d.id; }); if (!t) return {};
  if (t.coluna === "bloqueada") return { aviso: "Esta tarefa está bloqueada por " + (t.bloqueada_por || []).join(", ") + ". Destrave antes de concluir.", tipo: "erro" };
  t.coluna = "feita"; t.fechada = 0;
  estado.atividade.push({ hora: "agora", quem: "você", o_que: "Concluiu " + t.id, detalhe: t.titulo });
  return { aviso: t.id + " feita · Desfazer em Atividade" };
});
Proto.acao("desfazer_sozinho", function (estado, d) {
  var a = estado.sozinho.find(function (x) { return x.id === d.id; }); if (a) a.desfeito = true;
  estado.atividade.push({ hora: "agora", quem: "você", o_que: "Desfez: " + (a ? a.o_que : d.id), detalhe: "voltou ao estado anterior" });
  return { aviso: "Desfeito" };
});
Proto.acao("criar_tarefa", function (estado, d) {
  if (!d.titulo || !d.titulo.trim()) return { aviso: "Dê um título à tarefa", tipo: "erro" };
  var n = 13 + estado.tarefas.length, id = "TASK-" + String(n).padStart(4, "0");
  estado.tarefas.unshift({ id: id, titulo: d.titulo.trim(), lista: "minhas", coluna: "a-fazer", prazo: d.prazo ? Number(d.prazo) : null, esforco: 30, prioridade: "normal", projeto: d.projeto || null, prov: "declarado", fonte: "você" });
  estado.atividade.push({ hora: "agora", quem: "você", o_que: "Criou " + id, detalhe: d.titulo.trim() });
  return { aviso: id + " criada", ir: "#/tarefa/" + id };
});
