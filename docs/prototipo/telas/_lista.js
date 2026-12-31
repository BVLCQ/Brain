// Os arquivos de tela, na ordem dos momentos de uso. _shell.js (a moldura comum) vem primeiro.
window.ARQUIVOS_TELAS = [
  "telas/_shell.js",
  "telas/_escolher.js",
  "telas/_app.js",
  "telas/estilos.js",
  "telas/inicio.js",
  "telas/diaadia.js",
  "telas/revisao.js",
  "telas/tarefas.js",
  "telas/documentos.js",
  "telas/registros.js",
  "telas/portfolio.js",
  "telas/configuracoes-1.js",
  "telas/configuracoes-2.js",
  "telas/celular.js",
  "telas/campos.js",
  "telas/limites.js",
  "telas/tarefas-quadros.js",
  "telas/cfg-menu.js",
  "telas/memoria-servidor.js",
  "telas/documentos-navegar.js",
  "telas/extensoes.js",
  "telas/configuracao.js"
];
window.ARQUIVOS_TELAS.forEach(function (f) { document.write('<script src="' + f + '"><\/script>'); });
