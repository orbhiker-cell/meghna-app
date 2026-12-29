/* Meghna Marketing review widget.
   Paste on any website:  <div id="meghna-reviews" data-c="CLIENT_ID"></div>
                          <script src="https://orbhiker-cell.github.io/meghna-app/widget.js" async></script> */
(function () {
  var el = document.getElementById('meghna-reviews');
  if (!el) return;
  var c = el.getAttribute('data-c');
  if (!c) return;
  var esc = function (s) { return String(s || '').replace(/[&<>"]/g, function (x) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[x]; }); };
  var stars = function (n) { var s = ''; for (var i = 1; i <= 5; i++) s += i <= Math.round(n) ? '★' : '☆'; return s; };
  fetch('https://europe-west2-meghna-marketing.cloudfunctions.net/reviewsWidget?c=' + encodeURIComponent(c))
    .then(function (r) { return r.json(); })
    .then(function (d) {
      if (!d || !d.rating) return;
      var cards = (d.latest || []).map(function (r) {
        return '<div style="flex:0 0 260px;background:#fff;border:1px solid #eee;border-radius:14px;padding:14px;box-shadow:0 2px 8px rgba(0,0,0,.05)">' +
          '<div style="color:#f5a623;font-size:16px">' + stars(r.rating) + '</div>' +
          '<div style="font-size:14px;line-height:1.45;margin:6px 0;max-height:120px;overflow:hidden">' + esc(r.text) + '</div>' +
          '<div style="font-size:12px;color:#666">' + esc(r.author) + (r.when ? ' · ' + esc(r.when) : '') + '</div></div>';
      }).join('');
      el.innerHTML = '<div style="font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif">' +
        '<div style="display:flex;align-items:center;gap:10px;flex-wrap:wrap;margin-bottom:10px">' +
        '<b style="font-size:20px">' + d.rating + '</b><span style="color:#f5a623;font-size:20px">' + stars(d.rating) + '</span>' +
        '<span style="color:#555">' + d.reviews + ' Google reviews</span>' +
        (d.link ? '<a href="' + esc(d.link) + '" target="_blank" rel="noopener" style="margin-left:auto;background:#1a73e8;color:#fff;padding:8px 14px;border-radius:999px;text-decoration:none;font-size:14px">Write a review</a>' : '') +
        '</div><div style="display:flex;gap:12px;overflow-x:auto;padding-bottom:6px">' + cards + '</div>' +
        '<div style="font-size:11px;color:#999;margin-top:4px">Reviews from Google' + (d.maps ? ' · <a href="' + esc(d.maps) + '" target="_blank" rel="noopener" style="color:#999">See all</a>' : '') + '</div></div>';
    })
    .catch(function () {});
})();
