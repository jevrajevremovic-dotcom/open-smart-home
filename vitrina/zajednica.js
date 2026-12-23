// Zajednica: profili, moja kolekcija i procena, razmena, „Tražim“, istorija cena, događaji i tema.
// Funkcije koriste pomoćne iz app.js (esc, rsd, kartica…); pozivaju se tek kada je sve učitano.
"use strict";

const RUTE = {}; // ime rute → (delovi, params) => { html, naslov }

/* ---------- tekst i sličnost ---------- */
const reci = (s) => new Set(bezKvacica(String(s)).replace(/[^a-z0-9]+/g, " ").split(" ").filter((t) => t.length > 1 || /\d/.test(t)));
// Svaka reč iz pojma mora da postoji u naslovu (dozvoljen početak reči: „chariz“ → „charizard“)
const pogadja = (pojam, naslov) => { const n = [...reci(naslov)]; return [...reci(pojam)].every((p) => n.some((t) => t.startsWith(p))); };
function slicnost(a, b) {
  const A = reci(a), B = reci(b);
  const brA = [...A].filter((t) => /^\d+$/.test(t)), brB = [...B].filter((t) => /^\d+$/.test(t));
  if (brA.length && brB.length && brA.sort().join() !== brB.sort().join()) return 0; // „knjiga 1“ ≠ „br. 1–50“
  const zaj = [...A].filter((t) => B.has(t)).length;
  return zaj < 2 && Math.min(A.size, B.size) > 1 ? 0 : zaj / Math.min(A.size, B.size);
}
const medijana = (a) => { const s = [...a].sort((x, y) => x - y); const m = s.length >> 1; return s.length % 2 ? s[m] : Math.round((s[m - 1] + s[m]) / 2); };

/* ---------- profil prodavca ---------- */
function profilPodaci(ime) {
  const p = PRODAVCI[ime] || { ime, grad: "", proveren: false, ocena: null, prodato: 0 };
  const pr = PROFILI[ime] || { recenzije: [], polica: [] };
  if (ime === ja() && !SERVER) return { ...p, ime: "ti", grad: "", clanOd: null, opis: "Tvoj profil u demo verziji.", recenzije: [], polica: kolekcija() };
  return { ...p, ...pr };
}
const mesec = (ym) => { const [g, m] = String(ym).split("-").map(Number); return m ? `${MESECI_GEN[m - 1]} ${g}.` : String(ym); };
const zvezdice = (n) => `<span class="stars" aria-label="Ocena ${n} od 5">${[1, 2, 3, 4, 5].map((i) => `<span class="${i <= Math.round(n) ? "on" : ""}">${ikona("star")}</span>`).join("")}</span>`;

// Kontakt prodavca: ime i telefon (dugmad za poziv, Viber, WhatsApp) samo ako ih je prodavac izabrao da prikaže
const TELEFON_RE = /^\+?[0-9][0-9 /-]{5,19}$/;
const medjunarodni = (t) => { const c = String(t).replace(/[^0-9+]/g, "").replace(/^\+/, ""); return c.startsWith("381") ? c : c.startsWith("0") ? "381" + c.slice(1) : c; };
// „Obično odgovara za …“ (iz poruka poslednjih 90 dana; prikazuje se tek posle 3 razgovora)
function odgovaraHtml(ime) {
  const m = SERVER?.vremeOdgovora(ime);
  if (m == null) return "";
  const t = m < 60 ? "za manje od sat vremena" : m < 240 ? "za par sati" : m < 1440 ? "u toku dana" : m < 4320 ? "za dan-dva" : null;
  return t ? `<span class="odgovara">${ikona("message", "sm")}Obično odgovara ${t}</span>` : "";
}
function kontaktHtml(ime, mali = false) {
  if (!SERVER || !ime) return "";
  const k = SERVER.kontakt(ime);
  if (!k || (!k.ime && !k.imaTelefon)) return "";
  const broj = k.telefon ? medjunarodni(k.telefon) : "";
  return `<div class="kontakt ${mali ? "mali" : ""}">
    ${k.ime ? `<span class="kontakt-ime">${ikona("user", "sm")}${esc(k.ime)}</span>` : ""}
    ${k.telefon ? `<span class="kontakt-dugmad"><a class="btn btn-sm-o" href="tel:+${broj}">${ikona("phone", "sm")}${esc(k.telefon)}</a>
      <a class="btn btn-sm-o kontakt-viber" href="viber://chat?number=%2B${broj}">Viber</a>
      <a class="btn btn-sm-o kontakt-wa" href="https://wa.me/${broj}" target="_blank" rel="noopener">WhatsApp</a></span>`
      : k.imaTelefon ? `<a class="link small" href="/prijava?posle=${encodeURIComponent(trenutna())}">${ikona("lock", "sm")}Prijavi se da vidiš broj telefona</a>` : ""}
  </div>`;
}

