// Šalje e-mail obaveštenja. Poziva je pg_cron (public.pokreni_slanje) jednom u minutu, sa tajnim ključem.
// Sva obaveštenja jednog korisnika koja čekaju spajaju se u jedan e-mail.
// denomailer koristi Deno.connect (sistemski DNS), pa radi i u Docker mreži lokalnog Supabase-a
import { SMTPClient } from "https://deno.land/x/denomailer@1.6.0/mod.ts";
// Web Push samo preko WebCrypto (radi u Supabase Edge okruženju, bez Node modula)
import * as webpush from "jsr:@negrel/webpush@0.5.0";

const env = (k: string, def = "") => Deno.env.get(k) ?? def;
const SUPABASE_URL = env("SUPABASE_URL");
const SERVICE_KEY = env("SUPABASE_SERVICE_ROLE_KEY");
const SITE = env("SITE_URL", "http://localhost:8110").replace(/\/$/, "");

type Obavestenje = {
  id: number; user_id: string; email: string; username: string; kind: string;
  listing_id: number | null; payload: Record<string, unknown>; created_at: string;
};

const rsd = (n: unknown) => (typeof n === "number" ? n.toLocaleString("de-DE") + " RSD" : "");
const esc = (s: unknown) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]!));

// Tekst i link za svaku vrstu obaveštenja
function stavka(o: Obavestenje): { naslov: string; tekst: string; link: string; dugme: string } {
  const p = o.payload as Record<string, any>;
  const oglas = `${SITE}/oglas/${o.listing_id}`;
  const razgovor = `${SITE}/poruke/${p.razgovor}`;
  switch (o.kind) {
    case "nova_poruka": return { naslov: `@${p.od} ti je pisao`, tekst: p.direktno ? `„${p.isecak}”` : `${p.razmena ? "Ponuda za razmenu" : "Poruka"} o oglasu „${p.naslov}”: „${p.isecak}”`, link: razgovor, dugme: "Odgovori" };
    case "nadmasen": return { naslov: "Neko je ponudio više", tekst: `Nova ponuda za „${p.naslov}” je ${rsd(p.iznos)}. Ako ga želiš, ponudi više pre isteka.`, link: oglas, dugme: "Ponudi više" };
    case "nova_ponuda": return { naslov: "Nova ponuda na tvom oglasu", tekst: `Za „${p.naslov}” je ponuđeno ${rsd(p.iznos)}.`, link: oglas, dugme: "Pogledaj licitaciju" };
    case "pobeda": return { naslov: "Pobedio si na licitaciji", tekst: `„${p.naslov}” je tvoj za ${rsd(p.iznos)}. Dogovori plaćanje i preuzimanje sa prodavcem.`, link: razgovor, dugme: "Piši prodavcu" };
    case "prodato": return { naslov: "Licitacija je završena", tekst: `„${p.naslov}” je prodat za ${rsd(p.iznos)}. Kupac je @${p.kupac}.`, link: razgovor, dugme: "Piši kupcu" };
    case "bez_ponuda": return { naslov: "Licitacija bez ponuda", tekst: `Licitacija za „${p.naslov}” se završila bez ponuda. Možeš da je pokreneš ponovo jednim klikom.`, link: oglas, dugme: "Pokreni ponovo" };
    case "istice": return { naslov: "Licitacija uskoro ističe", tekst: `„${p.naslov}” ističe za manje od sat vremena.${p.iznos ? ` Trenutna ponuda: ${rsd(p.iznos)}.` : ""}`, link: oglas, dugme: "Pogledaj" };
    case "pracenje": return { naslov: `Novo od @${p.prodavac}`, tekst: `Prodavac kog pratiš je objavio „${p.naslov}” za ${rsd(p.iznos)}.`, link: oglas, dugme: "Pogledaj oglas" };
    case "prijava": return { naslov: p.automatski ? "Automatska prijava za pregled" : "Nova prijava za pregled", tekst: `${p.detalji || p.razlog}${p.otvorenih > 1 ? ` (otvorenih prijava: ${p.otvorenih})` : ""}`, link: `${SITE}/admin?t=prijave`, dugme: "Otvori prijave" };
    case "proba": return { naslov: "Obaveštenja rade", tekst: "Ovo je probno obaveštenje sa Geek Srbije. Ovako ćeš saznati za nove poruke, ponude i licitacije.", link: `${SITE}/obavestenja`, dugme: "Otvori obaveštenja" };
    case "dogadjaj": return { naslov: `@${p.prodavac} dolazi da prodaje`, tekst: `Prodavac kog pratiš biće na događaju „${p.naslov}” (${p.grad}).${p.napomena ? ` Donosi: ${p.napomena}.` : ""}`, link: `${SITE}/dogadjaj/${p.dogadjaj}`, dugme: "Pogledaj događaj" };
    case "podsetnik": return { naslov: "Sutra je događaj na koji ideš", tekst: `„${p.naslov}” počinje sutra u ${p.vreme}: ${p.mesto}, ${p.grad}.`, link: `${SITE}/dogadjaj/${p.dogadjaj}`, dugme: "Detalji" };
    case "pojeftinilo": return { naslov: "Pojeftinio je oglas koji pratiš", tekst: `„${p.naslov}” sada košta ${rsd(p.iznos)} (bilo je ${rsd(p.staro)}).`, link: oglas, dugme: "Pogledaj oglas" };
    case "ponuda": return p.odluka === "prihvati"
      ? { naslov: "Ponuda je prihvaćena", tekst: `@${p.od} je prihvatio tvoju ponudu od ${rsd(p.iznos)} za „${p.naslov}”. Dogovorite plaćanje i slanje.`, link: razgovor, dugme: "Piši prodavcu" }
      : { naslov: "Ponuda je odbijena", tekst: `@${p.od} nije prihvatio ponudu od ${rsd(p.iznos)} za „${p.naslov}”. Možeš da pošalješ novu.`, link: oglas, dugme: "Pogledaj oglas" };
    case "istek": return { naslov: "Tvoj oglas uskoro ističe", tekst: `„${p.naslov}” ističe ${new Date(String(p.kraj)).toLocaleDateString("sr-Latn-RS", { day: "numeric", month: "long", timeZone: "Europe/Belgrade" })}. Ako je još na prodaju, produži ga jednim klikom: ide na vrh liste i važi još 60 dana.`, link: oglas, dugme: "Produži oglas" };
    case "oceni": return { naslov: `Kako je prošla kupovina od @${p.prodavac}?`, tekst: `Kupio si „${p.naslov}”. Oceni prodavca: ocene pomažu drugima da biraju pouzdane prodavce.`, link: `${SITE}/prodavac/${encodeURIComponent(String(p.prodavac))}#oceni`, dugme: "Oceni prodavca" };
    case "rezervisano": return { naslov: "Oglas je rezervisan za tebe", tekst: `@${p.prodavac} je rezervisao „${p.naslov}” za tebe do ${new Date(String(p.do)).toLocaleString("sr-Latn-RS", { day: "numeric", month: "long", hour: "2-digit", minute: "2-digit", timeZone: "Europe/Belgrade" })}. Dogovorite plaćanje i preuzimanje.`, link: razgovor, dugme: "Otvori razgovor" };
    case "rezervacija_istekla": return { naslov: "Rezervacija je istekla", tekst: `Rezervacija za „${p.naslov}” je istekla i oglas je ponovo u prodaji.`, link: oglas, dugme: "Pogledaj oglas" };
    case "dogovor": {
      const t: Record<string, [string, string]> = {
        dogovoren: ["Dogovor je prihvaćen", `@${p.od} je prihvatio dogovor za „${p.naslov}” (${rsd(p.cena)}).`],
        odbijen: ["Predlog dogovora je odbijen", `@${p.od} nije prihvatio predlog za „${p.naslov}”. Možete da se dogovorite drugačije u porukama.`],
        poslato: ["Paket je poslat", `@${p.od} je poslao „${p.naslov}”.${p.posiljka ? ` Broj pošiljke: ${p.posiljka}.` : ""} Kada stigne, potvrdi prijem u razgovoru.`],
        primljeno: ["Kupac je potvrdio prijem", `@${p.od} je potvrdio da je „${p.naslov}” stigao. Prodaja je završena.`],
        otkazan: ["Dogovor je otkazan", `@${p.od} je otkazao dogovor za „${p.naslov}”.`],
        povucen: ["Predlog je povučen", `@${p.od} je povukao predlog dogovora za „${p.naslov}”.`],
      };
      const [naslov, tekst] = t[String(p.korak)] || ["Dogovor", `Promena u dogovoru za „${p.naslov}”.`];
      return { naslov, tekst, link: razgovor, dugme: "Otvori razgovor" };
    }
    case "odmor": return { naslov: "Dobrodošao nazad", tekst: `Odmor je završen${p.oglasa ? ` i ${p.oglasa} ${p.oglasa === 1 ? "oglas je" : "oglasa je"} ponovo u prodaji` : ""}.`, link: `${SITE}/prijava`, dugme: "Moji oglasi" };
    case "forum_odgovor": return { naslov: `Novi odgovor u temi „${p.naslov}”`, tekst: `@${p.od}: „${p.isecak}”`, link: `${SITE}/forum/tema/${p.tema}?strana=posl&o=${p.objava}`, dugme: "Otvori temu" };
    case "forum_pominjanje": return { naslov: `@${p.od} te je pomenuo na forumu`, tekst: `U temi „${p.naslov}”: „${p.isecak}”`, link: `${SITE}/forum/tema/${p.tema}?strana=posl&o=${p.objava}`, dugme: "Otvori temu" };
    case "oceni_kupca": return { naslov: `Kako je prošla prodaja @${p.kupac}?`, tekst: `Prodao si „${p.naslov}”. Oceni kupca: ocene pomažu drugim prodavcima da prepoznaju pouzdane kupce.`, link: `${SITE}/prodavac/${encodeURIComponent(String(p.kupac))}?kupovina=${o.listing_id}#oceni`, dugme: "Oceni kupca" };
    case "trazim": return { naslov: "Pojavilo se nešto što tražiš", tekst: `„${p.naslov}” za ${rsd(p.iznos)} (tvoja potraga „${p.pojam}”).`, link: oglas, dugme: "Pogledaj oglas" };
    default: return { naslov: "Novo obaveštenje", tekst: "", link: SITE, dugme: "Otvori Geek Srbiju" };
  }
}

