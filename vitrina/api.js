// Veza sa Supabase-om. Ako config.js nema podatke ili server nije dostupan, sajt radi u demo režimu (localStorage).
// U serverskom režimu ovaj fajl puni iste strukture koje koristi demo (OGLASI_DEMO, PRODAVCI, PROIZVODI…),
// pa ostatak aplikacije ostaje isti; menja se samo upis (ponude, oglasi, poruke, lista želja…).
"use strict";

let SERVER = null;
// Poređenje cena iz prodavnica je skriveno dok ne stignu prave prodavnice (true = vrati nazad)
const CENE_UKLJUCENE = false;
// Katalog predmeta je sklonjen sa sajta (podaci ostaju u bazi; true ga vraća)
const KATALOG_UKLJUCEN = false;
const ZAVRSENI = {}; // prodati i završeni oglasi (nisu u listama, ali se otvaraju direktno)
const ja = () => SERVER?.ime || "ti"; // korisničko ime trenutnog korisnika („ti“ u demo režimu)

// Ključevi iz store.get/set koji u serverskom režimu žive u bazi
const SERVER_KLJUCEVI = new Set(["zelje", "kolekcija", "potrage", "idem", "pratim", "serije", "blokirani", "katalog"]);

const DAN_MS = 864e5;
const isprazni = (o) => { if (Array.isArray(o)) o.length = 0; else Object.keys(o).forEach((k) => delete o[k]); };

async function serverInit() {
  const cfg = window.VITRINA_SUPABASE;
  if (!cfg?.url || !cfg?.anonKey || !window.supabase?.createClient) return;
  const sb = window.supabase.createClient(cfg.url, cfg.anonKey);
  const server = new Server(sb);
  // Sesija je u pregledaču (bez mreže), pa odmah znamo ko je prijavljen
  const { data: ses } = await sb.auth.getSession();
  const kes = server.procitajKes(ses.session?.user?.id ?? null);
  if (kes) {
    // Ponovna poseta: strana se odmah crta iz poslednjih podataka, a sveži stižu u pozadini
    SERVER = server;
    server.primeniKes(kes);
    server.pokreni().then(() => prerender()).catch((e) => {
      console.warn("Geek Srbija: osvežavanje nije uspelo", e);
      toast("Server trenutno ne odgovara. Prikazujem poslednje učitane podatke.", "close");
    });
  } else {
    try { await server.pokreni(); SERVER = server; }
    catch (e) {
      console.warn("Geek Srbija: server nije dostupan, radim u demo režimu.", e);
      window.VITRINA_SERVER_GRESKA = true;
      return;
    }
  }
  server.slusaj();
  // Supabase upozorava: u ovom callbacku se ne sme čekati na drugi poziv klijenta (zaključa se), zato setTimeout
  let poslednji = ses.session?.user?.id ?? null;
  sb.auth.onAuthStateChange((dogadjaj, sesija) => {
    // Link iz mejla za novu lozinku: otvori stranu za unos nove lozinke
    if (dogadjaj === "PASSWORD_RECOVERY") setTimeout(() => idiNa("/nova-lozinka"), 0);
    const id = sesija?.user?.id ?? null;
    if (id === poslednji) return; // osvežen token ili isti korisnik: ništa se ne menja
    poslednji = id;
    setTimeout(async () => {
      SERVER.kontakti = {}; // vidljivost telefona zavisi od prijave
      await SERVER.prijavaIzSesije();
      await Promise.all([SERVER.osveziKorisnika(), SERVER.ucitajZajednicu()]); // moderator vidi predloge, autor svoje
      SERVER.sacuvajKes();
      // nalog napravljen preko Google-a: prvo izbor korisničkog imena, gde god da se korisnik vratio
      ruta(); // ruta sama vodi novi Google nalog na izbor korisničkog imena
      obnoviPushPosleprijave();
    }, 0);
  });
}

class Server {
  constructor(sb) {
    this.sb = sb;
    this.korisnik = null; // { id, ime, grad, ... }
    this.stanje = { zelje: [], kolekcija: [], potrage: [], idem: [] };
    this.profili = {};    // ime → { recenzije, polica } kada se učita
    this.neprocitano = 0;
    this.rerenderNaBlur = false;
    this.cuvanja = {};        // oglas → koliko ljudi ga je sačuvalo
    this.katalogBrojevi = {}; // predmet iz kataloga → { imam, zelim }
  }
  get ime() { return this.korisnik?.ime; }

  /* ---------- učitavanje svega, u što manje talasa zahteva ---------- */
  async pokreni() {
    // 1. talas: ko sam (2 zahteva) i svi javni podaci, istovremeno
    await Promise.all([this.prijavaIzSesije(), this.ucitajOglase(), this.ucitajProdavce(), CENE_UKLJUCENE ? this.ucitajCene() : null, this.ucitajZajednicu(), this.ucitajKatalog()]);
    DOGADJAJI.forEach((d) => (d.mojPredlog = !!this.korisnik && d.autor === this.korisnik.id));
    // 2. talas: podaci prijavljenog korisnika (liste želja, praćenja, nepročitane poruke…)
    await this.osveziKorisnika();
    this.sacuvajKes();
  }

  // Katalog i serije koje su predložili korisnici (RLS: odobreno, plus moje i, za moderatore, sve)
  async ucitajKatalog() {
    const [{ data: ki }, { data: se }] = await Promise.all([
      this.sb.from("catalog_items").select("*").order("name"),
      this.sb.from("series").select("*").order("name"),
    ]);
    isprazni(KATALOG);
    KATALOG.push(...(ki || []).map((k) => ({ id: k.id, naziv: k.name, kat: novaKategorija(k.category), brend: k.brand || undefined, godina: k.year || undefined, broj: k.number || undefined,
      opis: k.description, slika: k.photo ? this.url(k.photo) : undefined, status: k.status, autor: k.created_by, napomena: k.review_note })));
    isprazni(SERIJE);
    SERIJE.push(...(se || []).map((s) => ({ id: s.id, naziv: s.name, kat: novaKategorija(s.category), opis: s.description, kljuc: s.keyword, od: s.num_from ?? undefined, do: s.num_to ?? undefined,
      stavke: s.items || undefined, status: s.status, autor: s.created_by, napomena: s.review_note })));
    osveziKatalog();
  }

