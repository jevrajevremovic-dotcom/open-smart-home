// Nalog i poruke (rade samo kada je sajt povezan sa Supabase-om).
"use strict";

/* ---------- prijava, registracija, nalog ---------- */
RUTE.prijava = (_, params) => {
  if (!SERVER) return { naslov: "Prijava", html: `<section class="section">${prazno("user", "Nalozi rade tek kada je sajt povezan sa serverom. U demo verziji sve se čuva u ovom pregledaču.", "/", "Početna")}</section>` };
  const posle = params.get("posle") || "/";
  if (SERVER.korisnik) return nalogStrana(SERVER.korisnik, params.get("t") || "pregled");
  const registracija = params.get("r") === "1", pp = encodeURIComponent(posle);
  const lozinka = (ime, auto) => `<div class="au-lozinka"><input name="password" id="${ime}" type="password" required minlength="6" autocomplete="${auto}" ${auto === "new-password" ? 'placeholder="bar 6 znakova"' : ""}><button type="button" data-prikazi-lozinku="${ime}">Prikaži</button></div>`;
  return { naslov: registracija ? "Napravi nalog" : "Prijava", html: `<section class="form au">
    <h1 class="sr">${registracija ? "Napravi nalog" : "Prijava"}</h1>
    <div class="au-raspored">
      <div class="au-kartica">
        <nav class="au-tabovi" aria-label="Prijava ili novi nalog">
          <a href="/prijava?posle=${pp}" ${registracija ? "" : 'aria-current="page"'}>Prijavi se</a>
          <a href="/prijava?r=1&posle=${pp}" ${registracija ? 'aria-current="page"' : ""}>Novi nalog</a></nav>
        <form class="au-telo" id="authForm" data-r="${registracija ? 1 : 0}" data-posle="${esc(posle)}" data-korak="1" novalidate>
          ${razlogPrijave(posle) ? `<p class="au-razlog">${ikona("user", "sm")}<span>${razlogPrijave(posle)}</span></p>` : ""}
          <div class="au-google" id="googleMesto" hidden><button type="button" class="btn btn-block au-google-dugme" data-google>${GOOGLE_LOGO}Nastavi sa Google-om</button><div class="au-ili">ili ${registracija ? "napravi nalog e-mailom" : "e-mailom i lozinkom"}</div></div>
        ${registracija ? `
          <div class="au-koraci" aria-hidden="true"><span class="on">1. Nalog</span><span data-korak-oznaka="2">2. O tebi</span></div>
          <div class="au-korak" data-korak-deo="1">
            <label class="field"><span>E-mail</span><input name="email" type="email" required autocomplete="email" placeholder="ime@primer.rs"></label>
            <div class="field"><span><label for="authLozinka">Lozinka</label></span>${lozinka("authLozinka", "new-password")}</div>
            <label class="field"><span>Korisničko ime</span><input name="username" required pattern="[a-z0-9_]{3,24}" maxlength="24" autocomplete="nickname" autocapitalize="none" autocorrect="off" spellcheck="false" placeholder="zagor_fan">
              <span class="help"><b class="au-ime-status" id="imeStatus" aria-live="polite"></b>Mala slova, brojevi i donja crta. Ovo ime vide svi.</span></label>
            <button class="btn btn-primary btn-block" type="button" data-au-dalje>Dalje ${ikona("arrow", "sm")}</button>
          </div>
          <div class="au-korak" data-korak-deo="2">
            <p class="small muted">Ime i telefon su privatni. Biraš šta drugi vide, a sve možeš da promeniš kasnije u nalogu.</p>
            <div class="two au-dva"><label class="field"><span>Ime i prezime</span><input name="full_name" required maxlength="80" autocomplete="name" placeholder="Marko Marković"></label>
              <label class="field"><span>Telefon <span class="muted small">(nije obavezno)</span></span><input name="phone" type="tel" maxlength="20" autocomplete="tel" inputmode="tel" placeholder="064 123 4567"></label></div>
            <label class="field"><span>Grad</span><select name="city"><option value="">Nije izabran</option>${GRADOVI.map((g) => `<option>${g}</option>`).join("")}</select></label>
            <label class="nf-prekidac"><input type="checkbox" name="show_name"><span><b>Prikaži ime i prezime</b><small>Na profilu i oglasima</small></span></label>
            <label class="nf-prekidac"><input type="checkbox" name="show_phone"><span><b>Prikaži telefon</b><small>Samo prijavljenim korisnicima, sa dugmadima za Viber i WhatsApp</small></span></label>
            ${turnstileHtml()}
            <p class="small muted">Pravljenjem naloga prihvataš <a class="link" href="/uslovi" target="_blank">Pravila korišćenja</a> i <a class="link" href="/privatnost" target="_blank">Politiku privatnosti</a>.</p>
            <div class="two au-dva"><button class="btn btn-ghost" type="button" data-au-nazad>${ikona("left", "sm")}Nazad</button><button class="btn btn-primary" type="submit">Napravi nalog</button></div>
          </div>` : `
          <label class="field"><span>E-mail</span><input name="email" type="email" required autocomplete="email" placeholder="ime@primer.rs"></label>
          <div class="field"><span class="au-red"><label for="authLozinka">Lozinka</label><button type="button" class="au-zaboravio" data-zaboravio>Zaboravio si lozinku?</button></span>${lozinka("authLozinka", "current-password")}</div>
          ${turnstileHtml()}
          <button class="btn btn-primary btn-block" type="submit">Prijavi se</button>
          <div class="au-ili">ili</div>
          <button class="btn btn-ghost btn-block" type="button" data-magic>${ikona("message")}Pošalji mi link na e-mail</button>
          <p class="small muted" style="text-align:center">Nemaš nalog? <a class="link" href="/prijava?r=1&posle=${pp}">Napravi ga za minut</a></p>`}
          <p class="form-msg" id="authMsg" role="alert"></p>
        </form>
      </div>
      <aside class="au-zasto"><span class="eyebrow">Zašto nalog</span><h2>Pijaca za kolekcionare, besplatno</h2>
        <ul>
          <li>${ikona("gavel")}<span><b>Licitiraj</b><small>Automatska ponuda licitira umesto tebe do iznosa koji zadaš</small></span></li>
          <li>${ikona("message")}<span><b>Piši prodavcima</b><small>Ponude, dogovor i broj pošiljke na jednom mestu</small></span></li>
          <li>${ikona("bell")}<span><b>Prati šta tražiš</b><small>Obaveštenje kad se pojavi broj koji ti fali</small></span></li>
          <li>${ikona("shelf")}<span><b>Pokaži kolekciju</b><small>Polica, serijali i procena vrednosti</small></span></li>
        </ul></aside>
    </div></section>`, posle: () => { pokreniTurnstile(); SERVER.googleUkljucen().then((da) => { const m = document.getElementById("googleMesto"); if (m) m.hidden = !da; }); } };
};
// Zašto ga je sajt poslao na prijavu (po strani na koju se vraća)
const razlogPrijave = (posle) => ([[/^\/oglas\//, "Prijavi se da pišeš prodavcu ili pošalješ ponudu. Vraćamo te na isti oglas."], [/^\/dodaj/, "Prijavi se da objaviš oglas. Nacrt te čeka."],
  [/^\/trazim/, "Prijavi se da sačuvaš potragu. Javićemo ti čim se pojavi to što tražiš."], [/^\/forum/, "Prijavi se da pišeš na forumu."], [/^\/dogadja/, "Prijavi se da označiš da dolaziš."]].find(([re]) => re.test(posle)) || [])[1] || "";
const GOOGLE_LOGO = `<svg class="ico" viewBox="0 0 48 48" aria-hidden="true" focusable="false"><path fill="#FFC107" d="M43.6 20.5H42V20H24v8h11.3C33.7 32.7 29.2 36 24 36c-6.6 0-12-5.4-12-12s5.4-12 12-12c3.1 0 5.8 1.2 7.9 3.1l5.7-5.7C34 6.1 29.3 4 24 4 12.9 4 4 12.9 4 24s8.9 20 20 20 20-8.9 20-20c0-1.3-.1-2.4-.4-3.5z"/><path fill="#FF3D00" d="m6.3 14.7 6.6 4.8C14.7 15.1 19 12 24 12c3.1 0 5.8 1.2 7.9 3.1l5.7-5.7C34 6.1 29.3 4 24 4 16.3 4 9.7 8.3 6.3 14.7z"/><path fill="#4CAF50" d="M24 44c5.2 0 9.9-2 13.4-5.2l-6.2-5.2C29.2 35.1 26.7 36 24 36c-5.2 0-9.6-3.3-11.3-7.9l-6.5 5C9.5 39.6 16.2 44 24 44z"/><path fill="#1976D2" d="M43.6 20.5H42V20H24v8h11.3c-.8 2.2-2.2 4.2-4.1 5.6l6.2 5.2C37 39.2 44 34 44 24c0-1.3-.1-2.4-.4-3.5z"/></svg>`;
document.addEventListener("click", async (e) => {
  const b = e.target.closest("[data-google]");
  if (!b || !SERVER) return;
  b.disabled = true;
  try { await SERVER.prijavaGoogle(document.getElementById("authForm")?.dataset.posle || "/"); } // na početnu, ili nazad na oglas ako je prijava krenula odatle
  catch (err) { b.disabled = false; const m = document.getElementById("authMsg"); if (m) { m.className = "form-msg"; m.textContent = porukaGreske(err); } }
});

// Moj nalog: zaglavlje, bočni meni i jedan odeljak na ekranu (/nalog?t=…; stara /prijava?t=… radi isto)
RUTE.nalog = (d, params) => RUTE.prijava(d, params);
const NALOG_ODELJCI = [
  ["Moje", [["pregled", "home", "Pregled"], ["oglasi", "tag", "Moji oglasi"], ["polica", "shelf", "Polica i serijali"]]],
  ["Podešavanja", [["profil", "user", "Profil"], ["privatnost", "shield", "Kontakt i privatnost"], ["obavestenja", "bell", "Obaveštenja"], ["odmor", "clock", "Odmor"], ["nalog", "lock", "Lozinka i nalog"]]],
];
// Nalog napravljen preko Google-a dobija privremeno ime (kolekcionar_xxxxxxxx): prvo se bira pravo
const privremenoIme = (ime) => /^kolekcionar_[0-9a-f]{8}$/.test(ime || "");
function predlogImena(k) {
  const izvor = k.googleIme || (k.email || "").split("@")[0] || "";
  let s = izvor.toLowerCase().replace(/đ/g, "dj").normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[^a-z0-9]+/g, "_").replace(/^_+|_+$/g, "").slice(0, 20);
  if (s.length < 3) s = "kolekcionar";
  let ime = s, n = 2;
  while (PRODAVCI[ime] && n < 100) ime = `${s.slice(0, 20)}${n++}`;
  return ime;
}
function dovrsiProfil(k) {
  return { naslov: "Dobrodošao", html: `<section class="form au"><div class="au-kartica" style="max-width:520px;margin:0 auto">
    <div class="au-telo"><span class="eyebrow">${ikona("user", "sm")} Još jedan korak</span><h1 style="margin:0">Izaberi korisničko ime</h1>
      <p class="muted">Prijavio si se preko Google-a${k.googleIme ? ` kao <b>${esc(k.googleIme)}</b>` : ""}. Ime i prezime su privatni. Korisničko ime vide svi na oglasima i u porukama.</p>
      <form id="dovrsiForm" class="au-korak" novalidate>
        <label class="field"><span>Korisničko ime</span><input name="username" required pattern="[a-z0-9_]{3,24}" maxlength="24" autocapitalize="none" autocorrect="off" spellcheck="false" value="${esc(predlogImena(k))}">
          <span class="help"><b class="au-ime-status" id="imeStatus" aria-live="polite"></b>Mala slova, brojevi i donja crta. Kasnije možeš da ga promeniš u nalogu.</span></label>
        <div class="two au-dva"><label class="field"><span>Grad <span class="muted small">(nije obavezno)</span></span><select name="city"><option value="">Nije izabran</option>${GRADOVI.map((g) => `<option ${k.grad === g ? "selected" : ""}>${g}</option>`).join("")}</select></label>
          <label class="field"><span>Telefon <span class="muted small">(nije obavezno)</span></span><input name="phone" type="tel" maxlength="20" autocomplete="tel" inputmode="tel" placeholder="064 123 4567" value="${esc(k.telefon || "")}"></label></div>
        <p class="small muted">Nastavkom prihvataš <a class="link" href="/uslovi" target="_blank">Pravila korišćenja</a> i <a class="link" href="/privatnost" target="_blank">Politiku privatnosti</a>.</p>
        <p class="form-msg" id="dovrsiMsg" role="alert"></p>
        <button class="btn btn-primary btn-block" type="submit">${ikona("check")}Sačuvaj i nastavi</button>
      </form></div></div></section>`, posle: () => document.querySelector("#dovrsiForm [name=username]")?.dispatchEvent(new Event("input", { bubbles: true })) };
}
document.addEventListener("submit", async (e) => {
  const f = e.target;
  if (f.id !== "dovrsiForm") return;
  e.preventDefault();
  const d = Object.fromEntries(new FormData(f)), msg = document.getElementById("dovrsiMsg"), k = SERVER.korisnik;
  const ime = (d.username || "").trim();
  if (!/^[a-z0-9_]{3,24}$/.test(ime) || privremenoIme(ime)) { msg.textContent = "Korisničko ime: 3–24 znaka, samo mala slova (bez č, ć, š, ž, đ), brojevi i donja crta."; f.username.focus(); return; }
  if (PRODAVCI[ime] && PRODAVCI[ime].id !== k.id) { msg.textContent = "To korisničko ime je zauzeto."; f.username.focus(); return; }
  const tel = (d.phone || "").trim();
  if (tel && !TELEFON_RE.test(tel)) { msg.textContent = "Broj telefona nije ispravan (npr. 064 123 4567)."; f.phone.focus(); return; }
  const dugme = f.querySelector("[type=submit]"); dugme.disabled = true;
  try {
    await SERVER.sacuvajProfil({ username: ime, city: d.city || null }, undefined, { full_name: k.imePrezime || k.googleIme || null, phone: tel || null, show_name: k.prikaziIme, show_phone: k.prikaziTelefon });
    toast(`Zdravo, @${ime}`, "user");
    let posle = "/"; try { posle = sessionStorage.getItem("gs.posle") || "/"; sessionStorage.removeItem("gs.posle"); } catch { /* početna */ }
    idiNa(posle.startsWith("/prijava") ? "/" : posle);
  } catch (err) { msg.textContent = /duplicate|unique/i.test(err.message) ? "To korisničko ime je zauzeto." : porukaGreske(err); dugme.disabled = false; }
});

