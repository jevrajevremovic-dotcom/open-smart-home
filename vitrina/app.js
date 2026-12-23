// Geek Srbija – jednostavna SPA bez build koraka (hash ruter). Podaci: Supabase (api.js) ili localStorage u demo režimu.
"use strict";

/* ---------- skladište ---------- */
const store = {
  get(key, fallback) {
    if (SERVER && SERVER_KLJUCEVI.has(key)) return SERVER.get(key, fallback);
    try { const v = localStorage.getItem("vitrina." + key); return v ? JSON.parse(v) : fallback; }
    catch { return fallback; }
  },
  set(key, value) {
    if (SERVER && SERVER_KLJUCEVI.has(key)) return SERVER.set(key, value);
    try { localStorage.setItem("vitrina." + key, JSON.stringify(value)); } catch { /* privatni režim */ }
  },
};

const mojiOglasi = () => (SERVER ? OGLASI_DEMO.filter((o) => o.prodavac === ja()) : store.get("mojiOglasi", []));
const sviOglasi = () => {
  if (SERVER) return OGLASI_DEMO; // ponude već dolaze iz baze
  const ponude = store.get("ponude", {});
  return [...mojiOglasi(), ...OGLASI_DEMO].map((o) => {
    if (!o.licitacija) return o;
    const dodatne = ponude[o.id] || [];
    return { ...o, licitacija: { ...o.licitacija, ponude: [...o.licitacija.ponude, ...dodatne] } };
  });
};
// Adresa oglasa: /oglas/123-naziv-proizvoda (broj ostaje, jer se naslov može menjati; stari /oglas/123 i dalje radi)
const idOglasa = (x) => String(x ?? "").replace(/^([a-z]?\d+)-.*$/i, "$1");
const slugOglasa = (naslov) => { const s = String(naslov || "").toLowerCase().replace(/đ/g, "dj").normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "");
  if (s.length <= 60) return s; const k = s.slice(0, 60); return (k.lastIndexOf("-") > 30 ? k.slice(0, k.lastIndexOf("-")) : k).replace(/-+$/, ""); };
const urlOglasa = (o) => { const s = slugOglasa(o?.naslov ?? o?.title); return `/oglas/${o?.id}${s ? "-" + s : ""}`; };
const nadjiOglas = (id) => { id = idOglasa(id); return sviOglasi().find((o) => String(o.id) === id) || (typeof ZAVRSENI !== "undefined" && ZAVRSENI[id]) || undefined; };
const zelje = () => store.get("zelje", []);
// Profilna slika korisnika ili prvo slovo imena
const avatarHtml = (ime, klasa = "avatar") => { const a = PRODAVCI[ime]?.avatar; return `<span class="${klasa}${a ? " ima-sliku" : ""}" aria-hidden="true">${a ? `<img src="${esc(a)}" alt="" loading="lazy" decoding="async">` : esc(String(ime || "?")[0].toUpperCase())}</span>`; };

/* ---------- pomoćne ---------- */
const $ = (sel, root = document) => root.querySelector(sel);
const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const rsd = (n) => Number(n).toLocaleString("sr-RS").replace(/,/g, ".") + " RSD";
const kat = (id) => KATEGORIJE.find((k) => k.id === novaKategorija(id)) || KATEGORIJE[0];
const prodavac = (o) => PRODAVCI[o.prodavac] || { ime: o.prodavac, grad: o.grad, proveren: false, ocena: null, prodato: 0 };
const grad = (o) => o.grad || prodavac(o).grad;
const trenutnaCena = (o) => {
  if (!o.licitacija) return o.cena;
  const p = o.licitacija.ponude;
  return p.length ? Math.max(...p.map((x) => x.iznos)) : o.licitacija.start;
};
const popust = (o) => (o.staraCena ? Math.round((1 - o.cena / o.staraCena) * 100) : 0);
const preostalo = (kraj) => {
  const ms = kraj - Date.now();
  if (ms <= 0) return "Završeno";
  const d = Math.floor(ms / 864e5), h = Math.floor((ms % 864e5) / 36e5), m = Math.floor((ms % 36e5) / 6e4), s = Math.floor((ms % 6e4) / 1e3);
  return d > 0 ? `${d}d ${h}h ${m}m` : `${h}h ${String(m).padStart(2, "0")}m ${String(s).padStart(2, "0")}s`;
};
const vruce = (kraj) => kraj - Date.now() < 864e5;
const tajmer = (kraj, extra = "") => `<span class="timer ${vruce(kraj) ? "hot" : ""} ${extra}" data-end="${kraj}">${ikona("clock", "sm")}<span>${preostalo(kraj)}</span></span>`;
const bezKvacica = (s) => s.toLowerCase().replace(/đ/g, "dj").normalize("NFD").replace(/[\u0300-\u036f]/g, "");
const pre = (dana) => (dana === 0 ? "danas" : dana === 1 ? "juče" : `pre ${dana} dana`);
// Oblik uz broj: 1 dan, 2 dana, 5 dana; 1 ponuda, 3 ponude, 5 ponuda (i 21, 22, 25…)
const oblik = (n, jedan, dva, pet) => (n % 10 === 1 && n % 100 !== 11 ? jedan : n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 12 || n % 100 > 14) ? dva : pet);
const ponudaTekst = (n) => (n === 0 ? "bez ponuda" : n === 1 ? "1 ponuda" : `${n} ${oblik(n, "ponuda", "ponude", "ponuda")}`);
const oglasaTekst = (n) => `${n} ${n % 10 === 1 && n % 100 !== 11 ? "oglas" : "oglasa"}`;

function art(o) {
  const k = kat(o.kat);
  if (o.slike?.length) return `<div class="art has-photo"><img src="${o.mala || o.slike[0]}" alt="${esc(o.naslov)}" loading="lazy" decoding="async"></div>`;
  return `<div class="art art-zamena art-${k.id}" style="--kb:${k.boja}" role="img" aria-label="${esc(k.naziv)}"><span class="art-deco" aria-hidden="true">${ikona(k.ikona)}</span><span class="art-deco d2" aria-hidden="true">${ikona(k.ikona)}</span>${ikona(k.ikona)}</div>`;
}

function bedževi(o) {
  const b = [bedzStanja(o.stanje), ocenaStanjaBedz(o), bedzRezervacije(o)];
  if (o.licitacija) b.push(`<span class="badge b-auction">${ikona("gavel")}Licitacija</span>`);
  if (o.razmena) b.push(`<span class="badge b-trade">${ikona("swap")}Razmena</span>`);
  if (o.paket) b.push(`<span class="badge b-bundle">${ikona("package")}Paket</span>`);
  return `<div class="badges">${b.join("")}</div>`;
}

function srce(o) {
  const on = zelje().includes(o.id);
  return `<button class="heart" data-wish="${o.id}" aria-pressed="${on}" aria-label="Lista želja: ${esc(o.naslov)}">${ikona("heart")}</button>`;
}

function kartica(o) {
  const p = prodavac(o);
  let cenaRed;
  if (o.licitacija) {
    cenaRed = `<span class="price bid">${rsd(trenutnaCena(o))}</span>
      <div class="auction-bar"><span class="muted">${ponudaTekst(o.licitacija.ponude.length)}</span>${tajmer(o.licitacija.kraj)}</div>`;
  } else {
    cenaRed = `<span class="price">${rsd(o.cena)}</span>`;
    if (o.staraCena) cenaRed += `<span class="off">-${popust(o)}%</span><span class="old">${rsd(o.staraCena)}</span>`;
    if (o.razmena) cenaRed += `<span class="trade" style="width:100%">${ikona("swap", "sm")}ili razmena</span>`;
  }
  const skriven = zamucen(o);
  // Cena kao nalepnica sa tezge, „BAM!“ oznaka za jednu važnu stvar, holo sjaj za Mint/neotvoreno
  const nalepnica = o.licitacija ? `<span class="nalepnica lic">${rsd(trenutnaCena(o))}</span>`
    : `<span class="nalepnica">${o.staraCena ? `<s>${rsd(o.staraCena)}</s>` : ""}${rsd(o.cena)}</span>`;
  const istice = o.licitacija && o.licitacija.kraj > Date.now() && vruce(o.licitacija.kraj);
  const prasak = istice ? ["istice", "Ističe<br>danas"] : o.staraCena ? ["popust", `-${popust(o)}%`] : (o.dana ?? 9) === 0 ? ["novo", "Novo!"] : null;
  const holo = ["Mint", "Novo neotvoreno"].includes(o.stanje);
  return `<article class="card ${skriven ? "is-blocked" : ""}">
    ${skriven ? `<span class="blocked-tag">${ikona("ban", "sm")}Blokiran prodavac</span>` : ""}${bedževi(o)}${srce(o)}
    <div class="kart-slika ${holo ? "holo" : ""}">${art(o)}${nalepnica}${prasak ? `<span class="prasak p-${prasak[0]}" aria-hidden="true">${prasak[1]}</span>` : ""}</div>
    <div class="info">
      <h3><a class="stretched" href="${urlOglasa(o)}">${esc(o.naslov)}</a></h3>
      <div class="meta">${p.proveren ? `<span class="verified">${ikona("verified", "sm")}Proveren</span>` : ""}${o.provera ? `<span class="slikano" title="Slikano za proveru">${ikona("camera", "sm")}Slikano</span>` : ""}${ocenaHtml(p)}<span>${ikona("pin", "sm")}${esc(grad(o))}</span>${dostavaHtml(o)}${pratiociKartica(o)}</div>
      <div class="price-row">${cenaRed}</div>
    </div></article>`;
}

const mreža = (lista) => `<div class="grid">${lista.map(kartica).join("")}</div>`;

// Istaknuti oglas preko cele širine („izlog“)
function izlog(o, lic) {
  o = o || lic;
  if (!o) return "";
  const k = kat(o.kat), p = prodavac(o);
  return `<section class="section"><a class="showcase" href="${urlOglasa(o)}">
    <div class="sc-art">${bedževi(o)}${art(o)}</div>
    <div class="sc-info"><span class="eyebrow">${ikona("star", "sm")} Izdvojeno · ${esc(k.naziv)}</span>
      <h2>${esc(o.naslov)}</h2>
      ${o.opis ? `<p class="muted">${esc(o.opis.slice(0, 160))}</p>` : ""}
      <div class="sc-price"><span class="big-price ${o.licitacija ? "bid" : ""}">${rsd(trenutnaCena(o))}</span>
        ${o.licitacija ? tajmer(o.licitacija.kraj, "sc-timer") : o.staraCena ? `<span class="old">${rsd(o.staraCena)}</span>` : ""}</div>
      <p class="small muted">@${esc(p.ime)} ${p.proveren ? "· proveren prodavac" : ""} · ${esc(grad(o))}</p>
      <span class="btn btn-primary">${o.licitacija ? ikona("gavel") + "Licitiraj" : ikona("arrow") + "Pogledaj oglas"}</span>
    </div></a></section>`;
}
// Traka kartica koja se pomera bočno
function traka(eyebrow, naslov, link, lista) {
  if (!lista.length) return "";
  return `<section class="section rail-sec"><div class="section-head"><div><span class="eyebrow">${eyebrow}</span><h2>${naslov}</h2></div>
    <a href="${link}">Vidi sve ${ikona("arrow", "sm")}</a></div><div class="rail" tabindex="0" aria-label="${esc(naslov)}">${lista.map(kartica).join("")}</div></section>`;
}

function sekcija(eyebrow, naslov, link, lista, klasa = "grid") {
  if (!lista.length) return "";
  return `<section class="section"><div class="section-head"><div>${eyebrow ? `<span class="eyebrow">${eyebrow}</span>` : ""}<h2>${naslov}</h2></div>
    <a href="${link}">Vidi sve ${ikona("arrow", "sm")}</a></div><div class="${klasa}">${lista.map(kartica).join("")}</div></section>`;
}

// Prazne strane: stripski kadar, oblačić i znak zavise od vrste strane (ikonice)
const OBLACICI = { heart: "Lista želja je prazna. Vreme je za lov!", message: "Tišina… niko ti još nije pisao.", search: "Hmm… ništa se ne poklapa!",
  bell: "Mirno je. Nema novih vesti.", shelf: "Polica je prazna. Pokaži šta imaš!", calendar: "Kalendar zvrji prazan!", tag: "Ovde još nema oglasa!",
  package: "Ups! Ovoga više nema.", pin: "Ovaj grad još spava!", user: "Stani malo!", shield: "Stoj! Samo za moderatore.", check: "Sve čisto!", forum: "Halo? Ima li koga? Započni prvu temu!" };
const ZNACI = { forum: "Bla bla?", message: "Z z z…", search: "?!", package: "!?", calendar: "…" };
const prazno = (ik, tekst, link, dugme) => `<div class="empty kadar"><p class="oblacic" aria-hidden="true">${OBLACICI[ik] || "Hmm… ovde još nema ničeg!"}</p>${ZNACI[ik] ? `<div class="kadar-znak" aria-hidden="true">${ZNACI[ik]}</div>` : `<div class="ei">${ikona(ik, "lg")}</div>`}<p>${tekst}</p><a class="btn" href="${link}">${dugme}</a></div>`;

// Pocepana ivica između dve sekcije naslovne (od boje gore do boje dole)
const GS_IVICE = ["M0 40 L0 18 L44 27 L90 12 L133 24 L181 14 L224 26 L270 11 L318 22 L362 15 L409 27 L452 13 L499 23 L545 10 L591 25 L636 16 L681 24 L728 12 L772 26 L818 14 L864 22 L910 9 L955 24 L1001 16 L1046 26 L1093 13 L1139 23 L1184 11 L1230 25 L1277 15 L1322 24 L1369 12 L1440 21 L1440 40 Z",
  "M0 40 L0 20 L47 12 L92 25 L139 14 L183 23 L230 10 L276 26 L320 15 L367 24 L412 11 L458 22 L505 14 L551 27 L596 13 L642 23 L688 9 L733 24 L780 15 L826 26 L871 12 L917 21 L964 14 L1009 25 L1055 10 L1101 23 L1147 15 L1192 26 L1238 12 L1285 22 L1331 14 L1440 23 L1440 40 Z",
  "M0 40 L0 24 L41 13 L88 25 L132 11 L179 22 L225 15 L270 27 L317 12 L362 23 L409 14 L454 26 L500 10 L547 24 L591 15 L638 25 L684 12 L729 22 L776 13 L822 27 L867 14 L913 23 L960 11 L1005 24 L1052 15 L1098 26 L1143 12 L1190 23 L1236 14 L1440 22 L1440 40 Z",
  "M0 40 L0 16 L45 26 L91 13 L136 24 L182 11 L229 23 L275 14 L320 27 L366 12 L413 22 L458 15 L505 26 L551 11 L596 24 L642 14 L689 25 L734 12 L780 23 L826 10 L872 24 L918 15 L964 27 L1010 13 L1056 22 L1102 14 L1148 26 L1194 11 L1440 20 L1440 40 Z"];
const gsIvica = (gore, dole, i) => `<svg class="gs-ivica puna" viewBox="0 0 1440 40" preserveAspectRatio="none" style="background:${gore}" aria-hidden="true"><path d="${GS_IVICE[i % GS_IVICE.length]}" fill="${dole}"/></svg>`;

