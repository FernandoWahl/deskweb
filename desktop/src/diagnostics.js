// Só na prova de conceito: conta ao app, pelo título da página, se a cena apareceu ou deu erro.
(function () {
  var report = function (text) { document.title = 'deskweb: ' + text; };
  window.addEventListener('error', function (e) { report('erro: ' + e.message); });
  window.addEventListener('unhandledrejection', function (e) { report('erro: ' + e.reason); });
  window.addEventListener('load', function () {
    setTimeout(function () {
      report(document.querySelectorAll('#app *').length + ' elementos, ' + innerWidth + 'x' + innerHeight +
        ' em escala ' + devicePixelRatio + ', ' + (document.body.innerText || '').replace(/\s+/g, ' ').slice(0, 80));
    }, 2000);
  });
})();
