#!/usr/bin/env node
// Pravi sitemap.xml i robots.txt za pretraživače: naslovna, kategorije, katalog i strane gradova.
// Oglasi se ne nabrajaju (brzo se menjaju); Google ih nalazi preko ovih strana.
//
//   node scripts/napravi-sitemap.mjs <izlazna fascikla> <domen, npr. www.geeksrbija.in.rs>
import { readFile, writeFile } from "node:fs/promises";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import path from "node:path";
import vm from "node:vm";

const [izlaz, domen] = process.argv.slice(2);
if (!izlaz || !domen) { console.error("Upotreba: node scripts/napravi-sitemap.mjs <fascikla> <domen>"); process.exit(1); }
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const ctx = {};
vm.runInNewContext(`${await readFile(path.join(ROOT, "data.js"), "utf8")}\n${await readFile(path.join(ROOT, "katalog-data.js"), "utf8")}
Object.assign(globalThis.__izlaz, { KATEGORIJE, GRADOVI, KATALOG });`, { __izlaz: ctx, Date, Object, Math, JSON });

const bezKvacica = (s) => s.toLowerCase().replace(/đ/g, "dj").normalize("NFD").replace(/[̀-ͯ]/g, "");
const slug = (g) => bezKvacica(g).replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
const baza = `https://${domen.replace(/^https?:\/\//, "").replace(/\/$/, "")}`;
const adrese = [
  "/", "/oglasi", "/oglasi?tip=licitacija", "/katalog", "/gradovi", "/serije", "/dogadjaji", "/trazim", "/vodic-stanja", "/uslovi", "/privatnost", "/proveren-prodavac",
  ...ctx.KATEGORIJE.map((k) => `/oglasi?kat=${k.id}`),
  ...ctx.KATALOG.map((k) => `/katalog/${k.id}`),
  ...(() => { try { const u = JSON.parse(readFileSync(path.join(ROOT, "katalog-uvoz.json"), "utf8")); return [...u.lego, ...u.pokemon].map((x) => `/katalog/${x[0]}`); } catch { return []; } })(),
  ...ctx.GRADOVI.map((g) => `/grad/${slug(g)}`),
];
const xml = (s) => s.replace(/&/g, "&amp;");
await writeFile(path.join(izlaz, "sitemap.xml"), `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${adrese.map((a) => `  <url><loc>${xml(baza + a)}</loc></url>`).join("\n")}
</urlset>
`);
await writeFile(path.join(izlaz, "robots.txt"), `User-agent: *
Disallow: /poruke
Disallow: /prijava
Disallow: /admin
Disallow: /obavestenja
Sitemap: ${baza}/sitemap.xml
`);
console.log(`sitemap.xml: ${adrese.length} adresa`);
