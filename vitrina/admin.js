// Prijave sadržaja i panel za moderatore (radi samo sa serverom).
"use strict";

const RAZLOZI = {
  prevara: "Prevara ili sumnjiva prodaja", lazni_predmet: "Lažan predmet ili kopija", zabranjeno: "Zabranjen predmet",
  uvredljivo: "Uvredljivo ponašanje", spam: "Spam ili duplikat", pogresna_kategorija: "Pogrešna kategorija", drugo: "Nešto drugo",
  automatski: "Automatski: sumnjiva reč",
};
const STATUS_OGLASA = { active: "Aktivan", sold: "Prodat", removed: "Uklonjen", ended: "Završen", expired: "Istekao", paused: "Pauziran (odmor)" };
const vremeKratko = (iso) => new Date(iso).toLocaleString("sr-Latn-RS", { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" });

/* ---------- opšti modal sa poljima ---------- */
// polja: [{ ime, oznaka, tip: "textarea"|"select"|"radio", opcije: [[vrednost, tekst]], obavezno }]
function pitaj({ naslov, opis = "", polja, dugme = "Potvrdi", opasno = false }) {
  return new Promise((resolve) => {
    const polje = (p) => {
      if (p.tip === "radio") return `<fieldset class="trade-list"><legend class="small muted">${esc(p.oznaka)}</legend>${p.opcije.map(([v, t], i) =>
        `<label class="trade-item" style="grid-template-columns:auto 1fr"><input type="radio" name="${p.ime}" value="${v}" ${i === 0 ? "checked" : ""}><span>${esc(t)}</span></label>`).join("")}</fieldset>`;
      if (p.tip === "select") return `<label class="field"><span>${esc(p.oznaka)}</span><select name="${p.ime}">${p.opcije.map(([v, t]) => `<option value="${v}">${esc(t)}</option>`).join("")}</select></label>`;
      if (p.tip === "tekst") return `<label class="field"><span>${esc(p.oznaka)}</span><input name="${p.ime}" maxlength="${p.max || 200}" ${p.obavezno ? "required" : ""} value="${esc(p.vrednost || "")}" placeholder="${esc(p.placeholder || "")}"></label>`;
      return `<label class="field"><span>${esc(p.oznaka)}</span><textarea name="${p.ime}" rows="3" maxlength="1000" ${p.obavezno ? "required" : ""} placeholder="${esc(p.placeholder || "")}"></textarea></label>`;
    };
    prikaziModal(`<form class="modal-box wide" id="pitajForm" role="dialog" aria-modal="true" aria-labelledby="pitajNaslov">
      <h3 id="pitajNaslov">${esc(naslov)}</h3>${opis ? `<p class="muted small">${opis}</p>` : ""}
      ${polja.map(polje).join("")}
      <p class="form-msg" id="pitajMsg" role="alert"></p>
      <div class="row" style="margin-top:16px"><button type="button" class="btn btn-ghost" data-close>Otkaži</button>
        <button class="btn ${opasno ? "btn-danger" : "btn-primary"}" type="submit">${esc(dugme)}</button></div></form>`);
    const f = document.getElementById("pitajForm");
    f.addEventListener("submit", (e) => {
      e.preventDefault();
      const d = Object.fromEntries(new FormData(f));
      for (const p of polja) if (p.obavezno && !String(d[p.ime] || "").trim()) { document.getElementById("pitajMsg").textContent = `Popuni polje „${p.oznaka}“.`; return; }
      zatvoriModal(); resolve(d);
    });
    f.querySelector("[data-close]").addEventListener("click", () => resolve(null));
  });
}

/* ---------- dugme „Prijavi“ ---------- */
function dugmePrijavi(cilj, tekst = "Prijavi") {
  if (!SERVER) return "";
  return `<button type="button" class="report-btn" data-prijavi='${esc(JSON.stringify(cilj))}'>${ikona("flag", "sm")}${esc(tekst)}</button>`;
}
document.addEventListener("click", async (e) => {
  const b = e.target.closest("[data-prijavi]");
  if (!b) return;
  if (trebaPrijava()) return;
  const cilj = JSON.parse(b.dataset.prijavi);
  const d = await pitaj({
    naslov: cilj.listing_id ? "Prijavi oglas" : cilj.message_id ? "Prijavi poruku" : "Prijavi korisnika",
    opis: "Prijava je anonimna za drugu stranu. Moderator je pregleda u roku od 24 sata.",
    polja: [
      { ime: "razlog", oznaka: "Razlog", tip: "radio", opcije: Object.entries(RAZLOZI).filter(([k]) => k !== "automatski" && (cilj.listing_id || !["pogresna_kategorija", "lazni_predmet"].includes(k))) },
      { ime: "detalji", oznaka: "Šta se desilo? (nije obavezno)", placeholder: "Npr. traži uplatu unapred na drugi račun" },
    ],
    dugme: "Pošalji prijavu",
  });
  if (!d) return;
  try { await SERVER.prijavi(cilj, d.razlog, d.detalji.trim()); toast("Hvala, prijava je poslata moderatorima", "flag"); }
  catch (err) { toast(/duplicate|unique/i.test(err.message) ? "Ovaj oglas si već prijavio" : porukaGreske(err), "close"); }
});

/* ---------- panel ---------- */
const TABOVI = [["pregled", "Pregled"], ["prijave", "Prijave"], ["oglasi", "Oglasi"], ["korisnici", "Korisnici"], ["dogadjaji", "Događaji"], ["katalog", "Katalog i serijali"], ["reci", "Reči"], ["forum", "Forum"], ["dnevnik", "Dnevnik"], ["greske", "Greške"]];

RUTE.admin = (_, params) => {
  if (!SERVER?.moderator) return { naslov: "Administracija", html: `<section class="section">${prazno("shield", "Ova strana je samo za moderatore.", "/", "Početna")}</section>` };
  const tab = TABOVI.some(([t]) => t === params.get("t")) ? params.get("t") : "pregled";
  setTimeout(() => crtajTab(tab, params));
  return { naslov: "Administracija", html: `<section class="section admin">
    <div class="cene-head"><div><span class="eyebrow">${ikona("shield", "sm")} ${SERVER.admin ? "Administrator" : "Moderator"}</span><h1>Administracija</h1></div></div>
    <nav class="admin-tabs" aria-label="Delovi administracije">${TABOVI.filter(([t]) => t !== "reci" || SERVER.moderator).map(([t, n]) =>
      `<a class="chip ${t === tab ? "on" : ""}" href="/admin?t=${t}" ${t === tab ? 'aria-current="page"' : ""}>${n}<span class="tab-count" id="cnt-${t}"></span></a>`).join("")}</nav>
    <div id="adminSadrzaj" class="admin-body"><p class="muted">Učitavam…</p></div></section>` };
};

async function crtajTab(tab, params) {
  const el = document.getElementById("adminSadrzaj");
  if (!el) return;
  try {
    const stat = (await SERVER.rpc("mod_statistika"))[0];
    const c = document.getElementById("cnt-prijave"); if (c && stat.otvorenih_prijava) c.textContent = stat.otvorenih_prijava;
    const nPred = DOGADJAJI.filter((d) => d.status === "predlog").length, cd = document.getElementById("cnt-dogadjaji"); if (cd && nPred) cd.textContent = nPred;
    const nKat = [...KATALOG, ...SERIJE].filter((x) => x.status === "predlog").length, ck = document.getElementById("cnt-katalog"); if (ck && nKat) ck.textContent = nKat;
    el.innerHTML = await ({ pregled: tabPregled, prijave: tabPrijave, oglasi: tabOglasi, korisnici: tabKorisnici, dogadjaji: tabDogadjaji, katalog: tabKatalog, reci: tabReci, dnevnik: tabDnevnik, greske: tabGreske, forum: tabForum })[tab](params, stat);
  } catch (err) { el.innerHTML = `<p class="form-msg">${esc(porukaGreske(err))}</p>`; }
}
const osveziAdmin = () => {
  // radnje moderatora pokrenute sa foruma osvežavaju temu, ne administraciju
  if (!trenutna().startsWith("/admin")) { if (trenutna().startsWith("/forum/tema/") && typeof FORUM_TEMA !== "undefined" && FORUM_TEMA) crtajTemu(FORUM_TEMA.id, +(new URLSearchParams(location.search).get("strana")) || 1, true); return; }
  const p = new URLSearchParams(trenutna().split("?")[1] || ""); crtajTab(p.get("t") || "pregled", p);
};

async function tabPregled(_, s) {
  const k = (n, t, link) => `<a class="stat ${link ? "stat-link" : ""}" ${link ? `href="${link}"` : ""}><span>${t}</span><b class="num">${n}</b></a>`;
  return `<div class="admin-stats">
    ${k(s.otvorenih_prijava, "Otvorene prijave", "/admin?t=prijave")}${k(s.aktivni_oglasi, "Aktivni oglasi", "/admin?t=oglasi")}
    ${k(s.uklonjeni_oglasi, "Uklonjeni oglasi", "/admin?t=oglasi&s=removed")}${k(s.korisnika, "Korisnici", "/admin?t=korisnici")}
    ${k(s.novih_korisnika_7d, "Novi korisnici (7 dana)")}${k(s.blokiranih, "Blokirani nalozi", "/admin?t=korisnici")}
    ${k(s.oglasa_24h, "Novi oglasi (24h)")}${k(s.ponuda_24h, "Ponude (24h)")}${k(s.poruka_24h, "Poruke (24h)")}</div>
    <p class="muted small" style="margin-top:16px">Tri prijave istog oglasa od različitih ljudi automatski ga sklanjaju dok ga moderator ne pregleda. Sve radnje moderatora upisuju se u dnevnik.</p>
    ${await potrosnjaHtml()}`;
}
// Potrošnja besplatnog plana Supabase-a (baza 500 MB, fotografije 1 GB)
async function potrosnjaHtml() {
  const { data: p } = await SERVER.sb.rpc("potrosnja").then((r) => r, () => ({ data: null }));
  if (!p) return "";
  const traka = (naziv, mb, limit) => {
    const pct = Math.min(100, Math.round((mb / limit) * 100));
    return `<div class="potrosnja-red ${pct >= 90 ? "kriticno" : pct >= 70 ? "blizu" : ""}"><span>${naziv}: <b>${mb} MB</b> od ${limit >= 1024 ? limit / 1024 + " GB" : limit + " MB"} (${pct}%)</span>
      <span class="potrosnja-traka"><span style="width:${Math.max(2, pct)}%"></span></span></div>`;
  };
  return `<section class="panel potrosnja"><h3>Besplatni plan Supabase-a</h3>
    ${traka("Baza", p.baza_mb, p.baza_limit_mb)}${traka("Fotografije i slike iz poruka", p.skladiste_mb, p.skladiste_limit_mb)}
    <p class="small muted">${p.fotografija} fotografija oglasa, ${p.slika_u_porukama} slika u porukama. Prenos (5 GB mesečno) se vidi samo u Supabase-u: Project → Usage. Fotografije idu preko Cloudflare keša, pa ga gotovo ne troše.</p></section>`;
}

async function tabPrijave(params) {
  const status = params.get("s") || "open";
  const { data, error } = await SERVER.sb.from("reports")
    .select("*, reporter:profiles!reports_reporter_id_fkey(username), listing:listings(id,title,status,removed_reason,seller:profiles!listings_seller_id_fkey(id,username)), reported:profiles!reports_reported_user_id_fkey(id,username), message:messages(id,body), forum_post:forum_posts(id,body,thread_id,removed)")
    .eq("status", status).order("created_at", { ascending: status !== "open" }).limit(100);
  if (error) throw error;
  const filt = `<div class="chips" style="margin-bottom:16px">${[["open", "Otvorene"], ["resolved", "Rešene"], ["dismissed", "Odbačene"]].map(([v, t]) => `<a class="chip ${v === status ? "on" : ""}" href="/admin?t=prijave&s=${v}">${t}</a>`).join("")}</div>`;
  if (!data.length) return filt + prazno("check", status === "open" ? "Nema otvorenih prijava." : "Nema prijava.", "/admin", "Pregled");
  return filt + `<ul class="admin-list">${data.map((r) => {
    const prodavac = r.listing?.seller || r.reported;
    return `<li class="admin-item">
      <div class="ai-main">
        <div class="ai-top"><span class="badge ${r.reason === "automatski" ? "b-auction" : "b-trade"}">${esc(RAZLOZI[r.reason])}</span>
          <span class="muted small">${vremeKratko(r.created_at)} · ${r.reporter ? "prijavio @" + esc(r.reporter.username) : "sistem"}</span></div>
        ${r.listing ? `<p><b>Oglas:</b> <a class="link" href="${urlOglasa(r.listing)}">${esc(r.listing.title)}</a> <span class="muted small">(${STATUS_OGLASA[r.listing.status]}${r.listing.removed_reason ? ": " + esc(r.listing.removed_reason) : ""})</span></p>` : ""}
        ${r.message ? `<blockquote class="quoted">${esc(r.message.body)}</blockquote>
          <button type="button" class="btn btn-sm-o" data-razgovor-prijave="${r.id}">${ikona("message", "sm")}Prikaži razgovor oko poruke</button>
          <span class="small muted">do 10 poruka pre i posle; upisuje se u dnevnik</span><div class="razgovor-prijave" id="rzp-${r.id}"></div>` : ""}
        ${r.forum_post ? `<p><b>Objava na forumu${r.forum_post.removed ? " (uklonjena)" : ""}:</b> <a class="link" href="/forum/tema/${r.forum_post.thread_id}?o=${r.forum_post.id}">otvori temu</a></p><blockquote class="quoted">${esc(r.forum_post.body.slice(0, 600))}</blockquote>` : ""}
        ${prodavac ? `<p><b>Korisnik:</b> <a class="link" href="/prodavac/${encodeURIComponent(prodavac.username)}">@${esc(prodavac.username)}</a></p>` : ""}
        ${r.details ? `<p class="muted">„${esc(r.details)}”</p>` : ""}
        ${r.status !== "open" ? `<p class="small muted">${r.status === "resolved" ? "Rešeno" : "Odbačeno"} ${r.resolved_at ? vremeKratko(r.resolved_at) : ""}${r.resolution_note ? ": " + esc(r.resolution_note) : ""}</p>` : ""}
      </div>
      ${r.status === "open" ? `<div class="ai-actions">
        ${r.listing && r.listing.status !== "removed" ? `<button class="btn btn-sm-o" data-mod='{"tip":"oglas","id":${r.listing.id},"akcija":"ukloni","prijava":${r.id}}'>${ikona("trash", "sm")}Ukloni oglas</button>` : ""}
        ${r.listing && r.listing.status === "removed" ? `<button class="btn btn-sm-o" data-mod='{"tip":"oglas","id":${r.listing.id},"akcija":"vrati","prijava":${r.id}}'>${ikona("undo", "sm")}Vrati oglas</button>` : ""}
        ${prodavac ? `<button class="btn btn-sm-o" data-mod='{"tip":"korisnik","id":"${prodavac.id}","ime":"${esc(prodavac.username)}","akcija":"blokiraj","prijava":${r.id}}'>${ikona("ban", "sm")}Blokiraj</button>` : ""}
        ${r.forum_post && !r.forum_post.removed ? `<button class="btn btn-sm-o" data-mod='{"tip":"forum","id":${r.forum_post.id},"akcija":"ukloni","prijava":${r.id}}'>${ikona("trash", "sm")}Ukloni objavu</button>` : ""}
        <button class="btn btn-sm-o" data-mod='{"tip":"prijava","id":${r.id},"akcija":"resolved"}'>${ikona("check", "sm")}Rešeno</button>
        <button class="btn btn-sm-o" data-mod='{"tip":"prijava","id":${r.id},"akcija":"dismissed"}'>${ikona("close", "sm")}Odbaci</button>
      </div>` : ""}</li>`;
  }).join("")}</ul>`;
}

async function tabOglasi(params) {
  const q = params.get("q") || "", st = params.get("s") || "";
  let upit = SERVER.sb.from("listings").select("id,title,status,removed_reason,featured,price,is_auction,created_at,seller:profiles!listings_seller_id_fkey(id,username)").order("created_at", { ascending: false }).limit(100);
  if (q) upit = upit.ilike("title", `%${q}%`);
  if (st) upit = upit.eq("status", st);
  const { data, error } = await upit;
  if (error) throw error;
  return `<form class="admin-filter" data-admin-filter="oglasi"><input type="search" name="q" value="${esc(q)}" placeholder="Naslov oglasa" aria-label="Pretraga oglasa">
      <select name="s" aria-label="Status"><option value="">Svi statusi</option>${Object.entries(STATUS_OGLASA).map(([v, t]) => `<option value="${v}" ${st === v ? "selected" : ""}>${t}</option>`).join("")}</select>
      <button class="btn btn-primary" type="submit">Traži</button></form>
    <div class="table-wrap"><table class="spec admin-table"><thead><tr><th>Oglas</th><th>Prodavac</th><th>Status</th><th>Radnje</th></tr></thead><tbody>
    ${data.map((o) => `<tr><td><a class="link" href="${urlOglasa(o)}">${esc(o.title)}</a><div class="small muted">${rsd(o.price)}${o.is_auction ? " · licitacija" : ""} · ${vremeKratko(o.created_at)}${o.featured ? ` · <span class="verified">istaknut</span>` : ""}</div></td>
      <td><a class="link" href="/prodavac/${encodeURIComponent(o.seller.username)}">@${esc(o.seller.username)}</a></td>
      <td>${STATUS_OGLASA[o.status]}${o.removed_reason ? `<div class="small muted">${esc(o.removed_reason)}</div>` : ""}</td>
      <td class="ai-actions">${o.status === "removed"
        ? `<button class="btn btn-sm-o" data-mod='{"tip":"oglas","id":${o.id},"akcija":"vrati"}'>${ikona("undo", "sm")}Vrati</button>`
        : `<button class="btn btn-sm-o" data-mod='{"tip":"oglas","id":${o.id},"akcija":"ukloni"}'>${ikona("trash", "sm")}Ukloni</button>`}
        ${o.status === "active" ? `<button class="btn btn-sm-o" data-mod='{"tip":"oglas","id":${o.id},"akcija":"${o.featured ? "skini_istaknuto" : "istakni"}"}'>${ikona("star", "sm")}${o.featured ? "Skini" : "Istakni"}</button>` : ""}</td></tr>`).join("")}
    </tbody></table></div>`;
}

async function tabKorisnici(params) {
  const q = params.get("q") || "";
  const data = await SERVER.rpc("mod_korisnici", { p_upit: q });
  const uloga = { user: "", moderator: "Moderator", admin: "Administrator" };
  return `<form class="admin-filter" data-admin-filter="korisnici"><input type="search" name="q" value="${esc(q)}" placeholder="Korisničko ime ili e-mail" aria-label="Pretraga korisnika">
      <button class="btn btn-primary" type="submit">Traži</button></form>
    <div class="table-wrap"><table class="spec admin-table"><thead><tr><th>Korisnik</th><th>Oglasi / prijave</th><th>Status</th><th>Radnje</th></tr></thead><tbody>
    ${data.map((u) => {
      const blok = u.banned_until && Date.parse(u.banned_until) > Date.now();
      const ja_ = u.id === SERVER.korisnik.id, mozeMenjati = !ja_ && (u.role === "user" || SERVER.admin);
      const m = (akcija, ik, t) => `<button class="btn btn-sm-o" data-mod='{"tip":"korisnik","id":"${u.id}","ime":"${esc(u.username)}","akcija":"${akcija}"}'>${ikona(ik, "sm")}${t}</button>`;
      return `<tr><td><a class="link" href="/prodavac/${encodeURIComponent(u.username)}">@${esc(u.username)}</a>${uloga[u.role] ? ` <span class="badge">${uloga[u.role]}</span>` : ""}
          <div class="small muted">${esc(u.email)} · ${esc(u.city || "")} · od ${new Date(u.created_at).toLocaleDateString("sr-Latn-RS")}</div></td>
        <td class="num">${u.oglasa} / ${u.prijava}</td>
        <td>${blok ? `<span class="down">Blokiran do ${vremeKratko(u.banned_until)}</span><div class="small muted">${esc(u.ban_reason || "")}</div>` : u.verified ? `<span class="verified">${ikona("verified", "sm")} Proveren</span>` : "—"}</td>
        <td class="ai-actions">${!mozeMenjati ? `<span class="muted small">${ja_ ? "Tvoj nalog" : "Samo administrator"}</span>` : [
          u.verified ? m("skini_proveru", "close", "Skini proveru") : m("proveri", "verified", "Proveri"),
          blok ? m("odblokiraj", "undo", "Odblokiraj") : m("blokiraj", "ban", "Blokiraj"),
          SERVER.admin && u.role !== "admin" ? (u.role === "moderator" ? m("ukloni_moderatora", "user", "Ukloni moderatora") : m("postavi_moderatora", "shield", "Postavi za moderatora")) : "",
        ].join("")}</td></tr>`;
    }).join("")}</tbody></table></div>`;
}

async function tabReci() {
  const { data, error } = await SERVER.sb.from("moderation_terms").select("*").order("action").order("term");
  if (error) throw error;
  return `<p class="muted" style="margin-bottom:16px">Reči se traže u naslovu, opisu i porukama, i kada su napisane sa razmacima ili tačkama („w h a t s a p p“).
      <b>Blokiraj</b> odbija objavu. <b>Označi</b> je propušta, ali pravi prijavu za moderatora.</p>
    ${SERVER.admin ? `<form class="admin-filter" id="recForm"><input name="term" required minlength="2" maxlength="60" placeholder="Reč ili izraz" aria-label="Reč ili izraz">
      <select name="action" aria-label="Radnja"><option value="oznaci">Označi</option><option value="blokiraj">Blokiraj</option></select>
      <input name="note" maxlength="100" placeholder="Napomena (nije obavezno)" aria-label="Napomena">
      <button class="btn btn-primary" type="submit">${ikona("plus", "sm")}Dodaj</button></form>` : `<p class="small muted">Spisak menja samo administrator.</p>`}
    <div class="table-wrap"><table class="spec"><thead><tr><th>Reč</th><th>Radnja</th><th>Napomena</th>${SERVER.admin ? "<th></th>" : ""}</tr></thead><tbody>
    ${data.map((t) => `<tr><td><code>${esc(t.term)}</code></td><td>${t.action === "blokiraj" ? `<span class="down">Blokiraj</span>` : "Označi"}</td><td class="muted">${esc(t.note || "")}</td>
      ${SERVER.admin ? `<td><button class="btn btn-sm-o" data-rec-del="${esc(t.term)}" aria-label="Obriši ${esc(t.term)}">${ikona("trash", "sm")}</button></td>` : ""}</tr>`).join("")}
    </tbody></table></div>`;
}

// Greške koje su korisnici dobili u pregledaču (poslednjih 30 dana)
// Greške se grupišu po poruci; greška samo iz starijih verzija sajta je verovatno već ispravljena
async function tabGreske() {
  const { data, error } = await SERVER.sb.from("client_errors").select("*").order("created_at", { ascending: false }).limit(500);
  if (error) throw error;
  if (!data.length) return `<p class="muted">Nema zabeleženih grešaka. Odlično.</p>`;
  const imePoId = Object.fromEntries(Object.values(PRODAVCI).map((p) => [p.id, p.ime]));
  const sada = mojaVerzija() || "";
  const grupe = [];
  for (const g of data) {
    const k = g.message.replace(/\d+/g, "#");
    let gr = grupe.find((x) => x.k === k);
    if (!gr) grupe.push(gr = { k, poruka: g.message, sve: [] });
    gr.sve.push(g);
  }
  const stara = (gr) => sada && gr.sve.every((g) => g.version && String(g.version).padEnd(14, "0") < String(sada).padEnd(14, "0"));
  const nove = grupe.filter((g) => !stara(g)), stare = grupe.filter(stara);
  const grupaHtml = (gr) => { const g = gr.sve[0];
    return `<li><time class="small muted">${vremeKratko(g.created_at)}</time>
    <span><b>${esc(gr.poruka)}</b> ${gr.sve.length > 1 ? `<span class="badge">${gr.sve.length}×</span>` : ""}${stara(gr) ? ` <span class="badge b-trade">iz starije verzije</span>` : ""}
      <span class="muted small" style="display:block">${esc(g.url || "")}${g.user_id ? ` · @${esc(imePoId[g.user_id] || "korisnik")}` : ""} · ${esc((g.user_agent || "").replace(/^Mozilla\/5\.0 /, "").slice(0, 80))}${g.version ? ` · v${esc(g.version)}` : ""}</span>
    ${g.source ? `<details><summary class="small">Detalji</summary><pre class="small" style="white-space:pre-wrap;overflow-wrap:anywhere">${esc(g.source)}</pre></details>` : ""}</span></li>`; };
  return `<p class="small muted" style="margin-bottom:12px">Greške koje su posetioci dobili u pregledaču, grupisane po poruci. Ista greška sa iste strane se beleži najviše jednom u 10 minuta.
      Greške iz dodataka pregledača (npr. kripto novčanika) se ne beleže.</p>
    <div class="row" style="gap:8px;margin-bottom:16px">${stare.length ? `<button type="button" class="btn btn-sm-o" data-greske-obrisi="stare">${ikona("check", "sm")}Obriši ispravljene (${stare.reduce((z, g) => z + g.sve.length, 0)})</button>` : ""}
      <button type="button" class="btn btn-sm-o" data-greske-obrisi="sve">${ikona("trash", "sm")}Obriši sve</button></div>
    ${nove.length ? `<h3 style="margin:0 0 8px">Iz trenutne verzije sajta</h3><ol class="log">${nove.map(grupaHtml).join("")}</ol>` : `<p class="muted">Iz trenutne verzije sajta (v${esc(sada)}) nema grešaka.</p>`}
    ${stare.length ? `<details style="margin-top:16px"><summary><b>Iz starijih verzija (${stare.length})</b> <span class="muted small">verovatno već ispravljeno</span></summary><ol class="log">${stare.map(grupaHtml).join("")}</ol></details>` : ""}`;
}
document.addEventListener("click", async (e) => {
  const b = e.target.closest("[data-greske-obrisi]");
  if (!b) return;
  const sve = b.dataset.greskeObrisi === "sve";
  if (!confirm(sve ? "Obrisati sve zabeležene greške?" : "Obrisati greške iz starijih verzija sajta?")) return;
  b.disabled = true;
  let q = SERVER.sb.from("client_errors").delete();
  q = sve ? q.not("id", "is", null) : q.lt("version", mojaVerzija()).not("version", "is", null);
  const { error } = await q;
  if (error) { toast(porukaGreske(error), "close"); b.disabled = false; return; }
  toast("Obrisano", "trash"); ruta();
});

// Forum: prijave, nedavno uklonjeno (uz vraćanje), zaključane i zakačene teme
async function tabForum() {
  const sb = SERVER.sb;
  const [pr, ukl, tem] = await Promise.all([
    sb.from("reports").select("id", { count: "exact", head: true }).eq("status", "open").not("forum_post_id", "is", null),
    sb.from("forum_posts").select("id,body,created_at,thread_id,autor:profiles!forum_posts_author_id_fkey(username),tema:forum_threads(title)").eq("removed", true).order("id", { ascending: false }).limit(40),
    sb.from("forum_threads").select("id,title,category,locked,pinned,removed,replies,last_post_at").or("locked.eq.true,pinned.eq.true").order("last_post_at", { ascending: false }).limit(60),
  ]);
  for (const r of [ukl, tem]) if (r.error) throw r.error;
  const tema = (t) => `<li class="admin-item"><div class="ai-main"><p><a class="link" href="/forum/tema/${t.id}"><b>${esc(t.title)}</b></a> <span class="muted small">· ${esc(forumKat(t.category).naziv)} · ${t.replies} ${odgovoraTekst(t.replies)}</span></p>
      <p class="small">${t.pinned ? `<span class="badge f-zakaceno">Zakačeno</span> ` : ""}${t.locked ? `<span class="badge f-zakljucano">Zaključano</span>` : ""}</p></div>
    <div class="ai-actions">${t.pinned ? `<button class="btn btn-sm-o" data-mod='{"tip":"forum","id":${t.id},"akcija":"otkaci"}'>${ikona("pin", "sm")}Otkači</button>` : ""}
      ${t.locked ? `<button class="btn btn-sm-o" data-mod='{"tip":"forum","id":${t.id},"akcija":"otkljucaj"}'>${ikona("undo", "sm")}Otključaj</button>` : ""}</div></li>`;
  return `<div class="admin-stats"><a class="stat stat-link" href="/admin?t=prijave"><span>Otvorene prijave sa foruma</span><b class="num">${pr.count || 0}</b></a>
      <a class="stat stat-link" href="/forum"><span>Forum</span><b class="num">${ikona("forum")}</b></a></div>
    <p class="small muted" style="margin:12px 0 18px">Na samom forumu moderator ima alatke uz svaku temu i objavu: zaključaj, zakači, premesti, preimenuj, ukloni ili vrati, blokiraj autora i ukloni sve njegove objave (spam).</p>
    <h3 style="margin:0 0 8px">Nedavno uklonjeno</h3>
    ${ukl.data.length ? `<ul class="admin-list">${ukl.data.map((p) => `<li class="admin-item"><div class="ai-main">
        <p><b>@${esc(p.autor?.username || "?")}</b> <span class="muted small">· ${vremeKratko(p.created_at)} · u temi <a class="link" href="/forum/tema/${p.thread_id}?o=${p.id}">${esc(p.tema?.title || "#" + p.thread_id)}</a></span></p>
        <blockquote class="quoted">${esc(p.body.slice(0, 300))}${p.body.length > 300 ? "…" : ""}</blockquote></div>
      <div class="ai-actions"><button class="btn btn-sm-o" data-mod='{"tip":"forum","id":${p.id},"akcija":"vrati"}'>${ikona("undo", "sm")}Vrati</button></div></li>`).join("")}</ul>` : `<p class="muted">Ništa nije uklonjeno.</p>`}
    <h3 style="margin:22px 0 8px">Zakačene i zaključane teme</h3>
    ${tem.data.length ? `<ul class="admin-list">${tem.data.map(tema).join("")}</ul>` : `<p class="muted">Nema zakačenih ni zaključanih tema.</p>`}`;
}

async function tabDnevnik() {
  const { data, error } = await SERVER.sb.from("moderation_log").select("*, moderator:profiles!moderation_log_moderator_id_fkey(username)").order("created_at", { ascending: false }).limit(200);
  if (error) throw error;
  const RADNJE = { ukloni: "uklonio oglas", vrati: "vratio oglas", istakni: "istakao oglas", skini_istaknuto: "skinuo isticanje", proveri: "proverio korisnika",
    skini_proveru: "skinuo proveru", blokiraj: "blokirao korisnika", odblokiraj: "odblokirao korisnika", postavi_moderatora: "postavio moderatora",
    ukloni_moderatora: "uklonio moderatora", pregled_razgovora: "pregledao razgovor", resolved: "rešio prijavu", dismissed: "odbacio prijavu", automatski_sklonjen: "automatski sklonio oglas", nalog_obrisan: "nalog obrisan",
    ukloni_temu: "uklonio temu na forumu", ukloni_objavu: "uklonio objavu na forumu", forum_zakljucaj: "zaključao temu", forum_otkljucaj: "otključao temu",
    forum_zakaci: "zakačio temu", forum_otkaci: "otkačio temu", forum_vrati: "vratio objavu na forumu", forum_premesti: "premestio temu", forum_preimenuj: "preimenovao temu",
    forum_ocisti: "uklonio sve objave korisnika na forumu" };
  const imePoId = Object.fromEntries(Object.values(PRODAVCI).map((p) => [p.id, p.ime]));
  if (!data.length) return `<p class="muted">Dnevnik je prazan.</p>`;
  return `<ol class="log">${data.map((l) => `<li><time class="small muted">${vremeKratko(l.created_at)}</time>
    <span><b>${l.moderator ? "@" + esc(l.moderator.username) : "Sistem"}</b> ${RADNJE[l.action] || esc(l.action)}
    ${l.target_type === "listing" ? `<a class="link" href="/oglas/${l.target_id}">#${esc(l.target_id)}</a>` : l.target_type === "forum" ? (/^forum_(zakljucaj|otkljucaj|zakaci|otkaci|premesti|preimenuj)$/.test(l.action) ? `<a class="link" href="/forum/tema/${esc(l.target_id)}">tema #${esc(l.target_id)}</a>` : `objava #${esc(l.target_id)}`) : l.target_type === "user" ? `<a class="link" href="/prodavac/${encodeURIComponent(imePoId[l.target_id] || "")}">@${esc(imePoId[l.target_id] || l.target_id.slice(0, 8))}</a>` : `#${esc(l.target_id)}`}
    ${l.reason ? `<span class="muted">· ${esc(l.reason)}</span>` : ""}</span></li>`).join("")}</ol>`;
}

/* ---------- radnje ---------- */
document.addEventListener("click", async (e) => {
  const b = e.target.closest("[data-mod]");
  const del = e.target.closest("[data-rec-del]");
  if (del) {
    const { error } = await SERVER.sb.from("moderation_terms").delete().eq("term", del.dataset.recDel);
    if (error) return toast(porukaGreske(error), "close");
    toast("Reč je obrisana", "trash"); return osveziAdmin();
  }
  if (!b) return;
  const m = JSON.parse(b.dataset.mod);
  try {
    if (m.tip === "oglas") {
      let razlog = null;
      if (m.akcija === "ukloni") {
        const d = await pitaj({ naslov: "Ukloni oglas", opis: "Prodavac će videti razlog uz svoj oglas.", polja: [{ ime: "razlog", oznaka: "Razlog", obavezno: true, placeholder: "Npr. Lažna kartica, potvrđeno poređenjem sa originalom" }], dugme: "Ukloni", opasno: true });
        if (!d) return; razlog = d.razlog.trim();
      }
      await SERVER.rpc("mod_oglas", { p_id: m.id, p_akcija: m.akcija, p_razlog: razlog });
      if (m.prijava) await SERVER.rpc("mod_prijava", { p_id: m.prijava, p_status: "resolved", p_napomena: (m.akcija === "ukloni" ? "Oglas uklonjen: " : "Oglas vraćen") + (razlog || "") });
      await SERVER.osveziOglas(m.id);
    } else if (m.tip === "korisnik") {
      let dana = null, razlog = null;
      if (m.akcija === "blokiraj") {
        const d = await pitaj({ naslov: `Blokiraj @${m.ime}`, opis: "Blokiran nalog ne može da objavljuje, licitira ni šalje poruke. Svi njegovi aktivni oglasi se sklanjaju.",
          polja: [{ ime: "dana", oznaka: "Trajanje", tip: "select", opcije: [["1", "1 dan"], ["7", "7 dana"], ["30", "30 dana"], ["3650", "Trajno"]] },
                  { ime: "razlog", oznaka: "Razlog", obavezno: true, placeholder: "Npr. Prodaja lažnih predmeta" }], dugme: "Blokiraj", opasno: true });
        if (!d) return; dana = +d.dana; razlog = d.razlog.trim();
      }
      await SERVER.rpc("mod_korisnik", { p_id: m.id, p_akcija: m.akcija, p_dana: dana, p_razlog: razlog });
      if (m.prijava) await SERVER.rpc("mod_prijava", { p_id: m.prijava, p_status: "resolved", p_napomena: `Korisnik blokiran: ${razlog}` });
      if (["blokiraj", "proveri", "skini_proveru"].includes(m.akcija)) await Promise.all([SERVER.ucitajOglase(), SERVER.ucitajProdavce()]);
    } else if (m.tip === "forum") {
      if (m.akcija === "ukloni") {
        const d = await pitaj({ naslov: "Ukloni objavu sa foruma", opis: "Razlog se upisuje u dnevnik. Prva objava u temi uklanja celu temu.", polja: [{ ime: "razlog", oznaka: "Razlog", obavezno: true, placeholder: "npr. Uvredljivo" }], dugme: "Ukloni", opasno: true });
        if (!d) return;
        forumObrisiSlike(await SERVER.rpc("forum_obrisi", { p_objava: m.id, p_razlog: d.razlog.trim() }));
        if (m.prijava) await SERVER.rpc("mod_prijava", { p_id: m.prijava, p_status: "resolved", p_napomena: "Objava uklonjena: " + d.razlog.trim() });
      } else if (m.akcija === "vrati") await SERVER.rpc("forum_vrati_objavu", { p_objava: m.id });
      else await SERVER.rpc("forum_mod_tema", { p_tema: m.id, p_akcija: m.akcija, p_razlog: null });
    } else if (m.tip === "prijava") {
      const d = await pitaj({ naslov: m.akcija === "resolved" ? "Označi kao rešeno" : "Odbaci prijavu", polja: [{ ime: "napomena", oznaka: "Napomena (nije obavezno)" }], dugme: "Potvrdi" });
      if (!d) return;
      await SERVER.rpc("mod_prijava", { p_id: m.id, p_status: m.akcija, p_napomena: d.napomena.trim() || null });
    }
    toast("Sačuvano i upisano u dnevnik", "check");
    osveziAdmin();
  } catch (err) { toast(porukaGreske(err), "close"); }
});

document.addEventListener("submit", async (e) => {
  const f = e.target;
  if (f.dataset.adminFilter) {
    e.preventDefault();
    const p = new URLSearchParams({ t: f.dataset.adminFilter });
    for (const [k, v] of new FormData(f)) if (v) p.set(k, v);
    idiNa("/admin?" + p);
  } else if (f.id === "recForm") {
    e.preventDefault();
    const d = Object.fromEntries(new FormData(f));
    const { error } = await SERVER.sb.from("moderation_terms").insert({ term: d.term.trim().toLowerCase(), action: d.action, note: d.note || null });
    if (error) return toast(/duplicate/i.test(error.message) ? "Ta reč je već na spisku" : porukaGreske(error), "close");
    toast("Reč je dodata", "check"); osveziAdmin();
  }
});

/* ---------- moji oglasi (na strani naloga) ---------- */
// Moj nalog → Moji oglasi: kartice sa slikom, stanjem i dugmadima (izmeni, prodato, ukloni)
async function mojiOglasiHtml() {
  const oglasi = await SERVER.mojiSviOglasi();
  if (!oglasi.length) return prazno("tag", "Još nemaš oglasa. Objavi prvi: besplatno je i traje minut.", "/dodaj", "Objavi oglas");
  const broj = (s) => oglasi.filter((o) => o.status === s).length;
  const kartica = (o) => {
    const k = kat(o.category), slika = o.thumb || o.photos?.[0], aktivan = o.status === "active";
    const cena = o.final_price || o.price, pod = podkategorija(o.category, o.subcategory);
    return `<article class="moj-oglas ${aktivan ? "" : "neaktivan"}">
      ${aktivan ? `<label class="mo-izbor" title="Izaberi za masovne izmene"><input type="checkbox" value="${o.id}" data-mo-izbor aria-label="Izaberi: ${esc(o.title)}"></label>` : ""}
      <a class="mo-slika" href="${o.status === "removed" ? "#" : urlOglasa(o)}" style="background:${k.boja}" ${o.status === "removed" ? 'tabindex="-1" aria-hidden="true"' : ""}>
        ${slika ? `<img src="${SERVER.url(slika)}" alt="" loading="lazy" decoding="async">` : ikona(k.ikona)}
        <span class="mo-status s-${o.status}">${STATUS_OGLASA[o.status] || o.status}</span>
        <span class="nalepnica mala">${rsd(cena)}</span></a>
      <div class="mo-info">
        <span class="small muted">${esc(k.naziv)}${pod ? ` · ${esc(pod.naziv)}` : ""}${o.is_auction ? " · licitacija" : ""}</span>
        <b>${o.status === "removed" ? esc(o.title) : `<a href="${urlOglasa(o)}">${esc(o.title)}</a>`}</b>
        <span class="small muted">Objavljeno ${vremeKratko(o.created_at)}${o.edited_at ? ` · izmenjeno ${esc(kadIzmenjeno(Date.parse(o.edited_at)))}` : ""}</span>
        ${aktivan ? `<span class="small muted">${pregledaTekst(o.views || 0)}${SERVER.cuvanja?.[o.id] ? ` · sačuvalo ${SERVER.cuvanja[o.id]}` : ""}</span>` : ""}
        ${aktivan && o.expires_at ? `<span class="small ${Date.parse(o.expires_at) - Date.now() < 5 * 864e5 ? "down" : "muted"}">Važi još ${Math.max(0, Math.ceil((Date.parse(o.expires_at) - Date.now()) / 864e5))} dana</span>` : ""}
        ${o.removed_reason ? `<span class="small down">Razlog uklanjanja: ${esc(o.removed_reason)}</span>` : ""}
      </div>
      ${aktivan ? `<div class="mo-dugmad">
        <button class="btn btn-sm-o" data-izmeni-oglas="${o.id}">${ikona("tag", "sm")}Izmeni</button>
        <button class="btn btn-sm-o" data-status="${o.id}:sold">${ikona("check", "sm")}Prodato</button>
        ${Date.now() - Date.parse(o.bumped_at || o.created_at) >= 7 * 864e5 ? `<button class="btn btn-sm-o" data-osvezi="${o.id}" title="Na vrh liste i još 60 dana">${ikona("arrow", "sm")}Osveži</button>` : ""}
        <button class="btn btn-sm-o" data-status="${o.id}:removed" aria-label="Ukloni oglas">${ikona("trash", "sm")}</button></div>`
        : o.status === "expired" ? `<div class="mo-dugmad"><button class="btn btn-primary btn-sm" data-osvezi="${o.id}">${ikona("arrow", "sm")}Obnovi oglas</button></div>` : ""}
    </article>`;
  };
  const od = PRODAVCI[ja()]?.odmor;
  return `${od ? `<p class="rez-panel">${ikona("clock", "sm")}<span>Na odmoru si do <b>${esc(kadDan(od.do))}</b>: ${broj("paused")} ${broj("paused") === 1 ? "oglas je pauziran" : "oglasa je pauzirano"}.</span><button type="button" class="btn btn-sm-o" data-odmor-kraj>Vrati se sada</button></p>` : ""}
    <div class="mo-zbir"><span><b>${broj("active")}</b> ${broj("active") % 10 === 1 && broj("active") % 100 !== 11 ? "aktivan" : "aktivnih"}</span><span><b>${broj("sold")}</b> ${broj("sold") % 10 === 1 && broj("sold") % 100 !== 11 ? "prodat" : "prodatih"}</span>${broj("expired") ? `<span><b>${broj("expired")}</b> isteklih</span>` : ""}<span><b>${broj("removed")}</b> uklonjenih</span>
      <a class="btn btn-primary btn-sm" href="/dodaj">${ikona("plus", "sm")}Novi oglas</a></div>
    ${broj("active") > 1 ? `<div class="mo-masovno"><label class="check-inline small"><input type="checkbox" data-mo-svi> Izaberi sve aktivne</label>
      <div class="mo-traka" id="moTraka" hidden><b data-mo-broj>Izabrano: 0</b>
        <button type="button" class="btn btn-sm-o" data-mo-akcija="osvezi">${ikona("arrow", "sm")}Osveži</button>
        <button type="button" class="btn btn-sm-o" data-mo-akcija="snizi">${ikona("tag", "sm")}Sniži…</button>
        <button type="button" class="btn btn-sm-o" data-mo-akcija="ukloni">${ikona("trash", "sm")}Ukloni</button></div></div>` : ""}
    <div class="moji-oglasi">${oglasi.map(kartica).join("")}</div>`;
}

/* ---------- događaji: predlozi korisnika i sa kalendara sajmova ---------- */
async function tabDogadjaji() {
  await SERVER.ucitajZajednicu();
  const pred = DOGADJAJI.filter((d) => d.status === "predlog").sort((a, b) => a.pocetak.localeCompare(b.pocetak));
  const objavljeni = DOGADJAJI.filter((d) => d.status === "odobren" && (d.ponavljanje || datumDogadjaja(d.kraj) > new Date())).sort((a, b) => a.pocetak.localeCompare(b.pocetak));
  const izvor = (d) => d.izvor === "kalendar" ? `<span class="badge b-auction">Kalendar sajma</span>` : d.izvor === "korisnik" ? `<span class="badge b-trade">Predlog korisnika</span>` : `<span class="badge">Tim</span>`;
  const red = (d, akcije) => `<li class="admin-item"><div class="ai-main">
      <div class="ai-top">${izvor(d)}<span class="badge">${esc(d.tip)}</span>${d.ponavljanje ? `<span class="muted small">${esc(opisPonavljanja(d.ponavljanje, d.pocetak))}</span>` : ""}</div>
      <p><b>${esc(d.naziv)}</b></p>
      <p class="small muted">${datumDogadjaja(d.pocetak).toLocaleString("sr-Latn-RS", { weekday: "short", day: "numeric", month: "short", year: "numeric", hour: "2-digit", minute: "2-digit" })} · ${esc(d.mesto)}, ${esc(d.grad)}${d.link ? ` · <a class="link" href="${esc(d.link)}" target="_blank" rel="noopener">izvor</a>` : ""}</p>
      ${d.opis ? `<p class="small">${esc(d.opis.slice(0, 240))}</p>` : ""}</div>
    <div class="ai-actions">${akcije}</div></li>`;
  return `<div class="row" style="margin-bottom:16px;align-items:center"><button class="btn" data-kalendari>${ikona("calendar")}Proveri kalendare sajmova sada</button>
      <span class="muted small">Automatski svakog ponedeljka ujutru. Nađeni događaji stižu ovde kao predlozi.</span></div>
    <h2 style="font-size:22px;margin:8px 0 12px">Čeka odobrenje (${pred.length})</h2>
    ${pred.length ? `<ul class="admin-list">${pred.map((d) => red(d, `<button class="btn btn-primary btn-sm" data-mod-dog="${esc(d.id)}:odobri">${ikona("check", "sm")}Odobri</button>
      <a class="btn btn-sm" href="/dogadjaji/novi?uredi=${encodeURIComponent(d.id)}">Uredi</a>
      <button class="btn-sm-o" data-mod-dog="${esc(d.id)}:odbij">Odbij</button>`)).join("")}</ul>` : `<p class="muted">Nema predloga.</p>`}
    <h2 style="font-size:22px;margin:28px 0 12px">Objavljeni (${objavljeni.length})</h2>
    <ul class="admin-list">${objavljeni.map((d) => red(d, `<a class="btn btn-sm" href="/dogadjaji/novi?uredi=${encodeURIComponent(d.id)}">Uredi</a>
      <button class="btn-sm-o" data-mod-dog="${esc(d.id)}:obrisi">${ikona("trash", "sm")}Obriši</button>`)).join("")}</ul>`;
}
document.addEventListener("click", async (e) => {
  const k = e.target.closest("[data-kalendari]");
  if (k) {
    k.disabled = true; k.lastChild.textContent = "Proveravam…";
    try {
      await SERVER.rpc("mod_proveri_kalendare");
      await new Promise((r) => setTimeout(r, 12000)); // odgovore sajtova baza dobija u pozadini
      const n = await SERVER.rpc("mod_obradi_kalendare");
      toast(n ? `Nađeno novih događaja: ${n}` : "Nema novih događaja na kalendarima", "calendar");
      osveziAdmin();
    } catch (err) { toast(porukaGreske(err), "close"); k.disabled = false; }
    return;
  }
  const b = e.target.closest("[data-mod-dog]");
  if (!b) return;
  const [id, akcija] = b.dataset.modDog.split(":");
  let razlog = null;
  if (akcija === "odbij") {
    const d = await pitaj({ naslov: "Odbij događaj", polja: [{ ime: "razlog", oznaka: "Razlog (vidi ga autor predloga)", placeholder: "npr. Nije kolekcionarski događaj" }], dugme: "Odbij", opasno: true });
    if (!d) return; razlog = d.razlog.trim() || null;
  }
  if (akcija === "obrisi" && !confirm("Obrisati događaj? Brišu se i prijave dolazaka.")) return;
  try {
    await SERVER.rpc("mod_dogadjaj", { p_id: id, p_akcija: akcija, p_razlog: razlog });
    toast({ odobri: "Događaj je objavljen", odbij: "Predlog je odbijen", obrisi: "Događaj je obrisan" }[akcija], "check");
    osveziAdmin();
  } catch (err) { toast(porukaGreske(err), "close"); }
});

/* ---------- katalog i serije: predlozi korisnika ---------- */
async function tabKatalog() {
  await SERVER.ucitajKatalog();
  const autor = (id) => Object.values(PRODAVCI).find((p) => p.id === id)?.ime;
  const red = (tip, x, opis) => `<li class="admin-item"><div class="ai-main">
      <div class="ai-top"><span class="badge ${tip === "serija" ? "b-trade" : "b-auction"}">${tip === "serija" ? "Serijal" : "Predmet"}</span><span class="badge">${esc(kat(x.kat).naziv)}</span>
        <span class="muted small">${autor(x.autor) ? "predložio @" + esc(autor(x.autor)) : ""}</span></div>
      <p><b>${esc(x.naziv)}</b></p><p class="small muted">${opis}</p>${x.opis ? `<p class="small">${esc(x.opis.slice(0, 240))}</p>` : ""}</div>
    <div class="ai-actions">${x.status === "predlog" ? `<button class="btn btn-primary btn-sm" data-mod-kat="${tip}:${esc(x.id)}:odobri">${ikona("check", "sm")}Odobri</button>` : ""}
      <a class="btn btn-sm" href="/${tip === "serija" ? "serijali/nova" : "katalog/novi"}?uredi=${encodeURIComponent(x.id)}">Uredi</a>
      ${x.status === "predlog" ? `<button class="btn-sm-o" data-mod-kat="${tip}:${esc(x.id)}:odbij">Odbij</button>` : `<button class="btn-sm-o" data-mod-kat="${tip}:${esc(x.id)}:obrisi">${ikona("trash", "sm")}Obriši</button>`}</div></li>`;
  const opisPredmeta = (x) => [x.brend, x.godina, x.broj && "broj " + x.broj].filter(Boolean).map(esc).join(" · ") || "bez dodatnih podataka";
  const opisSerije = (x) => `${x.stavke ? `${x.stavke.length} stavki (spisak)` : `brojevi ${x.od}–${x.do}`} · ključna reč „${esc(x.kljuc)}“`;
  const pred = [...KATALOG.filter((x) => x.status === "predlog").map((x) => red("predmet", x, opisPredmeta(x))), ...SERIJE.filter((x) => x.status === "predlog").map((x) => red("serija", x, opisSerije(x)))];
  const obj = [...SERIJE.filter((x) => x.status === "odobren").map((x) => red("serija", x, opisSerije(x))), ...KATALOG.filter((x) => x.status === "odobren").map((x) => red("predmet", x, opisPredmeta(x)))];
  return `<h2 style="font-size:22px;margin:8px 0 12px">Čeka odobrenje (${pred.length})</h2>
    ${pred.length ? `<ul class="admin-list">${pred.join("")}</ul>` : `<p class="muted">Nema predloga.</p>`}
    <h2 style="font-size:22px;margin:28px 0 12px">Objavljeno (${obj.length})</h2>
    ${obj.length ? `<ul class="admin-list">${obj.slice(0, 200).join("")}</ul>` : `<p class="muted">Još ništa nije objavljeno.</p>`}`;
}
document.addEventListener("click", async (e) => {
  const b = e.target.closest("[data-mod-kat]");
  if (!b) return;
  const [tip, id, akcija] = b.dataset.modKat.split(":");
  let razlog = null;
  if (akcija === "odbij") {
    const d = await pitaj({ naslov: tip === "serija" ? "Odbij serijal" : "Odbij predmet", polja: [{ ime: "razlog", oznaka: "Razlog (vidi ga autor)", placeholder: "npr. Već postoji u katalogu" }], dugme: "Odbij", opasno: true });
    if (!d) return; razlog = d.razlog.trim() || null;
  }
  if (akcija === "obrisi" && !confirm(tip === "serija" ? "Obrisati serijal? Briše se i napredak svih kolekcionara u njemu." : "Obrisati predmet iz kataloga? Oglasi ostaju, samo se odvezuju od predmeta.")) return;
  try {
    await SERVER.rpc("mod_katalog", { p_tip: tip, p_id: id, p_akcija: akcija, p_razlog: razlog });
    toast({ odobri: "Objavljeno", odbij: "Predlog je odbijen", obrisi: "Obrisano" }[akcija], "check");
    osveziAdmin();
  } catch (err) { toast(porukaGreske(err), "close"); }
});

// Razgovor oko prijavljene poruke (samo za prijave poruka; baza upisuje svako otvaranje u dnevnik)
document.addEventListener("click", async (e) => {
  const b = e.target.closest("[data-razgovor-prijave]");
  if (!b) return;
  const mesto = document.getElementById("rzp-" + b.dataset.razgovorPrijave);
  if (mesto.childElementCount) { mesto.innerHTML = ""; b.lastChild.textContent = "Prikaži razgovor oko poruke"; return; }
  b.disabled = true;
  const { data, error } = await SERVER.sb.rpc("razgovor_uz_prijavu", { p_prijava: +b.dataset.razgovorPrijave });
  b.disabled = false;
  if (error) return toast(porukaGreske(error), "close");
  mesto.innerHTML = data.length ? `<ol class="rzp-lista">${data.map((m) => `<li class="${m.prijavljena ? "prijavljena" : ""}">
      <span class="small muted">${m.posiljalac ? "@" + esc(m.posiljalac) : "Sistem"} · ${vremeKratko(m.poslato)}${m.prijavljena ? " · <b>prijavljena poruka</b>" : ""}</span>
      <p>${esc(m.tekst).replace(/\n/g, "<br>")}</p></li>`).join("")}</ol>` : `<p class="small muted">Razgovor je obrisan.</p>`;
  b.lastChild.textContent = "Sakrij razgovor";
});
