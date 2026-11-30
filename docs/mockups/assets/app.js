/* Brain v3 mockups — shared view core.
   Each direction page (a-cockpit, b-fila, c-fronteira, d-mapa) calls BV3.mount("A"|"B"|"C"|"D").
   Directions differ only in the home page's information architecture and in where the review queue lives;
   every other screen is the same view function. Rendering is synchronous at parse time on purpose:
   headless screenshots run no timers. Demo data: assets/data.js (100% fictional). */
(function () {
  "use strict";
  const M = window.DEMO;
  const qs = new URLSearchParams(location.search);
  const esc = s => String(s == null ? "" : s).replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;", "'": "&#39;" }[c]));
  const byId = arr => Object.fromEntries(arr.map(x => [x.id, x]));
  const PE = byId(M.people), A = byId(M.actions), D = byId(M.decisions), G = byId(M.goals), P = byId(M.projects), OPP = byId(M.opps);
  const DL = {}; M.projects.forEach(p => p.deliverables.forEach(d => { DL[d.id] = Object.assign({ project: p.id }, d); }));
  const TG = {}, TP = {}; M.team.tree.forEach(g => { TG[g.id] = g; g.projects.forEach(p => { TP[p.id] = Object.assign({ goal: g.id }, p); }); });
  const IN = byId(M.inbox);
  const pname = id => (PE[id] ? PE[id].name : id);

  /* ---------- theme ---------- */
  const theme = qs.get("theme") || (function () { try { return localStorage.getItem("mock-theme"); } catch (e) { return null; } })() || "light";
  document.documentElement.setAttribute("data-theme", theme === "dark" ? "dark" : "light");

  /* ---------- small helpers ---------- */
  function titleOf(id) {
    const x = A[id] || D[id] || G[id] || P[id] || DL[id] || TP[id] || TG[id] || OPP[id] || IN[id] || M.wins.find(w => w.id === id);
    return x ? x.title : "";
  }
  const idc = id => `<a class="idchip" href="#" title="${esc(titleOf(id))}">${esc(id)}</a>`;
  const tag = (id, extra) => `<span class="tag" title="${esc(titleOf(id))}"><b>${esc(id)}</b><span>${esc(titleOf(id))}</span></span>${extra ? ` <em>${esc(extra)}</em>` : ""}`;
  const chip = (cls, t, title) => `<span class="chip ${cls || ""}"${title ? ` title="${esc(title)}"` : ""}>${esc(t)}</span>`;
  const scope = (s, ref, short) => s === "shared" ? `<span class="scope shared" title="compartilhado com o time${ref ? " · " + esc(ref) : ""}">◐ ${short && ref ? esc(ref) : "compartilhado" + (ref ? " · " + esc(ref) : "")}</span>`
    : s === "team" ? `<span class="scope team" title="do time, espelhado aqui só para leitura">● do time</span>` : "";
  const prov = p => `<span class="prov">[${esc(p)}]</span>`;
  const ring = pct => `<div class="ring" style="--p:${pct}"><i>${pct}</i></div>`;
  const bar = pct => `<div class="bar"><i style="width:${pct}%"></i></div>`;
  const health = h => h === "em-risco" ? chip("risk", "em risco") : h === "atrasado" ? chip("risk", "atrasado") : chip("ok", "em dia");
  const dur = m => !m ? "" : m < 60 ? `${m}min` : (m % 60 ? `${Math.floor(m / 60)}h${String(m % 60).padStart(2, "0")}` : `${m / 60}h`);
  const rel = n => n < 0 ? `${-n}d atrasada` : n === 0 ? "hoje" : `em ${n}d`;
  const dias = n => n === 1 ? "1 dia" : `${n} dias`;
  const bizDay = n => { let d = 0, k = 0; while (k < n) { d++; const wd = M.D(d).getDay(); if (wd !== 0 && wd !== 6) k++; } return d; };
  const btn = (label, cls, href) => href ? `<a class="btn ${cls || ""}" href="${href}">${label}</a>` : `<button class="btn ${cls || ""}" type="button">${label}</button>`;
  const kb = (k, label, cls) => `<span class="k ${cls || ""}"><kbd>${esc(k)}</kbd>${esc(label)}</span>`;
  const sec = (t, n, link) => `<div class="sec">${esc(t)}${n != null ? ` <span class="count">${n}</span>` : ""}${link || ""}</div>`;
  function dueTxt(a) {
    if (a.closed != null) return `<span class="muted">✓ feita ${M.short(M.D(a.closed))}</span>`;
    if (a.due == null) return `<span class="muted">sem prazo</span>`;
    const d = M.fmt(M.D(a.due));
    if (a.parked) return `<span class="muted" title="adiada de propósito — não conta como atrasada">${d} · depois</span>`;
    if (a.dueSuggested) return `<span class="chip dsug" title="${esc(a.dueReason || "prazo sugerido pelo agente")}">${d} · sugerido</span>`;
    const cls = a.due < 0 ? "late" : a.due <= 7 ? "soon" : "";
    return `<span class="${cls}">${a.due < 0 ? "⚠ " : ""}${d} · ${rel(a.due)}</span>`;
  }
  const projScope = pid => (P[pid] ? P[pid].scope : "private");

  /* ---------- derived numbers (the app computes these; the mock derives them from the demo) ---------- */
  const mineOpen = M.actions.filter(a => a.list === "mine" && a.closed == null);
  const lateMine = mineOpen.filter(a => a.due != null && a.due < 0 && !a.parked);
  const waiting = M.actions.filter(a => a.list === "waiting");
  const watching = M.actions.filter(a => a.list === "watching");
  const lateWaiting = waiting.filter(a => a.due != null && a.due < 0);

  /* ---------- review item: one anatomy for every kind ---------- */
  const KIND_LABEL = { proposta: "proposta", mensagem: "mensagem", foco: "plano de foco", pergunta: "pergunta", quarentena: "time · quarentena" };
  function reviewItem(it, o) {
    o = o || {};
    const full = o.full || it.kind !== "mensagem";
    const text = full ? esc(it.text) : esc(it.text.slice(0, 96)) + (it.text.length > 96 ? "…" : "");
    let why = "";
    if (it.kind === "mensagem") why = `para <b>${esc(it.to)}</b> pelo Slack · ${esc(it.why)} · ${tag(it.ref)}`;
    else if (it.kind === "quarentena") why = `${chip("warn", "faixa C")} ${esc(it.reason)} · ${tag(it.project)} · expira em ${it.expires} dias sem subir`;
    else if (it.kind === "foco") why = `${esc(it.door)} · só horários livres · eventos marcados`;
    else if (it.kind === "pergunta") why = `o agente precisa de você para seguir · ${esc(it.qkind)}`;
    else if (it.fromTeam) why = `${scope("team")} veio do time`;
    else why = `o agente encontrou isto`;
    const ev = it.evidence ? `<span>evidência: <a href="#">${esc(it.evidence)}</a> ${prov(it.prov || "doc")}</span>` : "";
    const eff = it.effect ? `<div class="effect">Se aceitar: ${esc(it.effect)}</div>` : "";
    let acts = "";
    if (it.kind === "proposta") acts = btn("Aceitar", "primary", `#revisao/${it.id}`) + btn("Rejeitar…") + btn("Abrir", "ghost");
    else if (it.kind === "mensagem") acts = btn("Revisar e aprovar", "primary", `#revisao/${it.id}`) + btn("Editar texto") + btn("Cancelar", "ghost");
    else if (it.kind === "foco") acts = btn("Ver a semana", "primary", "#foco") + btn("Aprovar plano", "", `#revisao/${it.id}`);
    else if (it.kind === "pergunta") acts = (it.options || []).map((x, i) => btn(esc(x), i === 0 ? "primary" : "")).join("") + btn("Responder e retomar o agente", "ghost");
    else if (it.kind === "quarentena") acts = btn("Ver texto exato e subir", "primary", `#revisao/${it.id}`) + btn("Descartar") + btn("Segurar", "ghost");
    if (o.compact) {
      return `<div class="ri"><header><span class="kind ${it.kind}">${KIND_LABEL[it.kind]}</span><b>${esc(it.title)}</b><span class="age">${esc(it.id)}</span></header>
        <div class="why">${why}</div><div class="acts">${acts}</div></div>`;
    }
    return `<div class="ri ${o.big ? "big" : ""}"><header><span class="kind ${it.kind}">${KIND_LABEL[it.kind]}</span><b>${esc(it.title)}</b><span class="age">${idc(it.id)}</span></header>
      <div class="why">${why}</div>
      ${it.kind === "mensagem" && o.big ? `<div class="exact">${esc(it.text)}</div><div class="small"><span class="sha">texto #${esc(it.sha)}</span> <span class="muted">· aprovar envia exatamente isto</span></div>` : `<div class="txt">${text}</div>`}
      ${ev ? `<div class="why">${ev}</div>` : ""}${eff}<div class="acts">${acts}</div></div>`;
  }

  /* ---------- shared panels ---------- */
  function briefPanel(o) {
    o = o || {};
    const secs = M.brief.sections.slice(0, o.lim || 4).map(s => `<div><h4>${esc(s.h)}</h4><ul>${s.items.map(i => `<li>${tag(i[0])} <em>${esc(i[2] || i[1])}</em></li>`).join("")}</ul></div>`).join("");
    return `<section class="panel brief"><h2>Seu dia <span class="muted small">escrito pela rotina diária às 09:00</span><a href="#saude">⚠ 1 aviso de saúde</a></h2>
      <p class="lead">${esc(M.brief.summary)}</p>${o.leadOnly ? "" : `<div class="secs ${o.narrow ? "one" : ""}">${secs}</div>`}</section>`;
  }
  function kpi(label, n, cls, hint) { return `<button class="kpi ${cls || ""}" type="button" title="${esc(hint || "")}"><span>${esc(label)}</span><b>${n}</b></button>`; }
  function agendaRows() {
    const rows = [];
    mineOpen.forEach(a => { if (a.due != null && a.due <= 7 && !a.parked) rows.push({ due: a.due, html: `${idc(a.id)} ${esc(a.title)}`, who: "você" }); });
    waiting.forEach(a => { if (a.due != null && a.due <= 7) rows.push({ due: a.due, html: `${idc(a.id)} ${esc(a.title)}`, who: pname(a.owner) }); });
    Object.values(DL).forEach(d => { if (d.status !== "feito" && d.status !== "cancelado" && d.due != null && d.due <= 7) rows.push({ due: d.due, html: `${idc(d.id)} ${esc(d.title)}`, who: "entregável" }); });
    M.focus.blocks.forEach(b => rows.push({ due: bizDay(b.day), html: `<span class="chip info">foco</span> ${esc(titleOf(b.action))}`, who: "bloco proposto" }));
    rows.sort((x, y) => x.due - y.due);
    return rows;
  }
  function agendaPanel() {
    const rows = agendaRows();
    return `<section class="panel"><h2>Hoje e próximos 7 dias</h2><ul class="feed">${rows.map(r => `<li><span class="${r.due < 0 ? "late" : r.due <= 2 ? "soon" : "muted"}" style="width:92px;flex:none">${r.due < 0 ? "⚠ " : ""}${M.fmt(M.D(r.due))}</span><span style="min-width:0">${r.html} <span class="muted small">· ${esc(r.who)}</span></span></li>`).join("")}</ul></section>`;
  }
  function owePanel() {
    return `<section class="panel"><h2>Me devem <span class="count">${waiting.length}</span></h2><ul class="feed">${waiting.map(a => `<li><span style="min-width:0">${idc(a.id)} ${esc(a.title)} <span class="muted small">· ${esc(pname(a.owner))} · há ${a.age}d</span></span><span style="margin-left:auto;white-space:nowrap">${dueTxt(a)}</span></li>`).join("")}</ul>
      <div class="row mt">${btn("Cobrar Caio-demo", "tiny")}<span class="hint">rascunha a mensagem; nada sai sem o seu ok</span></div></section>`;
  }
  function goalCard(g) {
    const nextD = Object.values(DL).filter(d => P[d.project].goal === g.id && d.status !== "feito" && d.status !== "cancelado" && d.due != null).sort((a, b) => a.due - b.due)[0];
    return `<div class="panel goalcard">${ring(g.pct)}<div class="gbody"><div class="row">${idc(g.id)} ${scope(g.scope, g.teamRef, true)}</div><b>${esc(g.title)}</b>
      <div class="row small">${health(g.health)} <span class="muted">até ${M.short(M.D(g.horizon))}</span></div>
      <div class="small ${g.health === "em-risco" ? "late" : "muted"}">${g.health === "em-risco" ? "⚠ " + esc(g.reason) : nextD ? "próximo: " + esc(nextD.id) + " · " + M.short(M.D(nextD.due)) : esc(g.reason)}</div></div></div>`;
  }
  function teamMini() {
    const t = M.team;
    return `<section class="panel"><h2>${scope("team")} ${esc(t.name)}<a href="#time">fronteira →</a></h2>
      <div class="row small" style="margin-bottom:6px"><span class="band A">A</span> ${t.shared.length} subiram <span class="band B">B</span> ${t.window.length} na janela <span class="band C">C</span> 2 na quarentena</div>
      <ul class="feed">${t.feed.map(f => `<li><span class="muted small" style="width:52px;flex:none">${f.when === 0 ? "hoje" : -f.when + "d"}</span><span>${esc(f.text)} <span class="muted small">· ${esc(f.effect)}</span></span></li>`).join("")}</ul></section>`;
  }
  function winsPanel() {
    return `<section class="panel"><h2>Conquistas recentes</h2><ul class="feed">${M.wins.map(w => `<li>${idc(w.id)}<span>${esc(w.title)} <span class="muted small">· ${esc(w.result)}</span> ${scope(w.scope)}</span></li>`).join("")}</ul></section>`;
  }
  function phead(title, sub, actions) {
    return `<div class="phead"><div><h1>${title}</h1>${sub ? `<div class="sub">${sub}</div>` : ""}</div><div class="actions">${actions || ""}<a class="actdot" href="?${qsWith({ drawer: 1 })}${location.hash}" title="o que aconteceu, em português"><span class="dot"></span> atividade</a></div></div>`;
  }

  /* ---------- homes (the four directions) ---------- */
  const HOME = {};
  HOME.A = () => `
    ${phead("☀ " + M.fmt(M.today), `Você (demo) · ${mineOpen.length} ações abertas · a rotina diária rodou às 09:00`, btn("Nota rápida <kbd>n</kbd>") + btn("Atualizar tudo <kbd>u</kbd>"))}
    <div class="cols">
      <div class="stack">
        ${briefPanel()}
        <section class="panel attn"><h2>Precisa de você <span class="count">${M.inbox.length}</span><a href="#revisao">abrir revisão →</a></h2>
          ${M.inbox.slice(0, 4).map(it => reviewItem(it, { compact: true })).join("")}
          <p class="hint mt">+ ${M.inbox.length - 4} na revisão (2 fatos do time em quarentena, 1 pergunta)</p></section>
      </div>
      <div class="stack">
        <div class="headline">${kpi("Minhas abertas", mineOpen.length)}${kpi("Atrasadas", lateMine.length, lateMine.length ? "risk" : "ok")}${kpi("Me devem", waiting.length, lateWaiting.length ? "warn" : "", lateWaiting.length + " atrasada")}</div>
        ${agendaPanel()}
        ${teamMini()}
        ${winsPanel()}
      </div>
    </div>
    ${sec("Goals", null, `<a href="#planejamento">abrir planejamento →</a>`)}
    <div class="grid g3">${M.goals.map(goalCard).join("")}</div>`;
  HOME.B = () => {
    const now = ["MSG-0001", "ASK-0001", "PROP-0001", "PROP-0002"].map(id => IN[id]);
    const later = ["FOCUS-0001", "TEAM-C-01", "TEAM-C-02"].map(id => IN[id]);
    return `
    ${phead("Fila de hoje", "Tudo que espera uma decisão sua, num lugar só. O agente trabalha; você decide — e cada decisão fica registrada com o que você viu.", btn("Nota rápida <kbd>n</kbd>"))}
    <div class="cols">
      <div>
        ${sec("Decidir agora", now.length, `<span class="muted small" style="margin-left:auto;text-transform:none;letter-spacing:0;font-weight:400">ordem: o que trava outra coisa primeiro</span>`)}
        ${now.map(it => reviewItem(it, { big: true, full: true })).join("")}
        ${sec("Pode esperar", later.length)}
        ${later.map(it => reviewItem(it, {})).join("")}
        ${sec("Feito hoje", M.activity.length)}
        <section class="panel"><ul class="feed">${M.activity.map(a => `<li><span class="muted small" style="width:44px;flex:none">${esc(a.t)}</span><span><b>${esc(a.what)}</b> <span class="muted small">· ${esc(a.who)} · ${esc(a.detail)}</span></span></li>`).join("")}</ul></section>
      </div>
      <div class="stack">
        ${briefPanel({ lim: 2, narrow: true })}
        ${agendaPanel()}
        ${owePanel()}
      </div>
    </div>`;
  };
  HOME.C = () => {
    const t = M.team;
    const mineItems = M.inbox.filter(i => i.kind !== "quarentena" && !i.fromTeam);
    return `
    ${phead("Seu dia, dos dois lados", "À esquerda, o que é só seu e nunca sai desta máquina. À direita, o que é do time. No meio, a fronteira: o que atravessou hoje, o que vai atravessar e o que nunca atravessa.", btn("Nota rápida <kbd>n</kbd>"))}
    <div class="cols3">
      <section class="space mine"><header><h2>Meu cérebro</h2>${chip("", "só nesta máquina")}</header>
        <p class="lead">${esc(M.brief.summary)}</p>
        ${sec("Precisa de você", mineItems.length, `<a href="#revisao">revisão →</a>`)}
        ${mineItems.map(it => reviewItem(it, { compact: true })).join("")}
        ${sec("Próximos dias")}
        <ul class="feed">${agendaRows().slice(0, 6).map(r => `<li><span class="${r.due < 0 ? "late" : "muted"} small" style="width:74px;flex:none">${M.fmt(M.D(r.due))}</span><span class="small">${r.html}</span></li>`).join("")}</ul>
      </section>
      <section class="border"><h2>Fronteira</h2>
        <div class="lane"><h3><span class="band A">A</span> subiu hoje <span class="count">${t.shared.filter(s => s.when === 0).length}</span></h3>${t.shared.filter(s => s.when === 0).map(s => `<div class="it">${esc(s.text)}<div class="muted tiny">${esc(s.project)} · estado, sem LLM</div></div>`).join("")}</div>
        <div class="lane"><h3><span class="band B">B</span> vai subir <span class="count">${t.window.length}</span></h3>${t.window.map(s => `<div class="it">${esc(s.text)}<div class="muted tiny">${esc(s.closes)} · ${btn("segurar", "tiny")}</div></div>`).join("")}</div>
        <div class="lane"><h3><span class="band C">C</span> quarentena <span class="count">2</span></h3><div class="it">2 fatos precisam do seu ok no texto exato. ${btn("Revisar", "tiny primary", "#revisao/TEAM-C-01")}</div></div>
        <div class="lane x"><h3><span class="band X">X</span> nunca sai</h3>${t.never.map(n => `<div class="xrow"><span>${esc(n[0])}</span><b>${n[1]}</b></div>`).join("")}</div>
      </section>
      <section class="space team"><header><h2>${esc(t.name)}</h2>${chip("", t.server)}</header>
        ${t.tree.map(g => `<div class="small muted" style="margin:8px 0 4px">${esc(g.id)} · ${esc(g.title)}</div>${g.projects.map(p => `<div class="row" style="margin:6px 0">${ring(p.pct)}<div style="min-width:0"><b>${esc(p.id)}</b> ${esc(p.title)}<div class="tiny ${p.lastSignal >= 7 ? "late" : "muted"}">${p.lastSignal === 0 ? "sinal hoje" : "sem sinal há " + dias(p.lastSignal)} · ${p.linked ? "vinculado a " + esc(p.linked) : "não vinculado aqui"}</div></div></div>`).join("")}`).join("")}
        ${sec("O que veio do time")}
        <ul class="feed">${t.feed.map(f => `<li><span class="small">${esc(f.text)} <span class="muted">· ${esc(f.effect)}</span></span></li>`).join("")}</ul>
      </section>
    </div>`;
  };
  HOME.D = () => {
    const attachFor = pid => {
      const acts = M.actions.filter(a => a.project === pid && a.closed == null && a.list !== "watching");
      const revs = M.inbox.filter(i => (i.id === "PROP-0001" && pid === "PROJ-1") || (i.id === "PROP-0002" && pid === "PROJ-2") || (i.id === "MSG-0001" && pid === "PROJ-1"));
      const decs = M.decisions.filter(d => d.project === pid && d.status === "ativa" && d.date >= -6);
      return `<div class="attach">${revs.map(i => `<div class="mini"><span class="kind ${i.kind}">${KIND_LABEL[i.kind]}</span> ${esc(i.title)} ${btn("decidir", "tiny primary", "#revisao/" + i.id)}</div>`).join("")}
        ${acts.map(a => `<div class="mini">${idc(a.id)} ${esc(a.title)} <span class="muted">· ${a.list === "waiting" ? esc(pname(a.owner)) : "você"}</span> · ${dueTxt(a)}</div>`).join("")}
        ${decs.map(d => `<div class="mini">${idc(d.id)} <span class="muted">decisão:</span> ${esc(d.title)}</div>`).join("")}</div>`;
    };
    const loose = M.actions.filter(a => !a.project && a.closed == null);
    return `
    ${phead("Mapa do que importa", "Seus goals no centro. Cada tarefa, decisão e pendência aparece pendurada no projeto que ela move — e o que não move nenhum fica à vista, em “fora do plano”.", btn("Novo goal", "", "#planejamento/novo-goal"))}
    <div class="cols">
      <div>
        ${M.goals.map(g => `<section class="goal"><header>${ring(g.pct)}<div><div class="row">${idc(g.id)} ${health(g.health)} ${scope(g.scope, g.teamRef)}</div><h2>${esc(g.title)}</h2></div></header>
          ${M.projects.filter(p => p.goal === g.id).map(p => `<div class="proj"><header><h3>${esc(p.id)} · ${esc(p.title)}</h3><span class="muted small">${p.pct}% · dono: ${esc(pname(p.owner))}</span> ${scope(p.scope, p.teamRef)}</header>
            ${p.deliverables.filter(d => d.status !== "cancelado").map(d => `<div class="deliv"><span class="mark ${d.status === "feito" ? "done" : ""}">${d.status === "feito" ? "✓" : ""}</span><span class="t">${esc(d.id)} ${esc(d.title)}</span><span class="meta">${d.due == null ? "" : (d.status === "feito" ? "feito" : (d.due < 0 ? `<span class="late">⚠ venceu há ${-d.due}d</span>` : "até " + M.short(M.D(d.due))))}</span></div>`).join("")}
            ${attachFor(p.id)}</div>`).join("")}</section>`).join("")}
        <section class="goal"><header><h2>Fora do plano</h2><span class="hint">nenhum goal se move com isto — é sinal para decidir se entra num projeto ou sai da lista</span></header>
          <div class="attach">${loose.map(a => `<div class="mini">${idc(a.id)} ${esc(a.title)} <span class="muted">· ${a.list === "waiting" ? esc(pname(a.owner)) : a.list === "watching" ? "observando" : "você"}</span> · ${dueTxt(a)}</div>`).join("")}
          <div class="mini"><span class="kind pergunta">pergunta</span> ${esc(IN["ASK-0001"].title)} ${btn("responder", "tiny primary", "#revisao/ASK-0001")}</div></div></section>
      </div>
      <div class="stack">
        ${briefPanel({ leadOnly: true })}
        <section class="panel attn"><h2>Precisa de você <span class="count">${M.inbox.length}</span><a href="#revisao">revisão →</a></h2><ul class="feed">${M.inbox.map(i => `<li><span class="kind ${i.kind}">${KIND_LABEL[i.kind]}</span><span class="small">${esc(i.title)}</span></li>`).join("")}</ul></section>
        ${owePanel()}
      </div>
    </div>`;
  };

  /* ---------- shared pages ---------- */
  const PAGES = {};
  PAGES.tarefas = () => {
    const cols = [["depois", "Depois"], ["a-fazer", "A fazer"], ["fazendo", "Fazendo"], ["bloqueada", "Bloqueada / aguardando"], ["feita", "Feita (14 dias)"]];
    const card = a => `<div class="card ${a.blockedBy ? "is-blocked" : ""} ${a.due != null && a.due < 0 && !a.parked && a.closed == null ? "is-late" : ""}"><header>${idc(a.id)}${a.priority === "alta" ? chip("risk", "alta") : ""}${scope(projScope(a.project) === "shared" ? "shared" : "")}</header>
      <div class="card-title">${esc(a.title)}</div><p class="card-meta">${dueTxt(a)}${a.effort ? " · " + dur(a.effort) : ""}${a.project ? " · " + esc(a.project) : ""}</p>
      ${a.blockedBy ? `<p class="card-meta">⛔ espera ${a.blockedBy.map(b => `${esc(b)} (${esc(pname(A[b].owner))})`).join(", ")}</p>` : ""}</div>`;
    return `${phead("Tarefas", "Suas ações em quadro. Arraste para mudar o estado; “Depois” é o que você adiou de propósito e não conta como atraso.", btn("Nova tarefa <kbd>n</kbd>", "primary"))}
      <div class="kpis">${kpi("Abertas", mineOpen.length, "on")}${kpi("Atrasadas", lateMine.length, "ok")}${kpi("Vencem em 7 dias", mineOpen.filter(a => a.due != null && a.due >= 0 && a.due <= 7 && !a.parked).length)}${kpi("Fazendo", 1)}${kpi("Bloqueadas", 1, "risk")}${kpi("Depois", 1)}${kpi("Me devem", waiting.length)}${kpi("Feitas 14d", 2, "ok")}</div>
      <div class="row mt">${btn("todos os projetos ▾", "tiny")}${btn("minhas ▾", "tiny")}${btn("por prazo ▾", "tiny")}<label class="small"><input type="checkbox"> fechadas além de 14 dias</label><label class="small"><input type="checkbox"> mostrar observando</label></div>
      <div class="board mt">${cols.map(c => { const xs = M.actions.filter(a => a.list === "mine" && a.col === c[0]); return `<div class="kcol"><header>${esc(c[1])}<span class="count">${xs.length}</span></header>${xs.length ? xs.map(card).join("") : `<div class="empty">—</div>`}</div>`; }).join("")}</div>
      <section class="panel mt"><h2>Aguardando outros <span class="count">${waiting.length}</span></h2>
        <table class="t"><tr><th>ID</th><th>Quem</th><th>O quê</th><th>Prazo</th><th>Idade</th><th>Projeto</th><th></th></tr>
        ${waiting.map(a => `<tr class="rowlink"><td>${idc(a.id)}</td><td><a href="#">${esc(pname(a.owner))}</a></td><td>${esc(a.title)}</td><td>${dueTxt(a)}</td><td>${a.age}d</td><td>${a.project ? idc(a.project) : "—"}</td><td>${btn("cobrar", "tiny")}</td></tr>`).join("")}</table></section>
      <section class="panel mt"><h2>Observando <span class="count">${watching.length}</span><span class="hint" style="margin-left:8px;font-weight:400">contexto: o cérebro não cobra e não fecha sozinho</span></h2>
        <ul class="feed">${watching.map(a => `<li>${idc(a.id)} ${esc(a.title)}</li>`).join("")}</ul></section>`;
  };
  PAGES.revisao = (sub) => {
    const counts = { proposta: 0, mensagem: 0, foco: 0, pergunta: 0, quarentena: 0 };
    M.inbox.forEach(i => { counts[i.kind]++; });
    return `${phead("Revisão", "Tudo que espera você: perguntas do agente, propostas, rascunhos das portas e fatos do time em quarentena. Silêncio nunca aprova.", btn("Aceitar 2 propostas selecionadas", "", null))}
      <div class="fchips"><span class="fchip on">Tudo<span>${M.inbox.length}</span></span>${Object.entries(counts).map(e => `<span class="fchip">${esc(KIND_LABEL[e[0]])}<span>${e[1]}</span></span>`).join("")}<span class="hint" style="margin-left:auto">aceite em lote só para propostas — mensagens, foco, publicações e time são um a um</span></div>
      ${M.inbox.map((it, i) => reviewItem(it, { full: false })).join("")}
      ${sub ? gateDialog(sub) : ""}`;
  };
  function gateDialog(id) {
    const it = IN[id];
    if (!it) return "";
    let head = "", body = "", foot = "";
    if (it.kind === "mensagem") {
      head = `<h2>Aprovar mensagem para ${esc(it.to)}</h2><p class="small muted">${esc(it.door)} · o seu agente envia como você, exatamente este texto, e devolve o link.</p>`;
      body = `<div class="frow"><label>Para</label><div>${esc(it.to)} · Slack (mensagem direta) · ${chip("ok", "destinatário permitido")}</div></div>
        <div class="frow"><label>Sobre</label><div>${tag(it.ref)} <span class="muted small">· ${esc(it.why)}</span></div></div>
        <div class="exact">${esc(it.text)}</div>
        <div class="row small mt"><span class="sha">texto #${esc(it.sha)}</span><span class="muted">editar cancela este rascunho e cria outro: a aprovação nunca é herdada</span></div>
        <div class="gate"><b>Você aprova este texto exato.</b> Fica registrado com o código do texto e “painel”. Depois, o agente envia e você acompanha aqui.</div>
        <div class="job mt"><div class="ln todo"><i>·</i> Enviar pelo Slack (Claude Code) <small>começa ao aprovar</small></div><div class="ln todo"><i>·</i> Registrar o link da mensagem</div></div>`;
      foot = `${btn("Editar texto")}<span class="spacer"></span>${btn("Cancelar", "ghost", "#revisao")}${btn("Aprovar e enviar", "primary")}`;
    } else if (it.kind === "quarentena") {
      head = `<h2>Subir fato para o time?</h2><p class="small muted">${esc(it.door)} · ${chip("warn", "faixa C")} ${esc(it.reason)}</p>`;
      body = `<div class="frow"><label>Projeto do time</label><div>${tag(it.project)}</div></div>
        <div class="frow"><label>Fonte</label><div>${tag("PROJ-1")} · reunião com 3 membros do time ${prov("observado")}</div></div>
        <div class="exact">${esc(it.text)}</div>
        <div class="row small mt"><span class="sha">texto #${esc(it.sha)}</span><span class="muted">sobe exatamente isto; o original e a transcrição nunca saem</span></div>
        <div class="gate"><b>Só sobe com o seu ok.</b> Sem resposta, expira em ${it.expires} dias sem subir. Depois de subir, você pode retratar com um clique.</div>`;
      foot = `${btn("Descartar")}${btn("Segurar", "ghost")}<span class="spacer"></span>${btn("Cancelar", "ghost", "#revisao")}${btn("Subir para o time", "primary")}`;
    } else if (it.kind === "proposta") {
      head = `<h2>${esc(it.title)}</h2><p class="small muted">proposta do agente · ${it.fromTeam ? "veio do time" : "evidência no vault"}</p>`;
      body = `<p>${esc(it.text)}</p><div class="frow"><label>Evidência</label><div><a href="#">${esc(it.evidence)}</a> ${prov(it.prov)}</div></div>
        <div class="effect" style="border-left:2px solid var(--accent);padding-left:8px">Se aceitar: ${esc(it.effect)}</div>
        <div class="gate">Confirmar é a aprovação. Rejeitar pede um motivo seu — a proposta não volta sem evidência nova.</div>`;
      foot = `${btn("Rejeitar…")}<span class="spacer"></span>${btn("Cancelar", "ghost", "#revisao")}${btn("Aceitar", "primary")}`;
    } else {
      head = `<h2>${esc(it.title)}</h2>`;
      body = `<p>${esc(it.text)}</p>`;
      foot = `<span class="spacer"></span>${btn("Fechar", "ghost", "#revisao")}`;
    }
    return `<div class="back open"><div class="dialog" role="dialog" aria-label="${esc(it.title)}"><header>${head}</header><div class="body">${body}</div><footer>${foot}</footer></div></div>`;
  }
  PAGES.planejamento = (sub) => {
    const gate = sub === "novo-goal" ? `<div class="back open"><div class="dialog" role="dialog" aria-label="Novo goal"><header><h2>Novo goal GOAL-4</h2><p class="small muted">Criar goal é mudança estrutural: o único gate do plano. Nasce em PLANNING/goals.md, com linha no log.</p></header>
      <div class="body"><div class="frow"><label>título</label><input value="Vender para empresas da região"></div><div class="frow"><label>horizonte</label><input value="+90d"><span></span><span class="hint">→ ${M.fmt(M.D(90))}</span></div>
      <div class="frow"><label>por quê</label><input value="encomendas corporativas já são 15% do caixa"></div><div class="frow"><label>motivo</label><input placeholder="opcional: por que agora"></div>
      <div class="exact mono small">+ ## GOAL-4 — Vender para empresas da região\n+ - status: ativo\n+ - horizonte: ${M.iso(M.D(90))}\n+ - por quê: encomendas corporativas já são 15% do caixa</div>
      <div class="gate"><b>Você aprova esta mudança no plano.</b> Confirmar grava o diff, o motivo e a sua aprovação.</div></div>
      <footer><span class="spacer"></span>${btn("Cancelar", "ghost", "#planejamento")}${btn("Criar goal", "primary")}</footer></div></div>` : "";
    return `${phead("Planejamento", "Goals, projetos e entregáveis. O progresso é calculado pelo peso dos entregáveis; o que você declarar aparece ao lado, sem substituir a conta.", btn("Novo goal", "", "#planejamento/novo-goal") + btn("Vincular ao time", "", "#time"))}
      ${M.goals.map(g => `<section class="goal"><header>${ring(g.pct)}<div><div class="row">${idc(g.id)} ${health(g.health)} ${scope(g.scope, g.teamRef)} <span class="muted small">até ${M.short(M.D(g.horizon))}</span></div><h2>${esc(g.title)}</h2><div class="hint">por quê: ${esc(g.why)}</div></div><div class="actions" style="margin-left:auto">${btn("Declarar %", "tiny")}${btn("Editar", "tiny")}</div></header>
        ${M.projects.filter(p => p.goal === g.id).map(p => `<div class="proj"><header><h3>${esc(p.id)} · ${esc(p.title)}</h3><span class="muted small">${p.pct}% · dono: ${esc(pname(p.owner))}</span>${scope(p.scope, p.teamRef)}</header>
          <div style="max-width:280px;margin:6px 0">${bar(p.pct)}</div>
          ${p.deliverables.map(d => `<div class="deliv ${d.status === "cancelado" ? "cancel" : ""}"><span class="mark ${d.status === "feito" ? "done" : d.status === "cancelado" ? "cancel" : ""}">${d.status === "feito" ? "✓" : d.status === "cancelado" ? "–" : ""}</span><span class="t">${esc(d.id)} ${esc(d.title)}</span>
            <span class="meta">peso ${d.weight}${d.due == null ? "" : " · " + (d.status === "feito" ? "feito" : d.due < 0 ? `<span class="late">⚠ venceu há ${-d.due}d</span>` : "até " + M.short(M.D(d.due)))}</span>${d.id === "PROJ-1.3" ? ` <span class="muted small">· 2 arquivos deste entregável</span>` : ""}</div>`).join("")}</div>`).join("")}</section>`).join("")}
      ${gate}`;
  };
  PAGES.time = () => {
    const t = M.team;
    return `${phead("Time · Fronteira", `O que sai desta máquina para <b>${esc(t.name)}</b> (${esc(t.server)}), por faixa. Estado sobe sozinho; fatos de reunião sobem depois de uma janela; o resto só com o seu ok. Material bruto nunca sai.`, btn("Retratar…") + btn("Pausar o envio", "ghost"))}
      <div class="banner team"><span>${scope("team")}</span><span class="small">Conectado como membro · coordenação: Marina-demo · última troca há 14 min · fila vazia de erros</span></div>
      <div class="lanes">
        <div class="lane"><h3><span class="band A">A</span> Estado</h3><p>sobe sozinho, sem LLM, só de projetos vinculados</p>${t.shared.filter(s => s.band === "A").map(s => `<div class="it">${esc(s.text)}<div class="tiny muted">${esc(s.project)} · ${s.when === 0 ? "hoje" : -s.when + "d"} · <a href="#">retratar</a></div></div>`).join("")}</div>
        <div class="lane"><h3><span class="band B">B</span> Fatos de time</h3><p>de reuniões com 3+ membros; sobem quando a janela fecha</p>${t.window.map(s => `<div class="it">${esc(s.text)}<div class="tiny muted">${esc(s.project)} · ${esc(s.why)} · ${btn("segurar", "tiny")}</div></div>`).join("")}${t.shared.filter(s => s.band === "B").map(s => `<div class="it">${esc(s.text)}<div class="tiny muted">subiu há ${-s.when}d · <a href="#">retratar</a></div></div>`).join("")}</div>
        <div class="lane"><h3><span class="band C">C</span> Quarentena</h3><p>sensível, pessoa de fora, número confidencial: só com ok no texto exato</p>${M.inbox.filter(i => i.kind === "quarentena").map(i => `<div class="it">${esc(i.text)}<div class="tiny muted">${esc(i.reason)} · expira em ${i.expires}d</div><div class="row mt">${btn("Ver e subir", "tiny primary", "#revisao/" + i.id)}${btn("Descartar", "tiny")}</div></div>`).join("")}</div>
        <div class="lane x"><h3><span class="band X">X</span> Nunca sai</h3><p>só contagens — o conteúdo não aparece nem aqui</p>${t.never.map(n => `<div class="xrow"><span>${esc(n[0])}</span><b>${n[1]}</b></div>`).join("")}</div>
      </div>
      <div class="cols even mt">
        <section class="panel"><h2>Vínculos</h2><table class="t"><tr><th>Seu projeto</th><th>Projeto do time</th><th>Estado</th></tr>
          ${M.projects.map(p => `<tr><td>${idc(p.id)} ${esc(p.title)}</td><td>${p.teamRef ? `${idc(p.teamRef)} ${esc(titleOf(p.teamRef))}` : `<span class="muted">não vinculado — nada deste projeto sobe</span>`}</td><td>${p.teamRef ? chip("ok", "vinculado") : btn("vincular…", "tiny")}</td></tr>`).join("")}
          <tr><td colspan="3" class="small muted">Sugestão: “TPROJ-4 Conciliação do caixa” parece com OPP-0003 — ${btn("vincular área financeiro", "tiny")}</td></tr></table></section>
        <section class="panel"><h2>Veio do time</h2><ul class="feed">${t.feed.map(f => `<li><span class="muted small" style="width:52px;flex:none">${f.when === 0 ? "hoje" : -f.when + "d"}</span><span>${esc(f.text)} <span class="small muted">· ${esc(f.project)} · ${esc(f.effect)}</span></span></li>`).join("")}</ul>
          <p class="hint">O que vem do time vira proposta ou “observando”, nunca uma tarefa sua — e nunca volta a subir.</p></section>
      </div>`;
  };
  PAGES.memoria = () => {
    const m = M.memory, r = m.recall;
    const res = bankLabel => r.results.filter(x => x.bank === bankLabel).map(x => `<div class="res ${bankLabel === "Pessoal" ? "" : "team"}"><div>${esc(x.text)}</div><div class="tiny muted">${prov(x.prov)} ${esc(x.ref)} · <a href="#">${esc(x.src)}</a></div></div>`).join("");
    return `${phead("Memória", "A memória pessoal fica nesta máquina (Hindsight local). A do time fica no servidor do time. Uma pergunta consulta as duas, separadas: a sua primeiro.", btn("Sincronizar agora") + btn("Configurar provedores"))}
      <div class="cols">
        <section class="panel recall"><h2>Perguntar</h2><input class="inp" value="${esc(r.q)}">
          <div class="legh">Livro-razão <span class="muted small" style="font-weight:400">conta exata, sem busca semântica</span></div>
          <div class="res"><div>${tag("DEC-0005")} ativa desde ${M.short(M.D(-3))} · decidida por Você e Marina-demo · substitui DEC-0001</div></div>
          <div class="legh"><span class="where local">nesta máquina</span> Pessoal · banco “brain”</div>${res("Pessoal")}
          <div class="legh"><span class="where team">time.example.com</span> Time · Expansão</div>${res("Time · Expansão")}
          <p class="hint mt">Sem ranking entre bancos: cada um ordena o seu. Se divergirem, vale o seu vault — e a resposta diz que divergem.</p></section>
        <div class="stack">
          <section class="panel"><h2>Modo</h2><div class="row">${chip("info", "completo (full)")}<span class="small muted">fatos, observações e consolidação · usa a sua chave</span></div>${btn("Mudar modo…", "tiny")}</section>
          <section class="panel"><h2>Bancos</h2><table class="t"><tr><th>Banco</th><th>Onde</th><th>Docs</th><th>Sync</th></tr>${m.banks.map(b => `<tr><td>${esc(b.label)}</td><td>${b.scope === "team" ? `<span class="where team">${esc(b.where)}</span>` : `<span class="where local">${esc(b.where)}</span>`}</td><td>${b.docs}</td><td>${esc(b.sync)}</td></tr>`).join("")}</table></section>
          <section class="panel"><h2>Provedores</h2><table class="t">${m.slots.map(s => `<tr><td>${esc(s.slot)}</td><td>${esc(s.provider)} <span class="muted small">${esc(s.model)}</span></td><td>${s.cloud ? `<span class="where cloud">nuvem</span>` : `<span class="where local">local</span>`}</td></tr>`).join("")}</table>
            <p class="hint">O que vai para a nuvem está em <a href="#privacidade">Privacidade</a>.</p></section>
          <section class="panel"><h2>Custo do mês <span class="count">${esc(m.cost.month)}</span></h2><ul class="feed">${m.cost.ops.map(o => `<li><span>${esc(o[0])}</span><span style="margin-left:auto">US$ ${o[1].toFixed(2).replace(".", ",")}</span></li>`).join("")}</ul></section>
        </div>
      </div>`;
  };
  PAGES.privacidade = () => `${phead("Privacidade", "Tudo que pode sair desta máquina passa por um único portão. Aqui está cada destino, o que vai, por que está ligado — e o que nunca sai.", btn("Baixar registro de saída"))}
    <section class="panel flush"><table class="t"><tr><th>Destino</th><th>Endereço</th><th>O que vai</th><th>Sai da máquina?</th><th>Hoje</th><th>Por que está ligado</th></tr>
      ${M.egress.map(e => `<tr><td><b>${esc(e.dest)}</b></td><td class="mono small">${esc(e.host)}</td><td>${esc(e.what)}</td><td>${e.leaves ? (e.team ? `<span class="where team">sai · time</span>` : `<span class="where cloud">sai</span>`) : `<span class="where local">não</span>`}</td><td>${e.calls == null ? "—" : e.calls}</td><td class="small">${esc(e.gate)}</td></tr>`).join("")}</table></section>
    <div class="cols even mt">
      <section class="panel"><h2>Nunca sai desta máquina</h2><ul class="feed"><li>Transcrições, documentos, notas e todo o material bruto (RAW)</li><li>Fichas de pessoas, perfil e o seu livro-razão</li><li>O banco de memória pessoal</li><li>Chaves de API e logins dos conectores</li><li>1:1, mensagens diretas e ações pessoais — nem para o time</li></ul></section>
      <section class="panel"><h2>Seu agente</h2><p class="small">O agente que você conectou (Claude Code) lê o que precisa para trabalhar e conversa com o provedor dele. Isso é escolha sua e está fora deste portão — o Brain só garante que o agente escreve aqui pelo MCP, com fonte e proveniência.</p></section>
    </div>`;
  PAGES.harnesses = () => {
    const agent = (n, state, caps, actions, note) => `<section class="panel agent"><header><b>${esc(n)}</b>${state}<div class="actions" style="margin-left:auto">${actions}</div></header><div class="caps">${caps}</div>${note ? `<div class="hint">${note}</div>` : ""}</section>`;
    const cap = (t, on) => `<span class="cap ${on === true ? "on" : on === false ? "no" : ""}">${esc(t)}</span>`;
    return `${phead("Harnesses", "Os agentes que trabalham no seu Brain. Cada um fala com ele só pelo MCP — sem terminal, sem comandos — e cada conexão tem a sua chave, que você pode revogar.", btn("Outro agente…"))}
      <div class="grid g2">
        ${agent("Claude Code", chip("ok", "conectado"), cap("leitura", true) + cap("escrita de fatos", true) + cap("rotina diária", true) + cap("hook de recall", true) + cap("declarações suas pelo chat", false), btn("Testar", "tiny") + btn("Desconectar", "tiny"), "Último uso hoje 09:02 · chave criada há 12 dias · pode rodar sozinho: só ferramentas do Brain e leitura do Slack/Gmail/Agenda.")}
        ${agent("Hermes", chip("ok", "conectado"), cap("leitura", true) + cap("escrita de fatos", true) + cap("rotina diária", null) + cap("hook de recall", true), btn("Testar", "tiny") + btn("Desconectar", "tiny"), "Rotina diária: a confirmar nesta máquina (a fase 0 verifica cada agente).")}
        ${agent("Cursor CLI", chip("info", "detectado"), cap("leitura") + cap("escrita de fatos") + cap("hook de recall"), btn("Conectar", "tiny primary"), "Detectado no PATH. Conectar cria uma chave só para ele e registra o Brain no arquivo de MCP do Cursor.")}
        ${agent("Codex CLI", chip("", "não encontrado"), cap("leitura") + cap("escrita de fatos"), btn("Como instalar", "tiny"), "")}
      </div>
      <section class="panel mt"><h2>Conectando Cursor CLI</h2><div class="job">
        <div class="ln ok"><i>✓</i> Chave criada para o Cursor (escopo: agente) <small>0,2 s</small></div>
        <div class="ln ok"><i>✓</i> Brain registrado em ~/.cursor/mcp.json (o resto do arquivo ficou igual) <small>0,1 s</small></div>
        <div class="ln run"><i>↻</i> Testando: o Cursor chama brain_status… <small>2 s</small></div>
        <div class="ln todo"><i>·</i> Gancho de recall: o Cursor não tem — a memória fica disponível como ferramenta</div></div></section>`;
  };
  PAGES.assistente = () => {
    const steps = [["Você", [["inicio", "Boas-vindas", 1], ["voce", "Você e sua rotina", 1], ["sobre", "Sobre você", 1]]], ["Conexões", [["agente", "Seu agente", 1], ["conectores", "Conectores e fontes", 1], ["memoria", "Memória", 2], ["chaves", "Chaves e portas", 0]]], ["O cérebro", [["maquina", "A máquina", 0]]], ["Começando", [["planejamento", "Goals e projetos", 0], ["conversa", "A conversa", 0], ["pronto", "Pronto", 0]]]];
    return `${phead("Configuração guiada", "Passo 6 de 11 · você pode voltar a qualquer passo depois, em Configurações.")}
      <div class="wiz"><nav class="steps">${steps.map(g => `<div class="g">${esc(g[0])}</div>${g[1].map((s, i) => `<a class="${s[2] === 1 ? "done" : s[2] === 2 ? "on" : ""}" href="#"><i>${s[2] === 1 ? "✓" : ""}</i>${esc(s[1])}</a>`).join("")}`).join("")}</nav>
      <div class="stack"><section class="panel"><h2>Memória</h2><p class="small">Escolha como o Brain lembra. Dá para trocar depois, sem perder nada: o vault é a verdade e o banco se reconstrói.</p>
        <div class="grid g3"><div class="choice"><b>Nenhuma</b><span class="small muted">busca por palavra. Nada para instalar.</span></div>
          <div class="choice on"><b>Semântica (embed)</b><span class="small muted">busca por sentido, sem LLM. Nada sai da máquina.</span>${chip("ok", "recomendado")}</div>
          <div class="choice"><b>Completa (full)</b><span class="small muted">extrai fatos com o LLM da sua chave. Texto do vault vai ao provedor.</span></div></div>
        <div class="frow mt"><label>Servidor</label><div>Hindsight, nesta máquina, num contêiner (OrbStack)</div></div>
        <div class="frow"><label>Embeddings</label><div>LM Studio · bge-m3 ${chip("ok", "local")}</div></div></section>
        <section class="panel"><h2>Preparando a memória</h2><div class="job">
          <div class="ln ok"><i>✓</i> OrbStack baixado e conferido <small>38 s</small></div>
          <div class="ln wait"><i>⏳</i> Instalando o OrbStack — o macOS vai pedir a senha desta conta uma vez <small>aguardando você</small></div>
          <div class="ln todo"><i>·</i> Subir o Hindsight (imagem fixada) e esperar ficar saudável</div>
          <div class="ln todo"><i>·</i> Criar o banco “brain” e testar uma busca</div></div>
          <div class="row mt">${btn("Pular por agora", "ghost")}<span class="hint">pular cria a tarefa “Ligar a memória” na sua lista — nada some em silêncio</span><span class="spacer"></span>${btn("Continuar", "primary")}</div></section></div></div>`;
  };
  function placeholder(key, label) {
    return `${phead(esc(label), "Fora desta rodada de mockups.")}<section class="panel"><p>Esta tela porta a página equivalente do Brain 2 sem mudar a estrutura, com os ajustes gerais de <b>spec/04-ui.md</b>: chips de escopo, frases em vez de comandos, título em caixa normal, ações por botão e por tecla.</p><p class="hint">Rota: <span class="mono">#${esc(key)}</span></p></section>`;
  }

  /* ---------- navigation ---------- */
  const lateDeliv = Object.values(DL).filter(d => d.status !== "feito" && d.status !== "cancelado" && d.due != null && d.due < 0).length;
  const NAV = [
    ["execucao", "Execução", [["inicio", "Início"], ["", "Agora"], ["tarefas", "Tarefas", lateMine.length], ["revisao", "Revisão", M.inbox.length], ["", "Registro"], ["planejamento", "Planejamento", lateDeliv], ["decisoes", "Decisões", 0, 1], ["linha", "Linha do tempo", 0, 1], ["", "Portas"], ["foco", "Foco", 1, 1], ["mensagens", "Mensagens", 1, 1]]],
    ["portfolio", "Portfólio", [["pf-visao", "Visão geral", 0, 1], ["", "Trabalho"], ["pf-opps", "Oportunidades", 5, 1], ["pf-procs", "Processos", 3, 1], ["pf-matriz", "Matriz", 0, 1], ["", "Cadastro"], ["pf-areas", "Áreas", 0, 1], ["pessoas", "Pessoas", 0, 1]]],
    ["time", "Time", [["time", "Fronteira", 2], ["time-visao", "Visão do time", 0, 1], ["time-vinculos", "Vínculos", 0, 1], ["time-memoria", "Memória do time", 0, 1], ["time-pessoas", "Pessoas-chave", 0, 1]]],
    ["config", "Configurações", [["cfg-visao", "Visão geral", 0, 1], ["saude", "Saúde", 1, 1], ["", "Conexões"], ["harnesses", "Harnesses"], ["memoria", "Memória"], ["fontes", "Fontes", 1, 1], ["portas", "Portas", 0, 1], ["privacidade", "Privacidade"], ["", "Começar"], ["assistente", "Configuração guiada"]]],
  ];
  const faceOf = key => { for (const f of NAV) if (f[2].some(r => r[0] === key)) return f; return NAV[0]; };
  const labelOf = key => { for (const f of NAV) for (const r of f[2]) if (r[0] === key) return r[1]; return key; };
  const KEYS = {
    inicio: [["n", "nota"], ["u", "atualizar tudo"], ["r", "revisão"], ["b", "brief"]],
    tarefas: [["n", "nova"], ["e", "editar"], ["c", "concluir"], ["s", "status"], ["t", "prazo"], ["z", "depois"], ["D", "descartar", "gated"], ["m", "cobrar"]],
    revisao: [["j/k", "mover"], ["↵", "abrir"], ["a", "aceitar"], ["x", "rejeitar"], ["espaço", "marcar"]],
    planejamento: [["e", "editar", "gated"], ["espaço", "marcar entregável"], ["%", "declarar"], ["v", "vincular ao time"]],
    time: [["h", "segurar"], ["r", "retratar"], ["v", "vincular"]],
    memoria: [["/", "perguntar"], ["s", "sincronizar"]],
    harnesses: [["c", "conectar"], ["t", "testar"]],
    assistente: [["↵", "continuar"], ["esc", "voltar"]],
  };
  function qsWith(extra) {
    const p = new URLSearchParams(location.search);
    Object.entries(extra).forEach(([k, v]) => { if (v == null) p.delete(k); else p.set(k, v); });
    return p.toString();
  }
  function sidebar(key) {
    const f = faceOf(key), i = NAV.indexOf(f), prev = NAV[(i + NAV.length - 1) % NAV.length], next = NAV[(i + 1) % NAV.length];
    return `<aside class="side"><div class="brand"><img src="assets/brain-mark.svg" alt="">Brain<small>v3</small></div>
      <div class="faces"><a href="#${prev[2].find(r => r[0])[0]}" title="${esc(prev[1])}">‹</a><span class="cur">${esc(f[1])}</span><a href="#${next[2].find(r => r[0])[0]}" title="${esc(next[1])}">›</a></div>
      <nav class="nav">${f[2].map(r => !r[0] ? `<div class="lbl">${esc(r[1])}</div>` : `<a class="${r[0] === key ? "on" : ""} ${r[3] ? "ph" : ""}" href="#${r[0]}">${esc(r[1])}${r[2] ? `<span class="n ${r[0] === "revisao" || r[0] === "time" ? "soft" : ""}">${r[2]}</span>` : ""}</a>`).join("")}</nav>
      <a class="searchbtn" href="?${qsWith({ pal: 1 })}${location.hash}">Buscar ou fazer <kbd>⌘K</kbd></a>
      <div class="sidefoot"><div class="owner"><span class="avatar">V</span>Você (demo)<button class="iconbtn" type="button" id="themebtn" title="alternar tema">${theme === "dark" ? "☾" : "☀"}</button></div>
        <div class="dots"><span><i class="dot"></i>memória</span><span><i class="dot"></i>agente</span><span><i class="dot"></i>time</span><span><i class="dot warn"></i>1 fonte</span></div>
        <div class="ver">Brain 3.0 · <a href="#">novidades</a></div></div></aside>`;
  }
  function keybar(key) {
    const ks = KEYS[key] || [];
    return `<div class="keybar-wrap"><div class="keybar">${ks.map(k => kb(k[0], k[1], k[2] === "gated" ? "gated" : "")).join("")}</div><div class="keybar">${kb("/", "busca")}${kb("tab", "face")}${kb("?", "ajuda")}</div></div>`;
  }
  function drawer() {
    return `<aside class="drawer open" aria-label="Atividade"><header><b>Atividade</b><span class="muted small">o que aconteceu, em português</span><a class="spacer"></a><a href="?${qsWith({ drawer: null })}${location.hash}">×</a></header>
      <div class="body">${M.activity.slice().reverse().map(a => `<div class="act"><span class="who">${esc(a.t)} · ${esc(a.who)}</span><b>${esc(a.what)}</b><span class="muted">${esc(a.detail)}</span><div><a href="#" class="small">detalhes técnicos</a></div></div>`).join("")}</div></aside>`;
  }
  function palette() {
    const rows = [["tarefa", `${idc("TASK-0008")} Revisar orçamento da reforma da galeria · Caio-demo`], ["pessoa", "Caio-demo · empreiteiro da reforma (externo)"], ["mensagem", `${idc("MSG-0001")} Mensagem para Caio-demo · rascunho`], ["fazer", "Aprovar a mensagem para Caio-demo"], ["fazer", "Cobrar Caio-demo pelo orçamento"], ["página", "Mensagens"]];
    return `<div class="palwrap"><div class="palette" role="dialog" aria-label="Buscar ou fazer"><input value="caio-demo" aria-label="buscar"><div class="pal-list">${rows.map((r, i) => `<div class="pal-item ${i === 0 ? "on" : ""}"><span class="kind">${esc(r[0])}</span><span>${r[1]}</span></div>`).join("")}</div>
      <div class="pal-foot"><span>↑↓ mover</span><span>↵ abrir</span><span>⌘↵ fazer</span><span>esc fechar</span></div></div></div>`;
  }
  function mockbar(dir) {
    const dirs = [["A", "Cockpit", "a-cockpit.html"], ["B", "Fila", "b-fila.html"], ["C", "Fronteira", "c-fronteira.html"], ["D", "Mapa", "d-mapa.html"]];
    return `<div class="mockbar"><b>Mockup Brain v3</b> · dados fictícios · direção:${dirs.map(d => `<a class="${d[0] === dir ? "on" : ""}" href="${d[2]}${location.search}${location.hash}">${d[0]} · ${d[1]}</a>`).join("")}<span class="sep"></span>
      <a class="${theme !== "dark" ? "on" : ""}" href="?${qsWith({ theme: "light" })}${location.hash}">claro</a><a class="${theme === "dark" ? "on" : ""}" href="?${qsWith({ theme: "dark" })}${location.hash}">escuro</a><span class="sep"></span><a href="index.html">todas</a></div>`;
  }

  /* ---------- router ---------- */
  function render(dir) {
    const h = (location.hash || "#inicio").slice(1);
    const parts = h.split("/"), key = parts[0] || "inicio", sub = parts[1] || "";
    let body;
    if (key === "inicio") body = HOME[dir]();
    else if (PAGES[key]) body = PAGES[key](sub);
    else body = placeholder(key, labelOf(key));
    // Safe by construction: every data string goes through esc(); the hash only selects keys (unknown keys are escaped in placeholder()).
    // The real app renders on the server (ERB auto-escaping); this mock is static and reads only the fictional assets/data.js.
    document.getElementById("app").innerHTML = `<div class="shell">${sidebar(key)}<div class="main">${mockbar(dir)}<main class="page">${body}</main></div></div>${keybar(key)}${qs.get("drawer") ? drawer() : ""}${qs.get("pal") ? palette() : ""}`;
    document.title = `Brain v3 · ${dir} · ${labelOf(key)}`;
    const tb = document.getElementById("themebtn");
    if (tb) tb.onclick = () => { const t = document.documentElement.getAttribute("data-theme") === "dark" ? "light" : "dark"; try { localStorage.setItem("mock-theme", t); } catch (e) { /* ignore */ } location.search = qsWith({ theme: t }); };
  }
  function mount(dir) {
    window.addEventListener("error", e => { const p = document.createElement("pre"); p.id = "jserr"; p.textContent = String(e.message); document.body.prepend(p); });
    render(dir);
    window.addEventListener("hashchange", () => { render(dir); window.scrollTo(0, 0); });
    document.addEventListener("keydown", e => {
      if (e.target && /INPUT|TEXTAREA/.test(e.target.tagName)) return;
      if (e.key === "Tab") {
        e.preventDefault();
        const key = (location.hash || "#inicio").slice(1).split("/")[0], i = NAV.indexOf(faceOf(key));
        const nf = NAV[(i + (e.shiftKey ? NAV.length - 1 : 1)) % NAV.length];
        location.hash = nf[2].find(r => r[0])[0];
      } else if (e.key === "Escape" && /\/./.test(location.hash)) { location.hash = location.hash.split("/")[0]; }
    });
  }
  window.BV3 = { mount };
})();
