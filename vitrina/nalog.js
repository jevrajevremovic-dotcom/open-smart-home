// Nalog i poruke (rade samo kada je sajt povezan sa Supabase-om).
"use strict";

/* ---------- prijava, registracija, nalog ---------- */
RUTE.prijava = (_, params) => {
  if (!SERVER) return { naslov: "Prijava", html: `<section class="section">${prazno("user", "Nalozi rade tek kada je sajt povezan sa serverom. U demo verziji sve se čuva u ovom pregledaču.", "#/", "Početna")}</section>` };
  const posle = params.get("posle") || "#/";
  if (SERVER.korisnik) {
    const k = SERVER.korisnik;
    return { naslov: "Moj nalog", html: `<section class="form">
      <span class="eyebrow">${ikona("user", "sm")} Moj nalog</span>
      <h1>@${esc(k.ime)}</h1>
      <p class="muted">${esc(k.email)}${k.proveren ? ` · <span class="verified">${ikona("verified", "sm")} Proveren prodavac</span>` : ""}</p>
      <form class="form-card" id="profilForm">
        <label class="field"><span>Korisničko ime</span><input name="username" required pattern="[a-z0-9_]{3,24}" value="${esc(k.ime)}" autocomplete="username">
          <span class="help">3–24 znaka: mala slova, brojevi i donja crta.</span></label>
        <label class="field"><span>Grad</span><select name="city"><option value="">Nije izabran</option>${GRADOVI.map((g) => `<option ${k.grad === g ? "selected" : ""}>${g}</option>`).join("")}</select></label>
        <label class="field"><span>O meni</span><textarea name="bio" rows="3" maxlength="500" placeholder="Šta skupljaš, šta menjaš…">${esc(k.bio || "")}</textarea></label>
        <p class="form-msg" id="profilMsg" role="alert"></p>
        <div class="row" style="margin-top:18px"><button class="btn btn-primary" type="submit">Sačuvaj</button><a class="btn" href="#/prodavac/${encodeURIComponent(k.ime)}">Javni profil</a><button class="btn btn-ghost" type="button" data-odjava>Odjavi se</button></div>
      </form>
      ${SERVER.moderator ? `<a class="panel shop-compare" href="#/admin"><span class="si">${ikona("shield")}</span><span style="flex:1"><b>Administracija</b><span class="small muted" style="display:block">Prijave, oglasi, korisnici i dnevnik</span></span>${ikona("arrow")}</a>` : ""}
      <h2 style="margin:32px 0 14px;font-size:26px">Moji oglasi</h2><div id="mojiOglasi"><p class="muted">Učitavam…</p></div>
      </section>`, posle: () => mojiOglasiHtml().then((h) => { const el = document.getElementById("mojiOglasi"); if (el) el.innerHTML = h; }) };
  }
  const registracija = params.get("r") === "1";
  return { naslov: registracija ? "Napravi nalog" : "Prijava", html: `<section class="form auth-form">
    <span class="eyebrow">${ikona("user", "sm")} ${registracija ? "Novi nalog" : "Dobrodošao nazad"}</span>
    <h1>${registracija ? "Napravi nalog" : "Prijavi se"}</h1>
    <p class="muted">${registracija ? "Nalog ti treba za licitiranje, poruke, listu želja i objavljivanje oglasa." : "Nemaš nalog?"} <a class="link" href="#/prijava?${registracija ? "" : "r=1&"}posle=${encodeURIComponent(posle)}">${registracija ? "Već imam nalog" : "Napravi ga za minut"}</a></p>
    <form class="form-card" id="authForm" data-r="${registracija ? 1 : 0}" data-posle="${esc(posle)}">
      ${registracija ? `<label class="field"><span>Korisničko ime</span><input name="username" required pattern="[a-z0-9_]{3,24}" autocomplete="username" placeholder="zagor_fan">
        <span class="help">3–24 znaka: mala slova, brojevi i donja crta.</span></label>
        <label class="field"><span>Grad</span><select name="city"><option value="">Nije izabran</option>${GRADOVI.map((g) => `<option>${g}</option>`).join("")}</select></label>` : ""}
      <label class="field"><span>E-mail</span><input name="email" type="email" required autocomplete="email" placeholder="ime@primer.rs"></label>
      <label class="field"><span>Lozinka</span><input name="password" type="password" required minlength="6" autocomplete="${registracija ? "new-password" : "current-password"}"></label>
      <p class="form-msg" id="authMsg" role="alert"></p>
      <button class="btn btn-primary btn-block" type="submit" style="margin-top:18px">${registracija ? "Napravi nalog" : "Prijavi se"}</button>
      ${registracija ? "" : `<button class="btn btn-ghost btn-block" type="button" data-magic style="margin-top:10px">${ikona("message")}Pošalji mi link za prijavu</button>`}
    </form></section>` };
};