function poruka(korisnik: string, lista: Obavestenje[]) {
  const s = lista.map(stavka);
  const tema = s.length === 1 ? `${s[0].naslov} – Geek Srbija` : `${s.length} nova obaveštenja na Geek Srbiji`;
  const html = `<!doctype html><html lang="sr"><body style="margin:0;background:#f4f1fa;font-family:Arial,Helvetica,sans-serif;color:#1e1338">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0"><tr><td align="center" style="padding:24px 12px">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:560px;background:#fff;border:2px solid #1e1338;border-radius:14px">
    <tr><td style="padding:20px 24px;border-bottom:2px solid #e4ddf7;font-size:22px;font-weight:bold">Geek Srbija</td></tr>
    <tr><td style="padding:20px 24px 4px">Zdravo @${esc(korisnik)},</td></tr>
    ${s.map((x) => `<tr><td style="padding:14px 24px">
      <div style="font-size:17px;font-weight:bold;margin-bottom:4px">${esc(x.naslov)}</div>
      <div style="font-size:15px;line-height:1.5;color:#3b3550;margin-bottom:10px">${esc(x.tekst)}</div>
      <a href="${esc(x.link)}" style="display:inline-block;background:#7c3aed;color:#fff;text-decoration:none;padding:10px 18px;border-radius:10px;font-weight:bold">${esc(x.dugme)}</a>
    </td></tr>`).join("")}
    <tr><td style="padding:20px 24px;border-top:2px solid #e4ddf7;font-size:13px;color:#5b5675">
      E-mail obaveštenja isključuješ u <a href="${SITE}/prijava" style="color:#7c3aed">podešavanjima naloga</a>.</td></tr>
  </table></td></tr></table></body></html>`;
  const text = `Zdravo @${korisnik},\n\n` + s.map((x) => `${x.naslov}\n${x.tekst}\n${x.link}`).join("\n\n") +
    `\n\nE-mail obaveštenja isključuješ u podešavanjima naloga: ${SITE}/prijava\n`;
  return { tema, html, text };
}