  // Poslednji učitani podaci u pregledaču: sledeće otvaranje sajta je trenutno, bez „Učitavam…“
  static KES = "vitrina.kes2";
  sacuvajKes() {
    try {
      localStorage.setItem(Server.KES, JSON.stringify({
        t: Date.now(), korisnikId: this.korisnik?.id ?? null, korisnik: this.korisnik, stanje: this.stanje,
        neprocitano: this.neprocitano, obavNeprocitano: this.obavNeprocitano, cuvanja: this.cuvanja, katalogBrojevi: this.katalogBrojevi, dolasci: this.dolasci,
        katalog: KATALOG, serije: SERIJE, oglasi: OGLASI_DEMO, prodato: PRODATO_DEMO, prodavci: PRODAVCI, profili: PROFILI, dogadjaji: DOGADJAJI, prodajuNa: PRODAJU_NA, trazeno: TRAZENO_DEMO,
      }));
    } catch { /* pun ili zabranjen localStorage: sledeći put se samo učitava duže */ }
  }
  procitajKes(korisnikId) {
    try {
      const k = JSON.parse(localStorage.getItem(Server.KES) || "null");
      if (!k || Date.now() - k.t > 7 * DAN_MS) return null;
      if (k.korisnikId !== korisnikId) { k.korisnik = null; k.stanje = null; k.neprocitano = 0; k.obavNeprocitano = 0; } // drugi korisnik na uređaju
      return k;
    } catch { return null; }
  }
  primeniKes(k) {
    const zameni = (cilj, izvor) => { isprazni(cilj); Array.isArray(cilj) ? cilj.push(...(izvor || [])) : Object.assign(cilj, izvor || {}); };
    zameni(OGLASI_DEMO, k.oglasi); zameni(PRODATO_DEMO, k.prodato); zameni(PRODAVCI, k.prodavci); zameni(PROFILI, k.profili);
    zameni(DOGADJAJI, k.dogadjaji); zameni(PRODAJU_NA, k.prodajuNa); zameni(TRAZENO_DEMO, k.trazeno);
    zameni(KATALOG, k.katalog); zameni(SERIJE, k.serije); osveziKatalog();
    Object.values(PROFILI).forEach((p) => (p.ucitan = false)); // recenzije i police se uvek učitavaju sveže
    this.cuvanja = k.cuvanja || {}; this.katalogBrojevi = k.katalogBrojevi || {}; this.dolasci = k.dolasci || {};
    this.korisnik = k.korisnik || null;
    if (k.stanje) this.stanje = k.stanje;
    this.idemPocetno = new Set(this.stanje.idem || []);
    this.neprocitano = k.neprocitano || 0; this.obavNeprocitano = k.obavNeprocitano || 0;
  }
  // Fotografije se služe preko sopstvenog domena (/slike/…), da ih Cloudflare čuva u kešu i štedi prenos sa Supabase-a
  url(put) {
    // lokalni razvojni server nema PHP: tamo direktno iz lokalnog Supabase-a
    if (/^(localhost|127\.0\.0\.1)$/.test(location.hostname)) return this.sb.storage.from("oglasi").getPublicUrl(put).data.publicUrl;
    return location.origin + "/slike/" + String(put).split("/").map(encodeURIComponent).join("/");
  }

  // Da li je prijava preko Google-a uključena u Supabase-u (javna podešavanja; dugme se ne prikazuje dok nije)
  async googleUkljucen() {
    if (this._google !== undefined) return this._google;
    try {
      const r = await fetch(`${this.sb.supabaseUrl}/auth/v1/settings`, { headers: { apikey: this.sb.supabaseKey } });
      this._google = !!(await r.json())?.external?.google;
    } catch { this._google = false; }
    return this._google;
  }
  async prijavaGoogle(posle) {
    try { sessionStorage.setItem("gs.posle", posle || "/"); } catch { /* bez povratka na prethodnu stranu */ }
    const { error } = await this.sb.auth.signInWithOAuth({ provider: "google", options: { redirectTo: location.origin + "/" } });
    if (error) throw error;
  }
  async prijavaIzSesije() {
    const { data } = await this.sb.auth.getSession();
    const u = data.session?.user;
    if (!u) { this.korisnik = null; return; }
    const [{ data: p }, { data: st }, { data: nedeljni }, { data: priv }] = await Promise.all([
      this.sb.from("profiles").select("username, city, bio, verified, bundle_min, bundle_pct, avatar").eq("id", u.id).single(),
      this.sb.rpc("moj_status"),
      this.sb.rpc("moj_nedeljni_pregled").then((r) => r, () => ({ data: false })),
      this.sb.from("profile_private").select("full_name,phone,show_name,show_phone").eq("id", u.id).maybeSingle().then((r) => r, () => ({ data: null })),
    ]);
    this.korisnik = { id: u.id, email: u.email, ime: p?.username, avatarPut: p?.avatar || null, avatar: p?.avatar ? this.url(p.avatar) : null, googleIme: u.user_metadata?.full_name || u.user_metadata?.name || "", grad: p?.city, bio: p?.bio, proveren: p?.verified, paketMin: p?.bundle_min, paketPct: p?.bundle_pct,
      emailObavestenja: st?.[0]?.email_notifications !== false, nedeljniPregled: nedeljni === true,
      imePrezime: priv?.full_name || "", telefon: priv?.phone || "", prikaziIme: !!priv?.show_name, prikaziTelefon: !!priv?.show_phone,
      uloga: st?.[0]?.role || "user", blokiranDo: st?.[0]?.banned_until ? Date.parse(st[0].banned_until) : null, razlogBlokade: st?.[0]?.ban_reason };
  }

  /* ---------- učitavanje ---------- */

  mapirajOglas(l) {
    const o = {
      id: l.id, naslov: l.title, kat: novaKategorija(l.category), stanje: l.condition, cena: l.price, staraCena: l.old_price ?? undefined,
      prodavac: l.seller?.username, grad: l.city, razmena: l.trade, paket: l.bundle, istaknuto: l.featured, gtin: l.gtin ?? undefined,
      opis: l.description, dana: Math.max(0, Math.floor((Date.now() - Date.parse(l.created_at)) / DAN_MS)),
      slike: (l.photos || []).map((p) => this.url(p)), mala: l.thumb ? this.url(l.thumb) : undefined, status: l.status,
      pobednik: l.winner?.username, konacnaCena: l.final_price ?? undefined,
      stavke: l.items || [], dostava: l.shipping || [],
      katalog: l.catalog_id ?? undefined, ocenaStanja: l.grade ?? undefined, ponude: l.accepts_offers !== false,
      pod: l.subcategory ?? undefined, izd: l.publisher ?? undefined, izmenjeno: l.edited_at ? Date.parse(l.edited_at) : undefined,
      istice: l.expires_at ? Date.parse(l.expires_at) : undefined, osvezeno: l.bumped_at ? Date.parse(l.bumped_at) : undefined,
      svez: Date.parse(l.bumped_at || l.created_at),
      // rezervacija važi dok ne istekne (čas posle isteka je ukida i server)
      rezervacija: l.reserved_for && Date.parse(l.reserved_until) > Date.now() ? { za: l.reserved_for, do: Date.parse(l.reserved_until) } : undefined,
      minPonuda: l.min_offer ?? undefined, pregledi: l.views || 0,
      provera: l.proof_photo ? { slika: this.url(l.proof_photo), put: l.proof_photo, kad: Date.parse(l.proof_at) } : undefined,
    };
    if (l.is_auction) {
      o.licitacija = {
        kraj: Date.parse(l.ends_at), start: l.price,
        ponude: (l.bids || []).sort((a, b) => a.created_at.localeCompare(b.created_at)).map((b) => ({ ko: b.bidder?.username, iznos: b.amount, auto: !!b.automatski })),
      };
    }
    return o;
  }
  static SELECT_OGLAS = "id,title,category,condition,price,old_price,city,description,trade,bundle,featured,gtin,photos,is_auction,ends_at,status,created_at,items,shipping,catalog_id,grade,accepts_offers,thumb,subcategory,publisher,edited_at,expires_at,bumped_at,reserved_for,reserved_until,min_offer,proof_photo,proof_at,views,seller:profiles!listings_seller_id_fkey(username),bids(amount,created_at,automatski,bidder:profiles!bids_bidder_id_fkey(username)),winner:profiles!listings_winner_id_fkey(username),final_price";

