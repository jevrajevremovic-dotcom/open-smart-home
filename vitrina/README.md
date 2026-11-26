# Vitrina

Prototip pijace za kolekcionare: oglasi, licitacije, razmena i poređenje cena iz prodavnica.
Sve je obično HTML/CSS/JS, bez build koraka. Podaci korisnika se čuvaju u `localStorage`.

## Šta sajt ima

- **Oglasi:** fiksna cena, licitacije, razmena i paketi, sa filterima i listom želja.
- **Fotografije:** do 6 po oglasu. Smanjuju se u pregledaču, a na oglasu postoje galerija i uvećanje (strelice i Esc).
- **Profil prodavca** (`#/prodavac/ime`): oglasi, polica sa stvarima koje nisu na prodaju i recenzije.
- **Moja kolekcija** (`#/kolekcija`):
  - procena vrednosti svakog predmeta, na osnovu sličnih oglasa ili cene novog u prodavnicama;
  - prodaja jednim klikom, uz popunjenu formu i predlog cene.
- **Razmena:** predmeti se biraju iz kolekcije, uz doplatu i prikaz zbira vrednosti.
- **Tražim** (`#/trazim`):
  - sačuvane potrage sa najvišom cenom;
  - zvonce u zaglavlju javlja nova poklapanja;
  - lista „Šta drugi traže“.
- **Uporedi cene** (`#/cene`): cene iz feedova prodavnica i istorija najniže cene za 90 dana.
- **Događaji** (`#/dogadjaji`): sajmovi, turniri i susreti, sa fajlom za kalendar (.ics).
- **Dve teme:** osnovna (šarena, blokovska) i „Galerija“ (tamna, muzejska). Menjaju se dugmetom sa paletom u zaglavlju.
  Pravila su u `design-system/`.

## Dva režima

- **Sa serverom (Supabase):** `config.js` sadrži URL i anon ključ. Nalozi, oglasi sa fotografijama, licitacije, poruke, lista želja, kolekcija, potrage i dolasci na događaje čuvaju se u bazi. Licitacije i poruke se osvežavaju same (realtime).
- **Demo:** ako je `window.VITRINA_SUPABASE = null` ili server nije dostupan, sajt radi kao pre, sa podacima u pregledaču. U drugom slučaju to i javi porukom.

## Pokretanje

### Lokalni Supabase

Potreban je Docker. Iz fascikle `vitrina/`:

```bash
npx supabase@3.1.0 start
```

Komanda pravi bazu po `supabase/migrations/` i puni je demo podacima iz `supabase/seed.sql`.
Portovi su 55421 (API) i 55422 (baza), da ne smetaju drugim lokalnim Supabase projektima.

- Ponovo napuni bazu: `npx supabase@3.1.0 db reset`
- Zaustavi: `npx supabase@3.1.0 stop`

Lokalni nalog za testiranje: `demo@vitrina.test`, lozinka `vitrina-demo-2026`. Ostali demo nalozi nemaju lozinku.
Seed se pravi iz demo podataka komandom `node scripts/napravi-seed.mjs`.

### Šta štiti baza (RLS)

- Svi vide aktivne oglase, ponude, profile, recenzije, događaje i cene.
- **Ponuda na licitaciji** ide isključivo kroz funkciju `licitiraj`. Ona:
  - zaključava oglas i proverava minimum i korak;
  - ne dozvoljava ponudu na sopstvenom oglasu;
  - produžava licitaciju na 2 minuta kada ponuda stigne u poslednja 2 minuta.
- **Oglasi:** svako menja samo svoje, i to samo opis, fotografije i status. Cena i trajanje licitacije posle objave ne mogu da se menjaju. Polja „istaknut“ i „proveren prodavac“ menja samo administracija.
- **Poruke** vide samo dva učesnika razgovora.
- **Recenzija** je dozvoljena tek kada je oglas o kom su se dopisivali označen kao prodat.
- **Fotografije** idu u bucket `oglasi`, svaki korisnik samo u svoju fasciklu, do 2 MB po slici.
- **Kolekcija i potrage su privatne.** Javna polica ne prikazuje nabavne cene, a potraga se prikazuje u „Šta drugi traže“ samo ako to korisnik izabere.

### Administracija i moderacija