async function rpc(ime: string, telo: unknown) {
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${ime}`, {
    method: "POST",
    headers: { apikey: SERVICE_KEY, Authorization: `Bearer ${SERVICE_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify(telo),
  });
  if (!res.ok) throw new Error(`${ime}: ${res.status} ${await res.text()}`);
  const t = await res.text();
  return t ? JSON.parse(t) : null;
}

type ZaPush = Omit<Obavestenje, "email"> & { uredjaji: { endpoint: string; keys: { p256dh: string; auth: string } }[] };

let pushServer: webpush.ApplicationServer | null | undefined;
async function pushServerIliNull() {
  if (pushServer !== undefined) return pushServer;
  const [x, y, d] = [env("VAPID_X"), env("VAPID_Y"), env("VAPID_D")];
  if (!x || !y || !d) return (pushServer = null);
  const vapidKeys = await webpush.importVapidKeys({
    publicKey: { kty: "EC", crv: "P-256", x, y, ext: true },
    privateKey: { kty: "EC", crv: "P-256", x, y, d, ext: true },
  });
  return (pushServer = await webpush.ApplicationServer.new({ contactInformation: env("VAPID_SUBJECT", "mailto:podrska@geeksrbija.in.rs"), vapidKeys }));
}

// Push na telefone: odmah, svako obaveštenje posebno (spajanje radi samo e-mail)
async function posaljiPush(): Promise<{ poslato: number; greske: number }> {
  const server = await pushServerIliNull();
  if (!server) return { poslato: 0, greske: 0 };
  const lista: ZaPush[] = await rpc("obavestenja_za_push", {});
  if (!lista.length) return { poslato: 0, greske: 0 };
  let poslato = 0, greske = 0;
  const uspeli: string[] = [];
  for (const o of lista) {
    const x = stavka(o as Obavestenje);
    const poruka = JSON.stringify({ title: x.naslov, body: x.tekst, url: x.link.replace(SITE, "") || "/", tag: `${o.kind}:${o.listing_id ?? o.id}` });
    for (const u of o.uredjaji) {
      try {
        await server.subscribe(u).pushTextMessage(poruka, { ttl: 6 * 3600, urgency: webpush.Urgency.High });
        uspeli.push(u.endpoint); poslato++;
      } catch (e) {
        const status = (e as { response?: Response }).response?.status;
        if (status === 404 || status === 410) { console.log("Uređaj više ne postoji, uklanjam pretplatu"); await rpc("ukloni_push_pretplatu", { p_endpoint: u.endpoint }); }
        else { greske++; console.error("Push nije uspeo:", status ?? (e as Error).message); }
      }
    }
  }
  await rpc("oznaci_pushovano", { p_ids: lista.map((o) => o.id), p_endpoints: [...new Set(uspeli)] });
  return { poslato, greske };
}