RUTE.prodavac = ([ime]) => {
  ime = decodeURIComponent(ime || "");
  if (window.__recIme !== ime) { REC_SLIKE = []; window.__recIme = ime; } // fotografije iz nezavršene recenzije za drugog korisnika se ne prenose
  SERVER?.ucitajProfil(ime);
  const p = profilPodaci(ime);
  const oglasi = sviOglasi().filter((o) => o.prodavac === ime);
  // Ocene kao prodavac i kao kupac se računaju odvojeno
  const kaoProdavac = p.recenzije.filter((r) => (r.uloga || "prodavac") === "prodavac"), kaoKupac = p.recenzije.filter((r) => r.uloga === "kupac");
  const prosek = (l) => (l.length ? l.reduce((s, r) => s + r.ocena, 0) / l.length : null);
  const ocena = prosek(kaoProdavac) ?? p.ocena, ocenaKupca = prosek(kaoKupac) ?? PRODAVCI[ime]?.kupacOcena;
  const recTekst = (n) => `${n} ${n % 10 === 1 && n % 100 !== 11 ? "ocena" : [2, 3, 4].includes(n % 10) && ![12, 13, 14].includes(n % 100) ? "ocene" : "ocena"}`;
  const html = `<section class="profile-head">
      <button type="button" class="karta-prodavca" data-okreni aria-pressed="false" aria-label="Karta kolekcionara @${esc(ime)} – okreni">
        <span class="kp-lice"><span class="kp-vrh" style="--n:${ime.length + 1}"><span>@${esc(ime).replace(/_/g, "_<wbr>")}</span><span class="kp-ocena">★ ${ocena ? ocena.toFixed(1) : "bez ocena"}</span></span>
          ${PRODAVCI[ime]?.avatar ? `<span class="kp-slovo ima-sliku"><img src="${esc(PRODAVCI[ime].avatar)}" alt=""></span>` : `<span class="kp-slovo">${esc(ime[0].toUpperCase())}</span>`}
          <span class="kp-info">Prodato: <b>${p.prodato || 0}</b>${p.grad ? ` · ${esc(p.grad)}` : ""}<br>Aktivnih oglasa: <b>${oglasi.length}</b></span></span>
        <span class="kp-nalicje"><b>Geek<br>Srbija</b><small>${p.clanOd ? `Član od ${mesec(p.clanOd)}` : "Kolekcionar"}</small></span>
      </button>
      <div>
        <span class="eyebrow">Profil kolekcionara</span>
        <h1>@${esc(ime)}</h1>
        ${PRODAVCI[ime]?.odmor ? `<p class="rez-panel">${ikona("clock", "sm")}<span>Na odmoru do <b>${esc(kadDan(PRODAVCI[ime].odmor.do))}</b>${PRODAVCI[ime].odmor.poruka ? `: „${esc(PRODAVCI[ime].odmor.poruka)}”` : ""}. Oglasi su pauzirani do povratka.</span></p>` : ""}
        ${kontaktHtml(ime)}${odgovaraHtml(ime)}
        <p class="muted">${[proverenBedz(p, "Proveren prodavac"), p.grad && `${ikona("pin", "sm")} ${gradLink(p.grad)}`, p.clanOd && `Član od ${mesec(p.clanOd)}`].filter(Boolean).join(" · ")}</p>
        ${bedzeviHtml(ime, true)}
        ${p.paketPopust ? `<p class="deal" style="margin-top:8px">${ikona("tag", "sm")}<b>${p.paketPopust.od}+ stvari = −${p.paketPopust.pct}%</b> <span class="muted small">Dodaj oglase u paket i pošalji jednu ponudu.</span></p>` : ""}
        ${p.opis ? `<p style="margin-top:8px;max-width:620px">${esc(p.opis)}</p>` : ""}
        ${PRODAVCI[ime] && !blokiran(ime) ? `<div class="row" style="margin-top:10px;gap:8px">${dugmePrati(ime)}${dugmePisi(ime)}</div>` : ""}
        ${ime !== ja() && PRODAVCI[ime] ? `<div class="report-row" style="margin-top:6px">${dugmeBlokiraj(ime, "report-btn")}${dugmePrijavi({ reported_user_id: PRODAVCI[ime].id }, "Prijavi korisnika")}</div>` : ""}
      </div>
      <div class="profile-stats">
        <a class="stat-ocena" href="#recenzije" data-rec-tab="prodavac"><b class="num">${ikona("star")}${ocena ? ocena.toFixed(1) : "–"}</b><span>kao prodavac${kaoProdavac.length ? ` · ${recTekst(kaoProdavac.length)}` : ""}</span></a>
        <a class="stat-ocena" href="#recenzije" data-rec-tab="kupac"><b class="num">${ikona("star")}${ocenaKupca ? ocenaKupca.toFixed(1) : "–"}</b><span>kao kupac${kaoKupac.length ? ` · ${recTekst(kaoKupac.length)}` : ""}</span></a>
        <div><b class="num">${p.prodato || 0}</b><span>prodatih</span></div>
        <div><b class="num">${p.kupljeno || 0}</b><span>kupljenih</span></div>
        <div><b class="num">${oglasi.length}</b><span>aktivnih oglasa</span></div>
        <div><b class="num">${(p.pratilaca ?? 0) + (!SERVER && pratim().includes(ime) ? 1 : 0)}</b><span>pratilaca</span></div>
      </div>
    </section>
    ${dolazakProdavcaHtml(ime)}
    ${serijeNaProfilu(ime)}
    <section class="section"><div class="section-head"><div><span class="eyebrow">Na prodaju</span><h2>Oglasi</h2></div></div>
      ${oglasi.length ? mreža(oglasi) : prazno("tag", "Trenutno nema aktivnih oglasa.", "/oglasi", "Pregledaj sve oglase")}</section>
    <section class="section"><div class="section-head"><div><span class="eyebrow">${ikona("shelf", "sm")} Nije na prodaju</span><h2>Polica</h2></div>
      ${ime === ja() ? `<a href="/kolekcija">Uredi kolekciju ${ikona("arrow", "sm")}</a>` : ""}</div>
      ${p.polica.length ? `<div class="daska" role="list">${p.polica.map(policaKnjiga).join("")}</div>`
        : ime === ja() ? prazno("shelf", "Dodaj predmete iz kolekcije, i one koji nisu na prodaju.", "/kolekcija", "Dodaj na policu") : `<p class="muted">Polica je prazna.</p>`}</section>
    ${SERVER?.korisnik && ime !== ja() && PRODAVCI[ime] ? `<section class="section"><details class="panel" id="oceni" ${location.hash === "#oceni" ? "open" : ""}><summary class="link">${ikona("star", "sm")} Oceni @${esc(ime)}</summary>
      <form id="recenzijaForm" data-prodavac="${esc(ime)}" style="margin-top:12px" hidden>
        ${poljaOcene()}
        <button class="btn btn-primary" type="submit" style="margin-top:12px">Pošalji recenziju</button></form>
      <p class="muted small" id="recNema" style="margin-top:12px">Proveravam tvoje kupovine…</p></details></section>` : ""}
    <section class="section" id="recenzije"><div class="section-head"><div><span class="eyebrow">Posle kupovine i prodaje</span><h2>Recenzije</h2></div></div>
      <div class="rec-tabovi" role="tablist" aria-label="Recenzije">
        <button type="button" role="tab" class="chip on" data-rec-tab="prodavac" aria-selected="true">Kao prodavac <span class="muted">${kaoProdavac.length}</span></button>
        <button type="button" role="tab" class="chip" data-rec-tab="kupac" aria-selected="false">Kao kupac <span class="muted">${kaoKupac.length}</span></button>
        ${p.recenzije.some((r) => r.slike?.length) ? `<label class="chip rec-samo-foto"><input type="checkbox" class="sr" data-rec-samo-foto>${ikona("camera", "sm")}Samo sa fotografijama <span class="muted">${p.recenzije.filter((r) => r.slike?.length).length}</span></label>` : ""}</div>
      ${[["prodavac", kaoProdavac, "Još nema ocena kao prodavac."], ["kupac", kaoKupac, "Još nema ocena kao kupac."]].map(([u, lista, prazna]) => `<div class="rec-lista" data-rec-lista="${u}" ${u === "kupac" ? "hidden" : ""}>
        ${lista.length ? `<ul class="reviews">${lista.map(recenzijaHtml).join("")}</ul>` : `<p class="muted">${prazna}</p>`}</div>`).join("")}</section>`;
  return { html, naslov: `@${ime}`, posle: () => {
    crtajSlikeRecenzije();
    const kupovina = new URLSearchParams(location.search).get("kupovina");
    if (location.hash === "#oceni" || kupovina) { const d = document.getElementById("oceni"); if (d) { d.open = true; d.scrollIntoView({ block: "center" }); } }
    // Kupovine od ovog prodavca koje još nisu ocenjene
    if (SERVER?.korisnik && ime !== ja() && PRODAVCI[ime]) SERVER.rpc("kupovine_za_ocenu", { p_korisnik: PRODAVCI[ime].id }).then((lista) => {
      const f = document.getElementById("recenzijaForm"), nema = document.getElementById("recNema");
      if (!f) return;
      if (!lista?.length) { nema.textContent = NEMA_KUPOVINE; return; }
      document.getElementById("recKupovina").innerHTML = opcijeKupovina(lista, kupovina);
      crtajOznakeOcene(); f.hidden = false; nema.hidden = true;
    }).catch(() => { const n = document.getElementById("recNema"); if (n) n.textContent = "Kupovine trenutno ne mogu da se učitaju."; });
  } };
};

