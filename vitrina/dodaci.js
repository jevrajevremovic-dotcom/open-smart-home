// Dodaci: uvoz iz Facebook teksta, praćenje prodavaca, kolekcionarske serije, istorija prodaja,
// paketi po delovima, dostava, brzi pregled, meni na dnu ekrana i izbor svetle/tamne teme.
"use strict";

/* ---------- 1. uvoz oglasa iz nalepljenog teksta (npr. sa Facebooka) ---------- */
const KAT_RECI = [
  ["lego", /\blego\b/], ["stripovi", /strip|zagor|dylan|alan ford|tex\b|mister no|marti/],
  ["kartice", /kart|tcg|pokemon|magic|mtg|booster|yu-?gi/], ["figure", /figur|funko|hot toys|warhammer|minijatur|statue/],
  ["retro", /retro|nintendo|sega|playstation|ps1|ps2|game ?boy|konzol|kertrid|atari/], ["vinil", /vinil|ploc|\blp\b|gramofon/],
  ["numizmatika", /novcic|dinar|kovanic|marke|numizmat/], ["drustvene", /drustven|board ?game|igr/],
];
function procitajOglas(tekst) {
  const linije = tekst.split(/\n+/).map((l) => l.replace(/[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]/gu, "").trim()).filter(Boolean);
  const mala = bezKvacica(tekst);
  const r = {};
  // Cena: „4.500 din“, „4500rsd“, „cena 4 500“, „45e“ (evri × 117)
  const c = mala.match(/(\d{1,3}(?:[.\s]\d{3})+|\d+)\s*(rsd|din(?:ara)?|e\b|eur|€)/) || mala.match(/cena:?\s*(\d{1,3}(?:[.\s]\d{3})+|\d+)/);
  if (c) { let n = +c[1].replace(/[.\s]/g, ""); if (/^(e|eur|€)$/.test(c[2] || "")) n = Math.round(n * 117 / 100) * 100; if (n >= 50) r.cena = n; }
  const g = GRADOVI.find((x) => new RegExp(`\\b${bezKvacica(x)}`).test(mala));
  if (g) r.grad = g;
  if (/neotpakovan|neotvoren|u celofanu|zapakovan|sealed|novo/.test(mala)) r.stanje = "Novo neotvoreno";
  else if (/\bmint\b|kao nov|ocuvan|odlicno stanje/.test(mala)) r.stanje = "Mint";
  else if (/ostecen|fali|pocepan|ogreb/.test(mala)) r.stanje = "Oštećeno";
  else if (/koriscen|polovn|igrano/.test(mala)) r.stanje = "Korišćeno";
  r.kat = (KAT_RECI.find(([, re]) => re.test(mala)) || [])[0];
  r.razmena = /razmen|menjam|zamena/.test(mala);
  r.paket = /paket|komplet|\blot\b|sve zajedno/.test(mala);
  r.dostava = [/post ?express|saljem|slanje|postom/.test(mala) && "posta", /licno|preuzimanje/.test(mala) && "licno"].filter(Boolean);
  const naslov = (linije.find((l) => !/^(cena|prodajem|prodaja)\s*:?\s*$/i.test(l)) || "").replace(/^(prodajem|prodaja|na prodaju)[:\s-]*/i, "");
  r.naslov = naslov.slice(0, 90);
  r.opis = linije.filter((l) => l !== naslov).join("\n").slice(0, 1000);
  return r;
}
document.addEventListener("click", (e) => {
  if (!e.target.closest("[data-uvezi-tekst]")) return;
  const f = document.getElementById("addForm"), t = document.getElementById("fbTekst").value.trim();
  if (!t) return toast("Prvo nalepi tekst oglasa", "message");
  const r = procitajOglas(t), popunjeno = [];
  const postavi = (ime, v, opis) => { if (v === undefined || v === "" || !f[ime]) return; f[ime].value = v; popunjeno.push(opis); };
  postavi("naslov", r.naslov, "naslov"); postavi("cena", r.cena, "cena"); postavi("grad", r.grad, "grad");
  postavi("stanje", r.stanje, "stanje"); postavi("kat", r.kat, "kategorija"); postavi("opis", r.opis, "opis");
  if (r.razmena) { f.razmena.checked = true; popunjeno.push("razmena"); }
  if (r.paket) { f.paket.checked = true; f.paket.dispatchEvent(new Event("change", { bubbles: true })); popunjeno.push("paket"); }
  f.querySelectorAll("[name=dostava]").forEach((c) => { if (r.dostava.includes(c.value)) c.checked = true; });
  toast(popunjeno.length ? `Popunjeno: ${popunjeno.join(", ")}. Proveri pre objave.` : "Nisam prepoznao podatke, popuni ručno", "check");
});
const uvozHtml = () => `<details class="fb-import"><summary>${ikona("upload", "sm")} Imaš oglas na Facebooku? Nalepi tekst i popuniću formu</summary>
  <textarea id="fbTekst" rows="5" placeholder="Prodajem Wingspan + 2 ekspanzije, kao nov, 8.500 din. Beograd, šaljem Post Expressom, moguća razmena."></textarea>
  <button type="button" class="btn" data-uvezi-tekst>${ikona("check")}Popuni formu</button></details>`;

