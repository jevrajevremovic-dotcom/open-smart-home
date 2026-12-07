/* Geek Srbija: slike predmeta na polici. Sajt sam traži sliku po nazivu i kategoriji (katalog sajta, pa slika-predmeta.php:
   Deezer/iTunes, Scryfall, YGOPRODeck, Brickset, Open Library, Wikipedija); korisnik može da izabere drugu ili otpremi svoju. */

const IZVOR_SVOJA = "svoja";
const tudjaSlika = (s) => s.slika && s.izvorSlike && s.izvorSlike !== IZVOR_SVOJA && s.izvorSlike !== "Katalog";

// Katalog sajta: slike koje su korisnici dodali uz predmete u katalogu
function kandidatiIzKataloga(naziv, katId) {
  return (typeof KATALOG !== "undefined" ? KATALOG : [])
    .filter((k) => k.slika && k.kat === katId && (!k.status || k.status === "odobren"))
    .map((k) => ({ url: k.slika, izvor: "Katalog", naslov: k.naziv, ocena: slicnost(naziv, k.naziv) + 0.1 }))
    .filter((k) => k.ocena >= 0.85).sort((a, b) => b.ocena - a.ocena).slice(0, 3);
}

// ok: da li je pretraga uspela (ako server nije odgovorio, predmet se ne označava kao „bez slike“)
async function kandidatiSlike(naziv, katId) {
  const lok = kandidatiIzKataloga(naziv, katId);
  try {
    const r = await fetch(`/slika-predmeta.php?v=4&q=${encodeURIComponent(naziv.slice(0, 90))}&kat=${encodeURIComponent(katId)}`);
    if (!r.ok) return { ok: r.status === 400, lista: lok };
    const spolja = (await r.json()).kandidati || [];
    return { ok: true, lista: [...lok, ...spolja.filter((x) => !lok.some((l) => l.url === x.url))] };
  } catch { return { ok: false, lista: lok }; }
}

// Automatski: za predmete bez slike (najviše 30 po poseti), po tri istovremeno
let dopunjavamSlike = false;
async function dopuniSlikePolice() {
  if (dopunjavamSlike || !SERVER?.korisnik) return;
  const bez = kolekcija().filter((s) => !s.slika && !s.izvorSlike).slice(0, 30);
  if (!bez.length) return;
  dopunjavamSlike = true;
  const status = (t) => { const el = document.getElementById("slikeStatus"); if (el) el.textContent = t; };
  let nadjeno = 0, gotovo = 0;
  status(`Tražim slike predmeta… 0/${bez.length}`);
  try {
    for (let i = 0; i < bez.length; i += 3) {
      await Promise.all(bez.slice(i, i + 3).map(async (s) => {
        const { ok, lista } = await kandidatiSlike(s.naziv, s.kat);
        const k = lista[0];
        if (k && (k.ocena >= 0.7 || k.izvor === "Brickset")) { await SERVER.postaviSlikuPolice(s.id, k.url, k.izvor).catch(() => {}); nadjeno++; }
        else if (ok) await SERVER.postaviSlikuPolice(s.id, null, "nema").catch(() => {});
        gotovo++;
      }));
      status(`Tražim slike predmeta… ${gotovo}/${bez.length}`);
    }
  } finally { dopunjavamSlike = false; }
  status(nadjeno ? `Pronađeno slika: ${nadjeno}. Ako neka nije prava, klikni „Slika“ i izaberi drugu.` : "");
  if (nadjeno && (trenutna().startsWith("/kolekcija") || /^\/(prijava|nalog)/.test(trenutna()))) { const y = scrollY; ruta(); scrollTo(0, y); }
}

function slikaPredmetaHtml(s, k) {
  return s.slika ? `<img src="${esc(s.slika)}" alt="" loading="lazy" decoding="async" referrerpolicy="no-referrer"${tudjaSlika(s) ? ` title="Slika: ${esc(s.izvorSlike)}"` : ""}>` : ikona(k.ikona);
}

