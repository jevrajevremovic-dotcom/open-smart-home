// Kolekcionarske serije koje prave korisnici: šta imam, duplikati za razmenu, javni napredak na profilu
// i spajanje kolekcionara (tebi fali ono što je nekome višak).
"use strict";

// Stanje po seriji: { have: [...], dupes: [...], javno: true }. Starije verzije su čuvale samo niz „have“.
const serijeStanje = () => {
  const s = store.get("serije", {});
  for (const k of Object.keys(s)) if (Array.isArray(s[k])) s[k] = { have: s[k], dupes: [], javno: true };
  return s;
};
const stanjeSerije = (id) => ({ have: [], dupes: [], javno: true, ...(serijeStanje()[id] || {}) });
const odobreneSerije = () => SERIJE.filter((s) => !s.status || s.status === "odobren");
const stavkeSerije = (s) => s.stavke || Array.from({ length: s.do - s.od + 1 }, (_, i) => String(s.od + i));
// Oglasi koji sadrže stavku serije: broj („Zagor 37“, „br. 37“, „1–50“ opsezi) ili naziv
function oglasiZaStavku(s, st) {
  return sviOglasi().filter((o) => {
    const t = bezKvacica(o.naslov);
    if (!t.includes(bezKvacica(s.kljuc))) return false;
    if (s.stavke) return t.includes(bezKvacica(st));
    const n = +st;
    const opseg = t.match(/(\d+)\s*[–-]\s*(\d+)/);
    if (opseg) return n >= +opseg[1] && n <= +opseg[2];
    return new RegExp(`(br\\.?|#|\\s)${n}(\\b|$)`).test(t);
  });
}