- **Uloge** (`user`, `moderator`, `admin`) dodeljuje administrator u panelu ili direktno u bazi:
  `update profiles set role = 'admin' where username = '…';`
  Lokalni test nalozi:
  - `admin@vitrina.test` / `vitrina-admin-2026` (administrator)
  - `ana_kocke` je moderator, ali nema lozinku.
- **Prijave:** dugme „Prijavi“ postoji na oglasu, na profilu i na svakoj primljenoj poruci. Kada isti oglas prijave tri različite osobe, sistem ga sklanja dok ga moderator ne pregleda.
- **Panel** (`#/admin`, ikona štita u zaglavlju) ima šest delova:
  - pregled sa brojkama;
  - red otvorenih prijava;
  - pretragu oglasa (ukloni, vrati, istakni);
  - korisnike (proveri, blokiraj, postavi moderatora);
  - spisak zabranjenih i sumnjivih reči;
  - dnevnik svih radnji.
- **Blokiran nalog** ne može da objavljuje, licitira, piše ni ocenjuje, a njegovi aktivni oglasi se sklanjaju. Korisnik vidi traku sa razlogom i datumom isteka. Razlog blokade nije javan.
- **Reči** se proveravaju u naslovu, opisu i porukama, i kada su napisane sa razmacima ili tačkama:
  - „blokiraj“ odbija tekst;
  - „označi“ ga propušta, ali pravi prijavu za moderatora.
- **Protiv spama:** najviše 20 oglasa dnevno, 30 poruka u 10 minuta i 15 prijava dnevno po korisniku.
- **Ograničenja moderatora:** sve radnje idu kroz `mod_*` funkcije u bazi i upisuju se u dnevnik. Moderator ne može da menja druge moderatore ni administratore, niti svoj nalog.

### Pravi (hostovani) projekat

1. Napravi projekat na supabase.com i pokreni migraciju: `npx supabase@3.1.0 link` pa `npx supabase@3.1.0 db push`.
2. U `config.js` upiši URL projekta i anon ključ.
3. Podesi SMTP (Auth → Email), da rade potvrda naloga i link za prijavu.
4. Uvoz cena pokreći redovno, na primer cron na serveru ili GitHub Actions svakih 6 sati:
   `SUPABASE_URL=… SUPABASE_SERVICE_ROLE_KEY=… node scripts/uvoz-feedova.mjs --supabase`
   Ključ `service_role` čuvaj samo na serveru. Nikad ne sme da završi u `config.js`.

### Sajt

```bash
python3 -m http.server 8110 --directory vitrina
```

(Sajt mora da radi na portu 8110 ili na adresi dodatoj u `site_url` i `additional_redirect_urls` u `supabase/config.toml`, inače link za prijavu ne vraća na sajt.)

Zatim otvori http://localhost:8110.

## Poređenje cena (uvoz iz prodavnica)

1. Prodavnice se upisuju u `prodavnice.json`: naziv, grad, cena dostave, iznos od kog je dostava besplatna i `feed`. Feed je lokalni fajl ili URL.
2. Feed je u Google Shopping formatu (RSS ili Atom sa `g:` poljima). Spisak polja je na stranici `#/za-prodavnice`.
3. Pokreni uvoz:

   ```bash
   node scripts/uvoz-feedova.mjs
   ```

   Skripta:
   - pretvara cene zapisane na različite načine („4.990,00 RSD“, „4990.00 RSD“, „RSD 4990“) u broj;
   - svrstava proizvode u Vitrinine kategorije;
   - spaja isti proizvod iz više prodavnica po GTIN/EAN bar-kodu, a ako ga nema, po sličnosti naziva (brojevi u nazivu moraju da se poklapaju);
   - rezultat upisuje u `cene-data.js`.

Fajlovi u `feeds/` su izmišljene demo prodavnice sa adresama na `.example` domenu, pa linkovi „U prodavnicu“ ne vode nigde.
Oglas se povezuje sa proizvodom preko polja `gtin`.

Svako pokretanje dopisuje današnju najnižu cenu u `cene-istorija.json`.
`--demo-istorija` izmišlja 90 dana unazad za proizvode koji nemaju istoriju. To služi samo za demo.

Na pravom serveru uvoz bi se pokretao više puta dnevno (cron), a rezultat bi išao u bazu umesto u JS fajl.