/* ---------- nedeljni pregled (petkom; samo za one koji ga uključe) ---------- */
type Pregled = {
  user_id: string; username: string; email: string;
  oglasi: { id: number; naslov: string; cena: number; grad: string; licitacija: boolean; slika: string | null }[];
  licitacije: { id: number; naslov: string; kraj: string; iznos: number }[];
  dogadjaji: { id: string; naslov: string; grad: string; pocetak: string }[];
};
const slikaUrl = (put: string | null) => (put ? `${SUPABASE_URL}/storage/v1/object/public/oglasi/${put.split("/").map(encodeURIComponent).join("/")}` : "");
const datum = (iso: string) => new Date(iso).toLocaleDateString("sr-Latn-RS", { weekday: "long", day: "numeric", month: "long", timeZone: "Europe/Belgrade" });
const DN = "font-family:Impact,'Arial Narrow Bold','Arial Black',sans-serif;text-transform:uppercase;letter-spacing:.5px";

function nedeljniMejl(p: Pregled) {
  const n = p.oglasi.length;
  const tema = n ? `${n} ${n === 1 ? "nov oglas" : n < 5 ? "nova oglasa" : "novih oglasa"} za tebe – Geek Srbija` : "Ove nedelje na Geek Srbiji";
  const kartica = (o: Pregled["oglasi"][number]) => `<td width="33%" valign="top" style="padding:6px">
      <a href="${SITE}/oglas/${o.id}" style="text-decoration:none;color:#0f0f0f">
      <div style="border:3px solid #0f0f0f;height:150px;background:#1a1a1a ${o.slika ? `url('${esc(slikaUrl(o.slika))}') center/cover` : ""};"></div>
      <div style="font-size:13px;font-weight:bold;line-height:1.3;margin-top:6px">${esc(o.naslov)}</div>
      <div style="${DN};font-size:17px;margin-top:2px">${o.licitacija ? "Licitacija od " : ""}${rsd(o.cena)}</div>
      <div style="font-size:12px;color:#666">${esc(o.grad)}</div></a></td>`;
  const redovi: string[] = [];
  for (let i = 0; i < p.oglasi.length; i += 3) redovi.push(`<tr>${p.oglasi.slice(i, i + 3).map(kartica).join("")}${"<td></td>".repeat(Math.max(0, 3 - p.oglasi.slice(i, i + 3).length))}</tr>`);
  const html = `<!doctype html><html lang="sr"><body style="margin:0;background:#e9e9e9;font-family:Arial,Helvetica,sans-serif;color:#0f0f0f">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0"><tr><td align="center" style="padding:24px 10px">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:600px;background:#fff">
    <tr><td style="background:#0f0f0f;padding:16px 22px;color:#fff"><span style="background:#fd4b22;color:#0f0f0f;border:2px solid #fff;padding:2px 6px;${DN};font-size:15px">GS</span>
      <span style="${DN};font-size:20px;margin-left:8px">Geek Srbija · petak</span></td></tr>
    <tr><td style="padding:20px 22px 6px"><div style="${DN};font-size:32px;line-height:1">${n ? `${n} ${n === 1 ? "nov oglas" : n < 5 ? "nova oglasa" : "novih oglasa"}` : "Ove nedelje"}</div>
      <div style="${DN};font-size:24px;color:#fd4b22;line-height:1.1">${n ? "u kategorijama koje te zanimaju" : "na pijaci za kolekcionare"}</div>
      <p style="font-size:14px;color:#444;margin:10px 0 0">Zdravo @${esc(p.username)}, evo šta je novo od prošlog petka.</p></td></tr>
    ${n ? `<tr><td style="padding:6px 16px"><table role="presentation" width="100%" cellpadding="0" cellspacing="0">${redovi.join("")}</table></td></tr>` : ""}
    ${p.licitacije.length ? `<tr><td style="padding:14px 22px"><div style="background:#fd4b22;padding:12px 14px">
      <div style="${DN};font-size:20px">Licitacije koje pratiš uskoro ističu</div>
      ${p.licitacije.map((l) => `<div style="margin-top:8px;font-size:14px"><a href="${SITE}/oglas/${l.id}" style="color:#0f0f0f;font-weight:bold">${esc(l.naslov)}</a> · ${rsd(l.iznos)} · ističe ${esc(datum(l.kraj))}</div>`).join("")}
    </div></td></tr>` : ""}
    ${p.dogadjaji.length ? `<tr><td style="padding:10px 22px"><div style="${DN};font-size:20px">Sledeći sajmovi i događaji</div>
      ${p.dogadjaji.map((d) => `<div style="margin-top:6px;font-size:14px"><a href="${SITE}/dogadjaj/${encodeURIComponent(d.id)}" style="color:#0f0f0f;font-weight:bold">${esc(d.naslov)}</a> · ${esc(d.grad)} · ${esc(datum(d.pocetak))}</div>`).join("")}</td></tr>` : ""}
    <tr><td align="center" style="padding:18px 22px 24px"><a href="${SITE}/oglasi" style="display:inline-block;background:#0f0f0f;color:#fff;text-decoration:none;padding:12px 26px;border-radius:10px;${DN};font-size:18px">Pogledaj sve oglase</a></td></tr>
    <tr><td style="padding:14px 22px;background:#f3f3f1;font-size:12px;color:#555">Ovaj pregled dobijaš jer si ga uključio u nalogu. Isključuješ ga jednim klikom u <a href="${SITE}/prijava" style="color:#c2410c">podešavanjima naloga</a>.</td></tr>
  </table></td></tr></table></body></html>`;
  const text = `Zdravo @${p.username},\n\nNovo na Geek Srbiji ove nedelje:\n` +
    p.oglasi.map((o) => `- ${o.naslov}, ${rsd(o.cena)}, ${o.grad}: ${SITE}/oglas/${o.id}`).join("\n") +
    (p.licitacije.length ? `\n\nLicitacije koje pratiš uskoro ističu:\n` + p.licitacije.map((l) => `- ${l.naslov}, ${rsd(l.iznos)}: ${SITE}/oglas/${l.id}`).join("\n") : "") +
    (p.dogadjaji.length ? `\n\nSledeći događaji:\n` + p.dogadjaji.map((d) => `- ${d.naslov}, ${d.grad}, ${datum(d.pocetak)}`).join("\n") : "") +
    `\n\nPregled isključuješ u podešavanjima naloga: ${SITE}/prijava\n`;
  return { tema, html, text };
}

