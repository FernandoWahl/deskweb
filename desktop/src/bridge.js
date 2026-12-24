// Ponte `window.deskweb`, injetada antes da página. Mesmo formato de Sources/DeskWeb/Pages.swift.
(function (context, system) {
  var api = { version: '__VERSION__' };
  var assign = function (data) { Object.keys(data).forEach(function (k) { api[k] = data[k]; }); };
  assign(context);
  api.system = system;
  Object.defineProperty(api, '__system', {
    enumerable: false,
    value: function (data) {
      api.system = data;
      window.dispatchEvent(new CustomEvent('deskweb:system', { detail: data }));
    }
  });
  Object.defineProperty(api, '__update', {
    enumerable: false,
    value: function (data) {
      assign(data);
      window.dispatchEvent(new CustomEvent('deskweb:change', { detail: JSON.parse(JSON.stringify(api)) }));
    }
  });
  // Pausa: a página fica como está, só o relógio e os dados continuam. Quem chama é o app (stage.rs).
  var paused = false, waiting = [], next = 0;
  var request = window.requestAnimationFrame.bind(window), cancel = window.cancelAnimationFrame.bind(window);
  window.requestAnimationFrame = function (callback) {
    if (!paused) return request(callback);
    waiting.push({ id: --next, callback: callback });
    return next;
  };
  window.cancelAnimationFrame = function (id) {
    if (id >= 0) return cancel(id);
    waiting = waiting.filter(function (frame) { return frame.id !== id; });
  };
  Object.defineProperty(api, '__pause', {
    enumerable: false,
    value: function (on) {
      if (paused === on || !document.head) return;
      paused = on;
      var style = document.getElementById('deskweb-paused');
      if (on) {
        style = document.createElement('style');
        style.id = 'deskweb-paused';
        style.textContent = '*,*::before,*::after{animation-play-state:paused!important;transition:none!important}';
        document.head.appendChild(style);
      } else if (style) style.remove();
      document.querySelectorAll('svg').forEach(function (svg) { on ? svg.pauseAnimations() : svg.unpauseAnimations(); });
      if (!on) waiting.splice(0).forEach(function (frame) { request(frame.callback); });
    }
  });
  // Só a página do app fala com ele (messages.rs), com o mesmo canal do Mac. Um site não ganha este objeto.
  var app = window.chrome && window.chrome.webview;
  if (app && location.hostname === 'tauri.localhost') {
    window.webkit = { messageHandlers: { deskweb: { postMessage: function (message) { app.postMessage(JSON.stringify({ deskweb: message })); } } } };
  }
  var post = function (message) {
    var handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.deskweb;
    if (!handler) return false;
    handler.postMessage(message);
    return true;
  };
  // deskweb.open(url): abre um link no navegador.
  Object.defineProperty(api, 'open', {
    enumerable: false,
    value: function (url) {
      if (post({ type: 'open', url: String(url || '') })) return true;
      window.open(String(url || ''), '_blank', 'noopener');
      return false;
    }
  });
  // deskweb.openApp(programa): traz para a frente a janela de um programa aberto ("WindowsTerminal.exe").
  Object.defineProperty(api, 'openApp', {
    enumerable: false,
    value: function (id) { return post({ type: 'openApp', id: String(id || '') }); }
  });
  // deskweb.media(acao, posicao): controla o que está tocando (Ajustes › Monitoramento › Tocando agora).
  Object.defineProperty(api, 'media', {
    enumerable: false,
    value: function (action, position) {
      var message = { type: 'media', action: String(action || '') };
      if (typeof position === 'number' && isFinite(position)) message.position = position;
      return post(message);
    }
  });
  window.deskweb = api;
})(__CONTEXT__, __SYSTEM__);