RUTE.serijali = ([id], params) => {
  if (id === "nova") return formaSerije(params);
  const stanje = serijeStanje();
  if (!id) {
    const lista = odobreneSerije().sort((a, b) => (stanje[b.id]?.have?.length || 0) - (stanje[a.id]?.have?.length || 0) || a.naziv.localeCompare(b.naziv));
    return { naslov: "Kolekcionarski serijali", html: `<section class="section"><div class="cene-head"><div><span class="eyebrow">${ikona("shelf", "sm")} Skupljaj komplet</span><h1>Serijali</h1>
      <p class="muted" style="max-width:640px">Izaberi serijal, označi šta imaš i šta ti je višak. Vidiš šta ti fali, gde to ima u oglasima i ko od kolekcionara ima duplikat koji tebi treba.</p></div>
      <a class="btn btn-primary" href="/serijali/nova">${ikona("plus")}Napravi serijal</a></div>
      ${mojiPredlozi(SERIJE, "/serijali")}
      ${lista.length ? `<div class="series-grid">${lista.map((s) => { const sve = stavkeSerije(s), st = stanje[s.id] || {}, imam = st.have?.length || 0, k = kat(s.kat);
        return `<a class="series-card" href="/serijali/${s.id}"><span class="thumb" style="background:${k.boja}">${ikona(k.ikona)}</span>
          <span><b>${esc(s.naziv)}</b><span class="small muted">${imam ? `${imam} od ${sve.length}` : `${sve.length} ${s.stavke ? "stavki" : "brojeva"}`}${st.dupes?.length ? ` · ${st.dupes.length} duplikata` : ""}</span>
          <span class="bar"><span style="width:${(imam / sve.length) * 100}%"></span></span></span></a>`; }).join("")}</div>`
        : prazno("shelf", "Još nema serijala. Napravi prvi: npr. Zagor 1–100, Tex, Dylan Dog ili Funko Pop linija koju skupljaš.", "/serijali/nova", "Napravi serijal")}</section>` };
  }
  const s = SERIJE.find((x) => x.id === id);
  if (!s) return { naslov: "Serijal", html: `<div class="section">${prazno("shelf", "Serijal ne postoji.", "/serijali", "Svi serijali")}</div>` };
  const sve = stavkeSerije(s), st = stanjeSerije(s.id), imam = new Set(st.have), visak = new Set(st.dupes), fale = sve.filter((x) => !imam.has(x));
  const ponuda = fale.map((x) => [x, oglasiZaStavku(s, x)]).filter(([, l]) => l.length);
  const ceka = s.status && s.status !== "odobren";
  setTimeout(() => crtajRazmenu(s));
  return { naslov: s.naziv, html: `<nav class="crumbs"><a href="/serijali">Serijali</a><span aria-hidden="true">/</span><span>${esc(s.naziv)}</span></nav>
    ${ceka ? `<div class="panel">${ikona("clock", "sm")} <b>${STATUS_PREDLOGA[s.status]}</b>${s.napomena ? `: ${esc(s.napomena)}` : ""}. Serijal vidiš samo ti i moderatori dok ga ne odobre.</div>` : ""}
    <section class="section" style="padding-top:8px"><span class="eyebrow">${ikona(kat(s.kat).ikona, "sm")} ${esc(kat(s.kat).naziv)}</span><h1 style="font-size:clamp(28px,4vw,42px)">${esc(s.naziv)}</h1>
      ${s.opis ? `<p class="muted" style="max-width:680px">${esc(s.opis)}</p>` : ""}
      <p style="margin-top:8px">Imaš <b>${imam.size}</b> od ${sve.length}${visak.size ? ` · <b>${visak.size}</b> duplikata za razmenu` : ""}. ${SERVER && !SERVER.korisnik ? "Prijavi se da bi se izbor sačuvao." : ""}</p>
      <div class="bar big"><span style="width:${(imam.size / sve.length) * 100}%"></span></div>
      <p class="small muted">Klik na ${s.stavke ? "stavku" : "broj"}: <b>imam</b> → <b>imam i višak (duplikat)</b> → nemam.</p>
      <div class="series-items ${s.stavke ? "named" : ""}" style="margin-top:10px">${sve.map((x) => { const dup = visak.has(x), ima = imam.has(x) || dup, u = !ima && oglasiZaStavku(s, x).length;
        return `<button type="button" class="si-item ${ima ? "on" : ""} ${dup ? "dup" : ""} ${u ? "avail" : ""}" data-serija="${s.id}" data-stavka="${esc(x)}" aria-pressed="${ima}" title="${dup ? "imam i višak" : ima ? "imam" : u ? "fali, ima u oglasima" : "fali"}">${esc(x)}${dup ? "<sup>+</sup>" : ""}</button>`; }).join("")}</div>
      <p class="small muted" style="margin-top:8px"><span class="legend on"></span> imam <span class="legend dup"></span> višak za razmenu <span class="legend avail"></span> fali, a ima u oglasima</p>
      ${SERVER?.korisnik ? `<label class="check-inline small" style="margin-top:12px;display:inline-flex;gap:8px;align-items:center"><input type="checkbox" data-serija-javno="${s.id}" ${st.javno ? "checked" : ""}> Prikaži moj napredak i duplikate na profilu i u razmeni</label>` : ""}
      ${SERVER?.moderator ? `<p style="margin-top:10px"><a class="link small" href="/serijali/nova?uredi=${encodeURIComponent(s.id)}">Uredi serijal</a></p>` : ""}
    </section>
    <section class="section" id="razmena"><div class="section-head"><div><span class="eyebrow">${ikona("swap", "sm")} Razmena</span><h2>Kolekcionari ovog serijala</h2></div></div>
      <div id="razmenaLista"><p class="muted">Učitavam…</p></div></section>
    ${ponuda.length ? `<section class="section"><div class="section-head"><div><span class="eyebrow">Fali ti</span><h2>U ponudi na Geek Srbiji</h2></div></div>
      ${mreža([...new Map(ponuda.flatMap(([, l]) => l).map((o) => [o.id, o])).values()])}</section>`
      : `<section class="section"><div class="banner" style="margin:0"><div><h2>Ništa od onoga što ti fali trenutno nije u ponudi</h2><p>Sačuvaj potragu i javićemo ti čim se pojavi.</p></div><a class="btn" href="/trazim">${ikona("bell")}Tražim</a></div></section>`}` };
};

