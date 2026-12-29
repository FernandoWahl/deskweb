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
      document.querySelectorAll('video').forEach(function (video) {
        if (on) { video.deskwebPlaying = !video.paused; video.pause(); }
        else if (video.deskwebPlaying) video.play().catch(function () {}); // recusado se a página já trocou o vídeo
      });
      if (!on) waiting.splice(0).forEach(function (frame) { request(frame.callback); });
    }
  });
  // Só a página do app fala com ele (messages.rs), com o mesmo canal do Mac. Um site não ganha este objeto.
  var app = window.chrome && window.chrome.webview;
  if (app && location.hostname === 'tauri.localhost') {
    window.webkit = { messageHandlers: { deskweb: { postMessage: function (message) { app.postMessage(JSON.stringify({ deskweb: message })); } } } };
  }
  // deskweb.fetch(conta, caminho, init): chama o serviço com a chave da conta escolhida nas opções (Ajustes › Contas).
  // Devolve um Response, como fetch; erros do app viram Error com `code`.
  var calls = {}, lastCall = 0;
  Object.defineProperty(api, '__answer', {
    enumerable: false,
    value: function (data) {
      var answer = calls[data.call];
      delete calls[data.call];
      if (answer) answer(data.reply);
    }
  });
  Object.defineProperty(api, 'fetch', {
    enumerable: false,
    value: function (account, path, init) {
      init = init || {};
      var fail = function (message, code) { return Object.assign(new Error(message), { code: code }); };
      if (!app || location.hostname !== 'tauri.localhost') return Promise.reject(fail('deskweb.fetch só funciona no DeskWeb', 'page'));
      var headers = {};
      if (init.headers) new Headers(init.headers).forEach(function (v, k) { headers[k] = v; });
      return new Promise(function (resolve) {
        calls[++lastCall] = resolve;
        app.postMessage(JSON.stringify({ deskwebAccount: {
          call: lastCall, account: String(account || ''), path: String(path || ''), method: String(init.method || 'GET'),
          headers: headers, body: init.body == null ? null : String(init.body)
        } }));
      }).then(function (r) {
        if (r.error) throw fail(r.message || 'falha', r.error);
        var empty = r.status === 204 || r.status === 205 || r.status === 304;
        return new Response(empty ? null : r.body, { status: r.status, headers: r.headers || {} });
      });
    }
  });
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
  // deskweb.openAgent(id): traz para a frente a janela da sessão de um agente.
  Object.defineProperty(api, 'openAgent', {
    enumerable: false,
    value: function (id) { return post({ type: 'openAgent', id: String(id || '') }); }
  });
  // deskweb.answer(id, resposta): responde a um card da caixa de entrada com um dos botões dele.
  Object.defineProperty(api, 'answer', {
    enumerable: false,
    value: function (id, answer) { return post({ type: 'answer', id: String(id || ''), answer: String(answer || '') }); }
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
  // deskweb.profile(acao, { id, where, widget }): 'switch' troca (where: 'all', 'screen' ou 'desk'; widget: leva este
  // widget para o perfil), 'resume' volta às regras, 'follow' solta o perfil fixo, 'settings' abre os Ajustes.
  Object.defineProperty(api, 'profile', {
    enumerable: false,
    value: function (action, options) {
      options = options || {};
      return post({ type: 'profile', action: String(action || ''), id: String(options.id || ''),
        where: String(options.where || 'all'), widget: String(options.widget || '') });
    }
  });
  window.deskweb = api;
})(__CONTEXT__, __SYSTEM__);