// Profil: predmet stoji na drvenoj polici (visina i nagib se menjaju da izgleda prirodno)
function policaKnjiga(s, i) {
  const k = kat(s.kat), visine = [168, 196, 150, 184, 160, 204], nagibi = [-2, 1.5, 0, -1, 2.5, -.5];
  return `<div class="knjiga" role="listitem" style="--b:${k.boja};--h:${visine[i % 6]}px;--r:${nagibi[i % 6]}deg" title="${esc(s.naziv)} · ${esc(s.stanje)}">
    ${s.slika ? `<img src="${s.slika}" alt="" loading="lazy" decoding="async">` : ikona(k.ikona)}<span>${esc(s.naziv)}</span></div>`;
}
function policaStavka(s) {
  const k = kat(s.kat);
  return `<div class="shelf-item"><span class="thumb" style="background:${k.boja}">${s.slika ? `<img src="${s.slika}" alt="" loading="lazy" decoding="async">` : ikona(k.ikona)}</span>
    <span><b>${esc(s.naziv)}</b><span class="small muted">${esc(k.naziv)} · ${esc(s.stanje)}</span></span></div>`;
}

/* ---------- moja kolekcija i procena vrednosti ---------- */
const kolekcija = () => store.get("kolekcija", []);
const PRIMERI_KOLEKCIJE = [
  { naziv: "Funko Pop! The Witcher Geralt", kat: "figure", stanje: "Mint", nabavna: 2000 },
  { naziv: "Zagor knjiga 1", kat: "stripovi", stanje: "Korišćeno", nabavna: 900 },
  { naziv: "Azul Summer Pavilion", kat: "drustvene", stanje: "Korišćeno", nabavna: 3500 },
  { naziv: "Pokémon Charizard Base Set", kat: "kartice", stanje: "Korišćeno", nabavna: 15000 },
];

// Procena: medijana sličnih polovnih oglasa; ako ih nema, cena novog u prodavnicama umanjena prema stanju.
const UMANJENJE = { "Novo neotvoreno": 1, Mint: 0.85, "Korišćeno": 0.65, "Oštećeno": 0.4 };
function proceni(s) {
  const polovni = sviOglasi().filter((o) => o.kat === s.kat && o.prodavac !== ja() && !o.paket && slicnost(s.naziv, o.naslov) >= 0.75);
  const novi = imaCene() ? PROIZVODI.filter((p) => p.kat === s.kat && slicnost(s.naziv, p.naziv) >= 0.75) : [];
  if (polovni.length) return { vrednost: medijana(polovni.map(trenutnaCena)), osnov: `${polovni.length} ${polovni.length === 1 ? "sličan oglas" : "slična oglasa"}`, oglasi: polovni };
  if (novi.length) {
    const nova = najnizaPonuda(novi[0]).cena;
    return { vrednost: Math.round(nova * (UMANJENJE[s.stanje] ?? 0.6) / 10) * 10, osnov: `cena novog ${rsd(nova)}, umanjeno za stanje`, proizvod: novi[0] };
  }
  return null;
}

RUTE.kolekcija = () => {
  const k = kolekcija();
  const procene = k.map((s) => ({ s, p: proceni(s) }));
  const ukupno = procene.reduce((z, x) => z + (x.p?.vrednost || 0), 0);
  const ulozeno = k.reduce((z, s) => z + (+s.nabavna || 0), 0);
  const procenjeno = procene.filter((x) => x.p).length;
  const html = `<section class="section">
    <div class="cene-head"><div><span class="eyebrow">${ikona("shelf", "sm")} Moja kolekcija</span><h1>Moja polica</h1>
      <p class="muted">Predmeti koje imaš. Vidi koliko vrede, ponudi ih u razmeni ili ih stavi na prodaju jednim klikom.</p></div>
      <a class="btn" href="/prodavac/${encodeURIComponent(ja())}">${ikona("user")}Moj javni profil</a></div>
    ${k.length ? `<div class="stat-row">
        <div class="stat"><span>Procenjena vrednost</span><b class="num">${rsd(ukupno)}</b><small class="muted">${procenjeno} od ${k.length} predmeta ima procenu</small></div>
        <div class="stat"><span>Uloženo</span><b class="num">${ulozeno ? rsd(ulozeno) : "–"}</b><small class="muted">po nabavnim cenama koje si upisao</small></div>
        <div class="stat"><span>Razlika</span><b class="num ${ukupno - ulozeno >= 0 ? "up" : "down"}">${ulozeno ? (ukupno - ulozeno >= 0 ? "+" : "−") + rsd(Math.abs(ukupno - ulozeno)) : "–"}</b><small class="muted">samo za procenjene predmete</small></div>
      </div>` : ""}
    ${uvozIzvozHtml()}
    <p class="small muted" id="slikeStatus" aria-live="polite"></p>
    <form class="form-card add-shelf" id="kolekcijaForm">
      <label class="field"><span>Naziv predmeta</span><input name="naziv" required maxlength="90" placeholder="Funko Pop! Darth Vader #01"></label>
      <label class="field"><span>Kategorija</span><select name="kat">${KATEGORIJE.map((x) => `<option value="${x.id}">${x.naziv}</option>`).join("")}</select></label>
      <label class="field"><span>Stanje</span><select name="stanje">${STANJA.map((x) => `<option>${x}</option>`).join("")}</select></label>
      <label class="field"><span>Nabavna cena (RSD)</span><input name="nabavna" type="number" min="0" step="100" inputmode="numeric" placeholder="nije obavezno"></label>
      <button class="btn btn-primary" type="submit">${ikona("plus")}Dodaj na policu</button>
    </form>
    ${k.length ? `<ul class="collection">${procene.map(({ s, p }) => {
      const x = kat(s.kat);
      return `<li class="shelf-item big">
        <button type="button" class="thumb thumb-slika" style="background:${x.boja}" data-kol-slika="${s.id}" aria-label="Slika za ${esc(s.naziv)}">${slikaPredmetaHtml(s, x)}</button>
        <span class="ci-main"><b>${esc(s.naziv)}</b><span class="small muted">${esc(x.naziv)} · ${esc(s.stanje)}${s.nabavna ? ` · nabavljeno za ${rsd(s.nabavna)}` : ""}${tudjaSlika(s) ? ` · slika: ${esc(s.izvorSlike)}` : ""}</span></span>
        <span class="ci-value">${p ? `<b class="num">≈ ${rsd(p.vrednost)}</b><span class="small muted">${esc(p.osnov)}</span>` : `<span class="small muted">Nema dovoljno podataka za procenu</span>`}</span>
        <span class="ci-actions">
          <button type="button" class="btn btn-sm-o" data-kol-slika="${s.id}" aria-label="Promeni sliku za ${esc(s.naziv)}">${ikona("camera", "sm")}Slika</button>
          <a class="btn btn-sm-o" href="/dodaj?iz=${s.id}">${ikona("tag", "sm")}Prodaj</a>
          <button type="button" class="btn btn-sm-o" data-kol-del="${s.id}" aria-label="Ukloni ${esc(s.naziv)} sa police">${ikona("trash", "sm")}</button>
        </span></li>`;
    }).join("")}</ul>`
      : `<div class="empty kadar"><p class="oblacic" aria-hidden="true">Polica je prazna. Pokaži šta imaš!</p><div class="ei">${ikona("shelf", "lg")}</div><p>Polica je prazna. Dodaj predmete iz svoje kolekcije ili učitaj primere.</p><button class="btn" type="button" data-kol-primeri>Učitaj primere</button></div>`}
    <p class="muted small" style="margin-top:16px">Procena je okvirna: medijana sličnih oglasa na Geek Srbiji, a ako ih nema, cena novog proizvoda u prodavnicama umanjena prema stanju.</p>
  </section>`;
  return { html, naslov: "Moja kolekcija", posle: () => dopuniSlikePolice() };
};

