/* Service worker that adds the COOP and COEP headers on hosts that do not send them. Reloads the page once on the first visit. */
if (typeof document === 'undefined') {
  addEventListener('install', () => skipWaiting());
  addEventListener('activate', e => e.waitUntil(clients.claim()));
  addEventListener('fetch', e => {
    if (e.request.cache === 'only-if-cached' && e.request.mode !== 'same-origin') return;
    e.respondWith(fetch(e.request).then(r => {
      if (!r.status) return r;
      const h = new Headers(r.headers);
      h.set('Cross-Origin-Opener-Policy', 'same-origin'); h.set('Cross-Origin-Embedder-Policy', 'require-corp'); h.set('Cross-Origin-Resource-Policy', 'cross-origin');
      return new Response(r.body, { status: r.status, statusText: r.statusText, headers: h });
    }));
  });
} else if (!crossOriginIsolated && isSecureContext && navigator.serviceWorker && !sessionStorage.coi) {
  sessionStorage.coi = '1';
  navigator.serviceWorker.register('coi.js').then(() => navigator.serviceWorker.ready).then(() => location.reload());
}