/* ---------- stranice ---------- */
function početna() {
  const svi = sviOglasi();
  const istaknuti = [...svi.filter((o) => o.istaknuto), ...svi.filter((o) => !o.istaknuto && o.staraCena)].slice(0, 5);
  const najnoviji = [...svi].sort(poSvezini).slice(0, 12);
  const licitacije = svi.filter((o) => o.licitacija && o.licitacija.kraj > Date.now()).sort((a, b) => a.licitacija.kraj - b.licitacija.kraj);

  const feed = licitacije.slice(0, 4).map((o) => `
    <a class="feed-item" href="${urlOglasa(o)}">
      <span class="thumb" style="background:${kat(o.kat).boja}">${ikona(kat(o.kat).ikona)}</span>
      <span><b>${esc(o.naslov)}</b><span class="meta">${ponudaTekst(o.licitacija.ponude.length)} · ${esc(grad(o))}</span></span>
      <span class="right"><span class="bidv">${rsd(trenutnaCena(o))}</span><br><span class="t ${vruce(o.licitacija.kraj) ? "hot" : ""}" data-end="${o.licitacija.kraj}"><span>${preostalo(o.licitacija.kraj)}</span></span></span>
    </a>`).join("");

  const naslovnice = najnoviji.slice(0, 3).map((o, i) => {
    const k = kat(o.kat), slika = o.slike?.length ? (o.mala || o.slike[0]) : "";
    return `<a class="gs-nasl n${i + 1} ${slika ? "slika" : ""}" href="${urlOglasa(o)}" tabindex="-1"><span style="background:${slika ? "#1A1A1A" : k.boja}">
      ${slika ? `<img src="${slika}" alt="" loading="eager" decoding="async">` : ikona(k.ikona)}<i>${esc(k.naziv)}</i><b>${esc(o.naslov)}</b></span></a>`;
  }).join("");
  const nTraka = KATEGORIJE.map((k) => k.naziv.split(/[:(]/)[0].trim().toUpperCase()).join(" ✦ ") + " ✦ ";
  const nRadnje = "KUPI ✦ PRODAJ ✦ RAZMENI ✦ LICITIRAJ ✦ ".repeat(8);
  const licKartice = licitacije.slice(0, 3).map((o) => `<a href="${urlOglasa(o)}">${art(o)}
    <span><b>${esc(o.naslov)}</b><span class="v">${rsd(trenutnaCena(o))}</span>
    <span class="m">${ponudaTekst(o.licitacija.ponude.length)} · ističe za <span data-end="${o.licitacija.kraj}"><span>${preostalo(o.licitacija.kraj)}</span></span></span></span></a>`).join("");

  return `<div class="gs-pocetna">
  ${pomocTraka()}
  <section class="gs-hero puna"><div class="wrap gs-hero-in">
    <div>
      <h1><span>Pijaca za</span><span class="nar">kolekcionare</span></h1>
      <p class="lead">Besplatni oglasi, licitacije i razmena za kolekcionare iz cele Srbije. Stripovi, kartice, figure, igre, ploče i sve što skupljaš, bez provizije.</p>
      <div class="hero-cta">
        <a class="btn btn-primary" href="/oglasi">${ikona("search")}Svi oglasi</a>
        <a class="btn" href="/dodaj">${ikona("plus")}Prodaj nešto</a>
      </div>
      ${svi.length >= 10 ? `<div class="trust">
        <div><b class="num">${svi.length}</b><span>aktivnih oglasa</span></div>
        ${licitacije.length ? `<div><b class="num">${licitacije.length}</b><span>${licitacije.length === 1 ? "licitacija u toku" : "licitacija u toku"}</span></div>` : ""}
        <div><b class="num">${new Set(svi.map(grad)).size}</b><span>gradova</span></div>
      </div>` : `<p class="launch-note">${ikona("flag", "sm")}<span><b>Sajt je tek pokrenut.</b> Objavi prve oglase i budi među prvim prodavcima: oglasi su besplatni, a prvi oglasi u kategoriji se najviše vide.</span></p>`}
    </div>
    <div class="gs-naslovnice" aria-hidden="true">${naslovnice}</div>
  </div></section>


  <div class="gs-traka puna" aria-hidden="true"><div class="t2"><span>${nRadnje}${nRadnje}</span></div><div class="t1"><span>${nTraka}${nTraka}${nTraka}${nTraka}</span></div></div>

  <section class="gs-bela gs-sek puna"><div class="wrap">
    <div class="gs-kat-head"><h2 class="gs-naslov">Šta sakupljaš?</h2><p>Od stripova i kartica do ploča, odeće i starih tablica. Prvi oglasi u kategoriji se najviše vide.</p></div>
    <div class="cats">${KATEGORIJE.map((k) => {
      const n = svi.filter((o) => o.kat === k.id).length;
      return `<a class="cat ${n || !svi.length ? "" : "prazna"}" href="/oglasi?kat=${k.id}" style="background-color:${k.boja}">${ikona(k.ikona)}<div><b>${k.naziv}</b><small class="${n ? "" : "prvi"}">${n ? oglasaTekst(n) : "Budi prvi"}</small></div></a>`;
    }).join("")}
      <a class="cat cat-nav" href="/oglasi">${ikona("search")}<div><b>Svi oglasi →</b><small>${svi.length ? oglasaTekst(svi.length) : "pregledaj"}</small></div></a>
      ${KATALOG_UKLJUCEN ? `<a class="cat cat-nav bela" href="/katalog">${ikona("shelf")}<div><b>Katalog →</b><small>ko ima, ko traži</small></div></a>` : ""}
      <a class="cat cat-nav nar" href="/serijali">${ikona("tag")}<div><b>Serijali →</b><small>šta ti fali</small></div></a>
    </div>
    <button type="button" class="btn cats-vise" data-sve-kategorije>Sve kategorije (${KATEGORIJE.length})</button>
    <a class="btn cats-serijali" href="/serijali">${ikona("tag")}Serijali: vidi koji ti brojevi fale</a>
  </div></section>
  ${gsIvica("#FFFFFF", "#0F0F0F", 0)}

  <section class="gs-crna gs-sek puna"><div class="wrap">
  ${sekcija("", "Novo na pijaci", "/oglasi", najnoviji.slice(0, 8))}
  ${!svi.length ? prazno("tag", "Još nema oglasa. Budi prvi koji će nešto objaviti.", "/dodaj", "Objavi oglas") : ""}


  </div></section>
  ${licitacije.length ? `${gsIvica("#0F0F0F", "#FD4B22", 1)}
  <section class="gs-nar gs-sek puna"><div class="wrap">
    <div class="section-head"><div><h2>Licitacije u toku</h2></div><a href="/oglasi?tip=licitacija&sort=kraj">Sve licitacije ${ikona("arrow", "sm")}</a></div>
    <div class="gs-lic">${licKartice}</div>
  </div></section>
  ${gsIvica("#FD4B22", "#FFFFFF", 2)}` : gsIvica("#0F0F0F", "#FFFFFF", 2)}
  <section class="gs-bela gs-sek puna"><div class="wrap">


  ${imaCene() ? `<section class="section"><div class="section-head"><div><span class="eyebrow">${ikona("tag", "sm")}Novo iz prodavnica</span><h2>Uporedi cene</h2></div>
    <a href="/cene">Svi proizvodi ${ikona("arrow", "sm")}</a></div>
    <p class="muted" style="margin:-8px 0 20px;max-width:640px">Isti proizvod, ${Object.keys(PRODAVNICE).length} prodavnice, različite cene. Pronađi najpovoljniju za par sekundi.</p>
    <div class="grid">${[...PROIZVODI].sort((a, b) => usteda(b) - usteda(a)).slice(0, 4).map(proizvodKartica).join("")}</div></section>` : ""}

  ${pocetnaZajednica()}
  </div></section>
  ${gsIvica("#FFFFFF", "#0F0F0F", 3)}
  <section class="gs-crna gs-sek puna"><div class="wrap">
  <section class="section">
    <div class="section-head"><div><h2>Tri koraka do nove police</h2></div></div>
    <div class="steps">
      <div class="step"><div class="si">${ikona("tag")}</div><b>Objavi oglas besplatno</b><p class="muted">Fotografiši predmet, izaberi stanje i odluči: fiksna cena, licitacija ili razmena.</p></div>
      <div class="step"><div class="si">${ikona("message")}</div><b>Dogovori se sa kupcem</b><p class="muted">Poruke idu direktno prodavcu. Provereni prodavci imaju zelenu oznaku.</p></div>
      <div class="step"><div class="si">${ikona("truck")}</div><b>Pošalji ili predaj lično</b><p class="muted">Post Express, lično preuzimanje ili razmena na kolekcionarskom sajmu.</p></div>
    </div>
  </section>

  <section class="banner">
    <div><h2>Imaš stvari koje skupljaju prašinu?</h2><p>Neko baš to traži. Objavi oglas za minut.</p></div>
    <a class="btn" href="/dodaj">${ikona("plus")}Dodaj oglas</a>
  </section>
  </div></section>
  </div>`;
}

const NASLOVI_TIPA = { licitacija: "Licitacije", razmena: "Za razmenu", paket: "Paketi", snizeno: "Sniženo", fiksna: "Fiksna cena" };

// Pretraga: svaka reč posebno, bilo kojim redom i bez kvačica („zivot smrt“, „figura naruto“, „1–12“).
// Gleda naslov, opis, predmete iz paketa, kategoriju, vrstu, izdavača i stanje. Duže reči i u drugom padežu („figura“ → „figure“).
function rečiOglasa(o) {
  const izd = izdavac(o.kat, izdavacOglasa(o));
  return [...reci([o.naslov, o.opis, kat(o.kat)?.naziv, podkategorija(o.kat, o.pod)?.naziv, izd && izdavacOglasa(o) !== "ostalo" ? izd.naziv : "", o.stanje, ...(o.stavke || []).map((s) => s.naziv)].filter(Boolean).join(" "))];
}
function pretragaPogadja(q, o) {
  const trazene = [...reci(q)];
  if (!trazene.length) return bezKvacica(o.naslov + " " + (o.opis || "")).includes(bezKvacica(q));
  const tekst = rečiOglasa(o);
  // „đ“ se u oglasima piše kao „dj“, a mnogi kucaju samo „d“
  return trazene.every((r) => { const p = r.length >= 5 ? r.replace(/[aeiou]$/, "") : r; return tekst.some((t) => t.startsWith(p) || p.length > 3 && t.replace(/dj/g, "d").startsWith(p.replace(/dj/g, "d"))); });
}

function oglasi(params) {
  const f = {
    q: (params.get("q") || "").trim(),
    kat: novaKategorija(params.get("kat") || ""),
    pod: PODKATEGORIJE[novaKategorija(params.get("kat") || "")] ? params.get("pod") || "" : "",
    izd: IZDAVACI[novaKategorija(params.get("kat") || "")] ? params.get("izd") || "" : "",
    stanje: params.getAll("stanje"),
    grad: params.get("grad") || "",
    od: params.get("od") || "",
    do: params.get("do") || "",
    tip: params.get("tip") || "",
    proveren: params.get("proveren") === "1",
    sort: params.get("sort") || "novo",
  };
  let lista = sviOglasi().filter((o) => {
    const c = trenutnaCena(o);
    if (f.q && !pretragaPogadja(f.q, o)) return false;
    if (f.kat && o.kat !== f.kat) return false;
    if (f.pod && (f.pod === "ostalo" ? o.pod && o.pod !== "ostalo" : o.pod !== f.pod)) return false;
    if (f.izd && (f.izd === "ostalo" ? !["", "ostalo"].includes(izdavacOglasa(o)) : izdavacOglasa(o) !== f.izd)) return false;
    if (f.stanje.length && !f.stanje.includes(o.stanje)) return false;
    if (f.grad && grad(o) !== f.grad) return false;
    if (f.od && c < +f.od) return false;
    if (f.do && c > +f.do) return false;
    if (f.tip === "licitacija" && !o.licitacija) return false;
    if (f.tip === "razmena" && !o.razmena) return false;
    if (f.tip === "paket" && !o.paket) return false;
    if (f.tip === "snizeno" && !o.staraCena) return false;
    if (f.tip === "fiksna" && o.licitacija) return false;
    if (f.proveren && !prodavac(o).proveren) return false;
    return true;
  });
  const sorteri = {
    novo: poSvezini,
    jeftino: (a, b) => trenutnaCena(a) - trenutnaCena(b),
    skupo: (a, b) => trenutnaCena(b) - trenutnaCena(a),
    kraj: (a, b) => (a.licitacija?.kraj ?? Infinity) - (b.licitacija?.kraj ?? Infinity),
  };
  lista.sort(sorteri[f.sort] || sorteri.novo);

  const naslov = f.q ? `„${esc(f.q)}”` : f.kat ? (podkategorija(f.kat, f.pod) ? `${kat(f.kat).naziv}: ${podkategorija(f.kat, f.pod).naziv}` : kat(f.kat).naziv) + (izdavac(f.kat, f.izd) ? ` · ${izdavac(f.kat, f.izd).naziv}` : "") : NASLOVI_TIPA[f.tip] || "Svi oglasi";
  const radio = (value, label) => `<label><input type="radio" name="tip" value="${value}" ${f.tip === value ? "checked" : ""}> ${label}</label>`;

  // Aktivni filteri kao čipovi koji se uklanjaju klikom
  const bez = (key, value) => {
    const p = new URLSearchParams(params);
    if (value === undefined) p.delete(key);
    else { const ost = p.getAll(key).filter((v) => v !== value); p.delete(key); ost.forEach((v) => p.append(key, v)); }
    return "/oglasi" + (p.toString() ? "?" + p : "");
  };
  const aktivni = [];
  if (f.q) aktivni.push([`„${esc(f.q)}”`, bez("q")]);
  if (f.kat) aktivni.push([kat(f.kat).naziv, bez("kat")]);
  if (podkategorija(f.kat, f.pod)) aktivni.push([podkategorija(f.kat, f.pod).naziv, bez("pod")]);
  if (izdavac(f.kat, f.izd)) aktivni.push([izdavac(f.kat, f.izd).naziv, bez("izd")]);
  if (f.tip) aktivni.push([NASLOVI_TIPA[f.tip], bez("tip")]);
  f.stanje.forEach((s) => aktivni.push([esc(s), bez("stanje", s)]));
  if (f.grad) aktivni.push([esc(f.grad), bez("grad")]);
  if (f.od) aktivni.push([`od ${rsd(f.od)}`, bez("od")]);
  if (f.do) aktivni.push([`do ${rsd(f.do)}`, bez("do")]);
  if (f.proveren) aktivni.push(["Provereni", bez("proveren")]);

  return `<div class="list-layout">
    <div class="f-zastor" data-zatvori-filtere aria-hidden="true"></div>
    <form class="filters ${FILTERI_OTVORENI ? "open" : ""}" id="filters" aria-label="Filteri">
      <div class="fs-glava"><b>Filteri</b><a class="f-reset-mali" href="/oglasi">Poništi</a><button type="button" class="f-zatvori" data-zatvori-filtere aria-label="Zatvori filtere">${ikona("close")}</button></div>
      <input type="hidden" name="q" value="${esc(f.q)}">
      <label class="f-row"><span class="lg">Kategorija</span>
        <select name="kat"><option value="">Sve kategorije</option>${KATEGORIJE.map((k) => `<option value="${k.id}" ${f.kat === k.id ? "selected" : ""}>${k.naziv}</option>`).join("")}</select></label>
      ${PODKATEGORIJE[f.kat] ? `<label class="f-row"><span class="lg">Vrsta</span>
        <select name="pod"><option value="">Sve vrste</option>${PODKATEGORIJE[f.kat].map((p) => `<option value="${p.id}" ${f.pod === p.id ? "selected" : ""}>${p.naziv}</option>`).join("")}</select></label>` : ""}
      ${IZDAVACI[f.kat] ? `<label class="f-row"><span class="lg">${nazivIzdavaca(f.kat)}</span>
        <select name="izd"><option value="">${MNOZINA_IZDAVACA[nazivIzdavaca(f.kat)]}</option>${IZDAVACI[f.kat].map((p) => `<option value="${p.id}" ${f.izd === p.id ? "selected" : ""}>${p.naziv}</option>`).join("")}</select></label>` : ""}
      <label class="f-row"><span class="lg">Tip oglasa</span>
        <select name="tip">${[["", "Svi tipovi"], ["fiksna", "Fiksna cena"], ["licitacija", "Licitacija"], ["razmena", "Moguća razmena"], ["paket", "Paket"], ["snizeno", "Sniženo"]]
          .map(([v, t]) => `<option value="${v}" ${f.tip === v ? "selected" : ""}>${t}</option>`).join("")}</select></label>
      <fieldset class="f-row"><legend class="lg">Stanje</legend>
        <div class="f-chips">${STANJA.map((s) => `<label class="f-chip f-stanje st-${stanjeInfo(s).k}"><input type="checkbox" name="stanje" value="${s}" ${f.stanje.includes(s) ? "checked" : ""}><span><i class="tacka" aria-hidden="true"></i>${s === "Novo neotvoreno" ? "Novo" : s}</span></label>`).join("")}</div></fieldset>
      <label class="f-row"><span class="lg">Grad</span>
        <select name="grad"><option value="">Svi gradovi</option>${GRADOVI.map((g) => `<option ${f.grad === g ? "selected" : ""}>${g}</option>`).join("")}</select></label>
      <fieldset class="f-row"><legend class="lg">Cena (RSD)</legend>
        <div class="price-inputs"><input type="number" name="od" min="0" step="1" placeholder="od" aria-label="Cena od" value="${esc(f.od)}"><input type="number" name="do" min="0" step="1" placeholder="do" aria-label="Cena do" value="${esc(f.do)}"></div>
        ${klizacCene(f)}</fieldset>
      <label class="f-switch"><input type="checkbox" name="proveren" value="1" ${f.proveren ? "checked" : ""}> Samo provereni prodavci</label>
      <a class="f-reset" href="/oglasi">Poništi filtere</a>
      <button type="button" class="btn btn-primary f-prikazi" data-zatvori-filtere>${lista.length ? `Prikaži ${oglasaTekst(lista.length)}` : "Nema oglasa za ove filtere"}</button>
    </form>
    <div>
      <div class="list-top">
        <div><h1>${naslov}</h1><span class="muted">${oglasaTekst(lista.length)}${f.grad && GRADOVI.includes(f.grad) ? ` · <a class="link" href="/grad/${slugGrada(f.grad)}">${esc(f.grad)}: prodavci i događaji</a>` : ""}</span></div>
        <div class="list-tools">
          <button class="btn filter-toggle" id="filterToggle" type="button" aria-expanded="${FILTERI_OTVORENI}" aria-controls="filters">${ikona("sliders")}Filteri${aktivni.length ? ` (${aktivni.length})` : ""}</button>
          <select id="sort" aria-label="Sortiranje">
            <option value="novo" ${f.sort === "novo" ? "selected" : ""}>Najnovije</option>
            <option value="jeftino" ${f.sort === "jeftino" ? "selected" : ""}>Najjeftinije</option>
            <option value="skupo" ${f.sort === "skupo" ? "selected" : ""}>Najskuplje</option>
            <option value="kraj" ${f.sort === "kraj" ? "selected" : ""}>Licitacija ističe</option>
          </select>
        </div>
      </div>
      ${aktivni.length ? `<div class="active-filters">${aktivni.map(([t, h]) => `<a href="${h}" aria-label="Ukloni filter ${t}">${t}${ikona("close", "sm")}</a>`).join("")}</div>` : ""}
      <h2 class="sr">Rezultati</h2>
      ${lista.length ? mrežaPoDelovima(lista) : prazniOglasi(f, aktivni.length)}
    </div>
  </div>`;
}

// Dugačak spisak se crta po 24 oglasa; koliko je otvoreno pamti se po adresi, da „Nazad“ vrati na isto mesto
const PO_STRANI = 24, OTVORENO_OGLASA = new Map();
let SPISAK_OGLASA = [];
const josTekst = (n) => `Prikaži još ${Math.min(PO_STRANI, n)} od ${n}`;
function mrežaPoDelovima(lista) {
  SPISAK_OGLASA = lista;
  const n = OTVORENO_OGLASA.get(trenutna()) || PO_STRANI;
  return mreža(lista.slice(0, n)) + (lista.length > n ? `<button type="button" class="btn jos-oglasa" data-jos-oglasa>${josTekst(lista.length - n)}</button>` : "");
}
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-jos-oglasa]");
  if (!b) return;
  const bilo = OTVORENO_OGLASA.get(trenutna()) || PO_STRANI, sada = bilo + PO_STRANI, grid = b.previousElementSibling;
  OTVORENO_OGLASA.set(trenutna(), sada);
  grid.insertAdjacentHTML("beforeend", SPISAK_OGLASA.slice(bilo, sada).map(kartica).join(""));
  grid.children[bilo]?.querySelector("a.stretched")?.focus({ preventScroll: true });
  SPISAK_OGLASA.length > sada ? (b.textContent = josTekst(SPISAK_OGLASA.length - sada)) : b.remove();
});