document.addEventListener("submit", (e) => {
  if (e.target.id !== "kolekcijaForm") return;
  e.preventDefault();
  const d = Object.fromEntries(new FormData(e.target));
  store.set("kolekcija", [...kolekcija(), { id: "k" + Date.now(), naziv: d.naziv.trim(), kat: d.kat, stanje: d.stanje, nabavna: d.nabavna ? +d.nabavna : null }]);
  toast("Dodato na policu", "shelf");
  ruta();
});
document.addEventListener("click", (e) => {
  const del = e.target.closest("[data-kol-del]");
  if (del) { store.set("kolekcija", kolekcija().filter((s) => s.id !== del.dataset.kolDel)); toast("Uklonjeno sa police", "trash"); return ruta(); }
  if (e.target.closest("[data-kol-primeri]")) { store.set("kolekcija", PRIMERI_KOLEKCIJE.map((s, i) => ({ ...s, id: "k" + (Date.now() + i) }))); ruta(); }
});

/* ---------- razmena sa izborom iz kolekcije ---------- */
function ponudiRazmenu(oglasId) {
  const o = nadjiOglas(oglasId);
  const moje = [
    ...kolekcija().map((s) => ({ id: s.id, naziv: s.naziv, opis: `${kat(s.kat).naziv} · ${s.stanje}`, vrednost: proceni(s)?.vrednost, slika: s.slika, boja: kat(s.kat).boja, ik: kat(s.kat).ikona })),
    ...mojiOglasi().map((m) => ({ id: m.id, naziv: m.naslov, opis: "tvoj oglas", vrednost: trenutnaCena(m), slika: m.mala || m.slike?.[0], boja: kat(m.kat).boja, ik: kat(m.kat).ikona })),
  ];
  prikaziModal(`<form class="modal-box wide" id="razmenaForm" data-oglas="${esc(String(o.id))}" role="dialog" aria-modal="true" aria-labelledby="rzTitle">
    <h3 id="rzTitle">Ponudi razmenu</h3>
    <div class="razmena-vaga" aria-hidden="true">
      <div class="rv-strana"><div class="rv-kup" id="rvMoje"><span class="rv-prazno">?</span></div><b>Ti nudiš</b></div>
      <span class="rv-znak">⇄</span>
      <div class="rv-strana"><div class="rv-kup">${razmenaSlicica({ slika: o.mala || o.slike?.[0], boja: kat(o.kat).boja, ik: kat(o.kat).ikona })}</div><b>${esc(o.naslov)}</b><span class="small muted">${rsd(trenutnaCena(o))}</span></div>
    </div>
    ${moje.length ? `<fieldset class="trade-list"><legend class="small muted">Izaberi šta nudiš</legend>
      ${moje.map((m) => `<label class="trade-item"><input type="checkbox" name="predmet" value="${esc(m.id)}" data-v="${m.vrednost || 0}">${razmenaSlicica(m)}
        <span><b>${esc(m.naziv)}</b><span class="small muted">${esc(m.opis)}</span></span>
        <span class="num small">${m.vrednost ? "≈ " + rsd(m.vrednost) : ""}</span></label>`).join("")}</fieldset>`
      : `<p class="trade-empty">Na polici još nemaš predmete. <a class="link" href="/kolekcija" data-close>Dodaj ih u kolekciju</a> da bi ih nudio jednim klikom, ili opiši ponudu ispod.</p>`}
    <label class="field"><span>Doplata (RSD)</span><input type="number" name="doplata" min="0" step="100" value="0" inputmode="numeric"></label>
    <p class="trade-sum small" id="tradeSum" aria-live="polite"></p>
    <label class="field"><span>Poruka</span><textarea name="poruka" rows="3" placeholder="Može li razmena? Sve je u odličnom stanju."></textarea></label>
    <div class="row" style="margin-top:16px"><button type="button" class="btn btn-ghost" data-close>Otkaži</button><button class="btn btn-primary" type="submit">${ikona("swap")}Pošalji ponudu</button></div>
  </form>`);
  osveziZbirRazmene();
}
const razmenaSlicica = (m) => `<span class="rv-slika" style="background:${m.boja}">${m.slika ? `<img src="${m.slika}" alt="" loading="lazy">` : ikona(m.ik)}</span>`;
function osveziZbirRazmene() {
  const f = document.getElementById("razmenaForm");
  if (!f) return;
  const izabrano = [...f.querySelectorAll("input[name=predmet]:checked")].map((c) => c.closest(".trade-item").querySelector(".rv-slika")?.outerHTML || "");
  const dop = +f.doplata.value || 0, kup = document.getElementById("rvMoje");
  if (kup) kup.innerHTML = (izabrano.slice(0, 3).join("") || `<span class="rv-prazno">${dop ? "RSD" : "?"}</span>`) + (dop ? `<span class="rv-doplata">+ ${rsd(dop)}</span>` : "");
  const o = nadjiOglas(f.dataset.oglas);
  const zbir = [...f.querySelectorAll("input[name=predmet]:checked")].reduce((z, c) => z + +c.dataset.v, 0) + (+f.doplata.value || 0);
  const razlika = zbir - trenutnaCena(o);
  document.getElementById("tradeSum").innerHTML = zbir
    ? `Tvoja ponuda vredi oko <b>${rsd(zbir)}</b> · ${razlika >= 0 ? `<span class="up">${rsd(razlika)} iznad cene</span>` : `<span class="down">${rsd(-razlika)} ispod cene</span>`}`
    : "Izaberi predmete ili upiši doplatu.";
}
document.addEventListener("input", (e) => { if (e.target.closest("#razmenaForm")) osveziZbirRazmene(); });
document.addEventListener("submit", (e) => {
  if (e.target.id !== "razmenaForm") return;
  e.preventDefault();
  const f = e.target, n = f.querySelectorAll("input[name=predmet]:checked").length, dop = +f.doplata.value || 0;
  if (!n && !dop && !f.poruka.value.trim()) { document.getElementById("tradeSum").textContent = "Izaberi bar jedan predmet, doplatu ili napiši poruku."; return; }
  if (SERVER) {
    const izabrano = [...f.querySelectorAll("input[name=predmet]:checked")].map((c) => c.closest("label").querySelector("b").textContent);
    const tekst = [izabrano.length ? `Nudim: ${izabrano.join(", ")}` : "", dop ? `Doplata: ${rsd(dop)}` : "", f.poruka.value.trim()].filter(Boolean).join("\n");
    SERVER.posaljiPoruku(f.dataset.oglas, tekst, "trade", { predmeti: izabrano, doplata: dop })
      .then((conv) => { zatvoriModal(); toast("Ponuda za razmenu je poslata", "swap"); idiNa("/poruke/" + conv); })
      .catch((err) => toast(porukaGreske(err), "close"));
    return;
  }
  zatvoriModal();
  toast(`Ponuda poslata: ${n ? `${n} ${n === 1 ? "predmet" : "predmeta"}` : ""}${n && dop ? " + " : ""}${dop ? rsd(dop) : ""}${!n && !dop ? "poruka" : ""}`, "swap");
});