function kandidatiHtml(lista) {
  if (!lista.length) return `<p class="muted small">Nisam našao sliku. Probaj sa drugim nazivom (npr. izvođač i naziv albuma, ili naziv na engleskom) ili otpremi svoju fotografiju.</p>`;
  return `<div class="slika-kandidati">${lista.map((k, i) => `<button type="button" class="slika-kandidat" data-kol-izaberi="${i}">
    <img src="${esc(k.url)}" alt="" loading="lazy" referrerpolicy="no-referrer"><span class="small"><b>${esc(k.naslov)}</b><span class="muted">${esc(k.izvor)}</span></span></button>`).join("")}</div>`;
}
async function traziKandidate(naziv, katId) {
  const box = document.getElementById("slikaKandidati");
  if (!box) return;
  box.innerHTML = `<p class="muted small">Tražim…</p>`;
  const { lista } = await kandidatiSlike(naziv, katId);
  window.__kandidatiSlike = lista;
  if (document.getElementById("slikaKandidati") === box) box.innerHTML = kandidatiHtml(lista);
}
function otvoriSlikuPredmeta(id) {
  const s = kolekcija().find((x) => x.id === id);
  if (!s) return;
  prikaziModal(`<div class="modal-box wide" id="slikaModal" data-id="${esc(id)}" role="dialog" aria-modal="true" aria-labelledby="slikaNaslov">
    <h3 id="slikaNaslov">Slika za „${esc(s.naziv)}”</h3>
    <form class="row slika-trazi" id="slikaTraziForm"><label class="sr" for="slikaPojam">Traži sliku</label>
      <input id="slikaPojam" name="q" value="${esc(s.naziv)}" maxlength="90" style="flex:1;min-width:0"><button class="btn" type="submit">${ikona("search")}Traži</button></form>
    <div id="slikaKandidati"></div>
    <p class="form-msg" id="slikaMsg" role="alert"></p>
    <div class="row" style="margin-top:12px">
      <label class="btn btn-primary">${ikona("camera")}Otpremi svoju<input type="file" accept="image/*" class="sr" data-kol-slika-fajl="${esc(id)}"></label>
      ${s.slika ? `<button type="button" class="btn btn-ghost" data-kol-bez-slike="${esc(id)}">${ikona("trash")}Bez slike</button>` : ""}
      <button type="button" class="btn btn-ghost" data-close>Zatvori</button></div>
    <p class="small muted">Omoti, korice i slike karata pripadaju izdavačima; na polici piše odakle je slika preuzeta.</p></div>`);
  traziKandidate(s.naziv, s.kat);
}

async function sacuvajSliku(id, url, izvor) {
  const msg = document.getElementById("slikaMsg");
  try { await SERVER.postaviSlikuPolice(id, url, izvor); zatvoriModal(); toast(url ? "Slika je sačuvana" : "Slika je uklonjena", "check"); const y = scrollY; ruta(); scrollTo(0, y); }
  catch (err) { if (msg) msg.textContent = porukaGreske(err); }
}

document.addEventListener("click", (e) => {
  const o = e.target.closest("[data-kol-slika]");
  if (o) return otvoriSlikuPredmeta(o.dataset.kolSlika);
  const izb = e.target.closest("[data-kol-izaberi]");
  if (izb) { const k = window.__kandidatiSlike?.[+izb.dataset.kolIzaberi]; if (k) sacuvajSliku(document.getElementById("slikaModal").dataset.id, k.url, k.izvor); return; }
  const bez = e.target.closest("[data-kol-bez-slike]");
  if (bez) sacuvajSliku(bez.dataset.kolBezSlike, null, "nema");
});
document.addEventListener("submit", (e) => {
  if (e.target.id !== "slikaTraziForm") return;
  e.preventDefault();
  const s = kolekcija().find((x) => x.id === document.getElementById("slikaModal").dataset.id);
  const q = e.target.q.value.trim();
  if (s && q.length >= 2) traziKandidate(q, s.kat);
});
document.addEventListener("change", async (e) => {
  const f = e.target;
  if (!f.matches?.("[data-kol-slika-fajl]") || !f.files?.[0]) return;
  const msg = document.getElementById("slikaMsg");
  if (msg) msg.textContent = "Otpremam…";
  try { await SERVER.otpremiSlikuPolice(f.dataset.kolSlikaFajl, await smanjiSliku(f.files[0], 800, 0.82)); zatvoriModal(); toast("Slika je sačuvana", "check"); const y = scrollY; ruta(); scrollTo(0, y); }
  catch (err) { if (msg) msg.textContent = porukaGreske(err); }
});
