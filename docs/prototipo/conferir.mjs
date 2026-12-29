#!/usr/bin/env node
// Confere o protótipo sem navegador: carrega o motor, os dados e as telas num ambiente falso e desenha cada versão
// de cada tela (com dados, vazia e como "primeira vez"). Também recusa cor literal e tamanho de texto fora da escala
// (docs/design/ui-style.md §1). Uso: node docs/prototipo/conferir.mjs [telas/arquivo.js ...]  (sem argumentos: todas)
import { readFileSync, existsSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

const raiz = dirname(fileURLToPath(import.meta.url));
const ler = (f) => readFileSync(join(raiz, f), "utf8");
const no = () => {};
const elemento = () => ({ dataset: {}, style: {}, classList: { toggle: no, add: no, remove: no }, appendChild: no, remove: no, querySelector: () => null, querySelectorAll: () => [], addEventListener: no, closest: () => null });
const store = {};
const ctx = {
  console, setTimeout: no, clearTimeout: no, JSON, Math, Date, String, Number, Object, Array, RegExp, encodeURIComponent, decodeURIComponent,
  localStorage: { getItem: (k) => store[k] ?? null, setItem: (k, v) => { store[k] = String(v); }, removeItem: (k) => { delete store[k]; } },
  matchMedia: () => ({ matches: false }),
  location: { hash: "", search: "", reload: no },
  getComputedStyle: () => ({ getPropertyValue: () => "" }),
};
ctx.window = ctx;
ctx.document = { documentElement: elemento(), body: elemento(), title: "", addEventListener: no, getElementById: () => null, querySelectorAll: () => [], querySelector: () => null, createElement: elemento, write: no };
ctx.addEventListener = no;
vm.createContext(ctx);
const carregar = (f) => vm.runInContext(ler(f), ctx, { filename: f });

["_proto.js", "dados.js", "acoes.js", "escolhas.js"].forEach(carregar);
vm.runInContext('window.ARQUIVOS_TELAS = []; window.document.write = function(){};', ctx);
carregar("telas/_lista.js");
const todas = ctx.ARQUIVOS_TELAS.slice();
const pedidas = process.argv.slice(2).map((a) => a.replace(/^.*?telas\//, "telas/"));
const arquivos = pedidas.length ? pedidas : todas.filter((f) => !/telas\/_(shell|escolher)\.js/.test(f));
carregar("telas/_shell.js"); carregar("telas/_escolher.js");
const problemas = [];
for (const f of todas.filter((f) => !/telas\/_(shell|escolher)\.js/.test(f))) {
  if (!existsSync(join(raiz, f))) { if (arquivos.includes(f)) problemas.push(`${f}: o arquivo não existe`); continue; }
  try { carregar(f); } catch (e) { problemas.push(`${f}: não carrega: ${e.message}`); }
}
for (const f of arquivos) {
  if (!existsSync(join(raiz, f))) continue;
  const fonte = ler(f);
  const sem_coment = fonte.replace(/\/\/.*$/gm, "").replace(/\/\*[\s\S]*?\*\//g, "");
  const cor = sem_coment.match(/#[0-9a-fA-F]{3,8}\b(?![\w-]*["']?\s*[:\]])|\brgba?\(|\bhsla?\(|\boklch\(|(?:bg|text|border)-(?:red|blue|green|gray|slate|zinc|yellow|orange|purple|pink|white|black)\b/g);
  if (cor) problemas.push(`${f}: cor literal (só tokens e classes do daisyUI): ${[...new Set(cor)].slice(0, 5).join(", ")}`);
  const tam = sem_coment.match(/\btext-(?:\[|3xl|4xl|5xl|6xl|7xl|8xl|9xl)/g);
  if (tam) problemas.push(`${f}: tamanho de texto fora da escala (2xs…2xl): ${[...new Set(tam)].join(", ")}`);
}
const registradas = Object.values(ctx.Proto.telas);
let desenhos = 0;
// Uma tela com def.cenas (celular.js) é desenhada em cada cena: #/<tela>/<cena>.
function cenario(cenarioNome, preparar) {
  ctx.Proto.estado = JSON.parse(JSON.stringify(ctx.DADOS_INICIAIS));
  preparar(ctx.Proto.estado);
  for (const def of registradas) {
    const r = (def.rota_exemplo || def.nome).split("/");
    const chaves = def.rodada_atual || Object.keys(def.alternativas);
    for (const k of Object.keys(def.alternativas)) for (const params of [r.slice(1), ...(def.cenas || []).map((c) => [c])]) {
      const nome = params.length && def.cenas ? `${cenarioNome}, cena ${params[0]}` : cenarioNome;
      try {
        const html = def.alternativas[k].render({ estado: ctx.Proto.estado, params, query: {}, esc: ctx.Proto.esc, P: ctx.Proto });
        if (typeof html !== "string" || html.length < 40) problemas.push(`${def.nome}/${k} (${nome}): render devolveu pouco ou nada`);
        if (/undefined|\[object Object\]|NaN/.test(html.replace(/data-[a-z-]+="[^"]*"/g, ""))) problemas.push(`${def.nome}/${k} (${nome}): aparece "undefined", "NaN" ou "[object Object]" na tela`);
        desenhos++;
      } catch (e) { problemas.push(`${def.nome}/${k} (${nome}): erro ao desenhar: ${e.message}`); }
    }
    if (cenarioNome === "com dados") {
      if (chaves.length < 4 && !def.versao_unica) problemas.push(`${def.nome}: a rodada tem ${chaves.length} versões (precisa de 4 ou 5)`);
      if (chaves.length > 5) problemas.push(`${def.nome}: a rodada tem ${chaves.length} versões (no máximo 5)`);
      if (!def.alternativas[def.recomendada]) problemas.push(`${def.nome}: sem versão recomendada válida`);
      for (const k of chaves) { const a = def.alternativas[k]; if (!a || !a.nome || !a.porque) problemas.push(`${def.nome}/${k}: falta nome ou porque`); }
    }
  }
}
cenario("com dados", () => {});
cenario("tudo vazio", (s) => (ctx.LISTAS_ESVAZIAVEIS || []).forEach((k) => { s[k] = []; }));
cenario("primeira vez", (s) => { s.sessao.pessoa_id = "primeira-vez"; });
const doArquivo = (p) => !pedidas.length || pedidas.some(() => true);
console.log(`${registradas.length} telas, ${desenhos} desenhos conferidos.`);
if (problemas.length) { console.log(problemas.map((p) => "PROBLEMA " + p).join("\n")); process.exit(1); }
console.log("OK");