// Ništa nije nađeno: ponudi obaveštenje za traženi pojam, a prazne licitacije nisu greška korisnika
function prazniOglasi(f, brFiltera) {
  if (f.tip === "licitacija" && brFiltera === 1) return prazno("gavel", "Trenutno nema licitacija. Pokreni prvu: izaberi „Licitacija“ kad dodaješ oglas.", "/dodaj", "Dodaj oglas");
  if (!f.q) return prazno("search", "Nema oglasa za ove filtere. Skloni neki filter ili pogledaj sve.", "/oglasi", "Prikaži sve oglase");
  const p = new URLSearchParams({ pojam: f.q }); if (f.kat) p.set("kat", f.kat); if (f.do) p.set("maxCena", f.do);
  const samoPojam = brFiltera > 1 ? "/oglasi?q=" + encodeURIComponent(f.q) : "/oglasi";
  return `<div class="empty kadar"><p class="oblacic" aria-hidden="true">Još ga nema!</p><div class="kadar-znak" aria-hidden="true">${ZNACI.search || "?"}</div>
    <p>Trenutno niko ne prodaje „${esc(f.q)}“${brFiltera > 1 ? " uz ove filtere" : ""}. Sačuvaj potragu i javićemo ti čim se pojavi.</p>
    <div class="row prazno-radnje"><a class="btn btn-primary" href="/trazim?${esc(p.toString())}">${ikona("bell")}Javi mi kad se pojavi</a><a class="btn" href="${esc(samoPojam)}">${brFiltera > 1 ? "Skloni filtere" : "Prikaži sve oglase"}</a></div></div>`;
}

const korak = (cena) => (cena < 5000 ? 100 : cena < 20000 ? 500 : 1000);

/* ---------- klizač za cenu (dva palca, nelinearna skala da i niske cene imaju mesta) ---------- */
const KORAK_KLIZACA = 1000;
function maksCena() {
  const m = Math.max(1000, ...sviOglasi().map(trenutnaCena));
  const red = 10 ** Math.floor(Math.log10(m));
  return Math.ceil(m / red) * red; // zaokruženo naviše: 89.000 → 90.000
}
const cenaIzKlizaca = (v, max) => { const c = max * (v / KORAK_KLIZACA) ** 2; return c < 1000 ? Math.round(c / 50) * 50 : Math.round(c / 500) * 500; };
const klizacIzCene = (c, max) => Math.round(Math.sqrt(Math.min(c, max) / max) * KORAK_KLIZACA);
function klizacCene(f) {
  const max = maksCena();
  const od = f.od ? klizacIzCene(+f.od, max) : 0, do_ = f.do ? klizacIzCene(+f.do, max) : KORAK_KLIZACA;
  return `<div class="range2" data-max="${max}" style="--a:${od / KORAK_KLIZACA * 100}%;--b:${do_ / KORAK_KLIZACA * 100}%">
    <input type="range" min="0" max="${KORAK_KLIZACA}" value="${od}" data-kraj="od" aria-label="Najniža cena">
    <input type="range" min="0" max="${KORAK_KLIZACA}" value="${do_}" data-kraj="do" aria-label="Najviša cena">
  </div><div class="range-legend small muted"><span>0</span><span>${rsd(max)}</span></div>`;
}
document.addEventListener("input", (e) => {
  const r = e.target.closest(".range2 input");
  if (!r) return;
  const box = r.parentElement, [a, b] = box.querySelectorAll("input"), max = +box.dataset.max;
  if (+a.value > +b.value) (r === a ? (a.value = b.value) : (b.value = a.value)); // palčevi se ne mimoilaze
  box.style.setProperty("--a", (a.value / KORAK_KLIZACA) * 100 + "%");
  box.style.setProperty("--b", (b.value / KORAK_KLIZACA) * 100 + "%");
  const f = box.closest("form");
  f.od.value = +a.value > 0 ? cenaIzKlizaca(+a.value, max) : "";
  f.do.value = +b.value < KORAK_KLIZACA ? cenaIzKlizaca(+b.value, max) : "";
});

// Ko prodaje, odmah ispod cene: slika, ime, ocena, provera i grad (pun okvir prodavca ostaje niže)
function prodavacRed(o) {
  const p = prodavac(o);
  return `<a class="prodavac-red" href="/prodavac/${encodeURIComponent(p.ime)}">${avatarHtml(p.ime)}
    <span class="pr-tekst"><b>@${esc(p.ime)}</b><span class="small muted">${p.ocena ? `${ikona("star", "sm")} ${(+p.ocena).toFixed(1)}` : "bez ocena"} · ${p.prodato || 0} prodatih${grad(o) ? ` · ${esc(grad(o))}` : ""}</span></span>
    ${p.proveren ? `<span class="pr-proveren">${ikona("verified", "sm")}Proveren</span>` : ""}${ikona("arrow", "sm")}</a>`;
}
// Telefon: traka na dnu ekrana sa cenom i glavnom radnjom (ostaje dok se skroluje); ponuda i razmena pod „⋯“
function trakaOglasa(o) {
  if (o.prodavac === ja() || (o.status && o.status !== "active")) return "";
  const cena = `<span class="ot-cena num">${rsd(trenutnaCena(o))}</span>`;
  if (o.licitacija) return `<div class="oglas-traka">${cena}<button type="button" class="btn btn-primary" data-skok-licitacija>${ikona("gavel")}Licitiraj</button></div>`;
  const vise = [prihvataPonude(o) && `<button type="button" class="btn" data-ponuda="${o.id}">${ikona("tag")}Pošalji ponudu</button>`, o.razmena && `<button type="button" class="btn" data-trade>${ikona("swap")}Ponudi razmenu</button>`].filter(Boolean);
  return `<div class="oglas-traka">${cena}<button type="button" class="btn btn-primary" data-msg>${ikona("message")}Pošalji poruku</button>
    ${vise.length ? `<details class="ot-vise"><summary class="btn" aria-label="Još radnji">⋯</summary><div class="ot-meni">${vise.join("")}</div></details>` : ""}</div>`;
}
document.addEventListener("click", (e) => {
  if (e.target.closest("[data-skok-licitacija]")) { const f = document.getElementById("bidForm"); f?.scrollIntoView({ behavior: "smooth", block: "center" }); f?.querySelector("input")?.focus({ preventScroll: true }); }
  if (e.target.closest(".ot-meni [data-ponuda], .ot-meni [data-trade]")) e.target.closest("details")?.removeAttribute("open");
});
function oglas(id) {
  const o = nadjiOglas(id);
  if (!o && SERVER && !(id in ZAVRSENI)) { SERVER.osveziOglas(id).then(() => trenutna().startsWith("/oglas/" + id) && prerender()); return `<div class="detail" aria-busy="true" aria-label="Učitavam oglas"><div class="skelet" style="aspect-ratio:1"></div>
    <div style="display:grid;gap:14px;align-content:start"><div class="skelet" style="height:18px;width:30%"></div><div class="skelet" style="height:42px;width:85%"></div>
    <div class="skelet" style="height:120px"></div><div class="skelet" style="height:180px"></div></div></div>`; }
  if (!o) return `<div class="section">${prazno("package", "Oglas ne postoji ili je uklonjen.", "/oglasi", "Nazad na oglase")}</div>`;
  if (zamucen(o)) return blokiranOglas(o);
  const p = prodavac(o), k = kat(o.kat), on = zelje().includes(o.id), nPrati = brojPratilaca(o);
  let cenaBlok;
  if (o.licitacija) {
    const L = o.licitacija, cur = trenutnaCena(o), min = L.ponude.length ? cur + korak(cur) : L.start;
    const zavrseno = L.kraj <= Date.now();
    cenaBlok = `<div class="panel bidpanel">
      <span class="eyebrow">${o.status === "sold" ? "Konačna cena" : L.ponude.length ? "Trenutna ponuda" : "Početna cena"}</span>
      <div class="big-price bid">${rsd(cur)}</div>
      ${zavrseno || o.status === "sold" || o.status === "ended" ? "" : `<div class="semafor" data-semafor="${L.kraj}" role="timer" aria-label="Ističe za ${preostalo(L.kraj)}">${semaforHtml(L.kraj)}</div>`}
      <div class="bid-stats">${tajmer(L.kraj)}<span class="muted">${ponudaTekst(L.ponude.length)}</span></div>
      ${zavrseno || o.status === "sold" || o.status === "ended" ? ishodLicitacije(o) : `<form id="bidForm" class="row">
        <input id="bidAmount" type="number" name="iznos" min="${min}" step="1" value="${min}" required aria-label="Iznos ponude u dinarima" aria-describedby="bidHelp">
        <button class="btn btn-bid" type="submit">${ikona("gavel")}Licitiraj</button></form>
        <p class="small muted" id="bidHelp" style="margin-top:8px">Najmanja ponuda: ${rsd(min)} · korak ${rsd(korak(cur))}</p>
        ${SERVER && o.prodavac !== ja() ? `<details class="auto-lic" id="autoLic"><summary>${ikona("gavel", "sm")}<b>Automatsko licitiranje</b> <span class="muted small">upiši do koliko ideš</span></summary>
          <p class="small muted">Sajt licitira umesto tebe, po korak, samo koliko treba da vodiš. Tvoju najvišu ponudu niko ne vidi. Kod jednakih iznosa pobeđuje onaj ko je ranije postavio.</p>
          <p class="small" id="mojaMax" hidden></p>
          <form id="maxForm" class="row"><input type="number" name="max" min="${min}" step="1" required inputmode="numeric" placeholder="npr. ${rsd(min * 2).replace(" RSD", "")}" aria-label="Najviša ponuda u dinarima">
            <button class="btn" type="submit">Postavi najvišu</button></form></details>` : ""}`}
      <ul class="bids" aria-label="Ponude">${[...L.ponude].sort((a, b) => b.iznos - a.iznos).map((b) => `<li><span>@${esc(b.ko)}${b.auto ? ` <span class="muted small" title="Ponudu je upisao sajt po najvišoj ponudi">auto</span>` : ""}</span><b class="num">${rsd(b.iznos)}</b></li>`).join("") || `<li><span class="muted">Još nema ponuda. Budi prvi.</span></li>`}</ul>
    </div>`;
  } else {
    cenaBlok = `<div class="panel">
      <div style="display:flex;align-items:baseline;gap:10px;flex-wrap:wrap"><span class="big-price">${rsd(o.cena)}</span>
      ${o.staraCena ? `<span class="off">-${popust(o)}%</span><span class="old">${rsd(o.staraCena)}</span>` : ""}</div>
      ${o.razmena ? `<p class="trade" style="margin-top:6px">${ikona("swap", "sm")}Prodavac prihvata i razmenu</p>` : ""}
      ${rezervacijaPanel(o)}
      ${o.status === "paused" ? pauziranPanel(o) : `<div class="row" style="margin-top:16px">
        ${o.prodavac === ja() ? vlasnikDugmad(o) : `<button class="btn btn-primary u-traci" data-msg>${ikona("message")}Pošalji poruku</button>
        ${prihvataPonude(o) ? `<button class="btn" data-ponuda="${o.id}">${ikona("tag")}Pošalji ponudu</button>` : ""}
        ${o.razmena ? `<button class="btn" data-trade>${ikona("swap")}Ponudi razmenu</button>` : ""}`}
      </div>`}
      ${o.prodavac !== ja() ? napomenaCene(o) + SAVETI_KRATKO : ""}
      <div class="perks">${(o.dostava || []).map((d) => d === "posta" ? `<span>${ikona("truck", "sm")}Slanje poštom</span>` : `<span>${ikona("pin", "sm")}Lično preuzimanje${grad(o) ? ` · ${esc(grad(o))}` : ""}</span>`).join("")}<span>${ikona("shield", "sm")}Dogovor direktno sa prodavcem</span></div>
    </div>`;
  }


  return `${trakaOglasa(o)}<nav class="crumbs" aria-label="Putanja"><a href="/">Početna</a><span aria-hidden="true">/</span><a href="/oglasi?kat=${k.id}">${k.naziv}</a><span aria-hidden="true">/</span><span aria-current="page">${esc(o.naslov)}</span></nav>
  <div class="detail">
    <div class="gallery izlog ${o.slike?.length > 1 ? "vise" : ""}">${bedževi(o)}${galerijaHtml(o)}
</div>
    <div>
      <span class="eyebrow">${ikona(k.ikona, "sm")}${k.naziv}${podkategorija(o.kat, o.pod) ? ` · <a href="/oglasi?kat=${k.id}&pod=${o.pod}">${podkategorija(o.kat, o.pod).naziv}</a>` : ""}${izdavac(o.kat, izdavacOglasa(o)) && izdavacOglasa(o) !== "ostalo" ? ` · <a href="/oglasi?kat=${k.id}&izd=${izdavacOglasa(o)}">${izdavac(o.kat, izdavacOglasa(o)).naziv}</a>` : ""}</span>
      <h1>${esc(o.naslov)}</h1>
      <div class="title-row"><button class="btn" data-wish="${o.id}" aria-pressed="${on}">${ikona("heart")}${on ? "Na listi želja" : "Sačuvaj"}</button>
        <button class="btn" data-podeli="${o.id}">${ikona("upload")}Podeli</button>${proveraChip(o)}
        <span class="muted small">Objavljeno ${pre(o.dana ?? 0)}${o.izmenjeno ? ` · <span class="izmenjeno" title="${esc(new Date(o.izmenjeno).toLocaleString("sr-Latn-RS"))}">${ikona("clock", "sm")}izmenjeno ${esc(kadIzmenjeno(o.izmenjeno))}</span>` : ""}${nPrati ? ` · ${ikona("heart", "sm")} ${pratiTekst(nPrati)}` : ""}${o.pregledi ? ` · ${pregledaTekst(o.pregledi)}` : ""}</span></div>
      ${on && !o.licitacija ? `<p class="small muted" style="margin:-6px 0 12px">${ikona("bell", "sm")} Pratiš oglas: javićemo ti ako pojeftini.</p>` : ""}
      ${cenaBlok}
      ${o.prodavac !== ja() ? prodavacRed(o) : ""}
      <div class="panel papir"><h2 class="papir-naslov">Podaci o predmetu</h2>
        ${o.opis ? `<p class="opis-oglasa">${esc(o.opis)}</p>` : ""}
        <dl class="facts">
          <dt>Stanje</dt><dd class="dd-stanje">${bedzStanja(o.stanje)} <span>${esc(stanjeInfo(o.stanje).opis)}</span>${ocenaStanjaOpis(o)}${skalaStanja(o.stanje)}</dd>
          <dt>Lokacija</dt><dd>${gradLink(grad(o))}</dd>
          ${o.ponude !== false && !o.licitacija ? `<dt>Ponude</dt><dd>Prodavac prima ponude za nižu cenu${o.minPonuda ? `, od ${rsd(o.minPonuda)}` : ""}</dd>` : ""}
          ${o.dostava?.length ? `<dt>Preuzimanje</dt><dd>${o.dostava.map((d) => d === "posta" ? "Slanje poštom" : "Lično").join(", ")}</dd>` : ""}
          <dt>Tip</dt><dd>${o.licitacija ? "Licitacija" : "Fiksna cena"}${o.paket ? " · paket" : ""}${o.razmena ? " · razmena" : ""}</dd>
        </dl>
      </div>
      ${nosimPanel(o) || (o.prodavac !== ja() ? dolazakProdavcaHtml(o.prodavac, true) : "")}
      ${paketPanel(o)}
      ${stavkePaketaHtml(o)}
      ${KATALOG_UKLJUCEN ? katalogPanel(o) : ""}
      ${istorijaProdaja(o)}
      ${(() => { const pr = o.gtin && proizvod(o.gtin); if (!pr) return "";
        const n = najnizaPonuda(pr), razlika = n.cena - trenutnaCena(o);
        return `<a class="panel shop-compare" href="/cena/${encodeURIComponent(pr.id)}">
          <span class="si">${ikona("tag")}</span>
          <span style="flex:1"><b>Novo u prodavnicama od ${rsd(n.cena)}</b>
          <span class="small muted" style="display:block">${prodavnicaTekst(pr.ponude.length)}${razlika > 0 ? ` · ovaj oglas je ${rsd(razlika)} jeftiniji` : ""}</span></span>
          ${ikona("arrow")}</a>`; })()}
      <div class="panel seller">
        ${avatarHtml(p.ime)}
        <div style="flex:1;min-width:0"><a class="link" href="/prodavac/${encodeURIComponent(p.ime)}">@${esc(p.ime)}</a> ${proverenBedz(p)} ${bedzeviMali(p.ime)}
          <div class="small muted">${esc(p.grad || grad(o))}${p.ocena ? ` · <span class="rating">${ikona("star")}${(+p.ocena).toFixed(1)}</span>` : ""} · ${p.prodato || 0} prodatih${p.paketPopust ? ` · ${p.paketPopust.od}+ stvari −${p.paketPopust.pct}%` : ""}</div>
          ${o.prodavac !== ja() ? kontaktHtml(p.ime, true) + odgovaraHtml(p.ime) : ""}</div>
        ${dugmePrati(p.ime)}
        ${o.licitacija && o.prodavac !== ja() ? `<button class="btn" data-msg aria-label="Pošalji poruku prodavcu">${ikona("message")}</button>` : ""}
      </div>
      ${o.prodavac !== ja() ? `<div class="report-row">${dugmeBlokiraj(o.prodavac, "report-btn")}${dugmePrijavi({ listing_id: o.id }, "Prijavi oglas")}</div>` : ""}
    </div>
  </div>
  ${traka("Slični oglasi", "Možda će ti se dopasti", `/oglasi?kat=${k.id}`, slicniOglasi(o))}`;
}

