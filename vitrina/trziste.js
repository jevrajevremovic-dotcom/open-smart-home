// Tržište: detaljna ocena stanja, proveren prodavac, blokiranje, slični oglasi, praćenje oglasa i promena cene,
// ponude za nižu cenu, popust na više stvari, katalog predmeta (imam / želim) i strane gradova.
"use strict";

/* ---------- 1. detaljna ocena stanja (kao Cardmarket, Goldmine, numizmatičke skale) ---------- */
const KUTIJA = { naziv: "Kutija i kompletnost", lista: [
  ["MISB", "Zatvoreno", "Fabrički zatvoreno, nikad otvoreno."],
  ["CIB", "Kompletno u kutiji", "Otvoreno, svi delovi, uputstvo i kutija."],
  ["KO", "Kutija oštećena", "Sadržaj kompletan, kutija ulubljena ili pocepana."],
  ["LOOSE", "Bez kutije", "Samo predmet, bez originalne kutije."],
  ["NEK", "Nekompletno", "Fali deo, dodatak ili uputstvo (piše u opisu)."],
] };
const OCENE_STANJA = {
  odeca: { naziv: "Stanje odeće", lista: [
    ["NWT", "Novo sa etiketom", "Nikad nošeno, originalna etiketa je na mestu."],
    ["NWOT", "Novo bez etikete", "Nije nošeno, ali etiketa je skinuta."],
    ["ONO", "Nošeno, odlično", "Nošeno par puta, bez fleka, rupa i izbledele štampe."],
    ["NOŠ", "Nošeno, vidljivi tragovi", "Izbledela štampa, malo istegnuto ili sitne fleke (piše u opisu)."],
  ] },
  tablice: { naziv: "Stanje tablica", lista: [
    ["ORG", "Originalna, očuvana", "Originalna boja i slova, bez rđe i savijanja."],
    ["TRG", "Tragovi korišćenja", "Ogrebotine, malo izbledela boja ili sitna rđa oko rupa."],
    ["OŠT", "Oštećena", "Savijena, jače zarđala ili fali deo boje."],
    ["REST", "Restaurirana", "Ponovo farbana ili ispravljena (piše u opisu šta je rađeno)."],
  ] },
  kartice: { naziv: "Ocena karte (skala kao na Cardmarket-u)", lista: [
    ["M", "Mint", "Savršena, kao iz zatvorenog paketa."],
    ["NM", "Near Mint", "Gotovo savršena, najviše sitan trag na ivici."],
    ["EX", "Excellent", "Blago izlizane ivice ili par sitnih ogrebotina."],
    ["GD", "Good", "Vidljivo izlizane ivice i površina, bez pregiba."],
    ["LP", "Light Played", "Jasni tragovi igranja, moguć blag pregib."],
    ["PL", "Played", "Jako izlizana, pregibi ili mrlje."],
    ["PO", "Poor", "Pocepana, savijena ili oštećena vodom."],
  ] },
  stripovi: { naziv: "Ocena stripa", lista: [
    ["NM", "Kao nov", "Korice sjajne, hrbat ravan, bez pregiba (9–10)."],
    ["VF", "Vrlo dobar", "Sitni tragovi čitanja, korice čiste (8)."],
    ["FN", "Dobar", "Blagi pregibi i izlizane ivice (6)."],
    ["VG", "Solidan", "Pregibi, malo požuteo, kompletan (4)."],
    ["GD", "Čitan", "Jako izlizan, moguć potpis ili pečat (2)."],
    ["PR", "Loš", "Fali deo korice ili strane (0,5–1)."],
  ] },
  muzika: { naziv: "Ocena ploče, diska ili kasete (Goldmine skala)", lista: [
    ["M", "Mint", "Neslušano, neotpakovano ili savršeno."],
    ["NM", "Near Mint", "Gotovo savršeno: bez ogrebotina, omot i knjižica kao novi."],
    ["VG+", "Very Good Plus", "Sitni tragovi, pušta bez šuma i greške; traka ne razvlači."],
    ["VG", "Very Good", "Šum u tihim delovima ili vidljive ogrebotine, ali pušta ceo, ne preskače."],
    ["G", "Good", "Šum, pucketanje ili ponegde preskače; omot oštećen."],
    ["P", "Poor", "Ne pušta ceo, napukla ploča ili disk, oštećena traka."],
  ] },
  numizmatika: { naziv: "Ocena novca, maraka i razglednica", lista: [
    ["UNC", "Nekorišćen", "Bez tragova prometa, sjaj kovnice."],
    ["AU", "Skoro nekorišćen", "Najsitniji tragovi na najvišim tačkama."],
    ["XF", "Izuzetno očuvan", "Lako izlizan, svi detalji jasni."],
    ["VF", "Vrlo lepo očuvan", "Izlizanost vidljiva, detalji čitljivi."],
    ["F", "Lepo očuvan", "Jasno izlizan, glavni detalji vidljivi."],
    ["VG", "Prometan", "Jako izlizan, natpisi čitljivi."],
  ] },
};
// Nove kategorije: marke, sličice; manga se ocenjuje kao strip (ostale koriste kutiju i kompletnost)
// Marke i razglednice su u istoj kategoriji kao novac: njihove oznake se dodaju na istu skalu
const OCENE_MARAKA = { naziv: "Ocena marke", lista: [
  ["MNH", "Čista, sa lepkom (**)", "Nikad lepljena, originalni lepak netaknut."],
  ["MH", "Čista, trag lepka (*)", "Nije žigosana, ali ima trag šarnira ili lepka."],
  ["ŽIG", "Žigosana", "Poštanski korišćena, sa žigom."],
  ["CEL", "Na pismu ili celini", "Na koverti, dopisnici ili FDC-u."],
  ["OŠT", "Oštećena", "Fali zubac, pocepana ili tanka mesta."],
] };
OCENE_STANJA.knjige = { naziv: "Stanje knjige", lista: [
  ["KN", "Kao nova", "Nečitana ili čitana jednom: hrbat ravan, korice i strane bez tragova."],
  ["VD", "Vrlo dobro", "Čitana, bez podvlačenja i pečata; sitni tragovi na koricama."],
  ["D", "Dobro", "Tragovi čitanja: izlizane ivice, malo požutele strane ili savijen hrbat."],
  ["POT", "Sa potpisom ili posvetom", "Potpis autora ili rukom pisana posveta (piše u opisu)."],
  ["OŠT", "Oštećena", "Podvlačeno, pocepane korice ili fali strana (piše u opisu)."],
] };
OCENE_STANJA.slicice = { naziv: "Stanje sličica i albuma", lista: [
  ["NOVA", "Nova, neodlepljena", "Sličica sa poleđinom, nikad lepljena."],
  ["ZAL", "Zalepljena u album", "U albumu, ne može da se odlepi."],
  ["PUN", "Album popunjen", "Kompletan album (navedi ako nešto fali)."],
  ["DEL", "Album delimično popunjen", "Deo sličica je zalepljen."],
  ["OŠT", "Oštećeno", "Pocepano, savijeno ili išarano."],
] };
OCENE_STANJA.numizmatika.lista.push(...OCENE_MARAKA.lista.map(([k, n, o]) => [k, `Marka: ${n.toLowerCase()}`, o]));
// Stari id-jevi spojenih kategorija koriste skalu nove kategorije
const skalaOcene = (k) => OCENE_STANJA[novaKategorija(k)] || KUTIJA;
const ocenaStanja = (o) => (o.ocenaStanja ? skalaOcene(o.kat).lista.find(([s]) => s === o.ocenaStanja) : null);
const ocenaStanjaBedz = (o) => { const x = ocenaStanja(o); return x ? `<span class="badge b-grade" title="${esc(`${x[1]}: ${x[2]}`)}">${esc(x[0])}</span>` : ""; };
const ocenaStanjaOpis = (o) => { const x = ocenaStanja(o); return x ? ` · <b>${esc(x[0])}</b> ${esc(x[1])} <a class="link small" href="/vodic-stanja#${o.kat}" title="${esc(x[2])}">šta to znači?</a>` : ""; };
function poljeOceneStanja(k, izabrano = "") {
  const s = skalaOcene(k);
  return `<label class="field" id="ocenaStanjaField"><span>${esc(s.naziv)} <span class="muted small">(nije obavezno)</span></span>
    <select name="ocenaStanja"><option value="">Bez detaljne ocene</option>${s.lista.map(([kod, naziv, opis]) => `<option value="${kod}" ${izabrano === kod ? "selected" : ""}>${kod} · ${naziv}: ${opis}</option>`).join("")}</select>
    <span class="help">Kupci veruju preciznoj oceni. <a class="link" href="/vodic-stanja#${k}" target="_blank">Kako se ocenjuje?</a></span></label>`;
}
document.addEventListener("change", (e) => {
  if (e.target.name !== "kat" || !e.target.closest("#addForm")) return;
  document.getElementById("ocenaStanjaField").outerHTML = poljeOceneStanja(e.target.value);
});