async function posaljiNedeljni() {
  if (!env("SMTP_HOST")) return { poslato: 0 };
  const lista: Pregled[] = (await rpc("nedeljni_pregled_za_slanje", {})) ?? [];
  const zaSlanje = lista.filter((p) => p.oglasi.length || p.licitacije.length);
  if (!zaSlanje.length) return { poslato: 0 };
  const sifrovano = env("SMTP_SECURE", "true") === "true";
  const posta = new SMTPClient({
    connection: { hostname: env("SMTP_HOST"), port: Number(env("SMTP_PORT", "465")), tls: sifrovano,
      auth: env("SMTP_USER") ? { username: env("SMTP_USER"), password: env("SMTP_PASS") } : undefined },
    debug: sifrovano ? undefined : { allowUnsecure: true, noStartTLS: true },
  });
  const uspeli: string[] = []; let greske = 0;
  for (const p of zaSlanje) {
    const { tema, html, text } = nedeljniMejl(p);
    try { await posta.send({ from: env("SMTP_FROM"), to: p.email, subject: tema, content: text, html }); uspeli.push(p.user_id); }
    catch (e) { greske++; console.error("Nedeljni pregled nije poslat:", p.username, (e as Error).message); }
  }
  try { await posta.close(); } catch { /* */ }
  if (uspeli.length) await rpc("oznaci_nedeljni_poslat", { p_ids: uspeli });
  return { poslato: uspeli.length, greske };
}