  async ucitajOglase() {
    const [{ data, error }, { data: cuv }, { data: kb }, { data: prodato }] = await Promise.all([
      this.sb.from("listings").select(Server.SELECT_OGLAS).eq("status", "active").order("created_at", { ascending: false }).limit(500),
      this.sb.rpc("broj_cuvanja"),
      this.sb.rpc("katalog_brojevi"),
      // Prodato ranije: osnova za istoriju prodaja
      this.sb.from("listings").select("title,category,condition,price,final_price,ended_at,created_at").eq("status", "sold").order("created_at", { ascending: false }).limit(300),
    ]);
    if (error) throw error;
    this.cuvanja = Object.fromEntries((cuv || []).map((x) => [x.listing_id, x.n]));
    this.katalogBrojevi = Object.fromEntries((kb || []).map((x) => [x.catalog_id, { imam: x.imam, zelim: x.zelim }]));
    isprazni(OGLASI_DEMO);
    OGLASI_DEMO.push(...data.map((l) => this.mapirajOglas(l)));
    isprazni(PRODATO_DEMO);
    PRODATO_DEMO.push(...(prodato || []).map((l) => ({ naslov: l.title, kat: novaKategorija(l.category), stanje: l.condition, cena: l.final_price ?? l.price,
      dana: Math.floor((Date.now() - Date.parse(l.ended_at || l.created_at)) / DAN_MS) })));
  }
  async osveziOglas(id) {
    const { data } = await this.sb.from("listings").select(Server.SELECT_OGLAS).eq("id", id).maybeSingle();
    const i = OGLASI_DEMO.findIndex((o) => String(o.id) === String(id));
    if (data && data.status === "active") { const o = this.mapirajOglas(data); i >= 0 ? (OGLASI_DEMO[i] = o) : OGLASI_DEMO.unshift(o); delete ZAVRSENI[id]; }
    else {
      if (i >= 0) OGLASI_DEMO.splice(i, 1);
      if (data && ["sold", "ended", "paused"].includes(data.status)) ZAVRSENI[id] = this.mapirajOglas(data);
      else ZAVRSENI[id] = null; // ne postoji ili je uklonjen
    }
  }

  async ucitajProdavce() {
    const [{ data: profili }, { data: stat }] = await Promise.all([
      this.sb.from("profiles").select("id,username,city,verified,bio,created_at,bundle_min,bundle_pct,role,away_until,away_note,avatar"),
      this.sb.from("seller_stats").select("id,rating,review_count,sold_count,bought_count,buyer_rating,buyer_review_count"),
    ]);
    const s = Object.fromEntries((stat || []).map((x) => [x.id, x]));
    isprazni(PRODAVCI);
    for (const p of profili || []) {
      const pr = { id: p.id, ime: p.username, grad: p.city, avatar: p.avatar ? this.url(p.avatar) : null, od: p.role && p.role !== "user" ? 0 : Date.parse(p.created_at), ocena: s[p.id]?.rating ? +s[p.id].rating : null, prodato: s[p.id]?.sold_count || 0, kupljeno: s[p.id]?.bought_count || 0,
        recenzija: s[p.id]?.review_count || 0, clan: Date.parse(p.created_at),
        kupacOcena: s[p.id]?.buyer_rating ? +s[p.id].buyer_rating : null, kupacRecenzija: s[p.id]?.buyer_review_count || 0, uloga: p.role || "user",
        paketPopust: p.bundle_min && p.bundle_pct ? { od: p.bundle_min, pct: p.bundle_pct } : null,
        odmor: p.away_until && p.away_until >= new Date().toLocaleDateString("sv-SE") ? { do: p.away_until, poruka: p.away_note || "" } : null };
      // Proveren: ručno (administracija) ili automatski, posle dovoljno dobro ocenjenih prodaja
      pr.proveren = p.verified || automatskiProveren(pr);
      PRODAVCI[p.username] = pr;
      PROFILI[p.username] = { ...(PROFILI[p.username] || {}), clanOd: p.created_at.slice(0, 7), opis: p.bio, ucitan: !!this.profili[p.username] };
      if (!this.profili[p.username]) { PROFILI[p.username].recenzije = []; PROFILI[p.username].polica = []; }
    }
  }
  // Recenzije i polica se učitavaju tek kada se otvori profil
  ucitajProfil(ime) {
    if (this.profili[ime]) return;
    this.profili[ime] = "učitava";
    const id = PRODAVCI[ime]?.id;
    if (!id) return;
    Promise.all([
      this.sb.from("reviews").select("rating,body,created_at,listing_id,uloga,oznake,photos,reviewer:profiles!reviews_reviewer_id_fkey(username),oglas:listings(title)").eq("seller_id", id).order("created_at", { ascending: false }),
      this.sb.rpc("javna_polica", { p_user: id }),
      this.sb.rpc("broj_pratilaca", { p_seller: id }),
    ]).then(([{ data: r }, { data: pol }, { data: prat }]) => {
      this.profili[ime] = true;
      PROFILI[ime] = { ...(PROFILI[ime] || {}), ucitan: true, pratilaca: prat || 0,
        recenzije: (r || []).map((x) => ({ ko: x.reviewer?.username, ocena: x.rating, tekst: x.body, kupovina: x.oglas?.title, potvrdjena: !!x.listing_id, uloga: x.uloga || "prodavac", oznake: x.oznake || [], slike: x.photos || [], dana: Math.floor((Date.now() - Date.parse(x.created_at)) / DAN_MS) })),
        polica: (pol || []).map((x) => ({ naziv: x.name, kat: novaKategorija(x.category), stanje: x.condition, slika: x.photo || undefined, izvorSlike: x.photo_source || undefined })) };
      if (trenutna().startsWith("/prodavac/")) prerender();
    });
  }

  async ucitajCene() {
    const od = new Date(Date.now() - 90 * DAN_MS).toISOString().slice(0, 10);
    const [{ data: shops }, { data: prods }, { data: offers }, { data: ist }] = await Promise.all([
      this.sb.from("shops").select("*"),
      this.sb.from("products").select("*"),
      this.sb.from("offers").select("*"),
      this.sb.from("price_history").select("product_id,day,min_price").gte("day", od).order("day").limit(20000),
    ]);
    isprazni(PRODAVNICE);
    (shops || []).forEach((s) => (PRODAVNICE[s.id] = { id: s.id, naziv: s.name, grad: s.city, sajt: s.site, dostava: s.shipping, besplatnaOd: s.free_from }));
    isprazni(PROIZVODI);
    for (const p of prods || []) {
      const ponude = (offers || []).filter((o) => o.product_id === p.id).map((o) => ({ prodavnica: o.shop_id, naslov: o.title, cena: o.price, staraCena: o.old_price, dostupnost: o.availability, link: o.link }));
      if (ponude.length) PROIZVODI.push({ id: p.id, naziv: p.name, kat: novaKategorija(p.category), brend: p.brand, gtin: p.gtin, ponude: ponude.sort((a, b) => a.cena - b.cena) });
    }
    isprazni(CENE_ISTORIJA);
    (ist || []).forEach((h) => (CENE_ISTORIJA[h.product_id] ||= []).push([h.day, h.min_price]));
    const najnovije = (prods || []).map((p) => p.updated_at).sort().at(-1);
    if (najnovije) CENE_AZURIRANO = najnovije;
  }

