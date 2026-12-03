// Fotografije: otpremanje (smanjenje u pregledaču), galerija na oglasu i uvećanje.
"use strict";

const MAX_SLIKA = 6;
let SLIKE_FORMA = []; // data URL-ovi za oglas koji se trenutno pravi

// Smanji sliku na najviše `max` px po dužoj strani i sačuvaj kao JPEG.
async function smanjiSliku(fajl, max = 1000, kvalitet = 0.8) {
  const url = URL.createObjectURL(fajl);
  try {
    const img = await new Promise((ok, greska) => { const i = new Image(); i.onload = () => ok(i); i.onerror = greska; i.src = url; });
    const k = Math.min(1, max / Math.max(img.naturalWidth, img.naturalHeight));
    const c = document.createElement("canvas");
    c.width = Math.round(img.naturalWidth * k); c.height = Math.round(img.naturalHeight * k);
    c.getContext("2d").drawImage(img, 0, 0, c.width, c.height);
    return c.toDataURL("image/jpeg", kvalitet);
  } finally { URL.revokeObjectURL(url); }
}

function uploaderHtml() {
  return `<div class="field"><span id="photoLbl">Fotografije <span class="muted small">(do ${MAX_SLIKA}, prva je naslovna)</span></span>
    <label class="photo-drop" id="photoDrop">
      <input type="file" id="photoInput" accept="image/*" multiple class="sr" aria-labelledby="photoLbl">
      ${ikona("camera")}<span>Dodaj fotografije ili ih prevuci ovde</span>
    </label>
    <ul class="photo-list" id="photoList" aria-label="Izabrane fotografije"></ul></div>`;
}

function crtajSlikeForme() {
  const ul = document.getElementById("photoList");
  if (!ul) return;
  ul.innerHTML = SLIKE_FORMA.map((src, i) => `<li class="photo-item">
    <img src="${src}" alt="Fotografija ${i + 1}">
    ${i === 0 ? `<span class="badge">Naslovna</span>` : `<button type="button" class="photo-btn photo-first" data-photo-first="${i}" aria-label="Postavi fotografiju ${i + 1} kao naslovnu">${ikona("star", "sm")}</button>`}
    <button type="button" class="photo-btn photo-del" data-photo-del="${i}" aria-label="Ukloni fotografiju ${i + 1}">${ikona("close", "sm")}</button>
  </li>`).join("");
  if (typeof nfOsvezi === "function") nfOsvezi(document.getElementById("addForm"));
}

async function dodajFajlove(fajlovi) {
  const slike = [...fajlovi].filter((f) => f.type.startsWith("image/"));
  const mesta = MAX_SLIKA - SLIKE_FORMA.length;
  if (!slike.length) return;
  if (mesta <= 0) return toast(`Najviše ${MAX_SLIKA} fotografija po oglasu`, "camera");
  for (const f of slike.slice(0, mesta)) {
    try { SLIKE_FORMA.push(await smanjiSliku(f)); }
    catch { toast(`Fotografija „${f.name}” ne može da se otvori`, "camera"); }
  }
  if (slike.length > mesta) toast(`Dodato ${mesta}, najviše je ${MAX_SLIKA} fotografija`, "camera");
  crtajSlikeForme();
}

document.addEventListener("change", (e) => {
  if (e.target.id === "photoInput") { dodajFajlove(e.target.files); e.target.value = ""; }
});
document.addEventListener("dragover", (e) => {
  const d = e.target.closest?.("#photoDrop");
  if (d) { e.preventDefault(); d.classList.add("drag"); }
});
document.addEventListener("dragleave", (e) => e.target.closest?.("#photoDrop")?.classList.remove("drag"));
document.addEventListener("drop", (e) => {
  const d = e.target.closest?.("#photoDrop");
  if (d) { e.preventDefault(); d.classList.remove("drag"); dodajFajlove(e.dataTransfer.files); }
});

/* ---------- galerija na oglasu ---------- */
function galerijaHtml(o) {
  if (!o.slike?.length) return art(o);
  const s = o.slike;
  return `<button type="button" class="gal-main" data-lightbox="0" aria-label="Uvećaj fotografiju">
      <img id="galMain" src="${s[0]}" alt="${esc(o.naslov)}" fetchpriority="high" decoding="async"></button>
    ${s.length > 1 ? `<button type="button" class="gal-strelica levo" data-gal-korak="-1" aria-label="Prethodna fotografija">${ikona("left")}</button>
    <button type="button" class="gal-strelica desno" data-gal-korak="1" aria-label="Sledeća fotografija">${ikona("right")}</button>
    <span class="gal-broj" id="galBroj" aria-live="polite">1 / ${s.length}</span>` : ""}
    ${s.length > 1 ? `<div class="gal-thumbs" role="list">${s.map((src, i) => `<button type="button" role="listitem" class="gal-thumb ${i === 0 ? "on" : ""}" data-thumb="${i}" aria-label="Fotografija ${i + 1} od ${s.length}"><img src="${src}" alt=""></button>`).join("")}</div>` : ""}`;
}