/* ---------- 2. praćenje prodavaca ---------- */
const pratim = () => store.get("pratim", []);
function dugmePrati(ime) {
  if (ime === ja()) return "";
  const on = pratim().includes(ime);
  return `<button type="button" class="btn ${on ? "btn-primary" : ""}" data-prati="${esc(ime)}" aria-pressed="${on}">${ikona(on ? "check" : "plus")}${on ? "Pratiš" : "Prati"}</button>`;
}
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-prati]");
  if (!b || trebaPrijava()) return;
  const p = pratim(), i = p.indexOf(b.dataset.prati);
  i >= 0 ? p.splice(i, 1) : p.push(b.dataset.prati);
  store.set("pratim", p);
  toast(i >= 0 ? `Više ne pratiš @${b.dataset.prati}` : `Pratiš @${b.dataset.prati}. Javićemo ti kad objavi nešto novo.`, "user");
  const y = scrollY; ruta(); scrollTo(0, y);
});

/* ---------- 3. kolekcionarske serije ---------- */
const serijeStanje = () => store.get("serije", {});
const stavkeSerije = (s) => s.stavke || Array.from({ length: s.do - s.od + 1 }, (_, i) => String(s.od + i));
// Oglasi koji sadrže stavku serije: broj („Zagor 37“, „br. 37“, „1–50“ opsezi) ili naziv
function oglasiZaStavku(s, st) {
  return sviOglasi().filter((o) => {
    const t = bezKvacica(o.naslov);
    if (!t.includes(bezKvacica(s.kljuc))) return false;
    if (s.stavke) return t.includes(bezKvacica(st).split(" ")[0]);
    const n = +st;
    const opseg = t.match(/(\d+)\s*[–-]\s*(\d+)/);
    if (opseg) return n >= +opseg[1] && n <= +opseg[2];
    return new RegExp(`(br\\.?|#|\\s)${n}(\\b|$)`).test(t);
  });
}
RUTE.serije = ([id]) => {
  const stanje = serijeStanje();
  if (!id) {
    return { naslov: "Kolekcionarske serije", html: `<section class="section"><div class="cene-head"><div><span class="eyebrow">${ikona("shelf", "sm")} Skupljaj komplet</span><h1>Serije</h1>
      <p class="muted">Označi šta imaš, a mi ti pokažemo šta fali i gde da to nađeš na Geek Srbiji.</p></div></div>
      <div class="series-grid">${SERIJE.map((s) => { const sve = stavkeSerije(s), imam = (stanje[s.id] || []).length, k = kat(s.kat);
        return `<a class="series-card" href="/serije/${s.id}"><span class="thumb" style="background:${k.boja}">${ikona(k.ikona)}</span>
          <span><b>${esc(s.naziv)}</b><span class="small muted">${imam} od ${sve.length}</span>
          <span class="bar"><span style="width:${(imam / sve.length) * 100}%"></span></span></span></a>`; }).join("")}</div></section>` };
  }
  const s = SERIJE.find((x) => x.id === id);
  if (!s) return { naslov: "Serija", html: prazno("shelf", "Serija ne postoji.", "/serije", "Sve serije") };
  const sve = stavkeSerije(s), imam = new Set(stanje[s.id] || []), fale = sve.filter((x) => !imam.has(x));
  const ponuda = fale.map((st) => [st, oglasiZaStavku(s, st)]).filter(([, l]) => l.length);
  return { naslov: s.naziv, html: `<nav class="crumbs"><a href="/serije">Serije</a><span aria-hidden="true">/</span><span>${esc(s.naziv)}</span></nav>
    <section class="section" style="padding-top:8px"><span class="eyebrow">${ikona(kat(s.kat).ikona, "sm")} ${esc(kat(s.kat).naziv)}</span><h1 style="font-size:clamp(28px,4vw,42px)">${esc(s.naziv)}</h1>
      <p class="muted">Imaš ${imam.size} od ${sve.length}. Klikni na broj da ga označiš. ${SERVER?.korisnik || !SERVER ? "" : "Prijavi se da bi se izbor sačuvao."}</p>
      <div class="bar big"><span style="width:${(imam.size / sve.length) * 100}%"></span></div>
      <div class="series-items ${s.stavke ? "named" : ""}">${sve.map((st) => `<button type="button" class="si-item ${imam.has(st) ? "on" : ""} ${!imam.has(st) && oglasiZaStavku(s, st).length ? "avail" : ""}" data-serija="${s.id}" data-stavka="${esc(st)}" aria-pressed="${imam.has(st)}">${esc(st)}</button>`).join("")}</div>
      <p class="small muted" style="margin-top:8px"><span class="legend on"></span> imam <span class="legend avail"></span> fali, a ima u oglasima</p>
    </section>
    ${ponuda.length ? `<section class="section"><div class="section-head"><div><span class="eyebrow">Fali ti</span><h2>U ponudi na Geek Srbiji</h2></div></div>
      ${mreža([...new Map(ponuda.flatMap(([, l]) => l).map((o) => [o.id, o])).values()])}</section>`
      : `<section class="section"><div class="banner" style="margin:0"><div><h2>Ništa od onoga što ti fali trenutno nije u ponudi</h2><p>Sačuvaj potragu i javićemo ti čim se pojavi.</p></div><a class="btn" href="/trazim">${ikona("bell")}Tražim</a></div></section>`}` };
};
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-serija]");
  if (!b) return;
  const st = serijeStanje(), lista = new Set(st[b.dataset.serija] || []);
  lista.has(b.dataset.stavka) ? lista.delete(b.dataset.stavka) : lista.add(b.dataset.stavka);
  st[b.dataset.serija] = [...lista];
  store.set("serije", st);
  if (SERVER && !SERVER.korisnik) return;
  const y = scrollY; ruta(); scrollTo(0, y);
});

