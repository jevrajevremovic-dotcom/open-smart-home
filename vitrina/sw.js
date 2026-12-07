// Geek Srbija: service worker. Aplikacija radi i bez interneta (poslednje viđene strane) i prima push obaveštenja.
// VERZIJA menja scripts/objavi.sh pri svakoj objavi, pa se stari keš briše.
const VERZIJA = "razvoj";
const KES = `geeksrbija-${VERZIJA}`;
const OSNOVA = ["/", "/manifest.webmanifest", "/logo-tamna.png", "/logo-svetla.png", "/icon-192.png", "/badge-96.png"];

self.addEventListener("install", (e) => {
  e.waitUntil(caches.open(KES).then((k) => k.addAll(OSNOVA)).then(() => self.skipWaiting()));
});

self.addEventListener("activate", (e) => {
  e.waitUntil((async () => {
    for (const ime of await caches.keys()) if (ime.startsWith("geeksrbija-") && ime !== KES) await caches.delete(ime);
    await self.clients.claim();
  })());
});

const statican = (url) => /\.(js|css|svg|png|jpg|webp|woff2?)$/.test(url.pathname);
const spoljniStatican = (url) => /^(cdn\.jsdelivr\.net|fonts\.googleapis\.com|fonts\.gstatic\.com)$/.test(url.hostname);

self.addEventListener("fetch", (e) => {
  const req = e.request;
  if (req.method !== "GET") return;
  const url = new URL(req.url);
  // Podaci (Supabase) i sve ostalo sa drugih adresa idu direktno na mrežu
  if (url.origin !== location.origin && !spoljniStatican(url)) return;
  // Zasebni sajtovi u podfasciklama (portfoliji) idu mimo service workera
  if (/^\/(andrijana-portfolio|portfolio(\/|$))/.test(url.pathname)) return;

  // Strane: prvo mreža, a bez interneta poslednja sačuvana aplikacija (ruter sam bira stranu)
  if (req.mode === "navigate") {
    e.respondWith((async () => {
      try {
        const odg = await fetch(req);
        if (odg.ok) (await caches.open(KES)).put("/", odg.clone());
        return odg;
      } catch {
        return (await caches.match("/")) || new Response("Nema internet veze.", { status: 503, headers: { "Content-Type": "text/plain; charset=utf-8" } });
      }
    })());
    return;
  }

  // Skripte, stilovi, slike i fontovi: iz keša odmah, a u pozadini se osvežavaju (fajlovi sa ?v= se ne menjaju)
  if (statican(url) || spoljniStatican(url)) {
    e.respondWith((async () => {
      const kes = await caches.open(KES);
      const sacuvano = await kes.match(req);
      const sveze = fetch(req).then((odg) => { if (odg.ok || odg.type === "opaque") kes.put(req, odg.clone()); return odg; }).catch(() => sacuvano);
      return sacuvano || sveze;
    })());
  }
});

/* ---------- push obaveštenja ---------- */
self.addEventListener("push", (e) => {
  let p = {};
  try { p = e.data ? e.data.json() : {}; } catch { p = { title: "Geek Srbija", body: e.data?.text() || "" }; }
  e.waitUntil(self.registration.showNotification(p.title || "Geek Srbija", {
    body: p.body || "",
    icon: "/icon-192.png",
    badge: "/badge-96.png",
    tag: p.tag,
    renotify: !!p.tag,
    data: { url: p.url || "/" },
    lang: "sr",
  }));
});

self.addEventListener("notificationclick", (e) => {
  e.notification.close();
  const cilj = new URL(e.notification.data?.url || "/", location.origin).href;
  e.waitUntil((async () => {
    const prozori = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    const otvoren = prozori.find((c) => new URL(c.url).origin === location.origin);
    if (otvoren) {
      await otvoren.focus();
      otvoren.postMessage({ tip: "otvori", url: cilj });
      return;
    }
    await self.clients.openWindow(cilj);
  })());
});

// Pregledač je sam promenio pretplatu (istekla): javi stranici da je sačuva ponovo
self.addEventListener("pushsubscriptionchange", (e) => {
  e.waitUntil(self.clients.matchAll({ type: "window" }).then((ps) => ps.forEach((c) => c.postMessage({ tip: "obnovi-push" }))));
});
