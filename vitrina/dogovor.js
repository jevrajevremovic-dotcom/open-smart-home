/* Geek Srbija: rezervacija oglasa, dogovor u poruci (broj pošiljke i potvrda prijema), „nosim na događaj“,
   fotografija za proveru, režim „na odmoru“ i uvoz/izvoz police (CSV, Discogs, BoardGameGeek). */

const mojId = () => SERVER?.korisnik?.id;
const kadSat = (ms) => new Date(ms).toLocaleString("sr-Latn-RS", { weekday: "short", day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" });
const MESECI_GEN = ["januara", "februara", "marta", "aprila", "maja", "juna", "jula", "avgusta", "septembra", "oktobra", "novembra", "decembra"];
// „8. decembra“ (godina samo ako nije tekuća)
const kadDan = (iso) => { const d = new Date(String(iso).length === 10 ? iso + "T12:00:00" : iso);
  return `${d.getDate()}. ${MESECI_GEN[d.getMonth()]}${d.getFullYear() !== new Date().getFullYear() ? ` ${d.getFullYear()}.` : ""}`; };
const danasISO = (plus = 0) => new Date(Date.now() + plus * 864e5).toLocaleDateString("sv-SE");
const rezervisanZaDrugog = (o) => !!o.rezervacija && o.rezervacija.za !== mojId() && o.prodavac !== ja();
const tekuciRazgovor = () => trenutna().split("?")[0].split("/")[2];

/* ---------------------------------------------------------------- rezervacija */
const bedzRezervacije = (o) => (o.rezervacija ? `<span class="badge b-rez">${ikona("clock")}${o.rezervacija.za === mojId() ? "Rezervisano za tebe" : "Rezervisano"}</span>` : "");

function rezervacijaPanel(o) {
  if (!o.rezervacija) return "";
  const r = o.rezervacija, d = `<b>${esc(kadSat(r.do))}</b>`;
  if (o.prodavac === ja()) return `<div class="rez-panel">${ikona("clock", "sm")}<span>Rezervisano za kupca do ${d}. Drugi kupci za to vreme ne mogu da šalju ponude.</span>
    <button type="button" class="btn btn-sm-o" data-ukini-rez="${o.id}">Ukini rezervaciju</button></div>`;
  if (r.za === mojId()) return `<div class="rez-panel za-mene">${ikona("check", "sm")}<span>Prodavac je rezervisao oglas <b>za tebe</b> do ${d}. Dogovorite plaćanje i preuzimanje u porukama.</span>
    <button type="button" class="btn btn-sm-o" data-ukini-rez="${o.id}">Odustajem</button></div>`;
  return `<div class="rez-panel">${ikona("clock", "sm")}<span>Oglas je rezervisan za drugog kupca do ${d}. Ako kupovina ne uspe, vraća se u prodaju. Sačuvaj ga da ga ne izgubiš iz vida.</span></div>`;
}

async function rezervisi(convId) {
  prikaziModal(`<form class="modal-box" id="rezForm" data-conv="${convId}" role="dialog" aria-modal="true" aria-labelledby="rezNaslov">
    <h3 id="rezNaslov">Rezerviši oglas za ovog kupca</h3>
    <p class="muted small">Za to vreme drugi kupci ne mogu da šalju ponude, a oglas ima oznaku „Rezervisano“. Posle isteka se sam vraća u prodaju.</p>
    <div class="seg seg-4" role="radiogroup" aria-label="Koliko dugo">${[[24, "1 dan"], [48, "2 dana"], [72, "3 dana"], [168, "7 dana"]].map(([h, t]) =>
      `<label><input type="radio" name="sati" value="${h}" ${h === 48 ? "checked" : ""}>${t}</label>`).join("")}</div>
    <div class="row" style="margin-top:16px"><button type="button" class="btn btn-ghost" data-close>Otkaži</button><button class="btn btn-primary" type="submit">${ikona("clock")}Rezerviši</button></div></form>`);
}

/* ---------------------------------------------------------------- dogovor u poruci */
const STATUS_DOGOVORA = { ceka: "Čeka potvrdu", dogovoren: "Dogovoreno", poslato: "Paket je poslat", primljeno: "Primljeno · prodaja završena",
  odbijen: "Odbijen", povucen: "Povučen", zamenjen: "Zamenjen novim predlogom", otkazan: "Otkazan" };
const pracenjePosiljke = (broj) => `https://www.posta.rs/lat/alati/pracenje-posiljke.aspx?broj=${encodeURIComponent(broj)}`;

function dogovorUPoruci(m, c) {
  const p = m.payload || {}, moj = m.sender_id === mojId(), kupac = c.buyer_id === mojId(), posta = p.nacin === "posta";
  const koraci = ["ceka", "dogovoren", ...(posta ? ["poslato"] : []), "primljeno"], i = koraci.indexOf(p.status);
  const imena = { ceka: "Predlog", dogovoren: "Dogovoreno", poslato: "Poslato", primljeno: "Primljeno" };
  const d = (korak, tekst, klasa = "btn-sm-o") => `<button type="button" class="btn ${klasa}" data-dogovor="${m.id}:${korak}">${tekst}</button>`;
  let dugmad = "";
  if (p.status === "ceka") dugmad = moj ? d("povuci", "Povuci") : d("prihvati", `${ikona("check", "sm")}Prihvati`, "btn-primary btn-sm") + d("odbij", "Odbij");
  else if (p.status === "dogovoren") dugmad = (!kupac && posta ? d("poslato", `${ikona("truck", "sm")}Upiši broj pošiljke`, "btn-primary btn-sm") : "")
    + (kupac ? d("primljeno", `${ikona("check", "sm")}${posta ? "Paket je stigao" : "Preuzeo sam"}`, "btn-primary btn-sm") : "") + d("otkazi", "Otkaži dogovor");
  else if (p.status === "poslato") dugmad = kupac ? d("primljeno", `${ikona("check", "sm")}Paket je stigao`, "btn-primary btn-sm") + d("otkazi", "Otkaži dogovor") : d("poslato", "Izmeni broj pošiljke");
  return `<div class="dogovor-box s-${esc(p.status)}"><span class="badge b-dogovor">${ikona("check")}Dogovor</span>
    <div class="dogovor-cena"><b class="num">${rsd(p.cena)}</b><span>${posta ? `${ikona("truck", "sm")}Slanje poštom` : `${ikona("pin", "sm")}Lično preuzimanje`} · do ${esc(kadDan(p.rok))}</span></div>
    ${p.napomena ? `<p>${esc(p.napomena)}</p>` : ""}
    ${i >= 0 ? `<ol class="dogovor-koraci" aria-label="Tok dogovora">${koraci.map((k, j) => `<li class="${j < i ? "gotovo" : j === i ? "sada" : ""}">${imena[k]}</li>`).join("")}</ol>`
      : `<span class="offer-status s-${esc(p.status)}">${STATUS_DOGOVORA[p.status] || ""}</span>`}
    ${p.posiljka ? `<p class="small posiljka">Broj pošiljke: <b>${esc(p.posiljka)}</b> · <a class="link" href="${pracenjePosiljke(p.posiljka)}" target="_blank" rel="noopener">Prati na posta.rs</a></p>` : ""}
    ${p.status === "ceka" && !moj ? `<p class="small muted">Kad prihvatiš, oglas se rezerviše za kupca. ${posta ? "Prodavac zatim upisuje broj pošiljke, a kupac potvrđuje prijem." : "Posle primopredaje kupac potvrđuje prijem."}</p>` : ""}
    ${dugmad ? `<div class="row offer-actions">${dugmad}</div>` : ""}</div>`;
}

function otvoriDogovor(c) {
  const o = nadjiOglas(c.listing_id);
  const prihvacena = [...c.poruke].reverse().find((m) => m.kind === "offer" && m.payload?.status === "prihvacena");
  const cena = prihvacena?.payload?.iznos || (o?.licitacija ? o.konacnaCena || trenutnaCena(o) : o?.cena) || "";
  const dostava = o?.dostava?.length ? o.dostava : ["posta", "licno"];
  prikaziModal(`<form class="modal-box" id="dogovorForm" data-conv="${c.id}" role="dialog" aria-modal="true" aria-labelledby="dogovorNaslov">
    <h3 id="dogovorNaslov">Predloži dogovor</h3>
    <p class="muted small">${esc(c.listing?.title || o?.naslov || "")}. Druga strana potvrđuje predlog jednim klikom, a dogovor ostaje zapisan u razgovoru.</p>
    <label class="field"><span>Cena (RSD)</span><input name="cena" type="number" min="1" step="1" required inputmode="numeric" value="${cena}"></label>
    <div class="field"><span id="nacinDogLbl">Preuzimanje</span><div class="seg" role="radiogroup" aria-labelledby="nacinDogLbl">
      <label><input type="radio" name="nacin" value="posta" ${dostava[0] === "posta" ? "checked" : ""}>${ikona("truck", "sm")}Slanje poštom</label>
      <label><input type="radio" name="nacin" value="licno" ${dostava[0] !== "posta" ? "checked" : ""}>${ikona("pin", "sm")}Lično</label></div></div>
    <label class="field"><span>Rok za slanje ili primopredaju</span><input name="rok" type="date" required min="${danasISO()}" max="${danasISO(30)}" value="${danasISO(3)}"></label>
    <label class="field"><span>Napomena <span class="muted small">(nije obavezno)</span></span><textarea name="napomena" rows="2" maxlength="300" placeholder="Plaćanje pouzećem, šaljem u utorak."></textarea></label>
    <p class="form-msg" id="dogovorMsg" role="alert"></p>
    <div class="row"><button type="button" class="btn btn-ghost" data-close>Otkaži</button><button class="btn btn-primary" type="submit">${ikona("check")}Pošalji predlog</button></div></form>`);
}

// Dugmad iznad polja za odgovor: dogovor (u razgovoru o oglasu) i rezervacija (samo prodavac, oglas sa fiksnom cenom)
function akcijeRazgovora(c) {
  if (!c.listing_id) return "";
  const o = nadjiOglas(c.listing_id), prodavac = c.seller_id === mojId();
  let rez = "";
  if (prodavac && o && !o.licitacija && (!o.status || o.status === "active")) {
    rez = o.rezervacija?.za === c.buyer_id ? `<button type="button" class="btn btn-sm-o" data-ukini-rez="${o.id}">${ikona("clock", "sm")}Ukini rezervaciju</button>`
      : !o.rezervacija ? `<button type="button" class="btn btn-sm-o" data-rezervisi="${c.id}">${ikona("clock", "sm")}Rezerviši za @${esc(c.sagovornik)}</button>` : "";
  }
  const odmor = PRODAVCI[c.sagovornik]?.odmor;
  // prodavac pre dogovora vidi kako su kupca ocenili drugi prodavci
  const kp = prodavac ? PRODAVCI[c.sagovornik] : null;
  const ocenaKupca = kp ? `<a class="small ocena-kupca" href="/prodavac/${encodeURIComponent(c.sagovornik)}#recenzije">${ikona("star", "sm")}${kp.kupacRecenzija ? `Kao kupac: ${kp.kupacOcena.toFixed(1)} (${kp.kupacRecenzija})` : "Još nema ocena kao kupac"}</a>` : "";
  return `<div class="nit-akcije">${ocenaKupca}${odmor ? `<span class="small odmor-napomena">${ikona("clock", "sm")}@${esc(c.sagovornik)} je na odmoru do ${esc(kadDan(odmor.do))}</span>` : ""}
    <button type="button" class="btn btn-sm-o" data-dogovor-novi="${c.id}">${ikona("check", "sm")}Predloži dogovor</button>${rez}</div>`;
}

/* ---------------------------------------------------------------- nosim na događaj */
const nosimNa = (o) => NOSI_NA.filter((x) => String(x.oglas) === String(o.id))
  .map((x) => nadjiTermin(x.dan ? `${x.dogadjaj}~${x.dan}` : x.dogadjaj)).filter((t) => t && datumDogadjaja(t.kraj) > new Date())
  .sort((a, b) => a.pocetak.localeCompare(b.pocetak));
const oglasiNaTerminu = (t) => NOSI_NA.filter((x) => x.dogadjaj === t.id && (x.dan || null) === (t.dan || null))
  .map((x) => nadjiOglas(x.oglas)).filter((o) => o && (!o.status || o.status === "active") && !blokiran(o.prodavac));

function nosimPanel(o) {
  const t = nosimNa(o)[0];
  if (!t) return "";
  return `<a class="panel shop-compare nosim" href="/dogadjaj/${t.kljuc}"><span class="si">${ikona("calendar")}</span>
    <span style="flex:1"><b>${o.prodavac === ja() ? "Nosiš ovo" : "Stiže"} na „${esc(t.naziv)}”</b><span class="small muted" style="display:block">${datumDogadjaja(t.pocetak).toLocaleDateString("sr-Latn-RS", { weekday: "long", day: "numeric", month: "long" })}, ${esc(t.grad)}${o.prodavac === ja() ? "" : " · napiši prodavcu da ti ga sačuva i preuzmi lično, bez slanja"}</span></span>${ikona("arrow")}</a>`;
}

function nosimLista(o) {
  const do60 = Date.now() + 60 * 864e5, nosi = new Set(nosimNa(o).map((t) => t.kljuc));
  const termini = sledeciDogadjaji().filter((t) => datumDogadjaja(t.pocetak) < do60).slice(0, 14);
  if (!termini.length) return `<p class="muted">U narednih 60 dana nema događaja u kalendaru. <a class="link" href="/dogadjaji">Predloži događaj</a></p>`;
  return `<ul class="nosim-lista">${termini.map((t) => { const on = nosi.has(t.kljuc);
    return `<li><button type="button" class="nosim-izbor ${on ? "on" : ""}" data-nosim="${esc(t.kljuc)}" aria-pressed="${on}">
      <span class="ev-date"><b>${datumDogadjaja(t.pocetak).getDate()}</b><span>${datumDogadjaja(t.pocetak).toLocaleDateString("sr-Latn-RS", { month: "short" })}</span></span>
      <span style="flex:1;min-width:0"><b>${esc(t.naziv)}</b><span class="small muted" style="display:block">${esc(t.grad)} · ${datumDogadjaja(t.pocetak).toLocaleDateString("sr-Latn-RS", { weekday: "long" })}</span></span>
      ${ikona(on ? "check" : "plus", "sm")}</button></li>`; }).join("")}</ul>`;
}
function otvoriNosim(o) {
  prikaziModal(`<div class="modal-box" id="nosimModal" data-oglas="${o.id}" role="dialog" aria-modal="true" aria-labelledby="nosimNaslov">
    <h3 id="nosimNaslov">Nosim na događaj</h3>
    <p class="muted small">Izaberi sajmove i berze na koje nosiš „${esc(o.naslov)}”. Oglas se pojavljuje na strani događaja, a ti na spisku prodavaca koji dolaze. Kupci ti pišu da im ga sačuvaš i preuzimaju lično.</p>
    <div id="nosimLista">${nosimLista(o)}</div>
    <div class="row" style="margin-top:14px"><button type="button" class="btn btn-primary" data-close>Gotovo</button></div></div>`);
}

/* ---------------------------------------------------------------- fotografija za proveru */
const CENA_ZA_PROVERU = 10000;
function proveraChip(o) {
  if (!o.provera) return "";
  return `<button type="button" class="provera-chip" data-provera-slika="${esc(o.provera.slika)}" title="Prodavac je slikao predmet sa papirićem na kome su korisničko ime i datum">
    ${ikona("camera", "sm")}Slikano za proveru · ${esc(new Date(o.provera.kad).toLocaleDateString("sr-Latn-RS", { day: "numeric", month: "short", year: "numeric" }))}</button>`;
}
function otvoriProveru(o) {
  const datum = new Date().toLocaleDateString("sr-Latn-RS");
  prikaziModal(`<div class="modal-box" id="proveraModal" data-oglas="${o.id}" role="dialog" aria-modal="true" aria-labelledby="proveraNaslov">
    <h3 id="proveraNaslov">Fotografija za proveru</h3>
    <p>Na papir napiši <b>@${esc(ja())}</b> i današnji datum <b>${esc(datum)}</b>, stavi ga pored predmeta i slikaj tako da se vide i predmet i papir.</p>
    <p class="muted small">Kupci tako vide da predmet zaista imaš. Oglas dobija oznaku „Slikano za proveru“ sa datumom otpremanja.${o.cena >= CENA_ZA_PROVERU ? "" : ` Najkorisnije je za oglase preko ${rsd(CENA_ZA_PROVERU)}.`}</p>
    ${o.provera ? `<figure class="provera-pregled"><img src="${esc(o.provera.slika)}" alt="Trenutna fotografija za proveru"><figcaption class="small muted">Otpremljeno ${esc(kadSat(o.provera.kad))}</figcaption></figure>` : ""}
    <p class="form-msg" id="proveraMsg" role="alert"></p>
    <div class="row" style="margin-top:12px">
      <label class="btn btn-primary">${ikona("camera")}${o.provera ? "Zameni fotografiju" : "Izaberi fotografiju"}<input type="file" accept="image/*" capture="environment" class="sr" data-provera-fajl="${o.id}"></label>
      ${o.provera ? `<button type="button" class="btn btn-ghost" data-provera-ukloni="${o.id}">${ikona("trash")}Ukloni</button>` : ""}
      <button type="button" class="btn btn-ghost" data-close>Zatvori</button></div></div>`);
}

/* ---------------------------------------------------------------- na odmoru */
function odmorPanel() {
  const od = PRODAVCI[ja()]?.odmor;
  if (od) return `<div class="panel odmor-panel aktivan">${ikona("clock")}<div style="flex:1"><b>Na odmoru si do ${esc(kadDan(od.do))}.</b>
      <span class="small muted" style="display:block">Oglasi su pauzirani i ne ističu, a ko ti piše dobija automatski odgovor${od.poruka ? `: „${esc(od.poruka)}”` : ""}.</span></div>
      <button type="button" class="btn btn-primary" data-odmor-kraj>Vrati se sada</button></div>`;
  return `<details class="panel odmor-panel"><summary><b>Idem na odmor</b> <span class="muted small">pauziraj sve oglase dok te nema</span></summary>
    <form id="odmorForm" class="odmor-forma">
      <div class="two"><label class="field" style="margin:0"><span class="small">Vraćam se</span><input name="do" type="date" required min="${danasISO()}" max="${danasISO(90)}" value="${danasISO(7)}"></label>
      <label class="field" style="margin:0"><span class="small">Poruka kupcima <span class="muted">(nije obavezno)</span></span><input name="poruka" maxlength="200" placeholder="Šaljem pakete kad se vratim."></label></div>
      <p class="help">Oglasi sa fiksnom cenom se sklanjaju iz pretrage, rok im stoji, a posle povratka se vraćaju sami. Licitacije teku normalno.</p>
      <button class="btn" type="submit">${ikona("clock")}Uključi odmor</button></form></details>`;
}

/* ---------------------------------------------------------------- uvoz i izvoz police */
function citajCsv(tekst) {
  tekst = tekst.replace(/^﻿/, "");
  const prviRed = tekst.slice(0, tekst.indexOf("\n") >>> 0);
  const sep = (prviRed.match(/;/g) || []).length > (prviRed.match(/,/g) || []).length ? ";" : ",";
  const redovi = []; let red = [], polje = "", navodnici = false;
  for (let i = 0; i < tekst.length; i++) {
    const z = tekst[i];
    if (navodnici) { if (z === '"') { if (tekst[i + 1] === '"') { polje += '"'; i++; } else navodnici = false; } else polje += z; }
    else if (z === '"') navodnici = true;
    else if (z === sep) { red.push(polje); polje = ""; }
    else if (z === "\n" || z === "\r") { if (z === "\r" && tekst[i + 1] === "\n") i++; red.push(polje); polje = ""; if (red.some((x) => x.trim())) redovi.push(red); red = []; }
    else polje += z;
  }
  red.push(polje); if (red.some((x) => x.trim())) redovi.push(red);
  const zaglavlje = (redovi.shift() || []).map((h) => h.trim());
  return redovi.map((r) => Object.fromEntries(zaglavlje.map((h, i) => [h, (r[i] ?? "").trim()])));
}
const stanjePloce = (s) => /^mint \(m\)|sealed/i.test(s) ? "Mint" : /near mint|nm|m-/i.test(s) ? "Mint" : /very good|vg/i.test(s) ? "Korišćeno" : /good|fair|poor|\bg\b|\bf\b|\bp\b/i.test(s) ? "Oštećeno" : "Korišćeno";
const nadjiKategoriju = (v) => { const x = String(v || "").toLowerCase().trim(); return KATEGORIJE.find((k) => k.id === x || k.naziv.toLowerCase() === x || k.naziv.toLowerCase().startsWith(x))?.id; };
const nadjiStanje = (v) => { const x = String(v || "").toLowerCase().trim(); return STANJA.find((s) => s.toLowerCase() === x) || (/novo|nov|sealed|neotvoren/.test(x) ? "Novo neotvoreno" : /mint|kao nov/.test(x) ? "Mint" : /ošteć|ostec|fali|damaged/.test(x) ? "Oštećeno" : "Korišćeno"); };

// Prepoznaje izvoz sa Discogsa (ploče), BoardGameGeeka (društvene igre) ili običnu tabelu (naziv, kategorija, stanje, nabavna cena)
function predmetiIzCsv(redovi, podrazumevanaKat) {
  const h = new Set(Object.keys(redovi[0] || {}).map((x) => x.toLowerCase()));
  const polje = (r, ...imena) => { for (const i of imena) { const k = Object.keys(r).find((x) => x.toLowerCase() === i); if (k && r[k]) return r[k]; } return ""; };
  let izvor, lista;
  if (h.has("artist") && h.has("title") && (h.has("release_id") || h.has("format"))) {
    izvor = "Discogs";
    lista = redovi.map((r) => { const f = polje(r, "format").split(",")[0]; return { naziv: `${polje(r, "artist")} – ${polje(r, "title")}${f ? ` (${f})` : ""}`, kat: "muzika", stanje: stanjePloce(polje(r, "collection media condition")) }; });
  } else if (h.has("objectname")) {
    izvor = "BoardGameGeek";
    lista = redovi.filter((r) => !h.has("own") || polje(r, "own") === "1").map((r) => ({ naziv: polje(r, "objectname"), kat: "drustvene", stanje: "Korišćeno",
      nabavna: /rsd|din/i.test(polje(r, "pp_currency")) ? Math.round(+polje(r, "pricepaid")) || null : null }));
  } else {
    izvor = "tabela";
    lista = redovi.map((r) => ({ naziv: polje(r, "naziv", "name", "title", "predmet", "objectname"), kat: nadjiKategoriju(polje(r, "kategorija", "category")) || podrazumevanaKat || undefined,
      stanje: nadjiStanje(polje(r, "stanje", "condition")), nabavna: Math.round(+String(polje(r, "nabavna", "nabavna_cena", "nabavna cena", "cena", "price", "purchase_price")).replace(/[^\d.]/g, "")) || null }));
  }
  const imam = new Set(kolekcija().map((s) => s.naziv.toLowerCase()));
  const vidjeno = new Set();
  lista = lista.map((s) => ({ ...s, naziv: s.naziv.replace(/\s+/g, " ").trim().slice(0, 90) }))
    .filter((s) => s.naziv.length >= 2 && !imam.has(s.naziv.toLowerCase()) && !vidjeno.has(s.naziv.toLowerCase()) && vidjeno.add(s.naziv.toLowerCase()));
  return { izvor, lista };
}

const MAX_POLICA = 500;
function otvoriUvoz(tekst, imeFajla) {
  let redovi;
  try { redovi = citajCsv(tekst); } catch { redovi = []; }
  if (!redovi.length) return toast("U fajlu nisam našao redove. Sačuvaj tabelu kao CSV i pokušaj ponovo.", "close");
  const { izvor, lista } = predmetiIzCsv(redovi, null);
  prikaziUvoz(izvor, lista, imeFajla);
}
function prikaziUvoz(izvor, lista, opis, dodatak = "") {
  const mesta = Math.max(0, MAX_POLICA - kolekcija().length);
  window.__uvoz = { izvor, lista: lista.slice(0, mesta) };
  const tabela = izvor === "tabela";
  prikaziModal(`<form class="modal-box wide" id="uvozForm" role="dialog" aria-modal="true" aria-labelledby="uvozNaslov">
    <h3 id="uvozNaslov">Uvoz na policu</h3>
    <p class="muted small">${esc(opis)} · prepoznato: <b>${izvor === "tabela" ? "obična tabela" : izvor}</b> · ${lista.length} ${lista.length % 10 === 1 && lista.length % 100 !== 11 ? "novi predmet" : [2, 3, 4].includes(lista.length % 10) && ![12, 13, 14].includes(lista.length % 100) ? "nova predmeta" : "novih predmeta"}${lista.length > mesta ? ` (staje još ${mesta}, polica ima najviše ${MAX_POLICA})` : ""}. Predmeti koje već imaš se preskaču.</p>
    ${tabela ? `<label class="field"><span>Kategorija za redove bez kategorije</span><select name="kat">${KATEGORIJE.map((k) => `<option value="${k.id}">${k.naziv}</option>`).join("")}</select></label>` : ""}
    ${dodatak}
    <ul class="uvoz-pregled">${lista.slice(0, 8).map((s) => `<li>${s.slika ? `<img src="${esc(s.mala || s.slika)}" alt="" loading="lazy" referrerpolicy="no-referrer">` : ""}<b>${esc(s.naziv)}</b><span class="small muted">${s.kat ? esc(kat(s.kat).naziv) + " · " : ""}${esc(s.stanje)}${s.nabavna ? ` · ${rsd(s.nabavna)}` : ""}</span></li>`).join("")}
      ${lista.length > 8 ? `<li class="muted small">i još ${lista.length - 8}…</li>` : ""}</ul>
    <label class="field check-inline"><input type="checkbox" name="javno" checked> Prikaži ih na javnom profilu</label>
    <p class="form-msg" id="uvozMsg" role="alert"></p>
    <div class="row"><button type="button" class="btn btn-ghost" data-close>Otkaži</button><button class="btn btn-primary" type="submit" ${lista.length && mesta ? "" : "disabled"}>${ikona("plus")}Dodaj ${Math.min(lista.length, mesta)} na policu</button></div></form>`);
}

function izveziPolicu() {
  const polje = (v) => /[",;\n]/.test(String(v ?? "")) ? `"${String(v).replace(/"/g, '""')}"` : String(v ?? "");
  const redovi = [["naziv", "kategorija", "stanje", "nabavna_cena", "javno"], ...kolekcija().map((s) => [s.naziv, kat(s.kat).naziv, s.stanje, s.nabavna ?? "", s.javno === false ? "ne" : "da"])];
  const blob = new Blob(["﻿" + redovi.map((r) => r.map(polje).join(",")).join("\r\n")], { type: "text/csv;charset=utf-8" });
  const a = Object.assign(document.createElement("a"), { href: URL.createObjectURL(blob), download: `polica-${ja() || "geek-srbija"}-${danasISO()}.csv` });
  document.body.append(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(a.href), 5000);
  toast(`Izvezeno ${kolekcija().length} predmeta`, "check");
}

// Uvoz sa BGG-a po korisničkom imenu radi samo kad server ima BGG token (bgg.php?status)
let bggAktivan = null;
function proveriBgg() {
  if (bggAktivan !== null || !SERVER) return;
  bggAktivan = false;
  fetch("/bgg.php?status").then((r) => (r.ok ? r.json() : {})).then((d) => {
    bggAktivan = !!d.aktivno;
    if (bggAktivan && trenutna().startsWith("/kolekcija")) { const y = scrollY; ruta(); scrollTo(0, y); }
  }).catch(() => {});
}
function otvoriBggUvoz() {
  prikaziModal(`<form class="modal-box" id="bggForm" role="dialog" aria-modal="true" aria-labelledby="bggNaslov">
    <h3 id="bggNaslov">Uvoz sa BoardGameGeek-a</h3>
    <p class="muted small">Upiši svoje korisničko ime sa BGG-a. Uvoze se igre označene kao „Owned“, sa slikama kutija. Kolekcija na BGG-u mora biti javna.</p>
    <label class="field"><span>BGG korisničko ime</span><input name="korisnik" required minlength="2" maxlength="40" autocomplete="off" value="${esc(store.get("bggIme", ""))}"></label>
    <label class="field check-inline"><input type="checkbox" name="prosirenja"> Uvezi i proširenja (expansions)</label>
    <p class="form-msg" id="bggMsg" role="status"></p>
    <p class="small muted">Podaci i slike: <a class="link" href="https://boardgamegeek.com" target="_blank" rel="noopener">BoardGameGeek</a></p>
    <div class="row"><button type="button" class="btn btn-ghost" data-close>Otkaži</button><button class="btn btn-primary" type="submit">${ikona("search")}Pronađi igre</button></div></form>`);
}
async function bggKolekcija(ime, msg) {
  for (let i = 0; i < 10; i++) {
    const r = await fetch(`/bgg.php?korisnik=${encodeURIComponent(ime)}`);
    const d = await r.json().catch(() => ({}));
    if (r.status === 202 || d.status === "ceka") { msg.textContent = `BGG priprema spisak igara… (${i + 1})`; await new Promise((ok) => setTimeout(ok, 3000)); continue; }
    if (!r.ok || d.status !== "ok") throw new Error(d.poruka || "BGG ne odgovara. Pokušaj kasnije.");
    return d.igre || [];
  }
  throw new Error("BGG još priprema spisak. Pokušaj ponovo za minut.");
}

const uvozIzvozHtml = () => (proveriBgg(), `<div class="uvoz-izvoz">
  ${bggAktivan ? `<button type="button" class="btn btn-sm-o" data-bgg-uvoz>${ikona("dice", "sm")}Uvezi sa BGG-a</button>` : ""}
  <label class="btn btn-sm-o">${ikona("upload", "sm")}Uvezi CSV<input type="file" accept=".csv,text/csv" class="sr" data-uvoz-police></label>
  ${kolekcija().length ? `<button type="button" class="btn btn-sm-o" data-izvoz-police>${ikona("arrow", "sm")}Izvezi CSV</button>` : ""}
  <span class="small muted">Radi sa izvozom kolekcije sa Discogsa i BoardGameGeeka, ili sa tabelom (naziv, kategorija, stanje, nabavna cena).</span></div>`);

/* ---------------------------------------------------------------- događaji (klik, slanje) */
document.addEventListener("click", async (e) => {
  const t = e.target;
  const rez = t.closest("[data-rezervisi]");
  if (rez) return rezervisi(rez.dataset.rezervisi);
  const ukini = t.closest("[data-ukini-rez]");
  if (ukini) {
    const o = nadjiOglas(ukini.dataset.ukiniRez);
    if (!confirm(o?.prodavac === ja() ? "Ukinuti rezervaciju? Oglas se vraća u prodaju." : "Odustaješ od rezervacije? Oglas se vraća u prodaju.")) return;
    ukini.disabled = true;
    try { await SERVER.rpc("ukini_rezervaciju", { p_id: +ukini.dataset.ukiniRez }); await SERVER.osveziOglas(ukini.dataset.ukiniRez); toast("Rezervacija je ukinuta", "check");
      trenutna().startsWith("/poruke/") ? otvoriRazgovor(tekuciRazgovor()) : prerender(); }
    catch (err) { toast(porukaGreske(err), "close"); ukini.disabled = false; }
    return;
  }
  const novi = t.closest("[data-dogovor-novi]");
  if (novi) { const c = razgovoriKes?.find((x) => String(x.id) === novi.dataset.dogovorNovi); if (c) otvoriDogovor(c); return; }
  const korak = t.closest("[data-dogovor]");
  if (korak) {
    const [id, k] = korak.dataset.dogovor.split(":");
    if (k === "poslato") {
      return prikaziModal(`<form class="modal-box" id="posiljkaForm" data-poruka="${id}" role="dialog" aria-modal="true" aria-labelledby="posiljkaNaslov">
        <h3 id="posiljkaNaslov">Broj pošiljke</h3><p class="muted small">Upiši broj sa potvrde (Post Express počinje sa PE i završava se sa RS). Kupac dobija obaveštenje i može da prati paket.</p>
        <label class="field"><span>Broj pošiljke</span><input name="broj" required minlength="6" maxlength="40" autocomplete="off" placeholder="PE123456789RS" style="text-transform:uppercase"></label>
        <p class="form-msg" id="posiljkaMsg" role="alert"></p>
        <div class="row"><button type="button" class="btn btn-ghost" data-close>Otkaži</button><button class="btn btn-primary" type="submit">${ikona("truck")}Sačuvaj</button></div></form>`);
    }
    const pitanja = { primljeno: "Potvrđuješ da je predmet stigao i da je u redu? Oglas se označava kao prodat i prodavac dobija ocenu od tebe kad je ostaviš.",
      otkazi: "Otkazati dogovor? Rezervacija oglasa se ukida.", odbij: "Odbiti predlog dogovora?" };
    if (pitanja[k] && !confirm(pitanja[k])) return;
    korak.disabled = true;
    try {
      await SERVER.rpc("dogovor_korak", { p_poruka: +id, p_korak: k });
      const c = razgovoriKes?.find((x) => String(x.id) === tekuciRazgovor());
      if (c?.listing_id) await SERVER.osveziOglas(c.listing_id);
      toast({ prihvati: "Dogovor je prihvaćen", odbij: "Predlog je odbijen", povuci: "Predlog je povučen", primljeno: "Prijem je potvrđen. Hvala!", otkazi: "Dogovor je otkazan" }[k] || "Sačuvano", "check");
      await otvoriRazgovor(tekuciRazgovor());
      if (k === "primljeno" && c) { delete OCENE_SAGOVORNIKA[PRODAVCI[c.sagovornik]?.id]; setTimeout(() => otvoriOcenu(c.sagovornik, c.listing_id), 700); }
    } catch (err) { toast(porukaGreske(err), "close"); korak.disabled = false; }
    return;
  }
  const nosim = t.closest("[data-nosim-otvori]");
  if (nosim) { const o = nadjiOglas(nosim.dataset.nosimOtvori); if (o) otvoriNosim(o); return; }
  const izbor = t.closest("[data-nosim]");
  if (izbor) {
    const box = izbor.closest("#nosimModal"), o = nadjiOglas(box.dataset.oglas), [ev, dan] = izbor.dataset.nosim.split("~"), on = izbor.getAttribute("aria-pressed") === "true";
    izbor.disabled = true;
    try {
      await SERVER.rpc("nosim_na_dogadjaj", { p_listing: +o.id, p_dogadjaj: ev, p_dan: dan || null, p_nosim: !on });
      const i = NOSI_NA.findIndex((x) => String(x.oglas) === String(o.id) && x.dogadjaj === ev && (x.dan || null) === (dan || null));
      if (on && i >= 0) NOSI_NA.splice(i, 1);
      if (!on && i < 0) NOSI_NA.push({ dogadjaj: ev, dan: dan || null, oglas: o.id });
      if (!on && !PRODAJU_NA.some((x) => x.dogadjaj === ev && (x.dan || null) === (dan || null) && x.ime === ja())) PRODAJU_NA.push({ dogadjaj: ev, dan: dan || null, ime: ja(), napomena: null });
      document.getElementById("nosimLista").innerHTML = nosimLista(o);
      toast(on ? "Skinuto sa događaja" : "Oglas je na spisku za događaj", "calendar");
    } catch (err) { toast(porukaGreske(err), "close"); izbor.disabled = false; }
    return;
  }
  const pr = t.closest("[data-provera-otvori]");
  if (pr) { const o = nadjiOglas(pr.dataset.proveraOtvori); if (o) otvoriProveru(o); return; }
  const ps = t.closest("[data-provera-slika]");
  if (ps) return prikaziModal(`<div class="modal-box wide" role="dialog" aria-modal="true" aria-label="Fotografija za proveru"><img class="provera-velika" src="${esc(ps.dataset.proveraSlika)}" alt="Predmet sa papirićem na kome su korisničko ime prodavca i datum">
    <p class="small muted">Prodavac je slikao predmet sa papirićem na kome su korisničko ime i datum. Datum na oznaci je dan kada je fotografija otpremljena.</p><div class="row"><button type="button" class="btn" data-close>Zatvori</button></div></div>`);
  const pu = t.closest("[data-provera-ukloni]");
  if (pu) {
    const o = nadjiOglas(pu.dataset.proveraUkloni);
    pu.disabled = true;
    try { await SERVER.postaviProveru(o.id, null, o.provera?.put); zatvoriModal(); toast("Fotografija za proveru je uklonjena", "trash"); prerender(); }
    catch (err) { toast(porukaGreske(err), "close"); pu.disabled = false; }
    return;
  }
  if (t.closest("[data-odmor-kraj]")) {
    t.closest("[data-odmor-kraj]").disabled = true;
    try { const n = await SERVER.rpc("zavrsi_odmor", {}); await Promise.all([SERVER.ucitajProdavce(), SERVER.ucitajOglase()]); toast(`Dobrodošao nazad! ${n ? `Vraćeno ${n} ${n === 1 ? "oglas" : "oglasa"}.` : ""}`, "check"); ruta(); }
    catch (err) { toast(porukaGreske(err), "close"); }
    return;
  }
  if (t.closest("[data-izvoz-police]")) return izveziPolicu();
  if (t.closest("[data-bgg-uvoz]")) return otvoriBggUvoz();
});

document.addEventListener("change", async (e) => {
  const f = e.target;
  if (f.matches?.("[data-provera-fajl]") && f.files?.[0]) {
    const o = nadjiOglas(f.dataset.proveraFajl), msg = document.getElementById("proveraMsg");
    msg.textContent = "Otpremam…";
    try { await SERVER.postaviProveru(o.id, await smanjiSliku(f.files[0], 1400, 0.82), o.provera?.put); zatvoriModal(); toast("Oglas ima oznaku „Slikano za proveru“", "camera"); prerender(); }
    catch (err) { msg.textContent = porukaGreske(err); }
  } else if (f.matches?.("[data-uvoz-police]") && f.files?.[0]) {
    const fajl = f.files[0]; f.value = "";
    if (fajl.size > 3e6) return toast("Fajl je veći od 3 MB", "close");
    otvoriUvoz(await fajl.text(), fajl.name);
  }
});

document.addEventListener("submit", async (e) => {
  const f = e.target;
  if (f.id === "rezForm") {
    e.preventDefault();
    const b = f.querySelector("[type=submit]"); b.disabled = true;
    try {
      const c = razgovoriKes?.find((x) => String(x.id) === f.dataset.conv);
      await SERVER.rpc("rezervisi_oglas", { p_razgovor: +f.dataset.conv, p_sati: +f.sati.value });
      if (c?.listing_id) await SERVER.osveziOglas(c.listing_id);
      zatvoriModal(); toast("Oglas je rezervisan", "clock"); otvoriRazgovor(f.dataset.conv);
    } catch (err) { toast(porukaGreske(err), "close"); b.disabled = false; }
  } else if (f.id === "dogovorForm") {
    e.preventDefault();
    const b = f.querySelector("[type=submit]"); b.disabled = true;
    try {
      await SERVER.rpc("predlozi_dogovor", { p_razgovor: +f.dataset.conv, p_cena: +f.cena.value, p_nacin: f.nacin.value, p_rok: f.rok.value, p_napomena: f.napomena.value.trim() || null });
      zatvoriModal(); toast("Predlog dogovora je poslat", "check"); otvoriRazgovor(f.dataset.conv);
    } catch (err) { document.getElementById("dogovorMsg").textContent = porukaGreske(err); b.disabled = false; }
  } else if (f.id === "posiljkaForm") {
    e.preventDefault();
    const b = f.querySelector("[type=submit]"); b.disabled = true;
    try { await SERVER.rpc("dogovor_korak", { p_poruka: +f.dataset.poruka, p_korak: "poslato", p_posiljka: f.broj.value });
      zatvoriModal(); toast("Broj pošiljke je poslat kupcu", "truck"); otvoriRazgovor(tekuciRazgovor()); }
    catch (err) { document.getElementById("posiljkaMsg").textContent = porukaGreske(err); b.disabled = false; }
  } else if (f.id === "odmorForm") {
    e.preventDefault();
    const b = f.querySelector("[type=submit]"); b.disabled = true;
    try { await SERVER.rpc("postavi_odmor", { p_do: f.do.value, p_poruka: f.poruka.value.trim() || null });
      await Promise.all([SERVER.ucitajProdavce(), SERVER.ucitajOglase()]); toast("Odmor je uključen. Oglasi su pauzirani.", "clock"); ruta(); }
    catch (err) { toast(porukaGreske(err), "close"); b.disabled = false; }
  } else if (f.id === "bggForm") {
    e.preventDefault();
    const b = f.querySelector("[type=submit]"), msg = document.getElementById("bggMsg"), ime = f.korisnik.value.trim(), sa = f.prosirenja.checked;
    b.disabled = true; msg.textContent = "Tražim…";
    try {
      const igre = (await bggKolekcija(ime, msg)).filter((g) => sa || !g.prosirenje);
      store.set("bggIme", ime);
      const imam = new Set(kolekcija().map((s) => s.naziv.toLowerCase()));
      const lista = igre.map((g) => ({ naziv: g.naziv.slice(0, 90), kat: "drustvene", stanje: "Korišćeno", slika: g.slika || g.mala || undefined, mala: g.mala, izvorSlike: "BoardGameGeek" }))
        .filter((s) => s.naziv.length >= 2 && !imam.has(s.naziv.toLowerCase()));
      if (!lista.length) { msg.textContent = igre.length ? "Sve igre sa BGG-a su već na tvojoj polici." : "Na BGG-u nema igara označenih kao „Owned“ (ili kolekcija nije javna)."; b.disabled = false; return; }
      prikaziUvoz("BoardGameGeek", lista, `@${ime} na BGG-u`, `<p class="small muted">Podaci i slike: <a class="link" href="https://boardgamegeek.com/collection/user/${encodeURIComponent(ime)}" target="_blank" rel="noopener">BoardGameGeek</a>. Stanje je „Korišćeno“, promeni ga posle na polici ako treba.</p>`);
    } catch (err) { msg.textContent = err.message || porukaGreske(err); b.disabled = false; }
  } else if (f.id === "uvozForm") {
    e.preventDefault();
    const u = window.__uvoz; if (!u) return;
    const b = f.querySelector("[type=submit]"); b.disabled = true; b.lastChild.textContent = "Dodajem…";
    const javno = f.javno.checked, katBez = f.kat?.value || "drustvene", t0 = Date.now();
    const novi = u.lista.map((s, i) => ({ id: "k" + (t0 + i), naziv: s.naziv, kat: s.kat || katBez, stanje: s.stanje, nabavna: s.nabavna ?? null, javno,
      ...(s.slika ? { slika: s.slika, izvorSlike: s.izvorSlike || "BoardGameGeek" } : {}) }));
    try { await store.set("kolekcija", [...kolekcija(), ...novi]); zatvoriModal(); toast(`Dodato na policu: ${novi.length}`, "shelf"); ruta(); }
    catch (err) { document.getElementById("uvozMsg").textContent = porukaGreske(err); b.disabled = false; }
  }
});

// Oglas pauziran dok je prodavac na odmoru
function pauziranPanel(o) {
  const od = PRODAVCI[o.prodavac]?.odmor;
  if (o.prodavac === ja()) return `<div class="rez-panel">${ikona("clock", "sm")}<span>Oglas je pauziran dok si na odmoru. Vraća se u prodaju kad se vratiš, a rok oglasa za to vreme stoji.</span>
    <a class="btn btn-sm-o" href="/prijava">Podešavanja odmora</a></div>`;
  return `<div class="rez-panel">${ikona("clock", "sm")}<span>Prodavac je na odmoru${od ? ` do <b>${esc(kadDan(od.do))}</b>` : ""}. Oglas je pauziran i vraća se u prodaju kad se vrati.${od?.poruka ? ` „${esc(od.poruka)}”` : ""} Sačuvaj ga da ga ne izgubiš iz vida.</span></div>`;
}