document.addEventListener("submit", async (e) => {
  const f = e.target;
  if (f.id === "authForm") {
    e.preventDefault();
    const d = Object.fromEntries(new FormData(f)), msg = document.getElementById("authMsg");
    const dugme = f.querySelector("[type=submit]"); dugme.disabled = true; msg.textContent = "";
    try {
      if (f.dataset.r === "1") {
        if (PRODAVCI[d.username]) throw new Error("To korisničko ime je zauzeto.");
        const { data, error } = await SERVER.sb.auth.signUp({ email: d.email, password: d.password, options: { data: { username: d.username, city: d.city || null } } });
        if (error) throw error;
        if (!data.session) { msg.className = "form-msg ok"; msg.textContent = "Poslali smo ti e-mail. Klikni na link da potvrdiš nalog."; dugme.disabled = false; return; }
      } else {
        const { error } = await SERVER.sb.auth.signInWithPassword({ email: d.email, password: d.password });
        if (error) throw error;
      }
      await SERVER.prijavaIzSesije(); await SERVER.osveziKorisnika(); await SERVER.ucitajProdavce();
      toast(`Zdravo, @${SERVER.ime}`, "user");
      location.hash = f.dataset.posle || "#/";
    } catch (err) { msg.className = "form-msg"; msg.textContent = porukaGreske(err); dugme.disabled = false; }
  } else if (f.id === "profilForm") {
    e.preventDefault();
    const d = Object.fromEntries(new FormData(f)), msg = document.getElementById("profilMsg");
    try { await SERVER.sacuvajProfil({ username: d.username, city: d.city || null, bio: d.bio || null }); toast("Profil je sačuvan", "check"); ruta(); }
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
    try { await SERVER.recenzija(f.dataset.prodavac, +d.ocena, d.tekst.trim()); toast("Hvala na recenziji", "star"); ruta(); }
    catch (err) { msg.textContent = /row-level/i.test(err.message) ? "Recenziju možeš da ostaviš kada prodavac označi kao prodat oglas o kom ste se dopisivali." : /duplicate/i.test(err.message) ? "Već si ocenio ovog prodavca." : porukaGreske(err); }
  }
});

document.addEventListener("click", async (e) => {
  if (e.target.closest("[data-odjava]")) { await SERVER.sb.auth.signOut(); toast("Odjavljen si", "user"); location.hash = "#/"; return; }
  if (e.target.closest("[data-magic]")) {
    const f = document.getElementById("authForm"), msg = document.getElementById("authMsg");
    if (!f.email.checkValidity()) { msg.textContent = "Upiši ispravan e-mail."; f.email.focus(); return; }
    const { error } = await SERVER.sb.auth.signInWithOtp({ email: f.email.value, options: { shouldCreateUser: false, emailRedirectTo: location.origin + location.pathname } });
    msg.className = error ? "form-msg" : "form-msg ok";
    msg.textContent = error ? porukaGreske(error) : "Ako nalog postoji, link za prijavu je poslat na e-mail.";
  }
  const st = e.target.closest("[data-status]");
  if (st) {
    const [id, status] = st.dataset.status.split(":");
    if (status === "removed" && !confirm("Ukloniti oglas? Neće se više prikazivati na sajtu.")) return;
    try { await SERVER.promeniStatus(id, status); toast(status === "sold" ? "Oglas je označen kao prodat" : "Oglas je uklonjen", "check"); location.hash = "#/prodavac/" + encodeURIComponent(ja()); }
    catch (err) { toast(porukaGreske(err), "close"); }
  }
});