// Klik: nemam → imam → imam + duplikat → nemam
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-serija]");
  if (!b) return;
  if (trebaPrijava()) return;
  const sve = serijeStanje(), id = b.dataset.serija, x = b.dataset.stavka, st = { have: [], dupes: [], javno: true, ...(sve[id] || {}) };
  const imam = new Set(st.have), visak = new Set(st.dupes);
  if (visak.has(x)) { visak.delete(x); imam.delete(x); }
  else if (imam.has(x)) visak.add(x);
  else imam.add(x);
  sve[id] = { ...st, have: [...imam], dupes: [...visak] };
  store.set("serije", sve);
  const y = scrollY; ruta(); scrollTo(0, y);
});
document.addEventListener("change", (e) => {
  const c = e.target.closest("[data-serija-javno]");
  if (!c) return;
  const sve = serijeStanje(), id = c.dataset.serijaJavno;
  sve[id] = { have: [], dupes: [], ...(sve[id] || {}), javno: c.checked };
  store.set("serije", sve);
  toast(c.checked ? "Napredak se vidi na profilu i u razmeni" : "Napredak je sada samo tvoj", "shelf");
});

// Razmena: ko ima višak onoga što tebi fali, i kome fali ono što je tebi višak
async function crtajRazmenu(s) {
  const el = document.getElementById("razmenaLista");
  if (!el) return;
  if (!SERVER) { el.innerHTML = `<p class="muted">Razmena radi kada je sajt povezan sa serverom.</p>`; return; }
  let lista = [];
  try { lista = await SERVER.rpc("kolekcionari_serije", { p_series: s.id }); } catch (err) { el.innerHTML = `<p class="form-msg">${esc(porukaGreske(err))}</p>`; return; }
  const sve = stavkeSerije(s), moje = stanjeSerije(s.id), imam = new Set([...moje.have, ...moje.dupes]), moj = new Set(moje.dupes);
  const drugi = lista.filter((k) => k.username !== ja()).map((k) => {
    const njegovo = new Set([...(k.imam || []), ...(k.duplikati || [])]);
    return { ...k, zaMene: (k.duplikati || []).filter((x) => !imam.has(x)), zaNjega: [...moj].filter((x) => !njegovo.has(x)), ukupno: njegovo.size };
  }).sort((a, b) => (b.zaMene.length + b.zaNjega.length) - (a.zaMene.length + a.zaNjega.length) || b.ukupno - a.ukupno);
  if (!document.getElementById("razmenaLista")) return;
  const kratko = (niz) => niz.slice(0, 12).map(esc).join(", ") + (niz.length > 12 ? ` i još ${niz.length - 12}` : "");
  el.innerHTML = drugi.length ? `<ul class="razmena-lista">${drugi.map((k) => `<li class="panel">
      <a class="seller-card" href="/prodavac/${encodeURIComponent(k.username)}"><span class="avatar" aria-hidden="true">${esc(k.username[0].toUpperCase())}</span>
        <div><b>@${esc(k.username)}</b><div class="small muted">ima ${k.ukupno} od ${sve.length}${(k.duplikati || []).length ? ` · ${(k.duplikati || []).length} duplikata` : ""}</div></div></a>
      ${k.zaMene.length ? `<p class="small"><b class="ok-t">Ima višak koji tebi fali:</b> ${kratko(k.zaMene)}</p>` : ""}
      ${k.zaNjega.length ? `<p class="small"><b>Tvoj višak koji njemu fali:</b> ${kratko(k.zaNjega)}</p>` : ""}
      ${k.zaMene.length && k.zaNjega.length ? `<p class="small ok-t"><b>Možete da se menjate.</b></p>` : ""}
      ${k.zaMene.length || k.zaNjega.length ? `<div>${dugmePisi(k.username, "btn btn-sm")
        .replace("data-pisi=", `data-tekst="${esc(`Zdravo! Vidim na Geek Srbiji da skupljaš ${s.naziv}.${k.zaMene.length ? ` Treba mi: ${k.zaMene.slice(0, 15).join(", ")}.` : ""}${k.zaNjega.length ? ` Imam višak koji tebi fali: ${k.zaNjega.slice(0, 15).join(", ")}.` : ""} Da se menjamo?`)}" data-pisi=`)}</div>` : ""}
    </li>`).join("")}</ul>`
    : `<p class="muted">Još niko drugi nije javno označio ovaj serijal. Označi šta imaš i šta ti je višak: kad se pojave drugi, ovde vidite ko šta može da razmeni.</p>`;
}