/* ---------- 4. istorija prodaja ---------- */
function istorijaProdaja(o) {
  const slicni = PRODATO_DEMO.filter((p) => p.kat === o.kat && slicnost(p.naslov, o.naslov) >= 0.6);
  if (!slicni.length) return "";
  const cene = slicni.map((p) => p.cena), pros = Math.round(cene.reduce((a, b) => a + b, 0) / cene.length / 100) * 100;
  return `<div class="panel sales"><span class="eyebrow">${ikona("chart", "sm")} Ranije prodato na Geek Srbiji</span>
    <p><b>${slicni.length}×</b>, prosečno <b>${rsd(pros)}</b> <span class="muted small">(od ${rsd(Math.min(...cene))} do ${rsd(Math.max(...cene))})</span></p>
    <ul class="sales-list">${slicni.slice(0, 4).map((p) => `<li><span>${esc(p.naslov)} <span class="muted small">· ${esc(p.stanje)} · ${pre(p.dana)}</span></span><b class="num">${rsd(p.cena)}</b></li>`).join("")}</ul></div>`;
}

/* ---------- 5. paketi po delovima ---------- */
function stavkePaketaHtml(o) {
  if (!o.stavke?.length) return "";
  const zbir = o.stavke.reduce((a, s) => a + (+s.cena || 0), 0);
  return `<div class="panel"><span class="eyebrow">${ikona("package", "sm")} Paket se prodaje i po delovima</span>
    <ul class="bundle-list">${o.stavke.map((s, i) => `<li><span>${esc(s.naziv)}</span><b class="num">${rsd(s.cena)}</b>
      ${o.prodavac !== ja() ? `<button type="button" class="btn-sm-o" data-deo="${i}">Hoću ovo</button>` : ""}</li>`).join("")}</ul>
    ${zbir > trenutnaCena(o) ? `<p class="small muted" style="margin-top:8px">Pojedinačno ukupno ${rsd(zbir)}: ceo paket je jeftiniji ${rsd(zbir - trenutnaCena(o))}.</p>` : ""}</div>`;
}
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-deo]");
  if (!b || trebaPrijava()) return;
  const o = nadjiOglas(trenutna().split("/")[2]), s = o.stavke[+b.dataset.deo];
  otvoriModal("Poruka prodavcu", `Zdravo, zanima me samo „${s.naziv}” za ${rsd(s.cena)}. Da li je još dostupno?`, "Poruka je poslata prodavcu.");
  document.getElementById("modalForm").dataset.oglas = o.id;
});
const stavkeFormeHtml = () => `<div class="field bundle-field" id="stavkeField" hidden><span>Delovi paketa <span class="muted small">(nije obavezno: kupci mogu da traže i pojedinačne delove)</span></span>
  <div id="stavkeLista"></div><button type="button" class="btn-sm-o" data-stavka-dodaj>${ikona("plus", "sm")}Dodaj deo</button></div>`;