const OPIS_STANJA = {
  "Novo neotvoreno": "Fabrički zatvoreno, u celofanu ili sa pečatom.",
  Mint: "Otvoreno, ali bez ikakvih tragova korišćenja.",
  "Korišćeno": "Normalni tragovi upotrebe, sve funkcioniše i kompletno je.",
  "Oštećeno": "Ima vidljivo oštećenje ili fali deo. Opis mora da kaže šta.",
};
RUTE["vodic-stanja"] = () => {
  const skala = (id, s, naslov) => `<section class="section grade-guide" id="${id}"><div class="section-head"><div><span class="eyebrow">${naslov}</span><h2>${esc(s.naziv)}</h2></div></div>
    <dl class="grade-list">${s.lista.map(([kod, naziv, opis]) => `<div><dt><span class="badge b-grade">${esc(kod)}</span>${esc(naziv)}</dt><dd>${esc(opis)}</dd></div>`).join("")}</dl></section>`;
  return { naslov: "Vodič za stanje", html: `<section class="section"><div class="cene-head"><div><span class="eyebrow">${ikona("check", "sm")} Da se kupac i prodavac razumeju</span><h1>Vodič za stanje</h1>
      <p class="muted" style="max-width:640px">Svaki oglas ima osnovno stanje. Za kartice, stripove, ploče, novac i predmete u kutiji prodavac može da doda i precizniju ocenu po skalama koje kolekcionari već koriste.</p></div></div>
      <dl class="grade-list">${STANJA.map((s) => `<div><dt><span class="badge">${esc(s)}</span></dt><dd>${esc(OPIS_STANJA[s])}</dd></div>`).join("")}</dl></section>
    ${skala("kartice", OCENE_STANJA.kartice, "Kartice")}${skala("stripovi", OCENE_STANJA.stripovi, "Stripovi i manga")}${skala("muzika", OCENE_STANJA.muzika, "Muzika: ploče, CD, kasete")}
    ${skala("numizmatika", OCENE_STANJA.numizmatika, "Novac, marke i razglednice")}${skala("slicice", OCENE_STANJA.slicice, "Sličice i albumi")}${skala("odeca", OCENE_STANJA.odeca, "Odeća")}${skala("tablice", OCENE_STANJA.tablice, "Stare tablice")}${skala("knjige", OCENE_STANJA.knjige, "Knjige")}${skala("figure", KUTIJA, "Figure, LEGO, igre i konzole, modeli, igračke, minijature i filmovi")}`,
    posle: () => { const h = location.hash.slice(1); if (h) document.getElementById(h)?.scrollIntoView(); } };
};

/* ---------- 2. proveren prodavac ---------- */
const PRAG_PROVERE = { prodato: 5, ocena: 4.5 };
const automatskiProveren = (p) => (p.prodato || 0) >= PRAG_PROVERE.prodato && (p.ocena || 0) >= PRAG_PROVERE.ocena;
const proverenBedz = (p, tekst = "Proveren") => (p.proveren ? `<a class="verified" href="/proveren-prodavac" title="Šta znači proveren prodavac?">${ikona("verified", "sm")}${tekst}</a>` : novBedz(p));
RUTE["proveren-prodavac"] = () => {
  const ja_ = SERVER?.korisnik ? PRODAVCI[ja()] : null;
  const napredak = ja_ && !ja_.proveren ? `<div class="panel"><b>Tvoj napredak</b>
      <p class="muted">Prodato: ${ja_.prodato || 0} od ${PRAG_PROVERE.prodato} · prosečna ocena: ${ja_.ocena ? (+ja_.ocena).toFixed(1) : "još nema"} (treba ${PRAG_PROVERE.ocena}+)</p>
      <div class="bar"><span style="width:${Math.min(100, ((ja_.prodato || 0) / PRAG_PROVERE.prodato) * 100)}%"></span></div></div>` : ja_?.proveren ? `<div class="panel">${ikona("verified")} <b>Ti si proveren prodavac.</b></div>` : "";
  return { naslov: "Proveren prodavac", html: `<section class="section narrow-text"><span class="eyebrow">${ikona("verified", "sm")} Poverenje</span><h1>Proveren prodavac</h1>
    <p class="lead">Zelena oznaka znači da prodavac ima istoriju uspešnih prodaja na Geek Srbiji ili da smo mu proverili identitet.</p>
    <div class="steps" style="margin-top:24px">
      <div class="step"><div class="si">${ikona("check")}</div><b>Automatski</b><p class="muted">Bar ${PRAG_PROVERE.prodato} prodatih stvari i prosečna ocena kupaca ${PRAG_PROVERE.ocena} ili više. Oznaka se gubi ako ocena padne.</p></div>
      <div class="step"><div class="si">${ikona("shield")}</div><b>Proverom identiteta</b><p class="muted">Prodavnice i veliki kolekcionari mogu da zatraže proveru: potvrđujemo telefon i ime. Piši na podrska@geeksrbija.in.rs.</p></div>
      <div class="step"><div class="si">${ikona("flag")}</div><b>Prijave se gledaju</b><p class="muted">Ako proveren prodavac prevari kupca, oznaka se uklanja, a nalog blokira.</p></div>
    </div>${napredak}
    <p class="muted small" style="margin-top:20px">Oznaka nije garancija. Pre plaćanja proveri recenzije, traži dodatne slike, a za skuplje stvari biraj lično preuzimanje ili otkupninu.</p>
    <a class="btn" href="/oglasi?proveren=1" style="margin-top:12px">${ikona("search")}Oglasi samo proverenih prodavaca</a></section>` };
};

