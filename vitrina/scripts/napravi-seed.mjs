#!/usr/bin/env node
// Pravi supabase/seed.sql iz demo podataka (data.js, cene-data.js, prodavnice.json, cene-istorija.json),
// da lokalna baza ima isti sadržaj kao demo verzija.
//
//   node scripts/napravi-seed.mjs
//
// Lozinka demo naloga je samo za lokalno testiranje (vidi README).
import { readFile, writeFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import path from "node:path";
import vm from "node:vm";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const procitaj = (f) => readFile(path.join(ROOT, f), "utf8");

const ctx = {};
vm.runInNewContext(`${await procitaj("data.js")}
${await procitaj("cene-data.js")}
Object.assign(globalThis.__izlaz, { PRODATO_DEMO, KATEGORIJE, PRODAVCI, OGLASI_DEMO, SAD, PROFILI, TRAZENO_DEMO, DOGADJAJI, PRODAVNICE, PROIZVODI });`, { __izlaz: ctx, Date, Object, Math, JSON });
const istorija = JSON.parse(await procitaj("cene-istorija.json").catch(() => "{}"));

const q = (v) => (v === null || v === undefined ? "null" : typeof v === "number" ? String(v) : typeof v === "boolean" ? String(v) : `'${String(v).replace(/'/g, "''")}'`);
const uid = (ime) => `md5('vitrina:' || ${q(ime)})::uuid`;
const arr = (a) => (a.length ? `array[${a.map(q).join(",")}]` : "'{}'::text[]");
const sql = [];
const L = (s) => sql.push(s);

L(`-- GENERISANO: node scripts/napravi-seed.mjs — ne menjati ručno.
-- Lokalni demo podaci. Svi nalozi osim demo_kupac nemaju lozinku i ne mogu da se prijave.
set session_replication_role = default;`);

/* ---------- korisnici ---------- */
const imena = new Set(Object.keys(ctx.PRODAVCI));
ctx.OGLASI_DEMO.forEach((o) => o.licitacija?.ponude.forEach((p) => imena.add(p.ko)));
Object.values(ctx.PROFILI).forEach((p) => p.recenzije.forEach((r) => imena.add(r.ko)));
ctx.TRAZENO_DEMO.forEach((t) => imena.add(t.ko));
const DEMO = { ime: "demo_kupac", email: "demo@vitrina.test", lozinka: "vitrina-demo-2026", grad: "Beograd" };
const ADMIN = { ime: "admin_vitrina", email: "admin@vitrina.test", lozinka: "vitrina-admin-2026", grad: "Beograd" };

const korisnik = (ime, email, lozinkaSql, grad) => `insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at, confirmation_token, recovery_token, email_change_token_new, email_change)
values ('00000000-0000-0000-0000-000000000000', ${uid(ime)}, 'authenticated', 'authenticated', ${q(email)}, ${lozinkaSql}, now(),
  '{"provider":"email","providers":["email"]}', jsonb_build_object('username', ${q(ime)}, 'city', ${q(grad)}), now(), now(), '', '', '', '');
insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
values (${uid(ime)}, ${uid(ime)}, ${uid(ime)}::text, jsonb_build_object('sub', ${uid(ime)}::text, 'email', ${q(email)}, 'email_verified', true), 'email', now(), now(), now());`;

for (const ime of imena) {
  const grad = ctx.PRODAVCI[ime]?.grad ?? ctx.TRAZENO_DEMO.find((t) => t.ko === ime)?.grad ?? null;
  L(korisnik(ime, `${ime}@vitrina.test`, "''", grad));
}
L(korisnik(DEMO.ime, DEMO.email, `extensions.crypt(${q(DEMO.lozinka)}, extensions.gen_salt('bf'))`, DEMO.grad));
L(korisnik(ADMIN.ime, ADMIN.email, `extensions.crypt(${q(ADMIN.lozinka)}, extensions.gen_salt('bf'))`, ADMIN.grad));
L(`update public.profiles set role = 'admin' where id = ${uid(ADMIN.ime)};`);
L(`update public.profiles set role = 'moderator' where id = ${uid("ana_kocke")};`);

for (const [ime, p] of Object.entries(ctx.PRODAVCI)) {
  const pr = ctx.PROFILI[ime] || {};
  L(`update public.profiles set verified = ${q(p.proveren)}, bio = ${q(pr.opis ?? null)}, imported_sales = ${q(p.prodato || 0)}, bundle_min = ${q(p.paketPopust?.od ?? null)}, bundle_pct = ${q(p.paketPopust?.pct ?? null)}${pr.clanOd ? `, created_at = ${q(pr.clanOd + "-01")}::timestamptz` : ""} where id = ${uid(ime)};`);
}

/* ---------- oglasi i ponude ---------- */
for (const o of ctx.OGLASI_DEMO) {
  const p = ctx.PRODAVCI[o.prodavac];
  const lic = o.licitacija;
  const kraj = lic ? `now() + interval '${Math.round((lic.kraj - ctx.SAD) / 1000)} seconds'` : "null";
  L(`insert into public.listings (id, seller_id, title, category, condition, price, old_price, city, description, trade, bundle, featured, gtin, is_auction, ends_at, created_at, items, shipping, grade)
overriding system value values (${o.id}, ${uid(o.prodavac)}, ${q(o.naslov)}, ${q(o.kat)}, ${q(o.stanje)}, ${lic ? lic.start : o.cena}, ${q(o.staraCena ?? null)}, ${q(o.grad || p.grad)}, ${q(o.opis || "")}, ${!!o.razmena}, ${!!o.paket}, ${!!o.istaknuto}, ${q(o.gtin ?? null)}, ${!!lic}, ${kraj}, now() - interval '${o.dana ?? 0} days', ${q(JSON.stringify(o.stavke || []))}::jsonb, ${arr(o.dostava || [])}, ${q(o.ocenaStanja ?? null)});`);
  lic?.ponude.forEach((b, i) => L(`insert into public.bids (listing_id, bidder_id, amount, created_at) values (${o.id}, ${uid(b.ko)}, ${b.iznos}, now() - interval '${(lic.ponude.length - i) * 3} hours');`));
}
L(`select setval(pg_get_serial_sequence('public.listings', 'id'), (select max(id) from public.listings));`);

/* ---------- ranije prodato (za istoriju prodaja) ---------- */
ctx.PRODATO_DEMO.forEach((x, i) => {
  const ko = Object.keys(ctx.PRODAVCI)[i % Object.keys(ctx.PRODAVCI).length];
  L(`insert into public.listings (seller_id, title, category, condition, price, city, status, final_price, ended_at, created_at) values (${uid(ko)}, ${q(x.naslov)}, ${q(x.kat)}, ${q(x.stanje)}, ${x.cena}, ${q(ctx.PRODAVCI[ko].grad)}, 'sold', ${x.cena}, now() - interval '${x.dana} days', now() - interval '${x.dana + 5} days');`);
});

/* ---------- recenzije i police ---------- */
for (const [ime, pr] of Object.entries(ctx.PROFILI)) {
  pr.recenzije.forEach((r) => L(`insert into public.reviews (seller_id, reviewer_id, rating, body, created_at) values (${uid(ime)}, ${uid(r.ko)}, ${r.ocena}, ${q(r.tekst)}, now() - interval '${r.dana} days');`));
  pr.polica.forEach((s) => L(`insert into public.collection_items (user_id, name, category, condition, public) values (${uid(ime)}, ${q(s.naziv)}, ${q(s.kat)}, ${q(s.stanje)}, true);`));
}

/* ---------- šta drugi traže ---------- */
for (const t of ctx.TRAZENO_DEMO) {
  L(`insert into public.saved_searches (user_id, term, category, max_price, public, created_at) values (${uid(t.ko)}, ${q(t.pojam)}, ${q(t.kat)}, ${t.maxCena}, true, now() - interval '${t.dana} days');`);
}

/* ---------- događaji ---------- */
for (const d of ctx.DOGADJAJI) {
  L(`insert into public.events (id, title, kind, city, venue, starts_at, ends_at, description, base_going) values (${q(d.id)}, ${q(d.naziv)}, ${q(d.tip)}, ${q(d.grad)}, ${q(d.mesto)}, ${q(d.pocetak.replace("T", " ") + " Europe/Belgrade")}::timestamptz, ${q(d.kraj.replace("T", " ") + " Europe/Belgrade")}::timestamptz, ${q(d.opis)}, ${d.ide});`);
}

/* ---------- prodavnice i cene ---------- */
for (const s of Object.values(ctx.PRODAVNICE)) {
  L(`insert into public.shops (id, name, city, site, shipping, free_from) values (${q(s.id)}, ${q(s.naziv)}, ${q(s.grad)}, ${q(s.sajt)}, ${s.dostava || 0}, ${q(s.besplatnaOd ?? null)});`);
}
for (const p of ctx.PROIZVODI) {
  L(`insert into public.products (id, name, category, brand, gtin) values (${q(p.id)}, ${q(p.naziv)}, ${q(p.kat)}, ${q(p.brend)}, ${q(p.gtin)});`);
  p.ponude.forEach((o) => L(`insert into public.offers (product_id, shop_id, title, price, old_price, availability, link) values (${q(p.id)}, ${q(o.prodavnica)}, ${q(o.naslov)}, ${o.cena}, ${q(o.staraCena ?? null)}, ${q(o.dostupnost)}, ${q(o.link)});`));
  const t = istorija[p.id] || [];
  if (t.length) L(`insert into public.price_history (product_id, day, min_price) values ${t.map(([d, c]) => `(${q(p.id)}, ${q(d)}, ${c})`).join(", ")};`);
}

/* ---------- moderacija ---------- */
const RECI = [
  ["western union", "blokiraj", "Prevara: plaćanje van sigurnih kanala"], ["moneygram", "blokiraj", "Prevara: plaćanje van sigurnih kanala"],
  ["whatsapp", "oznaci", "Odvlačenje razgovora van sajta"], ["telegram", "oznaci", "Odvlačenje razgovora van sajta"],
  ["replika", "oznaci", "Moguć lažan predmet"], ["fake", "oznaci", "Moguć lažan predmet"], ["uplata unapred", "oznaci", "Rizično plaćanje"],
];
RECI.forEach(([t, a, n]) => L(`insert into public.moderation_terms (term, action, note) values (${q(t)}, ${q(a)}, ${q(n)});`));
[["pika99", "lazni_predmet", "Ivice izgledaju kao kod kopije, na slici se vidi drugačiji font."], ["gamerbg", "lazni_predmet", "Ista slika kao na jednom stranom sajtu."]]
  .forEach(([ko, r, d]) => L(`insert into public.reports (reporter_id, listing_id, reason, details) values (${uid(ko)}, 19, ${q(r)}, ${q(d)});`));
L(`insert into public.reports (reporter_id, reported_user_id, reason, details) values (${uid("jeca")}, ${uid("vinilmanija")}, 'uvredljivo', 'Neprijatan odgovor u porukama posle pitanja o stanju ploče.');`);

// Ponude iz demo podataka su napravile obaveštenja; ona nisu stvarna, pa se brišu
L(`delete from public.notifications;`);

/* ---------- lokalno slanje obaveštenja (vrednosti važe samo za lokalni razvoj) ---------- */
L(`select vault.create_secret('http://supabase_kong_vitrina:8000/functions/v1', 'vitrina_funkcije_url');`);
L(`select vault.create_secret('lokalna-cron-tajna-samo-za-razvoj', 'vitrina_cron_tajna');`);

await writeFile(path.join(ROOT, "supabase", "seed.sql"), sql.join("\n") + "\n");
console.log(`seed.sql: ${imena.size + 2} korisnika, ${ctx.OGLASI_DEMO.length} oglasa, ${ctx.PROIZVODI.length} proizvoda`);