// Pravljenje serije (i izmena za moderatora)
function formaSerije(params) {
  if (SERVER && !SERVER.korisnik) { setTimeout(traziPrijavu); return { naslov: "Napravi serijal", html: "" }; }
  const u = params.get("uredi") && SERIJE.find((x) => x.id === params.get("uredi"));
  const vrsta = u?.stavke ? "spisak" : "brojevi";
  return { naslov: u ? "Uredi serijal" : "Napravi serijal", html: `<form class="form" id="serijaForm" ${u ? `data-uredi="${esc(u.id)}"` : ""} novalidate>
    <span class="eyebrow">${ikona("shelf", "sm")} Serijali</span><h1>${u ? "Uredi serijal" : "Napravi serijal"}</h1>
    <p class="muted">${u ? "Izmene se odmah objavljuju." : SERVER?.moderator ? "Ti si moderator: serijal se objavljuje odmah." : "Kad ga moderator odobri, svi mogu da ga skupljaju i da se menjaju duplikatima."}</p>
    <div class="form-card">
      <label class="field"><span>Naziv</span><input name="naziv" required minlength="3" maxlength="120" value="${esc(u?.naziv || "")}" placeholder="npr. Tex Willer – Lunov magnus strip"></label>
      <div class="two">
        <label class="field"><span>Kategorija</span><select name="kat">${KATEGORIJE.map((k) => `<option value="${k.id}" ${u?.kat === k.id ? "selected" : ""}>${k.naziv}</option>`).join("")}</select></label>
        <label class="field"><span>Ključna reč za oglase</span><input name="kljuc" required maxlength="60" value="${esc(u?.kljuc || "")}" placeholder="npr. tex"><span class="help">Oglas koji u naslovu ima ovu reč i broj pojavljuje se kod onih kojima taj broj fali.</span></label>
      </div>
      <div class="field"><span id="vrstaLbl">Šta se skuplja</span>
        <div class="seg" role="radiogroup" aria-labelledby="vrstaLbl">
          <label><input type="radio" name="vrsta" value="brojevi" ${vrsta === "brojevi" ? "checked" : ""}>Brojevi (od–do)</label>
          <label><input type="radio" name="vrsta" value="spisak" ${vrsta === "spisak" ? "checked" : ""}>Spisak naziva</label>
        </div></div>
      <div class="two" id="poljaBrojevi" ${vrsta === "spisak" ? "hidden" : ""}>
        <label class="field"><span>Od broja</span><input name="od" type="number" min="0" value="${u?.od ?? 1}"></label>
        <label class="field"><span>Do broja</span><input name="do" type="number" min="1" value="${u?.do ?? 100}"><span class="help">Najviše 2.000 brojeva.</span></label>
      </div>
      <label class="field" id="poljeSpisak" ${vrsta === "brojevi" ? "hidden" : ""}><span>Stavke, svaka u svom redu</span>
        <textarea name="stavke" rows="8" maxlength="20000" placeholder="Harry Potter #01&#10;Hermiona #02&#10;Ron #03">${esc((u?.stavke || []).join("\n"))}</textarea><span class="help">Od 2 do 500 stavki.</span></label>
      <label class="field"><span>Opis <span class="muted small">(nije obavezno)</span></span><textarea name="opis" rows="3" maxlength="1000" placeholder="Koje izdanje, specijalna izdanja, kako se broji…">${esc(u?.opis || "")}</textarea></label>
      <p class="form-msg" id="serijaMsg" role="alert"></p>
      <button class="btn btn-primary btn-block" style="margin-top:18px" type="submit">${ikona(u ? "check" : "plus")}${u ? "Sačuvaj" : "Pošalji serijal"}</button>
    </div></form>` };
}
document.addEventListener("change", (e) => {
  if (e.target.name !== "vrsta" || !e.target.closest("#serijaForm")) return;
  document.getElementById("poljaBrojevi").hidden = e.target.value !== "brojevi";
  document.getElementById("poljeSpisak").hidden = e.target.value !== "spisak";
});
document.addEventListener("submit", async (e) => {
  const f = e.target;
  if (f.id !== "serijaForm") return;
  e.preventDefault();
  const d = Object.fromEntries(new FormData(f)), msg = document.getElementById("serijaMsg");
  const greska = (t, polje) => { msg.textContent = t; f[polje]?.focus(); };
  if (d.naziv.trim().length < 3) return greska("Upiši naziv serijala.", "naziv");
  if (d.kljuc.trim().length < 2) return greska("Upiši ključnu reč (npr. naziv stripa ili linije).", "kljuc");
  const p = { naziv: d.naziv.trim(), kat: d.kat, kljuc: d.kljuc.trim(), opis: d.opis.trim() };
  if (d.vrsta === "spisak") {
    const st = [...new Set(d.stavke.split("\n").map((x) => x.trim()).filter(Boolean))];
    if (st.length < 2 || st.length > 500) return greska("Spisak treba da ima od 2 do 500 stavki.", "stavke");
    p.stavke = st;
  } else {
    const od = +d.od, do_ = +d.do;
    if (!Number.isInteger(od) || !Number.isInteger(do_) || do_ < od) return greska("Proveri brojeve: „do“ mora biti veći od „od“.", "do");
    if (do_ - od >= 2000) return greska("Serijal može imati najviše 2.000 brojeva.", "do");
    Object.assign(p, { od, do: do_ });
  }
  if (!SERVER) { toast("Serijali rade kada je sajt povezan sa serverom", "shelf"); return; }
  const dugme = f.querySelector("[type=submit]"); dugme.disabled = true;
  try {
    let id = f.dataset.uredi;
    if (id) await SERVER.rpc("mod_katalog", { p_tip: "serija", p_id: id, p_akcija: "izmeni", p_polja: p });
    else id = await SERVER.rpc("predlozi_seriju", { p });
    await SERVER.ucitajKatalog();
    toast(f.dataset.uredi || SERVER.moderator ? "Serijal je objavljen" : "Hvala! Serijal čeka odobrenje moderatora.", "shelf");
    idiNa(f.dataset.uredi || SERVER.moderator ? "/serijali/" + id : "/serijali");
  } catch (err) { msg.textContent = porukaGreske(err); dugme.disabled = false; }
});