/* ---------- 3. blokiranje prodavaca ---------- */
const blokirani = () => store.get("blokirani", []);
const blokiran = (ime) => !!ime && ime !== ja() && blokirani().includes(ime);
const otkriveni = new Set(); // oglasi blokiranih koje je korisnik ipak otvorio u ovoj poseti
const zamucen = (o) => blokiran(o.prodavac) && !otkriveni.has(String(o.id));
function dugmeBlokiraj(ime, klasa = "btn btn-ghost") {
  if (!ime || ime === ja() || (SERVER && !PRODAVCI[ime])) return "";
  const on = blokiran(ime);
  return `<button type="button" class="${klasa}" data-blokiraj="${esc(ime)}" aria-pressed="${on}">${ikona(on ? "undo" : "ban", "sm")}${on ? "Odblokiraj" : "Blokiraj"}</button>`;
}
function blokiranOglas(o) {
  return `<div class="section blocked-gate"><div class="ei">${ikona("ban", "lg")}</div><h1>Blokirao si @${esc(o.prodavac)}</h1>
    <p class="muted">Oglasi ovog prodavca su zamućeni i ne može da ti piše.</p>
    <div class="row" style="justify-content:center"><button class="btn" data-otkrij="${o.id}">Prikaži oglas</button>${dugmeBlokiraj(o.prodavac, "btn btn-primary")}</div></div>`;
}
document.addEventListener("click", (e) => {
  const otk = e.target.closest("[data-otkrij]");
  if (otk) { otkriveni.add(otk.dataset.otkrij); return ruta(); }
  const b = e.target.closest("[data-blokiraj]");
  if (!b || trebaPrijava()) return;
  const ime = b.dataset.blokiraj, lista = blokirani(), i = lista.indexOf(ime);
  if (i < 0 && !confirm(`Blokirati @${ime}? Njegovi oglasi će ti biti zamućeni i neće moći da ti piše ni da ti šalje ponude.`)) return;
  i >= 0 ? lista.splice(i, 1) : lista.push(ime);
  store.set("blokirani", lista);
  if (i < 0) store.set("pratim", pratim().filter((x) => x !== ime));
  toast(i >= 0 ? `@${ime} je odblokiran` : `@${ime} je blokiran`, "ban");
  const y = scrollY; ruta(); scrollTo(0, y);
});

/* ---------- 4. slični oglasi ---------- */
function slicniOglasi(o, n = 10) {
  const kid = katalogZa(o)?.id, c = trenutnaCena(o) || 1;
  return sviOglasi().filter((x) => String(x.id) !== String(o.id) && x.kat === o.kat && !blokiran(x.prodavac))
    .map((x) => {
      let s = 1 + 3 * slicnost(o.naslov, x.naslov);
      if (kid && katalogZa(x)?.id === kid) s += 5;
      const r = trenutnaCena(x) / c;
      if (r > 0.33 && r < 3) s += 1.5 - Math.abs(Math.log2(r)); // slična cena
      if (x.stanje === o.stanje) s += 0.3;
      if (grad(x) === grad(o)) s += 0.3;
      return [s, x];
    })
    .sort((a, b) => b[0] - a[0]).slice(0, n).map(([, x]) => x);
}

/* ---------- 5. koliko ljudi prati oglas, promena cene ---------- */
const brojPratilaca = (o) => (SERVER ? SERVER.cuvanja[o.id] || 0 : (typeof o.id === "number" ? (o.id * 7) % 11 : 0) + (zelje().includes(o.id) ? 1 : 0));
const pratiTekst = (n) => (n === 1 ? "1 osoba prati ovaj oglas" : `${n} ${n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 12 || n % 100 > 14) ? "osobe prate" : "ljudi prati"} ovaj oglas`);
const pratiociKartica = (o) => { const n = brojPratilaca(o); return n >= 2 ? `<span class="watch" title="${pratiTekst(n)}">${ikona("heart", "sm")}${n}</span>` : ""; };

document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-nova-cena]");
  if (!b) return;
  const o = nadjiOglas(b.dataset.novaCena);
  prikaziModal(`<form class="modal-box" id="cenaForm" data-id="${o.id}" role="dialog" aria-modal="true" aria-labelledby="cenaNaslov">
    <h3 id="cenaNaslov">Promeni cenu</h3><p class="muted small">${esc(o.naslov)} · sada ${rsd(o.cena)}</p>
    <label class="field"><span>Nova cena (RSD)</span><input name="cena" type="number" min="10" step="1" required inputmode="numeric" value="${o.cena}"></label>
    <p class="small muted">Ako spustiš cenu, stara ostaje precrtana, a ${pratiTekst(brojPratilaca(o)).replace(" ovaj oglas", "")} dobija obaveštenje.</p>
    <div class="row"><button type="button" class="btn btn-ghost" data-close>Otkaži</button><button class="btn btn-primary" type="submit">Sačuvaj cenu</button></div></form>`);
});

/* ---------- 6. ponude za nižu cenu ---------- */
const paketPopust = (p, n) => (p?.paketPopust && n >= p.paketPopust.od ? p.paketPopust.pct : 0);
const prihvataPonude = (o) => !o.licitacija && o.ponude !== false && (!o.status || o.status === "active") && o.prodavac !== ja() && !rezervisanZaDrugog(o);
// Jeftini predmeti (ispod 500 RSD) se zaokružuju na 5, ostali na 50
const zaokruzi = (n) => (n < 500 ? Math.max(5, Math.round(n / 5) * 5) : Math.round(n / 50) * 50);

function otvoriPonudu(oglasi) {
  const zbir = oglasi.reduce((a, o) => a + o.cena, 0), p = prodavac(oglasi[0]), pct = paketPopust(p, oglasi.length);
  const minProdavca = oglasi.reduce((a, o) => a + (o.minPonuda || 0), 0);
  const min = Math.max(Math.ceil(zbir * 0.4), minProdavca), predlog = Math.max(min, zaokruzi(zbir * (1 - (pct || 10) / 100)));
  prikaziModal(`<form class="modal-box" id="ponudaForm" data-oglasi="${oglasi.map((o) => o.id).join(",")}" role="dialog" aria-modal="true" aria-labelledby="ponudaNaslov">
    <h3 id="ponudaNaslov">${oglasi.length > 1 ? `Ponuda za ${oglasi.length} stvari` : "Pošalji ponudu"}</h3>
    ${oglasi.length > 1 ? `<ul class="bundle-list small">${oglasi.map((o) => `<li><span>${esc(o.naslov)}</span><b class="num">${rsd(o.cena)}</b></li>`).join("")}</ul>` : `<p class="muted small">${esc(oglasi[0].naslov)}</p>`}
    <p class="small">Cena: <b>${rsd(zbir)}</b>${pct ? ` · prodavac daje <b>${pct}%</b> na ${p.paketPopust.od}+ stvari` : ""}</p>
    <label class="field"><span>Tvoja ponuda (RSD)</span><input name="iznos" type="number" min="${min}" max="${zbir - 1}" step="1" required inputmode="numeric" value="${predlog}"></label>
    <div class="offer-quick" role="group" aria-label="Brzi izbor">${[5, 10, 15, 20].filter((x) => zaokruzi(zbir * (1 - x / 100)) >= min).map((x) => `<button type="button" class="chip" data-ponuda-iznos="${zaokruzi(zbir * (1 - x / 100))}">−${x}%</button>`).join("")}</div>
    <label class="field"><span>Poruka <span class="muted small">(nije obavezno)</span></span><textarea name="poruka" rows="2" maxlength="500" placeholder="Mogu da preuzmem lično u subotu."></textarea></label>
    <p class="small muted">Prodavac može da prihvati, odbije ili ponudi drugu cenu. Kad prihvati, oglas se označava kao prodat tebi. Najniža ponuda: ${rsd(min)}${minProdavca ? " (prodavac ne prima niže ponude)" : ""}.</p>
    <div class="row"><button type="button" class="btn btn-ghost" data-close>Otkaži</button><button class="btn btn-primary" type="submit">${ikona("tag")}Pošalji ponudu</button></div></form>`);
}
document.addEventListener("click", (e) => {
  const q = e.target.closest("[data-ponuda-iznos]");
  if (q) { q.form.iznos.value = q.dataset.ponudaIznos; return; }
  const b = e.target.closest("[data-ponuda]");
  if (b) { if (trebaPrijava()) return zapamtiRadnju(`[data-ponuda="${b.dataset.ponuda}"]`); return otvoriPonudu([nadjiOglas(b.dataset.ponuda)]); }
  const pk = e.target.closest("[data-ponuda-paket]");
  if (pk) { if (trebaPrijava()) return; return otvoriPonudu(korpaZa(pk.dataset.ponudaPaket)); }
  const k = e.target.closest("[data-korpa]");
  if (k) {
    const o = nadjiOglas(k.dataset.korpa), sve = korpa(), lista = sve[o.prodavac] || [], i = lista.indexOf(o.id);
    i >= 0 ? lista.splice(i, 1) : lista.push(o.id);
    sve[o.prodavac] = lista; store.set("korpa", sve);
    toast(i >= 0 ? "Uklonjeno iz paketa" : "Dodato u paket", "package");
    const y = scrollY; ruta(); scrollTo(0, y);
  }
});