  async ucitajZajednicu() {
    const [{ data: tr }, { data: ev }, { data: br }, { data: es }, { data: el }] = await Promise.all([
      this.sb.rpc("sta_drugi_traze"),
      this.sb.from("events").select("*").order("starts_at"),
      this.sb.rpc("broj_dolazaka"),
      this.sb.from("event_sellers").select("event_id,day,note,seller:profiles!event_sellers_user_id_fkey(username)"),
      this.sb.from("event_listings").select("event_id,day,listing_id").then((r) => r, () => ({ data: [] })),
    ]);
    isprazni(TRAZENO_DEMO);
    TRAZENO_DEMO.push(...(tr || []).map((t) => ({ ko: t.username, moja: t.username === this.ime, pojam: t.term, kat: novaKategorija(t.category), maxCena: t.max_price, grad: t.city || "", dana: Math.floor((Date.now() - Date.parse(t.created_at)) / DAN_MS) })));
    // Broj dolazaka po terminu: „id“ za jednokratne, „id~YYYY-MM-DD“ za termine događaja koji se ponavljaju
    this.dolasci = Object.fromEntries((br || []).map((x) => [x.day ? `${x.event_id}~${x.day}` : x.event_id, x.going]));
    this.idemPocetno = new Set(this.stanje.idem || []); // ovi dolasci su već u brojevima iz baze
    isprazni(PRODAJU_NA);
    PRODAJU_NA.push(...(es || []).map((x) => ({ dogadjaj: x.event_id, dan: x.day, ime: x.seller?.username, napomena: x.note })).filter((x) => x.ime));
    isprazni(NOSI_NA);
    NOSI_NA.push(...(el || []).map((x) => ({ dogadjaj: x.event_id, dan: x.day, oglas: x.listing_id })));
    const lok = (iso) => new Date(iso).toLocaleString("sv-SE", { timeZone: "Europe/Belgrade" }).slice(0, 16).replace(" ", "T");
    isprazni(DOGADJAJI);
    DOGADJAJI.push(...(ev || []).map((e) => ({ id: e.id, naziv: e.title, tip: e.kind, grad: e.city, mesto: e.venue, pocetak: lok(e.starts_at), kraj: lok(e.ends_at), opis: cistTekst(e.description),
      ide: e.base_going, status: e.status, izvor: e.source, organizator: e.organizer, link: e.link, ponavljanje: e.recurrence, napomena: e.review_note,
      autor: e.created_by, mojPredlog: !!this.korisnik && e.created_by === this.korisnik.id })));
  }

  async osveziKorisnika() {
    if (!this.korisnik) { this.stanje = { zelje: [], kolekcija: [], potrage: [], idem: [], pratim: [], serije: {}, blokirani: [], katalog: {} }; this.neprocitano = 0; return; }
    const neprocitane = this.brojNeprocitanih();
    const [{ data: fav }, { data: kol }, { data: pot }, { data: idem }, { data: prat }, { data: ser }, { data: blk }, { data: kat_ }] = await Promise.all([
      this.sb.from("favorites").select("listing_id"),
      this.sb.from("collection_items").select("*").order("created_at"),
      this.sb.from("saved_searches").select("*").order("created_at", { ascending: false }),
      this.sb.from("event_attendees").select("event_id,day"),
      this.sb.from("follows").select("seller:profiles!follows_seller_id_fkey(username)"),
      this.sb.from("series_progress").select("series_id,have,dupes,public"),
      this.sb.from("blocks").select("blocked:profiles!blocks_blocked_id_fkey(username)"),
      this.sb.from("catalog_marks").select("catalog_id,kind"),
    ]);
    this.stanje = {
      zelje: (fav || []).map((f) => f.listing_id),
      kolekcija: (kol || []).map((k) => ({ id: k.id, naziv: k.name, kat: novaKategorija(k.category), stanje: k.condition, nabavna: k.purchase_price, javno: k.public, slika: k.photo || undefined, izvorSlike: k.photo_source || undefined })),
      potrage: (pot || []).map((t) => ({ id: t.id, pojam: t.term, kat: novaKategorija(t.category) || "", maxCena: t.max_price, prodavnice: t.include_shops, javno: t.public, vidjeno: t.seen || [] })),
      idem: (idem || []).map((x) => (x.day ? `${x.event_id}~${x.day}` : x.event_id)),
      pratim: (prat || []).map((x) => x.seller?.username).filter(Boolean),
      serije: Object.fromEntries((ser || []).map((x) => [x.series_id, { have: x.have, dupes: x.dupes || [], javno: x.public }])),
      blokirani: (blk || []).map((x) => x.blocked?.username).filter(Boolean),
      katalog: { imam: (kat_ || []).filter((x) => x.kind === "imam").map((x) => x.catalog_id), zelim: (kat_ || []).filter((x) => x.kind === "zelim").map((x) => x.catalog_id) },
    };
    // Brojevi dolazaka iz baze već uključuju mene; dogadjaji.js to oduzima pa dodaje prema trenutnom izboru
    this.idemPocetno = new Set(this.stanje.idem);
    await neprocitane;
  }

