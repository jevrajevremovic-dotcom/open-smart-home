// Događaji: sajmovi, buvljaci, berze i turniri. Termini (i oni koji se ponavljaju), „Idem“, prodavci koji dolaze,
// predlog događaja sa uvozom teksta (npr. sa Facebooka) i strana jednog događaja.
"use strict";

const VRSTE_DOGADJAJA = ["Sajam", "Buvljak", "Berza", "Turnir", "Festival", "Izložba", "Susret", "Razmena"];
const idem = () => store.get("idem", []);
const datumDogadjaja = (d) => new Date(d);
const ymd = (dt) => `${dt.getFullYear()}-${String(dt.getMonth() + 1).padStart(2, "0")}-${String(dt.getDate()).padStart(2, "0")}`;
const lokalno = (dt) => `${ymd(dt)}T${String(dt.getHours()).padStart(2, "0")}:${String(dt.getMinutes()).padStart(2, "0")}`;
const vremeDogadjaja = (s) => datumDogadjaja(s).toLocaleTimeString("sr-Latn-RS", { hour: "2-digit", minute: "2-digit" });
const REDNI = { 1: "prve", 2: "druge", 3: "treće", 4: "četvrte", "-1": "poslednje" };
const DANI_GEN = ["nedelje", "ponedeljka", "utorka", "srede", "četvrtka", "petka", "subote"];
function opisPonavljanja(p, pocetak) {
  if (!p) return "";
  const dan = DANI_GEN[datumDogadjaja(pocetak).getDay()];
  return p.tip === "nedeljno" ? `Svake ${dan}` : `Svake ${REDNI[p.nedelja] || "prve"} ${dan} u mesecu`;
}

/* ---------- termini: događaj koji se ponavlja daje više termina ---------- */
const KORAK_DANA = 864e5;
function terminiDogadjaja(d, napred = 120) {
  const p0 = datumDogadjaja(d.pocetak), trajanje = datumDogadjaja(d.kraj) - p0;
  const termin = (dt, dan) => ({ ...d, kljuc: dan ? `${d.id}~${dan}` : d.id, dan, pocetak: lokalno(dt), kraj: lokalno(new Date(dt.getTime() + trajanje)) });
  if (!d.ponavljanje) return [termin(p0, null)];
  const granica = Math.min(Date.now() + napred * KORAK_DANA, d.ponavljanje.do ? Date.parse(d.ponavljanje.do + "T23:59") : Infinity);
  const out = [];
  if (d.ponavljanje.tip === "nedeljno") {
    for (let t = new Date(p0); t.getTime() <= granica && out.length < 60; t = new Date(t.getTime() + 7 * KORAK_DANA)) out.push(termin(t, ymd(t)));
  } else {
    const n = +d.ponavljanje.nedelja || 1, wd = p0.getDay();
    for (let m = 0; m < 24; m++) {
      const prvi = new Date(p0.getFullYear(), p0.getMonth() + m, 1, p0.getHours(), p0.getMinutes());
      let t;
      if (n > 0) { t = new Date(prvi); t.setDate(1 + ((wd - prvi.getDay() + 7) % 7) + (n - 1) * 7); if (t.getMonth() !== prvi.getMonth()) continue; }
      else { t = new Date(prvi.getFullYear(), prvi.getMonth() + 1, 0, p0.getHours(), p0.getMinutes()); t.setDate(t.getDate() - ((t.getDay() - wd + 7) % 7)); }
      if (t < p0) continue;
      if (t.getTime() > granica) break;
      out.push(termin(t, ymd(t)));
    }
  }
  return out;
}
const odobreni = () => DOGADJAJI.filter((d) => !d.status || d.status === "odobren");
const sledeciDogadjaji = () => odobreni().flatMap((d) => terminiDogadjaja(d)).filter((t) => datumDogadjaja(t.kraj) > new Date()).sort((a, b) => a.pocetak.localeCompare(b.pocetak));
const nadjiTermin = (kljuc) => {
  const [id, dan] = String(kljuc).split("~"), d = DOGADJAJI.find((x) => x.id === id);
  if (!d) return null;
  return terminiDogadjaja(d, 400).find((t) => t.kljuc === kljuc) || (dan ? null : terminiDogadjaja(d)[0]);
};

/* ---------- ko ide, ko prodaje ---------- */
function brojIde(t) {
  const on = idem().includes(t.kljuc);
  if (!SERVER) return (t.dan ? Math.max(3, t.ide - 10) : t.ide) + (on ? 1 : 0);
  const baza = SERVER.dolasci?.[t.kljuc] ?? (t.dan ? 0 : t.ide || 0);
  return baza - (SERVER.idemPocetno?.has(t.kljuc) ? 1 : 0) + (on ? 1 : 0);
}
const prodavciNa = (t) => PRODAJU_NA.filter((x) => x.dogadjaj === t.id && (x.dan || null) === (t.dan || null));
const mojaProdaja = (t) => prodavciNa(t).find((x) => x.ime === ja());
const dolazakNaDogadjaje = (ime) => sledeciDogadjaji().filter((t) => prodavciNa(t).some((x) => x.ime === ime));
const ideTekst = (n) => (n ? `${n} ${n % 10 === 1 && n % 100 !== 11 ? "kolekcionar ide" : "kolekcionara ide"}` : "Budi prvi koji ide");