// Poruka-ponuda u razgovoru, sa dugmićima za odgovor
const STATUS_PONUDE = { ceka: "Čeka odgovor", prihvacena: "Prihvaćena", odbijena: "Odbijena", povucena: "Povučena", zamenjena: "Zamenjena novom" };
function ponudaUPoruci(m) {
  const p = m.payload || {}, moja = m.sender_id === SERVER.korisnik.id, n = p.oglasi?.length || 1;
  const dugmad = p.status !== "ceka" ? "" : moja ? `<button class="btn-sm-o" data-odgovor="${m.id}:povuci">Povuci</button>`
    : `<button class="btn btn-primary btn-sm" data-odgovor="${m.id}:prihvati" data-iznos="${p.iznos}">${ikona("check", "sm")}Prihvati</button>
       <button class="btn btn-sm" data-odgovor="${m.id}:kontra" data-iznos="${p.iznos}" data-zbir="${p.zbir}">Druga cena</button>
       <button class="btn-sm-o" data-odgovor="${m.id}:odbij">Odbij</button>`;
  const dodatak = m.body.split("\n").slice(1).join("\n");
  return `<div class="offer-box"><span class="badge b-offer">${ikona("tag")}${n > 1 ? `Ponuda za ${n} stvari` : "Ponuda"}</span>
    <div class="offer-amt"><b class="num">${rsd(p.iznos)}</b>${p.zbir ? `<span class="old">${rsd(p.zbir)}</span>` : ""}</div>
    <span class="offer-status s-${esc(p.status)}">${STATUS_PONUDE[p.status] || ""}</span>
    ${dodatak ? `<p>${esc(dodatak).replace(/\n/g, "<br>")}</p>` : ""}
    ${dugmad ? `<div class="row offer-actions">${dugmad}</div>` : ""}</div>`;
}
document.addEventListener("click", async (e) => {
  const b = e.target.closest("[data-odgovor]");
  if (!b) return;
  const [id, odluka] = b.dataset.odgovor.split(":"), conv = trenutna().split("/")[2];
  if (odluka === "kontra") {
    const iznos = +b.dataset.iznos, zbir = +b.dataset.zbir;
    return prikaziModal(`<form class="modal-box" id="kontraForm" data-poruka="${id}" role="dialog" aria-modal="true" aria-labelledby="kontraNaslov">
      <h3 id="kontraNaslov">Ponudi drugu cenu</h3><p class="muted small">Ponuđeno ${rsd(iznos)}, cena u oglasu ${rsd(zbir)}.</p>
      <label class="field"><span>Tvoja cena (RSD)</span><input name="iznos" type="number" min="${iznos + 1}" max="${zbir - 1}" step="1" required value="${zaokruzi((iznos + zbir) / 2)}"></label>
      <div class="row"><button type="button" class="btn btn-ghost" data-close>Otkaži</button><button class="btn btn-primary" type="submit">Pošalji</button></div></form>`);
  }
  if (odluka === "prihvati" && !confirm(`Prihvatiti ponudu od ${rsd(+b.dataset.iznos)}? Oglas će biti označen kao prodat ovom kupcu.`)) return;
  b.disabled = true;
  try {
    await SERVER.rpc("odgovori_na_ponudu", { p_poruka: +id, p_odluka: odluka });
    toast({ prihvati: "Ponuda je prihvaćena. Dogovorite plaćanje i slanje.", odbij: "Ponuda je odbijena", povuci: "Ponuda je povučena" }[odluka], "check");
    await SERVER.ucitajOglase(); otvoriRazgovor(conv);
  } catch (err) { toast(porukaGreske(err), "close"); b.disabled = false; }
});

document.addEventListener("submit", async (e) => {
  const f = e.target;
  if (f.id === "ponudaForm") {
    e.preventDefault();
    if (!SERVER) { zatvoriModal(); return toast("Ponude rade kada je sajt povezan sa serverom", "tag"); }
    const ids = f.dataset.oglasi.split(",").map(Number), dugme = f.querySelector("[type=submit]");
    dugme.disabled = true;
    try {
      const conv = await SERVER.rpc("posalji_ponudu", { p_listing: ids[0], p_iznos: +f.iznos.value, p_oglasi: ids, p_poruka: f.poruka.value.trim() || null });
      const prod = nadjiOglas(ids[0])?.prodavac, sve = korpa();
      if (ids.length > 1 && prod) { delete sve[prod]; store.set("korpa", sve); }
      bam(dugme, "BAM!"); zatvoriModal(); toast("Ponuda je poslata prodavcu", "tag"); idiNa("/poruke/" + conv);
    } catch (err) { toast(porukaGreske(err), "close"); dugme.disabled = false; }
  } else if (f.id === "kontraForm") {
    e.preventDefault();
    try {
      await SERVER.rpc("odgovori_na_ponudu", { p_poruka: +f.dataset.poruka, p_odluka: "kontra", p_iznos: +f.iznos.value });
      zatvoriModal(); toast("Poslata je druga cena", "tag"); otvoriRazgovor(trenutna().split("/")[2]);
    } catch (err) { toast(porukaGreske(err), "close"); }
  } else if (f.id === "cenaForm") {
    e.preventDefault();
    const id = f.dataset.id, cena = +f.cena.value, o = nadjiOglas(id);
    if (cena === o.cena) return zatvoriModal();
    try {
      if (SERVER) {
        const { error } = await SERVER.sb.from("listings").update({ price: cena }).eq("id", id);
        if (error) throw error;
        await SERVER.osveziOglas(id);
      } else {
        const moji = mojiOglasi().map((x) => {
          if (String(x.id) !== String(id)) return x;
          const stara = cena < x.cena ? Math.max(x.staraCena || 0, x.cena) : cena >= (x.staraCena || 0) ? undefined : x.staraCena;
          return { ...x, cena, staraCena: stara };
        });
        localStorage.setItem("vitrina.mojiOglasi", JSON.stringify(moji));
      }
      zatvoriModal(); toast(cena < o.cena ? "Cena je spuštena. Javili smo onima koji prate oglas." : "Cena je promenjena", "tag"); ruta();
    } catch (err) { toast(porukaGreske(err), "close"); }
  }
});

