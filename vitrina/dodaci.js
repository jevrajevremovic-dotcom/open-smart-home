// Dodaci: uvoz iz Facebook teksta, praćenje prodavaca, kolekcionarske serije, istorija prodaja,
// paketi po delovima, dostava, brzi pregled, meni na dnu ekrana i izbor svetle/tamne teme.
"use strict";

/* ---------- 1. uvoz oglasa iz nalepljenog teksta (npr. sa Facebooka) ---------- */
const KAT_RECI = [
  ["lego", /\blego\b/], ["tablice", /tablic|registarsk/], ["knjige", /\bknjig|roman\b|tolkien|tolkin|hari poter|harry potter|artbook|\bart of\b|tvrd[ie] povez|meki povez/], ["odeca", /majic|duks|hoodie|jakn|kacket|odec|t-?shirt|dres\b/], ["stripovi", /manga|anime|one piece|naruto|dragon ball|berserk/],
  ["stripovi", /strip|zagor|dylan|alan ford|tex\b|mister no|marti/],
  ["slicice", /slicic|panini|\balbum/], ["kartice", /kart|tcg|pokemon|magic|mtg|booster|yu-?gi/],
  ["minijature", /warhammer|minijatur|wargam|age of sigmar|kill team|\bd&d\b/],
  ["modeli", /hot wheels|matchbox|diecast|die-cast|autic|maket|1:18|1:24|1:43|1:64|vozic|maerklin|marklin|piko/],
  ["igracke", /igrack|transformers|barbie|kinder|he-man|playmobil|tamagotchi|lutk/],
  ["figure", /figur|funko|hot toys|statue|bust/],
  ["videoigre", /ps4|ps5|playstation [45]|xbox|nintendo switch|\bswitch\b|steam deck|igric/],
  ["videoigre", /retro|nintendo|sega|playstation|ps1|ps2|game ?boy|konzol|kertrid|atari|commodore/],
  ["film", /dvd|blu-?ray|steelbook|\bposter|vhs/], ["muzika", /\bcd\b|\bcd-?[aeiou]|kaset|compact disc|\bmc\b|vinil|ploc|\blp\b|gramofon/],
  ["numizmatika", /marke|markic|filatel|razglednic|\bfdc\b/], ["numizmatika", /novcic|dinar|kovanic|numizmat|medalj|novcanic/],
  ["drustvene", /drustven|board ?game|igr/],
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
  if (r.kat) f.kat.dispatchEvent(new Event("change", { bubbles: true }));
  if (r.razmena) { f.razmena.checked = true; popunjeno.push("razmena"); }
  if (r.paket) { f.paket.checked = true; f.paket.dispatchEvent(new Event("change", { bubbles: true })); popunjeno.push("paket"); }
  f.querySelectorAll("[name=dostava]").forEach((c) => { if (r.dostava.includes(c.value)) c.checked = true; });
  toast(popunjeno.length ? `Popunjeno: ${popunjeno.join(", ")}. Proveri pre objave.` : "Nisam prepoznao podatke, popuni ručno", "check");
});
const uvozHtml = () => `<details class="fb-import"><summary>${ikona("upload", "sm")} Imaš oglas na Facebooku? Nalepi tekst i popuniću formu</summary>
  <textarea id="fbTekst" rows="5" aria-label="Tekst oglasa sa Facebook-a ili drugog sajta" placeholder="Prodajem Wingspan + 2 ekspanzije, kao nov, 8.500 din. Beograd, šaljem Post Expressom, moguća razmena."></textarea>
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

/* ---------- 3. kolekcionarske serije: vidi serije.js ---------- */

/* ---------- 4. istorija prodaja ---------- */
// Grafikon „za koliko se ovo prodavalo“: tačke su stvarne prodaje (od najstarije ka najnovijoj), isprekidana linija je prosek
function grafikonCena(lista) {
  const p = [...lista].filter((x) => x.cena > 0).sort((a, b) => (b.dana ?? 0) - (a.dana ?? 0));
  if (p.length < 2) return "";
  const cene = p.map((x) => x.cena), min = Math.min(...cene), max = Math.max(...cene), pros = cene.reduce((a, b) => a + b, 0) / cene.length;
  const W = 600, H = 200, L = 14, R = 14, T = 18, B = 42, raspon = max - min || max * 0.2 || 1;
  const x = (i) => L + (p.length === 1 ? 0 : (i / (p.length - 1)) * (W - L - R));
  const y = (c) => T + (1 - (c - (min - raspon * 0.15)) / (raspon * 1.3)) * (H - T - B);
  const tacke = p.map((q, i) => `${x(i).toFixed(1)},${y(q.cena).toFixed(1)}`).join(" ");
  return `<figure class="grafikon-cena"><svg viewBox="0 0 ${W} ${H}" role="img" aria-label="Prodajne cene: prosek ${rsd(Math.round(pros))}, od ${rsd(min)} do ${rsd(max)}">
    <line x1="${L}" x2="${W - R}" y1="${y(pros).toFixed(1)}" y2="${y(pros).toFixed(1)}" class="gc-prosek"/>
    <polyline points="${tacke}" class="gc-linija"/>
    ${p.map((q, i) => `<circle cx="${x(i).toFixed(1)}" cy="${y(q.cena).toFixed(1)}" r="${i === p.length - 1 ? 8 : 6}" class="gc-tacka"><title>${esc(q.naslov || "")} · ${rsd(q.cena)} · ${pre(q.dana ?? 0)}</title></circle>`).join("")}
    <text x="${L}" y="${H - 8}" class="gc-osa">${pre(p[0].dana ?? 0)}</text><text x="${W - R}" y="${H - 8}" class="gc-osa" text-anchor="end">${pre(p[p.length - 1].dana ?? 0)}</text></svg>
    <figcaption><span>Prosek <b>${rsd(Math.round(pros / 100) * 100)}</b></span><span>Najniže <b>${rsd(min)}</b></span><span>Najviše <b>${rsd(max)}</b></span></figcaption></figure>`;
}
function istorijaProdaja(o) {
  const slicni = PRODATO_DEMO.filter((p) => p.kat === o.kat && slicnost(p.naslov, o.naslov) >= 0.6);
  if (!slicni.length) return "";
  const cene = slicni.map((p) => p.cena), pros = Math.round(cene.reduce((a, b) => a + b, 0) / cene.length / 100) * 100;
  return `<div class="panel sales"><span class="eyebrow">${ikona("chart", "sm")} Ranije prodato na Geek Srbiji</span>
    <p><b>${slicni.length}×</b>, prosečno <b>${rsd(pros)}</b> <span class="muted small">(od ${rsd(Math.min(...cene))} do ${rsd(Math.max(...cene))})</span></p>
    ${grafikonCena(slicni)}
    <ul class="sales-list">${slicni.slice(0, 4).map((p) => `<li><span>${esc(p.naslov)} <span class="muted small">· ${esc(p.stanje)} · ${pre(p.dana)}</span></span><b class="num">${rsd(p.cena)}</b></li>`).join("")}</ul></div>`;
}

/* ---------- 5. paketi po delovima ---------- */
function stavkePaketaHtml(o) {
  if (!o.stavke?.length) return "";
  const zbir = o.stavke.reduce((a, s) => a + (+s.cena || 0), 0), poDelovima = o.stavke.some((s) => +s.cena > 0);
  return `<div class="panel"><span class="eyebrow">${ikona("package", "sm")} ${poDelovima ? "Paket se prodaje i po delovima" : `U paketu: ${o.stavke.length} ${oblik(o.stavke.length, "predmet", "predmeta", "predmeta")}`}</span>
    <ul class="bundle-list ${o.stavke.length > 6 ? "skraceno" : ""}">${o.stavke.map((s, i) => `<li><span>${esc(s.naziv)}${s.stanje ? ` <span class="badge st-${stanjeInfo(s.stanje).k} b-stanje-mini">${esc(s.stanje === "Novo neotvoreno" ? "Novo" : s.stanje)}</span>` : ""}</span>${+s.cena ? `<b class="num">${rsd(s.cena)}</b>` : ""}
      ${o.prodavac !== ja() && +s.cena ? `<button type="button" class="btn-sm-o" data-deo="${i}">Hoću ovo</button>` : ""}</li>`).join("")}</ul>
    ${o.stavke.length > 6 ? `<button type="button" class="btn btn-sm-o" data-ceo-paket>Prikaži svih ${o.stavke.length} ${oblik(o.stavke.length, "predmet", "predmeta", "predmeta")}</button>` : ""}
    ${zbir > trenutnaCena(o) ? `<p class="small muted" style="margin-top:8px">Pojedinačno ukupno ${rsd(zbir)}: ceo paket je jeftiniji ${rsd(zbir - trenutnaCena(o))}.</p>` : ""}</div>`;
}
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-deo]");
  if (!b) return;
  if (trebaPrijava()) return zapamtiRadnju(`[data-deo="${b.dataset.deo}"]`);
  const o = nadjiOglas(trenutna().split("?")[0].split("/")[2]), s = o.stavke[+b.dataset.deo];
  otvoriModal("Poruka prodavcu", `Zdravo, zanima me samo „${s.naziv}” za ${rsd(s.cena)}. Da li je još dostupno?`, "Poruka je poslata prodavcu.");
  document.getElementById("modalForm").dataset.oglas = o.id;
});
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-ceo-paket]");
  if (b) { b.previousElementSibling.classList.remove("skraceno"); b.remove(); }
});
// Nova forma oglasa: predmeti u paketu (naziv, stanje i cena koja nije obavezna)
function redStavke(naziv = "") {
  const li = document.createElement("li");
  li.className = "nf-predmet";
  li.innerHTML = `<input name="stavka_naziv" maxlength="80" placeholder="Naziv predmeta" aria-label="Naziv predmeta" value="${esc(naziv)}">
    <select name="stavka_stanje" aria-label="Stanje predmeta">${STANJA.map((st) => `<option ${st === "Korišćeno" ? "selected" : ""}>${st}</option>`).join("")}</select>
    <input name="stavka_cena" type="number" min="0" step="1" placeholder="RSD" inputmode="numeric" aria-label="Cena predmeta (nije obavezno)">
    <button type="button" class="btn nf-ukloni" data-stavka-ukloni aria-label="Ukloni predmet">${ikona("close", "sm")}</button>`;
  document.getElementById("stavkeLista").append(li);
}
function dodajStavku() {
  const inp = document.getElementById("noviPredmet");
  if (!inp) return;
  if (document.querySelectorAll(".nf-predmet").length >= 30) return toast("Najviše 30 predmeta u paketu", "package");
  const v = inp.value.trim();
  if (!v) { inp.focus(); return; }
  redStavke(v); inp.value = ""; inp.focus();
  nfOsvezi(inp.form);
}
// „Nalepi spisak“: svaki red je predmet, „Naziv 1–12“ se razvija u 12 predmeta (najviše 30 u paketu)
function rasporediSpisak(tekst) {
  const out = [];
  for (const red of tekst.split(/\r?\n/)) {
    const t = red.trim().replace(/^(?:[-*•]|\d+[.)])\s+/, "").trim();
    if (!t) continue;
    const m = t.match(/^(.*\D)(\d+)\s*[-–—]\s*(\d+)\s*$/);
    if (m && m[1].trim() && +m[3] > +m[2] && +m[3] - +m[2] < 200) {
      for (let i = +m[2]; i <= +m[3]; i++) out.push(`${m[1]}${i}`.slice(0, 80));
    } else out.push(t.slice(0, 80));
  }
  return out;
}
function dodajSpisak(tekst, f) {
  const nazivi = rasporediSpisak(tekst);
  if (!nazivi.length) return 0;
  const lista = document.getElementById("stavkeLista");
  // prazni redovi na kraju liste se popunjavaju prvi
  const prazni = [...lista.querySelectorAll("[name=stavka_naziv]")].filter((i) => !i.value.trim());
  let dodato = 0;
  for (const n of nazivi) {
    if (prazni.length) { prazni.shift().value = n; dodato++; continue; }
    if (lista.children.length >= 30) break;
    redStavke(n); dodato++;
  }
  nfOsvezi(f);
  if (dodato < nazivi.length) toast(`Dodato ${dodato} od ${nazivi.length}: paket ima najviše 30 predmeta`, "package");
  else toast(`Dodato predmeta: ${dodato}`, "package");
  return dodato;
}
document.addEventListener("click", (e) => {
  if (!e.target.closest("[data-spisak-dodaj]")) return;
  const ta = document.getElementById("spisakPredmeta");
  if (!ta?.value.trim()) return ta?.focus();
  if (dodajSpisak(ta.value, ta.form)) { ta.value = ""; ta.closest("details")?.removeAttribute("open"); }
});
// Nalepljen spisak u polje za jedan predmet ide kroz isti put
document.addEventListener("paste", (e) => {
  if (e.target.id !== "noviPredmet") return;
  const t = e.clipboardData?.getData("text") || "";
  if (!/\n/.test(t.trim()) && !/\d\s*[-–—]\s*\d+\s*$/.test(t.trim())) return;
  e.preventDefault();
  dodajSpisak(t, e.target.form);
});
// Nacrt oglasa: čuva se dok se kuca (sa fotografijama), nudi se pri sledećem otvaranju forme
const NACRT_KLJUC = "vitrina.nacrtOglasa";
function procitajNacrt() { try { const n = JSON.parse(localStorage.getItem(NACRT_KLJUC)); return n && Date.now() - n.kada < 30 * 864e5 ? n : null; } catch { return null; } }
function obrisiNacrt() { clearTimeout(nacrtTajmer); slikeNacrta("delete"); try { localStorage.removeItem(NACRT_KLJUC); } catch { /* nema skladišta */ } }
// Fotografije nacrta su prevelike za localStorage, pa idu u IndexedDB (jedan zapis, samo u ovom pregledaču)
function slikeNacrta(radnja, vrednost) {
  return new Promise((ok) => {
    try {
      const z = indexedDB.open("vitrina-nacrt", 1);
      z.onupgradeneeded = () => z.result.createObjectStore("slike");
      z.onerror = () => ok([]);
      z.onsuccess = () => {
        const t = z.result.transaction("slike", radnja === "get" ? "readonly" : "readwrite"), s = t.objectStore("slike");
        const r = radnja === "get" ? s.get("oglas") : radnja === "put" ? s.put(vrednost, "oglas") : s.delete("oglas");
        t.oncomplete = () => { z.result.close(); ok(r.result || []); }; t.onerror = t.onabort = () => { z.result.close(); ok([]); };
      };
    } catch { ok([]); }
  });
}
let nacrtTajmer = null;
function sacuvajNacrt(f) {
  clearTimeout(nacrtTajmer);
  nacrtTajmer = setTimeout(() => upisiNacrt(f), 600);
}
function upisiNacrt(f) {
  if (!f.isConnected || document.getElementById("nfNacrt")) return; // ponuđen stari nacrt: ne pregazi ga dok korisnik ne izabere
  const polja = {};
  for (const el of f.elements) {
    if (!el.name || el.type === "file" || el.type === "hidden" || el.name.startsWith("stavka_")) continue;
    if (el.type === "checkbox") (polja[el.name] ||= []).push(...(el.checked ? [el.value] : []));
    else if (el.type === "radio") { if (el.checked) polja[el.name] = el.value; }
    else polja[el.name] = el.value;
  }
  const stavke = [...f.querySelectorAll(".nf-predmet")].map((r) => [r.querySelector("[name=stavka_naziv]").value, r.querySelector("[name=stavka_stanje]").value, r.querySelector("[name=stavka_cena]").value]);
  if (!(polja.naslov || "").trim() && !(polja.opis || "").trim() && !stavke.length && !SLIKE_FORMA.length) return;
  slikeNacrta("put", [...SLIKE_FORMA]);
  try { localStorage.setItem(NACRT_KLJUC, JSON.stringify({ kada: Date.now(), naslov: (polja.naslov || "").trim(), polja, stavke })); } catch { /* pun ili blokiran */ }
}
function vratiNacrt(f, n) {
  const p = n.polja || {};
  for (const [ime, vr] of Object.entries(p)) {
    const els = f.querySelectorAll(`[name="${CSS.escape(ime)}"]`);
    els.forEach((el) => {
      if (el.type === "checkbox") el.checked = Array.isArray(vr) && vr.includes(el.value);
      else if (el.type === "radio") el.checked = el.value === vr;
      else el.value = vr;
    });
    if (ime === "kat") f.kat.dispatchEvent(new Event("change", { bubbles: true }));
  }
  // vrsta i izdavač postoje tek posle izbora kategorije
  if (p.pod && f.pod) f.pod.value = p.pod;
  if (p.izd && f.izd) f.izd.value = p.izd;
  (n.stavke || []).forEach(([naziv, stanje, cena]) => { redStavke(naziv); const r = [...f.querySelectorAll(".nf-predmet")].at(-1); r.querySelector("[name=stavka_stanje]").value = stanje; r.querySelector("[name=stavka_cena]").value = cena; });
}
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-nacrt]");
  if (!b) return;
  const f = document.getElementById("addForm"), n = procitajNacrt();
  document.getElementById("nfNacrt")?.remove();
  if (b.dataset.nacrt === "nastavi" && f && n) { vratiNacrt(f, n); slikeNacrta("get").then((s) => { if (Array.isArray(s) && s.length && f.isConnected && !SLIKE_FORMA.length) { SLIKE_FORMA = s; crtajSlikeForme(); } toast("Nacrt je vraćen", "check"); }); }
  else obrisiNacrt();
  nfOsvezi(f);
});

// Pojedinačni predmet ili paket, fiksna cena ili licitacija: forma prikazuje samo polja koja važe
function nfOsvezi(f) {
  if (!f || f.id !== "addForm") return;
  sacuvajNacrt(f);
  const paket = f.vrstaOglasa?.value === "paket", lic = f.nacin?.value === "licitacija";
  f.dataset.vrsta = paket ? "paket" : "pojedinacni"; f.dataset.nacin = lic ? "licitacija" : "fiksna";
  f.paket.checked = paket;
  f.querySelector("[data-nf-tekst=naslov]").textContent = paket ? "Naziv paketa" : "Naslov";
  f.naslov.placeholder = paket ? "npr. Paket strateških igara" : "npr. Funko Pop! Darth Vader #01";
  document.getElementById("cenaLabel").textContent = lic ? "Početna cena (RSD)" : paket ? "Cena paketa (RSD)" : "Cena (RSD)";
  document.getElementById("nfObjavi").textContent = paket ? (lic ? "Pokreni licitaciju za paket" : "Objavi paket") : (lic ? "Pokreni licitaciju" : "Objavi oglas");
  const redovi = [...f.querySelectorAll(".nf-predmet")], poDelovima = f.poDelovima.checked;
  f.classList.toggle("bez-cena-delova", !poDelovima);
  document.getElementById("stavkeMalo").hidden = redovi.filter((r) => r.querySelector("[name=stavka_naziv]").value.trim()).length >= 2;
  const cene = poDelovima ? redovi.map((r) => +r.querySelector("[name=stavka_cena]").value || 0).filter(Boolean) : [];
  const zbir = cene.reduce((a, b) => a + b, 0), cena = +f.cena.value || 0;
  document.getElementById("nfZbir").innerHTML = cene.length ? `<span>Zbir pojedinačnih cena (${cene.length} od ${redovi.length})</span><b class="num">${rsd(zbir)}</b>${cena && zbir > cena ? `<span class="nf-ustedi">Kupac u paketu štedi ${rsd(zbir - cena)}</span>` : ""}`
    : `<span>${poDelovima ? "Upiši cene predmeta da kupci vide koliko štede kad uzmu ceo paket." : "Paket se prodaje samo u celini."}</span>`;
  // pregled kartice: isti izgled kao u spisku oglasa
  const pr = document.getElementById("nfPregled");
  if (pr) {
    const o = { id: "pregled", naslov: f.naslov.value.trim() || (paket ? "Naziv paketa" : "Naslov oglasa"), kat: f.kat.value || KATEGORIJE[0].id, stanje: f.stanje?.value || "Korišćeno", cena,
      prodavac: ja(), grad: f.grad.value, razmena: f.razmena.checked, paket, dana: 0, slike: SLIKE_FORMA.slice(0, 1), opis: "",
      dostava: [...f.querySelectorAll("[name=dostava]:checked")].map((c) => c.value), stavke: [],
      licitacija: lic ? { kraj: Date.now() + (+f.trajanje.value || 7) * 864e5, start: cena, ponude: [] } : undefined };
    try { pr.innerHTML = kartica(o).replace(/href="[^"]*"/g, 'href="#" tabindex="-1"'); } catch { pr.innerHTML = ""; }
  }
  // Pregled pre objave: jedna rečenica sa onim što će kupac videti, i šta još fali
  const sz = document.getElementById("nfSazetak");
  if (sz) {
    const k = KATEGORIJE.find((x) => x.id === f.kat.value), grad = GRADOVI.find((g) => g.toLowerCase() === f.grad.value.trim().toLowerCase());
    const dost = [...f.querySelectorAll("[name=dostava]:checked")].map((c) => (c.value === "posta" ? "pošta" : "lično"));
    const fali = [!f.naslov.value.trim() && "naslov", !k && "kategorija", !grad && "grad", !(+f.cena.value) && "cena", !f.stanje?.value && "stanje"].filter(Boolean);
    sz.innerHTML = `<b>Pre objave:</b> ${esc(f.naslov.value.trim() || "bez naslova")} · ${k ? esc(k.naziv) : "kategorija?"} · ${grad ? esc(grad) : "grad?"} · ${+f.cena.value ? rsd(+f.cena.value) : "cena?"}${lic ? " (početna)" : ""} · ${dost.join(" i ") || "bez preuzimanja"} · ${SLIKE_FORMA.length} ${SLIKE_FORMA.length === 1 ? "fotografija" : "fotografija"}`
      + (fali.length ? `<span class="nf-fali">Još fali: ${fali.join(", ")}</span>` : "");
  }
}
document.addEventListener("change", (e) => {
  const f = e.target.closest?.("#addForm");
  if (!f) return;
  // uvoz sa Facebooka može da označi paket: prebaci i izbor vrste
  if (e.target.name === "paket") { const r = f.querySelector(`[name=vrstaOglasa][value=${e.target.checked ? "paket" : "pojedinacni"}]`); if (r) r.checked = true; }
  if (e.target.name === "vrstaOglasa" && e.target.value === "paket" && !f.querySelector(".nf-predmet")) setTimeout(() => document.getElementById("noviPredmet")?.focus(), 0);
  nfOsvezi(f);
});
document.addEventListener("input", (e) => { const f = e.target.closest?.("#addForm"); if (f) nfOsvezi(f); });
document.addEventListener("keydown", (e) => { if (e.key === "Enter" && e.target.id === "noviPredmet") { e.preventDefault(); dodajStavku(); } });
document.addEventListener("click", (e) => {
  if (e.target.closest("[data-stavka-dodaj]")) return dodajStavku();
  const u = e.target.closest("[data-stavka-ukloni]");
  if (u) { const f = u.closest("form"); u.closest(".nf-predmet").remove(); nfOsvezi(f); }
  if (e.target.closest("#nfPregled a")) e.preventDefault();
});
// Pre objave: delovi paketa i dostava iz forme ulaze u oglas (app.js zove ovo)
function dodaciIzForme(f) {
  const nazivi = [...f.querySelectorAll("[name=stavka_naziv]")], cene = [...f.querySelectorAll("[name=stavka_cena]")], stanja = [...f.querySelectorAll("[name=stavka_stanje]")];
  return {
    stavke: f.paket.checked ? nazivi.map((n, i) => ({ naziv: n.value.trim(), cena: f.poDelovima?.checked === false ? 0 : +cene[i].value || 0, stanje: stanja[i]?.value || undefined })).filter((s) => s.naziv) : [],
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
  history.pushState({ brzi: 1 }, "", trenutna());
  prikaziModal(`<div class="modal-box quick" role="dialog" aria-modal="true" aria-labelledby="qvNaslov">
    <button type="button" class="qv-close" data-close aria-label="Zatvori">${ikona("close")}</button>
    <div class="qv-art">${bedževi(o)}${art(o)}</div>
    <div class="qv-info"><span class="eyebrow">${ikona(k.ikona, "sm")}${k.naziv}</span><h3 id="qvNaslov">${esc(o.naslov)}</h3>
      <div class="big-price ${o.licitacija ? "bid" : ""}">${rsd(trenutnaCena(o))}</div>
      ${o.licitacija ? `<p>${tajmer(o.licitacija.kraj)} · ${ponudaTekst(o.licitacija.ponude.length)}</p>` : ""}
      <p class="muted small">${esc(o.stanje)} · ${esc(grad(o))} · @${esc(p.ime)} ${ocenaHtml(p)}</p>
      <div class="meta">${dostavaHtml(o)}</div>
      ${o.opis ? `<p class="qv-opis">${esc(o.opis)}</p>` : ""}
      <div class="row" style="margin-top:14px">${!o.licitacija && o.prodavac !== ja() && (!o.status || o.status === "active") ? `<button type="button" class="btn btn-primary" data-msg="${o.id}">${ikona("message")}Pošalji poruku</button><a class="btn" href="${urlOglasa(o)}" data-close>Ceo oglas</a>` : `<a class="btn btn-primary" href="${urlOglasa(o)}" data-close>${ikona("arrow")}Ceo oglas</a>`}${srceDugme(o)}</div>
    </div></div>`, "modal-quick");
  BRZI_PREGLED = true;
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
  document.querySelectorAll("[data-tema-naziv]").forEach((x) => (x.textContent = NAZIV_TEME[t]));
  if (b) { b.innerHTML = ikona(t === "dark" ? "moon" : t === "light" ? "sun" : "contrast"); b.setAttribute("aria-label", NAZIV_TEME[t]); b.title = NAZIV_TEME[t]; }
}
document.addEventListener("click", (e) => {
  if (!e.target.closest("#temaDugme, [data-tema]")) return;
  const sada = store.get("izgled", "auto"), nova = TEME[(TEME.indexOf(sada) + 1) % TEME.length];
  store.set("izgled", nova); primeniTemu(nova); toast(NAZIV_TEME[nova], "palette");
});