/* ---------- poruke ---------- */
let razgovoriKes = null;
RUTE.poruke = ([convId]) => {
  if (!SERVER) return { naslov: "Poruke", html: `<section class="section">${prazno("message", "Poruke rade kada je sajt povezan sa serverom.", "#/", "Početna")}</section>` };
  if (!SERVER.korisnik) { setTimeout(traziPrijavu); return { naslov: "Poruke", html: "" }; }
  SERVER.razgovori().then((r) => { razgovoriKes = r; crtajPoruke(convId); }).catch((err) => toast(porukaGreske(err), "close"));
  return { naslov: "Poruke", html: `<section class="section"><div class="cene-head"><div><span class="eyebrow">${ikona("message", "sm")} Dopisivanje</span><h1>Poruke</h1></div></div>
    <div class="inbox" id="inbox"><p class="muted">Učitavam…</p></div></section>` };
};

function crtajPoruke(convId) {
  const box = document.getElementById("inbox");
  if (!box || !razgovoriKes) return;
  if (!razgovoriKes.length) { box.innerHTML = prazno("message", "Još nemaš poruka. Kada pišeš prodavcu ili ti neko piše, razgovor će se pojaviti ovde.", "#/oglasi", "Pregledaj oglase"); return; }
  const izabran = razgovoriKes.find((c) => String(c.id) === String(convId));
  const nacrt = document.getElementById("odgovorTekst"), imaoFokus = document.activeElement === nacrt, tekst = nacrt?.value || "";
  box.classList.toggle("has-thread", !!izabran);
  box.innerHTML = `<ul class="conv-list" aria-label="Razgovori">${razgovoriKes.map((c) => `<li><a class="conv ${izabran?.id === c.id ? "on" : ""}" href="#/poruke/${c.id}">
      <span class="avatar" aria-hidden="true">${esc((c.sagovornik || "?")[0].toUpperCase())}</span>
      <span class="conv-main"><b>@${esc(c.sagovornik)}</b><span class="small muted">${esc(c.listing?.title || "")}</span>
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
  return `<header class="thread-head"><a class="btn btn-ghost back-btn" href="#/poruke" aria-label="Nazad na razgovore">${ikona("left")}</a>
      <div><b>@${esc(c.sagovornik)}</b><a class="small link" href="#/oglas/${c.listing_id}">${esc(c.listing?.title || "Oglas")}</a></div></header>
    <ol class="msgs" id="poruke-lista">${c.poruke.map((m) => `<li class="msg ${m.sender_id === SERVER.korisnik.id ? "mine" : ""} ${m.kind === "trade" ? "trade-msg" : ""}">
      ${m.kind === "trade" ? `<span class="badge b-trade">${ikona("swap")}Ponuda za razmenu</span>` : ""}
      <p>${esc(m.body).replace(/\n/g, "<br>")}</p><time class="small muted">${vreme(m.created_at)}${m.sender_id === SERVER.korisnik.id && m.read_at ? " · pročitano" : ""}</time>
      ${m.sender_id !== SERVER.korisnik.id ? dugmePrijavi({ message_id: m.id, reported_user_id: m.sender_id }, "Prijavi") : ""}</li>`).join("")}</ol>
    <form class="reply" id="odgovorForm" data-conv="${c.id}"><label class="sr" for="odgovorTekst">Odgovor</label>
      <textarea id="odgovorTekst" name="tekst" rows="2" maxlength="2000" placeholder="Napiši poruku…" required></textarea>
      <button class="btn btn-primary" type="submit" aria-label="Pošalji">${ikona("arrow")}</button></form>`;
}
async function otvoriRazgovor(convId) {
  razgovoriKes = await SERVER.razgovori();
  crtajPoruke(convId);
}
document.addEventListener("keydown", (e) => {
  if (e.key === "Enter" && !e.shiftKey && e.target.id === "odgovorTekst") { e.preventDefault(); e.target.form.requestSubmit(); }
});
