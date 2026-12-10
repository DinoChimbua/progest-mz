/* ProGest MZ V47.7.1 — cache seguro e actualizável */
const CACHE_NAME = 'progest-mz-v47-7-1';
const APP_SHELL = ['./', './index.html', './manifest.json', './favicon.ico', './favicon.png', './icons/icon-192.png', './icons/icon-512.png', './icons/icon-192-maskable.png', './icons/icon-512-maskable.png'];
self.addEventListener('install', event => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE_NAME);
    await Promise.all(APP_SHELL.map(async path => {
      try { const response = await fetch(path, {cache:'no-cache'}); if (response.ok) await cache.put(path, response); } catch (_) {}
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
  const req = event.request; const url = new URL(req.url);
  if (req.method !== 'GET' || url.origin !== self.location.origin) return;
  if (req.mode === 'navigate' || req.destination === 'document') {
    event.respondWith((async () => {
      try { const fresh = await fetch(req); if (fresh.ok) (await caches.open(CACHE_NAME)).put('./index.html', fresh.clone()); return fresh; }
      catch (_) { return (await caches.match(req)) || (await caches.match('./index.html')) || Response.error(); }
    })());
    return;
  }
  event.respondWith((async () => {
    const cached = await caches.match(req); if (cached) return cached;
    try { const fresh = await fetch(req); if (fresh.ok) (await caches.open(CACHE_NAME)).put(req, fresh.clone()); return fresh; }
    catch (_) { return cached || Response.error(); }
  })());
});
