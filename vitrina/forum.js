/* Geek Srbija: forum. Teme i odgovori su u Supabase-u (pisanje preko RPC funkcija), čitanje ide preko sajta
   (forum-api.php, Cloudflare keš), a fotografije iz objava čuvaju se na hostingu (forum-slika.php). */

const FORUM_OPSTE = [
  { id: "pomoc", naziv: "Pomoć i pitanja", opis: "Kako radi sajt, slanje, plaćanje, saveti", ikona: "shield", boja: "#0E7C86" },
  { id: "procena", naziv: "Procena i identifikacija", opis: "Koje je ovo izdanje i koliko vredi?", ikona: "search", boja: "#A16207" },
  { id: "exyu", naziv: "Ex-YU kolekcionarstvo", opis: "Domaći stripovi, ploče, igračke i sličice", ikona: "star", boja: "#B91C1C" },
  { id: "susreti", naziv: "Sajmovi i susreti", opis: "Ko ide gde, utisci, dogovori", ikona: "calendar", boja: "#6D28D9" },
  { id: "caskanje", naziv: "Ćaskanje", opis: "Sve ostalo što kolekcionare zanima", ikona: "message", boja: "#374151" },
];
const forumKat = (id) => FORUM_OPSTE.find((k) => k.id === id) || KATEGORIJE.find((k) => k.id === id) || { id, naziv: id, ikona: "message", boja: "#374151" };
const slugTeme = (t) => `${t.id}-${bezKvacica(t.title || "").replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "").slice(0, 60)}`;
const FORUM_LOKALNO = /^(localhost|127\.0\.0\.1)$/.test(location.hostname);
const ODGOVORA_PO_STRANI = 40;
const MAX_FORUM_SLIKA = 4;
const odgovoraTekst = (n) => (n % 10 === 1 && n % 100 !== 11 ? "odgovor" : [2, 3, 4].includes(n % 10) && ![12, 13, 14].includes(n % 100) ? "odgovora" : "odgovora");
const temaTekst = (n) => `${n} ${n % 10 === 1 && n % 100 !== 11 ? "tema" : [2, 3, 4].includes(n % 10) && ![12, 13, 14].includes(n % 100) ? "teme" : "tema"}`;
function kadPre(iso) {
  const s = (Date.now() - Date.parse(iso)) / 1000;
  if (s < 60) return "upravo";
  if (s < 3600) return `pre ${Math.floor(s / 60)} min`;
  if (s < 86400) return `pre ${Math.floor(s / 3600)} h`;
  if (s < 7 * 86400) { const d = Math.floor(s / 86400); return d === 1 ? "juče" : `pre ${d} dana`; }
  return new Date(iso).toLocaleDateString("sr-Latn-RS", { day: "numeric", month: "short", year: "numeric" });
}

/* ---------------------------------------------------------------- čitanje */
const AUTOR_TEME = "autor:profiles!forum_threads_author_id_fkey(username),poslednji:profiles!forum_threads_last_author_id_fkey(username)";
const POLJA_TEME = `id,category,title,created_at,last_post_at,replies,locked,pinned,${AUTOR_TEME}`;
async function forumApi(upit, sveze = false) {
  const modTema = SERVER?.moderator && /(^|&)tema=/.test(upit);
  if (!FORUM_LOKALNO && !modTema) {
    const r = await fetch(`/forum-api.php?${upit}${sveze ? `&sveze=${Date.now()}` : ""}`);
    const d = await r.json().catch(() => ({}));
    if (!r.ok) throw new Error(d.greska || "Forum trenutno ne odgovara");
    return d;
  }
  // Lokalni razvoj (bez PHP-a): isti upiti direktno na Supabase
  const p = new URLSearchParams(upit), sb = SERVER.sb, ok = (r) => { if (r.error) throw r.error; return r.data; };
  const strana = Math.max(1, +p.get("strana") || 1);
  if (p.has("pregled")) return { kategorije: ok(await sb.rpc("forum_pregled")), teme: ok(await sb.from("forum_threads").select(POLJA_TEME).eq("removed", false).order("last_post_at", { ascending: false }).limit(12)) };
  if (p.has("kat")) { const t = ok(await sb.from("forum_threads").select(POLJA_TEME).eq("removed", false).eq("category", p.get("kat")).order("pinned", { ascending: false }).order("last_post_at", { ascending: false }).range((strana - 1) * 25, strana * 25)); return { teme: t.slice(0, 25), jos: t.length > 25 }; }
  if (p.has("trazi")) return { teme: ok(await sb.from("forum_threads").select(POLJA_TEME).eq("removed", false).ilike("title", `%${p.get("trazi")}%`).order("last_post_at", { ascending: false }).limit(30)) };
  if (p.has("tema")) {
    let tq = sb.from("forum_threads").select(POLJA_TEME + ",author_id,removed").eq("id", +p.get("tema"));
    if (!modTema) tq = tq.eq("removed", false);
    const t = ok(await tq);
    if (!t.length) throw new Error("Tema ne postoji ili je uklonjena");
    let oq = sb.from("forum_posts").select("id,body,photos,quote_id,created_at,edited_at,likes,author_id,removed,autor:profiles!forum_posts_author_id_fkey(username)").eq("thread_id", +p.get("tema"));
    if (!modTema) oq = oq.eq("removed", false);
    const o = ok(await oq.order("id").range((strana - 1) * ODGOVORA_PO_STRANI, strana * ODGOVORA_PO_STRANI));
    const imam = new Set(o.map((x) => x.id)), treba = [...new Set(o.map((x) => x.quote_id).filter((x) => x && !imam.has(x)))];
    const citati = treba.length ? ok(await sb.from("forum_posts").select("id,body,autor:profiles!forum_posts_author_id_fkey(username)").eq("removed", false).in("id", treba)) : [];
    return { tema: t[0], odgovori: o.slice(0, ODGOVORA_PO_STRANI), citati, jos: o.length > ODGOVORA_PO_STRANI, strana };
  }
  return {};
}