function nalogStrana(k, t) {
  if (privremenoIme(k.ime)) return dovrsiProfil(k);
  if (!NALOG_ODELJCI.some(([, l]) => l.some(([id]) => id === t))) t = "pregled";
  const p = PRODAVCI[k.ime] || {}, moji = sviOglasi().filter((o) => o.prodavac === k.ime);
  const cekaBroj = (SERVER.neprocitano || 0) + (SERVER.obavNeprocitano || 0);
  const meni = NALOG_ODELJCI.map(([naslov, l]) => `<p class="nl-grupa">${naslov}</p>${l.map(([id, ik, tekst]) => `<a href="/nalog?t=${id}" ${id === t ? 'aria-current="page"' : ""}>${ikona(ik)}${tekst}${id === "pregled" && cekaBroj ? `<span class="nl-broj">${cekaBroj}</span>` : ""}</a>`).join("")}${naslov === "Moje" ? `<a href="/zelje">${ikona("heart")}Lista želja</a><a href="/trazim">${ikona("bell")}Tražim</a>` : ""}`).join("")
    + `<button type="button" data-tema>${ikona("contrast")}<span data-tema-naziv>${NAZIV_TEME[store.get("izgled", "auto")]}</span></button><button type="button" class="nl-odjava" data-odjava>${ikona("arrow")}Odjavi se</button>`;
  const glava = `<section class="nl-glava" aria-label="Tvoj nalog">
      ${k.avatar ? `<span class="nl-avatar ima-sliku" aria-hidden="true"><img src="${esc(k.avatar)}" alt=""></span>` : `<span class="nl-avatar" aria-hidden="true">${esc((k.ime || "?")[0].toUpperCase())}</span>`}
      <div class="nl-ime"><span class="eyebrow">${ikona("user", "sm")} Moj nalog</span><h1>@${esc(k.ime)}</h1>
        <div class="nl-znacke">${k.proveren || p.proveren ? `<span class="nl-znacka ok">${ikona("verified", "sm")}Proveren prodavac</span>` : ""}${k.grad ? `<span class="nl-znacka">${ikona("pin", "sm")}${esc(k.grad)}</span>` : ""}${p.clan ? `<span class="nl-znacka">Član od ${mesec(new Date(p.clan).toISOString().slice(0, 7))}</span>` : ""}</div></div>
      <div class="nl-brojke"><div><b class="num">${moji.length}</b><span>aktivnih</span></div><div><b class="num">${p.prodato || 0}</b><span>prodato</span></div><div><b class="num">${p.ocena ? p.ocena.toFixed(1) : "–"}</b><span>ocena</span></div></div>
      <div class="nl-akcije"><a class="btn btn-primary" href="/dodaj">${ikona("plus")}Novi oglas</a><a class="btn" href="/prodavac/${encodeURIComponent(k.ime)}">Javni profil</a></div></section>`;
  const odeljci = { pregled: nalogPregled, oglasi: () => `<header><h2>Moji oglasi</h2></header><div id="mojiOglasi">${skeletKartice(4)}</div>`,
    polica: () => nalogPolica(), profil: () => nalogProfil(k), privatnost: () => nalogPrivatnost(k), obavestenja: () => nalogObavestenja(k),
    odmor: () => `<header><h2>Odmor</h2><p class="muted">Pauziraj sve oglase dok te nema. Ko ti piše dobija automatski odgovor.</p></header>${odmorPanel().replace('<details class="panel odmor-panel">', '<details class="panel odmor-panel" open>')}`,
    nalog: () => nalogBezbednost(k) };
  const posle = () => {
    if (t === "oglasi") mojiOglasiHtml().then((h) => { const el = document.getElementById("mojiOglasi"); if (el) el.innerHTML = h; });
    if (t === "obavestenja") osveziPushPanel();
  };
  return { naslov: "Moj nalog", html: `<section class="form nl">${glava}
    <div class="nl-raspored"><nav class="nl-meni" aria-label="Moj nalog">${meni}</nav>
      <div class="nl-odeljak">${odeljci[t](k, moji)}</div></div></section>`, posle };
}
function nalogPregled(k, moji) {
  const stavke = [];
  if (SERVER.neprocitano) stavke.push(["message", `${SERVER.neprocitano} ${SERVER.neprocitano === 1 ? "nepročitana poruka" : SERVER.neprocitano < 5 ? "nepročitane poruke" : "nepročitanih poruka"}`, "Kupci i prodavci čekaju odgovor", "/poruke", "Poruke", true]);
  if (SERVER.obavNeprocitano) stavke.push(["bell", `${SERVER.obavNeprocitano} ${SERVER.obavNeprocitano === 1 ? "novo obaveštenje" : "nova obaveštenja"}`, "Ponude, licitacije, ocene i „Tražim“", "/obavestenja", "Pogledaj", true]);
  for (const o of moji) {
    const dana = o.istice && !o.licitacija ? Math.ceil((o.istice - Date.now()) / 864e5) : null;
    if (dana !== null && dana <= 5) stavke.push(["clock", `„${o.naslov}” ističe za ${dana <= 0 ? "manje od dan" : dana + (dana === 1 ? " dan" : " dana")}`, "Osveži ga i važi još 60 dana", urlOglasa(o), "Otvori", false]);
  }
  const od = PRODAVCI[k.ime]?.odmor;
  if (od) stavke.unshift(["clock", `Na odmoru si do ${kadDan(od.do)}`, "Oglasi su pauzirani, kupci dobijaju automatski odgovor", "/nalog?t=odmor", "Vrati se", true]);
  const n = zelje().length, polica = kolekcija().length;
  return `<header><h2>Šta te čeka</h2><p class="muted">Ono što traži tvoj odgovor, najhitnije prvo.</p></header>
    ${stavke.length ? `<ul class="nl-ceka">${stavke.map(([ik, b, s, href, dugme, hitno]) => `<li class="${hitno ? "hitno" : ""}"><span class="nl-ik">${ikona(ik)}</span><span class="nl-tx"><b>${esc(b)}</b><span>${esc(s)}</span></span><a class="btn ${hitno ? "" : "btn-ghost"}" href="${href}">${dugme}</a></li>`).join("")}</ul>`
      : `<p class="nl-mirno">${ikona("check")}<span><b>Sve je sređeno.</b> Nema novih poruka ni obaveštenja.</span></p>`}
    <header><h3>Prečice</h3></header>
    <div class="nl-precice">
      <a href="/zelje">${ikona("heart")}<b>Lista želja</b><span>${n ? `${n} sačuvanih oglasa` : "sačuvani oglasi"}</span></a>
      <a href="/trazim">${ikona("bell")}<b>Tražim</b><span>obaveštenje o novom</span></a>
      <a href="/serijali">${ikona("tag")}<b>Serijali</b><span>šta ti fali</span></a>
      <a href="/kolekcija">${ikona("shelf")}<b>Polica</b><span>${polica ? `${polica} predmeta` : "tvoja kolekcija"}</span></a>
      <a href="/poruke">${ikona("message")}<b>Poruke</b><span>razgovori</span></a>
      ${SERVER.moderator ? `<a href="/admin">${ikona("shield")}<b>Administracija</b><span>prijave, oglasi, korisnici</span></a>` : ""}
    </div>`;
}
function nalogPolica() {
  return `<header><h2>Polica i serijali</h2><p class="muted">Šta imaš, i ono što nije na prodaju. Vidi se na tvom javnom profilu, nabavne cene vidiš samo ti.</p></header>
    ${kolekcija().length ? `<div class="daska" role="list">${kolekcija().slice(0, 8).map(policaKnjiga).join("")}</div>` : prazno("shelf", "Dodaj predmete koje imaš, i one koji nisu na prodaju.", "/kolekcija", "Dodaj na policu")}
    <div class="nl-precice"><a href="/kolekcija">${ikona("shelf")}<b>Moja polica</b><span>${kolekcija().length ? "uredi, uvezi, proceni" : "dodaj predmete"}</span></a>
      <a href="/serijali">${ikona("tag")}<b>Serijali</b><span>brojevi koji ti fale</span></a></div>`;
}
const nalogDugmeSacuvaj = () => `<p class="form-msg" id="profilMsg" role="alert"></p><div class="row" style="margin-top:4px"><button class="btn btn-primary" type="submit">${ikona("check")}Sačuvaj</button></div>`;
function nalogProfil(k) {
  return `<header><h2>Profil</h2><p class="muted">Ovo vide svi na tvom profilu i oglasima.</p></header>
    <div class="nl-kartica nl-slika">
      ${k.avatar ? `<span class="nl-avatar ima-sliku" aria-hidden="true"><img src="${esc(k.avatar)}" alt=""></span>` : `<span class="nl-avatar" aria-hidden="true">${esc((k.ime || "?")[0].toUpperCase())}</span>`}
      <div><b>Profilna slika</b><p class="small muted">Vidi se na profilu, u porukama i uz tvoje oglase. Kvadratna, najbolje lice ili tvoja kolekcija.</p>
        <div class="row" style="margin-top:8px;gap:8px"><label class="btn btn-sm">${ikona("camera", "sm")}${k.avatar ? "Promeni sliku" : "Dodaj sliku"}<input type="file" accept="image/*" class="sr" data-avatar-fajl></label>
          ${k.avatar ? `<button type="button" class="btn btn-sm btn-ghost" data-avatar-ukloni>Ukloni</button>` : ""}</div></div></div>
    <form class="nl-kartica" id="profilForm">
      <div class="two au-dva"><label class="field"><span>Korisničko ime</span><input name="username" required pattern="[a-z0-9_]{3,24}" value="${esc(k.ime)}" autocomplete="username"><span class="help">Mala slova, brojevi i donja crta.</span></label>
        <label class="field"><span>Grad</span><select name="city"><option value="">Nije izabran</option>${GRADOVI.map((g) => `<option ${k.grad === g ? "selected" : ""}>${g}</option>`).join("")}</select></label></div>
      <label class="field"><span>O meni</span><textarea name="bio" rows="3" maxlength="500" placeholder="Šta skupljaš, šta menjaš…">${esc(k.bio || "")}</textarea></label>
      <fieldset class="field"><legend>Popust kad kupac uzme više stvari <span class="muted small">(nije obavezno)</span></legend>
        <div class="two au-dva"><label class="field"><span class="small">Od koliko stvari</span><select name="bundle_min"><option value="">Bez popusta</option>${[2, 3, 4, 5].map((n) => `<option value="${n}" ${k.paketMin === n ? "selected" : ""}>${n} ili više</option>`).join("")}</select></label>
        <label class="field"><span class="small">Popust (%)</span><input name="bundle_pct" type="number" min="1" max="50" step="1" value="${k.paketPct || ""}" placeholder="npr. 10"></label></div>
        <span class="help">Kupci vide popust na tvojim oglasima i mogu da pošalju jednu ponudu za više stvari.</span></fieldset>
      ${nalogDugmeSacuvaj()}</form>`;
}
function nalogPrivatnost(k) {
  return `<header><h2>Kontakt i privatnost</h2><p class="muted">Ime i telefon su privatni dok ne uključiš da se vide. Korisničko ime, grad i oglasi se uvek vide.</p></header>
    <form class="nl-kartica" id="profilForm">
      <div class="two au-dva"><label class="field"><span>Ime i prezime</span><input name="full_name" maxlength="80" autocomplete="name" value="${esc(k.imePrezime || "")}"></label>
        <label class="field"><span>Telefon</span><input name="phone" type="tel" maxlength="20" autocomplete="tel" inputmode="tel" value="${esc(k.telefon || "")}" placeholder="064 123 4567"></label></div>
      <label class="nf-prekidac"><input type="checkbox" name="show_name" ${k.prikaziIme ? "checked" : ""}><span><b>Prikaži ime i prezime</b><small>Na profilu i oglasima</small></span></label>
      <label class="nf-prekidac"><input type="checkbox" name="show_phone" ${k.prikaziTelefon ? "checked" : ""}><span><b>Prikaži telefon</b><small>Samo prijavljenim korisnicima, sa dugmadima za poziv, Viber i WhatsApp</small></span></label>
      <div class="nl-vide" id="nlVide" aria-live="polite"></div>
      ${nalogDugmeSacuvaj()}</form>`;
}
function nalogObavestenja(k) {
  return `<header><h2>Obaveštenja</h2><p class="muted">Poruke, ponude i kraj licitacija uvek vidiš na sajtu. Ovde biraš šta još stiže.</p></header>
    <form class="nl-kartica" id="profilForm">
      <label class="nf-prekidac"><input type="checkbox" name="email_notifications" ${k.emailObavestenja ? "checked" : ""}><span><b>E-mail</b><small>Poruke, ponude, kraj licitacija i „Tražim“, ako ih ne pročitaš na sajtu</small></span></label>
      <label class="nf-prekidac"><input type="checkbox" name="nedeljni_pregled" ${k.nedeljniPregled ? "checked" : ""}><span><b>Nedeljni pregled petkom</b><small>Novi oglasi u kategorijama koje te zanimaju, licitacije koje ističu i sledeći sajmovi</small></span></label>
      ${nalogDugmeSacuvaj()}</form>
    ${pushPanelHtml()}`;
}
function nalogBezbednost(k) {
  return `<header><h2>Lozinka i nalog</h2></header>
    <div class="nl-kartica">
      <div class="nl-red"><span><b>E-mail</b><small>${esc(k.email || "")}</small></span></div>
      <div class="nl-red"><span><b>Lozinka</b><small>Postavi novu lozinku</small></span><a class="btn" href="/nova-lozinka">${ikona("lock", "sm")}Promeni lozinku</a></div>
      <div class="nl-red"><span><b>Aplikacija</b><small>Geek Srbija na početnom ekranu, sa obaveštenjima</small></span>${dugmeInstaliraj("btn")}</div>
      <div class="nl-red"><span><b>Odjava</b><small>Odjavi se sa ovog uređaja</small></span><button class="btn btn-ghost" type="button" data-odjava>Odjavi se</button></div>
    </div>
    <details class="panel danger-zone"><summary><b>Obriši nalog</b></summary>
      <p class="small muted" style="margin-top:10px">Brišu se profil, svi tvoji oglasi i fotografije, poruke, ponude, kolekcija, serijali, lista želja i obaveštenja. Ovo ne može da se vrati.
      Predloženi događaji ostaju na sajtu, bez tvog imena.</p>
      <button class="btn btn-danger" type="button" data-obrisi-nalog style="margin-top:12px">${ikona("trash")}Obriši nalog zauvek</button></details>`;
}
// Profilna slika: isečak na kvadrat (sredina), 400 px, pa na server
async function kvadratSlika(fajl, n = 400) {
  const url = URL.createObjectURL(fajl);
  try {
    const img = await new Promise((ok, ne) => { const i = new Image(); i.onload = () => ok(i); i.onerror = ne; i.src = url; });
    const s = Math.min(img.naturalWidth, img.naturalHeight), c = document.createElement("canvas"); c.width = c.height = n;
    c.getContext("2d").drawImage(img, (img.naturalWidth - s) / 2, (img.naturalHeight - s) / 2, s, s, 0, 0, n, n);
    return c.toDataURL("image/jpeg", 0.86);
  } finally { URL.revokeObjectURL(url); }
}
document.addEventListener("change", async (e) => {
  const inp = e.target.closest?.("[data-avatar-fajl]");
  if (!inp || !inp.files?.[0] || !SERVER?.korisnik) return;
  const f = inp.files[0]; inp.value = "";
  if (!f.type.startsWith("image/")) return toast("Izaberi sliku (JPG, PNG…)", "camera");
  toast("Otpremam sliku…", "camera");
  try { await SERVER.postaviAvatar(await kvadratSlika(f)); toast("Profilna slika je postavljena", "check"); ruta(); }
  catch (err) { toast("Slika nije sačuvana: " + porukaGreske(err), "close"); }
});
document.addEventListener("click", async (e) => {
  if (!e.target.closest("[data-avatar-ukloni]") || !SERVER?.korisnik) return;
  try { await SERVER.ukloniAvatar(); toast("Profilna slika je uklonjena", "check"); ruta(); }
  catch (err) { toast(porukaGreske(err), "close"); }
});

