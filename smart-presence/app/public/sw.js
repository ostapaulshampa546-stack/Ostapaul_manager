/*
 * SMART PRESENCE — travail sans internet (étape 5b).
 * Garde seulement : les fichiers de l'application (/_next/static), la page de scan et les pages d'appel,
 * pour pouvoir la rouvrir sans internet. Rien d'autre (aucune donnée d'élève, aucune photo).
 * Les pages gardées sont effacées à la déconnexion.
 */
const STATIC = "sp-static-v1";
const PAGES = "sp-pages";
const SCAN_PAGE = /^\/ecole\/[0-9a-f-]{36}\/(scan|appel\/[0-9a-f-]{36})$/;

self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", (e) => e.waitUntil(self.clients.claim()));

self.addEventListener("fetch", (event) => {
  const req = event.request;
  if (req.method !== "GET") return;                       // envois (scans) : jamais interceptés
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;

  // Fichiers de l'application : ne changent jamais (nom unique) → d'abord le cache
  if (url.pathname.startsWith("/_next/static/") || url.pathname === "/icone.svg") {
    event.respondWith(caches.open(STATIC).then(async (c) => {
      const hit = await c.match(req);
      if (hit) return hit;
      const res = await fetch(req);
      if (res.ok) await c.put(req, res.clone());
      return res;
    }));
    return;
  }

  // Page de scan : d'abord internet, sinon la dernière copie
  if (req.mode === "navigate" && SCAN_PAGE.test(url.pathname)) {
    event.respondWith(fetch(req).then((res) => {
      if (res.ok && !res.redirected) { const copy = res.clone(); caches.open(PAGES).then((c) => c.put(url.pathname, copy)); }
      return res;
    }).catch(async () => (await caches.match(url.pathname)) ??
      new Response("<!doctype html><meta charset=utf-8><title>Sans internet</title><p style='font:18px sans-serif;padding:24px'>Pas d'internet. Ouvrez une première fois la page de scan avec internet.</p>",
                   { headers: { "Content-Type": "text/html; charset=utf-8" } })));
  }
});
