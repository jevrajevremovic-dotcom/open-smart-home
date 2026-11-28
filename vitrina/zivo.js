// Animacije koje oživljavaju sajt: ulazak strane, pojavljivanje kartica pri skrolovanju,
// brojači koji odbrojavaju, „pop“ srca na listi želja. Sve se gasi ako je u sistemu uključeno
// „smanji pokrete“ (prefers-reduced-motion); CSS za to je u styles.css.
"use strict";

const ZIVO = !matchMedia("(prefers-reduced-motion: reduce)").matches && "IntersectionObserver" in window;
// Elementi koji se pojavljuju kad dođu u vidno polje
const ZIVO_SEL = ".card, .cat, .step, .seller-card, .series-card, .city-card, .cat-entry, .bedz-karta, .feed-item, .ev-card, .section-head, .banner, .panel.shop-compare";

let zivoPut = null;
const zivoPosmatrac = ZIVO ? new IntersectionObserver((unosi) => {
  for (const u of unosi) {
    if (!u.isIntersecting) continue;
    u.target.classList.add("vidljiv");
    zivoPosmatrac.unobserve(u.target);
  }
}, { rootMargin: "0px 0px -6% 0px", threshold: 0.08 }) : null;

// Zove se posle svakog crtanja strane (ruta); animira samo kada se promeni adresa,
// a ne kada se ista strana ponovo nacrta zbog novih podataka
function oziviStranu() {
  if (!ZIVO) return;
  const put = location.pathname + location.search;
  const nova = put !== zivoPut;
  zivoPut = put;
  const app = document.getElementById("app");
  // Ista strana ponovo nacrtana (npr. stigli podaci sa servera): bez ponavljanja ulaznih animacija
  app.classList.toggle("tiho", !nova);
  if (!nova) return;
  app.classList.remove("ulaz"); void app.offsetWidth; app.classList.add("ulaz");
  const visina = innerHeight;
  // Stepenasto pojavljivanje: elementi u istom redu kreću jedan za drugim
  let red = -1, poz = 0, poslednjiVrh = null;
  for (const el of app.querySelectorAll(ZIVO_SEL)) {
    const r = el.getBoundingClientRect();
    if (r.top < visina * 0.92 && r.bottom > 0) { el.classList.add("vidljiv"); continue; }   // već na ekranu: odmah vidljiv (bez treptanja)
    if (poslednjiVrh === null || Math.abs(r.top - poslednjiVrh) > 4) { red++; poz = 0; poslednjiVrh = r.top; } else poz++;
    el.style.setProperty("--kasni", `${Math.min(poz, 6) * 60}ms`);
    el.classList.add("pojavi");
    zivoPosmatrac.observe(el);
  }
  odbrojBrojeve(app);
}

// Brojevi (statistika na naslovnoj i profilu) odbrojavaju od nule
function odbrojBrojeve(koren) {
  for (const el of koren.querySelectorAll(".trust .num, .profile-stats .num")) {
    const cilj = parseFloat(el.textContent.replace(",", "."));
    if (!isFinite(cilj) || cilj <= 0 || el.dataset.odbrojano) continue;
    el.dataset.odbrojano = "1";
    const decimale = /\./.test(el.textContent) ? 1 : 0, tekst = el.textContent, pocetak = performance.now(), trajanje = 900;
    const korak = (t) => {
      const k = Math.min(1, (t - pocetak) / trajanje), v = cilj * (1 - Math.pow(1 - k, 3));
      el.textContent = k < 1 ? v.toFixed(decimale) : tekst;
      if (k < 1) requestAnimationFrame(korak);
    };
    requestAnimationFrame(korak);
  }
}

// Srce na listi želja „poskoči“ kad se klikne
document.addEventListener("click", (e) => {
  if (!ZIVO) return;
  const s = e.target.closest("[data-wish], .heart");
  if (!s) return;
  setTimeout(() => {
    const novo = document.querySelector(`[data-wish="${s.dataset.wish}"]`) || s;
    novo.classList.remove("skok"); void novo.offsetWidth; novo.classList.add("skok");
  }, 0);
});

// Zaštita: pri brzom skrolovanju (ili skoku na sidro) posmatrač može da preskoči element;
// sve što je iznad donje ivice ekrana se odmah prikazuje, da sadržaj nikad ne ostane nevidljiv
let zivoCeka = false;
addEventListener("scroll", () => {
  if (!ZIVO || zivoCeka) return;
  zivoCeka = true;
  setTimeout(() => {
    zivoCeka = false;
    for (const el of document.querySelectorAll(".pojavi:not(.vidljiv)")) {
      if (el.getBoundingClientRect().top < innerHeight) { el.classList.add("vidljiv"); zivoPosmatrac.unobserve(el); }
    }
  }, 60);
}, { passive: true });