/* ---------- 7. popust na više stvari od istog prodavca ---------- */
const korpa = () => store.get("korpa", {});
const korpaZa = (ime) => (korpa()[ime] || []).map((id) => nadjiOglas(id)).filter((o) => o && prihvataPonude(o));
function paketPanel(o) {
  if (!prihvataPonude(o)) return "";
  const p = prodavac(o), drugi = sviOglasi().filter((x) => x.prodavac === o.prodavac && x.id !== o.id && prihvataPonude(x));
  if (!drugi.length) return "";
  const u = korpaZa(p.ime), unutra = u.some((x) => x.id === o.id);
  const zbir = u.reduce((a, x) => a + x.cena, 0), pct = paketPopust(p, u.length), ukupno = zaokruzi(zbir * (1 - pct / 100));
  const pp = p.paketPopust;
  return `<div class="panel bundle-cart"><span class="eyebrow">${ikona("package", "sm")} Uzmi više od @${esc(p.ime)}</span>
    ${pp ? `<p class="deal">${ikona("tag", "sm")}<b>${pp.od}+ stvari = −${pp.pct}%</b> <span class="muted small">popust prodavca</span></p>` : `<p class="small muted">Spoji više oglasa ovog prodavca u jednu ponudu: jedno slanje, jedna cena.</p>`}
    <div class="row"><button type="button" class="btn ${unutra ? "" : "btn-primary"} btn-sm" data-korpa="${o.id}">${ikona(unutra ? "check" : "plus", "sm")}${unutra ? "U paketu" : "Dodaj u paket"}</button>
      <a class="link small" href="/prodavac/${encodeURIComponent(p.ime)}">Još ${oglasaTekst(drugi.length)} ovog prodavca</a></div>
    ${u.length ? `<ul class="bundle-list">${u.map((x) => `<li><a class="link" href="${urlOglasa(x)}">${esc(x.naslov)}</a><b class="num">${rsd(x.cena)}</b></li>`).join("")}</ul>
      <p style="margin-top:8px">Ukupno: ${pct ? `<span class="old">${rsd(zbir)}</span> ` : ""}<b>${rsd(ukupno)}</b>${pct ? ` <span class="off">−${pct}%</span>` : pp ? ` <span class="small muted">· još ${pp.od - u.length} do popusta</span>` : ""}</p>
      <button type="button" class="btn btn-primary btn-block" data-ponuda-paket="${esc(p.ime)}" style="margin-top:10px" ${u.length < 2 ? "disabled" : ""}>${ikona("tag")}${u.length < 2 ? "Dodaj još bar jednu stvar" : "Pošalji ponudu za paket"}</button>` : ""}
  </div>`;
}