/* ---------- nedeljni izveštaj administratoru (ponedeljkom) ---------- */
// Potrošnja besplatnog plana: traka u boji, upozorenje od 70%
function potrosnjaHtml(p?: Record<string, number>) {
  if (!p) return "";
  const traka = (naziv: string, mb: number, limit: number) => {
    const pct = Math.min(100, Math.round((mb / limit) * 100)), boja = pct >= 90 ? "#dc2626" : pct >= 70 ? "#fd4b22" : "#0e7c86";
    return `<div style="margin-top:10px;font-size:14px">${esc(naziv)}: <b>${mb} MB</b> od ${limit >= 1024 ? limit / 1024 + " GB" : limit + " MB"} (${pct}%)${pct >= 70 ? ` <b style="color:${boja}">· blizu granice besplatnog plana</b>` : ""}
      <div style="height:10px;background:#eee;border-radius:5px;margin-top:4px"><div style="height:10px;width:${Math.max(2, pct)}%;background:${boja};border-radius:5px"></div></div></div>`;
  };
  return `<tr><td style="padding:4px 22px 14px"><div style="${DN};font-size:18px">Besplatni plan Supabase-a</div>
    ${traka("Baza", p.baza_mb, p.baza_limit_mb)}${traka("Fotografije", p.skladiste_mb, p.skladiste_limit_mb)}
    <div style="font-size:12px;color:#666;margin-top:8px">Prenos (5 GB mesečno) se vidi samo u Supabase-u: Project → Usage.</div></td></tr>`;
}
async function posaljiAdminIzvestaj() {
  if (!env("SMTP_HOST")) return { poslato: 0 };
  const iz = await rpc("admin_izvestaj", {}) as Record<string, number> & { primaoci: string[]; potrosnja?: Record<string, number> };
  if (!iz?.primaoci?.length) return { poslato: 0 };
  const red = (naziv: string, n: number, upozori = false) => `<tr><td style="padding:8px 0;border-bottom:1px solid #eee">${esc(naziv)}</td><td align="right" style="padding:8px 0;border-bottom:1px solid #eee;${DN};font-size:22px;color:${upozori && n ? "#c2410c" : "#0f0f0f"}">${n}</td></tr>`;
  const html = `<!doctype html><html lang="sr"><body style="margin:0;background:#e9e9e9;font-family:Arial,Helvetica,sans-serif;color:#0f0f0f">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0"><tr><td align="center" style="padding:24px 10px">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:520px;background:#fff">
    <tr><td style="background:#0f0f0f;padding:16px 22px;color:#fff;${DN};font-size:20px">Geek Srbija · nedeljni izveštaj</td></tr>
    <tr><td style="padding:16px 22px"><table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="font-size:15px">
      ${red("Novi korisnici (7 dana)", iz.novi_korisnici)}${red("Ukupno korisnika", iz.korisnika)}${red("Novi oglasi (7 dana)", iz.novi_oglasi)}
      ${red("Aktivni oglasi", iz.aktivni_oglasi)}${red("Prodato (7 dana)", iz.prodato)}${red("Poruke (7 dana)", iz.poruka)}
      ${red("Otvorene prijave", iz.otvorene_prijave, true)}${red("Greške na sajtu (7 dana)", iz.greske, true)}${red("Istekli oglasi", iz.istekli)}${red("Uključen nedeljni pregled", iz.nedeljni_pregled)}
    </table></td></tr>
    ${potrosnjaHtml(iz.potrosnja)}
    <tr><td align="center" style="padding:6px 22px 22px"><a href="${SITE}/admin" style="display:inline-block;background:#fd4b22;color:#0f0f0f;text-decoration:none;padding:12px 24px;border-radius:10px;${DN};font-size:18px">Otvori administraciju</a></td></tr>
  </table></td></tr></table></body></html>`;
  const text = `Geek Srbija, nedeljni izveštaj\nBaza: ${iz.potrosnja?.baza_mb ?? "?"} MB od 500 MB, fotografije: ${iz.potrosnja?.skladiste_mb ?? "?"} MB od 1 GB\nNovi korisnici: ${iz.novi_korisnici}\nNovi oglasi: ${iz.novi_oglasi}\nAktivni oglasi: ${iz.aktivni_oglasi}\nProdato: ${iz.prodato}\nPoruke: ${iz.poruka}\nOtvorene prijave: ${iz.otvorene_prijave}\nGreške: ${iz.greske}\n${SITE}/admin\n`;
  const sifrovano = env("SMTP_SECURE", "true") === "true";
  const posta = new SMTPClient({
    connection: { hostname: env("SMTP_HOST"), port: Number(env("SMTP_PORT", "465")), tls: sifrovano,
      auth: env("SMTP_USER") ? { username: env("SMTP_USER"), password: env("SMTP_PASS") } : undefined },
    debug: sifrovano ? undefined : { allowUnsecure: true, noStartTLS: true },
  });
  let poslato = 0;
  for (const adresa of iz.primaoci) {
    try { await posta.send({ from: env("SMTP_FROM"), to: adresa, subject: `Geek Srbija: ${iz.novi_oglasi} novih oglasa, ${iz.otvorene_prijave} otvorenih prijava${iz.potrosnja && (iz.potrosnja.skladiste_mb / iz.potrosnja.skladiste_limit_mb >= 0.7 || iz.potrosnja.baza_mb / iz.potrosnja.baza_limit_mb >= 0.7) ? " · PAŽNJA: blizu granice besplatnog plana" : ""}`, content: text, html }); poslato++; }
    catch (e) { console.error("Izveštaj nije poslat:", (e as Error).message); }
  }
  try { await posta.close(); } catch { /* */ }
  return { poslato };
}

