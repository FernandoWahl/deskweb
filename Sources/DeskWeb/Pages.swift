import DeskWebCore
import Foundation

/// Páginas internas: boas-vindas (sem URL configurada) e erro de carregamento.
enum Pages {
    /// Script injetado em toda página: expõe `window.deskweb` e o evento `deskweb:change`.
    static func bridge(contextJSON: String, systemJSON: String) -> String {
        """
        (function () {
          var api = { version: '0.35.1' };
          var assign = function (data) { Object.keys(data).forEach(function (k) { api[k] = data[k]; }); };
          assign(\(contextJSON));
          api.system = \(systemJSON);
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
          // deskweb.fetch(conta, caminho, init): chama o serviço com a chave da conta escolhida nas opções
          // (Ajustes › Contas). Devolve um Response, como fetch; erros do app viram Error com `code`.
          Object.defineProperty(api, 'fetch', {
            enumerable: false,
            value: function (account, path, init) {
              init = init || {};
              var handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.deskwebAccount;
              if (!handler) return Promise.reject(Object.assign(new Error('deskweb.fetch só funciona no DeskWeb'), { code: 'page' }));
              var headers = {};
              if (init.headers) new Headers(init.headers).forEach(function (v, k) { headers[k] = v; });
              return handler.postMessage({
                account: String(account || ''), path: String(path || ''), method: String(init.method || 'GET'),
                headers: headers, body: init.body == null ? null : String(init.body)
              }).then(function (r) {
                if (!r || r.error) throw Object.assign(new Error((r && r.message) || 'falha'), { code: (r && r.error) || 'network' });
                var vazio = r.status === 204 || r.status === 205 || r.status === 304;
                return new Response(vazio ? null : r.body, { status: r.status, headers: r.headers || {} });
              });
            }
          });
          // deskweb.open(url): abre um link no navegador (ou no app do esquema: mailto:, x-apple.systempreferences:...).
          // deskweb.openApp(id): abre um app pelo id (com.apple.ActivityMonitor). Só na página padrão do DeskWeb.
          var post = function (message) {
            var handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.deskweb;
            if (!handler) return false;
            handler.postMessage(message);
            return true;
          };
          Object.defineProperty(api, 'open', {
            enumerable: false,
            value: function (url) {
              if (post({ type: 'open', url: String(url || '') })) return true;
              window.open(String(url || ''), '_blank', 'noopener');
              return false;
            }
          });
          Object.defineProperty(api, 'openApp', {
            enumerable: false,
            value: function (id) { return post({ type: 'openApp', id: String(id || '') }); }
          });
          // deskweb.openAgent(id): vai para a sessão de um agente (a aba do iTerm ou o app em que ela roda).
          Object.defineProperty(api, 'openAgent', {
            enumerable: false,
            value: function (id) { return post({ type: 'openAgent', id: String(id || '') }); }
          });
          // deskweb.answer(id, resposta): clique num botão de um aviso na mesa.
          Object.defineProperty(api, 'answer', {
            enumerable: false,
            value: function (id, answer) { return post({ type: 'answer', id: String(id || ''), answer: String(answer || '') }); }
          });
          // deskweb.media(acao, posicao): controla o que está tocando (Ajustes › Monitoramento › Tocando agora).
          // acao: 'play', 'pause', 'toggle', 'next', 'previous' ou 'seek' (com a posição em segundos).
          Object.defineProperty(api, 'media', {
            enumerable: false,
            value: function (action, position) {
              var message = { type: 'media', action: String(action || '') };
              if (typeof position === 'number' && isFinite(position)) message.position = position;
              return post(message);
            }
          });
          // deskweb.profile(acao, { id, where, widget }): 'switch' troca (where: 'all', 'screen' ou 'desk'; widget: leva
          // este widget para o perfil), 'resume' volta às regras, 'follow' solta o perfil fixo, 'settings' abre os Ajustes.
          Object.defineProperty(api, 'profile', {
            enumerable: false,
            value: function (action, options) {
              options = options || {};
              return post({ type: 'profile', action: String(action || ''), id: String(options.id || ''),
                where: String(options.where || 'all'), widget: String(options.widget || '') });
            }
          });
          window.deskweb = api;
        })();
        """
    }

    /// Página padrão: relógio, data e etiqueta de tela/mesa, controlados por `window.deskweb.settings`.
    static var welcome: String { welcomeTemplate.replacingOccurrences(of: "/*TABLES*/{}", with: welcomeTables()) }