let lightbox = null; // { slike, i, naslov }
function otvoriLightbox(slike, i, naslov) {
  lightbox = { slike, i, naslov };
  prikaziModal(`<div class="lightbox" role="dialog" aria-modal="true" aria-label="Fotografije: ${esc(naslov)}">
    <img id="lbImg" alt="">
    <div class="lb-bar">
      ${slike.length > 1 ? `<button type="button" class="btn" data-lb="-1" aria-label="Prethodna fotografija">${ikona("left")}</button>
      <span id="lbBroj" class="lb-count" aria-live="polite"></span>
      <button type="button" class="btn" data-lb="1" aria-label="Sledeća fotografija">${ikona("right")}</button>` : `<span id="lbBroj" hidden></span>`}
      <button type="button" class="btn" data-close aria-label="Zatvori">${ikona("close")}</button>
    </div></div>`, "modal-lightbox");
  pomeriLightbox(0);
}
function pomeriLightbox(korak) {
  if (!lightbox) return;
  const n = lightbox.slike.length;
  lightbox.i = (lightbox.i + korak + n) % n;
  const img = document.getElementById("lbImg");
  if (!img) return;
  img.src = lightbox.slike[lightbox.i];
  img.alt = `${lightbox.naslov}, fotografija ${lightbox.i + 1}`;
  document.getElementById("lbBroj").textContent = `${lightbox.i + 1} / ${n}`;
}

document.addEventListener("click", (e) => {
  const del = e.target.closest("[data-photo-del]");
  if (del) { SLIKE_FORMA.splice(+del.dataset.photoDel, 1); crtajSlikeForme(); return; }
  const first = e.target.closest("[data-photo-first]");
  if (first) { const [s] = SLIKE_FORMA.splice(+first.dataset.photoFirst, 1); SLIKE_FORMA.unshift(s); crtajSlikeForme(); return; }
  const th = e.target.closest("[data-thumb]");
  if (th) {
    const o = nadjiOglas(trenutna().split("?")[0].split("/")[2]);
    const i = +th.dataset.thumb;
    const img = document.getElementById("galMain");
    if (!o?.slike?.[i] || !img) return;
    img.classList.add("menja"); img.onload = () => img.classList.remove("menja"); img.src = o.slike[i];
    document.querySelector(".gal-main").dataset.lightbox = i;
    document.querySelectorAll("[data-thumb]").forEach((b) => b.classList.toggle("on", b === th));
    th.scrollIntoView({ block: "nearest", inline: "nearest" });
    const broj = document.getElementById("galBroj"); if (broj) broj.textContent = `${i + 1} / ${o.slike.length}`;
    return;
  }
  const korakGal = e.target.closest("[data-gal-korak]");
  if (korakGal) { pomeriGaleriju(+korakGal.dataset.galKorak); return; }
  const lb = e.target.closest("[data-lightbox]");
  if (lb) { const o = nadjiOglas(trenutna().split("?")[0].split("/")[2]); return o?.slike?.length ? otvoriLightbox(o.slike, +lb.dataset.lightbox, o.naslov) : undefined; }
  const korak = e.target.closest("[data-lb]");
  if (korak) pomeriLightbox(+korak.dataset.lb);
});
document.addEventListener("keydown", (e) => {
  if (!lightbox || document.getElementById("modal").hidden) return;
  if (e.key === "ArrowLeft") pomeriLightbox(-1);
  if (e.key === "ArrowRight") pomeriLightbox(1);
});

// Prevlačenje prstom preko velike fotografije menja sliku (kao listanje na tezgi)
let galDodir = null;
document.addEventListener("touchstart", (e) => { if (e.target.closest?.(".gal-main")) galDodir = e.touches[0].clientX; }, { passive: true });
document.addEventListener("touchend", (e) => {
  if (galDodir === null) return;
  const dx = e.changedTouches[0].clientX - galDodir; galDodir = null;
  if (Math.abs(dx) < 45) return;
  const sve = [...document.querySelectorAll("[data-thumb]")], i = sve.findIndex((b) => b.classList.contains("on"));
  const sledeca = sve[(i + (dx < 0 ? 1 : -1) + sve.length) % sve.length];
  sledeca?.click();
}, { passive: true });

// Sledeća/prethodna fotografija na stranici oglasa: strelice na slici, tastatura (← →) i prevlačenje dva prsta po touchpad-u
function pomeriGaleriju(korak) {
  const sve = [...document.querySelectorAll("[data-thumb]")];
  if (sve.length < 2) return false;
  const i = sve.findIndex((b) => b.classList.contains("on"));
  sve[(i + korak + sve.length) % sve.length].click();
  return true;
}
document.addEventListener("keydown", (e) => {
  if (e.key !== "ArrowLeft" && e.key !== "ArrowRight") return;
  if (!document.getElementById("galMain") || !$("#modal").hidden || e.target.closest?.("input, textarea, select, [contenteditable]")) return;
  if (pomeriGaleriju(e.key === "ArrowRight" ? 1 : -1)) e.preventDefault();
});
let galTockic = 0, galPauza = 0;
document.addEventListener("wheel", (e) => {
  if (!e.target.closest?.(".gal-main") || Math.abs(e.deltaX) <= Math.abs(e.deltaY)) return;
  e.preventDefault();
  if (Date.now() < galPauza) return;
  galTockic += e.deltaX;
  if (Math.abs(galTockic) > 60) { pomeriGaleriju(galTockic > 0 ? 1 : -1); galTockic = 0; galPauza = Date.now() + 450; }
}, { passive: false });
