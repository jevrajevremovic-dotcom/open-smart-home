#!/usr/bin/env node
// Pravi robots.txt i seo/podaci.json (kategorije i gradovi za index.php i sitemap.php).
// Sama mapa sajta (sitemap.xml) se pravi na serveru iz baze, uvek sveža (sitemap.php).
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
Object.assign(globalThis.__izlaz, { KATEGORIJE, GRADOVI, KATALOG, PODKATEGORIJE, IZDAVACI });`, { __izlaz: ctx, Date, Object, Math, JSON });

const bezKvacica = (s) => s.toLowerCase().replace(/đ/g, "dj").normalize("NFD").replace(/[̀-ͯ]/g, "");
const slug = (g) => bezKvacica(g).replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
const baza = `https://${domen.replace(/^https?:\/\//, "").replace(/\/$/, "")}`;
// Podaci za serverski SEO (seo/podaci.json): kategorije i gradovi; mapu sajta pravi sitemap.php iz baze
await writeFile(path.join(izlaz, "seo", "podaci.json"), JSON.stringify({
  kategorije: ctx.KATEGORIJE.map((k) => ({ id: k.id, naziv: k.naziv, vrste: (ctx.PODKATEGORIJE[k.id] || []).map((p) => ({ id: p.id, naziv: p.naziv, opis: p.opis || "" })),
    izdavaci: (ctx.IZDAVACI[k.id] || []).map((p) => ({ id: p.id, naziv: p.naziv })) })),
  gradovi: Object.fromEntries(ctx.GRADOVI.map((g) => [slug(g), g])),
}));
await writeFile(path.join(izlaz, "robots.txt"), `User-agent: *
Disallow: /poruke
Disallow: /prijava
Disallow: /nalog
Disallow: /admin
Disallow: /obavestenja
Disallow: /nova-lozinka
Disallow: /seo/
Sitemap: ${baza}/sitemap.xml
`);
console.log(`seo/podaci.json: ${ctx.KATEGORIJE.length} kategorija, ${ctx.GRADOVI.length} gradova`);
