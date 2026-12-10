const CACHE_NAME = 'progest-mz-v47-6-7';
const APP_SHELL = ['./', './index.html', './config.js'];
self.addEventListener('install', event => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE_NAME);
    // Cache each available shell file independently: missing optional assets
    // must never abort installation of the service worker.
    await Promise.all(APP_SHELL.map(async path => {
      try {
        const response = await fetch(path, {cache: 'no-cache'});
        if (response.ok) await cache.put(path, response);
      } catch (e) { /* first online visit can still load from network */ }
    }));
    await self.skipWaiting();
  })());
});
self.addEventListener('activate', event => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys.filter(k => k.startsWith('progest-mz-') && k !== CACHE_NAME).map(k => caches.delete(k)));
    await self.clients.claim();
  })());
});
self.addEventListener('message', event => {
  if (event.data?.type === 'SKIP_WAITING') self.skipWaiting();
  if (event.data?.type === 'CHECK_UPDATE') self.registration.update().catch(() => {});
});
self.addEventListener('fetch', event => {
  const req = event.request;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin || req.method !== 'GET') return;
  if (req.mode === 'navigate') {
    event.respondWith(fetch(req).then(response => {
      if (response.ok) caches.open(CACHE_NAME).then(c => c.put('./index.html', response.clone()));
      return response;
    }).catch(async () => (await caches.match(req)) || (await caches.match('./index.html')) || Response.error()));
    return;
  }
  event.respondWith(fetch(req).then(response => {
    if (response.ok) caches.open(CACHE_NAME).then(c => c.put(req, response.clone()));
    return response;
  }).catch(() => caches.match(req).then(hit => hit || Response.error())));
});
