/* Geek Srbija: automatsko licitiranje (najviša ponuda), pregledi oglasa i uvid za prodavca, brzi odgovori u porukama,
   masovne izmene u „Moji oglasi“ i vodiči (vodici.json, isti tekst čita i index.php za Google). */

/* ---------------------------------------------------------------- automatsko licitiranje */
async function prikaziMojuNajvisu(id) {
  const el = document.getElementById("mojaMax");
  if (!el || !SERVER?.korisnik) return;
  const { data } = await SERVER.sb.from("bid_max").select("max_amount").eq("listing_id", +id).maybeSingle();
  if (!data || !document.getElementById("mojaMax")) return;
  el.hidden = false;
  el.closest("details")?.setAttribute("open", "");
  el.innerHTML = `${ikona("check", "sm")} Tvoja najviša ponuda: <b>${rsd(data.max_amount)}</b>. Sajt licitira umesto tebe do tog iznosa. Možeš samo da je povećaš.`;
  const inp = document.querySelector("#maxForm [name=max]");
  if (inp) inp.min = data.max_amount + 1;
}
document.addEventListener("submit", async (e) => {
  const f = e.target;
  if (f.id !== "maxForm") return;
  e.preventDefault();
  if (trebaPrijava()) return;
  const id = idOglasa(trenutna().split("?")[0].split("/")[2]), b = f.querySelector("button"), max = +f.max.value;
  b.disabled = true;
  try {
    const [r] = await SERVER.rpc("postavi_najvisu_ponudu", { p_listing: +id, p_max: max });
    await SERVER.osveziOglas(id);
    toast(r.vodim ? `Vodiš sa ${rsd(r.najvisa)}. Sajt licitira umesto tebe do ${rsd(max)}.` : `Neko ima istu ili višu najvišu ponudu. Sada je ${rsd(r.najvisa)}.`, "gavel");
    const y = scrollY; ruta(); scrollTo(0, y);
  } catch (err) { toast(porukaGreske(err), "close"); b.disabled = false; }
});

/* ---------------------------------------------------------------- pregledi oglasa i uvid */
// Pregled se beleži jednom po poseti (sessionStorage); vlasnikovi pregledi se ne broje
function zabeleziPregled(o) {
  if (!SERVER || !o || o.prodavac === ja() || (o.status && o.status !== "active")) return;
  const k = "gs-pregled-" + o.id;
  try { if (sessionStorage.getItem(k)) return; sessionStorage.setItem(k, "1"); } catch { /* privatni režim */ }
  SERVER.sb.rpc("zabelezi_pregled", { p_id: +o.id }).then(() => {}, () => {});
}
const pregledaTekst = (n) => `${n} ${n % 10 === 1 && n % 100 !== 11 ? "pregled" : [2, 3, 4].includes(n % 10) && ![12, 13, 14].includes(n % 100) ? "pregleda" : "pregleda"}`;
function savetUvida(pregledi, sacuvano, razgovora, dana) {
  if (pregledi < 15) return dana >= 7 ? "Malo pregleda: osveži oglas da ode na vrh liste, dodaj bolju naslovnu fotografiju ili ga podeli u Facebook grupi." : "Oglas je nov: pregledi stižu u prvih nekoliko dana.";
  if (razgovora === 0 && pregledi >= 40) return "Puno pregleda, a niko nije pisao: možda je cena visoka. Probaj sniženje od 5–10%: oni koji prate oglas dobijaju obaveštenje.";
  if (sacuvano >= 3 && razgovora === 0) return "Ljudi ga čuvaju, ali ne pišu: uključi „Primam ponude“ ili malo spusti cenu.";
  return "Oglas dobro prolazi.";
}
async function crtajUvid(o) {
  const el = document.getElementById("uvidOglasa");
  if (!el) return;
  let razgovora = 0;
  try { razgovora = ((await SERVER.rpc("razgovori_po_oglasu", {})) || []).find((x) => String(x.listing_id) === String(o.id))?.razgovora || 0; } catch { /* bez broja razgovora */ }
  const sacuvano = SERVER.cuvanja?.[o.id] || 0, pregledi = o.pregledi || 0;
  el.innerHTML = `<div class="uvid-brojevi"><span><b class="num">${pregledi}</b>pregleda</span><span><b class="num">${sacuvano}</b>sačuvalo</span><span><b class="num">${razgovora}</b>${razgovora === 1 ? "razgovor" : "razgovora"}</span></div>
    <p class="small">${ikona("chart", "sm")}${esc(savetUvida(pregledi, sacuvano, razgovora, o.dana ?? 0))}</p>`;
}