  /* ---------- upis preko store.set ---------- */
  // Kopija, jer aplikacija menja niz na mestu pa ga vraća u set(); bez kopije razlika bi bila prazna
  get(key, fb) { const v = this.stanje[key]; return v === undefined ? fb : typeof structuredClone === "function" ? structuredClone(v) : JSON.parse(JSON.stringify(v)); } // stariji Safari nema structuredClone
  set(key, novo) {
    if (!this.korisnik) { traziPrijavu(); return; }
    const staro = this.stanje[key] || [];
    this.stanje[key] = novo;
    this.sinhronizuj(key, staro, novo).catch((e) => {
      toast("Čuvanje nije uspelo: " + porukaGreske(e), "close");
      this.osveziKorisnika().then(prerender);
    });
  }
  async sinhronizuj(key, staro, novo) {
    const sb = this.sb, uid = this.korisnik.id;
    const id = (x) => (typeof x === "object" ? x.id : x);
    const ok = (r) => { if (r.error) throw r.error; };
    if (key === "katalog") {
      for (const vrsta of ["imam", "zelim"]) {
        const pre = new Set(staro[vrsta] || []), posle = new Set(novo[vrsta] || []);
        for (const x of posle) if (!pre.has(x)) ok(await sb.from("catalog_marks").insert({ user_id: uid, catalog_id: x, kind: vrsta }));
        for (const x of pre) if (!posle.has(x)) ok(await sb.from("catalog_marks").delete().eq("catalog_id", x).eq("kind", vrsta));
      }
      return;
    }
    if (key === "serije") {
      for (const [sid, v] of Object.entries(novo)) {
        const st = Array.isArray(v) ? { have: v, dupes: [], javno: true } : v;
        if (JSON.stringify(staro[sid] || null) !== JSON.stringify(v)) ok(await sb.from("series_progress").upsert({ user_id: uid, series_id: sid, have: st.have || [], dupes: st.dupes || [], public: st.javno !== false, updated_at: new Date().toISOString() }));
      }
      return;
    }
    const stariId = new Set(staro.map(id)), noviId = new Set(novo.map(id));
    const dodato = novo.filter((x) => !stariId.has(id(x))), uklonjeno = staro.filter((x) => !noviId.has(id(x)));
    if (key === "blokirani") {
      for (const x of dodato) ok(await sb.from("blocks").insert({ blocker_id: uid, blocked_id: PRODAVCI[x].id }));
      for (const x of uklonjeno) ok(await sb.from("blocks").delete().eq("blocked_id", PRODAVCI[x].id));
    } else if (key === "pratim") {
      for (const x of dodato) ok(await sb.from("follows").insert({ follower_id: uid, seller_id: PRODAVCI[x].id }));
      for (const x of uklonjeno) ok(await sb.from("follows").delete().eq("seller_id", PRODAVCI[x].id));
    } else if (key === "zelje") {
      for (const x of dodato) ok(await sb.from("favorites").insert({ user_id: uid, listing_id: x }));
      for (const x of uklonjeno) ok(await sb.from("favorites").delete().eq("listing_id", x));
    } else if (key === "kolekcija") {
      // jedan zahtev za sve nove (uvoz police može da doda stotine predmeta odjednom)
      for (let i = 0; i < dodato.length; i += 200)
        ok(await sb.from("collection_items").insert(dodato.slice(i, i + 200).map((s) => ({ id: s.id, name: s.naziv, category: s.kat, condition: s.stanje, purchase_price: s.nabavna ?? null, public: s.javno ?? true,
          photo: s.slika || null, photo_source: s.izvorSlike || null }))));
      for (const s of uklonjeno) {
        ok(await sb.from("collection_items").delete().eq("id", s.id));
        if (s.izvorSlike === "svoja" && this.putanjaSlike(s.slika)) await sb.storage.from("oglasi").remove([this.putanjaSlike(s.slika)]).catch(() => {});
      }
      // posle dodavanja: slike za nove predmete (u pozadini)
      if (dodato.length && typeof dopuniSlikePolice === "function") setTimeout(dopuniSlikePolice, 300);
    } else if (key === "potrage") {
      for (const t of dodato) ok(await sb.from("saved_searches").insert({ id: t.id, term: t.pojam, category: t.kat || null, max_price: t.maxCena, include_shops: t.prodavnice, public: !!t.javno, seen: t.vidjeno }));
      for (const t of uklonjeno) ok(await sb.from("saved_searches").delete().eq("id", t.id));
      for (const t of novo) {
        const pre = staro.find((x) => x.id === t.id);
        if (pre && JSON.stringify(pre.vidjeno) !== JSON.stringify(t.vidjeno)) ok(await sb.from("saved_searches").update({ seen: t.vidjeno }).eq("id", t.id));
      }
    } else if (key === "idem") {
      for (const x of dodato) { const [ev, dan] = x.split("~"); ok(await sb.from("event_attendees").insert({ event_id: ev, day: dan || null })); }
      for (const x of uklonjeno) { const [ev, dan] = x.split("~"); let q = sb.from("event_attendees").delete().eq("event_id", ev); q = dan ? q.eq("day", dan) : q.is("day", null); ok(await q); }
    }
  }

  /* ---------- radnje ---------- */
  async licitiraj(id, iznos) {
    const { data, error } = await this.sb.rpc("licitiraj", { p_listing: +id, p_amount: iznos });
    if (error) throw error;
    await this.osveziOglas(id);
    return data[0];
  }

  async objavi(o, slike) {
    const red = {
      seller_id: this.korisnik.id, title: o.naslov, category: o.kat, condition: o.stanje, price: o.licitacija ? o.licitacija.start : o.cena,
      city: o.grad, description: o.opis, trade: o.razmena, bundle: o.paket, is_auction: !!o.licitacija,
      items: o.stavke || [], shipping: o.dostava || [],
      catalog_id: o.katalog || null, grade: o.ocenaStanja || null, accepts_offers: o.ponude !== false,
      min_offer: o.ponude !== false && !o.licitacija && o.minPonuda ? o.minPonuda : null,
      subcategory: PODKATEGORIJE[o.kat] ? o.pod || null : null,
      publisher: IZDAVACI[o.kat] ? o.izd || null : null,
      ends_at: o.licitacija ? new Date(o.licitacija.kraj).toISOString() : null,
    };
    const { data, error } = await this.sb.from("listings").insert(red).select("id").single();
    if (error) throw error;
    try { await this.otpremiSlikeOglasa(data.id, slike); }
    catch (e) {
      // Fotografije nisu otpremljene: oglas bez njih se sklanja, da ne ostane polovičan na sajtu
      await this.sb.from("listings").update({ status: "removed" }).eq("id", data.id).then(() => {}, () => {});
      throw e;
    }
    await this.osveziOglas(data.id);
    return data.id;
  }

  async otpremiSlikeOglasa(id, slike) {
    const data = { id };
    const putanje = [];
    for (const [i, src] of slike.entries()) {
      const blob = uBlob(src);
      const put = `${this.korisnik.id}/${data.id}/${i + 1}-${Date.now()}.jpg`;
      const up = await this.sb.storage.from("oglasi").upload(put, blob, { contentType: "image/jpeg" });
      if (up.error) throw up.error;
      putanje.push(put);
    }
    let mala = null;
    if (slike.length) {
      // Mala verzija prve fotografije za kartice (ako ne uspe, kartica koristi punu)
      try {
        const m = await smanjiSliku(uBlob(slike[0]), 400, 0.78);
        const put = `${this.korisnik.id}/${data.id}/mala-${Date.now()}.jpg`;
        const up = await this.sb.storage.from("oglasi").upload(put, uBlob(m), { contentType: "image/jpeg" });
        if (!up.error) mala = put;
      } catch { /* bez male slike */ }
    }
    if (putanje.length) {
      const otisci = await otisciSlika(slike).catch(() => []);
      const { error: e2 } = await this.sb.from("listings").update({ photos: putanje, photo_hashes: otisci, thumb: mala }).eq("id", data.id);
      if (e2) throw e2;
    }
  }

  // Prvo fotografije oglasa (Storage), pa nalog i svi podaci u bazi
  async obrisiNalog(potvrda) {
    const { data: oglasi, error } = await this.sb.from("listings").select("photos,thumb").eq("seller_id", this.korisnik.id);
    if (error) throw error;
    const putanje = (oglasi || []).flatMap((o) => [...(o.photos || []), ...(o.thumb ? [o.thumb] : [])]).filter((p) => p.startsWith(this.korisnik.id + "/"));
    for (let i = 0; i < putanje.length; i += 100) {
      const { error: e } = await this.sb.storage.from("oglasi").remove(putanje.slice(i, i + 100));
      if (e) throw e;   // fajl koji je već obrisan se tiho preskače
    }
    const { error: e2 } = await this.sb.rpc("obrisi_nalog", { p_potvrda: potvrda });
    if (e2) throw e2;
    await this.sb.auth.signOut({ scope: "local" }).catch(() => {});
    location.reload();
  }

  async promeniStatus(id, status) {
    const { error } = await this.sb.from("listings").update({ status }).eq("id", id);
    if (error) throw error;
    await this.osveziOglas(id);
  }

