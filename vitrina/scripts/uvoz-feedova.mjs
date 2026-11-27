#!/usr/bin/env node
// Uvoz proizvoda iz feedova prodavnica (Google Shopping RSS/Atom format) u cene-data.js.
//
//   node scripts/uvoz-feedova.mjs                  # čita prodavnice.json, piše cene-data.js
//   node scripts/uvoz-feedova.mjs --demo-istorija  # i izmisli 90 dana istorije gde je nema (samo za demo)
//   SUPABASE_URL=… SUPABASE_SERVICE_ROLE_KEY=… node scripts/uvoz-feedova.mjs --supabase
//                                                  # upiše prodavnice, proizvode, ponude i današnju cenu u bazu
//
// Feed može biti lokalni fajl ili URL. Isti proizvod iz više prodavnica spaja se
// po GTIN/EAN bar-kodu, a ako ga nema, po sličnosti naziva unutar iste kategorije.
import { readFile, writeFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import path from "node:path";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const upozorenja = [];

/* ---------- čitanje feeda ---------- */
async function ucitaj(izvor) {
  if (/^https?:\/\//.test(izvor)) {
    const res = await fetch(izvor, { signal: AbortSignal.timeout(30_000), headers: { "User-Agent": "GeekSrbijaFeedBot/1.0" } });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    return res.text();
  }
  return readFile(path.resolve(ROOT, izvor), "utf8");
}

const ENT = { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'" };
const dekodiraj = (s) => s
  .replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, "$1")
  .replace(/&(#x?[0-9a-f]+|\w+);/gi, (m, e) => e[0] === "#"
    ? String.fromCodePoint(parseInt(e[1].toLowerCase() === "x" ? e.slice(2) : e.slice(1), e[1].toLowerCase() === "x" ? 16 : 10))
    : ENT[e] ?? m)
  .trim();

function parsiraj(xml) {
  const stavke = [...xml.matchAll(/<(item|entry)\b[^>]*>([\s\S]*?)<\/\1>/g)].map((m) => m[2]);
  return stavke.map((telo) => {
    const polje = (ime) => {
      const m = telo.match(new RegExp(`<(?:g:)?${ime}\\b[^>]*>([\\s\\S]*?)</(?:g:)?${ime}>`));
      return m ? dekodiraj(m[1]) : "";
    };
    return {
      id: polje("id"), naslov: polje("title"), link: polje("link"), cena: polje("price"),
      akcija: polje("sale_price"), dostupnost: polje("availability"), tip: polje("product_type"),
      brend: polje("brand"), gtin: polje("gtin") || polje("ean"), stanje: polje("condition"),
    };
  });
}

/* ---------- normalizacija ---------- */
function cena(tekst) {
  if (!tekst) return null;
  if (/eur|€|usd|\$/i.test(tekst)) return null; // za sada samo dinari
  let s = tekst.replace(/[^\d.,]/g, "");
  const zadnjaTacka = s.lastIndexOf("."), zadnjiZarez = s.lastIndexOf(",");
  const dec = Math.max(zadnjaTacka, zadnjiZarez);
  // Separator je decimalni samo ako iza njega stoje tačno 1–2 cifre
  if (dec >= 0 && s.length - dec - 1 <= 2) s = s.slice(0, dec).replace(/[.,]/g, "") + "." + s.slice(dec + 1);
  else s = s.replace(/[.,]/g, "");
  const n = Math.round(parseFloat(s));
  return Number.isFinite(n) && n > 0 ? n : null;
}

const DOSTUPNOST = { in_stock: "na_stanju", "in stock": "na_stanju", out_of_stock: "nema", "out of stock": "nema", preorder: "prednarudzba", backorder: "prednarudzba" };

const bezKvacica = (s) => s.toLowerCase().replace(/đ/g, "dj").normalize("NFD").replace(/[̀-ͯ]/g, "");

const KATEGORIJE = [ // redosled je bitan
  ["lego", /\blego\b/],
  ["stripovi", /strip|zagor|dylan dog|alan ford|tex willer/],
  ["kartice", /kart|tcg|pokemon|\bmtg\b|magic|booster|yu-?gi-?oh/],
  ["figure", /figur|funko|hot toys|minijatur|warhammer|statue/],
  ["retro", /retro|gaming|kontroler|konzol|nintendo|sega/],
  ["vinil", /vinil|vinyl|\blp\b|gramofon/],
  ["numizmatika", /novcic|marke|numizmat|kovanic/],
  ["drustvene", /drustven|board ?game|igre/],
];
const kategorija = (p) => {
  const t = bezKvacica(`${p.tip} ${p.naslov} ${p.brend}`);
  return (KATEGORIJE.find(([, re]) => re.test(t)) || ["drustvene"])[0];
};

const STOP = new Set(["the", "i", "a", "and", "of", "za", "sa", "drustvena", "igra", "figura", "eng", "srb", "izdanje", "srpsko", "bezicni", "set", "kutija", "tm", "r"]);
const tokeni = (s) => new Set(bezKvacica(s).replace(/[®™©]/g, " ").replace(/[^a-z0-9]+/g, " ").split(" ").filter((t) => t && !STOP.has(t)));
const brojevi = (set) => [...set].filter((t) => /^\d+$/.test(t)).sort().join(",");

function slicni(a, b) {
  const A = tokeni(a), B = tokeni(b);
  if (brojevi(A) !== brojevi(B)) return false; // "knjiga 1" ≠ "knjiga 2", "75192" ≠ "75313"
  const zajedno = [...A].filter((t) => B.has(t)).length;
  return Math.min(A.size, B.size) >= 2 && zajedno / Math.min(A.size, B.size) >= 0.9;
}

const ZADRZI_VELIKA = new Set(["LEGO", "MTG", "TCG", "UCS", "ENG", "SRB", "POP", "ETB"]);
const ulepsaj = (s) => s.replace(/[®™©]/g, "").replace(/\s+/g, " ").trim()
  .replace(/\b[A-ZČĆŽŠĐ]{4,}\b/g, (w) => (ZADRZI_VELIKA.has(w) ? w : w[0] + w.slice(1).toLowerCase()));

const slug = (s) => bezKvacica(s).replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "").slice(0, 60);

/* ---------- glavni tok ---------- */
const prodavnice = JSON.parse(await readFile(path.join(ROOT, "prodavnice.json"), "utf8"));
const grupe = []; // { gtin, kat, brend, ponude: [] }

for (const pr of prodavnice) {
  let stavke;
  try { stavke = parsiraj(await ucitaj(pr.feed)); }
  catch (e) { upozorenja.push(`${pr.naziv}: feed nije učitan (${e.message})`); continue; }

  let ok = 0;
  for (const s of stavke) {
    if (s.stanje && s.stanje !== "new") continue; // polovno ide u oglase, ne u poređenje cena
    const c = cena(s.akcija) ?? cena(s.cena);
    if (!s.naslov || !c || !s.link) { upozorenja.push(`${pr.naziv}: preskočen „${s.naslov || s.id}” (nema naslov, cenu u RSD ili link)`); continue; }
    const ponuda = {
      prodavnica: pr.id, naslov: s.naslov, cena: c, staraCena: s.akcija ? cena(s.cena) : null,
      dostupnost: DOSTUPNOST[s.dostupnost.toLowerCase()] || "na_stanju", link: s.link,
    };
    const kat = kategorija(s);
    const gtin = s.gtin.replace(/\D/g, "") || null;

    let g = gtin && grupe.find((x) => x.gtin === gtin);
    if (!g) g = grupe.find((x) => x.kat === kat && x.ponude.some((p) => slicni(p.naslov, s.naslov)) && (!gtin || !x.gtin));
    if (!g) { g = { gtin, kat, brend: s.brend, ponude: [] }; grupe.push(g); }
    if (gtin && !g.gtin) g.gtin = gtin;
    // Ista prodavnica dva puta u istoj grupi: zadrži jeftiniju ponudu
    const dupla = g.ponude.findIndex((p) => p.prodavnica === pr.id);
    if (dupla >= 0) { if (g.ponude[dupla].cena > c) g.ponude[dupla] = ponuda; }
    else g.ponude.push(ponuda);
    ok++;
  }
  console.log(`✓ ${pr.naziv}: ${ok}/${stavke.length} proizvoda`);
}

const proizvodi = grupe.map((g) => {
  // Naziv: najkraći naslov iz prodavnice koja ima GTIN (te su obično najurednije), inače najkraći
  const kandidati = g.ponude.map((p) => ulepsaj(p.naslov)).sort((a, b) => a.length - b.length);
  const naziv = kandidati.find((t) => tokeni(t).size >= 2) || kandidati[0];
  return {
    id: g.gtin || slug(naziv), naziv, kat: g.kat, brend: g.brend || null, gtin: g.gtin,
    ponude: g.ponude.sort((a, b) => a.cena - b.cena),
  };
}).sort((a, b) => b.ponude.length - a.ponude.length || a.naziv.localeCompare(b.naziv, "sr"));

/* ---------- istorija najniže cene ---------- */
// Svako pokretanje dopisuje današnju najnižu cenu (na stanju) u cene-istorija.json.
const ISTORIJA_FAJL = path.join(ROOT, "cene-istorija.json");
let istorija = {};
try { istorija = JSON.parse(await readFile(ISTORIJA_FAJL, "utf8")); } catch { /* prvo pokretanje */ }
const danas = new Date().toISOString().slice(0, 10);
const najniza = (p) => Math.min(...(p.ponude.some((o) => o.dostupnost !== "nema") ? p.ponude.filter((o) => o.dostupnost !== "nema") : p.ponude).map((o) => o.cena));

function izmisljenaIstorija(p, dana = 90) {
  // Deterministički „slučajan hod“ koji se završava na današnjoj ceni (seme = id proizvoda)
  let seme = [...p.id].reduce((h, c) => (h * 31 + c.charCodeAt(0)) >>> 0, 7);
  const rnd = () => ((seme = (seme * 1664525 + 1013904223) >>> 0) / 2 ** 32);
  const sada = najniza(p), tacke = [];
  // Prodavnice menjaju cenu skokovito: cena stoji, pa povremeno akcija ili poskupljenje
  let c = sada * (1.02 + rnd() * 0.1);
  for (let i = dana; i >= 1; i--) {
    if (rnd() < 0.08) c = sada * (0.88 + rnd() * 0.22);
    if (i <= 6 && rnd() < 0.3) c = sada;
    const d = new Date(Date.now() - i * 864e5).toISOString().slice(0, 10);
    tacke.push([d, Math.round(c / 10) * 10]);
  }
  return tacke;
}
const demo = process.argv.includes("--demo-istorija");
for (const p of proizvodi) {
  let t = istorija[p.id] || (demo ? izmisljenaIstorija(p) : []);
  t = t.filter(([d]) => d !== danas);
  t.push([danas, najniza(p)]);
  istorija[p.id] = t.slice(-365);
}
await writeFile(ISTORIJA_FAJL, JSON.stringify(istorija));

const javnePr = Object.fromEntries(prodavnice.map(({ feed, ...p }) => [p.id, p]));
const js = `// GENERISANO: node scripts/uvoz-feedova.mjs — ne menjati ručno. (var: api.js ih puni iz baze)
var PRODAVNICE = ${JSON.stringify(javnePr, null, 2)};
var PROIZVODI = ${JSON.stringify(proizvodi, null, 2)};
var CENE_AZURIRANO = ${JSON.stringify(new Date().toISOString())};
var CENE_ISTORIJA = ${JSON.stringify(Object.fromEntries(proizvodi.map((p) => [p.id, istorija[p.id].slice(-90)])))};
`;
await writeFile(path.join(ROOT, "cene-data.js"), js);

const spojeno = proizvodi.filter((p) => p.ponude.length > 1).length;
console.log(`\n${proizvodi.length} proizvoda (${spojeno} u više prodavnica) → cene-data.js`);
if (upozorenja.length) console.log("\nUpozorenja:\n  " + upozorenja.join("\n  "));

/* ---------- upis u Supabase ---------- */
if (process.argv.includes("--supabase")) {
  const URL_ = process.env.SUPABASE_URL, KLJUC = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!URL_ || !KLJUC) { console.error("Postavi SUPABASE_URL i SUPABASE_SERVICE_ROLE_KEY."); process.exit(1); }
  const rest = async (metod, tabela, telo, upit = "", prefer = "resolution=merge-duplicates") => {
    const res = await fetch(`${URL_}/rest/v1/${tabela}${upit}`, {
      method: metod,
      headers: { apikey: KLJUC, Authorization: `Bearer ${KLJUC}`, "Content-Type": "application/json", Prefer: prefer },
      body: telo ? JSON.stringify(telo) : undefined,
    });
    if (!res.ok) throw new Error(`${metod} ${tabela}: ${res.status} ${await res.text()}`);
  };
  await rest("POST", "shops", prodavnice.map((p) => ({ id: p.id, name: p.naziv, city: p.grad, site: p.sajt, shipping: p.dostava || 0, free_from: p.besplatnaOd ?? null })));
  await rest("POST", "products", proizvodi.map((p) => ({ id: p.id, name: p.naziv, category: p.kat, brand: p.brend, gtin: p.gtin, updated_at: new Date().toISOString() })));
  // Ponude se svaki put zamenjuju: ono čega više nema u feedu nestaje iz poređenja
  const ucitane = [...new Set(proizvodi.flatMap((p) => p.ponude.map((o) => o.prodavnica)))];
  for (const id of ucitane) await rest("DELETE", "offers", null, `?shop_id=eq.${encodeURIComponent(id)}`, "return=minimal");
  await rest("POST", "offers", proizvodi.flatMap((p) => p.ponude.map((o) => ({
    product_id: p.id, shop_id: o.prodavnica, title: o.naslov, price: o.cena, old_price: o.staraCena ?? null,
    availability: o.dostupnost, link: o.link, updated_at: new Date().toISOString(),
  }))));
  await rest("POST", "price_history", proizvodi.map((p) => ({ product_id: p.id, day: danas, min_price: najniza(p) })));
  console.log(`✓ Supabase: ${prodavnice.length} prodavnice, ${proizvodi.length} proizvoda, ponude i cena za ${danas}`);
}