// „Ovako te vide drugi“ dok se menjaju prekidači
function crtajKakoTeVide() {
  const f = document.getElementById("profilForm"), el = document.getElementById("nlVide");
  if (!f || !el || !f.full_name) return;
  const ime = SERVER?.korisnik?.ime || "";
  const av = SERVER?.korisnik?.avatar;
  el.innerHTML = `<span class="nl-avatar malo${av ? " ima-sliku" : ""}" aria-hidden="true">${av ? `<img src="${esc(av)}" alt="">` : esc(ime[0]?.toUpperCase() || "?")}</span><span><small>Ovako te vide drugi</small><b>@${esc(ime)}${f.show_name.checked && f.full_name.value.trim() ? ` · ${esc(f.full_name.value.trim())}` : ""}</b>
    <small>${f.show_phone.checked && f.phone.value.trim() ? `Telefon: ${esc(f.phone.value.trim())} (samo prijavljenima)` : "Telefon je skriven"}</small></span>`;
}
document.addEventListener("input", (e) => { if (e.target.closest?.("#profilForm")) crtajKakoTeVide(); });
document.addEventListener("change", (e) => { if (e.target.closest?.("#profilForm")) crtajKakoTeVide(); });
new MutationObserver(() => { const el = document.getElementById("nlVide"); if (el && !el.innerHTML) crtajKakoTeVide(); }).observe(document.getElementById("app"), { childList: true, subtree: true });