/* ---------- Tražim (obaveštenja) ---------- */
const potrage = () => store.get("potrage", []);
function pogociPotrage(t) {
  const oglasi = sviOglasi().filter((o) => (!t.kat || o.kat === t.kat) && pogadja(t.pojam, o.naslov) && (!t.maxCena || trenutnaCena(o) <= t.maxCena));
  const proizvodi = t.prodavnice && imaCene() ? PROIZVODI.filter((p) => (!t.kat || p.kat === t.kat) && pogadja(t.pojam, p.naziv) && (!t.maxCena || najnizaPonuda(p).cena <= t.maxCena)) : [];
  return { oglasi, proizvodi, kljucevi: [...oglasi.map((o) => "o:" + o.id), ...proizvodi.map((p) => `p:${p.id}:${najnizaPonuda(p).cena}`)] };
}
function brojNovih() {
  return potrage().reduce((z, t) => z + pogociPotrage(t).kljucevi.filter((k) => !t.vidjeno.includes(k)).length, 0);
}
function osveziObavestenja() {
  const n = brojNovih() + (SERVER?.obavNeprocitano || 0), c = document.getElementById("alertCount");
  c.closest("a").href = SERVER?.korisnik ? "/obavestenja" : "/trazim";
  c.textContent = n; c.dataset.n = n;
  c.closest("a").setAttribute("aria-label", n ? `Obaveštenja – ${n} ${n === 1 ? "novo" : "nova"}` : "Obaveštenja");
}

RUTE.trazim = (_, params) => {
  const pp = { pojam: params?.get("pojam") || "", kat: novaKategorija(params?.get("kat") || ""), max: params?.get("maxCena") || "" }; // iz prazne pretrage
  const lista = potrage();
  const html = `<section class="section">
    <div class="cene-head"><div><span class="eyebrow">${ikona("bell", "sm")} Obaveštenja</span><h1>Tražim</h1>
      <p class="muted">Upiši šta tražiš i do koje cene. Javićemo ti kada se pojavi oglas ili cena u prodavnici padne ispod granice.</p></div></div>
    <form class="form-card add-shelf" id="potragaForm">
      <label class="field"><span>Šta tražiš</span><input name="pojam" required maxlength="60" value="${esc(pp.pojam)}" placeholder="Charizard, Zagor, LEGO Ideas…"></label>
      <label class="field"><span>Kategorija</span><select name="kat"><option value="">Sve</option>${KATEGORIJE.map((x) => `<option value="${x.id}" ${pp.kat === x.id ? "selected" : ""}>${x.naziv}</option>`).join("")}</select></label>
      <label class="field"><span>Najviše (RSD)</span><input name="maxCena" type="number" min="0" step="1" value="${esc(pp.max)}" inputmode="numeric" placeholder="bez granice"></label>
      ${CENE_UKLJUCENE ? `<label class="field check-inline"><input type="checkbox" name="prodavnice" checked> Uključi i prodavnice</label>` : ""}
      <label class="field check-inline"><input type="checkbox" name="javno"> Prikaži u „Šta drugi traže“</label>
      <button class="btn btn-primary" type="submit">${ikona("bell")}Sačuvaj potragu</button>
    </form>
    ${lista.length ? lista.map((t) => {
      const g = pogociPotrage(t), novih = g.kljucevi.filter((k) => !t.vidjeno.includes(k)).length;
      return `<article class="search-block">
        <header><div><h2>„${esc(t.pojam)}”${novih ? ` <span class="badge b-best">${novih} novo</span>` : ""}</h2>
          <span class="muted small">${t.kat ? kat(t.kat).naziv : "Sve kategorije"}${t.maxCena ? ` · do ${rsd(t.maxCena)}` : ""}${t.prodavnice ? " · oglasi i prodavnice" : " · samo oglasi"}</span></div>
          <button class="btn btn-ghost" type="button" data-potraga-del="${t.id}" aria-label="Obriši potragu ${esc(t.pojam)}">${ikona("trash", "sm")}</button></header>
        ${g.oglasi.length || g.proizvodi.length ? `<div class="grid">${[...g.oglasi.slice(0, 4).map(kartica), ...g.proizvodi.slice(0, 4).map(proizvodKartica)].join("")}</div>`
          : `<p class="muted">Trenutno nema poklapanja. Obavestićemo te čim se pojavi.</p>`}
      </article>`;
    }).join("") : ""}
  </section>
  <section class="section"><div class="section-head"><div><span class="eyebrow">Potražnja</span><h2>Šta drugi traže</h2></div></div>
    <p class="muted" style="margin:-8px 0 18px">Imaš nešto od ovoga? Objavi oglas i kupac je već tu.</p>
    <ul class="wanted">${TRAZENO_DEMO.filter((t) => !t.moja).map((t) => `<li class="wish-item">
      <span class="thumb" style="background:${kat(t.kat).boja}">${ikona(kat(t.kat).ikona)}</span>
      <span style="flex:1;min-width:0"><b>${esc(t.pojam)}</b><span class="small muted">@${esc(t.ko)}${t.grad ? ` · ${esc(t.grad)}` : ""}${t.maxCena ? ` · do ${rsd(t.maxCena)}` : ""} · ${pre(t.dana)}</span></span>
      <a class="btn btn-sm-o" href="/dodaj?naslov=${encodeURIComponent(t.pojam)}&kat=${t.kat}">Imam ovo</a></li>`).join("")}</ul>
  </section>`;
  return { html, naslov: "Tražim", posle: oznaciVidjeno };
};
function oznaciVidjeno() {
  store.set("potrage", potrage().map((t) => ({ ...t, vidjeno: pogociPotrage(t).kljucevi })));
  osveziObavestenja();
}

