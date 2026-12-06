// 离线支持：网络优先，失败时用缓存（读过的书离线也能看）。不会让新版本被旧缓存卡住。
const CACHE = 'pure-v1'
self.addEventListener('install', () => self.skipWaiting())
self.addEventListener('activate', e => e.waitUntil(self.clients.claim()))
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url)
  if (e.request.method !== 'GET' || u.origin !== location.origin) return
  e.respondWith(fetch(e.request).then(r => {
    if (r.ok) { const c = r.clone(); caches.open(CACHE).then(cache => cache.put(e.request, c)) }
    return r
  }).catch(() => caches.match(e.request).then(r => r || caches.match('./'))))
})
