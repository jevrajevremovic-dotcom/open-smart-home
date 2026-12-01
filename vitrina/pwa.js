// Aplikacija na telefonu: service worker, dugme „Instaliraj“ i push obaveštenja (uključivanje po uređaju).
"use strict";

let swRegistracija = null;
let instalacija = null; // događaj beforeinstallprompt (Android/Chrome)
const PWA_ODBIJENO = "vitrina.pwaOdbijeno";
const instaliranaAplikacija = () => matchMedia("(display-mode: standalone)").matches || navigator.standalone === true;

if ("serviceWorker" in navigator && (location.protocol === "https:" || location.hostname === "localhost" || location.hostname === "127.0.0.1")) {
  window.addEventListener("load", () => {
    navigator.serviceWorker.register("/sw.js").then((r) => { swRegistracija = r; osveziPushPanel(); }).catch((e) => console.warn("Service worker:", e));
  });
  // Klik na push obaveštenje dok je aplikacija otvorena: ruter otvara stranu bez ponovnog učitavanja
  navigator.serviceWorker.addEventListener("message", (e) => {
    if (e.data?.tip === "otvori") { const u = new URL(e.data.url); idiNa(u.pathname + u.search); }
    if (e.data?.tip === "obnovi-push") ukljuciPush(true).catch(() => {});
  });
}

