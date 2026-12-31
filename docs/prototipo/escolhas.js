// As versões que o dono escolheu, por tela. Cada escolha também fica registrada, com a data, em
// docs/prototipo/README.md (seção "Pick log") e na issue da tela no Forgejo (`pick:`).
// Uma tela sem escolha mostra a versão recomendada.
// Registradas em 2026-12-15 (o dono colou "Copiar respostas" de Minhas escolhas). As telas em rodada nova
// (pergunta, planejamento, relatorios, wz-memoria, wz-plan) e portoes ainda não tinham escolha; as da rodada 2 vêm no fim.
// Todas as telas de 2026-12-15 têm escolha.
window.ESCOLHAS = {
  "estilos": "c",
  "mobile": "a",
  "jump": "b",
  "atalhos": "a",
  "atividade": "d",
  "estados": "a",
  "inicio": "a",
  "revisao": "a",
  "sozinho": "a",
  "perguntar": "b",
  "tarefas": "a",
  "tarefa": "a",
  "nova-tarefa": "a",
  "goal": "b",
  "documentos": "b",
  "leitor": "c",
  "pessoas": "c",
  "pessoa": "d",
  "decisoes": "c",
  "conquistas": "d",
  "linha": "d",
  "foco": "a",
  "encomendas": "a",
  "portfolio": "a",
  "oportunidades": "a",
  "oportunidade": "a",
  "matriz": "d",
  "processos": "c",
  "mapa": "a",
  "areas": "b",
  "drive-pastas": "b",
  "cfg-visao": "c",
  "cfg-saude": "d",
  "cfg-perfil": "b",
  "cfg-rotina": "b",
  "cfg-agentes": "c",
  "cfg-memoria": "c",
  "cfg-fontes": "c",
  "cfg-repos": "b",
  "cfg-conexoes": "c",
  "cfg-portas": "d",
  "cfg-privacidade": "b",
  "cfg-backup": "b",
  "cfg-atualizacao": "b",
  "cfg-aparencia": "c",
  "cfg-instancia": "d",
  "ext-instaladas": "b",
  "ext-loja": "a",
  "ext-instalar": "a",
  "ext-cadeia": "a",
  "ext-desligar": "b",
  "ext-criar": "a",
  "ext-dev": "d",
  "ext-off": "a",
  "imp-origem": "a",
  "imp-relatorio": "d",
  "imp-troca": "a",
  "wz-inicio": "a",
  "wz-voce": "c",
  "wz-sobre": "c",
  "wz-agente": "c",
  "wz-extensoes": "b",
  "wz-conectores": "d",
  "wz-maquina": "b",
  "wz-app": "b",
  "wz-pronto": "b",
  "inst-falha": "c",
  // Rodada 2, escolhidas em 2026-12-15 (segunda colagem de "Copiar respostas").
  "planejamento": "f",
  "relatorios": "e",
  "wz-memoria": "f",
  "wz-plan": "g",
  // Depois da explicação dos cinco portões, em 2026-12-15.
  "portoes": "d",
  // Rodada 3, em 2026-12-15.
  "pergunta": "l",
  // O Brain no celular (N-14), em 2026-12-29.
  "celular": "a",
  // A borda dos campos (Q-149), em 2026-12-31.
  "campos": "b",
  // Limites dos agentes (Q-37), em 2026-12-31.
  "cfg-limites": "a"
  // Esperam a escolha do dono, pedidas em 2026-12-31: "cfg-menu" (issue 441) e "tarefas-quadros" (issue 442),
  // "memoria-servidor" e "documentos-navegar".
  // Até lá, cada uma mostra a recomendada (A).
};

// As respostas do dono às decisões que não são telas (_escolher.js, DECISOES), já escritas em docs/product/decisions.md.
// Sem isto a página só conhecia as deste navegador, e pedia de novo o que ele já tinha respondido.
window.DECISOES_REGISTRADAS = {
  "memoria": { resposta: "Quero poder usar um servidor de memória fora do computador", quando: "31/12/2026", regra: "P-25" },
  "autonomia": { resposta: "Aceito", quando: "31/12/2026", regra: "P-04 e P-27" },
  "agenda": { resposta: "O Brain remove sozinho, mesmo quando eu não estou", quando: "31/12/2026", regra: "P-11 e P-27",
    nota: "Só os blocos que ainda não passaram. Tudo aquilo que já passou, mantém." },
  "arquivos": { resposta: "Aceito", quando: "31/12/2026", regra: "P-26",
    nota: "Evita duplicidades, mas eu preciso de uma forma fácil de navegar pelos documentos no Brain." },
  "teclas": { resposta: "Aceito", quando: "31/12/2026", regra: "P-06 e P-27",
    nota: "Eu posso escolher qual é o número de cada extensão e de cada página, sem restrições." }
};