// Prijava: prikaži lozinku, koraci registracije, provera korisničkog imena
const auKorak = (f, n) => { f.dataset.korak = n; f.querySelector("[data-korak-oznaka='2']")?.classList.toggle("on", n === 2); };
function auProveriKorak1(f, greska) {
  const d = Object.fromEntries(new FormData(f));
  if (!f.email.checkValidity() || !d.email) return greska("email", "Upiši ispravnu e-mail adresu."), false;
  if ((d.password || "").length < 6) return greska("password", "Lozinka mora imati bar 6 znakova."), false;
  if (!/^[a-z0-9_]{3,24}$/.test(d.username || "")) return greska("username", "Korisničko ime: 3–24 znaka, samo mala slova (bez č, ć, š, ž, đ), brojevi i donja crta."), false;
  if (PRODAVCI[d.username]) return greska("username", "To korisničko ime je zauzeto."), false;
  return true;
}
document.addEventListener("click", (e) => {
  const pk = e.target.closest("[data-prikazi-lozinku]");
  if (pk) { const i = document.getElementById(pk.dataset.prikaziLozinku); const v = i.type === "password"; i.type = v ? "text" : "password"; pk.textContent = v ? "Sakrij" : "Prikaži"; return; }
  const f = e.target.closest("#authForm");
  if (!f) return;
  if (e.target.closest("[data-au-dalje]")) {
    const msg = document.getElementById("authMsg"); msg.textContent = "";
    if (auProveriKorak1(f, (polje, tekst) => { msg.className = "form-msg"; msg.textContent = tekst; f[polje].focus(); f[polje].setAttribute("aria-invalid", "true"); })) { auKorak(f, 2); f.full_name.focus(); }
  }
  if (e.target.closest("[data-au-nazad]")) auKorak(f, 1);
});
document.addEventListener("input", (e) => {
  if (e.target.name !== "username" || !e.target.closest("#authForm, #dovrsiForm")) return;
  const v = e.target.value.toLowerCase().replace(/\s+/g, "_").replace(/[^a-z0-9_]/g, "").slice(0, 24);
  if (v !== e.target.value) e.target.value = v;
  const s = document.getElementById("imeStatus");
  if (!s) return;
  const zauzeto = PRODAVCI[v] && PRODAVCI[v].id !== SERVER?.korisnik?.id;
  s.className = "au-ime-status " + (v.length < 3 ? "" : zauzeto ? "zauzeto" : "slobodno");
  s.textContent = v.length < 3 ? "" : zauzeto ? "Zauzeto · " : "Slobodno · ";
});
document.addEventListener("keydown", (e) => {
  if (e.key !== "Enter" || e.target.tagName === "TEXTAREA") return;
  const f = e.target.closest?.("#authForm");
  if (f && f.dataset.r === "1" && f.dataset.korak === "1") { e.preventDefault(); f.querySelector("[data-au-dalje]").click(); }
});

document.addEventListener("submit", async (e) => {
  const f = e.target;
  if (f.id === "authForm") {
    e.preventDefault();
    const d = Object.fromEntries(new FormData(f)), msg = document.getElementById("authMsg");
    // Sopstvena provera umesto oblačića pregledača (njih na računaru zna da prekrije ponuda za lozinke)
    const greska = (polje, tekst) => { msg.className = "form-msg"; msg.textContent = tekst; (f[polje].closest(".au-lozinka") || f[polje]).closest(".field")?.after(msg); const deo = f[polje].closest("[data-korak-deo]"); if (deo) auKorak(f, +deo.dataset.korakDeo); f[polje].focus(); f[polje].setAttribute("aria-invalid", "true"); };
    f.querySelectorAll("[aria-invalid]").forEach((x) => x.removeAttribute("aria-invalid"));
    if (f.dataset.r === "1" && !/^[a-z0-9_]{3,24}$/.test(d.username || "")) return greska("username", "Korisničko ime: 3–24 znaka, samo mala slova (bez č, ć, š, ž, đ), brojevi i donja crta.");
    if (f.dataset.r === "1" && (d.full_name || "").trim().length < 2) return greska("full_name", "Upiši ime i prezime.");
    if (f.dataset.r === "1" && (d.phone || "").trim() && !TELEFON_RE.test(d.phone.trim())) return greska("phone", "Broj telefona nije ispravan (npr. 064 123 4567).");
    if (f.dataset.r === "1" && d.show_phone && !(d.phone || "").trim()) return greska("phone", "Upiši broj telefona da bi mogao da ga prikažeš.");
    if (!f.email.checkValidity()) return greska("email", "Upiši ispravnu e-mail adresu.");
    if ((d.password || "").length < 6) return greska("password", "Lozinka mora imati bar 6 znakova.");
    const dugme = f.querySelector("[type=submit]"); dugme.disabled = true; msg.textContent = "";
    try {
      if (f.dataset.r === "1") {
        if (PRODAVCI[d.username]) throw new Error("To korisničko ime je zauzeto.");
        const { data, error } = await SERVER.sb.auth.signUp({ email: d.email, password: d.password, options: { data: { username: d.username, city: d.city || null, full_name: d.full_name.trim(), phone: (d.phone || "").trim() || null, show_name: !!d.show_name, show_phone: !!d.show_phone }, emailRedirectTo: location.origin + location.pathname, captchaToken: await captchaToken() } });
        if (error) throw error;
        if (!data.session) { msg.className = "form-msg ok"; msg.textContent = "Poslali smo ti e-mail. Klikni na link da potvrdiš nalog."; dugme.disabled = false; return; }
      } else {
        const { error } = await SERVER.sb.auth.signInWithPassword({ email: d.email, password: d.password, options: { captchaToken: await captchaToken() } });
        if (error) throw error;
      }
      await SERVER.prijavaIzSesije(); await SERVER.osveziKorisnika(); await SERVER.ucitajProdavce();
      toast(`Zdravo, @${SERVER.ime}`, "user");
      idiNa(f.dataset.posle || "/");
    } catch (err) { msg.className = "form-msg"; msg.textContent = porukaGreske(err); dugme.disabled = false; }
  } else if (f.id === "profilForm") {
    e.preventDefault();
    // nalog je podeljen na odeljke: čuva se samo ono što je u ovoj formi
    const d = Object.fromEntries(new FormData(f)), msg = document.getElementById("profilMsg"), ima = (n) => !!f.elements[n];
    if (ima("phone") && (d.phone || "").trim() && !TELEFON_RE.test(d.phone.trim())) { msg.textContent = "Broj telefona nije ispravan (npr. 064 123 4567)."; return; }
    if (ima("show_phone") && d.show_phone && !(d.phone || "").trim()) { msg.textContent = "Upiši broj telefona da bi mogao da ga prikažeš."; return; }
    const polja = {};
    if (ima("username")) polja.username = d.username;
    if (ima("city")) polja.city = d.city || null;
    if (ima("bio")) polja.bio = d.bio || null;
    if (ima("email_notifications")) polja.email_notifications = !!d.email_notifications;
    if (ima("bundle_min")) { polja.bundle_min = d.bundle_min && d.bundle_pct ? +d.bundle_min : null; polja.bundle_pct = d.bundle_min && d.bundle_pct ? +d.bundle_pct : null; }
    const privatno = ima("full_name") ? { full_name: (d.full_name || "").trim() || null, phone: (d.phone || "").trim() || null, show_name: !!d.show_name, show_phone: !!d.show_phone } : null;
    const dugme = f.querySelector("[type=submit]"); dugme.disabled = true;
    try { await SERVER.sacuvajProfil(polja, ima("nedeljni_pregled") ? !!d.nedeljni_pregled : undefined, privatno); toast("Sačuvano", "check"); ruta(); }
    catch (err) { msg.textContent = /duplicate|unique/i.test(err.message) ? "To korisničko ime je zauzeto." : porukaGreske(err); dugme.disabled = false; }
  } else if (f.id === "odgovorForm") {
    e.preventDefault();
    const t = f.tekst.value.trim();
    if (!t) return;
    f.tekst.disabled = true;
    try { await SERVER.odgovori(f.dataset.conv, t); f.tekst.value = ""; }
    catch (err) { toast(porukaGreske(err), "close"); }
    f.tekst.disabled = false; f.tekst.focus();
    otvoriRazgovor(f.dataset.conv);
  } else if (f.id === "recenzijaForm") {
    e.preventDefault();
    const d = Object.fromEntries(new FormData(f)), msg = document.getElementById("recMsg");
    if (!d.oglas) { msg.textContent = "Izaberi kupovinu ili prodaju koju ocenjuješ."; return; }
    const [oglas, uloga] = d.oglas.split(":"), oznake = new FormData(f).getAll("oznake");
    try {
      await SERVER.recenzija(f.dataset.prodavac, +d.ocena, d.tekst.trim(), +oglas, uloga || "prodavac", oznake, REC_SLIKE); REC_SLIKE = []; toast("Hvala na oceni", "star");
      if (f.dataset.uProzoru) { zatvoriModal(); delete OCENE_SAGOVORNIKA[PRODAVCI[f.dataset.prodavac]?.id]; if (trenutna().startsWith("/poruke/")) otvoriRazgovor(trenutna().split("?")[0].split("/")[2]); else ruta(); }
      else { history.replaceState(null, "", location.pathname); ruta(); }
    }
    catch (err) { msg.textContent = /row-level/i.test(err.message) ? "Ovu kupovinu ne možeš da oceniš: oglas mora biti označen kao prodat tebi." : /duplicate/i.test(err.message) ? "Ovu kupovinu si već ocenio." : porukaGreske(err); }
  }
});