function icsFajl(d) {
  const f = (s) => s.replace(/[-:]/g, "") + "00";
  const tekst = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Geek Srbija//SR", "BEGIN:VEVENT", `UID:${d.kljuc || d.id}@geeksrbija.in.rs`,
    `DTSTART:${f(d.pocetak)}`, `DTEND:${f(d.kraj)}`, `SUMMARY:${d.naziv}`, `LOCATION:${d.mesto}, ${d.grad}`,
    `DESCRIPTION:${(d.opis || "").replace(/\n/g, "\\n")}`, `URL:${location.origin}/dogadjaj/${d.kljuc || d.id}`, "END:VEVENT", "END:VCALENDAR"].join("\r\n");
  const a = document.createElement("a");
  a.href = URL.createObjectURL(new Blob([tekst], { type: "text/calendar" }));
  a.download = `${d.id}-vitrina.ics`;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 1000);
}

// „Dodaj u kalendar“: na telefonu se otvara aplikacija kalendara, ne sajt.
// Android: Chrome ne dozvoljava sajtu da direktno otvori ekran „novi događaj“ u aplikaciji (intent bez BROWSABLE),
// pa koristimo ono što sistem sam predaje aplikaciji: Google link koji otvara aplikaciju Google kalendar
// (ako je instalirana) i .ics fajl koji otvara kalendar telefona (Samsung, Xiaomi…). iPhone: .ics otvara Apple kalendar.
function izborKalendara(d) {
  if (!d) return;
  const ua = navigator.userAgent, android = /Android/i.test(ua), ios = /iPhone|iPad|iPod/.test(ua) || (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
  const gg = (x) => x.replace(/[-:]/g, "").slice(0, 13) + "00";
  const kljuc = d.kljuc || d.id, mesto = `${d.mesto}, ${d.grad}`, link = `${location.origin}/dogadjaj/${kljuc}`, opis = `${(d.opis || "").trim()}\n\n${link}`.trim();
  const googleApp = "https://www.google.com/calendar/event?" + new URLSearchParams({ action: "TEMPLATE", text: d.naziv, dates: `${gg(d.pocetak)}/${gg(d.kraj)}`, ctz: "Europe/Belgrade", location: mesto, details: opis });
  const google = "https://calendar.google.com/calendar/render?" + new URLSearchParams({ action: "TEMPLATE", text: d.naziv, dates: `${gg(d.pocetak)}/${gg(d.kraj)}`, ctz: "Europe/Belgrade", location: mesto, details: opis });
  const outlook = "https://outlook.live.com/calendar/0/deeplink/compose?" + new URLSearchParams({ path: "/calendar/action/compose", rru: "addevent", subject: d.naziv, startdt: d.pocetak + ":00", enddt: d.kraj + ":00", location: mesto, body: opis });
  const ics = `/kalendar.php?d=${encodeURIComponent(kljuc)}`;
  const stavka = (href, ik, naslov, opisStavke, noviProzor) => `<a class="kal-izbor" href="${esc(href)}" ${noviProzor ? 'target="_blank" rel="noopener"' : ""}><span class="kal-ik">${ik}</span><span><b>${naslov}</b><span class="small muted">${opisStavke}</span></span>${ikona("arrow", "sm")}</a>`;
  const icsDugme = (ik, naslov, opisStavke) => `<button type="button" class="kal-izbor" data-ics-fajl="${esc(kljuc)}"><span class="kal-ik">${ik}</span><span><b>${naslov}</b><span class="small muted">${opisStavke}</span></span></button>`;
  const apple = SERVER ? stavka(ics, "A", "Apple kalendar", ios ? "Otvara aplikaciju Kalendar" : "iPhone, iPad i Mac") : icsDugme("A", "Apple kalendar", "iPhone, iPad i Mac");
  const fajl = SERVER ? stavka(ics + "&preuzmi=1", "↓", "Preuzmi .ics fajl", "Za ostale kalendare (Thunderbird…)") : icsDugme("↓", "Preuzmi .ics fajl", "Za ostale kalendare");
  let lista;
  if (android) lista = [
    stavka(googleApp, "G", "Google kalendar", "Otvara aplikaciju ako je instalirana"),
    SERVER ? stavka(ics, "📅", "Kalendar telefona", "Samsung, Xiaomi i drugi: otvori preuzeti fajl") : icsDugme("📅", "Kalendar telefona", "Samsung, Xiaomi i drugi"),
    stavka(outlook, "O", "Outlook", "Outlook.com, Hotmail", true)];
  else if (ios) lista = [apple, stavka(google, "G", "Google kalendar", "Otvara se u pregledaču", true), stavka(outlook, "O", "Outlook", "Otvara se u pregledaču", true), fajl];
  else lista = [stavka(google, "G", "Google kalendar", "Gmail nalog", true), apple, stavka(outlook, "O", "Outlook", "Outlook.com, Hotmail, Microsoft nalog", true), fajl];
  prikaziModal(`<div class="modal-box" role="dialog" aria-modal="true" aria-labelledby="kalNaslov">
    <h3 id="kalNaslov">Dodaj u kalendar</h3>
    <p class="muted small" style="margin:-4px 0 14px">${esc(d.naziv)} · ${esc(new Date(d.pocetak).toLocaleDateString("sr-Latn-RS", { weekday: "long", day: "numeric", month: "long" }))} u ${esc(d.pocetak.slice(11, 16))}</p>
    <div class="kal-lista">${lista.join("")}</div>
    <p class="small muted" style="margin-top:12px">${ikona("bell", "sm")} ${android ? "Podseti se u aplikaciji kalendara posle čuvanja." : "Kalendar te podseća 2 sata pre početka."}</p>
    <div class="row" style="margin-top:14px;justify-content:flex-end"><button class="btn btn-ghost" data-close>Zatvori</button></div></div>`);
}

function dogadjajKartica(t) {
  const p = datumDogadjaja(t.pocetak), on = idem().includes(t.kljuc), pr = prodavciNa(t);
  return `<article class="event">
    <a class="ev-date" href="/dogadjaj/${t.kljuc}" aria-hidden="true" tabindex="-1"><b>${p.getDate()}</b><span>${p.toLocaleDateString("sr-Latn-RS", { month: "short" })}</span></a>
    <div class="ev-body">
      <div class="ev-tags"><span class="badge">${esc(t.tip)}</span>${t.ponavljanje ? `<span class="badge b-trade">${ikona("undo")}${esc(opisPonavljanja(t.ponavljanje, t.pocetak))}</span>` : ""}</div>
      <h3><a href="/dogadjaj/${t.kljuc}">${esc(t.naziv)}</a></h3>
      <p class="small muted">${ikona("pin", "sm")} ${esc(t.mesto)}${t.mesto ? ", " : ""}${esc(t.grad)} · ${p.toLocaleDateString("sr-Latn-RS", { weekday: "long" })} ${vremeDogadjaja(t.pocetak)}–${vremeDogadjaja(t.kraj)}</p>
      ${t.opis ? `<p class="ev-opis">${esc(t.opis)}</p>` : ""}
      <div class="row ev-actions">
        ${dugmeDolazim(t)}
        <a class="btn btn-ghost ev-detalji" href="/dogadjaj/${t.kljuc}">Detalji</a>
        <span class="muted small">${ideTekst(brojIde(t))}${pr.length ? ` · ${pr.length} ${pr.length === 1 ? "prodavac" : "prodavaca"}` : ""}</span>
      </div>
    </div></article>`;
}

/* ---------- lista ---------- */
RUTE.dogadjaji = ([pod], params) => {
  if (pod === "novi") return formaDogadjaja(params);
  const g = params.get("grad") || "", tip = params.get("tip") || "";
  const svi = sledeciDogadjaji();
  const lista = svi.filter((d) => (!g || d.grad === g) && (!tip || d.tip === tip));
  const gradovi = [...new Set(svi.map((d) => d.grad))], tipovi = [...new Set(svi.map((d) => d.tip))];
  const link = (k, v) => { const p = new URLSearchParams(params); v ? p.set(k, v) : p.delete(k); return "/dogadjaji" + (p.toString() ? "?" + p : ""); };
  const poMesecu = {};
  lista.forEach((d) => { const m = datumDogadjaja(d.pocetak).toLocaleDateString("sr-Latn-RS", { month: "long", year: "numeric" }); (poMesecu[m] ||= []).push(d); });
  const moji = SERVER?.korisnik ? DOGADJAJI.filter((d) => d.mojPredlog && d.status !== "odobren") : [];
  const html = `<section class="section">
    <div class="cene-head"><div><span class="eyebrow">${ikona("calendar", "sm")} Uskoro</span><h1>Događaji</h1>
      <p class="muted">Sajmovi, buvljaci, berze i turniri širom Srbije. Označi da ideš, a prodavci javljaju šta donose.</p></div>
      <a class="btn btn-primary" href="/dogadjaji/novi">${ikona("plus")}Predloži događaj</a></div>
    ${moji.length ? `<div class="panel"><b>Tvoji predlozi</b><ul class="sales-list">${moji.map((d) => `<li><span>${esc(d.naziv)} <span class="muted small">· ${datumDogadjaja(d.pocetak).toLocaleDateString("sr-Latn-RS")}</span></span>
      <span class="small ${d.status === "odbijen" ? "danger-t" : "muted"}">${d.status === "odbijen" ? `Odbijen${d.napomena ? ": " + esc(d.napomena) : ""}` : "Čeka odobrenje"}</span></li>`).join("")}</ul></div>` : ""}
    <div class="chips" style="margin-top:20px" aria-label="Grad"><a class="chip ${!g ? "on" : ""}" href="${link("grad", "")}">Svi gradovi</a>${gradovi.map((x) => `<a class="chip ${g === x ? "on" : ""}" href="${link("grad", x)}">${esc(x)}</a>`).join("")}</div>
    <div class="chips" style="margin-top:10px" aria-label="Vrsta"><a class="chip ${!tip ? "on" : ""}" href="${link("tip", "")}">Sve vrste</a>${tipovi.map((x) => `<a class="chip ${tip === x ? "on" : ""}" href="${link("tip", x)}">${esc(x)}</a>`).join("")}</div>
    ${lista.length ? Object.entries(poMesecu).map(([m, ds]) => `<h2 class="month">${m}</h2><div class="events">${ds.map(dogadjajKartica).join("")}</div>`).join("")
      : prazno("calendar", "Nema događaja za ovaj izbor.", "/dogadjaji/novi", "Predloži događaj")}
  </section>`;
  return { html, naslov: "Događaji" };
};

/* ---------- jedan događaj ---------- */
RUTE.dogadjaj = ([kljuc]) => {
  const t = nadjiTermin(decodeURIComponent(kljuc || ""));
  if (!t) return { naslov: "Događaj", html: `<div class="section">${prazno("calendar", "Događaj ne postoji ili je završen.", "/dogadjaji", "Svi događaji")}</div>` };
  const p = datumDogadjaja(t.pocetak), on = idem().includes(t.kljuc), pr = prodavciNa(t), moj = mojaProdaja(t);
  const kraj = datumDogadjaja(t.kraj), visedan = ymd(p) !== ymd(kraj);
  const kada = visedan ? `${p.toLocaleDateString("sr-Latn-RS", { day: "numeric", month: "long" })} – ${kraj.toLocaleDateString("sr-Latn-RS", { day: "numeric", month: "long", year: "numeric" })}`
    : `${p.toLocaleDateString("sr-Latn-RS", { weekday: "long", day: "numeric", month: "long", year: "numeric" })}, ${vremeDogadjaja(t.pocetak)}–${vremeDogadjaja(t.kraj)}`;
  const mapa = `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(`${t.mesto}, ${t.grad}`)}`;
  const drugiTermini = t.ponavljanje ? terminiDogadjaja(DOGADJAJI.find((x) => x.id === t.id)).filter((x) => x.kljuc !== t.kljuc && datumDogadjaja(x.kraj) > new Date()).slice(0, 6) : [];
  const nosi = oglasiNaTerminu(t);
  const robaProdavaca = sviOglasi().filter((o) => pr.some((x) => x.ime === o.prodavac) && !blokiran(o.prodavac) && !nosi.includes(o)).slice(0, 8);
  const istice = datumDogadjaja(t.kraj) < new Date();
  return { naslov: t.naziv, html: `<nav class="crumbs" aria-label="Putanja"><a href="/dogadjaji">Događaji</a><span aria-hidden="true">/</span><span aria-current="page">${esc(t.naziv)}</span></nav>
    <section class="event-head">
      <div class="ev-date big"><b>${p.getDate()}</b><span>${p.toLocaleDateString("sr-Latn-RS", { month: "short" })}</span></div>
      <div>
        <div class="ev-tags"><span class="badge">${esc(t.tip)}</span>${t.ponavljanje ? `<span class="badge b-trade">${ikona("undo")}${esc(opisPonavljanja(t.ponavljanje, t.pocetak))}</span>` : ""}</div>
        <h1>${esc(t.naziv)}</h1>
        <dl class="facts">
          <dt>Kada</dt><dd>${esc(kada)}</dd>
          <dt>Gde</dt><dd>${esc(t.mesto)}${t.mesto ? ", " : ""}${gradLink(t.grad)} · <a class="link" href="${mapa}" target="_blank" rel="noopener">mapa</a></dd>
          ${t.organizator ? `<dt>Organizator</dt><dd>${esc(t.organizator)}</dd>` : ""}
          ${t.link ? `<dt>Više</dt><dd><a class="link" href="${esc(t.link)}" target="_blank" rel="noopener nofollow">${esc(new URL(t.link).hostname.replace(/^www\./, ""))}</a></dd>` : ""}
        </dl>
        ${t.opis ? `<p class="ev-opis-full">${esc(t.opis).replace(/\n/g, "<br>")}</p>` : ""}
        ${t.izvor === "kalendar" ? `<p class="small muted">Preuzeto sa javnog kalendara sajma. Satnica je okvirna, proveri je na linku iznad.</p>` : ""}
      </div>
      <div class="event-side panel">
        <b class="num big-n">${brojIde(t)}</b><span class="muted small">${ideTekst(brojIde(t)).replace(/^\d+ /, "")}</span>
        ${istice ? `<p class="muted small">Događaj je završen.</p>` : `
        ${dugmeDolazim(t, "btn-block")}
        <p class="small muted dolazak-st">${dolazakTekst(t)}</p>
        <div class="row" style="gap:8px"><button type="button" class="btn btn-ghost" data-ics="${t.kljuc}" style="flex:1">${ikona("calendar")}Kalendar</button>
          <button type="button" class="btn btn-ghost" data-podeli="${t.kljuc}" style="flex:1">${ikona("arrow")}Podeli</button></div>
`}
      </div>
    </section>
    <div class="ev-map"><iframe title="Mapa: ${esc(t.mesto)}, ${esc(t.grad)}" loading="lazy" referrerpolicy="no-referrer-when-downgrade"
          src="https://www.google.com/maps?q=${encodeURIComponent(`${t.mesto}, ${t.grad}, Srbija`)}&z=15&output=embed"></iframe>
          <a class="link small" href="${mapa}" target="_blank" rel="noopener">${ikona("pin", "sm")}Otvori u Google mapama</a></div>
    <section class="section"><div class="section-head"><div><span class="eyebrow">${ikona("tag", "sm")} Prodavci</span><h2>Ko dolazi da prodaje</h2></div></div>
      ${pr.length ? `<ul class="seller-list">${pr.map((x) => { const pp = PRODAVCI[x.ime] || { ime: x.ime }; const n = sviOglasi().filter((o) => o.prodavac === x.ime).length;
        return `<li><a class="seller-card" href="/prodavac/${encodeURIComponent(x.ime)}"><span class="avatar" aria-hidden="true">${esc(x.ime[0].toUpperCase())}</span>
          <div><b>@${esc(x.ime)}</b> ${pp.proveren ? `<span class="verified small">${ikona("verified", "sm")}</span>` : ""}
          <div class="small muted">${x.napomena ? esc(x.napomena) + " · " : ""}${oglasaTekst(n)}</div></div></a></li>`; }).join("")}</ul>`
        : `<p class="muted">Još se niko nije prijavio. Prodaješ? Javi da dolaziš: tvoji pratioci dobijaju obaveštenje, a kupci mogu da ti pišu da im nešto doneseš.</p>`}
    </section>
    ${nosi.length ? `<section class="section"><div class="section-head"><div><span class="eyebrow">${ikona("package", "sm")} Stiže na događaj</span><h2>Prodavci donose</h2></div></div>
      <p class="muted" style="margin:-6px 0 14px">Prodavci su javili da ovo nose. Piši prodavcu da ti sačuva predmet, pa ga preuzmi lično, bez slanja.</p>${mreža(nosi)}</section>` : ""}
    ${robaProdavaca.length ? `<section class="section"><div class="section-head"><div><span class="eyebrow">Možda donesu</span><h2>Oglasi prodavaca koji dolaze</h2></div></div>
      <p class="muted" style="margin:-6px 0 14px">Javi prodavcu porukom da ti donese ono što želiš, pa preuzmi lično bez slanja.</p>${mreža(robaProdavaca)}</section>` : ""}
    ${drugiTermini.length ? `<section class="section"><div class="section-head"><div><span class="eyebrow">${ikona("undo", "sm")} Ponavlja se</span><h2>Sledeći termini</h2></div></div>
      <div class="chips">${drugiTermini.map((x) => `<a class="chip" href="/dogadjaj/${x.kljuc}">${datumDogadjaja(x.pocetak).toLocaleDateString("sr-Latn-RS", { weekday: "short", day: "numeric", month: "short" })}</a>`).join("")}</div></section>` : ""}` };
};

document.addEventListener("click", async (e) => {
  const i = e.target.closest("[data-idem]");
  if (i) { if (trebaPrijava()) return; return pitajDolazak(nadjiTermin(i.dataset.idem)); }
  const c = e.target.closest("[data-ics]");
  if (c) { izborKalendara(nadjiTermin(c.dataset.ics)); return; }
  const f = e.target.closest("[data-ics-fajl]");
  if (f) { icsFajl(nadjiTermin(f.dataset.icsFajl)); zatvoriModal(); toast("Fajl za kalendar je preuzet", "calendar"); return; }
  const sh = e.target.closest("[data-podeli]");
  if (sh) {
    const t = nadjiTermin(sh.dataset.podeli);
    if (!t) return; // „Podeli“ na oglasu (isti atribut) obrađuje app.js
    const url = `${location.origin}/dogadjaj/${t.kljuc}`;
    if (navigator.share) { navigator.share({ title: t.naziv, text: `${t.naziv} – ${t.grad}`, url }).catch(() => {}); return; }
    try { await navigator.clipboard.writeText(url); toast("Link je kopiran", "check"); } catch { prompt("Kopiraj link:", url); }
    return;
  }
});
/* ---------- dolazak: posetilac ili prodavac ---------- */
const dolazakUloga = (t) => (mojaProdaja(t) ? "prodavac" : idem().includes(t.kljuc) ? "posetilac" : null);
function dugmeDolazim(t, klasa = "") {
  const u = dolazakUloga(t);
  return `<button type="button" class="btn ${klasa} ${u ? "btn-primary" : ""}" data-idem="${t.kljuc}" aria-haspopup="dialog">${ikona(u ? "check" : "plus")}${u === "prodavac" ? "Prodaješ ovde" : u ? "Ideš" : "Dolazim"}</button>`;
}
const dolazakTekst = (t) => ({ prodavac: "Dolaziš kao prodavac. Klikni da promeniš.", posetilac: "Dolaziš kao posetilac. Klikni da promeniš." }[dolazakUloga(t)] || "Izaberi da li dolaziš kao posetilac ili prodavac. Dan ranije stiže podsetnik.");
function pitajDolazak(t) {
  const u = dolazakUloga(t), moj = mojaProdaja(t);
  prikaziModal(`<form class="modal-box" id="dolazakForm" data-kljuc="${t.kljuc}" role="dialog" aria-modal="true" aria-labelledby="dolNaslov">
    <h3 id="dolNaslov">Kako dolaziš?</h3><p class="muted small">${esc(t.naziv)} · ${datumDogadjaja(t.pocetak).toLocaleDateString("sr-Latn-RS", { weekday: "long", day: "numeric", month: "long" })}</p>
    <div class="uloge">
      <label class="uloga"><input type="radio" name="uloga" value="posetilac" ${u !== "prodavac" ? "checked" : ""}><span>${ikona("user")}<b>Kao posetilac</b><small>Razgledam i kupujem. Dobijam podsetnik dan ranije.</small></span></label>
      <label class="uloga"><input type="radio" name="uloga" value="prodavac" ${u === "prodavac" ? "checked" : ""}><span>${ikona("tag")}<b>Kao prodavac</b><small>Imam sto ili prodajem. Pojavljujem se na spisku prodavaca, a pratioci dobijaju obaveštenje.</small></span></label>
    </div>
    <label class="field napomena-polje" ${u === "prodavac" ? "" : "hidden"}><span>Šta donosiš, gde si <span class="muted small">(nije obavezno)</span></span><input name="napomena" maxlength="140" value="${esc(moj?.napomena || "")}" placeholder="Sto 12: LEGO, Funko i stari stripovi"></label>
    <div class="row" style="margin-top:14px">${u ? `<button class="btn btn-ghost" type="submit" value="ne" formnovalidate>Ne idem</button>` : `<button type="button" class="btn btn-ghost" data-close>Otkaži</button>`}
      <button class="btn btn-primary" type="submit" value="da">${ikona("check")}Sačuvaj</button></div></form>`);
}
document.addEventListener("change", (e) => {
  if (e.target.name !== "uloga" || !e.target.closest("#dolazakForm")) return;
  e.target.form.querySelector(".napomena-polje").hidden = e.target.value !== "prodavac";
});
// Posetilac i prodavac se isključuju: prodavac se ne broji među posetiocima
async function sacuvajDolazak(t, uloga, napomena) {
  const s = idem(), k = s.indexOf(t.kljuc);
  if (uloga === "posetilac") { if (k < 0) { s.push(t.kljuc); store.set("idem", s); } if (mojaProdaja(t)) await prodajemNa(t, null); }
  else if (uloga === "prodavac") { if (k >= 0) { s.splice(k, 1); store.set("idem", s); } await prodajemNa(t, napomena); }
  else { if (k >= 0) { s.splice(k, 1); store.set("idem", s); } if (mojaProdaja(t)) await prodajemNa(t, null); }
}

async function prodajemNa(t, napomena) {
  if (!SERVER) {
    const i = PRODAJU_NA.findIndex((x) => x.dogadjaj === t.id && (x.dan || null) === (t.dan || null) && x.ime === ja());
    if (i >= 0) PRODAJU_NA.splice(i, 1);
    if (napomena !== null) PRODAJU_NA.push({ dogadjaj: t.id, dan: t.dan, ime: ja(), napomena });
    return;
  }
  const sb = SERVER.sb;
  let upit = sb.from("event_sellers").delete().eq("event_id", t.id).eq("user_id", SERVER.korisnik.id);
  upit = t.dan ? upit.eq("day", t.dan) : upit.is("day", null);
  const r1 = await upit; if (r1.error) throw r1.error;
  if (napomena !== null) { const r2 = await sb.from("event_sellers").insert({ event_id: t.id, day: t.dan, note: napomena }); if (r2.error) throw r2.error; }
  await SERVER.ucitajZajednicu();
}

/* ---------- predlog događaja + uvoz teksta ---------- */
const MESECI = ["januar", "februar", "mart", "april", "maj", "jun", "jul", "avgust", "septembar", "oktobar", "novembar", "decembar"];
const CIR = { а: "a", б: "b", в: "v", г: "g", д: "d", ђ: "dj", е: "e", ж: "z", з: "z", и: "i", ј: "j", к: "k", л: "l", љ: "lj", м: "m", н: "n", њ: "nj", о: "o", п: "p", р: "r", с: "s", т: "t", ћ: "c", у: "u", ф: "f", х: "h", ц: "c", ч: "c", џ: "dz", ш: "s" };
const uLatinicu = (s) => s.replace(/[а-шђјљњћџ]/gi, (c) => { const l = CIR[c.toLowerCase()] || c; return c === c.toLowerCase() ? l : l[0].toUpperCase() + l.slice(1); });
function procitajDogadjaj(tekst) {
  const lat = uLatinicu(tekst), mala = bezKvacica(lat), r = {};
  const linije = lat.split(/\n+/).map((l) => l.replace(/[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}]/gu, "").trim()).filter(Boolean);
  const sad = new Date();
  // Datum: „13. decembar 2026“, „13.12.2026.“, „13/12“, „subota 13.12.“
  let dan, mes, god;
  const m1 = mala.match(/(\d{1,2})\.?\s*(januar|februar|mart|april|maj|jun|jul|avgust|septembar|oktobar|novembar|decembar)\w*\.?\s*(\d{4})?/);
  const m2 = mala.match(/\b(\d{1,2})[./](\d{1,2})\.?(?:[./]?\s*(\d{4}))?/);
  if (m1) { dan = +m1[1]; mes = MESECI.indexOf(m1[2]); god = m1[3] && +m1[3]; }
  else if (m2 && +m2[2] >= 1 && +m2[2] <= 12) { dan = +m2[1]; mes = +m2[2] - 1; god = m2[3] && +m2[3]; }
  if (dan) {
    if (!god) { god = sad.getFullYear(); if (new Date(god, mes, dan) < new Date(sad.getFullYear(), sad.getMonth(), sad.getDate())) god++; }
    r.datum = `${god}-${String(mes + 1).padStart(2, "0")}-${String(dan).padStart(2, "0")}`;
  }
  // Vreme: „10-18h“, „od 10 do 18“, „10:00–15:00“, „u 19h“
  const v = mala.match(/(?:od\s*)?(\d{1,2})(?:[:.](\d{2}))?\s*(?:h|č|cas|casova)?\s*(?:-|–|do)\s*(\d{1,2})(?:[:.](\d{2}))?\s*(?:h|č|cas|casova)/) || mala.match(/od\s*(\d{1,2})(?:[:.](\d{2}))?\s*(?:h)?\s*do\s*(\d{1,2})(?:[:.](\d{2}))?/) || mala.match(/(\d{1,2})[:.](\d{2})\s*(?:-|–)\s*(\d{1,2})[:.](\d{2})/);
  const v1 = !v && mala.match(/(?:u|od|pocetak u|start u)\s*(\d{1,2})(?:[:.](\d{2}))?\s*(?:h|č|cas|casova)\b/);
  const hh = (h, m) => `${String(+h).padStart(2, "0")}:${m || "00"}`;
  if (v && +v[1] < 24 && +v[3] < 24) { r.od = hh(v[1], v[2]); r.do = hh(v[3], v[4]); }
  else if (v1 && +v1[1] < 24) { r.od = hh(v1[1], v1[2]); r.do = hh(Math.min(23, +v1[1] + 4), v1[2]); }
  // Grad (najduži naziv prvi, da „Novi Sad“ pobedi „Sad“), mesto (red sa 📍, „Lokacija:“, „Adresa:“…)
  r.grad = [...GRADOVI].sort((a, b) => b.length - a.length).find((g) => new RegExp(`\\b${bezKvacica(g)}`).test(mala));
  const original = uLatinicu(tekst).split(/\n+/);
  const pin = original.find((l) => /📍|^\s*(lokacija|mesto|adresa|gde|gdje)\s*:/i.test(l));
  const mesto = (pin ? pin.replace(/📍/g, "").replace(/^\s*(lokacija|mesto|adresa|gde|gdje)\s*:\s*/i, "") : linije.find((l) => /\b(ulica|ul\.|bulevar|trg|hala|centar|dom |klub|park|plato|galerija|biblioteka|kafe|pab|pub)\b/i.test(l)) || "").trim();
  if (mesto) r.mesto = (r.grad ? mesto.replace(new RegExp(`,?\\s*${r.grad}\\s*$`, "i"), "") : mesto).slice(0, 120);
  r.tip = /buvlj/.test(mala) ? "Buvljak" : /berz/.test(mala) ? "Berza" : /turnir|draft|prerelease/.test(mala) ? "Turnir" : /festival|\bcon\b|konvencij/.test(mala) ? "Festival"
    : /razmen|swap/.test(mala) ? "Razmena" : /susret|okuplj|meetup|druzenj/.test(mala) ? "Susret" : "Sajam";
  const pon = mala.match(/svak(?:e|og|i)\s+(prve|druge|trece|cetvrte|poslednje)?\s*(nedelje|ponedeljka|utorka|srede|cetvrtka|petka|subote)/);
  if (pon) r.ponavljanje = pon[1] ? { tip: "mesecno", nedelja: { prve: 1, druge: 2, trece: 3, cetvrte: 4, poslednje: -1 }[pon[1]] } : { tip: "nedeljno" };
  r.link = (tekst.match(/https?:\/\/[^\s)]+/) || [])[0];
  r.naziv = (linije.find((l) => !/^https?:/.test(l)) || "").replace(/[!]+$/, "").slice(0, 120);
  r.opis = linije.filter((l) => l !== r.naziv && !/^https?:/.test(l)).join("\n").slice(0, 2000);
  return r;
}