document.addEventListener("submit", (e) => {
  if (e.target.id !== "potragaForm") return;
  e.preventDefault();
  const d = Object.fromEntries(new FormData(e.target));
  if (SERVER && !SERVER.korisnik) { // potraga čeka u adresi dok se gost ne prijavi
    history.replaceState(null, "", "/trazim?" + new URLSearchParams({ pojam: d.pojam.trim(), kat: d.kat || "", maxCena: d.maxCena || "" }));
    return traziPrijavu();
  }
  const t = { id: "t" + Date.now(), pojam: d.pojam.trim(), kat: d.kat, maxCena: d.maxCena ? +d.maxCena : null, prodavnice: !!d.prodavnice, javno: !!d.javno, vidjeno: [] };
  t.vidjeno = pogociPotrage(t).kljucevi; // obaveštavamo samo o onome što se pojavi posle ovoga
  const n = t.vidjeno.length;
  store.set("potrage", [t, ...potrage()]);
  toast(n ? `Potraga sačuvana, ${n} trenutno odgovara` : "Potraga sačuvana. Javićemo kad se pojavi.", "bell");
  idiNa("/trazim", { zameni: true });
});
document.addEventListener("click", (e) => {
  const d = e.target.closest("[data-potraga-del]");
  if (d) { store.set("potrage", potrage().filter((t) => t.id !== d.dataset.potragaDel)); ruta(); }
});

// Posle objave oglasa: ko ga traži?
function koTrazi(o) {
  const drugi = TRAZENO_DEMO.filter((t) => !t.moja && (!t.kat || t.kat === o.kat) && pogadja(t.pojam, o.naslov) && (!t.maxCena || trenutnaCena(o) <= t.maxCena));
  return drugi.length;
}

/* ---------- istorija cena ---------- */
function istorijaHtml(p) {
  const tacke = typeof CENE_ISTORIJA !== "undefined" ? CENE_ISTORIJA[p.id] : null;
  if (!tacke || tacke.length < 2) return "";
  const W = 640, H = 220, L = 64, R = 16, T = 16, B = 30;
  const cene = tacke.map((t) => t[1]);
  let lo = Math.min(...cene), hi = Math.max(...cene);
  const pad = Math.max((hi - lo) * 0.15, hi * 0.02); lo -= pad; hi += pad;
  const x = (i) => L + (i / (tacke.length - 1)) * (W - L - R);
  const y = (v) => T + (1 - (v - lo) / (hi - lo)) * (H - T - B);
  const put = tacke.map((t, i) => `${i ? "L" : "M"}${x(i).toFixed(1)},${y(t[1]).toFixed(1)}`).join("");
  const minV = Math.min(...cene), minI = cene.indexOf(minV), sada = cene.at(-1);
  const najnizaSada = sada <= minV;
  const datumKratko = (d) => new Date(d).toLocaleDateString("sr-Latn-RS", { day: "numeric", month: "short" });
  const ose = [0, 0.5, 1].map((k) => lo + k * (hi - lo));
  return `<section class="section" style="padding-top:8px">
    <div class="section-head"><div><span class="eyebrow">${ikona("chart", "sm")} Poslednjih ${tacke.length} dana</span><h2>Istorija najniže cene</h2></div>
      ${najnizaSada ? `<span class="badge b-best">Sada je najniža cena u ${tacke.length} dana</span>` : `<span class="muted small">Najniža bila ${rsd(minV)} (${datumKratko(tacke[minI][0])})</span>`}</div>
    <div class="chart-card">
      <svg class="price-chart" viewBox="0 0 ${W} ${H}" role="img" aria-labelledby="chTitle chDesc" data-tacke='${JSON.stringify(tacke)}' data-l="${L}" data-r="${R}" data-w="${W}">
        <title id="chTitle">Istorija najniže cene: ${esc(p.naziv)}</title>
        <desc id="chDesc">Od ${rsd(cene[0])} do ${rsd(sada)}. Najniža ${rsd(minV)}, najviša ${rsd(Math.max(...cene))}.</desc>
        ${ose.map((v) => `<line class="grid-l" x1="${L}" x2="${W - R}" y1="${y(v)}" y2="${y(v)}"/><text class="ax" x="${L - 8}" y="${y(v) + 4}" text-anchor="end">${Math.round(v).toLocaleString("sr-RS").replace(/,/g, ".")}</text>`).join("")}
        <text class="ax" x="${L}" y="${H - 8}">${datumKratko(tacke[0][0])}</text>
        <text class="ax" x="${W - R}" y="${H - 8}" text-anchor="end">${datumKratko(tacke.at(-1)[0])}</text>
        <path class="area" d="${put}L${x(tacke.length - 1)},${H - B}L${L},${H - B}Z"/>
        <path class="line" d="${put}"/>
        <circle class="min-dot" cx="${x(minI)}" cy="${y(minV)}" r="5"/>
        <circle class="now-dot" cx="${x(tacke.length - 1)}" cy="${y(sada)}" r="5"/>
        <line class="cross" x1="0" x2="0" y1="${T}" y2="${H - B}" visibility="hidden"/>
        <circle class="hover-dot" r="5" visibility="hidden"/>
        <rect class="hit" x="${L}" y="${T}" width="${W - L - R}" height="${H - T - B}"/>
      </svg>
      <div class="chart-tip" hidden></div>
      <details class="small"><summary>Prikaži kao tabelu</summary>
        <table class="spec"><thead><tr><th>Datum</th><th>Najniža cena</th></tr></thead><tbody>
        ${tacke.filter((_, i) => i % 7 === 0 || i === tacke.length - 1).map((t) => `<tr><td>${new Date(t[0]).toLocaleDateString("sr-Latn-RS")}</td><td class="num">${rsd(t[1])}</td></tr>`).join("")}
        </tbody></table></details>
    </div></section>`;
}
// Tooltip sa vertikalnom linijom
document.addEventListener("pointermove", (e) => {
  const hit = e.target.closest?.(".price-chart .hit");
  const svg = document.querySelector(".price-chart");
  if (!svg) return;
  const tip = svg.parentElement.querySelector(".chart-tip"), cross = svg.querySelector(".cross"), dot = svg.querySelector(".hover-dot");
  if (!hit) { tip.hidden = true; cross.setAttribute("visibility", "hidden"); dot.setAttribute("visibility", "hidden"); return; }
  const tacke = JSON.parse(svg.dataset.tacke), L = +svg.dataset.l, R = +svg.dataset.r, W = +svg.dataset.w;
  const pt = svg.createSVGPoint(); pt.x = e.clientX; pt.y = e.clientY;
  const p = pt.matrixTransform(svg.getScreenCTM().inverse());
  const i = Math.max(0, Math.min(tacke.length - 1, Math.round(((p.x - L) / (W - L - R)) * (tacke.length - 1))));
  const cx = L + (i / (tacke.length - 1)) * (W - L - R);
  const yPix = (() => { const d = svg.querySelector(".line").getAttribute("d").split(/[ML]/).filter(Boolean)[i].split(","); return +d[1]; })();
  cross.setAttribute("x1", cx); cross.setAttribute("x2", cx); cross.setAttribute("visibility", "visible");
  dot.setAttribute("cx", cx); dot.setAttribute("cy", yPix); dot.setAttribute("visibility", "visible");
  tip.innerHTML = `<b class="num">${rsd(tacke[i][1])}</b><span>${new Date(tacke[i][0]).toLocaleDateString("sr-Latn-RS", { day: "numeric", month: "long" })}</span>`;
  tip.hidden = false;
  const box = svg.getBoundingClientRect(), par = svg.parentElement.getBoundingClientRect();
  const left = box.left - par.left + (cx / W) * box.width;
  tip.style.left = Math.min(Math.max(left, 70), par.width - 70) + "px";
});

