// Zaštita kupaca: oznaka „Nov korisnik“, upozorenja na prevare u porukama, saveti, provera niske cene,
// otisak fotografija (za otkrivanje ukradenih slika) i strana „Kako da kupuješ bezbedno“.
"use strict";

const NOV_DANA = 7;
// Nov korisnik: nalog mlađi od 7 dana bez ijedne prodaje (isto pravilo kao u bazi)
const jeNov = (p) => !!(p && p.od && !p.proveren && !(p.prodato > 0) && Date.now() - p.od < NOV_DANA * 864e5);
const novBedz = (p) => (jeNov(p) ? `<a class="badge-nov" href="/bezbedna-kupovina#nov" title="Nalog je mlađi od 7 dana i još nema prodaja. Budi oprezan.">${ikona("flag", "sm")}Nov korisnik</a>` : "");

// Fraze koje se najčešće javljaju u prevarama (bez kvačica, mala slova)
const PREVARA_RE = [
  [/(uplat\w*|plac\w*|plat\w*)\s+(\w+\s+)?unapred|avans/, "Traži plaćanje unapred. Plaćaj tek kada vidiš predmet ili pouzećem."],
  [/western\s*union|moneygram|paysafe|ria\s+money/, "Traži slanje novca preko doznaka ili vaučera. Taj novac se ne može vratiti."],
  [/kripto|crypto|bitcoin|\busdt\b|binance/, "Traži plaćanje kriptovalutom. Takva uplata se ne može vratiti."],
  [/whats\s*app|wa\.me|telegram|t\.me\//, "Želi da pređete na drugu aplikaciju. Koristi samo broj koji stoji na profilu prodavca; ako ga tamo nema, ostani u porukama na sajtu, gde moderator može da pomogne."],
  [/(posalji|daj|prosledi)\s+(mi\s+)?(taj\s+)?kod|kod\s+(iz|sa|koji)\s+(poruke|sms)|verifikacion\w*\s+kod/, "Traži kod iz poruke. Nikome ne šalji kodove, tako se kradu nalozi."],
  [/broj\w*\s+kartic|podat\w*\s+(sa\s+)?kartic|\bcvv\b|\bcvc\b/, "Traži podatke kartice. Za primanje novca nisu potrebni podaci kartice."],
  [/link\s+za\s+(placanje|uplatu|preuzimanje|potvrdu)|kurirsk\w*\s+sluzb\w*\s+(je\s+)?(uplatil|platil)/, "Šalje link za plaćanje ili „preuzimanje novca“. To su lažne stranice."],
];
const bezKvacicaB = (t) => String(t || "").toLowerCase().replace(/[čć]/g, "c").replace(/ž/g, "z").replace(/š/g, "s").replace(/đ/g, "dj");
function upozorenjePrevare(tekst) {
  const t = bezKvacicaB(tekst);
  const r = PREVARA_RE.find(([re]) => re.test(t));
  return r ? `<p class="scam-warn" role="note">${ikona("shield", "sm")}<span><b>Oprez:</b> ${r[1]} <a class="link" href="/bezbedna-kupovina">Kako da kupuješ bezbedno</a></span></p>` : "";
}

// Kratki saveti kod dugmeta za poruku
const SAVETI_KRATKO = `<p class="safe-tips small muted">${ikona("shield", "sm")}<span>Ne plaćaj unapred nepoznatima i ne šalji kodove iz SMS poruka. Viber i WhatsApp koristi samo na broju sa profila prodavca. <a class="link" href="/bezbedna-kupovina">Saveti za bezbednu kupovinu</a></span></p>`;

// Sumnjivo niska cena: poređenje sa sličnim oglasima (na serveru medijana iz baze)
const CENA_POREDJENJE = {};
function uobicajenaCena(o) {
  if (o.licitacija || !(o.cena >= 1000)) return null;
  if (o.id in CENA_POREDJENJE) return CENA_POREDJENJE[o.id];
  if (SERVER) {
    CENA_POREDJENJE[o.id] = null;
    SERVER.sb.rpc("uobicajena_cena", { p_id: +o.id }).then(({ data }) => {
      CENA_POREDJENJE[o.id] = data || null;
      if (data && trenutna().startsWith("/oglas/" + o.id)) { const y = scrollY; ruta(); scrollTo(0, y); }
    });
    return null;
  }
  const t = bezKvacicaB(o.naslov);
  const slicni = sviOglasi().filter((x) => x.id !== o.id && !x.licitacija && x.kat === o.kat && (o.katalog ? x.katalog === o.katalog : bezKvacicaB(x.naslov) === t)).map((x) => x.cena).sort((a, b) => a - b);
  return (CENA_POREDJENJE[o.id] = slicni.length >= 3 ? slicni[slicni.length >> 1] : null);
}
function napomenaCene(o) {
  if (o.prodavac === ja()) return "";
  const u = uobicajenaCena(o);
  if (!u || o.cena >= u * 0.4) return "";
  return `<p class="scam-warn" role="note">${ikona("shield", "sm")}<span><b>Cena je mnogo niža od sličnih oglasa</b> (obično oko ${rsd(u)}). Možda je prilika, a možda i prevara: ne plaćaj unapred i traži dodatne slike. <a class="link" href="/bezbedna-kupovina">Saveti</a></span></p>`;
}

// Otisak slike (dHash, 64 bita): slične slike imaju skoro isti otisak i posle smanjivanja ili kompresije
function otisakSlike(src) {
  return new Promise((ok) => {
    const img = new Image();
    img.onload = () => {
      try {
        const c = document.createElement("canvas"); c.width = 9; c.height = 8;
        const x = c.getContext("2d", { willReadFrequently: true });
        x.drawImage(img, 0, 0, 9, 8);
        const d = x.getImageData(0, 0, 9, 8).data;
        const siva = (i) => d[i * 4] * 0.299 + d[i * 4 + 1] * 0.587 + d[i * 4 + 2] * 0.114;
        let hex = "";
        for (let r = 0; r < 8; r++) {
          let bajt = 0;
          for (let k = 0; k < 8; k++) bajt = (bajt << 1) | (siva(r * 9 + k) > siva(r * 9 + k + 1) ? 1 : 0);
          hex += bajt.toString(16).padStart(2, "0");
        }
        ok(hex);
      } catch { ok(null); }
    };
    img.onerror = () => ok(null);
    img.src = src;
  });
}
async function otisciSlika(slike) {
  return (await Promise.all(slike.map(otisakSlike))).filter(Boolean);
}

// Oglasi skuplji od ovoga moraju imati bar jednu fotografiju
const CENA_ZA_SLIKU = 5000;

/* ---------- strana: kako da kupuješ bezbedno ---------- */
RUTE["bezbedna-kupovina"] = () => ({ naslov: "Kako da kupuješ bezbedno", html: `<article class="section legal">
  <span class="eyebrow">${ikona("shield", "sm")} Saveti</span><h1>Kako da kupuješ bezbedno</h1>
  <p class="lead">Geek Srbija ne učestvuje u plaćanju: dogovor i novac idu direktno između kupca i prodavca. Ovi saveti štite od najčešćih prevara.</p>
  <section><h2>Najčešće prevare</h2><ul>
    <li><b>Plaćanje unapred za predmet koji ne postoji.</b> Prodavac traži uplatu na račun ili doznaku, a predmet nikad ne stigne. Kod nepoznatih prodavaca biraj lično preuzimanje ili slanje pouzećem (plaćaš kad paket stigne).</li>
    <li><b>„Kurirska služba je već uplatila, samo potvrdi“.</b> Lažni kupac šalje link ka stranici koja liči na poštu ili banku i traži podatke kartice. Za primanje novca nikad ne treba broj kartice, CVV ni PIN.</li>
    <li><b>„Pošalji mi kod koji ti je stigao“.</b> Kod iz SMS poruke ili mejla služi za prijavu na tvoj nalog (Viber, WhatsApp, mejl, banka). Ko ga traži, želi da ti ukrade nalog.</li>
    <li><b>Nepoznat broj ili Telegram iz poruke.</b> Prevarant u poruci pošalje neki broj ili link ka Telegramu i traži da tamo nastavite, gde ga moderatori ne vide. Ako prodavac želi da ga zoveš ili mu pišeš na Viber ili WhatsApp, njegov broj stoji na oglasu i profilu, ispod imena: koristi samo taj broj. Broj koji ti neko pošalje u poruci, a ne poklapa se sa onim na profilu, je znak upozorenja. Dogovor i dalje možeš voditi u porukama na sajtu: tu moderator može da pomogne ako nešto krene po zlu.</li>
    <li><b>Kriptovalute, Western Union, vaučeri.</b> Taj novac se ne može vratiti ni pratiti.</li>
    <li><b>Ukradene slike i preniska cena.</b> Retki predmet mnogo jeftiniji od uobičajenog, sa slikama sa interneta. Traži da prodavac slika predmet sa papirom na kom je njegovo korisničko ime i današnji datum.</li>
  </ul></section>
  <section id="nov"><h2>Oznaka „Nov korisnik“</h2>
    <p>Nalog je mlađi od 7 dana i još nema nijednu prodaju. To ne znači da je prevarant: svako je nekad bio nov. Ali kod novih naloga je pametno platiti tek pri preuzimanju i proveriti predmet uživo ili pouzećem.</p>
    <p>Novi nalozi mogu da objave najviše 5 oglasa i započnu najviše 15 razgovora dnevno.</p></section>
  <section><h2>Pre kupovine</h2><ul>
    <li>Pogledaj profil: ocene, broj prodaja, koliko dugo je član i oznaku <a class="link" href="/proveren-prodavac">Proveren prodavac</a>.</li>
    <li>Traži dodatne slike, posebno detalje koji su bitni za stanje.</li>
    <li>Za skuplje predmete se nađite lično, na javnom mestu, ili na nekom od <a class="link" href="/dogadjaji">događaja</a>.</li>
    <li>Ako šalješ poštom, sačuvaj broj pošiljke i slikaj paket.</li>
  </ul></section>
  <section><h2>Ako nešto nije u redu</h2>
    <p>Klikni „Prijavi“ na oglasu ili poruci. Moderator vidi prijavu i može da ukloni oglas ili blokira nalog. Sajt sam automatski označava sumnjive poruke, preniske cene i fotografije koje se pojavljuju kod drugog prodavca.</p>
    <p>Ako si već platio prevarantu, prijavi to policiji (Odeljenje za visokotehnološki kriminal, <a class="link" href="mailto:vtk@mup.gov.rs">vtk@mup.gov.rs</a>) i svojoj banci, i pošalji nam korisničko ime na ${mejl}.</p></section>
</article>` });

/* ---------- Cloudflare Turnstile: zaštita prijave i registracije od botova ---------- */
// Ključ sajta je javan (config.js). Bez ključa se sve radi kao ranije (npr. lokalno).
const TS_KLJUC = (window.VITRINA_SUPABASE || {}).turnstileSiteKey || "";
let tsWidget = null, tsToken = null, tsSkripta = null;
const turnstileHtml = () => (TS_KLJUC ? `<div class="ts-widget" id="tsWidget"></div>` : "");
function pokreniTurnstile() {
  const el = document.getElementById("tsWidget");
  if (!TS_KLJUC || !el) return;
  tsToken = null;
  tsSkripta ||= new Promise((ok, ne) => {
    const s = document.createElement("script");
    s.src = "https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit";
    s.async = true; s.onload = ok; s.onerror = ne; document.head.append(s);
  });
  tsSkripta.then(() => {
    if (!document.body.contains(el)) return;
    tsWidget = window.turnstile.render(el, { sitekey: TS_KLJUC, appearance: "interaction-only", theme: "auto",
      callback: (t) => { tsToken = t; }, "expired-callback": () => { tsToken = null; }, "error-callback": () => { tsToken = null; } });
  }).catch(() => { tsSkripta = null; });
}
// Token za jedan zahtev ka Supabase Auth (posle upotrebe se pravi novi)
async function captchaToken() {
  if (!TS_KLJUC) return undefined;
  for (let i = 0; i < 60 && !tsToken; i++) await new Promise((r) => setTimeout(r, 250));
  if (!tsToken) throw new Error("Provera da nisi robot nije završena. Klikni na kvadratić „Verify you are human“ iznad dugmeta (ako se pojavio) ili sačekaj trenutak, pa pokušaj ponovo.");
  const t = tsToken; tsToken = null;
  try { window.turnstile?.reset(tsWidget); } catch { /* widget je uklonjen */ }
  return t;
}