document.addEventListener("click", async (e) => {
  if (e.target.closest("[data-odjava]")) { await SERVER.sb.auth.signOut(); toast("Odjavljen si", "user"); idiNa("/"); return; }
  if (e.target.closest("[data-magic]")) {
    const f = document.getElementById("authForm"), msg = document.getElementById("authMsg");
    if (!f.email.checkValidity()) { msg.textContent = "Upiši ispravan e-mail."; f.email.focus(); return; }
    let token; try { token = await captchaToken(); } catch (err) { msg.textContent = err.message; return; }
    const { error } = await SERVER.sb.auth.signInWithOtp({ email: f.email.value, options: { shouldCreateUser: false, emailRedirectTo: location.origin + location.pathname, captchaToken: token } });
    msg.className = error ? "form-msg" : "form-msg ok";
    msg.textContent = error ? porukaGreske(error) : "Ako nalog postoji, link za prijavu je poslat na e-mail.";
  }
  const st = e.target.closest("[data-status]");
  if (st) {
    const [id, status] = st.dataset.status.split(":");
    if (status === "sold") return pitajKomeProdato(id);
    if (status === "removed" && !confirm("Ukloniti oglas? Neće se više prikazivati na sajtu.")) return;
    try { await SERVER.promeniStatus(id, status); toast(status === "sold" ? "Oglas je označen kao prodat" : "Oglas je uklonjen", "check"); /^\/(prijava|nalog)/.test(trenutna()) ? ruta() : idiNa("/prodavac/" + encodeURIComponent(ja())); }
    catch (err) { toast(porukaGreske(err), "close"); }
  }
});

// „Označi kao prodato“: kome je prodato (neko ko je pisao o oglasu, ili van sajta). Poznat kupac = oboje dobijaju poziv na ocenu.
async function pitajKomeProdato(id) {
  const { data } = await SERVER.sb.from("conversations").select("buyer_id,created_at,buyer:profiles!conversations_buyer_id_fkey(username)").eq("listing_id", id).order("created_at", { ascending: false });
  const kupci = (data || []).filter((c) => c.buyer?.username);
  prikaziModal(`<form class="modal-box" id="prodatoForm" data-id="${esc(id)}" role="dialog" aria-modal="true" aria-labelledby="prodatoNaslov">
    <h3 id="prodatoNaslov">Kome si prodao?</h3>
    <p class="muted small">Kad izabereš kupca, oboje dobijate poziv da ocenite jedno drugo, a kupovina mu se računa za bedževe.</p>
    <div class="kome-lista" role="radiogroup" aria-label="Kupac">
      ${kupci.map((c, i) => `<label class="kome-izbor"><input type="radio" name="kupac" value="${c.buyer_id}" ${i === 0 ? "checked" : ""}>
        ${avatarHtml(c.buyer.username)}<span><b>@${esc(c.buyer.username)}</b><span class="small muted" style="display:block">pisao ${new Date(c.created_at).toLocaleDateString("sr-Latn-RS")}</span></span></label>`).join("")}
      <label class="kome-izbor"><input type="radio" name="kupac" value="" ${kupci.length ? "" : "checked"}><span class="avatar" aria-hidden="true">?</span><span><b>Nekom van sajta</b><span class="small muted" style="display:block">bez ocena i obaveštenja</span></span></label>
    </div>
    <p class="form-msg" id="prodatoMsg" role="alert"></p>
    <div class="row" style="margin-top:14px"><button type="button" class="btn btn-ghost" data-close>Otkaži</button><button class="btn btn-primary" type="submit">${ikona("check")}Označi kao prodato</button></div></form>`);
}
document.addEventListener("submit", async (e) => {
  const f = e.target;
  if (f.id !== "prodatoForm") return;
  e.preventDefault();
  const b = f.querySelector("[type=submit]"); b.disabled = true;
  try {
    await SERVER.rpc("oznaci_prodato", { p_id: +f.dataset.id, p_kupac: f.kupac.value || null });
    await SERVER.osveziOglas(f.dataset.id);
    zatvoriModal(); toast(f.kupac.value ? "Prodato. Oboje ćete dobiti poziv da ocenite jedno drugo." : "Oglas je označen kao prodat", "check");
    /^\/(prijava|nalog)/.test(trenutna()) ? ruta() : idiNa("/prodavac/" + encodeURIComponent(ja()));
  } catch (err) { document.getElementById("prodatoMsg").textContent = porukaGreske(err); b.disabled = false; }
});

/* ---------- poruke ---------- */
let razgovoriKes = null;
RUTE.poruke = ([convId]) => {
  if (!SERVER) return { naslov: "Poruke", html: `<section class="section">${prazno("message", "Poruke rade kada je sajt povezan sa serverom.", "/", "Početna")}</section>` };
  if (!SERVER.korisnik) { setTimeout(traziPrijavu); return { naslov: "Poruke", html: "" }; }
  SERVER.razgovori().then((r) => { razgovoriKes = r; crtajPoruke(convId); }).catch((err) => toast(porukaGreske(err), "close"));
  return { naslov: "Poruke", html: `<section class="section"><div class="cene-head"><div><span class="eyebrow">${ikona("message", "sm")} Dopisivanje</span><h1>Poruke</h1></div></div>
    <div class="inbox" id="inbox"><p class="muted">Učitavam…</p></div></section>` };
};