/* ---------- događaji: vidi dogadjaji.js ---------- */

/* ---------- sekcije za početnu ---------- */
function pocetnaZajednica() {
  const ev = sledeciDogadjaji().slice(0, 3);
  return `<section class="section">
    <div class="section-head"><div><span class="eyebrow">Potražnja</span><h2>Šta kolekcionari traže</h2></div><a href="/trazim">Objavi šta tražiš ${ikona("arrow", "sm")}</a></div>
    <p class="muted" style="margin:-8px 0 16px;max-width:680px">Javne potrage iz „Tražim“. Imaš nešto od ovoga? Klikni i objavi oglas: ko traži dobija obaveštenje čim oglas izađe.</p>
    ${TRAZENO_DEMO.length ? `<div class="trazi-kartice">${TRAZENO_DEMO.slice(0, 8).map((t) => { const k = kat(t.kat); return `<a class="trazi-kartica ${t.moja ? "moja" : ""}" href="${t.moja ? "/trazim" : `/dodaj?naslov=${encodeURIComponent(t.pojam)}&kat=${t.kat || ""}`}">
      <span class="tk-ik" style="background:${k.boja}">${ikona(k.ikona)}</span>
      <span class="tk-tekst"><b>${esc(t.pojam)}</b><span class="tk-meta"><span class="tk-kat">${esc(k.naziv.split(/[:(]/)[0].trim())}${t.maxCena ? " · " : ""}</span>${t.maxCena ? `do <span class="num">${rsd(t.maxCena)}</span>` : ""}</span>
        <span class="tk-radnja">${t.moja ? `${ikona("bell", "sm")}Tvoja potraga` : `<span class="tk-dugo">Imaš ovo?&nbsp;</span>Objavi oglas ${ikona("arrow", "sm")}`}</span></span></a>`; }).join("")}</div>`
      : `<p class="muted">Još niko nije javno objavio šta traži. <a class="link" href="/trazim">Budi prvi</a>.</p>`}
  </section>
  ${ev.length ? `<section class="section"><div class="section-head"><div><span class="eyebrow">${ikona("calendar", "sm")} Uskoro</span><h2>Sledeći događaji</h2></div><a href="/dogadjaji">Svi događaji ${ikona("arrow", "sm")}</a></div>
    <div class="events">${ev.map(dogadjajKartica).join("")}</div></section>` : ""}`;
}