// Javne serije na profilu kolekcionara
const javneSerijeKes = {};
function serijeNaProfilu(ime) {
  if (!SERVER || !PRODAVCI[ime]) return "";
  if (!(ime in javneSerijeKes)) {
    javneSerijeKes[ime] = null;
    SERVER.rpc("javne_serije", { p_user: PRODAVCI[ime].id }).then((r) => { javneSerijeKes[ime] = r || []; if (trenutna().startsWith("/prodavac/")) prerender(); }).catch(() => (javneSerijeKes[ime] = []));
    return "";
  }
  const l = javneSerijeKes[ime];
  if (!l?.length) return "";
  return `<section class="section"><div class="section-head"><div><span class="eyebrow">${ikona("shelf", "sm")} Skuplja</span><h2>Serijali</h2></div></div>
    <div class="series-grid" style="margin-top:0">${l.map((x) => `<a class="series-card" href="/serijali/${x.series_id}"><span class="thumb" style="background:var(--primary)">${ikona("shelf")}</span>
      <span><b>${esc(x.name)}</b><span class="small muted">${x.imam} od ${x.ukupno}${x.duplikata ? ` · ${x.duplikata} duplikata za razmenu` : ""}</span>
      <span class="bar"><span style="width:${(x.imam / x.ukupno) * 100}%"></span></span></span></a>`).join("")}</div></section>`;
}

// Stare adrese (/serije, /serije/<id>) vode na novi naziv
RUTE.serije = ([id]) => { setTimeout(() => idiNa("/serijali" + (id ? "/" + id : ""), { zameni: true })); return { naslov: "Serijali", html: "" }; };