function dodaj(params = new URLSearchParams()) {
  SLIKE_FORMA = [];
  const iz = params.get("iz") && kolekcija().find((s) => s.id === params.get("iz"));
  const kt = params.get("katalog") && katalogStavka(params.get("katalog"));
  const v = { naslov: iz?.naziv || kt?.naziv || params.get("naslov") || "", kat: iz?.kat || kt?.kat || novaKategorija(params.get("kat") || ""), stanje: iz?.stanje || "" };
  const procena = iz && proceni(iz);
  const kat0 = v.kat || "";
  // grad iz profila (ne prvi sa spiska); nacrt se nudi samo kad forma nije unapred popunjena
  const mojGrad = SERVER?.korisnik?.grad || PRODAVCI[ja()]?.grad || "";
  const nacrt = !iz && !kt && !params.get("naslov") ? procitajNacrt() : null;
  setTimeout(() => nfOsvezi(document.getElementById("addForm")), 0);
  return `<form class="form nf" id="addForm" data-vrsta="pojedinacni" data-nacin="fiksna">${iz ? `<input type="hidden" name="izKolekcije" value="${esc(iz.id)}">` : ""}
    <span class="eyebrow">Novi oglas</span>
    <h1>Prodaj nešto iz kolekcije</h1>
    <p class="muted">Oglas je besplatan. Prvo izaberi da li prodaješ jedan predmet ili paket.${SERVER ? "" : " U demo verziji oglas se čuva samo u ovom pregledaču."}</p>
    ${SERVER && !SERVER.korisnik ? `<p class="nf-gost">${ikona("user", "sm")}<span><b>Za objavu treba nalog.</b> Popuni slobodno: nacrt i fotografije se čuvaju u ovom pregledaču i čekaju te posle prijave.</span><a class="btn btn-sm" href="/prijava?posle=%2Fdodaj">Prijavi se</a></p>` : ""}
    ${nacrt ? `<div class="nf-nacrt" id="nfNacrt">${ikona("clock", "sm")}<span><b>Imaš nedovršen oglas</b><small>${esc(nacrt.naslov ? "„" + nacrt.naslov + "”" : "bez naslova")}, ${esc(kadIzmenjeno(nacrt.kada))}</small></span>
      <button type="button" class="btn btn-sm btn-primary" data-nacrt="nastavi">Nastavi</button><button type="button" class="btn btn-sm" data-nacrt="obrisi">Obriši</button></div>` : ""}
    <div class="nf-raspored"><div class="nf-kolona">
      <section class="nf-blok"><h2 class="nf-naslov">Vrsta oglasa</h2>
        <div class="nf-izbori" role="radiogroup" aria-label="Vrsta oglasa">
          <label class="nf-izbor velik"><input type="radio" name="vrstaOglasa" value="pojedinacni" checked>${ikona("tag")}<span><b>Pojedinačni predmet</b><small>Jedan strip, figura, igra ili karta po oglasu</small></span></label>
          <label class="nf-izbor velik"><input type="radio" name="vrstaOglasa" value="paket">${ikona("package")}<span><b>Paket</b><small>Više predmeta zajedno, npr. komplet stripova ili kolekcija karata</small></span></label>
        </div>
        <input type="checkbox" name="paket" hidden tabindex="-1" aria-hidden="true">
        ${uvozHtml()}</section>

      <section class="nf-blok"><h2 class="nf-naslov">Fotografije</h2>
        <p class="nf-savet">${ikona("camera", "sm")}<span>Slikaj predmet na dnevnom svetlu, i izbliza uglove i hrbat. Kupci žele da vide pravo stanje, ne sliku sa interneta.</span></p>
        ${uploaderHtml()}</section>

      <section class="nf-blok"><h2 class="nf-naslov">Osnovni podaci</h2>
        <label class="field"><span data-nf-tekst="naslov">Naslov</span><input name="naslov" required maxlength="90" placeholder="npr. Funko Pop! Darth Vader #01" value="${esc(v.naslov)}">
          <span class="help" data-nf-samo="pojedinacni">Navedi naziv, izdanje i jezik ako je bitno.</span><span class="help" data-nf-samo="paket">npr. Zagor LMS komplet, 12 brojeva</span></label>
        ${KATALOG_UKLJUCEN ? `<div data-nf-samo="pojedinacni">${poljeKataloga(kt?.id)}</div>` : ""}
        <label class="field"><span>Kategorija</span><select name="kat" required><option value="" ${v.kat ? "" : "selected"} disabled>Izaberi kategoriju…</option>${KATEGORIJE.map((k) => `<option value="${k.id}" ${v.kat === k.id ? "selected" : ""}>${k.naziv}</option>`).join("")}</select></label>
        <div class="two nf-dva">${poljePodkategorije(kat0, prepoznajPodkategoriju(kat0, v.naslov))}
          ${poljeIzdavaca(kat0, prepoznajIzdavaca(kat0, v.naslov))}</div>
        <div class="field" data-nf-samo="paket" id="stavkeField"><span>Predmeti u paketu</span>
          <ol class="nf-predmeti" id="stavkeLista"></ol>
          <div class="nf-dodaj-predmet"><input id="noviPredmet" maxlength="80" placeholder="Naziv predmeta, npr. Zagor LMS br. 57" aria-label="Naziv predmeta koji dodaješ"><button type="button" class="btn" data-stavka-dodaj>${ikona("plus", "sm")}Dodaj</button></div>
          <details class="nf-spisak"><summary class="btn btn-sm-o">${ikona("package", "sm")}Nalepi spisak</summary>
            <label class="field"><textarea id="spisakPredmeta" rows="5" aria-label="Spisak predmeta, jedan po redu" placeholder="Jedan predmet po redu, npr.&#10;Zagor LMS 57&#10;Alan Ford 1–12"></textarea>
            <span class="help">Svaki red postaje jedan predmet. Raspon kao „Alan Ford 1–12“ postaje Alan Ford 1, Alan Ford 2… do 12. Najviše 30 predmeta.</span></label>
            <button type="button" class="btn btn-primary" data-spisak-dodaj>${ikona("plus", "sm")}Dodaj sa spiska</button></details>
          <p class="nf-upozorenje" id="stavkeMalo">Dodaj bar 2 predmeta da napraviš paket.</p>
          <label class="nf-prekidac"><input type="checkbox" name="poDelovima" checked><span><b>Prodajem i pojedinačno</b><small>Upiši cenu predmeta i kupci mogu da traže samo njega (dugme „Hoću ovo“ na oglasu)</small></span></label></div>
        <div data-nf-tekst-stanje>${izborStanja(v.stanje, true)}</div>
        <p class="help" data-nf-samo="paket" style="margin-top:-6px">Za paket izaberi stanje većine predmeta. Stanje svakog predmeta upiši gore.</p>
        <div data-nf-samo="pojedinacni">${poljeOceneStanja(kat0)}</div>
        <label class="field"><span>Opis <span class="muted small">(nije obavezno)</span></span><textarea name="opis" rows="4" maxlength="1000" placeholder="Šta je uključeno, oštećenja, izdanje, jezik…"></textarea></label></section>

      <section class="nf-blok"><h2 class="nf-naslov">Način prodaje</h2>
        <div class="nf-izbori" role="radiogroup" aria-label="Način prodaje">
          <label class="nf-izbor"><input type="radio" name="nacin" value="fiksna" checked>${ikona("tag")}<span><b>Fiksna cena</b><small>Prodaješ za novac, kupci mogu da pošalju ponudu</small></span></label>
          <label class="nf-izbor"><input type="radio" name="nacin" value="licitacija">${ikona("gavel")}<span><b>Licitacija</b><small>Kupci se nadmeću, pobeđuje najviša ponuda</small></span></label>
        </div>
        <label class="nf-prekidac"><input type="checkbox" name="razmena"><span><b>Prihvatam i razmenu</b><small>Kupci mogu da ponude svoj predmet umesto novca ili uz njega</small></span></label></section>

      <section class="nf-blok"><h2 class="nf-naslov">Cena i detalji</h2>
        <div class="two nf-dva">
          <label class="field"><span id="cenaLabel">Cena (RSD)</span><input name="cena" type="number" min="10" step="1" required inputmode="numeric" value="${procena ? procena.vrednost : ""}">${procena ? `<span class="help">Predlog prema proceni: ${rsd(procena.vrednost)}</span>` : ""}<span class="help cena-savet" id="cenaSavet" aria-live="polite"></span></label>
          <label class="field"><span>Grad</span><input name="grad" list="nfGradovi" required autocomplete="off" value="${esc(mojGrad)}" placeholder="Kucaj grad, npr. Kragujevac">
            <datalist id="nfGradovi">${GRADOVI.map((g) => `<option value="${g}">`).join("")}</datalist>
            ${mojGrad ? `<span class="help">Iz tvog profila. Promeni ako predmet nije tu.</span>` : ""}</label>
        </div>
        <label class="field" id="trajanjeField" data-nf-samo="licitacija"><span>Trajanje licitacije</span><select name="trajanje"><option value="3">3 dana</option><option value="7" selected>7 dana</option><option value="10">10 dana</option></select>
          <span class="help">Ako neko licitira u poslednja 2 minuta, licitacija se produžava za 2 minuta.</span></label>
        <div class="nf-ponude" data-nf-samo="fiksna">
          <label class="nf-prekidac"><input type="checkbox" name="ponude" checked><span><b>Primam ponude za nižu cenu</b><small>Kupac predloži cenu, ti prihvatiš, odbiješ ili predložiš drugu</small></span></label>
          <label class="field"><span>Ne primam ponude ispod (RSD) <span class="muted small">(nije obavezno)</span></span><input name="minPonuda" type="number" min="1" step="1" inputmode="numeric" placeholder="bez ograničenja">
            <span class="help">Niže ponude se odbijaju odmah, uz poruku kupcu koliko najmanje primaš.</span></label></div>
        <p class="nf-zbir" id="nfZbir" data-nf-samo="paket"></p></section>

      <section class="nf-blok"><h2 class="nf-naslov">Preuzimanje</h2>
        <div class="nf-izbori">
          <label class="nf-izbor"><input type="checkbox" name="dostava" value="licno" checked>${ikona("pin")}<span><b>Lično</b><small>Preuzimanje u gradu</small></span><i class="nf-kvacica">${ikona("check", "sm")}</i></label>
          <label class="nf-izbor"><input type="checkbox" name="dostava" value="posta" checked>${ikona("truck")}<span><b>Pošta</b><small>Post Express ili kurir, broj pošiljke u porukama</small></span><i class="nf-kvacica">${ikona("check", "sm")}</i></label>
        </div>
        <p class="nf-info">${ikona("message", "sm")}<span>Kupci ti pišu porukom na sajtu. U <a class="link" href="/nalog">podešavanjima naloga</a> možeš da dodaš telefon i mreže koje želiš da prikažeš na oglasima.</span></p></section>

      <div class="nf-kraj"><p class="nf-sazetak" id="nfSazetak" aria-live="polite"></p><p class="form-msg" id="nfGreska" role="alert"></p><button class="btn btn-primary btn-block" type="submit">${ikona("plus")}<span id="nfObjavi">Objavi oglas</span></button>
        <small class="muted">Objavljivanjem prihvataš <a class="link" href="/uslovi">pravila korišćenja</a>.</small></div>
    </div>
    <aside class="nf-pregled" aria-label="Pregled oglasa"><span class="eyebrow">Ovako će izgledati na sajtu</span><div id="nfPregled"></div></aside></div>
  </form>`;
}

