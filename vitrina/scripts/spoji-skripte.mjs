#!/usr/bin/env node
// Spaja skripte sajta u jedan fajl (app.js) za objavu: jedan zahtev umesto petnaestak.
// Redosled je isti kao u index.html. config.js (menja se pri objavi) i vendor/ (dugo keširan) ostaju odvojeni.
// Ceo spojeni fajl je u strogom režimu ("use strict"), kao i većina skripti pojedinačno.
//
//   node scripts/spoji-skripte.mjs <izlazna fascikla>
import { readFile, writeFile, rm } from "node:fs/promises";
import path from "node:path";

const izlaz = process.argv[2];
if (!izlaz) { console.error("Upotreba: node scripts/spoji-skripte.mjs <fascikla>"); process.exit(1); }
const strana = path.join(izlaz, "index.html");
let html = await readFile(strana, "utf8");

const OSTAJU = new Set(["config.js"]);
const oznake = [...html.matchAll(/^\s*<script src="([a-z0-9-]+\.js)\?v=([0-9a-z]+)"><\/script>\n/gm)];
const spajaju = oznake.filter((m) => !OSTAJU.has(m[1]));
if (!spajaju.length || spajaju.at(-1)[1] !== "app.js") { console.error("Nisu nađene skripte u index.html"); process.exit(1); }

let kod = '"use strict";\n';
for (const [, ime] of spajaju) {
  const tekst = (await readFile(path.join(izlaz, ime), "utf8")).replace(/^\s*"use strict";\s*$/m, "");
  kod += `\n/* ===== ${ime} ===== */\n${tekst}\n;\n`;
}
const verzija = spajaju.at(-1)[2];
for (const [oznaka, ime] of spajaju) {
  html = html.replace(oznaka, ime === "app.js" ? `  <script src="app.js?v=${verzija}"></script>\n` : "");
  if (ime !== "app.js") await rm(path.join(izlaz, ime));
}
await writeFile(path.join(izlaz, "app.js"), kod);
await writeFile(strana, html);
console.log(`app.js: ${spajaju.length} skripti spojeno, ${Math.round(kod.length / 1024)} KB`);