/* ---------- 8. katalog predmeta: prave ga korisnici (predlog → odobrenje), imam / želim ---------- */
// KATALOG puni api.js iz baze (odobreni predmeti, plus sopstveni predlozi i, za moderatore, svi predlozi)
let katalogMapa = new Map();
const katalogKes = new Map();
const odobreniKatalog = () => KATALOG.filter((k) => !k.status || k.status === "odobren");
function osveziKatalog() { katalogMapa = new Map(KATALOG.map((k) => [k.id, k])); katalogKes.clear(); }
const katalogStavka = (id) => katalogMapa.get(id);
const bezBroja = (t) => bezKvacica(t).replace(/[^a-z0-9 ]+/g, " ");
function katalogZa(o) {
  const kljuc = `${o.id}|${o.naslov}|${o.katalog || ""}|${KATALOG.length}`;
  if (katalogKes.has(kljuc)) return katalogKes.get(kljuc);
  let r = null;
  if (o.katalog) r = katalogStavka(o.katalog) || null;
  if (!r) {
    const t = ` ${bezBroja(o.naslov)} `;
    let s = 0;
    for (const k of odobreniKatalog()) {
      if (k.kat !== o.kat) continue;
      // Oznaka iz kataloga u naslovu („75192“, „LOB-001“) je jak znak; inače sličnost naziva
      const sl = k.broj && k.broj.length >= 3 && t.includes(` ${bezBroja(k.broj).trim()} `) ? 0.9 : slicnost(k.naziv, o.naslov);
      if (sl > s) { s = sl; r = k; }
    }
    if (s < 0.75) r = null;
  }
  katalogKes.set(kljuc, r);
  return r;
}
const oznake = () => ({ imam: [], zelim: [], ...store.get("katalog", {}) });
function brojeviKataloga(id) {
  const o = oznake();
  if (SERVER) return SERVER.katalogBrojevi[id] || { imam: 0, zelim: 0 };
  const b = KATALOG_BROJEVI[id] || { imam: 0, zelim: 0 };
  return { imam: b.imam + o.imam.includes(id), zelim: b.zelim + o.zelim.includes(id) };
}
const oglasiZaKatalog = (id) => sviOglasi().filter((o) => katalogZa(o)?.id === id);
function ponudaPoKatalogu() {
  const m = new Map();
  for (const o of sviOglasi()) { const k = katalogZa(o); if (k) m.set(k.id, [...(m.get(k.id) || []), o]); }
  return m;
}
const prodatoZaKatalog = (id) => PRODATO_DEMO.filter((p) => katalogZa(p)?.id === id);
function katalogArt(k, klasa = "thumb") {
  // Slika predmeta (dodata uz predlog), inače prva fotografija iz oglasa za taj predmet
  const kk = kat(k.kat), sOgl = oglasiZaKatalog(k.id).find((o) => o.slike?.length), slika = k.slika || sOgl?.mala || sOgl?.slike[0];
  return `<span class="${klasa}" style="background:${kk.boja}">${slika ? `<img src="${slika}" alt="" loading="lazy">` : ikona(kk.ikona)}</span>`;
}
function katalogKartica(k, ponuda) {
  const l = (ponuda ? ponuda.get(k.id) : oglasiZaKatalog(k.id)) || [], b = brojeviKataloga(k.id), min = l.length ? Math.min(...l.map(trenutnaCena)) : null;
  return `<a class="cat-entry" href="/katalog/${k.id}">${katalogArt(k)}
    <span class="ce-main"><b>${esc(k.naziv)}</b><span class="small muted">${[k.brend, k.godina, k.broj].filter(Boolean).map(esc).join(" · ")}</span>
    <span class="small">${l.length ? `<b>${oglasaTekst(l.length)}</b> od ${rsd(min)}` : `<span class="muted">Trenutno nije u ponudi</span>`}</span></span>
    <span class="ce-counts small muted"><span title="Imaju">${ikona("shelf", "sm")}${b.imam}</span><span title="Žele">${ikona("heart", "sm")}${b.zelim}</span></span></a>`;
}
const STATUS_PREDLOGA = { predlog: "Čeka odobrenje", odbijen: "Odbijen" };
const mojiPredlozi = (lista, link) => {
  const moji = SERVER?.korisnik ? lista.filter((x) => x.autor === SERVER.korisnik.id && x.status !== "odobren") : [];
  return moji.length ? `<div class="panel"><b>Tvoji predlozi</b><ul class="sales-list">${moji.map((x) => `<li><span>${esc(x.naziv)}</span>
    <span class="small ${x.status === "odbijen" ? "danger-t" : "muted"}">${STATUS_PREDLOGA[x.status]}${x.napomena ? ": " + esc(x.napomena) : ""}</span></li>`).join("")}</ul></div>` : "";
};
RUTE.katalog = ([id], params) => {
  if (id === "novi") return formaPredmeta(params);
  if (id) return katalogStrana(decodeURIComponent(id));
  const q = (params.get("q") || "").trim(), k = novaKategorija(params.get("kat") || ""), n = Math.max(60, +params.get("n") || 60);
  const ponuda = ponudaPoKatalogu(), reci = bezKvacica(q).split(/\s+/).filter(Boolean);
  const sve = odobreniKatalog().filter((x) => (!k || x.kat === k) && reci.every((r) => bezKvacica(`${x.naziv} ${x.brend || ""} ${x.broj || ""}`).includes(r)))
    .sort((a, b) => (ponuda.get(b.id)?.length || 0) - (ponuda.get(a.id)?.length || 0) || a.naziv.localeCompare(b.naziv));
  const lista = sve.slice(0, n);
  const veza = (kk) => `/katalog${kk || q ? "?" + new URLSearchParams({ ...(q && { q }), ...(kk && { kat: kk }) }) : ""}`;
  return { naslov: "Katalog", html: `<section class="section"><div class="cene-head"><div><span class="eyebrow">${ikona("shelf", "sm")} Katalog koji pravimo zajedno</span><h1>Katalog</h1>
      <p class="muted" style="max-width:640px">Svaki predmet ima svoju stranu sa svim oglasima, ranijim prodajama i brojem kolekcionara koji ga imaju ili traže. Predmete dodaju kolekcionari, a pre objave ih pregleda moderator.</p></div>
      <div class="row"><a class="btn btn-primary" href="/katalog/novi${q ? "?naziv=" + encodeURIComponent(q) : ""}">${ikona("plus")}Predloži predmet</a></div></div>
    ${mojiPredlozi(KATALOG, "/katalog")}
    <form class="cene-search" id="katalogForm" role="search" style="margin-top:18px"><input name="q" type="search" value="${esc(q)}" placeholder="Naziv, broj, izdavač…" aria-label="Pretraga kataloga"><button class="btn btn-primary">${ikona("search")}Traži</button></form>
    <div class="chips" style="margin:18px 0 22px"><a class="chip ${!k ? "on" : ""}" href="${veza("")}">Sve</a>${KATEGORIJE.map((x) => `<a class="chip ${k === x.id ? "on" : ""}" href="${veza(x.id)}"><span class="dot" style="background:${x.boja}">${ikona(x.ikona)}</span>${x.naziv}</a>`).join("")}</div>
    ${lista.length ? `<p class="small muted" style="margin:-8px 0 14px">${sve.length} ${sve.length === 1 ? "predmet" : "predmeta"}</p><div class="catalog-grid">${lista.map((x) => katalogKartica(x, ponuda)).join("")}</div>`
      : prazno("shelf", q || k ? "Toga još nema u katalogu. Predloži ga i biće prvi." : "Katalog je tek počeo. Predloži prvi predmet iz svoje kolekcije.", `/katalog/novi${q ? "?naziv=" + encodeURIComponent(q) : ""}`, "Predloži predmet")}
    ${sve.length > n ? `<p style="text-align:center;margin-top:18px"><a class="btn" href="/katalog?${new URLSearchParams({ ...(q && { q }), ...(k && { kat: k }), n: n + 60 })}">Prikaži još (${sve.length - n})</a></p>` : ""}</section>` };
};
document.addEventListener("submit", (e) => {
  if (e.target.id !== "katalogForm") return;
  e.preventDefault();
  const q = e.target.q.value.trim(), k = new URLSearchParams(trenutna().split("?")[1] || "").get("kat");
  idiNa("/katalog" + (q || k ? "?" + new URLSearchParams({ ...(q && { q }), ...(k && { kat: k }) }) : ""));
});
function katalogStrana(id) {
  const k = katalogStavka(id);
  if (!k) return { naslov: "Katalog", html: `<div class="section">${prazno("shelf", "Taj predmet ne postoji u katalogu.", "/katalog", "Ceo katalog")}</div>` };
  const kk = kat(k.kat), l = oglasiZaKatalog(id).filter((o) => !blokiran(o.prodavac)), prod = prodatoZaKatalog(id), b = brojeviKataloga(id), mo = oznake();
  const cene = prod.map((p) => p.cena), med = cene.length ? medijana(cene) : null;
  const ceka = k.status && k.status !== "odobren";
  const dugme = (vrsta, ik, tekst, n) => { const on = mo[vrsta].includes(id); return `<button type="button" class="btn ${on ? "btn-primary" : ""}" data-oznaka="${vrsta}:${id}" aria-pressed="${on}" ${ceka ? "disabled" : ""}>${ikona(on ? "check" : ik)}${tekst} <span class="ce-n">${n}</span></button>`; };
  return { naslov: k.naziv, html: `<nav class="crumbs" aria-label="Putanja"><a href="/katalog">Katalog</a><span aria-hidden="true">/</span><a href="/katalog?kat=${kk.id}">${kk.naziv}</a><span aria-hidden="true">/</span><span aria-current="page">${esc(k.naziv)}</span></nav>
    ${ceka ? `<div class="panel">${ikona("clock", "sm")} <b>${STATUS_PREDLOGA[k.status]}</b>${k.napomena ? `: ${esc(k.napomena)}` : ""}. Predmet vidiš samo ti i moderatori dok ga ne odobre.</div>` : ""}
    <section class="catalog-head">${katalogArt(k, "ch-art")}
      <div><span class="eyebrow">${ikona(kk.ikona, "sm")}${kk.naziv}</span><h1>${esc(k.naziv)}</h1>
        <dl class="facts">${k.brend ? `<dt>Proizvođač</dt><dd>${esc(k.brend)}</dd>` : ""}${k.godina ? `<dt>Godina</dt><dd>${k.godina}</dd>` : ""}${k.broj ? `<dt>Broj</dt><dd>${esc(k.broj)}</dd>` : ""}</dl>
        ${k.opis ? `<p class="muted" style="margin-top:10px">${esc(k.opis)}</p>` : ""}
        <div class="row" style="margin-top:16px">${dugme("imam", "shelf", "Imam", b.imam)}${dugme("zelim", "heart", "Želim", b.zelim)}<a class="btn btn-ghost" href="/dodaj?katalog=${id}">${ikona("plus")}Prodaj svoj</a>
          ${SERVER?.moderator ? `<a class="btn btn-ghost" href="/katalog/novi?uredi=${encodeURIComponent(id)}">Uredi</a>` : ""}</div>
        ${mo.zelim.includes(id) ? `<p class="small muted" style="margin-top:8px">${ikona("bell", "sm")} Javićemo ti kad se pojavi novi oglas.</p>` : ""}
      </div>
      <div class="catalog-stats">
        <div><b class="num">${l.length ? rsd(Math.min(...l.map(trenutnaCena))) : "–"}</b><span>${l.length ? `najniže od ${oglasaTekst(l.length)}` : "nije u ponudi"}</span></div>
        <div><b class="num">${med ? rsd(med) : "–"}</b><span>${cene.length ? `srednja cena, ${cene.length}× prodato` : "još nije prodavano"}</span></div>
      </div></section>
    <section class="section"><div class="section-head"><div><span class="eyebrow">Na prodaju</span><h2>Oglasi za ovaj predmet</h2></div></div>
      ${l.length ? mreža([...l].sort((a, c) => trenutnaCena(a) - trenutnaCena(c))) : `<div class="banner" style="margin:0"><div><h2>Niko ga trenutno ne prodaje</h2><p>Klikni „Želim“ i dobićeš obaveštenje čim se pojavi.</p></div><a class="btn" href="/dodaj?katalog=${id}">${ikona("plus")}Imaš ga? Prodaj</a></div>`}</section>
    ${prod.length ? `<section class="section"><div class="section-head"><div><span class="eyebrow">${ikona("chart", "sm")} Istorija</span><h2>Za koliko se ovo prodavalo</h2></div></div>
      ${grafikonCena(prod)}
      <ul class="sales-list panel">${prod.sort((a, c) => a.dana - c.dana).map((p) => `<li><span>${esc(p.naslov)} <span class="muted small">· ${esc(p.stanje)} · ${pre(p.dana)}</span></span><b class="num">${rsd(p.cena)}</b></li>`).join("")}</ul></section>` : ""}` };
}
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-oznaka]");
  if (!b || trebaPrijava()) return;
  const [vrsta, id] = b.dataset.oznaka.split(":"), o = oznake(), i = o[vrsta].indexOf(id);
  i >= 0 ? o[vrsta].splice(i, 1) : o[vrsta].push(id);
  store.set("katalog", o);
  if (SERVER) { const n = (SERVER.katalogBrojevi[id] ||= { imam: 0, zelim: 0 }); n[vrsta] = Math.max(0, n[vrsta] + (i >= 0 ? -1 : 1)); }
  toast(i >= 0 ? "Oznaka je uklonjena" : vrsta === "imam" ? "Označeno: imaš ovo" : "Javićemo ti kad se pojavi oglas", vrsta === "imam" ? "shelf" : "bell");
  const y = scrollY; ruta(); scrollTo(0, y);
});