function ishodLicitacije(o) {
  if (o.status === "sold") {
    const ja_ = o.pobednik === ja(), prodavac_ = o.prodavac === ja();
    return `<div class="outcome ok">${ikona("check")}<div><b>${ja_ ? "Pobedio si" : "Prodato"} · ${rsd(o.konacnaCena)}</b>
      <span class="small">${ja_ ? "Dogovori plaćanje i preuzimanje sa prodavcem." : `Pobednik: @${esc(o.pobednik)}`}</span>
      ${ja_ || prodavac_ ? `<a class="btn btn-primary" href="/poruke" style="margin-top:10px">${ikona("message")}${ja_ ? "Piši prodavcu" : "Piši kupcu"}</a>` : ""}</div></div>`;
  }
  if (o.status === "ended") {
    return `<div class="outcome">${ikona("clock")}<div><b>Završeno bez ponuda</b>
      ${o.prodavac === ja() ? `<span class="small">Pokreni licitaciju ponovo, možda sa nižom početnom cenom u novom oglasu.</span>
        <div class="row" style="margin-top:10px"><button class="btn btn-primary" data-ponovo="${o.id}:7">${ikona("undo")}Ponovo na 7 dana</button><button class="btn" data-ponovo="${o.id}:3">3 dana</button></div>` : ""}</div></div>`;
  }
  return `<div class="outcome">${ikona("clock")}<div><b>Licitacija je završena</b><span class="small">Proglašavamo pobednika…</span></div></div>`;
}

function vlasnikDugmad(o) {
  const cena = o.licitacija ? "" : `<button class="btn" data-nova-cena="${o.id}">${ikona("tag")}Promeni cenu</button>`;
  if (!SERVER) return `<span class="muted small">Ovo je tvoj oglas.</span>${cena}`;
  // Panel vlasnika: istek i uvid preko cele širine, pa glavno dugme i ravnomerna mreža ostalih (ne razvlači se na srednjim ekranima)
  return `<div class="vlasnik">${istekHtml(o)}<div class="uvid" id="uvidOglasa" aria-live="polite"></div>
    <button class="btn btn-primary vlasnik-glavno" data-status="${o.id}:sold">${ikona("check")}Označi kao prodato</button>
    <div class="vlasnik-akcije">
    ${o.status === "active" || !o.status ? `<button class="btn" data-izmeni-oglas="${o.id}">${ikona("tag")}Izmeni oglas</button>` : ""}${cena}
    ${(o.status === "active" || !o.status) && !o.licitacija ? `<button class="btn" data-nosim-otvori="${o.id}">${ikona("calendar")}Nosim na događaj</button>` : ""}
    <button class="btn" data-provera-otvori="${o.id}">${ikona("camera")}${o.provera ? "Fotografija za proveru" : "Slikaj za proveru"}</button>
    <button class="btn btn-ghost" data-status="${o.id}:removed">${ikona("trash")}Ukloni oglas</button></div></div>`;
}

function listaZelja() {
  const ids = zelje();
  const lista = sviOglasi().filter((o) => ids.includes(o.id));
  return `<section class="section"><div class="section-head"><div><span class="eyebrow">Sačuvano</span><h1 style="font-size:clamp(30px,4vw,42px)">Lista želja</h1></div></div>
    ${lista.length ? mreža(lista) : prazno("heart", "Još ništa nisi sačuvao. Klikni na srce na oglasu.", "/oglasi", "Pregledaj oglase")}</section>`;
}

/* ---------- poređenje cena ---------- */
const imaCene = () => CENE_UKLJUCENE && typeof PROIZVODI !== "undefined" && PROIZVODI.length > 0;
const proizvod = (id) => (imaCene() ? PROIZVODI.find((p) => p.id === String(id) || (p.gtin && p.gtin === String(id))) : null);
const prodavnica = (id) => PRODAVNICE[id] || { naziv: id, grad: "", dostava: 0 };
const dostava = (o) => { const s = prodavnica(o.prodavnica); return s.besplatnaOd && o.cena >= s.besplatnaOd ? 0 : s.dostava || 0; };
const ukupno = (o) => o.cena + dostava(o);
const RED_DOST = { na_stanju: 0, prednarudzba: 1, nema: 2 };
const DOST_TEKST = { na_stanju: "Na stanju", prednarudzba: "Prednarudžba", nema: "Nema na stanju" };
const sortPonude = (p) => [...p.ponude].sort((a, b) => RED_DOST[a.dostupnost] - RED_DOST[b.dostupnost] || ukupno(a) - ukupno(b));
const najnizaPonuda = (p) => { const s = sortPonude(p); return s.find((o) => o.dostupnost !== "nema") || s[0]; };
const usteda = (p) => {
  const c = p.ponude.filter((o) => o.dostupnost !== "nema").map((o) => o.cena);
  return c.length > 1 ? Math.round((1 - Math.min(...c) / Math.max(...c)) * 100) : 0;
};
const prodavnicaTekst = (n) => (n === 1 ? "1 prodavnica" : n < 5 ? `${n} prodavnice` : `${n} prodavnica`);
const datum = (iso) => new Date(iso).toLocaleString("sr-RS", { day: "numeric", month: "numeric", hour: "2-digit", minute: "2-digit" });

function proizvodKartica(p) {
  const n = najnizaPonuda(p), u = usteda(p);
  return `<article class="card">
    <div class="badges">${u ? `<span class="badge b-save">do -${u}%</span>` : ""}</div>
    ${art(p)}
    <div class="info">
      <h3><a class="stretched" href="/cena/${encodeURIComponent(p.id)}">${esc(p.naziv)}</a></h3>
      <div class="meta"><span>${ikona("package", "sm")}${prodavnicaTekst(p.ponude.length)}</span></div>
      <div class="price-row"><span class="small muted">od</span><span class="price">${rsd(n.cena)}</span>
        <span class="small muted" style="width:100%">u prodavnici ${esc(prodavnica(n.prodavnica).naziv)}</span></div>
    </div></article>`;
}

function cene(params) {
  if (!imaCene()) return `<div class="section">${prazno("tag", "Još nema uvezenih cena. Pokreni: node scripts/uvoz-feedova.mjs", "/", "Početna")}</div>`;
  const q = (params.get("q") || "").trim(), k = novaKategorija(params.get("kat") || ""), sort = params.get("sort") || "usteda";
  let lista = PROIZVODI.filter((p) => (!k || p.kat === k) && (!q || bezKvacica(p.naziv + " " + (p.brend || "")).includes(bezKvacica(q))));
  const sorteri = {
    usteda: (a, b) => usteda(b) - usteda(a),
    jeftino: (a, b) => najnizaPonuda(a).cena - najnizaPonuda(b).cena,
    skupo: (a, b) => najnizaPonuda(b).cena - najnizaPonuda(a).cena,
    prodavnice: (a, b) => b.ponude.length - a.ponude.length,
  };
  lista.sort(sorteri[sort] || sorteri.usteda);
  const link = (kk) => { const p = new URLSearchParams(params); kk ? p.set("kat", kk) : p.delete("kat"); return "/cene" + (p.toString() ? "?" + p : ""); };
  const kategorije = KATEGORIJE.filter((x) => PROIZVODI.some((p) => p.kat === x.id));

  return `<section class="section">
    <div class="cene-head">
      <div><span class="eyebrow">${ikona("tag", "sm")}Novo iz prodavnica</span><h1>Uporedi cene</h1>
        <p class="muted">${PROIZVODI.length} proizvoda iz ${Object.keys(PRODAVNICE).length} prodavnica na jednom mestu. Ažurirano ${datum(CENE_AZURIRANO)}.</p></div>
      <form class="search cene-search" id="ceneForm" role="search">
        <span class="search-ico">${ikona("search")}</span>
        <input name="q" type="search" value="${esc(q)}" placeholder="Naziv, brend, broj seta…" aria-label="Pretraga proizvoda">
        <button class="btn btn-primary btn-sm" type="submit">Traži</button>
      </form>
    </div>
    <div class="list-top" style="margin-top:20px">
      <div class="chips">
        <a class="chip ${!k ? "on" : ""}" href="${link("")}">Sve</a>
        ${kategorije.map((x) => `<a class="chip ${k === x.id ? "on" : ""}" href="${link(x.id)}"><span class="dot" style="background:${x.boja}">${ikona(x.ikona)}</span>${x.naziv}</a>`).join("")}
      </div>
      <select id="ceneSort" aria-label="Sortiranje">
        <option value="usteda" ${sort === "usteda" ? "selected" : ""}>Najveća razlika u ceni</option>
        <option value="jeftino" ${sort === "jeftino" ? "selected" : ""}>Najjeftinije</option>
        <option value="skupo" ${sort === "skupo" ? "selected" : ""}>Najskuplje</option>
        <option value="prodavnice" ${sort === "prodavnice" ? "selected" : ""}>Najviše prodavnica</option>
      </select>
    </div>
    ${lista.length ? `<div class="grid">${lista.map(proizvodKartica).join("")}</div>` : prazno("search", "Nijedan proizvod ne odgovara pretrazi.", "/cene", "Prikaži sve")}
    <p class="muted small" style="margin-top:24px">Prodaješ kolekcionarske stvari? <a class="link" href="/za-prodavnice">Uključi svoju prodavnicu besplatno</a>.</p>
  </section>`;
}

function cenaStrana(id) {
  const p = proizvod(decodeURIComponent(id));
  if (!p) return `<div class="section">${prazno("package", "Proizvod nije pronađen.", "/cene", "Nazad na poređenje")}</div>`;
  const k = kat(p.kat), ponude = sortPonude(p), najbolja = ponude[0], u = usteda(p);
  const polovni = p.gtin ? sviOglasi().filter((o) => o.gtin === p.gtin) : [];

  const red = (o, i) => {
    const s = prodavnica(o.prodavnica), d = dostava(o);
    return `<li class="offer ${i === 0 && o.dostupnost !== "nema" ? "best" : ""} ${o.dostupnost === "nema" ? "out" : ""}">
      <div class="o-shop"><b>${esc(s.naziv)}</b>${i === 0 && o.dostupnost !== "nema" ? `<span class="badge b-best">Najpovoljnije</span>` : ""}
        <span class="small muted">${ikona("pin", "sm")}${esc(s.grad)}</span>
        <span class="small muted o-title" title="Naziv u prodavnici">${esc(o.naslov)}</span></div>
      <div class="o-avail"><span class="avail a-${o.dostupnost}">${DOST_TEKST[o.dostupnost]}</span></div>
      <div class="o-price"><span class="price">${rsd(o.cena)}</span>
        <span class="small muted">${d ? `+ dostava ${rsd(d)}` : "besplatna dostava"}</span>
        <span class="small"><b>Ukupno ${rsd(ukupno(o))}</b></span></div>
      <a class="btn ${i === 0 && o.dostupnost !== "nema" ? "btn-primary" : ""}" href="${esc(o.link)}" target="_blank" rel="noopener nofollow sponsored">U prodavnicu${ikona("arrow", "sm")}<span class="sr">(otvara se u novom prozoru)</span></a>
    </li>`;
  };

  return `<nav class="crumbs" aria-label="Putanja"><a href="/">Početna</a><span aria-hidden="true">/</span><a href="/cene">Uporedi cene</a><span aria-hidden="true">/</span><a href="/cene?kat=${k.id}">${k.naziv}</a><span aria-hidden="true">/</span><span aria-current="page">${esc(p.naziv)}</span></nav>
  <div class="detail">
    <div class="gallery">${art(p)}</div>
    <div>
      <span class="eyebrow">${ikona(k.ikona, "sm")}${k.naziv}</span>
      <h1>${esc(p.naziv)}</h1>
      <p class="muted">${p.brend ? `Brend: <b>${esc(p.brend)}</b>` : ""}${p.gtin ? ` · EAN ${esc(p.gtin)}` : ""}</p>
      <div class="panel">
        <span class="eyebrow">Najniža cena</span>
        <div class="big-price">${rsd(najbolja.cena)}</div>
        <p class="muted" style="margin-top:4px">u prodavnici <b>${esc(prodavnica(najbolja.prodavnica).naziv)}</b>${u ? ` · do <b>${u}%</b> jeftinije nego u najskupljoj` : ""}</p>
        ${polovni.length ? `<p style="margin-top:12px"><a class="link" href="/cena/${encodeURIComponent(p.id)}" data-scroll="polovno">${ikona("tag", "sm")} Polovno na Geek Srbiji od ${rsd(Math.min(...polovni.map(trenutnaCena)))}</a></p>` : ""}
      </div>
    </div>
  </div>
  <section class="section" style="padding-top:8px">
    <div class="section-head"><div><span class="eyebrow">${prodavnicaTekst(ponude.length)}</span><h2>Ponude prodavnica</h2></div></div>
    <ol class="offers">${ponude.map(red).join("")}</ol>
    <p class="muted small" style="margin-top:12px">Cene i dostupnost stižu iz feedova prodavnica (ažurirano ${datum(CENE_AZURIRANO)}). Konačnu cenu proveri u prodavnici pre kupovine.</p>
  </section>
  ${istorijaHtml(p)}
  ${polovni.length ? `<section class="section" id="polovno"><div class="section-head"><div><span class="eyebrow">Od kolekcionara</span><h2>Polovno na Geek Srbiji</h2></div></div>${mreža(polovni)}</section>`
    : `<section class="section"><div class="banner" style="margin:0"><div><h2>Imaš ovaj komad?</h2><p>Prodaj ga kolekcionarima, ispod cene iz prodavnice.</p></div><a class="btn" href="/dodaj">${ikona("plus")}Dodaj oglas</a></div></section>`}`;
}

function zaProdavnice() {
  const polja = [
    ["g:id", "da", "Šifra proizvoda u tvojoj prodavnici"],
    ["g:title", "da", "Naziv proizvoda"],
    ["g:link", "da", "Link do stranice proizvoda"],
    ["g:price", "da", "Cena u dinarima, npr. 4.990,00 RSD"],
    ["g:availability", "da", "in_stock, out_of_stock ili preorder"],
    ["g:gtin", "preporučeno", "EAN bar-kod, po njemu spajamo isti proizvod iz više prodavnica"],
    ["g:brand", "preporučeno", "Proizvođač (LEGO, Funko, Hot Toys…)"],
    ["g:product_type", "preporučeno", "Tvoja kategorija, npr. Figure > Funko Pop"],
    ["g:sale_price", "ne", "Akcijska cena, ako postoji"],
    ["g:condition", "ne", "new (polovni artikli idu u oglase)"],
  ];
  return `<section class="hero" style="grid-template-columns:1fr">
    <div>
      <span class="eyebrow">Za prodavnice</span>
      <h1>Tvoji proizvodi pred <mark>kolekcionarima</mark>.</h1>
      <p class="lead">Geek Srbija na jednom mestu prikazuje cene iz svih prodavnica kolekcionarskih stvari. Kupac pronađe najbolju ponudu i klikom ode na tvoj sajt, a kupovina se završava kod tebe.</p>
      <div class="hero-cta"><button class="btn btn-primary" data-prijava>${ikona("plus")}Prijavi prodavnicu</button><a class="btn" href="/cene">Pogledaj poređenje</a></div>
    </div>
  </section>
  <section class="section">
    <div class="steps">
      <div class="step"><div class="si">${ikona("upload")}</div><b>Pošalji link do feeda</b><p class="muted">XML ili CSV sa proizvodima. Ako već imaš feed za Google Shopping, on radi bez izmena.</p></div>
      <div class="step"><div class="si">${ikona("clock")}</div><b>Mi ga osvežavamo</b><p class="muted">Cene i stanje se preuzimaju više puta dnevno, pa nema ručnog unosa.</p></div>
      <div class="step"><div class="si">${ikona("arrow")}</div><b>Kupci dolaze kod tebe</b><p class="muted">Dugme „U prodavnicu“ vodi direktno na stranicu proizvoda na tvom sajtu.</p></div>
    </div>
  </section>
  <section class="section">
    <div class="section-head"><div><span class="eyebrow">Format</span><h2>Šta feed treba da sadrži</h2></div></div>
    <div class="table-wrap"><table class="spec">
      <thead><tr><th>Polje</th><th>Obavezno</th><th>Opis</th></tr></thead>
      <tbody>${polja.map(([f, o, d]) => `<tr><td><code>${f}</code></td><td>${o}</td><td>${d}</td></tr>`).join("")}</tbody>
    </table></div>
    <pre class="code"><code>${esc(`<item>
  <g:id>FG-1042</g:id>
  <g:title>Funko Pop! The Witcher – Geralt</g:title>
  <g:link>https://tvoja-prodavnica.rs/geralt</g:link>
  <g:price>2.490,00 RSD</g:price>
  <g:availability>in_stock</g:availability>
  <g:gtin>2000000000035</g:gtin>
  <g:brand>Funko</g:brand>
</item>`)}</code></pre>
  </section>`;
}