/* ---------- instalacija ---------- */
window.addEventListener("beforeinstallprompt", (e) => {
  e.preventDefault();
  instalacija = e;
  document.querySelectorAll("[data-instaliraj]").forEach((b) => (b.hidden = false));
  ponudiInstalaciju();
});
window.addEventListener("appinstalled", () => {
  instalacija = null;
  document.querySelectorAll("[data-instaliraj]").forEach((b) => (b.hidden = true));
  document.getElementById("pwaPonuda")?.remove();
  toast("Aplikacija je instalirana", "check");
});
function ponudiInstalaciju() {
  let odbijeno = 0;
  try { odbijeno = +localStorage.getItem(PWA_ODBIJENO) || 0; } catch { /* privatni režim */ }
  if (!instalacija || instaliranaAplikacija() || Date.now() - odbijeno < 14 * 864e5 || document.getElementById("pwaPonuda")) return;
  if (!matchMedia("(max-width: 760px)").matches) return; // na računaru je dovoljno dugme u podnožju
  const d = document.createElement("div");
  d.id = "pwaPonuda"; d.className = "pwa-ponuda"; d.setAttribute("role", "dialog"); d.setAttribute("aria-label", "Instaliraj aplikaciju");
  d.innerHTML = `<img src="/icon-192.png" alt="" width="40" height="40"><div><b>Geek Srbija na telefonu</b><span class="small muted">Brže otvaranje i obaveštenja o porukama i licitacijama</span></div>
    <button class="btn btn-primary btn-sm" data-instaliraj>Instaliraj</button><button class="pwa-x" data-pwa-zatvori aria-label="Ne sada">${ikona("close", "sm")}</button>`;
  document.body.append(d);
}
document.addEventListener("click", async (e) => {
  if (e.target.closest("[data-pwa-zatvori]")) {
    try { localStorage.setItem(PWA_ODBIJENO, Date.now()); } catch { /* */ }
    document.getElementById("pwaPonuda")?.remove();
    return;
  }
  if (!e.target.closest("[data-instaliraj]")) return;
  if (!instalacija) return uputstvoInstalacije();
  instalacija.prompt();
  const { outcome } = await instalacija.userChoice;
  if (outcome !== "accepted") try { localStorage.setItem(PWA_ODBIJENO, Date.now()); } catch { /* */ }
  instalacija = null;
  document.getElementById("pwaPonuda")?.remove();
});
// Dugme se vidi svuda osim u već instaliranoj aplikaciji; bez sistemske ponude (Samsung, Safari, Firefox…) otvara uputstvo
document.addEventListener("DOMContentLoaded", () => { if (!instaliranaAplikacija()) document.querySelectorAll("[data-instaliraj]").forEach((b) => (b.hidden = false)); });
function uputstvoInstalacije() {
  const ua = navigator.userAgent;
  const ios = /iPhone|iPad|iPod/.test(ua) || (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
  const uAplikaciji = /FBAN|FBAV|FB_IAB|Instagram|Messenger|Line\/|; wv\)/.test(ua);
  let naslov = "Dodaj Geek Srbiju na telefon", koraci;
  if (uAplikaciji) {
    naslov = "Prvo otvori sajt u pregledaču";
    koraci = ["Ovaj prozor je pregledač unutar Facebook-a, Instagrama ili Messenger-a i ne može da instalira aplikaciju.",
      "Dodirni tri tačke (⋮ ili …) gore desno i izaberi <b>Otvori u pregledaču</b> (ili „Open in Chrome / Safari“).",
      "U pregledaču ponovo dodirni <b>Instaliraj aplikaciju</b> u podnožju sajta."];
  } else if (ios) {
    koraci = ["Otvori sajt u <b>Safari</b>-ju (na novijim iPhone-ima radi i u Chrome-u).",
      "Dodirni dugme <b>Podeli</b> (kvadrat sa strelicom nagore), dole na sredini ili gore desno.",
      "Spusti se i izaberi <b>Dodaj na početni ekran</b> (Add to Home Screen), pa <b>Dodaj</b>."];
  } else if (/SamsungBrowser/.test(ua)) {
    koraci = ["Dodirni ikonicu za instalaciju u adresnoj traci (strelica nadole u kvadratu), ako je vidiš.",
      "Ako je nema: dodirni meni <b>☰</b> dole desno, pa <b>Dodaj stranicu u</b> → <b>Početni ekran</b>.",
      "Potvrdi sa <b>Dodaj</b>. Ikonica Geek Srbije se pojavljuje na početnom ekranu."];
  } else if (/Firefox|FxiOS/.test(ua)) {
    koraci = ["Dodirni meni <b>⋮</b> (tri tačke).", "Izaberi <b>Instaliraj</b> ili <b>Dodaj na početni ekran</b>.", "Potvrdi sa <b>Dodaj</b>."];
  } else if (/Android/.test(ua)) {
    koraci = ["Dodirni meni <b>⋮</b> (tri tačke) gore desno u pregledaču.", "Izaberi <b>Instaliraj aplikaciju</b> ili <b>Dodaj na početni ekran</b>.",
      "Potvrdi. Ako opcije nema, otvori sajt u <b>Chrome</b>-u i probaj tamo."];
  } else {
    naslov = "Instaliraj Geek Srbiju na računar";
    koraci = ["U Chrome-u ili Edge-u klikni ikonicu za instalaciju na desnom kraju adresne trake (monitor sa strelicom).",
      "Ili otvori meni pregledača i izaberi <b>Instaliraj Geek Srbija</b> / <b>Aplikacije → Instaliraj ovaj sajt</b>.",
      "Na telefonu: otvori sajt i dodirni <b>Instaliraj aplikaciju</b> u podnožju."];
  }
  prikaziModal(`<div class="modal-box" role="dialog" aria-modal="true" aria-labelledby="instNaslov">
    <h3 id="instNaslov">${naslov}</h3>
    <ol class="pomoc-koraci">${koraci.map((k) => `<li>${k}</li>`).join("")}</ol>
    <p class="small muted">Aplikacija se otvara brže, bez adresne trake, i može da šalje obaveštenja o porukama i licitacijama.</p>
    <div class="row" style="margin-top:14px;justify-content:flex-end"><button class="btn btn-primary" data-close>U redu</button></div></div>`);
}
const dugmeInstaliraj = (klasa = "btn") => `<button type="button" class="${klasa}" data-instaliraj ${instaliranaAplikacija() ? "hidden" : ""}>${ikona("upload")}Instaliraj aplikaciju</button>`;

/* ---------- push obaveštenja ---------- */
const pushPodrzan = () => !!(window.VITRINA_SUPABASE?.vapidPublicKey && "PushManager" in window && "Notification" in window && "serviceWorker" in navigator);
const base64UBajtove = (s) => { const b = atob((s + "=".repeat((4 - (s.length % 4)) % 4)).replace(/-/g, "+").replace(/_/g, "/")); return Uint8Array.from(b, (c) => c.charCodeAt(0)); };