// Predlog predmeta (i izmena za moderatora)
function formaPredmeta(params) {
  if (SERVER && !SERVER.korisnik) { setTimeout(traziPrijavu); return { naslov: "Predloži predmet", html: "" }; }
  const u = params.get("uredi") && katalogStavka(params.get("uredi"));
  const v = { naziv: u?.naziv || params.get("naziv") || "", kat: u?.kat || novaKategorija(params.get("kat") || ""), brend: u?.brend || "", godina: u?.godina || "", broj: u?.broj || "", opis: u?.opis || "" };
  return { naslov: u ? "Uredi predmet" : "Predloži predmet", html: `<form class="form" id="predmetForm" ${u ? `data-uredi="${esc(u.id)}"` : ""} novalidate>
    <span class="eyebrow">${ikona("shelf", "sm")} Katalog</span><h1>${u ? "Uredi predmet" : "Predloži predmet"}</h1>
    <p class="muted">${u ? "Izmene se odmah objavljuju." : SERVER?.moderator ? "Ti si moderator: predmet se objavljuje odmah." : "Jedan predmet, kako ga kolekcionari znaju. Pre objave ga pregleda moderator."}</p>
    <div class="form-card">
      <label class="field"><span>Naziv</span><input name="naziv" required minlength="2" maxlength="120" value="${esc(v.naziv)}" placeholder="npr. Zagor – Lunov magnus strip br. 37, ili Funko Pop! Geralt #1192"></label>
      <div class="two">
        <label class="field"><span>Kategorija</span><select name="kat">${KATEGORIJE.map((k) => `<option value="${k.id}" ${v.kat === k.id ? "selected" : ""}>${k.naziv}</option>`).join("")}</select></label>
        <label class="field"><span>Proizvođač / izdavač <span class="muted small">(nije obavezno)</span></span><input name="brend" maxlength="80" value="${esc(v.brend)}" placeholder="Dnevnik, LEGO, Funko…"></label>
      </div>
      <div class="two">
        <label class="field"><span>Godina <span class="muted small">(nije obavezno)</span></span><input name="godina" type="number" min="1850" max="2100" value="${esc(v.godina)}"></label>
        <label class="field"><span>Broj ili oznaka <span class="muted small">(nije obavezno)</span></span><input name="broj" maxlength="40" value="${esc(v.broj)}" placeholder="75192, LOB-001, br. 37"><span class="help">Ako je u naslovu oglasa, oglas se sam poveže sa predmetom.</span></label>
      </div>
      <label class="field"><span>Opis <span class="muted small">(nije obavezno)</span></span><textarea name="opis" rows="3" maxlength="1000" placeholder="Izdanje, jezik, šta je u kompletu…">${esc(v.opis)}</textarea></label>
      <div class="field"><span>Slika <span class="muted small">(nije obavezno)</span></span>
        <div class="predmet-slika"><img id="predmetPregled" alt="" ${u?.slika ? `src="${esc(u.slika)}"` : "hidden"}>
          <label class="btn btn-sm-o">${ikona("camera", "sm")}${u?.slika ? "Zameni sliku" : "Izaberi sliku"}<input type="file" name="slikaFajl" accept="image/*" hidden></label>
          <button type="button" class="btn-sm-o" data-ukloni-sliku ${u?.slika ? "" : "hidden"}>Ukloni</button></div>
        <span class="help">Jasna fotografija samog predmeta ili korica, bez vodenih žigova. Vidi se na strani predmeta i u katalogu.</span></div>
      <p class="form-msg" id="predmetMsg" role="alert"></p>
      <button class="btn btn-primary btn-block" style="margin-top:18px" type="submit">${ikona(u ? "check" : "plus")}${u ? "Sačuvaj" : "Pošalji predlog"}</button>
    </div></form>` };
}
document.addEventListener("submit", async (e) => {
  const f = e.target;
  if (f.id !== "predmetForm") return;
  e.preventDefault();
  const d = Object.fromEntries(new FormData(f)), msg = document.getElementById("predmetMsg");
  if (d.naziv.trim().length < 2) { msg.textContent = "Upiši naziv predmeta."; f.naziv.focus(); return; }
  if (!SERVER) { toast("Predlozi rade kada je sajt povezan sa serverom", "shelf"); return; }
  const p = { naziv: d.naziv.trim(), kat: d.kat, brend: d.brend.trim(), godina: d.godina, broj: d.broj.trim(), opis: d.opis.trim() };
  const dugme = f.querySelector("[type=submit]"); dugme.disabled = true;
  try {
    // Nova slika se prvo otprema (smanjena), pa se putanja šalje uz predlog
    const novaSlika = f.dataset.slika ? await SERVER.otpremiSlikuKataloga(f.dataset.slika) : null;
    if (novaSlika) p.slika = novaSlika;
    let id = f.dataset.uredi;
    if (id) {
      await SERVER.rpc("mod_katalog", { p_tip: "predmet", p_id: id, p_akcija: "izmeni", p_polja: p });
      if (novaSlika || f.dataset.bezSlike) await SERVER.rpc("mod_katalog_slika", { p_id: id, p_slika: novaSlika || "" });
    } else id = await SERVER.rpc("predlozi_predmet", { p });
    await SERVER.ucitajKatalog();
    toast(f.dataset.uredi || SERVER.moderator ? "Predmet je u katalogu" : "Hvala! Predmet čeka odobrenje moderatora.", "shelf");
    idiNa(f.dataset.uredi || SERVER.moderator ? "/katalog/" + id : "/katalog");
  } catch (err) { msg.textContent = porukaGreske(err); dugme.disabled = false; }
});

function katalogPanel(o) {
  const k = katalogZa(o);
  if (!k) return "";
  const n = oglasiZaKatalog(k.id).length - 1, b = brojeviKataloga(k.id);
  return `<a class="panel shop-compare" href="/katalog/${k.id}"><span class="si">${ikona("shelf")}</span>
    <span style="flex:1"><b>${esc(k.naziv)} u katalogu</b><span class="small muted" style="display:block">${n > 0 ? `još ${oglasaTekst(n)} · ` : ""}${b.zelim} kolekcionara želi, ${b.imam} ima</span></span>${ikona("arrow")}</a>`;
}
// Polje u formi za oglas: izbor iz kataloga popunjava naslov i kategoriju
function poljeKataloga(id = "") {
  const k = id && katalogStavka(id);
  return `<label class="field"><span>Predmet iz kataloga <span class="muted small">(nije obavezno)</span></span>
    <input name="katalogNaziv" list="katalogLista" placeholder="Počni da kucaš naziv ili broj…" value="${k ? esc(k.naziv) : ""}" autocomplete="off">
    <input type="hidden" name="katalog" value="${k ? k.id : ""}">
    <datalist id="katalogLista">${odobreniKatalog().map((x) => `<option value="${esc(x.naziv)}">`).join("")}</datalist>
    <span class="help">Oglas se pojavljuje na strani predmeta, a javljamo onima koji ga traže. Nema ga? <a class="link" href="/katalog/novi" data-predlozi-iz-oglasa>Predloži ga za katalog</a>.</span></label>`;
}
document.addEventListener("click", (e) => {
  const a = e.target.closest("[data-predlozi-iz-oglasa]");
  if (!a) return;
  const f = document.getElementById("addForm");
  if (f) a.setAttribute("href", `/katalog/novi?${new URLSearchParams({ naziv: f.katalogNaziv.value.trim() || f.naslov.value.trim(), kat: f.kat.value })}`);
}, true);
document.addEventListener("input", (e) => {
  if (e.target.name !== "katalogNaziv") return;
  const f = e.target.form, k = odobreniKatalog().find((x) => x.naziv === e.target.value.trim());
  f.katalog.value = k ? k.id : "";
  if (!k) return;
  if (!f.naslov.value.trim()) f.naslov.value = k.naziv;
  if (f.kat.value !== k.kat) { f.kat.value = k.kat; f.kat.dispatchEvent(new Event("change", { bubbles: true })); }
});
const trzisteIzForme = (f) => ({ katalog: f.katalog?.value || undefined, ocenaStanja: f.ocenaStanja?.value || undefined, ponude: !!f.ponude?.checked, minPonuda: +f.minPonuda?.value || undefined });

