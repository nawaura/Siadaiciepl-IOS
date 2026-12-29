(function () {
  if (window.__siadaHook) return;
  window.__siadaHook = true;

  function post(msg) {
    try { window.webkit.messageHandlers.siada.postMessage(msg); } catch (e) {}
  }
  function isIntercity(u) { return /intercity\.pl/i.test(u) && !/\.(js|css|png|jpg|woff2?)(\?|$)/i.test(u); }

  function freeSeats(svgText) {
    var doc = new DOMParser().parseFromString(svgText, 'image/svg+xml');
    var seats = [];
    Array.prototype.forEach.call(doc.getElementsByTagName('g'), function (g) {
      var aria = g.getAttribute('aria-label') || '';
      var low = aria.toLowerCase();
      if (low.indexOf('wolne') < 0 || /niedost[eę]pne/.test(low)) return;
      var t = g.getElementsByTagName('text')[0];
      var num = t ? t.textContent.trim() : '';
      if (!/^\d+$/.test(num)) {
        var m = aria.match(/miejsce\s+(\d+)/i);
        num = m ? m[1] : '';
      }
      if (num && seats.indexOf(num) < 0) seats.push(num);
    });
    return seats.sort(function (a, b) { return a - b; });
  }

  function handle(url, status, getText) {
    if (!isIntercity(url)) return;
    var svg = url.match(/\/grm\/wagon\/svg\/wbnet(?:_v2)?\/[^\/]+\/[^\/]+\/([^\/]+)\//i);
    var sklad = /\/grm\/sklad\/wbnet\//i.test(url);
    if (status >= 400) { post({ type: 'error', status: status, url: url.split('?')[0] }); return; }
    if (!svg && !sklad) return;
    Promise.resolve(getText()).then(function (text) {
      if (sklad) post({ type: 'sklad', size: text.length });
      else if (text.toLowerCase().indexOf('<svg') >= 0) post({ type: 'wagon', wagon: svg[1], seats: freeSeats(text) });
    }).catch(function (e) { post({ type: 'error', status: 0, url: String(e) }); });
  }

  var origFetch = window.fetch;
  if (origFetch) {
    window.fetch = function () {
      return origFetch.apply(this, arguments).then(function (resp) {
        handle(resp.url || '', resp.status, function () { return resp.clone().text(); });
        return resp;
      });
    };
  }

  var origOpen = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function (method, url) {
    var xhr = this;
    var requested = String(url);
    xhr.addEventListener('load', function () {
      handle(xhr.responseURL || requested, xhr.status, function () {
        if (xhr.responseType === '' || xhr.responseType === 'text') return xhr.responseText;
        if (xhr.responseType === 'json') return JSON.stringify(xhr.response);
        if (xhr.responseType === 'blob') return xhr.response.text();
        if (xhr.responseType === 'arraybuffer') return new TextDecoder().decode(xhr.response);
        return '';
      });
    });
    return origOpen.apply(this, arguments);
  };

  post({ type: 'frame', host: location.host });
})();