/* ---------------------------------------------------------------- prikaz */
function katKartica(k, broj) {
  return `<a class="cat f-kat" href="/forum/k/${k.id}" style="background-color:${k.boja}">${ikona(k.ikona)}<div><b>${esc(k.naziv)}</b>
    <small data-forum-broj="${k.id}">${broj ? `${temaTekst(broj.teme)} · ${kadPre(broj.poslednja)}` : k.opis ? esc(k.opis) : "Otvori prvu temu"}</small></div></a>`;
}
function temaRed(t, saKategorijom = true) {
  const k = forumKat(t.category);
  return `<li><a class="f-tema" href="/forum/tema/${slugTeme(t)}" style="--k:${k.boja}">
    <span class="f-tema-ik" aria-hidden="true">${ikona(k.ikona)}</span>
    <span class="f-tema-glavno"><b>${t.pinned ? `<span class="badge f-zakaceno">${ikona("pin")}Zakačeno</span>` : ""}${t.locked ? `<span class="badge f-zakljucano">${ikona("ban")}Zaključano</span>` : ""}${esc(t.title)}</b>
      <span class="small muted">@${esc(t.autor?.username || "bivši član")}${saKategorijom ? ` · ${esc(k.naziv)}` : ""} · ${kadPre(t.created_at)}</span></span>
    <span class="f-tema-broj"><b class="num">${t.replies}</b><span>${odgovoraTekst(t.replies)}</span></span>
    <span class="f-tema-posl small muted">${t.replies ? `poslednji @${esc(t.poslednji?.username || "?")}<br>` : ""}${kadPre(t.last_post_at)}</span></a></li>`;
}
const listaTema = (teme, saKategorijom) => teme.length ? `<ol class="f-teme">${teme.map((t) => temaRed(t, saKategorijom)).join("")}</ol>`
  : prazno("forum", "Još nema tema. Otvori prvu i pitaj kolekcionare ono što te zanima.", "/forum/nova", "Nova tema");
const skeletTema = (n = 5) => `<ol class="f-teme" aria-busy="true">${Array.from({ length: n }, () => `<li><div class="skelet" style="height:74px"></div></li>`).join("")}</ol>`;
const forumGlava = (eyebrow, naslov, opis, dugme = true, kat = "") => `<div class="cene-head f-glava"><div><span class="eyebrow">${eyebrow}</span><h1>${naslov}</h1>${opis ? `<p class="muted">${opis}</p>` : ""}</div>
  ${dugme ? `<a class="btn btn-primary" href="/forum/nova${kat ? `?kat=${kat}` : ""}">${ikona("plus")}Nova tema</a>` : ""}</div>`;