/* ---------- ruter ---------- */
// Adresa koju je server (index.php) već opisao naslovom i opisom; dok je korisnik na njoj, pregledač ih ne menja
let serverskaStrana = document.querySelector('meta[name="robots"]') ? location.pathname + location.search : null;
const PRIVATNE_STRANE = ["poruke", "prijava", "admin", "obavestenja", "dodaj", "zelje", "kolekcija", "nova-lozinka"];
function postaviMeta(sel, atr, vrednost) {
  let el = document.head.querySelector(sel);
  if (!el) { el = document.createElement(sel.startsWith("link") ? "link" : "meta"); const [, k, v] = sel.match(/\[(\w+)="([^"]+)"\]/); el.setAttribute(k, v); document.head.append(el); }
  el.setAttribute(atr, vrednost);
}
function osveziMetaOznake(delovi, params) {
  const put = "/" + delovi.join("/");
  const kat = delovi[0] === "oglasi" && KATEGORIJE.some((k) => k.id === novaKategorija(params.get("kat") || "")) ? `?kat=${novaKategorija(params.get("kat") || "")}` : delovi[0] === "oglasi" && params.get("tip") === "licitacija" ? "?tip=licitacija" : "";
  const kanon = "https://www.geeksrbija.in.rs" + put + kat;
  postaviMeta('link[rel="canonical"]', "href", kanon);
  postaviMeta('meta[property="og:url"]', "content", kanon);
  postaviMeta('meta[name="robots"]', "content", PRIVATNE_STRANE.includes(delovi[0]) ? "noindex,nofollow" : "index,follow");
  const o = delovi[0] === "oglas" && nadjiOglas(delovi[1]);
  if (o) postaviMeta('meta[name="description"]', "content", `${o.naslov}, ${o.stanje.toLowerCase()}, ${rsd(o.cena)}, ${grad(o)}. ${o.opis || ""}`.slice(0, 155));
}
// Pomoć za Barič: linija iznad zaglavlja na svim stranama (osim poruka) i traka na početnoj.
// Kad više ne bude potrebno, stavi false i sve nestaje. Tekst namerno ne tvrdi šta trenutno treba, jer se stanje menja.
const POMOC_BARIC = true;
const POMOC_VEZA = 'href="https://pomoczabaric.com/" target="_blank" rel="noopener"';
const srceFlaster = () => `<svg class="srce-flaster" viewBox="0 0 100 94" aria-hidden="true"><path d="M50 88C18 64 6 47 6 30 6 16 17 7 29 7c9 0 17 5 21 13C54 12 62 7 71 7c12 0 23 9 23 23 0 17-12 34-44 58z" fill="#C8202F"/><g transform="rotate(-24 50 46)"><rect x="22" y="36" width="56" height="20" rx="10" fill="#F6D9B8"/><rect x="40" y="36" width="20" height="20" fill="#E9C096"/></g></svg>`;
const pomocTraka = () => (POMOC_BARIC ? `<div class="pomoc-zona puna"><div class="wrap"><a class="pomoc-traka" ${POMOC_VEZA}>${srceFlaster()}
    <span class="pt-tekst"><b>Pomoć za Barič</b><span>Proveri šta je danas potrebno i kako da pomogneš.</span></span>
    <span class="pt-veza"><span>pomoczabaric.com </span>↗</span></a></div></div>` : "");
function osveziLinijuPomoci(strana) {
  const l = document.getElementById("linijaPomoc");
  if (!l) return;
  // u porukama je visina ekrana tačno raspoređena, pa tamo linije nema
  l.hidden = !POMOC_BARIC || strana === "poruke";
  if (!l.hidden && !l.firstChild) l.innerHTML = `<a class="pomoc-linija" ${POMOC_VEZA}>${srceFlaster()}<span><b>Pomoć za Barič</b><span class="pl-dugo">: proveri šta je danas potrebno</span> <u>Kako da pomognem ↗</u></span></a>`;
}
function ruta() {
  const [path, query = ""] = trenutna().split("?");
  const params = new URLSearchParams(query);
  const delovi = path.split("/").filter(Boolean);
  let html, posle, naslov = "Geek Srbija – kupoprodaja kolekcionarskih stvari";
  // Spojene kategorije: stari ?kat= linkovi vode na novu kategoriju
  if (STARE_KATEGORIJE[params.get("kat")]) { params.set("kat", STARE_KATEGORIJE[params.get("kat")]); return idiNa(path + "?" + params, { zameni: true }); }
  // Posle prijave preko Google-a: novi nalog prvo bira korisničko ime, a postojeći ide na početnu
  // (ili na stranu sa koje je krenuo, ako ga je tamo dočekala prijava)
  if (SERVER?.korisnik && typeof privremenoIme === "function") {
    if (privremenoIme(SERVER.korisnik.ime)) { if (!["prijava", "nalog", "uslovi", "privatnost"].includes(delovi[0])) return idiNa("/prijava", { zameni: true }); }
    else { let p = null; try { p = sessionStorage.getItem("gs.posle"); sessionStorage.removeItem("gs.posle"); } catch { /* bez povratka */ }
      if (p && p !== trenutna() && !p.startsWith("/prijava")) return idiNa(p, { zameni: true }); }
  }
  // Skriveno poređenje cena: stari linkovi vode na početnu
  if (!CENE_UKLJUCENE && ["cene", "cena", "za-prodavnice"].includes(delovi[0])) return idiNa("/", { zameni: true });
  if (!KATALOG_UKLJUCEN && delovi[0] === "katalog") return idiNa("/", { zameni: true });
  if (delovi[0] !== "poruke" && typeof prestaniPracenjeKucanja === "function") prestaniPracenjeKucanja();
  if (delovi[0] !== "oglasi" && FILTERI_OTVORENI) { FILTERI_OTVORENI = false; document.body.classList.remove("filteri-otvoreni"); }
  switch (delovi[0]) {
    case "oglasi": html = oglasi(params); naslov = "Oglasi – Geek Srbija"; break;
    case "oglas": html = oglas(idOglasa(delovi[1])); { const o = nadjiOglas(delovi[1]); if (o) naslov = o.naslov + " – Geek Srbija"; } break;
    case "cene": html = cene(params); naslov = "Uporedi cene – Geek Srbija"; break;
    case "cena": html = cenaStrana(delovi[1]); { const p = proizvod(decodeURIComponent(delovi[1] || "")); if (p) naslov = p.naziv + " – cene – Geek Srbija"; } break;
    case "za-prodavnice": html = zaProdavnice(); naslov = "Za prodavnice – Geek Srbija"; break;
    case "dodaj": html = dodaj(params); naslov = "Dodaj oglas – Geek Srbija"; break;
    case "zelje": html = listaZelja(); naslov = "Lista želja – Geek Srbija"; break;
    default:
      if (RUTE[delovi[0]]) { const r = RUTE[delovi[0]](delovi.slice(1), params); html = r.html; naslov = r.naslov + " – Geek Srbija"; posle = r.posle; }
      else html = početna();
  }
  osveziLinijuPomoci(delovi[0]);
  $("#app").innerHTML = html;
  // traka sa cenom na oglasu ide van #app (animacija ulaza bi je inače vezala za stranu umesto za ekran)
  document.querySelectorAll("body > .oglas-traka").forEach((x) => x.remove());
  document.body.classList.remove("zaglavlje-gore");
  const traka = $("#app .oglas-traka");
  if (traka) document.body.append(traka);
  document.body.classList.toggle("ima-traku", !!traka);
  posle?.();
  if (delovi[0] === "oglas") { const o = nadjiOglas(delovi[1]); if (o) {
    if (/^[a-z]?\d+$/i.test(delovi[1] || "") && slugOglasa(o.naslov)) { history.replaceState(null, "", urlOglasa(o) + location.search + location.hash); serverskaStrana = location.pathname + location.search; } zabeleziPregled(o); setTimeout(() => nastaviRadnju(o.id), 0); if (o.prodavac === ja() && SERVER) crtajUvid(o); if (o.licitacija) prikaziMojuNajvisu(o.id); } }
  // Pri prvom učitavanju server (index.php) je već postavio pun naslov i opis za Google; posle ih menja pregledač
  if (serverskaStrana !== location.pathname + location.search) { serverskaStrana = null; document.title = naslov; osveziMetaOznake(delovi, params); }
  $("#searchInput").value = params.get("q") || "";
  osveziZaglavlje(delovi[0] === "oglasi" && params.get("tip") === "licitacija" ? "licitacija" : delovi[0] === "cena" ? "cene" : delovi[0] === "dogadjaj" ? "dogadjaji" : delovi[0] === "prodavac" && decodeURIComponent(delovi[1] || "") === ja() ? "kolekcija" : delovi[0] === "poruke" ? "poruke" : delovi[0]);
  if (delovi[0] === "dodaj") crtajSlikeForme();
  oziviStranu();
}

function osveziZaglavlje(aktivna) {
  // Broj na srcu = oglasi koji se vide na listi želja (prodati, uklonjeni i sakriveni oglasi se ne broje)
  const aktivni = new Set(sviOglasi().map((o) => o.id));
  const n = new Set(zelje().filter((id) => aktivni.has(id))).size;
  const c = $("#wishCount");
  c.textContent = n; c.dataset.n = n;
  osveziObavestenja();
  osveziBrojPoruka();
  osveziDonjiMeni();
  const nl = $("#nalogLink");
  if (SERVER?.korisnik) { nl.href = "/nalog"; nl.setAttribute("aria-label", `Moj nalog (@${SERVER.ime})`); nl.innerHTML = `${SERVER.korisnik.avatar ? `<span class="mini-avatar ima-sliku"><img src="${esc(SERVER.korisnik.avatar)}" alt=""></span>` : `<span class="mini-avatar">${esc((SERVER.ime || "?")[0].toUpperCase())}</span>`}<span class="nav-natpis">Nalog</span>`; }
  else if (SERVER) { nl.href = "/prijava"; nl.setAttribute("aria-label", "Prijava"); nl.innerHTML = `<span class="nav-txt">Prijava</span>`; }
  else { nl.href = "/kolekcija"; nl.setAttribute("aria-label", "Moja kolekcija"); nl.innerHTML = ikona("user"); }
  document.body.classList.toggle("mod-on", !!SERVER?.moderator);
  const bb = $("#banBar");
  bb.hidden = !SERVER?.blokiran;
  if (SERVER?.blokiran) bb.innerHTML = `<div class="wrap">${ikona("ban", "sm")} Nalog je blokiran do ${new Date(SERVER.korisnik.blokiranDo).toLocaleString("sr-Latn-RS", { day: "numeric", month: "long", hour: "2-digit", minute: "2-digit" })}. Razlog: ${esc(SERVER.korisnik.razlogBlokade || "")}. Za žalbu piši na podrska@geeksrbija.in.rs.</div>`;
  if (SERVER?.moderator) SERVER.rpc("mod_statistika").then((s) => { const c = $("#modCount"); c.textContent = s[0].otvorenih_prijava; c.dataset.n = s[0].otvorenih_prijava; }).catch(() => {});
  document.querySelectorAll("[data-nav]").forEach((a) => {
    const on = a.dataset.nav === aktivna;
    a.classList.toggle("active", on);
    on ? a.setAttribute("aria-current", "page") : a.removeAttribute("aria-current");
  });
}

/* ---------- događaji ---------- */
// Filteri na telefonu iskaču odozdo; ostaju otvoreni dok se menjaju (strana se pri svakoj promeni crta iznova)
let FILTERI_OTVORENI = false;
function filterUHash(form) {
  const fd = new FormData(form);
  const p = new URLSearchParams();
  for (const [k, v] of fd) if (v) p.append(k, v);
  const sort = $("#sort")?.value;
  if (sort && sort !== "novo") p.set("sort", sort);
  // Filter ne pravi novi korak u istoriji i ne baca korisnika na vrh: polje, spisak filtera i strana ostaju gde su bili
  const a = document.activeElement, u = form.contains(a) || a?.id === "sort" ? a : null, y = scrollY, fy = form.scrollTop;
  const isti = u && (u.id === "sort" ? "#sort" : u.dataset.kraj ? `[data-kraj="${u.dataset.kraj}"]` : u.name ? `[name="${u.name}"]${u.type === "checkbox" ? `[value="${CSS.escape(u.value)}"]` : ""}` : null);
  history.replaceState(null, "", "/oglasi" + (p.toString() ? "?" + p : ""));
  ruta();
  const novi = $("#filters"); if (novi) novi.scrollTop = fy;
  const vrhSpiska = (document.querySelector(".list-layout")?.getBoundingClientRect().top || 0) + scrollY - (document.querySelector(".top")?.offsetHeight || 0);
  scrollTo(0, FILTERI_OTVORENI ? y : Math.min(y, Math.max(0, vrhSpiska)));
  if (isti) (isti === "#sort" ? $("#sort") : novi?.querySelector(isti))?.focus({ preventScroll: true });
}

document.addEventListener("change", (e) => {
  const filters = e.target.closest("#filters");
  if (filters) return setTimeout(() => filters.isConnected && filterUHash(filters), 0); // posle prelaska na sledeće polje (Tab)
  if (e.target.id === "sort") return filterUHash($("#filters"));
  if (e.target.id === "ceneSort") { const p = new URLSearchParams(trenutna().split("?")[1] || ""); p.set("sort", e.target.value); idiNa("/cene?" + p); return; }

});

document.addEventListener("click", (e) => {
  if (e.target.closest(".skip")) { e.preventDefault(); $("#app").focus(); return; }
  const karta = e.target.closest("[data-okreni]");
  if (karta) { karta.classList.toggle("okrenuta"); karta.setAttribute("aria-pressed", karta.classList.contains("okrenuta")); return; }
  const sveKat = e.target.closest("[data-sve-kategorije]");
  if (sveKat) { sveKat.previousElementSibling?.classList.add("otvoreno"); return; }
  const w = e.target.closest("[data-wish]");
  if (w) {
    e.preventDefault();
    const id = isNaN(+w.dataset.wish) ? w.dataset.wish : +w.dataset.wish;
    const z = zelje();
    const i = z.indexOf(id);
    i >= 0 ? z.splice(i, 1) : z.push(id);
    store.set("zelje", z);
    if (SERVER?.korisnik) SERVER.cuvanja[id] = Math.max(0, (SERVER.cuvanja[id] || 0) + (i >= 0 ? -1 : 1));
    if (i < 0) bam(w, "KLIK!");
    toast(i >= 0 ? "Uklonjeno sa liste želja" : "Sačuvano na listi želja", "heart");
    const y = window.scrollY; ruta(); window.scrollTo(0, y);
    return;
  }
  const porukaBtn = e.target.closest("[data-msg]");
  if (porukaBtn) {
    const idO = porukaBtn.dataset.msg || idOglasa(trenutna().split("?")[0].split("/")[2]);
    // iz brzog pregleda gost ide preko strane oglasa, da se posle prijave vrati baš tamo
    if (SERVER && !SERVER.korisnik && porukaBtn.dataset.msg) { zatvoriModal(); idiNa(urlOglasa(nadjiOglas(idO))); }
    if (trebaPrijava()) return zapamtiRadnju("[data-msg]");
    return otvoriModal("Poruka prodavcu", "Zdravo, da li je oglas još aktuelan?", "Poruka je poslata prodavcu.", idO);
  }
  if (e.target.closest("[data-prijava]")) return otvoriModal("Prijava prodavnice", "Naziv prodavnice:\nSajt:\nLink do feeda:\nKontakt telefon ili e-mail:", "Prijava je poslata. Javićemo se uskoro.");
  const sc = e.target.closest("[data-scroll]");
  if (sc) { e.preventDefault(); document.getElementById(sc.dataset.scroll)?.scrollIntoView({ block: "start" }); return; }
  if (e.target.closest("[data-trade]")) return trebaPrijava() ? zapamtiRadnju("[data-trade]") : ponudiRazmenu(idOglasa(trenutna().split("?")[0].split("/")[2]));
  const ft = e.target.closest("#filterToggle");
  if (ft) { FILTERI_OTVORENI = $("#filters").classList.toggle("open"); ft.setAttribute("aria-expanded", FILTERI_OTVORENI); document.body.classList.toggle("filteri-otvoreni", FILTERI_OTVORENI); }
  if (e.target.closest("[data-zatvori-filtere]")) { FILTERI_OTVORENI = false; $("#filters")?.classList.remove("open"); document.body.classList.remove("filteri-otvoreni"); $("#filterToggle")?.setAttribute("aria-expanded", "false"); }
  const zatvori = e.target.closest("[data-close]");
  if (zatvori) return zatvori.matches("a[href]") ? zatvoriModal() : zatvoriRucno();
  // klik pored prozora: započeta forma ostaje otvorena (poruka prodavcu se ionako čuva), da slučajan dodir ne obriše unos
  if (e.target.id === "modal" && (!e.target.dataset.menjano || $("#modalForm")?.dataset.oglas)) zatvoriRucno();
});

document.addEventListener("submit", (e) => {
  const f = e.target;
  if (f.id === "searchForm" || f.id === "heroPretraga") {
    e.preventDefault();
    const q = f.querySelector("input[type=search]").value.trim();
    idiNa("/oglasi" + (q ? "?q=" + encodeURIComponent(q) : ""));
  } else if (f.id === "ceneForm") {
    e.preventDefault();
    const p = new URLSearchParams(trenutna().split("?")[1] || "");
    const q = new FormData(f).get("q").trim();
    q ? p.set("q", q) : p.delete("q");
    idiNa("/cene" + (p.toString() ? "?" + p : ""));
  } else if (f.id === "filters") {
    e.preventDefault(); filterUHash(f);
  } else if (f.id === "bidForm") {
    e.preventDefault();
    const id = idOglasa(trenutna().split("?")[0].split("/")[2]);
    const iznos = +new FormData(f).get("iznos");
    if (SERVER) {
      if (trebaPrijava()) return;
      const dugme = f.querySelector("button"); dugme.disabled = true;
      SERVER.licitiraj(id, iznos)
        .then((r) => { bam(dugme, "BAM!"); toast(r.najvisa > iznos ? `Neko ima višu automatsku ponudu. Sada je ${rsd(r.najvisa)}.` : `Tvoja ponuda od ${rsd(iznos)} vodi`, "gavel"); if (Date.parse(r.kraj) - Date.now() <= 121e3) toast("Licitacija je produžena za 2 minuta", "clock"); const y = scrollY; ruta(); scrollTo(0, y); })
        .catch((err) => { toast(porukaGreske(err), "close"); dugme.disabled = false; SERVER.osveziOglas(id).then(prerender); });
      return;
    }
    const ponude = store.get("ponude", {});
    (ponude[id] ||= []).push({ ko: ja(), iznos });
    store.set("ponude", ponude);
    bam(f.querySelector("button"), "BAM!");
    toast(`Tvoja ponuda od ${rsd(iznos)} vodi`, "gavel");
    const y = window.scrollY; ruta(); window.scrollTo(0, y);
  } else if (f.id === "addForm") {
    e.preventDefault();
    if (SERVER && !SERVER.korisnik) upisiNacrt(f);
    if (trebaPrijava()) return;
    document.getElementById("nfGreska").textContent = "";
    const d = Object.fromEntries(new FormData(f));
    if (!d.kat) return greskaPolja(f.kat, "Izaberi kategoriju, da bi kupci našli oglas.");
    if (!d.stanje) return greskaPolja(f.querySelector("[name=stanje]"), "Izaberi stanje predmeta.", f.querySelector("[name=stanje]").closest(".field, fieldset, [data-nf-tekst-stanje]"));
    const pravGrad = GRADOVI.find((g) => g.toLowerCase() === (d.grad || "").trim().toLowerCase());
    if (!pravGrad) return greskaPolja(f.grad, "Izaberi grad sa spiska: kucaj prva slova pa klikni na predlog.");
    d.grad = pravGrad; f.grad.value = pravGrad;
    if (d.vrstaOglasa === "paket" && dodaciIzForme(f).stavke.length < 2) return greskaPolja(document.getElementById("noviPredmet"), "Dodaj bar 2 predmeta u paket.", document.getElementById("stavkeField"));
    if (+d.cena > CENA_ZA_SLIKU && !SLIKE_FORMA.length) return greskaPolja(f.querySelector("[type=file]"), `Za oglase preko ${rsd(CENA_ZA_SLIKU)} dodaj bar jednu svoju fotografiju predmeta.`, f.querySelector("[type=file]").closest(".nf-blok"));
    const novi = {
      id: "m" + Date.now(), naslov: d.naslov.trim(), kat: d.kat, stanje: d.stanje, cena: +d.cena,
      prodavac: ja(), grad: d.grad, razmena: !!d.razmena, paket: !!d.paket, dana: 0, opis: d.opis.trim(), pod: PODKATEGORIJE[d.kat] ? d.pod || undefined : undefined, izd: IZDAVACI[d.kat] ? d.izd || undefined : undefined,
      slike: [...SLIKE_FORMA],
      ...dodaciIzForme(f),
      ...trzisteIzForme(f),
    };
    if (d.nacin === "licitacija") novi.licitacija = { kraj: Date.now() + +d.trajanje * 864e5, start: +d.cena, ponude: [] };
    if (SERVER) {
      const dugme = f.querySelector("[type=submit]"); dugme.disabled = true; document.getElementById("nfObjavi").textContent = "Objavljujem…";
      SERVER.objavi(novi, SLIKE_FORMA).then((id) => {
        obrisiNacrt();
        if (d.izKolekcije) store.set("kolekcija", kolekcija().filter((s) => s.id !== d.izKolekcije));
        SLIKE_FORMA = [];
        const n = koTrazi(novi);
        toast(n ? `Oglas je objavljen. ${n} ${n === 1 ? "kolekcionar traži" : "kolekcionara traže"} baš ovo.` : "Oglas je objavljen", "verified");
        idiNa(urlOglasa({ id, naslov: novi.naslov }));
      }).catch((err) => { document.getElementById("nfGreska").textContent = "Objava nije uspela. " + porukaGreske(err) + " Ništa nije izgubljeno, pokušaj ponovo."; dugme.disabled = false; nfOsvezi(f); });
      return;
    }
    try { localStorage.setItem("vitrina.mojiOglasi", JSON.stringify([novi, ...mojiOglasi()])); obrisiNacrt(); }
    catch { toast("Nema mesta u pregledaču za ove fotografije. Ukloni neku ili obriši stari oglas.", "camera"); return; }
    if (d.izKolekcije) store.set("kolekcija", kolekcija().filter((s) => s.id !== d.izKolekcije));
    SLIKE_FORMA = [];
    const n = koTrazi(novi);
    toast(n ? `Oglas je objavljen. ${n} ${n === 1 ? "kolekcionar traži" : "kolekcionara traže"} baš ovo.` : "Oglas je objavljen", "verified");
    idiNa(urlOglasa(novi));
  } else if (f.id === "modalForm") {
    e.preventDefault();
    if (SERVER && f.dataset.oglas) {
      const tekst = f.querySelector("textarea").value.trim(), dugme = f.querySelector("[type=submit]"), idO = f.dataset.oglas;
      if (dugme.disabled) return;
      dugme.disabled = true; dugme.textContent = "Šaljem…";
      SERVER.posaljiPoruku(idO, tekst)
        .then((conv) => { NACRTI_PORUKA.delete(idO); zatvoriModal(); toast("Poruka je poslata", "message"); idiNa("/poruke/" + conv); })
        .catch((err) => { dugme.disabled = false; dugme.textContent = "Pošalji"; const p = document.getElementById("modalMsg"); if (p) p.textContent = "Poruka nije poslata. " + porukaGreske(err); });
      return;
    }
    toast(f.dataset.ok, "message");
    zatvoriModal();
  }
});

let poslednjiFokus = null;
const NACRTI_PORUKA = new Map(); // nedovršene poruke po oglasu, dok je strana otvorena
document.addEventListener("input", (e) => {
  const m = e.target.closest?.("#modal");
  if (!m) return;
  m.dataset.menjano = "1";
  const f = e.target.closest("#modalForm");
  if (f?.dataset.oglas) NACRTI_PORUKA.set(f.dataset.oglas, e.target.value);
});
function otvoriModal(naslov, tekst, ok, oglasId) {
  poslednjiFokus = document.activeElement;
  const m = $("#modal");
  delete m.dataset.menjano; m.className = "modal";
  if (oglasId !== undefined) tekst = NACRTI_PORUKA.get(String(oglasId)) || tekst;
  m.innerHTML = `<form class="modal-box" id="modalForm" data-ok="${esc(ok)}" ${oglasId !== undefined ? `data-oglas="${esc(String(oglasId))}"` : ""} role="dialog" aria-modal="true" aria-labelledby="modalTitle">
    <h3 id="modalTitle">${esc(naslov)}</h3><p class="muted small">Prodavac će dobiti obaveštenje.</p>
    <textarea required aria-label="Tekst poruke">${esc(tekst)}</textarea>
    <p class="form-msg" id="modalMsg" role="alert"></p>${SAVETI_KRATKO}<div class="row"><button type="button" class="btn btn-ghost" data-close>Otkaži</button><button class="btn btn-primary" type="submit">Pošalji</button></div></form>`;
  m.hidden = false;
  const ta = $("textarea", m); ta.focus(); ta.setSelectionRange(ta.value.length, ta.value.length);
}
function prikaziModal(html, klasa = "") {
  poslednjiFokus = document.activeElement;
  const m = $("#modal");
  delete m.dataset.menjano;
  m.className = "modal " + klasa;
  m.innerHTML = html;
  m.hidden = false;
  m.querySelector("input:not([type=hidden]), textarea, select, button")?.focus();
}
function zatvoriModal() {
  const m = $("#modal");
  if (m.hidden) return;
  m.hidden = true;
  m.className = "modal";
  lightbox = null;
  BRZI_PREGLED = false;
  poslednjiFokus?.focus();
}
// Brzi pregled ima svoj korak u istoriji: „Nazad“ zatvara pregled, a ne menja stranu ispod njega (ruter.js)
let BRZI_PREGLED = false;
function zatvoriRucno() {
  if ($("#modal").hidden) return;
  zatvoriModal();
  if (history.state?.brzi) { PRESKOCI_POPSTATE = true; history.back(); }
}
document.addEventListener("keydown", (e) => {
  if (e.key === "Escape") { zatvoriRucno(); if (FILTERI_OTVORENI) { FILTERI_OTVORENI = false; $("#filters")?.classList.remove("open"); document.body.classList.remove("filteri-otvoreni"); $("#filterToggle")?.setAttribute("aria-expanded", "false"); } }
  // Zadrži fokus unutar otvorenog modala
  if (e.key === "Tab" && !$("#modal").hidden) {
    const el = [...$("#modal").querySelectorAll("a[href], input, select, textarea, button")].filter((x) => !x.disabled && x.offsetParent !== null);
    const [prvi, posl] = [el[0], el[el.length - 1]];
    if (e.shiftKey && document.activeElement === prvi) { e.preventDefault(); posl.focus(); }
    else if (!e.shiftKey && document.activeElement === posl) { e.preventDefault(); prvi.focus(); }
  }
});

// Greška uz samo polje (ostaje dok se polje ne promeni), umesto poruke koja nestane
function greskaPolja(el, tekst, mesto) {
  const f = el.form || el.closest("form"), okvir = mesto || el.closest(".field") || el.parentElement;
  f.querySelectorAll(".polje-greska").forEach((x) => x.remove());
  f.querySelectorAll("[aria-invalid]").forEach((x) => { x.removeAttribute("aria-invalid"); x.removeAttribute("aria-describedby"); });
  const p = document.createElement("p"); p.className = "form-msg polje-greska"; p.id = "poljeGreska"; p.setAttribute("role", "alert"); p.textContent = tekst;
  okvir.append(p); el.setAttribute("aria-invalid", "true"); el.setAttribute("aria-describedby", "poljeGreska");
  okvir.scrollIntoView({ block: "center" }); el.focus({ preventScroll: true });
  const skloni = () => { p.remove(); el.removeAttribute("aria-invalid"); el.removeAttribute("aria-describedby"); f.removeEventListener("input", skloni); f.removeEventListener("change", skloni); };
  f.addEventListener("input", skloni); f.addEventListener("change", skloni);
}
let toastT;
function toast(msg, ik = "verified") {
  const t = $("#toast");
  t.innerHTML = ikona(ik) + `<span>${esc(msg)}</span>`; t.hidden = false;
  clearTimeout(toastT); toastT = setTimeout(() => (t.hidden = true), Math.max(ik === "close" ? 7000 : 2800, String(msg).length * 60)); // greške i duže poruke stoje dovoljno da se pročitaju
}

// Semafor na stranici licitacije: dani, sati, minuti, sekunde
function semaforHtml(kraj) {
  let t = Math.max(0, Math.floor((kraj - Date.now()) / 1000));
  const d = Math.floor(t / 86400); t -= d * 86400;
  const h = Math.floor(t / 3600); t -= h * 3600;
  const m = Math.floor(t / 60), sek = t - m * 60;
  const pol = (n) => String(n).padStart(2, "0");
  const kockica = (n, natpis, kl = "") => `<span class="sf-polje ${kl}"><b>${pol(n)}</b><small>${natpis}</small></span>`;
  return `<span class="sf-natpis">Ističe za</span><span class="sf-red ${kraj - Date.now() < 36e5 ? "hot" : ""}">${kockica(d, oblik(d, "dan", "dana", "dana"))}${kockica(h, oblik(h, "sat", "sata", "sati"))}${kockica(m, "min")}${kockica(sek, "sek", "sf-sek")}</span>`;
}
setInterval(() => document.querySelectorAll("[data-semafor]").forEach((el) => (el.innerHTML = semaforHtml(+el.dataset.semafor))), 1000);

// Mali stripski natpis („KLIK!“, „BAM!“) iskoči pored dugmeta posle uspešne radnje
function bam(el, tekst = "KLIK!") {
  if (!el || !el.isConnected || matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  const r = el.getBoundingClientRect(), b = document.createElement("span");
  b.className = "bam"; b.textContent = tekst; b.setAttribute("aria-hidden", "true");
  b.style.left = Math.min(innerWidth - 100, r.right - 24) + "px"; b.style.top = Math.max(8, r.top - 44) + "px";
  document.body.appendChild(b); setTimeout(() => b.remove(), 950);
}

// Odbrojavanje licitacija
setInterval(() => document.querySelectorAll("[data-end]").forEach((el) => {
  const kraj = +el.dataset.end;
  const span = el.querySelector("span:last-child") || el;
  span.textContent = preostalo(kraj);
  el.classList.toggle("hot", vruce(kraj));
}), 1000);

// Statične ikone u zaglavlju
$("#searchIco").innerHTML = ikona("search");
document.querySelectorAll("[data-ico]").forEach((el) => (el.innerHTML = ikona(el.dataset.ico)));
primeniTemu(store.get("izgled", "auto"));
// Širina prozora bez trake za skrolovanje (za trake preko cele širine, .puna u strip.css)
const postaviVw = () => document.documentElement.style.setProperty("--vw", document.documentElement.clientWidth / 100 + "px");
postaviVw(); addEventListener("resize", postaviVw);
if (typeof ResizeObserver === "function") new ResizeObserver(postaviVw).observe(document.documentElement);
$("#addBtn").innerHTML = ikona("plus") + `<span class="lbl">Dodaj oglas</span>`;
$("#addBtn").setAttribute("aria-label", "Dodaj oglas");

// Dok stižu podaci: sive naslovnice istog oblika kao prave (strana ne skače kad se oglasi pojave)
const skeletKartice = (n = 8) => `<div class="grid skelet-grid" aria-hidden="true">${Array.from({ length: n }, (_, i) => `<div class="sk-karta" style="--d:${i * -.15}s"><div class="sk sk-slika"></div><div class="sk sk-red"></div><div class="sk sk-red kratak"></div></div>`).join("")}</div>`;
$("#app").innerHTML = `<div class="section" aria-busy="true" aria-label="Učitavam"><div class="sk sk-naslov"></div>${skeletKartice(8)}</div>`;
serverInit()
  .catch((e) => { console.error(e); SERVER = null; window.VITRINA_SERVER_GRESKA = true; })
  .finally(() => {
    document.body.classList.toggle("server-on", !!SERVER);
    document.body.classList.toggle("cene-on", CENE_UKLJUCENE);
    if (!SERVER) $("#footNapomena").textContent = "Pijaca za kolekcionare. Demo verzija – podaci se čuvaju samo u tvom pregledaču.";
    ruta();
    if (window.VITRINA_SERVER_GRESKA) toast("Server nije dostupan. Prikazujem demo podatke.", "close");
  });

// Visina zaglavlja za lepljive delove (filteri, galerija), da ne odu ispod zaglavlja
(() => {
  const top = document.querySelector(".top");
  if (!top) return;
  const postavi = () => document.documentElement.style.setProperty("--vrh", top.offsetHeight + "px");
  postavi();
  if ("ResizeObserver" in window) new ResizeObserver(postavi).observe(top); else addEventListener("resize", postavi);
})();

// Oglas na telefonu: pri skrolovanju naniže zaglavlje se skloni (ostaje linija Pomoć za Barič), naviše se vraća
(() => {
  let pre = scrollY;
  addEventListener("scroll", () => {
    const y = scrollY, d = y - pre;
    if (Math.abs(d) < 8) return;
    pre = y;
    document.documentElement.style.setProperty("--linija", (document.getElementById("linijaPomoc")?.offsetHeight || 0) + "px");
    document.body.classList.toggle("zaglavlje-gore", d > 0 && y > 200 && document.body.classList.contains("ima-traku"));
  }, { passive: true });
})();

// Polje „Izdavač“ (ili „Proizvođač“, „Brend“) u formi za oglas
function poljeIzdavaca(k, izabrano = "") {
  const lista = IZDAVACI[k];
  if (!lista) return `<div id="izdField" hidden></div>`;
  return `<label class="field" id="izdField"><span>${nazivIzdavaca(k)} <span class="muted small">(nije obavezno)</span></span><select name="izd"><option value="">Izaberi…</option>${lista.map((p) => `<option value="${p.id}" ${izabrano === p.id ? "selected" : ""}>${p.naziv}${p.opis ? ` (${p.opis})` : ""}</option>`).join("")}</select>
    <span class="help">Kupci filtriraju oglase i po ovome. Ako ne piše u spisku, izaberi „${lista[lista.length - 1].naziv}“.</span></label>`;
}
// Polje „Vrsta stripa“ u formi za oglas (samo za stripove)
function poljePodkategorije(k, izabrano = "") {
  const lista = PODKATEGORIJE[k];
  if (!lista) return `<div id="podField" hidden></div>`;
  return `<label class="field" id="podField"><span>${k === "stripovi" ? "Vrsta stripa" : "Vrsta"}</span><select name="pod"><option value="">Izaberi…</option>${lista.map((p) => `<option value="${p.id}" ${izabrano === p.id ? "selected" : ""}>${p.naziv}${p.opis ? ` (${p.opis})` : ""}</option>`).join("")}</select>
    <span class="help">Kupci filtriraju oglase po vrsti.</span></label>`;
}
document.addEventListener("change", (e) => {
  if (e.target.name !== "kat" || !e.target.closest("#addForm, #izmenaForm")) return;
  const f = e.target.form, polje = f.querySelector("#podField");
  if (polje) polje.outerHTML = poljePodkategorije(e.target.value, prepoznajPodkategoriju(e.target.value, f.naslov?.value || ""));
  const pi = f.querySelector("#izdField");
  if (pi) pi.outerHTML = poljeIzdavaca(e.target.value, prepoznajIzdavaca(e.target.value, f.naslov?.value || ""));
});
// Dok se kuca naslov stripa, vrsta se bira sama (dok je korisnik nije izabrao ručno)
document.addEventListener("input", (e) => {
  if (e.target.name !== "naslov" || !e.target.closest("#addForm")) return;
  const f = e.target.form, s = f.pod, si = f.izd;
  if (s && !s.dataset.rucno) { const p = prepoznajPodkategoriju(f.kat.value, e.target.value); if (p) s.value = p; }
  if (si && !si.dataset.rucno) { const p = prepoznajIzdavaca(f.kat.value, e.target.value); if (p) si.value = p; }
});
document.addEventListener("change", (e) => { if ((e.target.name === "pod" || e.target.name === "izd") && e.target.closest("#addForm")) e.target.dataset.rucno = "1"; });

// „izmenjeno danas u 14:20“, „izmenjeno juče u 9:05“, „izmenjeno 28. nov“
function kadIzmenjeno(t) {
  const d = new Date(t), danas = new Date(); danas.setHours(0, 0, 0, 0);
  const sat = d.toLocaleTimeString("sr-Latn-RS", { hour: "2-digit", minute: "2-digit" });
  if (d >= danas) return `danas u ${sat}`;
  if (d >= danas - 864e5) return `juče u ${sat}`;
  return d.toLocaleDateString("sr-Latn-RS", { day: "numeric", month: "short", year: d.getFullYear() === danas.getFullYear() ? undefined : "numeric" });
}

// Izmena sopstvenog oglasa: naslov, opis, stanje, grad, razmena, vrsta stripa i cena (cena ne kod licitacije)
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-izmeni-oglas]");
  if (!b || !SERVER) return;
  const o = nadjiOglas(b.dataset.izmeniOglas);
  if (!o) return;
  prikaziModal(`<form class="modal-box wide" id="izmenaForm" data-id="${o.id}" role="dialog" aria-modal="true" aria-labelledby="izmenaNaslov">
    <h3 id="izmenaNaslov">Izmeni oglas</h3>
    <p class="muted small" style="margin-top:-4px">Ispod naslova oglasa piše kada je poslednji put izmenjen.</p>
    <input type="hidden" name="kat" value="${esc(o.kat)}">
    ${uploaderHtml()}
    <label class="field"><span>Naslov</span><input name="naslov" required minlength="3" maxlength="120" value="${esc(o.naslov)}"></label>
    ${PODKATEGORIJE[o.kat] ? poljePodkategorije(o.kat, o.pod || "") : ""}
    ${IZDAVACI[o.kat] ? poljeIzdavaca(o.kat, izdavacOglasa(o)) : ""}
    ${izborStanja(o.stanje)}
    <label class="field"><span>Grad</span><select name="grad">${[...new Set([grad(o), ...GRADOVI].filter(Boolean))].map((g) => `<option ${grad(o) === g ? "selected" : ""}>${esc(g)}</option>`).join("")}</select></label>
    ${o.licitacija ? "" : `<label class="field"><span>Cena (RSD)</span><input name="cena" type="number" min="10" step="1" required inputmode="numeric" value="${o.cena}">
      <span class="help">Ako spustiš cenu, stara ostaje precrtana, a ko prati oglas dobija obaveštenje.</span></label>`}
    ${o.licitacija || o.ponude === false ? "" : `<label class="field"><span>Ne primam ponude ispod (RSD) <span class="muted small">(nije obavezno)</span></span><input name="minPonuda" type="number" min="1" step="1" inputmode="numeric" value="${o.minPonuda || ""}" placeholder="bez ograničenja">
      <span class="help">Niže ponude se odbijaju odmah, uz poruku kupcu koliko najmanje primaš.</span></label>`}
    <label class="field"><span>Opis</span><textarea name="opis" rows="5" maxlength="2000">${esc(o.opis || "")}</textarea></label>
    <label class="field check-inline"><input type="checkbox" name="razmena" ${o.razmena ? "checked" : ""}> Prihvatam i razmenu</label>
    <p class="form-msg" id="izmenaMsg" role="alert"></p>
    <div class="row" style="margin-top:14px"><button type="button" class="btn btn-ghost" data-close>Otkaži</button><button class="btn btn-primary" type="submit">${ikona("check")}Sačuvaj izmene</button></div></form>`, "modal-wide");
  // postojeće fotografije u isti spisak kao kod objave (brisanje, naslovna, dodavanje novih)
  SLIKE_FORMA = [...(o.slike || [])];
  crtajSlikeForme();
});
document.addEventListener("submit", async (e) => {
  const f = e.target;
  if (f.id !== "izmenaForm") return;
  e.preventDefault();
  const o = nadjiOglas(f.dataset.id), d = Object.fromEntries(new FormData(f)), dugme = f.querySelector("[type=submit]");
  const polja = { title: d.naslov.trim(), condition: d.stanje, city: d.grad, description: (d.opis || "").trim(), trade: !!d.razmena };
  if (PODKATEGORIJE[o.kat]) polja.subcategory = d.pod || null;
  if (IZDAVACI[o.kat]) polja.publisher = d.izd || null;
  if (!o.licitacija && +d.cena && +d.cena !== o.cena) polja.price = +d.cena;
  if (!o.licitacija && o.ponude !== false && "minPonuda" in d) polja.min_offer = +d.minPonuda || null;
  const slike = [...SLIKE_FORMA], stare = (o.slike || []).map((u) => SERVER.putanjaSlike(u)).filter(Boolean);
  const promenjeneSlike = JSON.stringify(slike) !== JSON.stringify(o.slike || []);
  const cenaPosle = polja.price ?? o.cena;
  if (!o.licitacija && cenaPosle > CENA_ZA_SLIKU && !slike.length) { document.getElementById("izmenaMsg").textContent = `Oglas skuplji od ${rsd(CENA_ZA_SLIKU)} mora imati bar jednu fotografiju.`; return; }
  dugme.disabled = true; dugme.lastChild.textContent = promenjeneSlike ? "Čuvam fotografije…" : "Čuvam…";
  try {
    if (promenjeneSlike) await SERVER.sacuvajSlikeOglasa(o.id, slike, stare, o.mala ? SERVER.putanjaSlike(o.mala) : null);
    await SERVER.izmeniOglas(o.id, polja);
    zatvoriModal(); toast("Oglas je izmenjen", "check"); prerender();
  } catch (err) { document.getElementById("izmenaMsg").textContent = porukaGreske(err); dugme.disabled = false; dugme.lastChild.textContent = "Sačuvaj izmene"; }
});