    /// Textos do relógio clássico em cada idioma instalado (a página troca sozinha quando o idioma muda).
    private static func welcomeTables() -> String {
        var tables: [String: [String: String]] = [:]
        for pack in AppLocalization.packs {
            guard let bundle = pack.bundle else { continue }
            tables[pack.code] = [
                "Tela cheia": String(localized: "Tela cheia", bundle: bundle),
                "Mesa {n}": String(localized: "Mesa {n}", bundle: bundle),
                "Mesa {n} de {total}": String(localized: "Mesa {n} de {total}", bundle: bundle),
                "DeskWeb · defina uma URL em Ajustes (⌃⌥⌘A)": String(localized: "DeskWeb · defina uma URL em Ajustes (⌃⌥⌘A)", bundle: bundle),
            ]
        }
        let data = (try? JSONSerialization.data(withJSONObject: tables, options: [.sortedKeys])) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    private static let welcomeTemplate = """
        <!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><style>
        html,body{margin:0;height:100%;overflow:hidden;background:#0E1116;color:#F4F4F5;
          font-family:-apple-system,BlinkMacSystemFont,"SF Pro Display",sans-serif;-webkit-font-smoothing:antialiased}
        .ring{position:absolute;left:50%;top:46%;border-radius:50%;transform:translate(-50%,-50%);pointer-events:none}
        .r1{width:100vmin;height:100vmin;border:1px solid rgba(255,255,255,.05)}
        .r2{width:69vmin;height:69vmin;border:1px solid rgba(255,255,255,.07)}
        main{position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:1.6vh;padding-bottom:8vh}
        .chip{display:flex;align-items:center;gap:10px;padding:7px 14px;border-radius:999px;background:rgba(255,255,255,.07);
          border:1px solid rgba(255,255,255,.1);font-size:clamp(12px,1vw,16px);color:#D4D4D8}
        .dot{width:4px;height:4px;border-radius:2px;background:#71717A}
        .time{display:flex;align-items:baseline;gap:.8vw;font-variant-numeric:tabular-nums}
        .hm{font-size:clamp(96px,15.3vw,320px);line-height:1;font-weight:200;letter-spacing:-.045em}
        .ss{font-size:clamp(28px,3.9vw,84px);font-weight:300;color:#A1A1AA}
        .date{font-size:clamp(16px,1.8vw,38px);font-weight:300;color:#D4D4D8}
        footer{position:absolute;left:0;right:0;bottom:4.4vh;display:flex;justify-content:center;align-items:center;gap:10px;font-size:13px;color:#A1A1AA}
        .logo{width:22px;height:22px;border-radius:6px;background:#0A84FF;display:grid;place-items:center}
        .off{display:none!important}
        </style></head><body>
        <div class="ring r1"></div><div class="ring r2"></div>
        <main>
          <div class="chip" id="chip">
            <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8 20h8M12 16v4"/></svg>
            <span id="screen"></span><span class="dot" id="dot"></span><span id="space"></span>
          </div>
          <div class="time" id="time"><span class="hm" id="hm"></span><span class="ss" id="ss"></span></div>
          <div class="date" id="date"></div>
        </main>
        <footer><span class="logo"><svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="13" rx="2"/><path d="M8 21h8M12 17v4"/></svg></span>
          <span id="hint">DeskWeb · defina uma URL em Ajustes (⌃⌥⌘A)</span></footer>
        <script>
        const $ = (id) => document.getElementById(id);
        const pad = (n) => String(n).padStart(2, '0');
        let settings = { clock: true, seconds: false, date: true, context: true };
        // Idioma e formatos do app (Ajustes › Idioma e formatos).
        let fmt = { locale: 'pt-BR', language: 'pt', hourCycle: 'h23', dateStyle: 'auto' };
        // Traduções (de locales/*.json), postas pelo app ao montar a página.
        const TABLES = /*TABLES*/{};
        const t = (text, params) => ((TABLES[fmt.language] || {})[text] || text)
          .replace(/\\{(\\w+)\\}/g, (m, k) => (params && k in params ? params[k] : m));
        const DATES = { short: { dateStyle: 'short' }, medium: { dateStyle: 'medium' },
          long: { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' } };
        function local(run) { try { return run(fmt.locale); } catch (e) { return run('pt-BR'); } }
        const show = (id, on) => $(id).classList.toggle('off', !on);
        function tick() {
          const d = new Date();
          const h12 = fmt.hourCycle === 'h12';
          $('hm').textContent = local((l) => d.toLocaleTimeString(l, { hour: h12 ? 'numeric' : '2-digit', minute: '2-digit', hourCycle: h12 ? 'h12' : 'h23' }));
          $('ss').textContent = pad(d.getSeconds());
          const text = fmt.dateStyle === 'iso'
            ? d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate())
            : local((l) => d.toLocaleDateString(l, DATES[fmt.dateStyle] || { weekday: 'long', day: 'numeric', month: 'long' }));
          $('date').textContent = text.charAt(0).toUpperCase() + text.slice(1);
        }
        function apply(data) {
          if (!data) return;
          settings = Object.assign(settings, data.settings || {});
          fmt = Object.assign(fmt, data.format || {});
          document.documentElement.lang = fmt.locale;
          $('hint').textContent = t('DeskWeb · defina uma URL em Ajustes (⌃⌥⌘A)');
          const s = data.space || {};
          const space = s.fullscreen ? t('Tela cheia')
            : (s.index ? (s.count > 1 ? t('Mesa {n} de {total}', { n: s.index, total: s.count }) : t('Mesa {n}', { n: s.index })) : '');
          $('screen').textContent = data.screen ? data.screen.name : '';
          $('space').textContent = space;
          show('dot', !!space);
          show('time', settings.clock);
          show('ss', settings.seconds);
          show('date', settings.date);
          show('chip', settings.context);
          tick();
        }
        tick(); setInterval(tick, 1000);
        apply(window.deskweb);
        addEventListener('deskweb:change', (e) => apply(e.detail));
        </script></body></html>
        """

    static func error(url: URL?, message: String) -> String {
        """
        <!doctype html><html><head><meta charset="utf-8"><style>
        html,body{margin:0;height:100%;font-family:-apple-system,sans-serif;background:#1b1b1f;color:#ddd}
        body{display:grid;place-items:center}.c{max-width:60vw;text-align:center}
        h1{font-weight:300}code{color:#f99}
        </style></head><body><div class="c"><h1>\(escape(String(localized: "Não foi possível carregar", bundle: .ui)))</h1>
        <p><code>\(escape(url?.absoluteString ?? "-"))</code></p><p>\(escape(message))</p>
        <p style="opacity:.6">\(escape(String(localized: "Corrija a URL ou use “Recarregar” na barra de menu.", bundle: .ui)))</p></div></body></html>
        """
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