function redStavke() {
  const d = document.createElement("div");
  d.className = "bundle-row";
  d.innerHTML = `<input name="stavka_naziv" maxlength="80" placeholder="Naziv dela" aria-label="Naziv dela"><input name="stavka_cena" type="number" min="0" step="100" placeholder="RSD" aria-label="Cena dela"><button type="button" class="btn-sm-o" data-stavka-ukloni aria-label="Ukloni deo">${ikona("close", "sm")}</button>`;
  document.getElementById("stavkeLista").append(d);
}
document.addEventListener("change", (e) => {
  if (e.target.name !== "paket" || !e.target.closest("#addForm")) return;
  document.getElementById("stavkeField").hidden = !e.target.checked;
  if (e.target.checked && !document.querySelector(".bundle-row")) { redStavke(); redStavke(); }
});
document.addEventListener("click", (e) => {
  if (e.target.closest("[data-stavka-dodaj]")) redStavke();
  const u = e.target.closest("[data-stavka-ukloni]"); if (u) u.parentElement.remove();
});
// Pre objave: delovi paketa i dostava iz forme ulaze u oglas (app.js zove ovo)
function dodaciIzForme(f) {
  const nazivi = [...f.querySelectorAll("[name=stavka_naziv]")], cene = [...f.querySelectorAll("[name=stavka_cena]")];
  return {
    stavke: f.paket.checked ? nazivi.map((n, i) => ({ naziv: n.value.trim(), cena: +cene[i].value || 0 })).filter((s) => s.naziv) : [],
    dostava: [...f.querySelectorAll("[name=dostava]:checked")].map((c) => c.value),
  };
}

/* ---------- 6. dostava i ocena na kartici ---------- */
const DOSTAVA = { posta: ["truck", "Šalje"], licno: ["pin", "Lično"] };
const dostavaHtml = (o) => (o.dostava || []).map((d) => `<span class="ship">${ikona(DOSTAVA[d][0], "sm")}${DOSTAVA[d][1]}</span>`).join("");
const ocenaHtml = (p) => (p.ocena ? `<span class="rating">${ikona("star")}${(+p.ocena).toFixed(1)}</span>` : "");