async function pushStanje() {
  if (!pushPodrzan()) return "nepodrzano";
  if (Notification.permission === "denied") return "blokirano";
  const reg = swRegistracija || (await navigator.serviceWorker.getRegistration());
  const sub = reg && (await reg.pushManager.getSubscription());
  return sub && Notification.permission === "granted" ? "ukljuceno" : "iskljuceno";
}
async function ukljuciPush(tiho = false) {
  if (!SERVER?.korisnik) { if (!tiho) traziPrijavu(); return; }
  if (!tiho && (await Notification.requestPermission()) !== "granted") throw new Error("Obaveštenja nisu dozvoljena u pregledaču.");
  if (Notification.permission !== "granted") return;
  const reg = swRegistracija || (await navigator.serviceWorker.ready);
  let sub = await reg.pushManager.getSubscription();
  if (!sub) sub = await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: base64UBajtove(window.VITRINA_SUPABASE.vapidPublicKey) });
  const j = sub.toJSON();
  await SERVER.rpc("sacuvaj_push_pretplatu", { p_endpoint: j.endpoint, p_p256dh: j.keys.p256dh, p_auth: j.keys.auth, p_ua: navigator.userAgent.slice(0, 300) });
}
async function iskljuciPush() {
  const reg = swRegistracija || (await navigator.serviceWorker.getRegistration());
  const sub = reg && (await reg.pushManager.getSubscription());
  if (!sub) return;
  if (SERVER?.korisnik) await SERVER.sb.from("push_subscriptions").delete().eq("endpoint", sub.endpoint);
  await sub.unsubscribe();
}
// Posle prijave na uređaju koji već ima dozvolu: uređaj prelazi na ovog korisnika
async function obnoviPushPosleprijave() {
  if (pushPodrzan() && SERVER?.korisnik && Notification.permission === "granted" && (await pushStanje()) === "ukljuceno") await ukljuciPush(true).catch(() => {});
}

const pushPanelHtml = () => (SERVER?.korisnik && pushPodrzan() ? `<div class="panel push-panel" id="pushPanel"><p class="muted small">Proveravam obaveštenja na ovom uređaju…</p></div>` : "");
async function osveziPushPanel() {
  const el = document.getElementById("pushPanel");
  if (!el) return;
  const st = await pushStanje();
  const tekst = {
    ukljuceno: ["Obaveštenja na ovom uređaju su uključena", "Poruke, ponude, nadmašene licitacije i podsetnici stižu odmah, i kad je aplikacija zatvorena.", `<button class="btn" data-push="proba">Pošalji probno</button><button class="btn btn-ghost" data-push="iskljuci">Isključi</button>`],
    iskljuceno: ["Obaveštenja na telefonu", "Saznaj odmah kad ti neko piše, ponudi više ili kad licitacija ističe.", `<button class="btn btn-primary" data-push="ukljuci">${ikona("bell")}Uključi</button>`],
    blokirano: ["Obaveštenja su blokirana", "Dozvoli ih u podešavanjima pregledača za geeksrbija.in.rs (ikonica katanca pored adrese), pa osveži stranu.", ""],
    nepodrzano: ["", "", ""],
  }[st];
  if (st === "nepodrzano") { el.remove(); return; }
  el.innerHTML = `<span class="si">${ikona("bell")}</span><div style="flex:1"><b>${tekst[0]}</b><span class="small muted" style="display:block">${tekst[1]}</span></div>${tekst[2]}`;
}
document.addEventListener("click", async (e) => {
  const b = e.target.closest("[data-push]");
  if (!b) return;
  b.disabled = true;
  try {
    if (b.dataset.push === "proba") { await SERVER.rpc("probno_obavestenje"); toast("Poslato. Obaveštenje stiže za nekoliko sekundi do minut.", "bell"); b.disabled = false; return; }
    if (b.dataset.push === "ukljuci") { await ukljuciPush(); toast("Obaveštenja su uključena na ovom uređaju", "bell"); }
    else { await iskljuciPush(); toast("Obaveštenja su isključena na ovom uređaju", "bell"); }
  } catch (err) { pushGreska(err); }
  b.disabled = false;
  osveziPushPanel();
});