// Najnoviji prvo; „osveženi“ oglas (dugme „Osveži i produži“) se računa kao nov
const poSvezini = (a, b) => (b.svez ?? -((b.dana ?? 0) * 864e5)) - (a.svez ?? -((a.dana ?? 0) * 864e5));

// Vlasnik na svom oglasu: koliko još važi i „Osveži i produži“ (jednom u 7 dana)
function istekHtml(o) {
  if (o.licitacija || !o.istice) return "";
  const dana = Math.max(0, Math.ceil((o.istice - Date.now()) / 864e5));
  const moze = Date.now() - (o.svez || 0) >= 7 * 864e5;
  const sledece = new Date((o.svez || 0) + 7 * 864e5).toLocaleDateString("sr-Latn-RS", { weekday: "long", day: "numeric", month: "short" });
  return `<div class="istek ${dana <= 5 ? "uskoro" : ""}">${ikona("clock", "sm")}<span>Oglas važi još <b>${dana} ${dana === 1 ? "dan" : "dana"}</b>.
    ${moze ? "Osveži ga: ide na vrh liste „Novo“ i važi još 60 dana." : `Sledeće osvežavanje: ${esc(sledece)}.`}</span>
    <button class="btn btn-sm-o" data-osvezi="${o.id}" ${moze ? "" : "disabled"}>${ikona("arrow", "sm")}Osveži i produži</button></div>`;
}
document.addEventListener("click", async (e) => {
  const b = e.target.closest("[data-osvezi]");
  if (!b || !SERVER) return;
  b.disabled = true;
  try { await SERVER.osveziOglasNaVrh(b.dataset.osvezi); toast("Oglas je osvežen: na vrhu je liste i važi još 60 dana", "check"); prerender(); }
  catch (err) { toast(porukaGreske(err), "close"); b.disabled = false; }
});