/* ---------- recenzije u oba smera: oznake i kartice ---------- */
const OZNAKE_OCENE = {
  prodavac: [["brzo_poslato", "Brzo poslato", 1], ["kao_u_opisu", "Kao u opisu", 1], ["dobro_upakovano", "Dobro upakovano", 1], ["ljubazan", "Ljubazan", 1], ["kasnio", "Kasnio sa slanjem", 0], ["ne_odgovara_opisu", "Ne odgovara opisu", 0]],
  kupac: [["platio_odmah", "Platio odmah", 1], ["lako_dogovaranje", "Lako dogovaranje", 1], ["ispostovao_dogovor", "Ispoštovao dogovor", 1], ["ljubazan", "Ljubazan", 1], ["odustao", "Odustao od dogovora", 0], ["nije_se_javio", "Nije se javio", 0]],
};
const nazivOznake = (u, id) => (OZNAKE_OCENE[u] || []).find((x) => x[0] === id);
function recenzijaHtml(r) {
  const u = r.uloga || "prodavac";
  return `<li class="review ${r.slike?.length ? "sa-slikom" : ""}"><div class="review-top"><b>@${esc(r.ko)}</b>${zvezdice(r.ocena)}<span class="muted small">${pre(r.dana)}</span></div>
    ${r.potvrdjena || r.slike?.length ? `<p class="rec-dokaz">${r.potvrdjena ? `<span class="badge rec-potvrda" title="Ocena je vezana za stvarnu kupovinu preko sajta">${ikona("verified")}Potvrđena kupovina</span>` : ""}${r.slike?.length ? `<span class="badge rec-foto">${ikona("camera")}Sa fotografijom</span>` : ""}</p>` : ""}
    ${r.kupovina ? `<p class="small muted">Predmet: ${esc(r.kupovina)}</p>` : ""}
    ${r.oznake?.length ? `<p class="rec-oznake-lista">${r.oznake.map((id) => { const o = nazivOznake(u, id); return o ? `<span class="badge ${o[2] ? "rec-dobro" : "rec-lose"}">${esc(o[1])}</span>` : ""; }).join("")}</p>` : ""}
    ${r.tekst ? `<p>${esc(r.tekst)}</p>` : ""}
    ${r.slike?.length ? `<div class="rec-slike">${r.slike.map((u, i) => `<button type="button" class="f-slika" data-rec-slika="${i}" data-sve='${esc(JSON.stringify(r.slike))}' aria-label="Uvećaj fotografiju ${i + 1}"><img src="${esc(u)}" alt="" loading="lazy" decoding="async"></button>`).join("")}</div>` : ""}</li>`;
}
// Polja forme za ocenu: na profilu i u prozoru „Oceni“ iz poruka
function poljaOcene() {
  return `<label class="field"><span>Šta ocenjuješ</span><select name="oglas" id="recKupovina" required></select>
          <span class="help">Svaka kupovina i prodaja se ocenjuje posebno. Ako ste trgovali više puta, možeš da oceniš svaki put.</span></label>
        <fieldset class="field rec-oznake"><legend class="small">Šta je bilo dobro (ili loše)?</legend><div class="chips" id="recOznake"></div></fieldset>
        <label class="field"><span>Ocena</span><select name="ocena">${[5, 4, 3, 2, 1].map((n) => `<option value="${n}">${"★".repeat(n)} ${n}</option>`).join("")}</select></label>
        <label class="field"><span>Komentar</span><textarea name="tekst" rows="2" maxlength="500" placeholder="Kako je prošlo?"></textarea></label>
        <ul class="f-nove-slike" id="recSlikeLista"></ul>
        <label class="btn btn-ghost f-foto" style="margin-top:8px">${ikona("camera")}<span>Dodaj fotografije (do 3)</span><input type="file" accept="image/*" multiple class="sr" data-rec-foto></label>
        <span class="help">Slikaj kako je predmet stigao. Drugi kupci najviše veruju recenzijama sa fotografijom.</span>
        <p class="form-msg" id="recMsg" role="alert"></p>`;
}
const NEMA_KUPOVINE = "Ocenu možeš da ostaviš posle kupovine ili prodaje sa ovim korisnikom: licitacija, prihvaćena ponuda ili dogovor, ili kad je oglas označen kao prodat posle vašeg dopisivanja.";
const opcijeKupovina = (lista, izabrano) => lista.map((k) => `<option value="${k.listing_id}:${k.uloga}" ${String(k.listing_id) === String(izabrano) ? "selected" : ""}>${k.uloga === "prodavac" ? "Kupio sam" : "Prodao sam"}: ${esc(k.naslov)} · ${new Date(k.kada).toLocaleDateString("sr-Latn-RS")}</option>`).join("");
// Prozor „Oceni“ (iz poruka): iste kupovine i polja kao na profilu
async function otvoriOcenu(ime, oglasId) {
  if (!SERVER?.korisnik || !PRODAVCI[ime] || ime === ja()) return;
  REC_SLIKE = [];
  prikaziModal(`<form class="modal-box wide" id="recenzijaForm" data-prodavac="${esc(ime)}" data-u-prozoru="1" role="dialog" aria-modal="true" aria-labelledby="ocenaNaslov">
    <h3 id="ocenaNaslov">${ikona("star")} Oceni @${esc(ime)}</h3>
    <p class="muted small" id="recNema">Proveravam vaše kupovine…</p>
    <div id="recPolja" hidden>${poljaOcene()}</div>
    <div class="row" style="margin-top:14px"><button type="button" class="btn btn-ghost" data-close>Zatvori</button><button class="btn btn-primary" type="submit" id="recPosalji" hidden>${ikona("star")}Pošalji ocenu</button></div></form>`);
  try {
    const lista = await SERVER.rpc("kupovine_za_ocenu", { p_korisnik: PRODAVCI[ime].id });
    const nema = document.getElementById("recNema");
    if (!nema) return;
    if (!lista?.length) { nema.textContent = NEMA_KUPOVINE; return; }
    document.getElementById("recKupovina").innerHTML = opcijeKupovina(lista, oglasId);
    crtajOznakeOcene(); nema.hidden = true;
    document.getElementById("recPolja").hidden = false; document.getElementById("recPosalji").hidden = false;
  } catch { const n = document.getElementById("recNema"); if (n) n.textContent = "Kupovine trenutno ne mogu da se učitaju."; }
}
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-oceni-korisnika]");
  if (b) otvoriOcenu(b.dataset.oceniKorisnika, b.dataset.oglas);
});
function crtajOznakeOcene() {
  const sel = document.getElementById("recKupovina"), box = document.getElementById("recOznake");
  if (!sel || !box) return;
  const u = (sel.value.split(":")[1]) || "prodavac";
  box.innerHTML = OZNAKE_OCENE[u].map(([id, t, dobro]) => `<label class="chip rec-oznaka ${dobro ? "" : "lose"}"><input type="checkbox" name="oznake" value="${id}" class="sr">${esc(t)}</label>`).join("");
  const t = document.querySelector("#recenzijaForm textarea");
  if (t) t.placeholder = u === "kupac" ? "Kako je prošla prodaja ovom kupcu?" : "Kako je prošla kupovina?";
}
document.addEventListener("change", (e) => { if (e.target.id === "recKupovina") crtajOznakeOcene(); });
document.addEventListener("click", (e) => {
  const t = e.target.closest("[data-rec-tab]");
  if (!t) return;
  const u = t.dataset.recTab;
  document.querySelectorAll(".rec-tabovi [data-rec-tab]").forEach((b) => { const on = b.dataset.recTab === u; b.classList.toggle("on", on); b.setAttribute("aria-selected", on); });
  document.querySelectorAll("[data-rec-lista]").forEach((l) => { l.hidden = l.dataset.recLista !== u; });
  if (t.tagName === "A") { e.preventDefault(); document.getElementById("recenzije")?.scrollIntoView({ behavior: "smooth", block: "start" }); }
});

// Fotografije u recenziji (do 3): otpremaju se na hosting kao i na forumu
let REC_SLIKE = [];
function crtajSlikeRecenzije() {
  const ul = document.getElementById("recSlikeLista");
  if (ul) ul.innerHTML = REC_SLIKE.map((u, i) => `<li><img src="${esc(u)}" alt=""><button type="button" data-rec-slika-ukloni="${i}" aria-label="Ukloni fotografiju">${ikona("close", "sm")}</button></li>`).join("");
}
document.addEventListener("change", async (e) => {
  const inp = e.target;
  if (!inp.matches?.("[data-rec-foto]") || !inp.files?.length) return;
  const msg = document.getElementById("recMsg"), fajlovi = [...inp.files].slice(0, 3 - REC_SLIKE.length);
  inp.value = "";
  if (!fajlovi.length) { msg.textContent = "Najviše 3 fotografije u recenziji."; return; }
  msg.textContent = "Otpremam fotografije…";
  try { for (const f of fajlovi) { REC_SLIKE.push(await forumOtpremi(f)); crtajSlikeRecenzije(); } msg.textContent = ""; }
  catch (err) { msg.textContent = err.message.replace("na forumu ", ""); }
});
document.addEventListener("click", (e) => {
  const u = e.target.closest("[data-rec-slika-ukloni]");
  if (u) { const [x] = REC_SLIKE.splice(+u.dataset.recSlikaUkloni, 1); crtajSlikeRecenzije(); forumObrisiSlike([x]); return; }
  const s = e.target.closest("[data-rec-slika]");
  if (s) { try { otvoriLightbox(JSON.parse(s.dataset.sve), +s.dataset.recSlika, "Fotografija iz recenzije"); } catch { /* neispravni podaci */ } }
});
document.addEventListener("change", (e) => {
  if (!e.target.matches?.("[data-rec-samo-foto]")) return;
  const samo = e.target.checked;
  e.target.closest(".rec-samo-foto").classList.toggle("on", samo);
  document.querySelectorAll("#recenzije .review").forEach((li) => { li.hidden = samo && !li.classList.contains("sa-slikom"); });
});
