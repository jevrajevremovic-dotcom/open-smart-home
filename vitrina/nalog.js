// Nalog i poruke (rade samo kada je sajt povezan sa Supabase-om).
"use strict";

/* ---------- prijava, registracija, nalog ---------- */
RUTE.prijava = (_, params) => {
  if (!SERVER) return { naslov: "Prijava", html: `<section class="section">${prazno("user", "Nalozi rade tek kada je sajt povezan sa serverom. U demo verziji sve se čuva u ovom pregledaču.", "/", "Početna")}</section>` };
  const posle = params.get("posle") || "/";
  if (SERVER.korisnik) {
    const k = SERVER.korisnik;
    return { naslov: "Moj nalog", html: `<section class="form nalog-strana">
      <span class="eyebrow">${ikona("user", "sm")} Moj nalog</span>
      <h1>@${esc(k.ime)}</h1>
      <p class="muted">${esc(k.email)}${k.proveren ? ` · <span class="verified">${ikona("verified", "sm")} Proveren prodavac</span>` : ""}</p>
      <nav class="nalog-precice" aria-label="Moje strane">
        <a href="/kolekcija">${ikona("shelf")}<b>Moja polica</b><span>${kolekcija().length ? `${kolekcija().length} na polici` : "kolekcija"}</span></a>
        <a href="/prodavac/${encodeURIComponent(k.ime)}">${ikona("user")}<b>Javni profil</b><span>kako te drugi vide</span></a>
        <a href="/zelje">${ikona("heart")}<b>Lista želja</b><span>sačuvani oglasi</span></a>
        <a href="/serijali">${ikona("tag")}<b>Serijali</b><span>šta ti fali</span></a>
        <a href="/trazim">${ikona("bell")}<b>Tražim</b><span>obaveštenja o novom</span></a>
        <a href="/poruke">${ikona("message")}<b>Poruke</b><span>razgovori</span></a>
      </nav>
      <section class="nalog-oglasi"><div class="section-head"><div><h2>Moji oglasi</h2></div></div><div id="mojiOglasi">${skeletKartice(4)}</div></section>
      <section class="nalog-polica"><div class="section-head"><div><h2>Moja polica</h2></div><a href="/kolekcija">${kolekcija().length ? "Uredi policu" : "Dodaj na policu"} ${ikona("arrow", "sm")}</a></div>
        ${kolekcija().length ? `<div class="daska" role="list">${kolekcija().slice(0, 8).map(policaKnjiga).join("")}</div>
          <p class="small muted">Predmeti sa police se vide na tvom javnom profilu. Nabavne cene vidiš samo ti.</p>`
          : prazno("shelf", "Dodaj predmete koje imaš, i one koji nisu na prodaju. Vide se na tvom profilu.", "/kolekcija", "Dodaj na policu")}</section>
      <h2 style="margin:28px 0 12px;font-size:30px">Podešavanja naloga</h2>
      <form class="form-card" id="profilForm">
        <label class="field"><span>Korisničko ime</span><input name="username" required pattern="[a-z0-9_]{3,24}" value="${esc(k.ime)}" autocomplete="username">
          <span class="help">3–24 znaka: mala slova, brojevi i donja crta.</span></label>
        <label class="field"><span>Grad</span><select name="city"><option value="">Nije izabran</option>${GRADOVI.map((g) => `<option ${k.grad === g ? "selected" : ""}>${g}</option>`).join("")}</select></label>
        <fieldset class="field"><legend>Kontakt <span class="muted small">(privatno: drugi vide samo ono što označiš)</span></legend>
          <div class="two"><label class="field" style="margin:0"><span class="small">Ime i prezime</span><input name="full_name" maxlength="80" autocomplete="name" value="${esc(k.imePrezime || "")}"></label>
          <label class="field" style="margin:0"><span class="small">Broj telefona</span><input name="phone" type="tel" maxlength="20" autocomplete="tel" inputmode="tel" value="${esc(k.telefon || "")}" placeholder="064 123 4567"></label></div>
          <span class="small" style="display:block;margin-top:12px;font-weight:600">Šta se vidi na profilu i oglasima</span>
          <label class="check-inline"><input type="checkbox" name="show_name" ${k.prikaziIme ? "checked" : ""}> Ime i prezime</label>
          <label class="check-inline"><input type="checkbox" name="show_phone" ${k.prikaziTelefon ? "checked" : ""}> Broj telefona, sa dugmadima za poziv, Viber i WhatsApp (samo prijavljenim korisnicima)</label>
          <span class="help">Korisničko ime, grad i oglasi se uvek vide.</span></fieldset>
        <label class="field"><span>O meni</span><textarea name="bio" rows="3" maxlength="500" placeholder="Šta skupljaš, šta menjaš…">${esc(k.bio || "")}</textarea></label>
        <fieldset class="field"><legend>Popust kad kupac uzme više stvari <span class="muted small">(nije obavezno)</span></legend>
          <div class="two"><label class="field" style="margin:0"><span class="small">Od koliko stvari</span><select name="bundle_min"><option value="">Bez popusta</option>${[2, 3, 4, 5].map((n) => `<option value="${n}" ${k.paketMin === n ? "selected" : ""}>${n} ili više</option>`).join("")}</select></label>
          <label class="field" style="margin:0"><span class="small">Popust (%)</span><input name="bundle_pct" type="number" min="1" max="50" step="1" value="${k.paketPct || ""}" placeholder="npr. 10"></label></div>
          <span class="help">Kupci vide popust na tvojim oglasima i mogu da pošalju jednu ponudu za više stvari.</span></fieldset>
        <label class="field check-inline" style="margin-top:16px"><input type="checkbox" name="email_notifications" ${k.emailObavestenja ? "checked" : ""}> Šalji mi obaveštenja e-mailom (poruke, ponude, kraj licitacija, „Tražim“)</label>
        <label class="field check-inline" style="margin-top:8px"><input type="checkbox" name="nedeljni_pregled" ${k.nedeljniPregled ? "checked" : ""}> Nedeljni pregled petkom: novi oglasi u kategorijama koje te zanimaju, licitacije koje ističu i sledeći sajmovi</label>
        <p class="form-msg" id="profilMsg" role="alert"></p>
        <div class="row" style="margin-top:18px"><button class="btn btn-primary" type="submit">Sačuvaj</button><a class="btn" href="/prodavac/${encodeURIComponent(k.ime)}">Javni profil</a><button class="btn btn-ghost" type="button" data-odjava>Odjavi se</button><a class="btn btn-ghost" href="/nova-lozinka">Promeni lozinku</a></div>
      </form>
      ${odmorPanel()}
      ${pushPanelHtml()}
      <div style="margin-top:12px">${dugmeInstaliraj("btn btn-ghost")}</div>
      ${SERVER.moderator ? `<a class="panel shop-compare" href="/admin"><span class="si">${ikona("shield")}</span><span style="flex:1"><b>Administracija</b><span class="small muted" style="display:block">Prijave, oglasi, korisnici i dnevnik</span></span>${ikona("arrow")}</a>` : ""}
      <details class="panel danger-zone" style="margin-top:32px"><summary><b>Obriši nalog</b></summary>
        <p class="small muted" style="margin-top:10px">Brišu se profil, svi tvoji oglasi i fotografije, poruke, ponude, kolekcija, serijali, lista želja i obaveštenja. Ovo ne može da se vrati.
        Predmeti koje si dodao u katalog i predloženi događaji ostaju na sajtu, bez tvog imena.</p>
        <button class="btn btn-danger" type="button" data-obrisi-nalog style="margin-top:12px">${ikona("trash")}Obriši nalog zauvek</button></details>
      </section>`, posle: () => (osveziPushPanel(), mojiOglasiHtml()).then((h) => { const el = document.getElementById("mojiOglasi"); if (el) el.innerHTML = h; }) };
  }
  const registracija = params.get("r") === "1";
  return { naslov: registracija ? "Napravi nalog" : "Prijava", html: `<section class="form auth-form">
    <span class="eyebrow">${ikona("user", "sm")} ${registracija ? "Novi nalog" : "Dobrodošao nazad"}</span>
    <h1>${registracija ? "Napravi nalog" : "Prijavi se"}</h1>
    <p class="muted">${registracija ? "Nalog ti treba za licitiranje, poruke, listu želja i objavljivanje oglasa." : "Nemaš nalog?"} <a class="link" href="/prijava?${registracija ? "" : "r=1&"}posle=${encodeURIComponent(posle)}">${registracija ? "Već imam nalog" : "Napravi ga za minut"}</a></p>
    <form class="form-card" id="authForm" data-r="${registracija ? 1 : 0}" data-posle="${esc(posle)}" novalidate>
      ${registracija ? `<label class="field"><span>Korisničko ime</span><input name="username" required pattern="[a-z0-9_]{3,24}" maxlength="24" autocomplete="nickname" autocapitalize="none" autocorrect="off" spellcheck="false" placeholder="zagor_fan">
        <span class="help">3–24 znaka: mala slova, brojevi i donja crta. Velika slova i razmake pretvaramo sami.</span></label>
        <label class="field"><span>Grad</span><select name="city"><option value="">Nije izabran</option>${GRADOVI.map((g) => `<option>${g}</option>`).join("")}</select></label>
        <label class="field"><span>Ime i prezime</span><input name="full_name" required maxlength="80" autocomplete="name" placeholder="Marko Marković"></label>
        <label class="field"><span>Broj telefona</span><input name="phone" type="tel" required maxlength="20" autocomplete="tel" inputmode="tel" placeholder="064 123 4567">
          <span class="help">Ime i telefon su privatni. Ispod biraš šta drugi vide; sve menjaš kasnije u nalogu.</span></label>
        <fieldset class="field prikaz-izbor"><legend>Šta se vidi na profilu i oglasima</legend>
          <label class="check-inline"><input type="checkbox" name="show_name"> Ime i prezime</label>
          <label class="check-inline"><input type="checkbox" name="show_phone"> Broj telefona (samo prijavljenim korisnicima)</label></fieldset>` : ""}
      <label class="field"><span>E-mail</span><input name="email" type="email" required autocomplete="email" placeholder="ime@primer.rs"></label>
      <label class="field"><span>Lozinka</span><input name="password" type="password" required minlength="6" autocomplete="${registracija ? "new-password" : "current-password"}"></label>
      ${turnstileHtml()}<p class="form-msg" id="authMsg" role="alert"></p>
      ${registracija ? `<p class="small muted" style="margin-top:14px">Pravljenjem naloga prihvataš <a class="link" href="/uslovi" target="_blank">Pravila korišćenja</a> i <a class="link" href="/privatnost" target="_blank">Politiku privatnosti</a>.</p>` : ""}
      <button class="btn btn-primary btn-block" type="submit" style="margin-top:18px">${registracija ? "Napravi nalog" : "Prijavi se"}</button>
      ${registracija ? "" : `<button class="btn btn-ghost btn-block" type="button" data-magic style="margin-top:10px">${ikona("message")}Pošalji mi link za prijavu</button>
        <p style="text-align:center;margin-top:12px"><button type="button" class="foot-btn link" data-zaboravio>Zaboravio si lozinku?</button></p>`}
    </form></section>`, posle: pokreniTurnstile };
};