// „14:20“ danas, „juče“, „3. dec“ ranije
function kratkoVreme(iso) {
  const d = new Date(iso), danas = new Date(); danas.setHours(0, 0, 0, 0);
  if (d >= danas) return d.toLocaleTimeString("sr-Latn-RS", { hour: "2-digit", minute: "2-digit" });
  if (d >= danas - 864e5) return "juče";
  return d.toLocaleDateString("sr-Latn-RS", { day: "numeric", month: "short" });
}
function crtajPoruke(convId) {
  const box = document.getElementById("inbox");
  if (!box || !razgovoriKes) return;
  if (!razgovoriKes.length) { box.innerHTML = prazno("message", "Još nemaš poruka. Kada pišeš prodavcu ili ti neko piše, razgovor će se pojaviti ovde.", "/oglasi", "Pregledaj oglase"); return; }
  const izabran = razgovoriKes.find((c) => String(c.id) === String(convId));
  const nacrt = document.getElementById("odgovorTekst"), imaoFokus = document.activeElement === nacrt, tekst = nacrt?.value || "";
  box.classList.toggle("has-thread", !!izabran);
  box.innerHTML = `<ul class="conv-list" aria-label="Razgovori">${razgovoriKes.map((c) => `<li><a class="conv ${izabran?.id === c.id ? "on" : ""}" href="/poruke/${c.id}">
      ${avatarHtml((c.sagovornik || "?"))}
      <span class="conv-main"><b>@${esc(c.sagovornik)}</b><span class="small muted">${esc(c.listing?.title || "Direktna poruka")}</span>
      <span class="small conv-last">${c.poslednja ? esc((c.poslednja.sender_id === SERVER.korisnik.id ? "Ti: " : "") + c.poslednja.body) : ""}</span></span>
      ${c.poslednja ? `<time class="conv-vreme small muted" datetime="${esc(c.poslednja.created_at)}">${esc(kratkoVreme(c.poslednja.created_at))}</time>` : ""}
      ${c.neprocitano ? `<span class="count" data-n="${c.neprocitano}">${c.neprocitano}</span>` : ""}</a></li>`).join("")}</ul>
    <div class="thread" id="thread">${izabran ? nitHtml(izabran) : `<p class="muted thread-empty">Izaberi razgovor.</p>`}</div>`;
  if (izabran) pratiKucanje(izabran.id); else prestaniPracenjeKucanja();
  if (izabran) {
    const t = document.getElementById("poruke-lista"); if (t) t.scrollTop = t.scrollHeight;
    const ta = document.getElementById("odgovorTekst"); ta.value = tekst; if (imaoFokus) ta.focus();
    if (izabran.neprocitano) SERVER.oznaciProcitano(izabran.id).then(() => { izabran.neprocitano = 0; });
  }
}
// Kvačice na mojim porukama: jedna = poslato, dve petrolej = pročitano
const KVACICA_1 = `<svg viewBox="0 0 16 12" width="16" height="12" aria-hidden="true"><path d="M1.5 6.5l3.5 3.5 8-8" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>`;
const KVACICA_2 = `<svg viewBox="0 0 20 12" width="20" height="12" aria-hidden="true"><path d="M1.5 6.5l3.5 3.5 8-8M8.5 9.5l1 .5 8-8" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>`;
function kvacice(procitano) {
  return procitano
    ? `<span class="kvacice procitano" role="img" aria-label="Pročitano" title="Pročitano ${esc(new Date(procitano).toLocaleString("sr-Latn-RS", { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" }))}">${KVACICA_2}</span>`
    : `<span class="kvacice" role="img" aria-label="Poslato" title="Poslato">${KVACICA_1}</span>`;
}
function nitHtml(c) {
  const vreme = (iso) => new Date(iso).toLocaleString("sr-Latn-RS", { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" });
  const ime = c.sagovornik || "", profil = `/prodavac/${encodeURIComponent(ime)}`, l = c.listing;
  const slika = l && (l.thumb || l.photos?.[0]) ? SERVER.url(l.thumb || l.photos[0]) : "";
  setTimeout(() => ucitajOceneSagovornika(c), 0);
  const radnje = `<a class="btn btn-ghost btn-sm" href="${profil}">${ikona("tag", "sm")}Svi oglasi</a>
        ${PRODAVCI[ime] ? `<button type="button" class="btn btn-primary btn-sm" data-oceni-korisnika="${esc(ime)}" data-oglas="${c.listing_id || ""}">${ikona("star", "sm")}Oceni</button>` : ""}
        ${dugmeBlokiraj(ime, "btn-sm-o")}`;
  return `<header class="thread-head"><a class="btn btn-ghost back-btn" href="/poruke" aria-label="Nazad na razgovore">${ikona("left")}</a>
      <a class="th-av" href="${profil}" tabindex="-1">${avatarHtml(ime)}</a>
      <div class="th-ko"><a href="${profil}"><b>@${esc(ime)}</b></a> ${novBedz(PRODAVCI[ime])}<span class="th-ocene" id="thOcene">${oceneSagovornikaHtml(c)}</span></div>
      <div class="th-akcije">${radnje}</div>
      <details class="th-vise"><summary class="btn btn-ghost" aria-label="Još radnji">⋯</summary><div class="th-vise-meni">${radnje}</div></details></header>
    ${c.listing_id ? `<a class="th-oglas" href="${urlOglasa({ id: c.listing_id, naslov: l?.title })}">
      <span class="th-slika">${slika ? `<img src="${esc(slika)}" alt="" loading="lazy" decoding="async">` : ikona(kat(novaKategorija(l?.category || ""))?.ikona || "package")}</span>
      <span class="th-oglas-tekst"><b>${STATUS_OGLASA_PORUKE[l?.status] ? `<em class="th-status">${STATUS_OGLASA_PORUKE[l.status]}</em> · ` : ""}${esc(l?.title || "Oglas")}</b>
        ${l?.price ? `<span class="th-cena">${rsd(l.final_price || l.price)}</span>` : ""}</span></a>` : ""}
    <div id="ocenaPoziv">${pozivNaOcenuHtml(c)}</div>
    <ol class="msgs" id="poruke-lista"><li class="msg system chat-tip">${SAVETI_KRATKO}</li>${c.poruke.map((m) => `<li data-msg-id="${m.id}" class="msg ${m.sender_id === SERVER.korisnik.id ? "mine" : ""} ${m.kind === "trade" ? "trade-msg" : ""} ${m.kind === "system" ? "system" : ""} ${m.kind === "offer" ? "offer-msg" : ""} ${m.kind === "dogovor" ? "offer-msg dogovor-msg" : ""}">
      ${m.kind === "trade" ? `<span class="badge b-trade">${ikona("swap")}Ponuda za razmenu</span>` : ""}
      ${m.kind === "offer" ? ponudaUPoruci(m) : m.kind === "dogovor" ? dogovorUPoruci(m, c) : m.kind === "slika" && m.payload?.put ? `<button type="button" class="poruka-slika" data-poruka-slika="${esc(m.payload.put)}" aria-label="Uvećaj fotografiju"><img alt="Fotografija iz poruke"></button>` : `<p>${esc(m.body).replace(/\n/g, "<br>")}</p>`}${m.sender_id && m.sender_id !== SERVER.korisnik.id && m.kind !== "system" ? upozorenjePrevare(m.body) : ""}<time class="small muted">${vreme(m.created_at)}${m.sender_id === SERVER.korisnik.id && m.kind !== "system" ? kvacice(m.read_at) : ""}</time>
      ${m.sender_id && m.sender_id !== SERVER.korisnik.id ? dugmePrijavi({ message_id: m.id, reported_user_id: m.sender_id }, "Prijavi") : ""}</li>`).join("")}</ol>
    <div class="nit-dodaci" id="nitDodaci">${akcijeRazgovora(c)}${brziOdgovoriHtml(c)}
      <label class="btn btn-sm nit-foto">${ikona("camera", "sm")}Pošalji fotografiju<input type="file" accept="image/*" class="sr" data-poruka-foto="${c.id}"></label></div>
    <form class="reply" id="odgovorForm" data-conv="${c.id}"><label class="sr" for="odgovorTekst">Odgovor</label>
      <button type="button" class="nit-plus" data-nit-plus aria-expanded="false" aria-controls="nitDodaci" aria-label="Dogovor, fotografija i brzi odgovori">${ikona("plus")}</button>
      <label class="btn btn-ghost poruka-foto" title="Pošalji fotografiju" aria-label="Pošalji fotografiju">${ikona("camera")}<input type="file" accept="image/*" class="sr" data-poruka-foto="${c.id}"></label>
      <textarea id="odgovorTekst" name="tekst" rows="2" maxlength="2000" placeholder="Napiši poruku…" required></textarea>
      <button class="btn btn-primary" type="submit" aria-label="Pošalji">${ikona("arrow")}</button></form>`;
}
// Zaglavlje razgovora: ocene sagovornika (palac gore 4–5, palac dole 1–2) i poziv na ocenu posle završene kupovine
const STATUS_OGLASA_PORUKE = { sold: "PRODATO", removed: "UKLONJEN", paused: "PAUZIRAN", expired: "ISTEKAO" };
const OCENE_SAGOVORNIKA = {};
function oceneSagovornikaHtml(c) {
  const o = OCENE_SAGOVORNIKA[PRODAVCI[c.sagovornik]?.id];
  if (!o) return "";
  return `<span class="palac gore" title="Pozitivne ocene (4 i 5 zvezdica)">${ikona("palac", "sm")}${o.plus}</span><span class="palac dole" title="Negativne ocene (1 i 2 zvezdice)">${ikona("palacDole", "sm")}${o.minus}</span>`;
}
function pozivNaOcenuHtml(c) {
  const k = OCENE_SAGOVORNIKA[PRODAVCI[c.sagovornik]?.id]?.ceka?.find((x) => String(x.listing_id) === String(c.listing_id));
  if (!k) return "";
  return `<div class="ocena-poziv">${ikona("star")}<span><b>${k.uloga === "prodavac" ? "Kupovina je završena." : "Prodaja je završena."}</b> Oceni @${esc(c.sagovornik)} kao ${k.uloga === "prodavac" ? "prodavca" : "kupca"}: ocene pomažu drugima da znaju s kim trguju.</span>
    <button type="button" class="btn btn-primary btn-sm" data-oceni-korisnika="${esc(c.sagovornik)}" data-oglas="${c.listing_id}">Oceni</button></div>`;
}
async function ucitajOceneSagovornika(c) {
  const id = PRODAVCI[c.sagovornik]?.id;
  if (!id || !SERVER?.korisnik || OCENE_SAGOVORNIKA[id]?.ucitava) return;
  // nova poruka u razgovoru (npr. druga strana je potvrdila prijem): ocene i poziv se učitavaju ponovo
  const posl = c.poslednja?.id ?? null;
  if (OCENE_SAGOVORNIKA[id] && OCENE_SAGOVORNIKA[id].posl !== posl) delete OCENE_SAGOVORNIKA[id];
  if (!OCENE_SAGOVORNIKA[id]) {
    OCENE_SAGOVORNIKA[id] = { ucitava: true, plus: 0, minus: 0, ceka: [], posl };
    try {
      const [{ data: ocene }, ceka] = await Promise.all([SERVER.sb.from("reviews").select("rating").eq("seller_id", id), SERVER.rpc("kupovine_za_ocenu", { p_korisnik: id })]);
      Object.assign(OCENE_SAGOVORNIKA[id], { plus: (ocene || []).filter((r) => r.rating >= 4).length, minus: (ocene || []).filter((r) => r.rating <= 2).length, ceka: ceka || [] });
    } catch { /* bez ocena u zaglavlju */ }
    OCENE_SAGOVORNIKA[id].ucitava = false;
  }
  // samo delovi zaglavlja, da se ne izgubi nacrt poruke
  if (tekuciRazgovor?.() !== String(c.id)) return;
  const t = document.getElementById("thOcene"), p = document.getElementById("ocenaPoziv");
  if (t) t.innerHTML = oceneSagovornikaHtml(c);
  if (p) p.innerHTML = pozivNaOcenuHtml(c);
}
// Telefon: „+“ pored polja otvara dogovor, fotografiju i brze odgovore; polje raste dok se kuca
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-nit-plus]");
  const d = document.getElementById("nitDodaci");
  if (b && d) { const o = d.classList.toggle("otvoren"); b.setAttribute("aria-expanded", o); document.querySelectorAll(".th-vise[open]").forEach((x) => x.removeAttribute("open")); return; }
  if (e.target.closest(".th-vise > summary") && d?.classList.contains("otvoren")) { d.classList.remove("otvoren"); document.querySelector("[data-nit-plus]")?.setAttribute("aria-expanded", "false"); }
  if (d?.classList.contains("otvoren") && (e.target.closest("[data-brzi], .nit-dodaci .btn") || !e.target.closest(".nit-dodaci"))) {
    d.classList.remove("otvoren"); document.querySelector("[data-nit-plus]")?.setAttribute("aria-expanded", "false");
  }
  if (!e.target.closest(".th-vise")) document.querySelectorAll(".th-vise[open]").forEach((x) => x.removeAttribute("open"));
});
document.addEventListener("input", (e) => {
  if (e.target.id !== "odgovorTekst" || !matchMedia("(max-width: 760px)").matches) return;
  e.target.style.height = "auto"; e.target.style.height = Math.min(e.target.scrollHeight, 120) + "px";
});
// Pročitano uživo: kad sagovornik otvori razgovor, moje kvačice postaju dve bez ponovnog učitavanja
function procitanoUzivo(m) {
  const c = razgovoriKes?.find((x) => String(x.id) === String(m.conversation_id));
  const pm = c?.poruke.find((x) => x.id === m.id);
  if (pm) pm.read_at = m.read_at;
  const k = document.querySelector(`[data-msg-id="${m.id}"] .kvacice:not(.procitano)`);
  if (k) { k.outerHTML = kvacice(m.read_at); document.querySelector(`[data-msg-id="${m.id}"] .kvacice`)?.classList.add("sveze"); }
}