  // Direktna poruka kolekcionaru, bez oglasa (npr. dogovor o razmeni duplikata)
  async pisiKorisniku(ime, tekst) {
    const id = PRODAVCI[ime]?.id;
    if (!id) throw new Error("Korisnik ne postoji");
    const conv = await this.rpc("razgovor_sa_korisnikom", { p_user: id });
    const r = await this.sb.from("messages").insert({ conversation_id: conv, sender_id: this.korisnik.id, body: tekst });
    if (r.error) throw r.error;
    return conv;
  }
  // Slika predmeta u katalogu: smanjena u pregledaču, u fasciklu korisnika
  // Profilna slika: kvadrat do 400 px, u korisnikovoj fascikli; stara se briše
  async postaviAvatar(dataUrl) {
    const put = `${this.korisnik.id}/avatar/${Date.now()}.jpg`, stara = this.korisnik.avatarPut;
    const up = await this.sb.storage.from("oglasi").upload(put, uBlob(dataUrl), { contentType: "image/jpeg" });
    if (up.error) throw up.error;
    const { error } = await this.sb.from("profiles").update({ avatar: put }).eq("id", this.korisnik.id);
    if (error) { await this.sb.storage.from("oglasi").remove([put]); throw error; }
    if (stara) this.sb.storage.from("oglasi").remove([stara]).then(() => {}, () => {});
    await this.prijavaIzSesije(); await this.ucitajProdavce();
  }
  async ukloniAvatar() {
    const stara = this.korisnik.avatarPut;
    const { error } = await this.sb.from("profiles").update({ avatar: null }).eq("id", this.korisnik.id);
    if (error) throw error;
    if (stara) this.sb.storage.from("oglasi").remove([stara]).then(() => {}, () => {});
    await this.prijavaIzSesije(); await this.ucitajProdavce();
  }
  async otpremiSlikuKataloga(dataUrl) {
    const blob = uBlob(dataUrl);
    const put = `${this.korisnik.id}/katalog/${Date.now()}.jpg`;
    const up = await this.sb.storage.from("oglasi").upload(put, blob, { contentType: "image/jpeg" });
    if (up.error) throw up.error;
    return put;
  }

  async posaljiPoruku(oglasId, tekst, vrsta = "text", payload = null) {
    const { data: conv, error } = await this.sb.rpc("razgovor_za_oglas", { p_listing: +idOglasa(oglasId) });
    if (error) throw error;
    const r = await this.sb.from("messages").insert({ conversation_id: conv, sender_id: this.korisnik.id, body: tekst, kind: vrsta, payload });
    if (r.error) throw r.error;
    return conv;
  }
  async odgovori(convId, tekst) {
    const r = await this.sb.from("messages").insert({ conversation_id: +convId, sender_id: this.korisnik.id, body: tekst });
    if (r.error) throw r.error;
  }
  async razgovori() {
    const { data, error } = await this.sb.from("conversations")
      .select("id,listing_id,buyer_id,seller_id,created_at,listing:listings(id,title,category,photos,thumb,status,price,final_price),buyer:profiles!conversations_buyer_id_fkey(username),seller:profiles!conversations_seller_id_fkey(username),messages(id,body,kind,payload,sender_id,read_at,created_at)")
      .order("created_at", { ascending: false });
    if (error) throw error;
    return data.map((c) => {
      const poruke = (c.messages || []).sort((a, b) => a.created_at.localeCompare(b.created_at));
      return { ...c, poruke, sagovornik: c.buyer_id === this.korisnik.id ? c.seller?.username : c.buyer?.username,
        poslednja: poruke.at(-1), neprocitano: poruke.filter((m) => m.sender_id !== this.korisnik.id && !m.read_at).length };
    }).sort((a, b) => (b.poslednja?.created_at || b.created_at).localeCompare(a.poslednja?.created_at || a.created_at));
  }
  async oznaciProcitano(convId) {
    const sad = new Date().toISOString();
    await this.sb.from("messages").update({ read_at: sad }).eq("conversation_id", convId).or(`sender_id.is.null,sender_id.neq.${this.korisnik.id}`).is("read_at", null);
    // Pročitana poruka ne treba da stigne i e-mailom
    await this.sb.from("notifications").update({ read_at: sad }).in("kind", ["nova_poruka", "pobeda", "prodato", "dogovor", "rezervisano"]).eq("payload->>razgovor", String(convId)).is("read_at", null);
    await this.brojNeprocitanih();
  }
  async brojNeprocitanih() {
    if (!this.korisnik) { this.neprocitano = 0; this.obavNeprocitano = 0; return; }
    const [{ count }, { count: obav }] = await Promise.all([
      this.sb.from("messages").select("id", { count: "exact", head: true }).or(`sender_id.is.null,sender_id.neq.${this.korisnik.id}`).is("read_at", null),
      this.sb.from("notifications").select("id", { count: "exact", head: true }).is("read_at", null),
    ]);
    this.neprocitano = count || 0;
    this.obavNeprocitano = obav || 0;
    osveziBrojPoruka();
    osveziObavestenja();
  }
  async obavestenja() {
    const { data, error } = await this.sb.from("notifications").select("*").order("created_at", { ascending: false }).limit(50);
    if (error) throw error;
    return data;
  }
  async procitajObavestenja() {
    await this.sb.from("notifications").update({ read_at: new Date().toISOString() }).is("read_at", null);
    this.obavNeprocitano = 0;
    osveziObavestenja();
  }
  async ponovoLicitacija(id, dana) {
    const { error } = await this.sb.rpc("ponovo_licitacija", { p_listing: +id, p_dana: dana });
    if (error) throw error;
    await this.osveziOglas(id);
  }

  // Ocena se daje za svaku kupovinu (oglas), ne jednom zauvek po prodavcu
  // uloga: u kojoj ulozi ocenjujem korisnika ('prodavac' kad sam kupio od njega, 'kupac' kad sam mu prodao)
  async recenzija(prodavacIme, ocena, tekst, oglas, uloga = "prodavac", oznake = [], slike = []) {
    const { error } = await this.sb.from("reviews").insert({ seller_id: PRODAVCI[prodavacIme].id, reviewer_id: this.korisnik.id, rating: ocena, body: tekst, listing_id: oglas, uloga, oznake, photos: slike });
    if (error) throw error;
    delete this.profili[prodavacIme];
    await this.ucitajProdavce();
  }

  // Javni kontakt prodavca (ime i telefon samo ako ih je on izabrao da prikaže; telefon samo prijavljenima)
  kontakt(ime) {
    this.kontakti ||= {};
    if (!ime || ime in this.kontakti) return this.kontakti[ime] || null;
    this.kontakti[ime] = null;
    this.sb.rpc("javni_kontakt", { p_username: ime }).then(({ data }) => {
      const k = data?.[0];
      this.kontakti[ime] = k ? { ime: k.ime || "", telefon: k.telefon || "", imaTelefon: !!k.ima_telefon } : { ime: "", telefon: "", imaTelefon: false };
      if (k && (k.ime || k.ima_telefon)) prerender();
    }, () => {});
    return null;
  }

  // Putanja u skladištu iz javnog URL-a fotografije
  putanjaSlike(url) {
    const u = String(url), i = u.indexOf("/object/public/oglasi/"), j = u.indexOf("/slike/");
    return i >= 0 ? decodeURIComponent(u.slice(i + 22).split("?")[0]) : j >= 0 ? decodeURIComponent(u.slice(j + 7).split("?")[0]) : null;
  }