function formaDogadjaja(params) {
  if (SERVER && !SERVER.korisnik) { setTimeout(traziPrijavu); return { naslov: "Predloži događaj", html: "" }; }
  const urediId = params.get("uredi"), d = urediId ? DOGADJAJI.find((x) => x.id === urediId) : null;
  const datum = d ? d.pocetak.slice(0, 10) : "", od = d ? d.pocetak.slice(11, 16) : "10:00", do_ = d ? d.kraj.slice(11, 16) : "16:00";
  const kraj = d && d.kraj.slice(0, 10) !== datum ? d.kraj.slice(0, 10) : "";
  const pon = d?.ponavljanje ? (d.ponavljanje.tip === "nedeljno" ? "nedeljno" : "mesecno" + (d.ponavljanje.nedelja || 1)) : "";
  return { naslov: d ? "Uredi događaj" : "Predloži događaj", html: `<form class="form" id="dogadjajForm" ${d ? `data-uredi="${esc(d.id)}"` : ""}>
    <span class="eyebrow">${ikona("calendar", "sm")} ${d ? "Moderacija" : "Novi događaj"}</span>
    <h1>${d ? "Uredi i odobri" : "Predloži događaj"}</h1>
    <p class="muted">${d ? "Ispravi šta treba, pa sačuvaj: događaj se odmah objavljuje." : SERVER?.moderator ? "Ti si moderator: događaj se objavljuje odmah." : "Sajam, buvljak, berza, turnir… Pre objave ga pregleda moderator."}</p>
    <div class="form-card">
      <details class="fb-import" ${d ? "" : "open"}><summary>${ikona("upload", "sm")} Imaš objavu sa Facebooka ili sajta? Nalepi tekst i popuniću formu</summary>
        <textarea id="dogTekst" rows="6" placeholder="Zimski sajam stripa i kolekcionarstva&#10;Subota 13. decembar, od 10 do 18h&#10;📍 Dom omladine, Makedonska 22, Beograd&#10;Ulaz slobodan!"></textarea>
        <button type="button" class="btn" data-uvezi-dogadjaj>${ikona("check")}Popuni formu</button></details>
      <label class="field"><span>Naziv</span><input name="naziv" required minlength="3" maxlength="120" value="${esc(d?.naziv || "")}" placeholder="npr. Nedeljni kolekcionarski buvljak"></label>
      <div class="two">
        <label class="field"><span>Vrsta</span><select name="tip">${VRSTE_DOGADJAJA.map((v) => `<option ${d?.tip === v ? "selected" : ""}>${v}</option>`).join("")}</select></label>
        <label class="field"><span>Grad</span><select name="grad" required><option value="">Izaberi grad</option>${GRADOVI.map((g) => `<option ${d?.grad === g ? "selected" : ""}>${g}</option>`).join("")}</select></label>
      </div>
      <label class="field"><span>Mesto i adresa</span><input name="mesto" required maxlength="120" value="${esc(d?.mesto || "")}" placeholder="Dom omladine, Makedonska 22"></label>
      <div class="three">
        <label class="field"><span>Datum</span><input name="datum" type="date" required value="${datum}"></label>
        <label class="field"><span>Od</span><input name="od" type="time" required value="${od}"></label>
        <label class="field"><span>Do</span><input name="do" type="time" required value="${do_}"></label>
      </div>
      <div class="two">
        <label class="field"><span>Ponavlja se</span><select name="ponavljanje">
          <option value="">Ne, jednom</option><option value="nedeljno" ${pon === "nedeljno" ? "selected" : ""}>Svake nedelje, istog dana</option>
          ${[1, 2, 3, 4, -1].map((n) => `<option value="mesecno${n}" ${pon === "mesecno" + n ? "selected" : ""}>Jednom mesečno: ${REDNI[n]} u mesecu</option>`).join("")}</select></label>
        <label class="field"><span id="krajLbl">Traje više dana? Poslednji dan</span><input name="kraj" type="date" value="${kraj}"><span class="help" id="krajHelp">Za događaj koji se ponavlja ovde upiši do kada traje.</span></label>
      </div>
      <div class="two">
        <label class="field"><span>Organizator <span class="muted small">(nije obavezno)</span></span><input name="organizator" maxlength="120" value="${esc(d?.organizator || "")}"></label>
        <label class="field"><span>Link <span class="muted small">(FB događaj, sajt)</span></span><input name="link" type="url" maxlength="500" value="${esc(d?.link || "")}" placeholder="https://"></label>
      </div>
      <label class="field"><span>Opis</span><textarea name="opis" rows="4" maxlength="2000" placeholder="Šta se prodaje, cena ulaza, da li može sto za prodavce…">${esc(d?.opis || "")}</textarea></label>
      <p class="form-msg" id="dogMsg" role="alert"></p>
      <button class="btn btn-primary btn-block" style="margin-top:20px" type="submit">${ikona(d ? "check" : "plus")}${d ? "Sačuvaj i objavi" : "Pošalji predlog"}</button>
    </div></form>` };
}
document.addEventListener("click", (e) => {
  if (!e.target.closest("[data-uvezi-dogadjaj]")) return;
  const f = document.getElementById("dogadjajForm"), t = document.getElementById("dogTekst").value.trim();
  if (!t) return toast("Prvo nalepi tekst objave", "message");
  const r = procitajDogadjaj(t), pop = [];
  const postavi = (ime, v, opis) => { if (!v || !f[ime]) return; f[ime].value = v; pop.push(opis); };
  postavi("naziv", r.naziv, "naziv"); postavi("tip", r.tip, "vrsta"); postavi("grad", r.grad, "grad"); postavi("mesto", r.mesto, "mesto");
  postavi("datum", r.datum, "datum"); postavi("od", r.od, "početak"); postavi("do", r.do, "kraj"); postavi("link", r.link, "link"); postavi("opis", r.opis, "opis");
  if (r.ponavljanje) postavi("ponavljanje", r.ponavljanje.tip === "nedeljno" ? "nedeljno" : "mesecno" + r.ponavljanje.nedelja, "ponavljanje");
  toast(pop.length ? `Popunjeno: ${pop.join(", ")}. Proveri pre slanja.` : "Nisam prepoznao podatke, popuni ručno", "check");
});
document.addEventListener("submit", async (e) => {
  const f = e.target;
  if (f.id === "dolazakForm") {
    e.preventDefault();
    const t = nadjiTermin(f.dataset.kljuc), uloga = e.submitter?.value === "ne" ? "ne" : new FormData(f).get("uloga");
    try { await sacuvajDolazak(t, uloga, (f.napomena?.value || "").trim()); zatvoriModal();
      toast({ posetilac: "Ideš kao posetilac. Dan ranije stiže podsetnik.", prodavac: "Prijavljen si kao prodavac. Pratioci dobijaju obaveštenje.", ne: "Više nisi na spisku za ovaj događaj" }[uloga], "calendar");
      const y = scrollY; ruta(); scrollTo(0, y); }
    catch (err) { toast(porukaGreske(err), "close"); }
    return;
  }
  if (f.id !== "dogadjajForm") return;
  e.preventDefault();
  const d = Object.fromEntries(new FormData(f)), msg = document.getElementById("dogMsg");
  const pocetak = new Date(`${d.datum}T${d.od}`), viseDana = d.kraj && !d.ponavljanje && d.kraj > d.datum;
  const kraj = new Date(`${viseDana ? d.kraj : d.datum}T${d.do}`);
  if (kraj <= pocetak) { msg.textContent = "Kraj mora biti posle početka."; return; }
  const ponavljanje = !d.ponavljanje ? null : d.ponavljanje === "nedeljno" ? { tip: "nedeljno" } : { tip: "mesecno", nedelja: +d.ponavljanje.slice(7) };
  if (ponavljanje && d.kraj) ponavljanje.do = d.kraj;
  const p = { naziv: d.naziv.trim(), tip: d.tip, grad: d.grad, mesto: d.mesto.trim(), pocetak: pocetak.toISOString(), kraj: kraj.toISOString(),
    opis: d.opis.trim(), organizator: d.organizator.trim(), link: d.link.trim(), ponavljanje };
  if (!SERVER) { toast("Predlozi rade kada je sajt povezan sa serverom", "calendar"); return; }
  const dugme = f.querySelector("[type=submit]"); dugme.disabled = true;
  try {
    if (f.dataset.uredi) { await SERVER.rpc("mod_dogadjaj", { p_id: f.dataset.uredi, p_akcija: "odobri", p_polja: p }); await SERVER.ucitajZajednicu(); toast("Događaj je objavljen", "check"); idiNa("/admin?t=dogadjaji"); return; }
    const id = await SERVER.rpc("predlozi_dogadjaj", { p });
    await SERVER.ucitajZajednicu();
    if (SERVER.moderator) { toast("Događaj je objavljen", "check"); idiNa("/dogadjaj/" + id); }
    else { toast("Hvala! Događaj čeka odobrenje moderatora.", "calendar"); idiNa("/dogadjaji"); }
  } catch (err) { msg.textContent = porukaGreske(err); dugme.disabled = false; }
});

/* ---------- prodavac na događaju: profil i oglas ---------- */
function dolazakProdavcaHtml(ime, kratko = false) {
  const t = dolazakNaDogadjaje(ime);
  if (!t.length) return "";
  if (kratko) { const x = t[0];
    return `<a class="panel shop-compare" href="/dogadjaj/${x.kljuc}"><span class="si">${ikona("calendar")}</span>
      <span style="flex:1"><b>@${esc(ime)} dolazi na „${esc(x.naziv)}”</b><span class="small muted" style="display:block">${datumDogadjaja(x.pocetak).toLocaleDateString("sr-Latn-RS", { weekday: "long", day: "numeric", month: "long" })}, ${esc(x.grad)} · dogovori lično preuzimanje bez slanja</span></span>${ikona("arrow")}</a>`; }
  return `<section class="section"><div class="section-head"><div><span class="eyebrow">${ikona("calendar", "sm")} Uskoro</span><h2>Biće na</h2></div></div><div class="events">${t.slice(0, 4).map(dogadjajKartica).join("")}</div></section>`;
}