/* ---------- nova verzija sajta ---------- */
// Jednostrana aplikacija se ne učitava ponovo sama, pa telefon dugo drži staru verziju.
// Kad se aplikacija vrati u prvi plan (i na svakih 30 minuta), proverava se oznaka verzije u index.html;
// ako je nova, strana se osveži kad korisnik ništa ne kuca, a inače ponudi dugme.
const mojaVerzija = () => (document.querySelector('script[src*="app.js?v="]')?.getAttribute("src") || "").split("v=")[1];
let poslednjaProvera = Date.now();
async function proveriNovuVerziju(odmah = false) {
  const moja = mojaVerzija();
  if (!moja || (!odmah && Date.now() - poslednjaProvera < 60e3)) return;
  poslednjaProvera = Date.now();
  try {
    const html = await (await fetch("/", { cache: "no-store" })).text();
    const nova = (html.match(/app\.js\?v=([0-9a-z]+)/) || [])[1];
    if (!nova || nova === moja) return;
    swRegistracija?.update().catch(() => {});
    const kuca = document.activeElement && /^(INPUT|TEXTAREA|SELECT)$/.test(document.activeElement.tagName);
    if (!kuca && $("#modal").hidden) { location.reload(); return; }
    if (document.getElementById("novaVerzija")) return;
    const d = document.createElement("div");
    d.id = "novaVerzija"; d.className = "pwa-ponuda nova-verzija"; d.setAttribute("role", "status");
    d.innerHTML = `<div><b>Nova verzija Geek Srbije</b><span class="small muted">Osveži da dobiješ poslednje izmene.</span></div><button class="btn btn-primary btn-sm" type="button">Osveži</button>`;
    d.querySelector("button").addEventListener("click", () => location.reload());
    document.body.append(d);
  } catch { /* bez interneta: proveriće se sledeći put */ }
}
document.addEventListener("visibilitychange", () => { if (document.visibilityState === "visible") proveriNovuVerziju(); });
setInterval(() => document.visibilityState === "visible" && proveriNovuVerziju(true), 30 * 60e3);

// „Registration failed - push service error“: pregledač nema dostupan push servis. Najčešće Brave, koji ga podrazumevano isključuje.
async function pushGreska(err) {
  const m = String(err?.message || err);
  if (!/push service|registration failed|AbortError|not supported/i.test(m) && err?.name !== "AbortError") return toast(porukaGreske(err), "close");
  const brave = !!(navigator.brave && (await navigator.brave.isBrave?.().catch(() => false)));
  prikaziModal(`<div class="modal-box" role="dialog" aria-modal="true" aria-labelledby="pushPomocNaslov">
    <h3 id="pushPomocNaslov">Pregledač je blokirao obaveštenja</h3>
    ${brave ? `<p>Brave podrazumevano isključuje servis za push obaveštenja. Uključi ga jednom i radiće za sve sajtove:</p>
      <ol class="pomoc-koraci"><li>Otvori <b>Podešavanja</b> u Brave-u (tri tačke → Settings)</li><li><b>Privacy and security</b></li>
      <li>Uključi <b>Use Google services for push messaging</b></li><li>Zatvori i ponovo otvori Brave, pa ovde klikni „Uključi“</li></ol>
      <p class="small muted">Na računaru: adresa <code>brave://settings/privacy</code>, ista opcija.</p>`
    : `<p>Ovaj pregledač trenutno ne može da primi push obaveštenja (npr. režim privatnosti, isključeni Google servisi ili zastareli pregledač). Probaj u Chrome-u ili instaliraj Geek Srbiju kao aplikaciju, pa ponovo klikni „Uključi“.</p>`}
    <p class="small muted">Do tada obaveštenja stižu na sajtu (zvono) i e-mailom.</p>
    <div class="row" style="margin-top:14px;justify-content:flex-end"><button class="btn btn-primary" data-close>U redu</button></div></div>`);
}

/* ---------- beleženje grešaka ---------- */
// Greške iz naših skripti idu u bazu (admin → Greške). Greške dodataka pregledača i tuđih skripti se preskaču.
(() => {
  let poslato = 0;
  const NEBITNO = /ResizeObserver|Script error|Load failed|NetworkError|Failed to fetch|AbortError|The operation was aborted|turnstile|chrome-extension|moz-extension|safari-(web-)?extension|ethereum|selectedAddress|__gCrWeb|webkit\.messageHandlers/i;
  function zapisi(poruka, izvor) {
    if (!SERVER || poslato >= 5 || !poruka || NEBITNO.test(poruka + " " + (izvor || ""))) return;
    poslato++;
    SERVER.sb.rpc("zapisi_gresku", { p_poruka: String(poruka).slice(0, 500), p_izvor: (izvor || "").slice(0, 2000),
      p_url: location.pathname + location.search, p_ua: navigator.userAgent, p_verzija: mojaVerzija() || null }).then(() => {}, () => {});
  }
  window.addEventListener("error", (e) => {
    if (e.filename && !e.filename.startsWith(location.origin)) return;
    zapisi(e.message, e.error?.stack || `${e.filename}:${e.lineno}:${e.colno}`);
  });
  window.addEventListener("unhandledrejection", (e) => {
    const r = e.reason;
    if (r && (r.code || r.status)) return;   // greške baze i mreže (npr. RLS) već prikazuje sam sajt
    zapisi(r?.message || String(r), r?.stack || "");
  });
})();