// Tekst objave: bezbedno, sa linkovima, @pominjanjima i redovima
function forumTekst(t) {
  return esc(t)
    .replace(/(https?:\/\/[^\s<]+[^\s<.,;:!?)\]'"])/g, (u) => `<a class="link" href="${u}" target="_blank" rel="nofollow ugc noopener">${u.replace(/^https?:\/\/(www\.)?/, "").slice(0, 60)}${u.length > 70 ? "…" : ""}</a>`)
    .replace(/(^|[^a-zA-Z0-9_/])@([a-zA-Z0-9_]{3,24})/g, (m, pre, ime) => `${pre}<a class="f-pomen" href="/prodavac/${ime.toLowerCase()}">@${ime}</a>`)
    .replace(/\n/g, "<br>");
}

let FORUM_TEMA = null;          // trenutno otvorena tema (podaci sa servera)
let FORUM_SVIDJA = new Set();   // moje „sviđa mi se“ u ovoj temi
let FORUM_PRATIM = false;
let FORUM_CITAT = null;         // { id, ime } objave koju citiram
let FORUM_SLIKE = [];           // URL-ovi otpremljenih fotografija za objavu koja se piše

function objavaHtml(p, t, citati) {
  const ime = p.autor?.username || "bivši član", moja = SERVER?.korisnik?.id === p.author_id, op = p.author_id === t.author_id;
  const prvi = p.id === FORUM_TEMA.prvi, pp = PRODAVCI[ime];
  if (blokiran(ime)) return `<li class="f-objava skrivena" id="o${p.id}"><p class="muted small">${ikona("ban", "sm")}Objava korisnika kog si blokirao je sakrivena.</p></li>`;
  const c = p.quote_id ? [...FORUM_TEMA.sve, ...citati].find((x) => x.id === p.quote_id) : null;
  const uloga = { admin: "Administrator", moderator: "Moderator" }[pp?.uloga];
  const mod = SERVER?.moderator && !moja;
  return `<li class="f-objava ${prvi ? "prva" : ""} ${op ? "op" : ""} ${p.removed ? "uklonjena" : ""}" id="o${p.id}">
    <a class="f-avatar" href="/prodavac/${encodeURIComponent(ime)}" aria-hidden="true" tabindex="-1">${esc(ime[0].toUpperCase())}</a>
    <div class="f-oblak">
      <header class="f-zaglavlje"><a href="/prodavac/${encodeURIComponent(ime)}"><b>@${esc(ime)}</b></a>${uloga ? `<span class="badge f-uloga">${ikona("shield")}${uloga}</span>` : ""}${op ? `<span class="badge f-op">Autor teme</span>` : ""}${p.removed ? `<span class="badge f-uklonjeno">Uklonjeno</span>` : ""}${pp?.proveren ? `<span class="verified small">${ikona("verified", "sm")}</span>` : ""}
        <time class="small muted" datetime="${esc(p.created_at)}" title="${esc(new Date(p.created_at).toLocaleString("sr-Latn-RS"))}">${kadPre(p.created_at)}${p.edited_at ? " · izmenjeno" : ""}</time></header>
      ${c ? `<blockquote class="f-citat"><b>@${esc(c.autor?.username || "?")} je napisao:</b> ${esc(c.body.slice(0, 280))}${c.body.length > 280 ? "…" : ""}</blockquote>` : ""}
      <div class="f-tekst" data-tekst>${forumTekst(p.body)}</div>
      ${p.photos?.length ? `<div class="f-slike">${p.photos.map((u, i) => `<button type="button" class="f-slika" data-forum-slika="${p.id}:${i}" aria-label="Uvećaj fotografiju ${i + 1}"><img src="${esc(u)}" alt="" loading="lazy" decoding="async"></button>`).join("")}</div>` : ""}
      <footer class="f-akcije">
        <button type="button" class="f-svidja ${FORUM_SVIDJA.has(p.id) ? "on" : ""}" data-forum-svidja="${p.id}" ${moja ? "disabled" : ""} aria-pressed="${FORUM_SVIDJA.has(p.id)}" title="${moja ? "Svoju objavu ne možeš da lajkuješ" : "Sviđa mi se"}">${ikona("heart", "sm")}<span>${p.likes || ""}</span></button>
        ${!t.locked && !p.removed ? `<button type="button" class="f-dugme" data-forum-citat="${p.id}">${ikona("message", "sm")}Citiraj</button>` : ""}
        ${(moja && Date.now() - Date.parse(p.created_at) < 7 * 864e5) || SERVER?.moderator ? `<button type="button" class="f-dugme" data-forum-izmeni="${p.id}">${ikona("tag", "sm")}Izmeni</button>` : ""}
        ${(moja || SERVER?.moderator) && !p.removed ? `<button type="button" class="f-dugme" data-forum-obrisi="${p.id}">${ikona("trash", "sm")}${prvi ? "Obriši temu" : "Obriši"}</button>` : ""}
        ${!moja && SERVER?.korisnik && !SERVER?.moderator ? dugmePrijavi({ forum_post_id: p.id, reported_user_id: p.author_id }, "Prijavi") : ""}
      </footer>
      ${SERVER?.moderator ? `<div class="f-mod-traka" role="group" aria-label="Moderacija objave">${ikona("shield", "sm")}
        ${p.removed ? `<button type="button" class="f-dugme" data-forum-vrati="${p.id}">${ikona("undo", "sm")}Vrati</button>` : ""}
        ${mod && p.author_id ? `<button type="button" class="f-dugme" data-mod='{"tip":"korisnik","id":"${p.author_id}","ime":"${esc(ime)}","akcija":"blokiraj"}'>${ikona("ban", "sm")}Blokiraj @${esc(ime)}</button>
          <button type="button" class="f-dugme" data-forum-ocisti="${p.author_id}:${esc(ime)}">${ikona("trash", "sm")}Ukloni sve objave @${esc(ime)}</button>` : ""}
        <a class="f-dugme" href="/prodavac/${encodeURIComponent(ime)}">${ikona("user", "sm")}Profil</a></div>` : ""}
    </div></li>`;
}

function formaOdgovora(t) {
  if (t.locked) return `<div class="rez-panel">${ikona("ban", "sm")}<span>Tema je zaključana: novi odgovori nisu mogući.</span></div>`;
  if (!SERVER?.korisnik) return `<div class="f-prijava"><p>Prijavi se da odgovoriš. Nalog je besplatan i isti kao za oglase.</p><a class="btn btn-primary" href="/prijava?posle=${encodeURIComponent(trenutna())}">Prijava</a></div>`;
  return `<form class="f-forma" id="forumOdgovor" data-tema="${t.id}">
    <span class="f-avatar" aria-hidden="true">${esc((SERVER.ime || "?")[0].toUpperCase())}</span>
    <div class="f-oblak">
      <div id="forumCitat"></div>
      <label class="sr" for="forumTekst">Tvoj odgovor</label>
      <textarea id="forumTekst" name="tekst" rows="4" maxlength="5000" required placeholder="Napiši odgovor… (@ime pominje kolekcionara)"></textarea>
      <ul class="f-nove-slike" id="forumSlikeLista"></ul>
      <p class="form-msg" id="forumMsg" role="alert"></p>
      <div class="f-forma-dugmad">
        <label class="btn btn-ghost f-foto" title="Dodaj fotografije (do ${MAX_FORUM_SLIKA})">${ikona("camera")}<span>Fotografija</span><input type="file" accept="image/*" multiple class="sr" data-forum-foto></label>
        <button class="btn btn-primary" type="submit">${ikona("arrow")}Pošalji</button></div>
    </div></form>`;
}

function strane(t, strana, jos) {
  const ukupno = Math.max(1, Math.ceil((t.replies + 1) / ODGOVORA_PO_STRANI));
  if (ukupno < 2) return "";
  const link = (n) => `/forum/tema/${slugTeme(t)}${n > 1 ? `?strana=${n}` : ""}`;
  return `<nav class="f-strane" aria-label="Strane teme">${Array.from({ length: ukupno }, (_, i) => i + 1).map((n) => n === strana
    ? `<span class="chip on" aria-current="page">${n}</span>` : `<a class="chip" href="${link(n)}">${n}</a>`).join("")}</nav>`;
}

async function crtajTemu(id, strana, sveze = false, skrolDo = null) {
  const box = document.getElementById("forumTema");
  if (!box) return;
  let d;
  try {
    // „posl“: poslednja strana (link iz obaveštenja); prvo se sazna broj odgovora
    if (strana === "posl") { const prvo = await forumApi(`tema=${id}`, sveze); strana = Math.max(1, Math.ceil((prvo.tema.replies + 1) / ODGOVORA_PO_STRANI)); d = strana === 1 ? prvo : await forumApi(`tema=${id}&strana=${strana}`, sveze); }
    else d = await forumApi(`tema=${id}&strana=${strana}`, sveze);
  } catch (err) { box.innerHTML = prazno("message", esc(err.message || "Tema ne postoji ili je uklonjena."), "/forum", "Nazad na forum"); return; }
  const t = d.tema, k = forumKat(t.category);
  FORUM_TEMA = { ...t, sve: d.odgovori, prvi: strana === 1 ? d.odgovori[0]?.id : FORUM_TEMA?.id === t.id ? FORUM_TEMA.prvi : null };
  if (SERVER?.korisnik) {
    const ids = d.odgovori.map((p) => p.id);
    const [l, f] = await Promise.all([ids.length ? SERVER.sb.from("forum_likes").select("post_id").in("post_id", ids) : { data: [] }, SERVER.sb.from("forum_follows").select("thread_id").eq("thread_id", t.id)]);
    FORUM_SVIDJA = new Set((l.data || []).map((x) => x.post_id)); FORUM_PRATIM = !!f.data?.length;
  }
  document.title = `${t.title} – Forum – Geek Srbija`;
  const nacrt = document.getElementById("forumTekst")?.value || "";
  box.innerHTML = `<nav class="crumbs" aria-label="Putanja"><a href="/forum">Forum</a><span aria-hidden="true">/</span><a href="/forum/k/${k.id}">${esc(k.naziv)}</a><span aria-hidden="true">/</span><span aria-current="page">${esc(t.title)}</span></nav>
    <header class="f-tema-glava" style="--k:${k.boja}">
      <span class="eyebrow">${ikona(k.ikona, "sm")} ${esc(k.naziv)}</span>
      <h1>${esc(t.title)}</h1>
      <p class="muted small">@${esc(t.autor?.username || "bivši član")} je otvorio temu ${kadPre(t.created_at)} · ${t.replies} ${odgovoraTekst(t.replies)}${t.pinned ? " · zakačeno" : ""}${t.locked ? " · zaključano" : ""}</p>
      <div class="row f-tema-dugmad">
        ${SERVER?.korisnik ? `<button type="button" class="btn ${FORUM_PRATIM ? "btn-primary" : ""}" data-forum-prati="${t.id}" aria-pressed="${FORUM_PRATIM}">${ikona("bell")}${FORUM_PRATIM ? "Pratiš temu" : "Prati temu"}</button>` : ""}
        <button type="button" class="btn" data-forum-podeli="${t.id}">${ikona("upload")}Podeli</button>
        ${SERVER?.moderator ? `<button type="button" class="btn btn-ghost" data-forum-mod="${t.id}:${t.locked ? "otkljucaj" : "zakljucaj"}">${ikona("ban")}${t.locked ? "Otključaj" : "Zaključaj"}</button>
          <button type="button" class="btn btn-ghost" data-forum-mod="${t.id}:${t.pinned ? "otkaci" : "zakaci"}">${ikona("pin")}${t.pinned ? "Otkači" : "Zakači"}</button>
          <button type="button" class="btn btn-ghost" data-forum-premesti="${t.id}">${ikona("arrow")}Premesti</button>
          <button type="button" class="btn btn-ghost" data-forum-preimenuj="${t.id}">${ikona("tag")}Preimenuj</button>
          ${t.removed ? `<button type="button" class="btn btn-primary" data-forum-mod="${t.id}:vrati">${ikona("undo")}Vrati temu</button>` : ""}` : ""}
      </div>
      ${t.removed ? `<div class="rez-panel">${ikona("ban", "sm")}<span>Tema je uklonjena: vide je samo moderatori.</span></div>` : ""}</header>
    ${strane(t, strana)}
    <ol class="f-objave">${d.odgovori.map((p) => objavaHtml(p, t, d.citati)).join("")}</ol>
    ${strane(t, strana)}
    ${formaOdgovora(t)}
    <p class="small muted f-pravila">Budi fer prema drugim kolekcionarima. Bez prodaje van oglasa, uvreda i deljenja tuđih podataka. Objave koje krše <a class="link" href="/uslovi">pravila</a> moderator uklanja.</p>`;
  const ta = document.getElementById("forumTekst");
  if (ta && nacrt) ta.value = nacrt;
  crtajNoveSlike(); crtajCitat();
  if (skrolDo) document.getElementById("o" + skrolDo)?.scrollIntoView({ block: "center" });
}

async function crtajPregled() {
  try {
    const d = await forumApi("pregled");
    const b = Object.fromEntries((d.kategorije || []).map((x) => [x.category, x]));
    document.querySelectorAll("[data-forum-broj]").forEach((el) => { const x = b[el.dataset.forumBroj]; if (x) el.textContent = `${temaTekst(x.teme)} · ${kadPre(x.poslednja)}`; });
    const el = document.getElementById("forumNovo");
    if (el) el.outerHTML = listaTema(d.teme || [], true);
  } catch (err) { const el = document.getElementById("forumNovo"); if (el) el.outerHTML = `<p class="muted">${esc(err.message)}</p>`; }
}

RUTE.forum = ([deo, id], params) => {
  FORUM_SLIKE = []; FORUM_CITAT = null;
  if (deo === "tema" && id) {
    const tid = parseInt(id, 10), strana = params.get("strana") === "posl" ? "posl" : Math.max(1, +params.get("strana") || 1);
    return { naslov: "Forum", html: `<section class="section forum" id="forumTema">${skeletTema(4)}</section>`, posle: () => crtajTemu(tid, strana, false, params.get("o")) };
  }
  if (deo === "nova") {
    if (!SERVER) return { naslov: "Nova tema", html: `<section class="section">${prazno("message", "Forum radi kada je sajt povezan sa serverom.", "/", "Početna")}</section>` };
    if (!SERVER.korisnik) { setTimeout(traziPrijavu); return { naslov: "Nova tema", html: "" }; }
    const izabrana = params.get("kat") || "";
    const opcije = (lista) => lista.map((k) => `<option value="${k.id}" ${k.id === izabrana ? "selected" : ""}>${esc(k.naziv)}</option>`).join("");
    return { naslov: "Nova tema", html: `<section class="section forum"><nav class="crumbs" aria-label="Putanja"><a href="/forum">Forum</a><span aria-hidden="true">/</span><span aria-current="page">Nova tema</span></nav>
      <form class="form f-nova" id="forumNova">
        <span class="eyebrow">${ikona("message", "sm")} Forum</span><h1>Nova tema</h1>
        <div class="form-card">
          <label class="field"><span>Kategorija</span><select name="kat" required><option value="">Izaberi…</option>
            <optgroup label="Za sve">${opcije(FORUM_OPSTE)}</optgroup><optgroup label="Kategorije sajta">${opcije(KATEGORIJE)}</optgroup></select></label>
          <label class="field"><span>Naslov</span><input name="naslov" required minlength="5" maxlength="120" placeholder="npr. Koje je ovo izdanje Zagora?"></label>
          <label class="field"><span>Tekst</span><textarea id="forumTekst" name="tekst" rows="7" maxlength="5000" required placeholder="Opiši šta te zanima. Fotografija pomaže kod procene i identifikacije."></textarea></label>
          <ul class="f-nove-slike" id="forumSlikeLista"></ul>
          <label class="btn btn-ghost f-foto">${ikona("camera")}<span>Dodaj fotografije (do ${MAX_FORUM_SLIKA})</span><input type="file" accept="image/*" multiple class="sr" data-forum-foto></label>
          <p class="form-msg" id="forumMsg" role="alert"></p>
          <div class="row" style="margin-top:14px"><a class="btn btn-ghost" href="/forum">Otkaži</a><button class="btn btn-primary" type="submit">${ikona("plus")}Objavi temu</button></div>
        </div></form></section>` };
  }
  if (deo === "k" && id) {
    const k = forumKat(id), strana = Math.max(1, +params.get("strana") || 1);
    return { naslov: `${k.naziv} – Forum`, html: `<section class="section forum">
      <nav class="crumbs" aria-label="Putanja"><a href="/forum">Forum</a><span aria-hidden="true">/</span><span aria-current="page">${esc(k.naziv)}</span></nav>
      ${forumGlava(`${ikona(k.ikona, "sm")} Forum`, esc(k.naziv), k.opis ? esc(k.opis) : `Razgovori kolekcionara o kategoriji ${esc(k.naziv.toLowerCase())}. <a class="link" href="/oglasi?kat=${k.id}">Oglasi u ovoj kategoriji</a>`, true, k.id)}
      <div id="forumLista">${skeletTema()}</div></section>`,
      posle: () => forumApi(`kat=${encodeURIComponent(id)}&strana=${strana}`).then((d) => {
        const el = document.getElementById("forumLista");
        if (el) el.innerHTML = listaTema(d.teme, false) + (d.jos || strana > 1 ? `<nav class="f-strane">${strana > 1 ? `<a class="btn" href="/forum/k/${id}${strana > 2 ? `?strana=${strana - 1}` : ""}">← Novije</a>` : ""}${d.jos ? `<a class="btn" href="/forum/k/${id}?strana=${strana + 1}">Starije →</a>` : ""}</nav>` : "");
      }).catch((err) => { const el = document.getElementById("forumLista"); if (el) el.innerHTML = `<p class="muted">${esc(err.message)}</p>`; }) };
  }
  if (deo === "trazi") {
    const q = (params.get("q") || "").trim();
    return { naslov: "Pretraga foruma", html: `<section class="section forum">${forumGlava(`${ikona("search", "sm")} Forum`, "Pretraga", q ? `Teme sa „${esc(q)}” u naslovu` : "")}
      ${pretragaForuma(q)}<div id="forumLista">${skeletTema(3)}</div></section>`,
      posle: () => forumApi(`trazi=${encodeURIComponent(q)}`).then((d) => { const el = document.getElementById("forumLista"); if (el) el.innerHTML = d.teme.length ? listaTema(d.teme, true) : `<p class="muted">Nema tema sa tim rečima. <a class="link" href="/forum/nova">Otvori novu temu</a>.</p>`; })
        .catch((err) => { const el = document.getElementById("forumLista"); if (el) el.innerHTML = `<p class="muted">${esc(err.message)}</p>`; }) };
  }
  return { naslov: "Forum", html: `<section class="section forum">
    ${forumGlava(`${ikona("forum", "sm")} Zajednica`, "Forum", "Pitaj, pokaži kolekciju, proveri izdanje i koliko nešto vredi. Isti nalog kao za oglase.")}
    <details class="f-trazi-skriveno"><summary class="btn btn-sm">${ikona("search", "sm")}Pretraži forum</summary>${pretragaForuma("")}</details>
    <div class="f-kat-grid">${FORUM_OPSTE.map((k) => katKartica(k)).join("")}</div>
    <div class="section-head" style="margin-top:34px"><div><span class="eyebrow">Sveže</span><h2>Najnovije teme</h2></div></div>
    <div id="forumNovo">${skeletTema()}</div>
    <div class="section-head" style="margin-top:34px"><div><span class="eyebrow">Po kategorijama</span><h2>Šta sakupljaš?</h2></div></div>
    <div class="f-kat-grid mala">${KATEGORIJE.map((k) => katKartica(k)).join("")}</div></section>`, posle: crtajPregled };
};
const pretragaForuma = (q) => `<form class="f-trazi" id="forumTrazi" role="search"><label class="sr" for="forumPojam">Traži teme</label>
  <input id="forumPojam" name="q" value="${esc(q)}" minlength="2" maxlength="60" placeholder="Traži teme na forumu…"><button class="btn" type="submit">${ikona("search")}Traži</button></form>`;

/* ---------------------------------------------------------------- pisanje */
function crtajNoveSlike() {
  const ul = document.getElementById("forumSlikeLista");
  if (ul) ul.innerHTML = FORUM_SLIKE.map((u, i) => `<li><img src="${esc(u)}" alt=""><button type="button" data-forum-slika-ukloni="${i}" aria-label="Ukloni fotografiju">${ikona("close", "sm")}</button></li>`).join("");
}
function crtajCitat() {
  const el = document.getElementById("forumCitat");
  if (el) el.innerHTML = FORUM_CITAT ? `<p class="f-citiras small">Citiraš @${esc(FORUM_CITAT.ime)} <button type="button" class="link" data-forum-citat-ukloni>ukloni</button></p>` : "";
}
async function forumOtpremi(fajl) {
  if (FORUM_LOKALNO) throw new Error("Fotografije na forumu rade na sajtu (hosting), ne na lokalnom serveru.");
  const { data } = await SERVER.sb.auth.getSession();
  const fd = new FormData();
  fd.append("token", data.session?.access_token || "");
  fd.append("slika", uBlob(await smanjiSliku(fajl, 1600, 0.85)), "slika.jpg");
  const r = await fetch("/forum-slika.php", { method: "POST", body: fd });
  const d = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(d.greska || "Fotografija nije sačuvana");
  return d.url;
}
async function forumObrisiSlike(urlovi) {
  if (!urlovi?.length || FORUM_LOKALNO) return;
  const { data } = await SERVER.sb.auth.getSession();
  const fd = new FormData();
  fd.append("token", data.session?.access_token || "");
  urlovi.forEach((u) => fd.append("obrisi[]", u));
  await fetch("/forum-slika.php", { method: "POST", body: fd }).catch(() => {});
}

document.addEventListener("change", async (e) => {
  const inp = e.target;
  if (!inp.matches?.("[data-forum-foto]") || !inp.files?.length) return;
  const msg = document.getElementById("forumMsg"), fajlovi = [...inp.files].slice(0, MAX_FORUM_SLIKA - FORUM_SLIKE.length);
  inp.value = "";
  if (!fajlovi.length) { msg.textContent = `Najviše ${MAX_FORUM_SLIKA} fotografije u jednoj objavi.`; return; }
  msg.textContent = "Otpremam fotografije…";
  try { for (const f of fajlovi) { FORUM_SLIKE.push(await forumOtpremi(f)); crtajNoveSlike(); } msg.textContent = ""; }
  catch (err) { msg.textContent = err.message; }
});

document.addEventListener("submit", async (e) => {
  const f = e.target;
  if (f.id === "forumTrazi") { e.preventDefault(); const q = f.q.value.trim(); if (q.length >= 2) idiNa(`/forum/trazi?q=${encodeURIComponent(q)}`); return; }
  if (f.id === "forumNova") {
    e.preventDefault();
    const b = f.querySelector("[type=submit]"), msg = document.getElementById("forumMsg"); b.disabled = true;
    try {
      const id = await SERVER.rpc("forum_nova_tema", { p_kategorija: f.kat.value, p_naslov: f.naslov.value.trim(), p_tekst: f.tekst.value.trim(), p_slike: FORUM_SLIKE });
      FORUM_SLIKE = []; bam(b, "BAM!"); toast("Tema je objavljena", "check");
      idiNa(`/forum/tema/${slugTeme({ id, title: f.naslov.value })}`);
    } catch (err) { msg.textContent = porukaGreske(err); b.disabled = false; }
    return;
  }
  if (f.id === "forumOdgovor") {
    e.preventDefault();
    const b = f.querySelector("[type=submit]"), msg = document.getElementById("forumMsg"), tekst = f.tekst.value.trim();
    if (!tekst) return;
    b.disabled = true;
    try {
      const pid = await SERVER.rpc("forum_odgovori", { p_tema: +f.dataset.tema, p_tekst: tekst, p_slike: FORUM_SLIKE, p_citat: FORUM_CITAT?.id || null });
      FORUM_SLIKE = []; FORUM_CITAT = null; f.tekst.value = "";
      const t = FORUM_TEMA, strana = Math.max(1, Math.ceil((t.replies + 2) / ODGOVORA_PO_STRANI));
      history.replaceState(null, "", `/forum/tema/${slugTeme(t)}${strana > 1 ? `?strana=${strana}` : ""}`);
      await crtajTemu(t.id, strana, true, pid);
      document.getElementById("o" + pid)?.classList.add("nova");
    } catch (err) { msg.textContent = porukaGreske(err); b.disabled = false; }
  }
  if (f.id === "forumIzmena") {
    e.preventDefault();
    const b = f.querySelector("[type=submit]"); b.disabled = true;
    try {
      await SERVER.rpc("forum_izmeni", { p_objava: +f.dataset.objava, p_tekst: f.tekst.value.trim(), p_slike: null, p_naslov: f.naslov?.value.trim() || null });
      toast("Izmenjeno", "check"); crtajTemu(FORUM_TEMA.id, +(new URLSearchParams(location.search).get("strana")) || 1, true, +f.dataset.objava);
    } catch (err) { f.querySelector(".form-msg").textContent = porukaGreske(err); b.disabled = false; }
  }
});

document.addEventListener("click", async (e) => {
  const t = e.target;
  const sv = t.closest("[data-forum-svidja]");
  if (sv) {
    if (trebaPrijava()) return;
    sv.disabled = true;
    try { const n = await SERVER.rpc("forum_svidja", { p_objava: +sv.dataset.forumSvidja }); const on = !FORUM_SVIDJA.has(+sv.dataset.forumSvidja);
      on ? FORUM_SVIDJA.add(+sv.dataset.forumSvidja) : FORUM_SVIDJA.delete(+sv.dataset.forumSvidja);
      sv.classList.toggle("on", on); sv.setAttribute("aria-pressed", on); sv.querySelector("span").textContent = n || ""; if (on) bam(sv, "♥"); }
    catch (err) { toast(porukaGreske(err), "close"); }
    sv.disabled = false; return;
  }
  const ci = t.closest("[data-forum-citat]");
  if (ci) {
    if (trebaPrijava()) return;
    const p = FORUM_TEMA?.sve.find((x) => x.id === +ci.dataset.forumCitat);
    FORUM_CITAT = p ? { id: p.id, ime: p.autor?.username || "?" } : null; crtajCitat();
    const ta = document.getElementById("forumTekst"); ta?.focus(); ta?.scrollIntoView({ block: "center" });
    return;
  }
  if (t.closest("[data-forum-citat-ukloni]")) { FORUM_CITAT = null; crtajCitat(); return; }
  const su = t.closest("[data-forum-slika-ukloni]");
  if (su) { const [u] = FORUM_SLIKE.splice(+su.dataset.forumSlikaUkloni, 1); crtajNoveSlike(); forumObrisiSlike([u]); return; }
  const fs = t.closest("[data-forum-slika]");
  if (fs) { const [pid, i] = fs.dataset.forumSlika.split(":").map(Number); const p = FORUM_TEMA?.sve.find((x) => x.id === pid); if (p) otvoriLightbox(p.photos, i, FORUM_TEMA.title); return; }
  const pr = t.closest("[data-forum-prati]");
  if (pr) {
    pr.disabled = true;
    try { await SERVER.rpc("forum_prati", { p_tema: +pr.dataset.forumPrati, p_prati: !FORUM_PRATIM }); FORUM_PRATIM = !FORUM_PRATIM;
      pr.classList.toggle("btn-primary", FORUM_PRATIM); pr.setAttribute("aria-pressed", FORUM_PRATIM); pr.innerHTML = `${ikona("bell")}${FORUM_PRATIM ? "Pratiš temu" : "Prati temu"}`;
      toast(FORUM_PRATIM ? "Javićemo ti kad neko odgovori" : "Više ne pratiš temu", "bell"); }
    catch (err) { toast(porukaGreske(err), "close"); }
    pr.disabled = false; return;
  }
  const po = t.closest("[data-forum-podeli]");
  if (po) {
    const url = `${location.origin}/forum/tema/${slugTeme(FORUM_TEMA)}`;
    if (navigator.share) { navigator.share({ title: FORUM_TEMA.title, url }).catch(() => {}); return; }
    try { await navigator.clipboard.writeText(url); toast("Link je kopiran", "check"); } catch { prompt("Kopiraj link:", url); }
    return;
  }
  const iz = t.closest("[data-forum-izmeni]");
  if (iz) {
    const p = FORUM_TEMA.sve.find((x) => x.id === +iz.dataset.forumIzmeni), li = document.getElementById("o" + p.id), prvi = p.id === FORUM_TEMA.prvi;
    li.querySelector("[data-tekst]").outerHTML = `<form class="f-izmena" id="forumIzmena" data-objava="${p.id}">
      ${prvi ? `<label class="field"><span>Naslov teme</span><input name="naslov" required minlength="5" maxlength="120" value="${esc(FORUM_TEMA.title)}"></label>` : ""}
      <label class="sr" for="izmenaTekst">Tekst</label><textarea id="izmenaTekst" name="tekst" rows="5" maxlength="5000" required>${esc(p.body)}</textarea>
      <p class="form-msg" role="alert"></p>
      <div class="row"><button type="button" class="btn btn-ghost" data-forum-izmena-otkazi>Otkaži</button><button class="btn btn-primary" type="submit">Sačuvaj</button></div></form>`;
    li.querySelector("textarea").focus();
    return;
  }
  if (t.closest("[data-forum-izmena-otkazi]")) { crtajTemu(FORUM_TEMA.id, +(new URLSearchParams(location.search).get("strana")) || 1); return; }
  const ob = t.closest("[data-forum-obrisi]");
  if (ob) {
    const p = FORUM_TEMA.sve.find((x) => x.id === +ob.dataset.forumObrisi), prvi = p.id === FORUM_TEMA.prvi, tudja = p.author_id !== SERVER.korisnik?.id;
    let razlog = null;
    if (tudja) {
      const d = await pitaj({ naslov: prvi ? "Ukloni temu" : "Ukloni objavu", opis: "Razlog se upisuje u dnevnik administracije. Fotografije iz objave se brišu sa servera.",
        polja: [{ ime: "razlog", oznaka: "Razlog", tip: "select", opcije: [["Krši pravila foruma", "Krši pravila foruma"], ["Spam ili reklama", "Spam ili reklama"], ["Uvredljivo", "Uvredljivo"], ["Prodaja van oglasa", "Prodaja van oglasa"], ["Lični podaci", "Lični podaci"], ["Pogrešna tema", "Pogrešna tema"]] },
                { ime: "napomena", oznaka: "Napomena (nije obavezno)" }], dugme: "Ukloni", opasno: true });
      if (!d) return; razlog = d.razlog + (d.napomena.trim() ? ": " + d.napomena.trim() : "");
    }
    else if (!confirm(prvi ? "Obrisati celu temu?" : "Obrisati objavu?")) return;
    ob.disabled = true;
    try {
      const slike = await SERVER.rpc("forum_obrisi", { p_objava: p.id, p_razlog: razlog });
      forumObrisiSlike(slike);
      toast(prvi ? "Tema je obrisana" : "Objava je obrisana", "trash");
      prvi ? idiNa("/forum") : crtajTemu(FORUM_TEMA.id, +(new URLSearchParams(location.search).get("strana")) || 1, true);
    } catch (err) { toast(porukaGreske(err), "close"); ob.disabled = false; }
    return;
  }
  const md = t.closest("[data-forum-mod]");
  if (md) {
    const [id, akcija] = md.dataset.forumMod.split(":");
    md.disabled = true;
    try { await SERVER.rpc("forum_mod_tema", { p_tema: +id, p_akcija: akcija, p_razlog: null }); toast("Sačuvano", "check"); crtajTemu(+id, +(new URLSearchParams(location.search).get("strana")) || 1, true); }
    catch (err) { toast(porukaGreske(err), "close"); md.disabled = false; }
  }
});

/* ---------------------------------------------------------------- moderacija (moderatori i administratori) */
const ovaStrana = () => +(new URLSearchParams(location.search).get("strana")) || 1;
document.addEventListener("click", async (e) => {
  const t = e.target;
  const v = t.closest("[data-forum-vrati]");
  if (v) {
    v.disabled = true;
    try { await SERVER.rpc("forum_vrati_objavu", { p_objava: +v.dataset.forumVrati }); toast("Objava je vraćena", "undo"); crtajTemu(FORUM_TEMA.id, ovaStrana(), true, +v.dataset.forumVrati); }
    catch (err) { toast(porukaGreske(err), "close"); v.disabled = false; }
    return;
  }
  const pm = t.closest("[data-forum-premesti]");
  if (pm) {
    const opcije = [...FORUM_OPSTE, ...KATEGORIJE].filter((k) => k.id !== FORUM_TEMA.category).map((k) => [k.id, k.naziv]);
    const d = await pitaj({ naslov: "Premesti temu", opis: `„${esc(FORUM_TEMA.title)}”`, polja: [{ ime: "kat", oznaka: "Nova kategorija", tip: "select", opcije }], dugme: "Premesti" });
    if (!d) return;
    try { await SERVER.rpc("forum_premesti", { p_tema: FORUM_TEMA.id, p_kategorija: d.kat }); toast("Tema je premeštena", "check"); crtajTemu(FORUM_TEMA.id, ovaStrana(), true); }
    catch (err) { toast(porukaGreske(err), "close"); }
    return;
  }
  const pi = t.closest("[data-forum-preimenuj]");
  if (pi) {
    const d = await pitaj({ naslov: "Preimenuj temu", polja: [{ ime: "naslov", oznaka: "Naslov", tip: "tekst", max: 120, obavezno: true, vrednost: FORUM_TEMA.title }], dugme: "Sačuvaj" });
    if (!d) return;
    try { await SERVER.rpc("forum_preimenuj", { p_tema: FORUM_TEMA.id, p_naslov: d.naslov.trim() }); toast("Naslov je promenjen", "check"); crtajTemu(FORUM_TEMA.id, ovaStrana(), true); }
    catch (err) { toast(porukaGreske(err), "close"); }
    return;
  }
  const oc = t.closest("[data-forum-ocisti]");
  if (oc) {
    const [id, ime] = oc.dataset.forumOcisti.split(":");
    const d = await pitaj({ naslov: `Ukloni sve objave @${ime}`, opis: "Za spam: uklanjaju se sve objave i teme ovog korisnika iz izabranog perioda. Moderator ih može vratiti jednu po jednu.",
      polja: [{ ime: "dana", oznaka: "Period", tip: "select", opcije: [["1", "Poslednji dan"], ["7", "Poslednjih 7 dana"], ["30", "Poslednjih 30 dana"], ["3650", "Sve"]] },
              { ime: "razlog", oznaka: "Razlog", obavezno: true, placeholder: "npr. Spam linkovi" }], dugme: "Ukloni", opasno: true });
    if (!d) return;
    try { const slike = await SERVER.rpc("forum_ocisti_korisnika", { p_korisnik: id, p_dana: +d.dana, p_razlog: d.razlog.trim() }); forumObrisiSlike(slike);
      toast("Objave su uklonjene", "trash"); crtajTemu(FORUM_TEMA.id, ovaStrana(), true); }
    catch (err) { toast(porukaGreske(err), "close"); }
  }
});