// „Kuca…“: kratki signal preko realtime kanala razgovora (ništa se ne čuva u bazi)
let kucaKanal = null, kucaConv = null, kucaPoslato = 0, kucaTajmer = null;
function pratiKucanje(convId) {
  if (!SERVER?.sb || String(convId) === String(kucaConv)) return;
  if (kucaKanal) SERVER.sb.removeChannel(kucaKanal);
  kucaConv = String(convId); kucaPoslato = 0;
  kucaKanal = SERVER.sb.channel(`kuca-${convId}`, { config: { broadcast: { self: false } } })
    .on("broadcast", { event: "kuca" }, () => prikaziKuca(convId))
    .subscribe();
}
function prestaniPracenjeKucanja() {
  if (kucaKanal && SERVER?.sb) SERVER.sb.removeChannel(kucaKanal);
  kucaKanal = null; kucaConv = null;
}
function prikaziKuca(convId) {
  if (String(convId) !== kucaConv) return;
  const lista = document.getElementById("poruke-lista");
  if (!lista) return;
  let el = document.getElementById("kucaIndikator");
  if (!el) {
    const c = razgovoriKes?.find((x) => String(x.id) === kucaConv);
    lista.insertAdjacentHTML("beforeend", `<li class="msg kuca" id="kucaIndikator" aria-live="polite"><span class="kuca-tacke" aria-hidden="true"><i></i><i></i><i></i></span>@${esc(c?.sagovornik || "sagovornik")} kuca…</li>`);
    el = document.getElementById("kucaIndikator");
    if (lista.scrollHeight - lista.scrollTop - lista.clientHeight < 160) lista.scrollTop = lista.scrollHeight;
  }
  clearTimeout(kucaTajmer);
  kucaTajmer = setTimeout(() => document.getElementById("kucaIndikator")?.remove(), 4000);
}
function sakrijKuca(convId) {
  if (convId != null && String(convId) !== kucaConv) return;
  clearTimeout(kucaTajmer); document.getElementById("kucaIndikator")?.remove();
}
document.addEventListener("input", (e) => {
  if (e.target.id !== "odgovorTekst" || !kucaKanal || !e.target.value.trim()) return;
  const sad = Date.now();
  if (sad - kucaPoslato < 2500) return;
  kucaPoslato = sad;
  kucaKanal.send({ type: "broadcast", event: "kuca", payload: {} });
});
async function otvoriRazgovor(convId) {
  razgovoriKes = await SERVER.razgovori();
  crtajPoruke(convId);
}
document.addEventListener("keydown", (e) => {
  if (e.key === "Escape") {
    const d = document.getElementById("nitDodaci");
    if (d?.classList.contains("otvoren")) { d.classList.remove("otvoren"); const p = document.querySelector("[data-nit-plus]"); p?.setAttribute("aria-expanded", "false"); p?.focus(); }
    document.querySelectorAll(".th-vise[open]").forEach((x) => { x.removeAttribute("open"); x.querySelector("summary")?.focus(); });
  }
  if (e.key === "Enter" && !e.shiftKey && e.target.id === "odgovorTekst") { e.preventDefault(); e.target.form.requestSubmit(); }
});

/* ---------- obaveštenja ---------- */
const OBAV = {
  nova_poruka: ["message", (p) => p.direktno ? `@${p.od} ti je poslao poruku: „${p.isecak}”` : `@${p.od} ti je pisao o „${p.naslov}”`, (p, n) => `/poruke/${p.razgovor}`],
  nadmasen: ["gavel", (p) => `Neko je ponudio ${rsd(p.iznos)} za „${p.naslov}”`, (p, n) => urlOglasa({ id: n.listing_id, naslov: p.naslov })],
  nova_ponuda: ["gavel", (p) => `Nova ponuda ${rsd(p.iznos)} na „${p.naslov}”`, (p, n) => urlOglasa({ id: n.listing_id, naslov: p.naslov })],
  pobeda: ["check", (p) => `Pobedio si: „${p.naslov}” za ${rsd(p.iznos)}`, (p) => `/poruke/${p.razgovor}`],
  prodato: ["check", (p) => `„${p.naslov}” je prodat za ${rsd(p.iznos)}, kupac @${p.kupac}`, (p) => `/poruke/${p.razgovor}`],
  bez_ponuda: ["clock", (p) => `Licitacija „${p.naslov}” je završena bez ponuda`, (p, n) => urlOglasa({ id: n.listing_id, naslov: p.naslov })],
  istice: ["clock", (p) => `„${p.naslov}” ističe za manje od sat vremena`, (p, n) => urlOglasa({ id: n.listing_id, naslov: p.naslov })],
  pracenje: ["user", (p) => `@${p.prodavac} je objavio „${p.naslov}” (${rsd(p.iznos)})`, (p, n) => urlOglasa({ id: n.listing_id, naslov: p.naslov })],
  trazim: ["bell", (p) => `Za tvoju potragu „${p.pojam}”: „${p.naslov}” (${rsd(p.iznos)})`, (p, n) => urlOglasa({ id: n.listing_id, naslov: p.naslov })],
  proba: ["bell", () => "Probno obaveštenje: obaveštenja rade", () => "/obavestenja"],
  prijava: ["shield", (p) => `${p.automatski ? "Automatska prijava" : "Nova prijava"} za pregled: ${p.detalji || p.razlog}${p.otvorenih > 1 ? ` (otvorenih: ${p.otvorenih})` : ""}`, () => "/admin?t=prijave"],
  dogadjaj: ["calendar", (p) => `@${p.prodavac} dolazi da prodaje na „${p.naslov}” (${p.grad})${p.napomena ? ": " + p.napomena : ""}`, (p) => `/dogadjaj/${p.dogadjaj}`],
  podsetnik: ["calendar", (p) => `Sutra: „${p.naslov}” u ${p.vreme}, ${p.mesto}, ${p.grad}`, (p) => `/dogadjaj/${p.dogadjaj}`],
  istek: ["clock", (p) => `Tvoj oglas „${p.naslov}” uskoro ističe: produži ga jednim klikom`, (p, n) => urlOglasa({ id: n.listing_id, naslov: p.naslov })],
  oceni: ["star", (p) => `Kako je prošla kupovina „${p.naslov}”? Oceni @${p.prodavac}`, (p, n) => `/prodavac/${encodeURIComponent(p.prodavac)}?kupovina=${n.listing_id}#oceni`],
  pojeftinilo: ["tag", (p) => `„${p.naslov}” je pojeftinio: ${rsd(p.iznos)} umesto ${rsd(p.staro)}`, (p, n) => urlOglasa({ id: n.listing_id, naslov: p.naslov })],
  ponuda: ["tag", (p) => `@${p.od} je ${p.odluka === "prihvati" ? "prihvatio" : "odbio"} tvoju ponudu od ${rsd(p.iznos)} za „${p.naslov}”`, (p) => `/poruke/${p.razgovor}`],
  rezervisano: ["clock", (p) => `@${p.prodavac} je rezervisao „${p.naslov}” za tebe do ${new Date(p.do).toLocaleString("sr-Latn-RS", { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" })}`, (p) => `/poruke/${p.razgovor}`],
  rezervacija_istekla: ["clock", (p) => `Rezervacija za „${p.naslov}” je istekla: oglas je ponovo u prodaji`, (p, n) => urlOglasa({ id: n.listing_id, naslov: p.naslov })],
  dogovor: ["check", (p) => ({ dogovoren: `@${p.od} je prihvatio dogovor za „${p.naslov}” (${rsd(p.cena)})`, odbijen: `@${p.od} je odbio predlog dogovora za „${p.naslov}”`,
    poslato: `@${p.od} je poslao „${p.naslov}”${p.posiljka ? `, broj pošiljke ${p.posiljka}` : ""}`, primljeno: `@${p.od} je potvrdio prijem „${p.naslov}”. Prodaja je završena`,
    otkazan: `@${p.od} je otkazao dogovor za „${p.naslov}”`, povucen: `@${p.od} je povukao predlog dogovora za „${p.naslov}”` }[p.korak] || `Dogovor za „${p.naslov}”`), (p) => `/poruke/${p.razgovor}`],
  forum_odgovor: ["message", (p) => `@${p.od} je odgovorio u temi „${p.naslov}”: „${p.isecak}”`, (p) => `/forum/tema/${p.tema}?strana=posl&o=${p.objava}`],
  forum_pominjanje: ["user", (p) => `@${p.od} te je pomenuo u temi „${p.naslov}”`, (p) => `/forum/tema/${p.tema}?strana=posl&o=${p.objava}`],
  oceni_kupca: ["star", (p) => `Prodao si „${p.naslov}”. Oceni kupca @${p.kupac}`, (p, n) => `/prodavac/${encodeURIComponent(p.kupac)}?kupovina=${n.listing_id}#oceni`],
  odmor: ["clock", (p) => `Odmor je završen${p.oglasa ? `: ${p.oglasa} ${p.oglasa === 1 ? "oglas je" : "oglasa je"} ponovo u prodaji` : ""}`, () => "/prijava"],
};
RUTE.obavestenja = () => {
  if (!SERVER?.korisnik) { setTimeout(traziPrijavu); return { naslov: "Obaveštenja", html: "" }; }
  setTimeout(osveziPushPanel);
  SERVER.obavestenja().then((lista) => {
    const el = document.getElementById("obavLista");
    if (!el) return;
    el.innerHTML = lista.length ? `<ul class="notif-list">${lista.map((n) => {
      const [ik, tekst, link] = OBAV[n.kind] || ["bell", () => n.kind, () => "/"];
      return `<li><a class="notif ${n.read_at ? "" : "unread"}" href="${link(n.payload, n)}"><span class="si">${ikona(ik)}</span>
        <span><span>${esc(tekst(n.payload))}</span><time class="small muted">${pre(Math.floor((Date.now() - Date.parse(n.created_at)) / 864e5))}, ${new Date(n.created_at).toLocaleTimeString("sr-Latn-RS", { hour: "2-digit", minute: "2-digit" })}</time></span></a></li>`;
    }).join("")}</ul>` : prazno("bell", "Još nema obaveštenja. Ovde stižu ponude, poruke i kraj licitacija.", "/oglasi", "Pregledaj oglase");
    if (lista.some((n) => !n.read_at)) SERVER.procitajObavestenja();
  }).catch((err) => toast(porukaGreske(err), "close"));
  return { naslov: "Obaveštenja", html: `<section class="section"><div class="cene-head"><div><span class="eyebrow">${ikona("bell", "sm")} Novosti</span><h1>Obaveštenja</h1>
      <p class="muted">${SERVER.korisnik.emailObavestenja ? "Šaljemo ih i e-mailom." : "E-mail obaveštenja su isključena."} <a class="link" href="/prijava">Podešavanja</a> · <a class="link" href="/trazim">Moje potrage</a></p></div></div>
    ${pushPanelHtml()}
    <div id="obavLista" style="margin-top:20px"><p class="muted">Učitavam…</p></div></section>` };
};