// „Podeli“: gotov tekst za Facebook grupu (slika oglasa se pojavi sama kad se nalepi link), Viber i sistemsko deljenje
function tekstZaDeljenje(o) {
  const k = kat(o.kat), pod = podkategorija(o.kat, o.pod), link = `${location.origin}${urlOglasa(o)}`;
  return [`${o.licitacija ? "🔨 LICITACIJA: " : ""}${o.naslov}`,
    `💰 ${o.licitacija ? `trenutno ${rsd(trenutnaCena(o))}` : rsd(o.cena)} · ${o.stanje}${pod ? ` · ${pod.naziv}` : ` · ${k.naziv}`}`,
    `📍 ${grad(o)}${o.razmena ? " · moguća razmena" : ""}${o.dostava?.includes("posta") ? " · šaljem poštom" : ""}`,
    o.opis ? o.opis.trim().slice(0, 220) + (o.opis.trim().length > 220 ? "…" : "") : "",
    `👉 ${link}`].filter(Boolean).join("\n");
}
document.addEventListener("click", async (e) => {
  const b = e.target.closest("[data-podeli]");
  if (!b) return;
  const o = nadjiOglas(b.dataset.podeli);
  if (!o) return;
  const tekst = tekstZaDeljenje(o), link = `${location.origin}${urlOglasa(o)}`;
  prikaziModal(`<div class="modal-box" role="dialog" aria-modal="true" aria-labelledby="podeliNaslov">
    <h3 id="podeliNaslov">Podeli oglas</h3>
    <p class="small muted" style="margin:-4px 0 10px">U Facebook grupi: kopiraj tekst i nalepi ga u objavu. Kad se nalepi link, slika oglasa sa cenom se pojavi sama.</p>
    <textarea id="podeliTekst" rows="7" readonly aria-label="Tekst za deljenje">${esc(tekst)}</textarea>
    <div class="podeli-dugmad">
      <button class="btn btn-primary" type="button" data-kopiraj-tekst>${ikona("check")}Kopiraj tekst</button>
      ${navigator.share ? `<button class="btn" type="button" data-sistemsko-deljenje>${ikona("upload")}Podeli…</button>` : ""}
      <a class="btn" href="https://www.facebook.com/sharer/sharer.php?u=${encodeURIComponent(link)}" target="_blank" rel="noopener">Facebook</a>
      <a class="btn" href="viber://forward?text=${encodeURIComponent(tekst)}">Viber</a>
    </div>
    <div class="row" style="margin-top:14px;justify-content:flex-end"><button class="btn btn-ghost" data-close>Zatvori</button></div></div>`);
});
document.addEventListener("click", async (e) => {
  if (e.target.closest("[data-kopiraj-tekst]")) {
    const t = document.getElementById("podeliTekst");
    try { await navigator.clipboard.writeText(t.value); } catch { t.select(); document.execCommand("copy"); }
    toast("Tekst je kopiran: nalepi ga u objavu u grupi", "check");
    return;
  }
  if (e.target.closest("[data-sistemsko-deljenje]")) {
    const t = document.getElementById("podeliTekst").value, link = t.split("\n").at(-1).replace(/^👉 /, "");
    navigator.share({ title: document.title, text: t.replace(/\n👉 .*$/, ""), url: link }).catch(() => {});
  }
});

// Predlog cene pri objavi: za koliko su se slični predmeti prodavali na sajtu
function savetCene(f) {
  const el = document.getElementById("cenaSavet");
  if (!el || !f) return;
  const naslov = (f.naslov?.value || "").trim(), k = f.kat?.value;
  const slicni = naslov.length < 4 ? [] : PRODATO_DEMO.filter((p) => (!k || p.kat === k) && slicnost(p.naslov, naslov) >= 0.45);
  if (slicni.length < 2) { el.innerHTML = ""; return; }
  const c = slicni.map((p) => p.cena).sort((a, b) => a - b), med = c[Math.floor(c.length / 2)];
  el.innerHTML = `${ikona("chart", "sm")} Slično se prodavalo za <b>${rsd(c[0])} – ${rsd(c.at(-1))}</b> (${c.length} ${c.length % 10 >= 2 && c.length % 10 <= 4 && (c.length % 100 < 12 || c.length % 100 > 14) ? "prodaje" : "prodaja"}). <button type="button" class="link" data-predlog-cene="${med}">Uzmi ${rsd(med)}</button>`;
}
document.addEventListener("input", (e) => { if (e.target.closest("#addForm") && ["naslov", "kat"].includes(e.target.name)) savetCene(e.target.form); });
document.addEventListener("change", (e) => { if (e.target.closest("#addForm") && e.target.name === "kat") savetCene(e.target.form); });
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-predlog-cene]");
  if (!b) return;
  const f = b.closest("form"); f.cena.value = b.dataset.predlogCene; f.cena.dispatchEvent(new Event("input", { bubbles: true }));
});
