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
  window.deskweb = api;
})(__CONTEXT__, __SYSTEM__);
