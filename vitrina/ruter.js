// Prave adrese (/oglas/5) umesto hash adresa (/#/oglas/5), preko History API-ja.
// Server (.htaccess) svaku nepostojeću adresu vraća na index.html, a ovde se bira strana.
"use strict";

// Stari linkovi sa #/ (iz e-mailova, sačuvani) prelaze na novu adresu bez ponovnog učitavanja
if (location.hash.startsWith("#/")) history.replaceState(null, "", location.hash.slice(1) || "/");

// Trenutna strana kao putanja sa upitom, npr. "/oglasi?kat=lego"
const trenutna = () => location.pathname + location.search;

function idiNa(adresa, { zameni = false } = {}) {
  let a = String(adresa);
  if (a.startsWith("#/")) a = a.slice(1);
  if (a === trenutna()) return posleNavigacije(false);
  history[zameni ? "replaceState" : "pushState"](null, "", a);
  posleNavigacije(true);
}

function posleNavigacije(naVrh) {
  ruta();
  if (naVrh) window.scrollTo(0, 0);
  document.getElementById("app").focus({ preventScroll: true });
}

window.addEventListener("popstate", () => posleNavigacije(false));

// Linkovi unutar sajta se otvaraju bez ponovnog učitavanja strane
document.addEventListener("click", (e) => {
  if (e.defaultPrevented || e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
  const a = e.target.closest("a[href]");
  if (!a || a.target || a.hasAttribute("download") || a.matches("[data-scroll], .skip")) return;
  const href = a.getAttribute("href");
  if (href.startsWith("#/")) { e.preventDefault(); return idiNa(href); }
  const url = new URL(a.href, location.href);
  if (url.origin !== location.origin) return;
  // Pravi fajlovi i fascikle sa sopstvenim stranama (portfolio) idu mimo rutera
  if (/\.[a-z0-9]+$/i.test(url.pathname) || /^\/(andrijana-portfolio|portfolio(\/|$))/.test(url.pathname)) return;
  e.preventDefault();
  idiNa(url.pathname + url.search);
});