  // Fotografije posle izmene oglasa: zadržane ostaju, nove se otpremaju, uklonjene se brišu iz skladišta,
  // mala slika se pravi iznova ako se promenila naslovna. `slike` su URL-ovi postojećih ili data URL-ovi novih.
  async sacuvajSlikeOglasa(id, slike, stare, staraMala) {
    const uid = this.korisnik.id, putanje = [];
    for (const [i, src] of slike.entries()) {
      const postojeca = String(src).startsWith("data:") ? null : this.putanjaSlike(src);
      if (postojeca) { putanje.push(postojeca); continue; }
      const put = `${uid}/${id}/${i + 1}-${Date.now()}.jpg`;
      const up = await this.sb.storage.from("oglasi").upload(put, uBlob(src), { contentType: "image/jpeg" });
      if (up.error) throw up.error;
      putanje.push(put);
    }
    // za otiske i malu sliku trebaju data URL-ovi (postojeće se preuzimaju iz skladišta)
    const kaoData = async (src) => String(src).startsWith("data:") ? src
      : await fetch(src).then((r) => r.blob()).then((b) => new Promise((ok) => { const fr = new FileReader(); fr.onload = () => ok(fr.result); fr.readAsDataURL(b); }));
    let mala = staraMala || null;
    if (putanje[0] !== stare[0] || !mala) {
      mala = null;
      if (slike.length) try {
        const m = await smanjiSliku(uBlob(await kaoData(slike[0])), 400, 0.78);
        const put = `${uid}/${id}/mala-${Date.now()}.jpg`;
        const up = await this.sb.storage.from("oglasi").upload(put, uBlob(m), { contentType: "image/jpeg" });
        if (!up.error) mala = put;
      } catch { /* bez male slike */ }
    }
    const otisci = await Promise.all(slike.map(kaoData)).then(otisciSlika).catch(() => []);
    const { error } = await this.sb.from("listings").update({ photos: putanje, photo_hashes: otisci, thumb: mala }).eq("id", id);
    if (error) throw error;
    const visak = [...stare.filter((p) => !putanje.includes(p)), ...(staraMala && staraMala !== mala ? [staraMala] : [])];
    if (visak.length) await this.sb.storage.from("oglasi").remove(visak).catch(() => {});
  }

  // „Osveži i produži“: oglas ide na vrh liste „Novo“ i važi još 60 dana (jednom u 7 dana)
  async osveziOglasNaVrh(id) {
    const { error } = await this.sb.rpc("osvezi_oglas", { p_id: +id });
    if (error) throw error;
    await this.osveziOglas(id);
  }

  // Koliko brzo prodavac obično odgovara (medijana u minutima, poslednjih 90 dana, bar 3 razgovora)
  vremeOdgovora(ime) {
    this.odgovori_ ||= {};
    if (!ime || ime in this.odgovori_) return this.odgovori_[ime] ?? null;
    this.odgovori_[ime] = null;
    this.sb.rpc("vreme_odgovora", { p_username: ime }).then(({ data }) => {
      const m = data?.[0]?.minuta;
      if (m != null) { this.odgovori_[ime] = m; prerender(); }
    }, () => {});
    return null;
  }

  // Fotografija u poruci: privatno skladište „poruke“, vide je samo učesnici razgovora
  async posaljiSlikuUPoruci(convId, dataUrl) {
    const put = `${convId}/${this.korisnik.id}/${Date.now()}.jpg`;
    const up = await this.sb.storage.from("poruke").upload(put, uBlob(dataUrl), { contentType: "image/jpeg" });
    if (up.error) throw up.error;
    const r = await this.sb.from("messages").insert({ conversation_id: +convId, sender_id: this.korisnik.id, body: "📷 Fotografija", kind: "slika", payload: { put } });
    if (r.error) throw r.error;
  }
  async adresaSlikePoruke(put) {
    this.slikePoruka ||= {};
    if (this.slikePoruka[put]) return this.slikePoruka[put];
    const { data, error } = await this.sb.storage.from("poruke").createSignedUrl(put, 3600);
    if (error) throw error;
    return (this.slikePoruka[put] = data.signedUrl);
  }

  // Izmena sopstvenog oglasa (baza beleži datum izmene)
  // Slika predmeta na polici (url sa drugog sajta ili svoja fotografija); izvor „nema“ = pretraga ništa nije našla
  async postaviSlikuPolice(id, url, izvor) {
    const s = (this.stanje.kolekcija || []).find((x) => x.id === id);
    const { error } = await this.sb.from("collection_items").update({ photo: url, photo_source: izvor || null }).eq("id", id);
    if (error) throw error;
    const stara = s?.izvorSlike === "svoja" ? this.putanjaSlike(s.slika) : null;
    if (s) { s.slika = url || undefined; s.izvorSlike = izvor || undefined; }
    if (stara && stara !== this.putanjaSlike(url || "")) await this.sb.storage.from("oglasi").remove([stara]).catch(() => {});
  }
  async otpremiSlikuPolice(id, dataUrl) {
    const put = `${this.korisnik.id}/polica/${String(id).replace(/[^A-Za-z0-9_-]/g, "")}-${Date.now()}.jpg`;
    const up = await this.sb.storage.from("oglasi").upload(put, uBlob(dataUrl), { contentType: "image/jpeg" });
    if (up.error) throw up.error;
    await this.postaviSlikuPolice(id, this.url(put), "svoja");
  }

  // Fotografija za proveru: predmet sa papirićem (korisničko ime i datum); vreme beleži server
  async postaviProveru(id, dataUrl, stara) {
    let put = null;
    if (dataUrl) {
      put = `${this.korisnik.id}/${id}/provera-${Date.now()}.jpg`;
      const up = await this.sb.storage.from("oglasi").upload(put, uBlob(dataUrl), { contentType: "image/jpeg" });
      if (up.error) throw up.error;
    }
    const { error } = await this.sb.rpc("postavi_proveru", { p_id: +id, p_put: put });
    if (error) throw error;
    if (stara) await this.sb.storage.from("oglasi").remove([stara]).catch(() => {});
    await this.osveziOglas(id);
  }

  async izmeniOglas(id, polja) {
    const { error } = await this.sb.from("listings").update(polja).eq("id", id);
    if (error) throw error;
    await this.osveziOglas(id);
  }

  async sacuvajProfil(polja, nedeljni, privatno) {
    if (Object.keys(polja).length) { const { error } = await this.sb.from("profiles").update(polja).eq("id", this.korisnik.id); if (error) throw error; }
    if (privatno) {
      const r = await this.sb.from("profile_private").upsert({ id: this.korisnik.id, ...privatno, updated_at: new Date().toISOString() });
      if (r.error) throw r.error;
      delete this.kontakti?.[this.korisnik.ime];
    }
    if (typeof nedeljni === "boolean") { const r = await this.sb.rpc("postavi_nedeljni_pregled", { p_ukljuci: nedeljni }); if (r.error) throw r.error; }
    await this.prijavaIzSesije();
    await this.ucitajProdavce();
  }

  get moderator() { return ["moderator", "admin"].includes(this.korisnik?.uloga); }
  get admin() { return this.korisnik?.uloga === "admin"; }
  get blokiran() { return this.korisnik?.blokiranDo > Date.now(); }