/* ---------------------------------------------------------------- brzi odgovori u porukama */
function brziOdgovoriHtml(c) {
  if (!c.listing_id) return "";
  const o = nadjiOglas(c.listing_id), prodavac = c.seller_id === SERVER?.korisnik?.id;
  // posle dogovora ili prodaje pitanja tipa „Da li je još dostupno?“ više nemaju smisla
  if ((o?.status && o.status !== "active") || (c.poruke || []).some((m) => m.kind === "dogovor")) return "";
  const lista = prodavac
    ? ["Da, još je dostupno.", "Šaljem sutra Post Expressom.", o?.grad ? `Može lično preuzimanje u ${o.grad}.` : "Može lično preuzimanje.", o?.cena ? `Poslednja cena je ${rsd(o.cena)}.` : "", "Hvala, javiću se kad pošaljem.", "Nažalost, prodato je."]
    : ["Da li je još dostupno?", "Da li može lično preuzimanje?", "Koliko košta slanje?", "Da li može malo niža cena?", "Imaš li još fotografija?", "Uzimam. Kako da se dogovorimo?"];
  return `<div class="brzi-odgovori" aria-label="Brzi odgovori">${lista.filter(Boolean).map((t) => `<button type="button" class="chip" data-brzi="${esc(t)}">${esc(t)}</button>`).join("")}</div>`;
}
document.addEventListener("click", (e) => {
  const b = e.target.closest("[data-brzi]");
  if (!b) return;
  const ta = document.getElementById("odgovorTekst");
  if (!ta) return;
  ta.value = ta.value.trim() ? `${ta.value.trim()} ${b.dataset.brzi}` : b.dataset.brzi;
  ta.focus(); ta.setSelectionRange(ta.value.length, ta.value.length);
});

/* ---------------------------------------------------------------- masovne izmene u „Moji oglasi“ */
const izabraniOglasi = () => [...document.querySelectorAll("[data-mo-izbor]:checked")].map((c) => c.value);
function osveziTrakuIzbora() {
  const t = document.getElementById("moTraka"), n = izabraniOglasi().length;
  if (!t) return;
  t.hidden = !n;
  t.querySelector("[data-mo-broj]").textContent = `Izabrano: ${n}`;
}
document.addEventListener("change", (e) => {
  if (e.target.matches?.("[data-mo-izbor]")) return osveziTrakuIzbora();
  if (e.target.matches?.("[data-mo-svi]")) { document.querySelectorAll("[data-mo-izbor]").forEach((c) => { c.checked = e.target.checked; }); osveziTrakuIzbora(); }
});
document.addEventListener("click", async (e) => {
  const b = e.target.closest("[data-mo-akcija]");
  if (!b) return;
  const ids = izabraniOglasi(), akcija = b.dataset.moAkcija;
  if (!ids.length) return;
  let uspelo = 0, preskoceno = 0;
  if (akcija === "ukloni" && !confirm(`Ukloniti ${ids.length} ${ids.length === 1 ? "oglas" : "oglasa"}? Neće se više prikazivati na sajtu.`)) return;
  let pct = 0;
  if (akcija === "snizi") {
    const d = await pitaj({ naslov: `Sniži ${ids.length} ${ids.length === 1 ? "oglas" : "oglasa"}`, opis: "Stara cena ostaje precrtana, a ko prati oglas dobija obaveštenje da je pojeftinio. Licitacije se preskaču.",
      polja: [{ ime: "pct", oznaka: "Sniženje", tip: "select", opcije: [["5", "5%"], ["10", "10%"], ["15", "15%"], ["20", "20%"], ["25", "25%"], ["30", "30%"]] }], dugme: "Sniži" });
    if (!d) return; pct = +d.pct;
  }
  b.disabled = true;
  const dugmad = document.querySelectorAll("[data-mo-akcija]"); dugmad.forEach((x) => { x.disabled = true; });
  for (const id of ids) {
    try {
      if (akcija === "osvezi") await SERVER.rpc("osvezi_oglas", { p_id: +id });
      else if (akcija === "ukloni") await SERVER.promeniStatus(id, "removed");
      else if (akcija === "snizi") {
        const o = nadjiOglas(id);
        if (!o || o.licitacija) { preskoceno++; continue; }
        const nova = Math.max(1, Math.floor(o.cena * (1 - pct / 100) / 50) * 50);
        if (nova >= o.cena) { preskoceno++; continue; }
        await SERVER.izmeniOglas(id, { price: nova });
      }
      uspelo++;
    } catch { preskoceno++; }
  }
  await SERVER.ucitajOglase().catch(() => {});
  toast(`${{ osvezi: "Osveženo", ukloni: "Uklonjeno", snizi: "Sniženo" }[akcija]}: ${uspelo}${preskoceno ? ` · preskočeno ${preskoceno}${akcija === "osvezi" ? " (osvežavanje je moguće jednom u 7 dana)" : ""}` : ""}`, "check");
  ruta();
});