document.addEventListener("click", async (e) => {
  const b = e.target.closest("[data-ponovo]");
  if (!b) return;
  const [id, dana] = b.dataset.ponovo.split(":");
  try { await SERVER.ponovoLicitacija(id, +dana); toast(`Licitacija ponovo traje ${dana} dana`, "gavel"); ruta(); }
  catch (err) { toast(porukaGreske(err), "close"); }
});

// Korisničko ime: velika slova u mala, razmak i crtica u donju crtu, ostalo se izbacuje (i kvačice: š → s)
document.addEventListener("input", (e) => {
  if (e.target.name !== "username" || !e.target.closest("#authForm, #profilForm")) return;
  const el = e.target, pre = el.value;
  const posle = bezKvacica(pre).replace(/[\s-]+/g, "_").replace(/[^a-z0-9_]/g, "").slice(0, 24);
  if (posle !== pre) { const kraj = Math.max(0, el.selectionStart - (pre.length - posle.length)); el.value = posle; el.setSelectionRange(kraj, kraj); }
});

/* ---------- zaboravljena lozinka i nova lozinka ---------- */
document.addEventListener("click", async (e) => {
  if (!e.target.closest("[data-zaboravio]")) return;
  const f = document.getElementById("authForm"), msg = document.getElementById("authMsg");
  if (!f.email.value || !f.email.checkValidity()) { msg.className = "form-msg"; msg.textContent = "Upiši e-mail adresu naloga, pa klikni ponovo."; f.email.focus(); return; }
  let token; try { token = await captchaToken(); } catch (err) { msg.className = "form-msg"; msg.textContent = err.message; return; }
  const { error } = await SERVER.sb.auth.resetPasswordForEmail(f.email.value.trim(), { redirectTo: location.origin + "/nova-lozinka", captchaToken: token });
  msg.className = error ? "form-msg" : "form-msg ok";
  msg.textContent = error ? porukaGreske(error) : "Ako nalog postoji, poslali smo ti e-mail sa linkom za novu lozinku.";
});
RUTE["nova-lozinka"] = () => {
  if (!SERVER) return { naslov: "Nova lozinka", html: `<section class="section">${prazno("user", "Promena lozinke radi kada je sajt povezan sa serverom.", "/", "Početna")}</section>` };
  if (!SERVER.korisnik) return { naslov: "Nova lozinka", html: `<section class="form auth-form"><span class="eyebrow">Nalog</span><h1>Nova lozinka</h1>
    <p class="muted">Otvori link iz mejla „Nova lozinka za Geek Srbiju“. Ako mejl nije stigao, na strani za prijavu upiši e-mail i klikni „Zaboravio si lozinku?“.</p>
    <a class="btn btn-primary" href="/prijava" style="margin-top:16px">Na prijavu</a></section>` };
  return { naslov: "Nova lozinka", html: `<section class="form auth-form"><span class="eyebrow">Nalog @${esc(SERVER.ime || "")}</span><h1>Nova lozinka</h1>
    <p class="muted">Upiši novu lozinku dva puta. Posle toga se prijavljuješ njom.</p>
    <form class="form-card" id="novaLozinkaForm" novalidate>
      <label class="field"><span>Nova lozinka</span><input name="lozinka" type="password" minlength="6" autocomplete="new-password" required></label>
      <label class="field"><span>Ponovi lozinku</span><input name="lozinka2" type="password" minlength="6" autocomplete="new-password" required></label>
      <p class="form-msg" id="lozMsg" role="alert"></p>
      <button class="btn btn-primary btn-block" type="submit" style="margin-top:18px">Sačuvaj novu lozinku</button>
    </form></section>` };
};
document.addEventListener("submit", async (e) => {
  const f = e.target;
  if (f.id !== "novaLozinkaForm") return;
  e.preventDefault();
  const msg = document.getElementById("lozMsg"), l1 = f.lozinka.value, l2 = f.lozinka2.value;
  msg.className = "form-msg";
  if (l1.length < 6) { msg.textContent = "Lozinka mora imati bar 6 znakova."; f.lozinka.focus(); return; }
  if (l1 !== l2) { msg.textContent = "Lozinke se ne poklapaju."; f.lozinka2.focus(); return; }
  const dugme = f.querySelector("[type=submit]"); dugme.disabled = true;
  const { error } = await SERVER.sb.auth.updateUser({ password: l1 });
  if (error) { msg.textContent = /same|different/i.test(error.message) ? "Nova lozinka mora biti drugačija od stare." : porukaGreske(error); dugme.disabled = false; return; }
  toast("Lozinka je promenjena", "check");
  idiNa("/prijava");
});

/* ---------- direktna poruka kolekcionaru (bez oglasa) ---------- */
function dugmePisi(ime, klasa = "btn") {
  if (!SERVER || !ime || ime === ja() || !PRODAVCI[ime] || blokiran(ime)) return "";
  return `<button type="button" class="${klasa}" data-pisi="${esc(ime)}">${ikona("message", "sm")}Pošalji poruku</button>`;
}
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-pisi]");
  if (!b || trebaPrijava()) return;
  e.preventDefault();
  const ime = b.dataset.pisi, predlog = b.dataset.tekst || "";
  prikaziModal(`<form class="modal-box" id="pisiForm" data-ime="${esc(ime)}" role="dialog" aria-modal="true" aria-labelledby="pisiNaslov">
    <h3 id="pisiNaslov">Poruka za @${esc(ime)}</h3><p class="muted small">Stiže mu odmah na sajt, na telefon ako je uključio obaveštenja, i e-mailom.</p>
    <textarea name="tekst" required maxlength="2000" aria-label="Tekst poruke">${esc(predlog)}</textarea>
    ${SAVETI_KRATKO}<p class="form-msg" id="pisiMsg" role="alert"></p>
    <div class="row"><button type="button" class="btn btn-ghost" data-close>Otkaži</button><button class="btn btn-primary" type="submit">${ikona("arrow")}Pošalji</button></div></form>`);
  const ta = document.querySelector("#pisiForm textarea"); ta.focus(); ta.setSelectionRange(ta.value.length, ta.value.length);
});
document.addEventListener("submit", async (e) => {
  const f = e.target;
  if (f.id !== "pisiForm") return;
  e.preventDefault();
  const tekst = f.tekst.value.trim(), msg = document.getElementById("pisiMsg");
  if (!tekst) { msg.textContent = "Napiši poruku."; return; }
  const dugme = f.querySelector("[type=submit]"); dugme.disabled = true;
  try { const conv = await SERVER.pisiKorisniku(f.dataset.ime, tekst); zatvoriModal(); toast("Poruka je poslata", "message"); idiNa("/poruke/" + conv); }
  catch (err) { msg.textContent = porukaGreske(err); dugme.disabled = false; }
});

/* ---------- brisanje naloga ---------- */
document.addEventListener("click", (e) => {
  if (!e.target.closest("[data-obrisi-nalog]") || !SERVER?.korisnik) return;
  prikaziModal(`<form class="modal-box" id="obrisiForm" role="dialog" aria-modal="true" aria-labelledby="obrisiNaslov">
    <h3 id="obrisiNaslov">Obriši nalog @${esc(SERVER.ime)}?</h3>
    <p class="muted small">Svi tvoji oglasi, fotografije, poruke i kolekcija biće trajno obrisani. Ovo ne može da se vrati.</p>
    <label class="field"><span>Za potvrdu upiši svoje korisničko ime</span><input name="potvrda" autocomplete="off" autocapitalize="none" spellcheck="false" required></label>
    <p class="form-msg" id="obrisiMsg" role="alert"></p>
    <div class="row"><button type="button" class="btn btn-ghost" data-close>Odustani</button><button class="btn btn-danger" type="submit">${ikona("trash")}Obriši zauvek</button></div></form>`);
  document.querySelector("#obrisiForm input").focus();
});
document.addEventListener("submit", async (e) => {
  const f = e.target;
  if (f.id !== "obrisiForm") return;
  e.preventDefault();
  const msg = document.getElementById("obrisiMsg"), potvrda = f.potvrda.value.trim();
  if (potvrda !== SERVER.ime) { msg.textContent = `Upiši tačno: ${SERVER.ime}`; return; }
  const dugme = f.querySelector("[type=submit]"); dugme.disabled = true; dugme.lastChild.textContent = "Brišem…";
  try {
    await SERVER.obrisiNalog(potvrda);
    zatvoriModal();
    toast("Nalog je obrisan. Hvala što si bio deo Geek Srbije.", "check");
    idiNa("/");
  } catch (err) { msg.textContent = porukaGreske(err); dugme.disabled = false; dugme.lastChild.textContent = "Obriši zauvek"; }
});

// Fotografije u porukama: slanje (smanjena na 1400 px) i prikaz preko kratkotrajnih potpisanih adresa
document.addEventListener("change", async (e) => {
  const inp = e.target.closest?.("[data-poruka-foto]");
  if (!inp || !inp.files?.[0]) return;
  const conv = inp.dataset.porukaFoto, lbl = inp.closest("label");
  lbl.classList.add("salje");
  try { await SERVER.posaljiSlikuUPoruci(conv, await smanjiSliku(inp.files[0], 1400, 0.82)); otvoriRazgovor(conv); }
  catch (err) { toast(porukaGreske(err), "close"); }
  lbl.classList.remove("salje"); inp.value = "";
});
function ucitajSlikePoruka() {
  document.querySelectorAll("[data-poruka-slika] img:not([src])").forEach((img) => {
    SERVER.adresaSlikePoruke(img.parentElement.dataset.porukaSlika).then((u) => { img.src = u; }, () => { img.alt = "Fotografija nije dostupna"; });
  });
}
new MutationObserver(() => { if (document.querySelector("[data-poruka-slika] img:not([src])")) ucitajSlikePoruka(); }).observe(document.getElementById("app"), { childList: true, subtree: true });
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-poruka-slika]");
  if (!b) return;
  const src = b.querySelector("img")?.src;
  if (src) otvoriLightbox([src], 0, "Fotografija iz poruke");
});