  /* ---------- prijave i moderacija ---------- */
  async prijavi(cilj, razlog, detalji) {
    const { error } = await this.sb.from("reports").insert({ reporter_id: this.korisnik.id, ...cilj, reason: razlog, details: detalji });
    if (error) throw error;
  }
  async mojiSviOglasi() {
    const { data, error } = await this.sb.from("listings").select("id,title,status,removed_reason,price,final_price,is_auction,ends_at,created_at,edited_at,expires_at,bumped_at,category,subcategory,photos,thumb,views").eq("seller_id", this.korisnik.id).order("created_at", { ascending: false });
    if (error) throw error;
    return data;
  }
  async rpc(ime, args) {
    const { data, error } = await this.sb.rpc(ime, args);
    if (error) throw error;
    return data;
  }

  /* ---------- realtime ---------- */
  slusaj() {
    this.sb.channel("vitrina")
      .on("postgres_changes", { event: "INSERT", schema: "public", table: "bids" }, async (p) => {
        await this.osveziOglas(p.new.listing_id);
        prerender();
      })
      .on("postgres_changes", { event: "*", schema: "public", table: "listings" }, async (p) => {
        await this.osveziOglas(p.new?.id ?? p.old?.id);
        prerender();
      })
      .on("postgres_changes", { event: "INSERT", schema: "public", table: "notifications" }, async (p) => {
        const t = { nadmasen: "Neko je ponudio više od tebe", pobeda: "Pobedio si na licitaciji", prodato: "Tvoja licitacija je završena", bez_ponuda: "Licitacija je završena bez ponuda",
          istice: "Licitacija koju pratiš uskoro ističe", trazim: "Pojavilo se nešto što tražiš", nova_ponuda: "Nova ponuda na tvom oglasu", pracenje: "Novi oglas prodavca kog pratiš",
          pojeftinilo: "Pojeftinio je oglas koji pratiš", istek: "Tvoj oglas uskoro ističe", oceni: "Oceni prodavca", dogadjaj: `@${p.new.payload?.prodavac} dolazi da prodaje`, podsetnik: "Sutra je događaj na koji ideš", ponuda: { prihvati: "Ponuda je prihvaćena", odbij: "Ponuda je odbijena" }[p.new.payload?.odluka] || "Odgovor na ponudu" }[p.new.kind];
        if (t) toast(`${t}: ${p.new.payload?.naslov || ""}`, "bell");
        await this.brojNeprocitanih();
        if (trenutna().startsWith("/obavestenja")) prerender();
      })
      .on("postgres_changes", { event: "UPDATE", schema: "public", table: "messages" }, (p) => {
        if (p.new?.read_at && p.new.sender_id === this.korisnik?.id) procitanoUzivo(p.new);
      })
      .on("postgres_changes", { event: "INSERT", schema: "public", table: "messages" }, async (p) => {
        if (p.new?.sender_id !== this.korisnik?.id) sakrijKuca(p.new?.conversation_id);
        await this.brojNeprocitanih();
        if (trenutna().startsWith("/poruke")) otvoriRazgovor(trenutna().split("/")[2]);
      })
      .subscribe();
  }
}

// Ponovo nacrtaj stranu, ali ne dok korisnik kuca (da ne izgubi unos)
function prerender() {
  const a = document.activeElement;
  if (a && a.closest("#app, #modal") && /^(INPUT|TEXTAREA|SELECT)$/.test(a.tagName)) {
    if (!SERVER.rerenderNaBlur) { SERVER.rerenderNaBlur = true; a.addEventListener("blur", () => { SERVER.rerenderNaBlur = false; prerender(); }, { once: true }); }
    return;
  }
  if (!$("#modal").hidden) return;
  const y = scrollY; ruta(); scrollTo(0, y);
}

// data:-URL fotografije → Blob, bez fetch-a (CSP sajta ne dozvoljava fetch na data: adrese)
function uBlob(dataUrl) {
  const [glava, telo] = String(dataUrl).split(",");
  const tip = (glava.match(/^data:([^;,]+)/) || [])[1] || "image/jpeg";
  const bin = /;base64/.test(glava) ? atob(telo) : decodeURIComponent(telo);
  const bajti = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bajti[i] = bin.charCodeAt(i);
  return new Blob([bajti], { type: tip });
}

// Tekst bez HTML oznaka i sa dekodiranim znakovima (&hellip; → …), npr. za uvezene opise događaja
function cistTekst(s) {
  if (!s || !/[<&]|\\n/.test(s)) return s || "";
  return (new DOMParser().parseFromString(String(s).replace(/\\n/g, "\n").replace(/<(br|\/p|\/li)[^>]*>/gi, "\n"), "text/html").body.textContent || "").trim();
}

function porukaGreske(e) {
  const m = e?.message || String(e);
  if (/Invalid login credentials/i.test(m)) return "Pogrešan e-mail ili lozinka.";
  if (/already registered/i.test(m)) return "Nalog sa ovim e-mailom već postoji.";
  if (/row-level security/i.test(m)) return "Nemaš dozvolu za ovu radnju.";
  if (/Password should be/i.test(m)) return "Lozinka mora imati bar 6 znakova.";
  if (/Failed to fetch|NetworkError/i.test(m)) return "Server nije dostupan. Proveri internet vezu.";
  if (/captcha/i.test(m)) return "Provera da nisi robot nije prošla. Sačekaj da se kvadratić iznad dugmeta označi (ili klikni na njega) i pokušaj ponovo.";
  if (/rate limit|too many requests/i.test(m)) return "Previše pokušaja za kratko vreme. Sačekaj minut i probaj ponovo.";
  if (/Email not confirmed/i.test(m)) return "E-mail još nije potvrđen. Klikni na link koji smo ti poslali.";
  // tehničke poruke servera na engleskom; naše poruke iz baze su već na srpskom
  if (/violates|duplicate key|null value|invalid input|does not exist|permission denied|timeout|JWT|unexpected|schema cache|Bad Request|Internal Server/i.test(m)) { console.error(e); return "Nešto nije u redu na serveru. Pokušaj ponovo za koji minut."; }
  return m;
}

// Posle prijave se započeta radnja (poruka, ponuda, razmena) sama ponovo otvara na istom oglasu.
// Zove se posle trebaPrijava(), pa je oglas već u adresi prijave (?posle=)
function zapamtiRadnju(sel) { try { sessionStorage.setItem("gs.radnja", JSON.stringify({ sel, oglas: String(idOglasa((new URLSearchParams(location.search).get("posle") || "").split("/")[2])), kada: Date.now() })); } catch { /* bez nastavka */ } }
function nastaviRadnju(idO) {
  if (!SERVER?.korisnik) return;
  let r; try { r = JSON.parse(sessionStorage.getItem("gs.radnja")); } catch { return; }
  if (!r || r.oglas !== String(idO)) return;
  try { sessionStorage.removeItem("gs.radnja"); } catch { /* ništa */ }
  if (Date.now() - r.kada < 30 * 6e4) document.querySelector(r.sel)?.click();
}

function traziPrijavu() {
  toast("Prijavi se da bi nastavio", "user");
  idiNa("/prijava?posle=" + encodeURIComponent(trenutna()));
}
const trebaPrijava = () => { if (SERVER && !SERVER.korisnik) { traziPrijavu(); return true; } return false; };

function osveziBrojPoruka() {
  const c = document.getElementById("msgCount");
  if (!c) return;
  const n = SERVER?.neprocitano || 0;
  c.textContent = n; c.dataset.n = n;
}