/* ---------- 9. strane gradova ---------- */
const slugGrada = (g) => bezKvacica(g).replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
const gradIzSluga = (s) => GRADOVI.find((g) => slugGrada(g) === s);
const gradLink = (g) => (GRADOVI.includes(g) ? `<a class="link" href="/grad/${slugGrada(g)}">${esc(g)}</a>` : esc(g));
RUTE.gradovi = () => {
  const svi = sviOglasi(), broj = {};
  svi.forEach((o) => (broj[grad(o)] = (broj[grad(o)] || 0) + 1));
  const aktivni = GRADOVI.filter((g) => broj[g]).sort((a, b) => broj[b] - broj[a]);
  return { naslov: "Gradovi", html: `<section class="section"><div class="cene-head"><div><span class="eyebrow">${ikona("pin", "sm")} Kupuj blizu sebe</span><h1>Kolekcionari po gradovima</h1>
      <p class="muted">Lično preuzimanje je najsigurnije. Nađi oglase, prodavce i događaje u svom gradu.</p></div></div>
    <div class="city-grid">${aktivni.map((g) => `<a class="city-card" href="/grad/${slugGrada(g)}"><b>${esc(g)}</b><span class="small muted">${oglasaTekst(broj[g])}</span></a>`).join("")}</div>
    <h2 style="margin:36px 0 12px;font-size:22px">Svi gradovi</h2>
    <p class="city-all">${GRADOVI.map((g) => `<a href="/grad/${slugGrada(g)}">${esc(g)}</a>`).join("")}</p></section>` };
};
RUTE.grad = ([s]) => {
  const g = gradIzSluga(s || "");
  if (!g) return { naslov: "Grad", html: `<div class="section">${prazno("pin", "Taj grad nije na spisku.", "/gradovi", "Svi gradovi")}</div>` };
  const l = sviOglasi().filter((o) => grad(o) === g), prod = Object.values(PRODAVCI).filter((p) => p.grad === g);
  const dog = DOGADJAJI.filter((d) => d.grad === g && Date.parse(d.kraj) >= Date.now()), traze = TRAZENO_DEMO.filter((t) => t.grad === g);
  const poKat = KATEGORIJE.map((k) => [k, l.filter((o) => o.kat === k.id).length]).filter(([, n]) => n);
  const md = document.querySelector('meta[name="description"]');
  if (md) md.content = `Kolekcionarski oglasi u gradu ${g}: ${oglasaTekst(l.length)}, prodavci i događaji. Figure, kartice, stripovi, LEGO i retro igre.`;
  return { naslov: `${g}: kolekcionarski oglasi`, html: `<nav class="crumbs" aria-label="Putanja"><a href="/gradovi">Gradovi</a><span aria-hidden="true">/</span><span aria-current="page">${esc(g)}</span></nav>
    <section class="section" style="padding-top:8px"><span class="eyebrow">${ikona("pin", "sm")} Kolekcionari u gradu</span><h1 style="font-size:clamp(32px,5vw,52px)">${esc(g)}</h1>
      <p class="muted">${oglasaTekst(l.length)} · ${prod.length} ${prod.length === 1 ? "prodavac" : "prodavaca"} · ${dog.length} ${dog.length === 1 ? "događaj" : "događaja"}</p>
      ${poKat.length ? `<div class="chips" style="margin-top:14px">${poKat.map(([k, n]) => `<a class="chip" href="/oglasi?grad=${encodeURIComponent(g)}&kat=${k.id}"><span class="dot" style="background:${k.boja}">${ikona(k.ikona)}</span>${k.naziv} <span class="muted">${n}</span></a>`).join("")}</div>` : ""}</section>
    <section class="section"><div class="section-head"><div><span class="eyebrow">Na prodaju</span><h2>Oglasi</h2></div>${l.length ? `<a href="/oglasi?grad=${encodeURIComponent(g)}">Filtriraj ${ikona("arrow", "sm")}</a>` : ""}</div>
      ${l.length ? mreža(l.slice(0, 12)) : prazno("tag", `Još nema oglasa iz grada ${esc(g)}. Budi prvi.`, "/dodaj", "Dodaj oglas")}</section>
    ${dog.length ? `<section class="section"><div class="section-head"><div><span class="eyebrow">Uživo</span><h2>Događaji</h2></div><a href="/dogadjaji">Svi događaji ${ikona("arrow", "sm")}</a></div>
      <ul class="sales-list panel">${dog.map((d) => `<li><span><b>${esc(d.naziv)}</b> <span class="muted small">· ${esc(d.mesto || "")}</span></span><span class="small">${new Date(d.pocetak).toLocaleDateString("sr-Latn-RS", { day: "numeric", month: "long" })}</span></li>`).join("")}</ul></section>` : ""}
    ${prod.length ? `<section class="section"><div class="section-head"><div><span class="eyebrow">Iz grada</span><h2>Prodavci</h2></div></div>
      <div class="sellers">${prod.map((p) => `<a class="seller-card" href="/prodavac/${encodeURIComponent(p.ime)}">${avatarHtml(p.ime)}
        <div><b>@${esc(p.ime)}</b><div class="small muted">${p.ocena ? `<span class="rating">${ikona("star")}${(+p.ocena).toFixed(1)}</span> · ` : ""}${p.prodato || 0} prodatih${p.proveren ? " · proveren" : ""}</div></div></a>`).join("")}</div></section>` : ""}
    ${traze.length ? `<section class="section"><div class="section-head"><div><span class="eyebrow">Neko traži</span><h2>Tražim u gradu ${esc(g)}</h2></div><a href="/trazim">Sve potrage ${ikona("arrow", "sm")}</a></div>
      <ul class="sales-list panel">${traze.map((t) => `<li><span><b>${esc(t.pojam)}</b> <span class="muted small">· @${esc(t.ko)}</span></span>${t.maxCena ? `<span class="small">do ${rsd(t.maxCena)}</span>` : ""}</li>`).join("")}</ul></section>` : ""}
    <p style="margin:8px 0 40px"><a class="link" href="/gradovi">${ikona("pin", "sm")} Svi gradovi</a></p>` };
};

// Demo: i demo prodavci dobijaju oznaku automatski (na serveru to radi api.js posle učitavanja)
Object.values(PRODAVCI).forEach((p) => { p.proveren ||= automatskiProveren(p); });

// Slika u formi za predmet: pregled odmah, smanjena na 900 px (otprema se tek pri slanju)
document.addEventListener("change", async (e) => {
  if (e.target.name !== "slikaFajl" || !e.target.closest("#predmetForm")) return;
  const f = e.target.form, fajl = e.target.files[0];
  if (!fajl) return;
  try {
    const url = await smanjiSliku(fajl, 900, 0.82);
    f.dataset.slika = url; delete f.dataset.bezSlike;
    const img = document.getElementById("predmetPregled"); img.src = url; img.hidden = false;
    f.querySelector("[data-ukloni-sliku]").hidden = false;
  } catch { toast("Ta slika ne može da se učita. Probaj JPG ili PNG.", "camera"); }
});
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-ukloni-sliku]");
  if (!b) return;
  const f = b.closest("form"), img = document.getElementById("predmetPregled");
  delete f.dataset.slika; f.dataset.bezSlike = "1"; img.hidden = true; img.removeAttribute("src"); b.hidden = true;
  f.slikaFajl.value = "";
});