/* ---------- brzi pregled ---------- */
document.addEventListener("click", (e) => {
  const a = e.target.closest(".card a.stretched");
  if (!a || e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || matchMedia("(max-width: 760px)").matches) return;
  const id = a.getAttribute("href").split("/")[2], o = nadjiOglas(id);
  if (!o) return;
  e.preventDefault(); e.stopPropagation();
  const p = prodavac(o), k = kat(o.kat);
  prikaziModal(`<div class="modal-box quick" role="dialog" aria-modal="true" aria-labelledby="qvNaslov">
    <button type="button" class="qv-close" data-close aria-label="Zatvori">${ikona("close")}</button>
    <div class="qv-art">${bedževi(o)}${art(o)}</div>
    <div class="qv-info"><span class="eyebrow">${ikona(k.ikona, "sm")}${k.naziv}</span><h3 id="qvNaslov">${esc(o.naslov)}</h3>
      <div class="big-price ${o.licitacija ? "bid" : ""}">${rsd(trenutnaCena(o))}</div>
      ${o.licitacija ? `<p>${tajmer(o.licitacija.kraj)} · ${ponudaTekst(o.licitacija.ponude.length)}</p>` : ""}
      <p class="muted small">${esc(o.stanje)} · ${esc(grad(o))} · @${esc(p.ime)} ${ocenaHtml(p)}</p>
      <div class="meta">${dostavaHtml(o)}</div>
      ${o.opis ? `<p class="qv-opis">${esc(o.opis)}</p>` : ""}
      <div class="row" style="margin-top:14px"><a class="btn btn-primary" href="/oglas/${o.id}" data-close>${ikona("arrow")}Ceo oglas</a>${srceDugme(o)}</div>
    </div></div>`, "modal-quick");
}, true);
const srceDugme = (o) => { const on = zelje().includes(o.id); return `<button class="btn" data-wish="${o.id}" aria-pressed="${on}">${ikona("heart")}${on ? "Sačuvano" : "Sačuvaj"}</button>`; };

/* ---------- meni na dnu ekrana (telefon) ---------- */
function osveziDonjiMeni() {
  const nav = document.getElementById("donjiMeni");
  if (!nav) return;
  const put = trenutna().split("?")[0];
  const stavke = [["/", "home", "Početna"], ["/oglasi", "search", "Traži"], ["/dodaj", "plus", "Prodaj"],
    SERVER?.korisnik ? ["/poruke", "message", "Poruke"] : ["/zelje", "heart", "Želje"],
    ["/dogadjaji", "calendar", "Događaji"]];
  nav.innerHTML = stavke.map(([h, ik, t]) => { const on = h === "/" ? put === "/" : put.startsWith(h) || (h === "/dogadjaji" && put.startsWith("/dogadjaj"));
    return `<a href="${h}" class="${h === "/dodaj" ? "bn-add" : ""} ${on ? "on" : ""}" ${on ? 'aria-current="page"' : ""}>${ikona(ik)}<span>${t}</span>${h === "/poruke" && SERVER?.neprocitano ? `<i class="bn-dot" aria-label="nepročitane poruke"></i>` : ""}</a>`; }).join("");
}

/* ---------- svetla / tamna tema ---------- */
const TEME = ["auto", "light", "dark"], NAZIV_TEME = { auto: "Tema: automatski", light: "Tema: svetla", dark: "Tema: tamna" };
function primeniTemu(t) {
  if (t === "auto") delete document.documentElement.dataset.theme; else document.documentElement.dataset.theme = t;
  const b = document.getElementById("temaDugme");
  if (b) { b.innerHTML = ikona(t === "dark" ? "moon" : t === "light" ? "sun" : "contrast"); b.setAttribute("aria-label", NAZIV_TEME[t]); b.title = NAZIV_TEME[t]; }
}
document.addEventListener("click", (e) => {
  if (!e.target.closest("#temaDugme")) return;
  const sada = store.get("izgled", "auto"), nova = TEME[(TEME.indexOf(sada) + 1) % TEME.length];
  store.set("izgled", nova); primeniTemu(nova); toast(NAZIV_TEME[nova], "palette");
});
