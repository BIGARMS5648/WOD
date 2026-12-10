// Ashen Abyss: the service worker. A second visit, and play with no connection, without fetching the
// game's 170 MB of models, pictures and sounds again.
// - assets/ and vendor/ (heavy, and changed only with a build): from the cache once fetched;
// - everything else (the page, its scripts and styles, the rules' bundle): from the network when it
//   answers, so a new version shows at once, and from the cache when it does not.
// VERSION is a digest of assets/ and vendor/, written by tools/build_web.py: when it changes, this
// file changes, the browser takes the new worker, and the old cache is dropped.
const VERSION = '48619e44c4b3';
const CACHE = 'ashen-abyss-' + VERSION;
const HEAVY = /\/(assets|vendor)\//;

self.addEventListener('install', () => self.skipWaiting());

self.addEventListener('activate', (e) => {
  e.waitUntil(caches.keys()
    .then((keys) => Promise.all(keys.filter((k) => k.startsWith('ashen-abyss-') && k !== CACHE).map((k) => caches.delete(k))))
    .then(() => self.clients.claim()));
});

// (only whole answers are kept: a 206 part of a file cannot be)
function keep(req, res) {
  if (res.status !== 200 || res.type !== 'basic') return;
  const copy = res.clone();
  caches.open(CACHE).then((c) => c.put(req, copy)).catch(() => {});
}

self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET' || req.headers.has('range')) return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;
  if (HEAVY.test(url.pathname)) {
    e.respondWith(caches.open(CACHE).then((c) => c.match(req)).then((hit) => hit || fetch(req).then((res) => { keep(req, res); return res; })));
    return;
  }
  e.respondWith(fetch(req)
    .then((res) => { keep(req, res); return res; })
    .catch(() => caches.match(req, { ignoreSearch: req.mode === 'navigate' }).then((hit) => hit || Response.error())));
});