document.addEventListener("submit", async (e) => {
  const f = e.target;
  if (f.id === "authForm") {
    e.preventDefault();
    const d = Object.fromEntries(new FormData(f)), msg = document.getElementById("authMsg");
    // Sopstvena provera umesto oblačića pregledača (njih na računaru zna da prekrije ponuda za lozinke)
    const greska = (polje, tekst) => { msg.className = "form-msg"; msg.textContent = tekst; f[polje].focus(); f[polje].setAttribute("aria-invalid", "true"); };
    f.querySelectorAll("[aria-invalid]").forEach((x) => x.removeAttribute("aria-invalid"));
    if (f.dataset.r === "1" && !/^[a-z0-9_]{3,24}$/.test(d.username || "")) return greska("username", "Korisničko ime: 3–24 znaka, samo mala slova (bez č, ć, š, ž, đ), brojevi i donja crta.");
    if (f.dataset.r === "1" && (d.full_name || "").trim().length < 2) return greska("full_name", "Upiši ime i prezime.");
    if (f.dataset.r === "1" && !TELEFON_RE.test((d.phone || "").trim())) return greska("phone", "Upiši broj telefona, na primer 064 123 4567.");
    if (!f.email.checkValidity()) return greska("email", "Upiši ispravnu e-mail adresu.");
    if ((d.password || "").length < 6) return greska("password", "Lozinka mora imati bar 6 znakova.");
    const dugme = f.querySelector("[type=submit]"); dugme.disabled = true; msg.textContent = "";
    try {
      if (f.dataset.r === "1") {
        if (PRODAVCI[d.username]) throw new Error("To korisničko ime je zauzeto.");
        const { data, error } = await SERVER.sb.auth.signUp({ email: d.email, password: d.password, options: { data: { username: d.username, city: d.city || null, full_name: d.full_name.trim(), phone: d.phone.trim(), show_name: !!d.show_name, show_phone: !!d.show_phone }, emailRedirectTo: location.origin + location.pathname, captchaToken: await captchaToken() } });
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
    const d = Object.fromEntries(new FormData(f)), msg = document.getElementById("profilMsg");
    if ((d.phone || "").trim() && !TELEFON_RE.test(d.phone.trim())) { msg.textContent = "Broj telefona nije ispravan (npr. 064 123 4567)."; return; }
    if (d.show_phone && !(d.phone || "").trim()) { msg.textContent = "Upiši broj telefona da bi mogao da ga prikažeš."; return; }
    try { await SERVER.sacuvajProfil({ username: d.username, city: d.city || null, bio: d.bio || null, email_notifications: !!d.email_notifications,
      bundle_min: d.bundle_min && d.bundle_pct ? +d.bundle_min : null, bundle_pct: d.bundle_min && d.bundle_pct ? +d.bundle_pct : null }, !!d.nedeljni_pregled, { full_name: (d.full_name || "").trim() || null, phone: (d.phone || "").trim() || null, show_name: !!d.show_name, show_phone: !!d.show_phone }); toast("Profil je sačuvan", "check"); ruta(); }
    catch (err) { msg.textContent = /duplicate|unique/i.test(err.message) ? "To korisničko ime je zauzeto." : porukaGreske(err); }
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
    try { await SERVER.promeniStatus(id, status); toast(status === "sold" ? "Oglas je označen kao prodat" : "Oglas je uklonjen", "check"); trenutna().startsWith("/prijava") ? ruta() : idiNa("/prodavac/" + encodeURIComponent(ja())); }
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
        <span class="avatar" aria-hidden="true">${esc(c.buyer.username[0].toUpperCase())}</span><span><b>@${esc(c.buyer.username)}</b><span class="small muted" style="display:block">pisao ${new Date(c.created_at).toLocaleDateString("sr-Latn-RS")}</span></span></label>`).join("")}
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
    trenutna().startsWith("/prijava") ? ruta() : idiNa("/prodavac/" + encodeURIComponent(ja()));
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

function crtajPoruke(convId) {
  const box = document.getElementById("inbox");
  if (!box || !razgovoriKes) return;
  if (!razgovoriKes.length) { box.innerHTML = prazno("message", "Još nemaš poruka. Kada pišeš prodavcu ili ti neko piše, razgovor će se pojaviti ovde.", "/oglasi", "Pregledaj oglase"); return; }
  const izabran = razgovoriKes.find((c) => String(c.id) === String(convId));
  const nacrt = document.getElementById("odgovorTekst"), imaoFokus = document.activeElement === nacrt, tekst = nacrt?.value || "";
  box.classList.toggle("has-thread", !!izabran);
  box.innerHTML = `<ul class="conv-list" aria-label="Razgovori">${razgovoriKes.map((c) => `<li><a class="conv ${izabran?.id === c.id ? "on" : ""}" href="/poruke/${c.id}">
      <span class="avatar" aria-hidden="true">${esc((c.sagovornik || "?")[0].toUpperCase())}</span>
      <span class="conv-main"><b>@${esc(c.sagovornik)}</b><span class="small muted">${esc(c.listing?.title || "Direktna poruka")}</span>
      <span class="small conv-last">${c.poslednja ? esc((c.poslednja.sender_id === SERVER.korisnik.id ? "Ti: " : "") + c.poslednja.body) : ""}</span></span>
      ${c.neprocitano ? `<span class="count" data-n="${c.neprocitano}">${c.neprocitano}</span>` : ""}</a></li>`).join("")}</ul>
    <div class="thread" id="thread">${izabran ? nitHtml(izabran) : `<p class="muted thread-empty">Izaberi razgovor.</p>`}</div>`;
  if (izabran) {
    const t = document.getElementById("poruke-lista"); if (t) t.scrollTop = t.scrollHeight;
    const ta = document.getElementById("odgovorTekst"); ta.value = tekst; if (imaoFokus) ta.focus();
    if (izabran.neprocitano) SERVER.oznaciProcitano(izabran.id).then(() => { izabran.neprocitano = 0; });
  }
}
function nitHtml(c) {
  const vreme = (iso) => new Date(iso).toLocaleString("sr-Latn-RS", { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" });
  const ime = c.sagovornik || "", profil = `/prodavac/${encodeURIComponent(ime)}`, l = c.listing;
  const slika = l && (l.thumb || l.photos?.[0]) ? SERVER.url(l.thumb || l.photos[0]) : "";
  setTimeout(() => ucitajOceneSagovornika(c), 0);
  return `<header class="thread-head"><a class="btn btn-ghost back-btn" href="/poruke" aria-label="Nazad na razgovore">${ikona("left")}</a>
      <div class="th-ko"><a href="${profil}"><b>@${esc(ime)}</b></a> ${novBedz(PRODAVCI[ime])}<span class="th-ocene" id="thOcene">${oceneSagovornikaHtml(c)}</span></div>
      <div class="th-akcije"><a class="btn btn-ghost btn-sm" href="${profil}">${ikona("tag", "sm")}Svi oglasi</a>
        ${PRODAVCI[ime] ? `<button type="button" class="btn btn-primary btn-sm" data-oceni-korisnika="${esc(ime)}" data-oglas="${c.listing_id || ""}">${ikona("star", "sm")}Oceni</button>` : ""}
        ${dugmeBlokiraj(ime, "btn-sm-o")}</div></header>
    ${c.listing_id ? `<a class="th-oglas" href="${urlOglasa({ id: c.listing_id, naslov: l?.title })}">
      <span class="th-slika">${slika ? `<img src="${esc(slika)}" alt="" loading="lazy" decoding="async">` : ikona(kat(novaKategorija(l?.category || ""))?.ikona || "package")}</span>
      <span class="th-oglas-tekst"><b>${STATUS_OGLASA_PORUKE[l?.status] ? `<em class="th-status">${STATUS_OGLASA_PORUKE[l.status]}</em> · ` : ""}${esc(l?.title || "Oglas")}</b>
        ${l?.price ? `<span class="th-cena">${rsd(l.final_price || l.price)}</span>` : ""}</span></a>` : ""}
    <div id="ocenaPoziv">${pozivNaOcenuHtml(c)}</div>
    <ol class="msgs" id="poruke-lista"><li class="msg system chat-tip">${SAVETI_KRATKO}</li>${c.poruke.map((m) => `<li class="msg ${m.sender_id === SERVER.korisnik.id ? "mine" : ""} ${m.kind === "trade" ? "trade-msg" : ""} ${m.kind === "system" ? "system" : ""} ${m.kind === "offer" ? "offer-msg" : ""} ${m.kind === "dogovor" ? "offer-msg dogovor-msg" : ""}">
      ${m.kind === "trade" ? `<span class="badge b-trade">${ikona("swap")}Ponuda za razmenu</span>` : ""}
      ${m.kind === "offer" ? ponudaUPoruci(m) : m.kind === "dogovor" ? dogovorUPoruci(m, c) : m.kind === "slika" && m.payload?.put ? `<button type="button" class="poruka-slika" data-poruka-slika="${esc(m.payload.put)}" aria-label="Uvećaj fotografiju"><img alt="Fotografija iz poruke"></button>` : `<p>${esc(m.body).replace(/\n/g, "<br>")}</p>`}${m.sender_id && m.sender_id !== SERVER.korisnik.id && m.kind !== "system" ? upozorenjePrevare(m.body) : ""}<time class="small muted">${vreme(m.created_at)}${m.sender_id === SERVER.korisnik.id && m.read_at ? " · pročitano" : ""}</time>
      ${m.sender_id && m.sender_id !== SERVER.korisnik.id ? dugmePrijavi({ message_id: m.id, reported_user_id: m.sender_id }, "Prijavi") : ""}</li>`).join("")}</ol>
    ${akcijeRazgovora(c)}${brziOdgovoriHtml(c)}
    <form class="reply" id="odgovorForm" data-conv="${c.id}"><label class="sr" for="odgovorTekst">Odgovor</label>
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
async function otvoriRazgovor(convId) {
  razgovoriKes = await SERVER.razgovori();
  crtajPoruke(convId);
}
document.addEventListener("keydown", (e) => {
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