Deno.serve(async (req) => {
  if (req.headers.get("Authorization") !== `Bearer ${env("CRON_SECRET")}` || !env("CRON_SECRET")) {
    return new Response("Zabranjeno", { status: 401 });
  }
  const telo = await req.json().catch(() => ({})) as { nedeljni?: boolean; admin?: boolean };
  if (telo?.nedeljni) return Response.json({ nedeljni: await posaljiNedeljni() });
  if (telo?.admin) return Response.json({ admin: await posaljiAdminIzvestaj() });
  const push = await posaljiPush().catch((e) => { console.error("Push:", e); return { poslato: 0, greske: 1 }; });
  const sve: Obavestenje[] = await rpc("obavestenja_za_slanje", {});
  if (!sve.length || !env("SMTP_HOST")) return Response.json({ poslato: 0, push });

  const sifrovano = env("SMTP_SECURE", "true") === "true";
  const posta = new SMTPClient({
    connection: {
      hostname: env("SMTP_HOST"), port: Number(env("SMTP_PORT", "465")), tls: sifrovano,
      auth: env("SMTP_USER") ? { username: env("SMTP_USER"), password: env("SMTP_PASS") } : undefined,
    },
    // Samo lokalni Mailpit radi bez šifrovanja
    debug: sifrovano ? undefined : { allowUnsecure: true, noStartTLS: true },
  });

  const poKorisniku = new Map<string, Obavestenje[]>();
  for (const o of sve) poKorisniku.set(o.user_id, [...(poKorisniku.get(o.user_id) ?? []), o]);

  let poslato = 0;
  const greske: string[] = [];
  for (const lista of poKorisniku.values()) {
    const { tema, html, text } = poruka(lista[0].username, lista);
    try {
      await posta.send({ from: env("SMTP_FROM"), to: lista[0].email, subject: tema, content: text, html });
      await rpc("oznaci_poslato", { p_ids: lista.map((o) => o.id) });
      poslato++;
    } catch (e) {
      // Ne označavamo kao poslato: pokušaće se ponovo za minut
      greske.push(`${lista[0].username}: ${(e as Error).message}`);
    }
  }
  try { await posta.close(); } catch { /* veza je već zatvorena */ }
  if (greske.length) console.error("Slanje nije uspelo:", greske);
  return Response.json({ poslato, greske: greske.length, push });
});