/* ---------------------------------------------------------------- vodiči */
let VODICI = null;
const ucitajVodice = () => (VODICI ? Promise.resolve(VODICI) : fetch("/vodici.json").then((r) => r.json()).then((d) => (VODICI = d)));
RUTE.vodic = ([slug]) => {
  const posle = () => ucitajVodice().then((lista) => {
    const el = document.getElementById("vodicSadrzaj");
    if (!el) return;
    const v = slug && lista.find((x) => x.slug === slug);
    if (slug && !v) { el.innerHTML = prazno("search", "Vodič ne postoji.", "/vodic", "Svi vodiči"); return; }
    if (!v) {
      el.innerHTML = `<div class="cene-head"><div><span class="eyebrow">${ikona("book", "sm")} Za kolekcionare</span><h1>Vodiči</h1><p class="muted">Kratki praktični saveti: procena, izdanja, pakovanje, stanje i popis kolekcije.</p></div></div>
        <div class="vodici">${lista.map((x) => `<a class="vodic-kartica" href="/vodic/${x.slug}" style="--k:${kat(x.kategorija)?.boja || "#FD4B22"}"><span class="vk-ik">${ikona(kat(x.kategorija)?.ikona || "book")}</span><b>${esc(x.naslov)}</b><span class="small muted">${esc(x.kratko)}</span></a>`).join("")}</div>`;
      document.title = "Vodiči za kolekcionare – Geek Srbija";
      return;
    }
    const k = kat(v.kategorija), ostali = lista.filter((x) => x.slug !== v.slug);
    document.title = `${v.naslov} – Geek Srbija`;
    el.innerHTML = `<nav class="crumbs" aria-label="Putanja"><a href="/vodic">Vodiči</a><span aria-hidden="true">/</span><span aria-current="page">${esc(v.naslov)}</span></nav>
      <article class="vodic-tekst" style="--k:${k?.boja || "#FD4B22"}"><span class="eyebrow">${ikona(k?.ikona || "book", "sm")} Vodič</span><h1>${esc(v.naslov)}</h1><p class="lead">${esc(v.kratko)}</p>${v.telo}</article>
      ${v.pretraga ? `<section class="section"><div class="section-head"><div><span class="eyebrow">Na Geek Srbiji</span><h2>${esc(k?.naziv || "Oglasi")}</h2></div><a href="/oglasi?kat=${v.pretraga}">Svi oglasi ${ikona("arrow", "sm")}</a></div>
        ${mreža(sviOglasi().filter((o) => o.kat === v.pretraga).slice(0, 4))}</section>` : ""}
      <section class="section"><div class="section-head"><div><span class="eyebrow">Još</span><h2>Ostali vodiči</h2></div></div>
        <div class="vodici">${ostali.map((x) => `<a class="vodic-kartica" href="/vodic/${x.slug}" style="--k:${kat(x.kategorija)?.boja || "#FD4B22"}"><span class="vk-ik">${ikona(kat(x.kategorija)?.ikona || "book")}</span><b>${esc(x.naslov)}</b></a>`).join("")}</div></section>`;
  }).catch(() => { const el = document.getElementById("vodicSadrzaj"); if (el) el.innerHTML = prazno("search", "Vodiči trenutno ne mogu da se učitaju.", "/", "Početna"); });
  return { naslov: "Vodiči", html: `<section class="section vodic" id="vodicSadrzaj"><div class="skelet" style="height:42px;width:60%"></div><div class="skelet" style="height:240px;margin-top:16px"></div></section>`, posle };
};
