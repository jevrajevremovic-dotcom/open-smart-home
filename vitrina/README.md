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
- **Izgled:** šaren, blokovski stil; pravila su u `design-system/MASTER.md`.

## Dva režima

- **Sa serverom (Supabase):** `config.js` sadrži URL i anon ključ. Nalozi, oglasi sa fotografijama, licitacije, poruke, lista želja, kolekcija, potrage i dolasci na događaje čuvaju se u bazi. Licitacije i poruke se osvežavaju same (realtime).
- **Demo:** ako je `window.VITRINA_SUPABASE = null` ili server nije dostupan, sajt radi kao pre, sa podacima u pregledaču. U drugom slučaju to i javi porukom.

## Rad na drugom računaru (npr. laptop na poslu)

Kod je na GitHubu: repozitorijum `open-smart-home`, grana `vitrina`, fascikla `vitrina/`. Na drugi računar se prenose dve stvari: **kod** (preko Gita) i **tajne za objavljivanje** (ručno, nikad preko Gita).

### 1. Programi

| Program | Za šta | Windows | Linux / macOS |
|---|---|---|---|
| Git | kod, i Git Bash za skripte | [Git for Windows](https://git-scm.com/download/win) (uz njega dolazi **Git Bash**) | iz paketa sistema |
| Node.js 20+ | spajanje skripti, sitemap, Supabase CLI (`npx`) | [nodejs.org](https://nodejs.org) (LTS) | iz paketa ili `nvm` |
| Python 3 | lokalni server za sajt | [python.org](https://www.python.org/downloads/) (štikliraj „Add to PATH“) | obično već postoji |
| Docker Desktop | lokalna baza za probu (nije obavezno) | [docker.com](https://www.docker.com/products/docker-desktop/) | Docker Engine |
| GitHub CLI | prijava na GitHub za `git push` | [cli.github.com](https://cli.github.com) | iz paketa |

Na Windowsu sve komande ispod kucaj u **Git Bash**-u, ne u PowerShell-u (skripte su pisane za bash).

### 2. Kod

```bash
git clone -b vitrina https://github.com/jevrajevremovic-dotcom/open-smart-home.git
cd open-smart-home/vitrina
gh auth login        # jednom, da bi mogao da šalješ izmene (git push)
```

Fajl `.gitattributes` drži Unix kraj reda (LF) i na Windowsu, pa `objavi.sh` radi u Git Bash-u. Ako si repozitorijum klonirao pre nego što je taj fajl dodat: `git rm --cached -r . -q && git reset --hard`.

### 3. Tajne (samo ako sa tog računara objavljuješ)

Sve lozinke i ključevi su u `~/.config/vitrina/produkcija.env` (FTP, baza, SMTP, Turnstile, VAPID, CRON_SECRET…). Ovaj fajl **nije i ne sme biti u repozitorijumu** (repozitorijum je javan).

- Prenesi ga USB-om ili preko menadžera lozinki. Ne šalji ga mejlom ni porukom.
- Na Windowsu ide u `C:\Users\<ime>\.config\vitrina\produkcija.env` (u Git Bash-u je to `~/.config/vitrina/produkcija.env`).
- Ako pravila firme ne dozvoljavaju lične lozinke na službenom računaru, **ne prenosi ga**: na tom računaru menjaj kod, probaj lokalno i radi `git push`, a objavljuj sa kućnog računara.

### 4. Svakodnevni rad

```bash
git pull                                  # UVEK prvo, kad sedneš za ovaj računar
python3 scripts/razvoj-server.py 8110     # sajt na http://localhost:8110 (na Windowsu: python umesto python3)
npx supabase@3.1.0 start                  # lokalna baza (Docker); bez nje sajt radi u demo režimu
# … izmene …
git add -A && git commit -m "Opis izmene" && git push   # UVEK pre nego što ustaneš
```

Ako zaboraviš `git push` na jednom računaru, a na drugom menjaš iste fajlove, Git će tražiti da spojiš izmene.

Kad menjaš JS ili CSS, povećaj broj `?v=` u `index.html`, inače pregledač (i service worker) i dalje služi staru verziju.

### 5. Objavljivanje (sa računara koji ima `produkcija.env`)

```bash
bash scripts/objavi.sh                    # sajt na hosting (FTPS); čita produkcija.env sam
npx supabase@3.1.0 link --project-ref <SUPABASE_PROJECT_REF iz produkcija.env>   # jednom po računaru
npx supabase@3.1.0 db push                # nove migracije u bazu (traži SUPABASE_DB_PASSWORD)
npx supabase@3.1.0 functions deploy posalji-obavestenja --project-ref <isti ref>  # samo kad se menja funkcija
```

Za `db push` i `functions deploy` treba i prijava na Supabase nalog: `npx supabase@3.1.0 login`.

### 6. Claude Code na drugom računaru

Claude ne pamti razgovore sa drugog računara. Sve bitno o projektu je u fajlovima: ovaj README, `PRODUCT.md` (šta je sajt i za koga), `DESIGN.md` i `design-system/` (izgled). Na početku mu reci da pročita ta tri fajla.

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

### Kraj licitacija i obaveštenja

- **Svakog minuta** pg_cron poziva `zavrsi_licitacije()`:
  - ako je bilo ponuda: oglas postaje „prodato“, pobednik i prodavac dobijaju zajednički razgovor sa sistemskom porukom i obaveštenje;
  - ako ponuda nije bilo: oglas postaje „završeno bez ponuda“, a prodavac može da ga ponovo pokrene na 3 ili 7 dana.
- **Obaveštenja** (`#/obavestenja`, zvonce u zaglavlju): nova poruka, nadmašena ponuda, nova ponuda na tvom oglasu, pobeda ili prodaja, licitacija bez ponuda, licitacija koja ističe za sat vremena (onima koji su licitirali ili je sačuvali) i novi oglas koji odgovara tvojoj potrazi.
- **E-mail:** Edge funkcija `posalji-obavestenja` svakog minuta spaja obaveštenja korisnika u jedan e-mail.
  - Ne šalje ono što je korisnik već video na sajtu.
  - Ne šalje korisnicima koji su isključili e-mail obaveštenja u „Moj nalog“.
- **Lokalno:**
  - kopiraj `supabase/functions/.env.example` u `supabase/functions/.env`;
  - e-mailovi stižu u Mailpit: http://127.0.0.1:55424.

### Pravi (hostovani) projekat

1. Napravi projekat na supabase.com i pokreni migraciju: `npx supabase@3.1.0 link` pa `npx supabase@3.1.0 db push`.
2. U `config.js` upiši URL projekta i anon ključ.
3. Podesi SMTP (Auth → Email), da rade potvrda naloga i link za prijavu. Isti SMTP koristi i funkcija za obaveštenja.
4. Objavi funkciju i tajne:
   - `npx supabase@3.1.0 functions deploy posalji-obavestenja`
   - `npx supabase@3.1.0 secrets set --env-file supabase/functions/.env.produkcija`
     (SMTP_HOST, SMTP_PORT=465, SMTP_SECURE=true, SMTP_USER, SMTP_PASS, SMTP_FROM, SITE_URL, CRON_SECRET)
5. U SQL editoru upiši gde je funkcija i tajni ključ, da bi cron mogao da je pozove:
   `select vault.create_secret('https://<projekat>.supabase.co/functions/v1', 'vitrina_funkcije_url');`
   `select vault.create_secret('<isti CRON_SECRET>', 'vitrina_cron_tajna');`
6. Uvoz cena pokreći redovno, na primer cron na serveru ili GitHub Actions svakih 6 sati:
   `SUPABASE_URL=… SUPABASE_SERVICE_ROLE_KEY=… node scripts/uvoz-feedova.mjs --supabase`
   Ključ `service_role` čuvaj samo na serveru. Nikad ne sme da završi u `config.js`.

### Objavljivanje sajta (npr. Superhosting)

Sajt je statičan, pa radi na običnom deljenom hostingu (Apache):

```bash
VITRINA_SUPABASE_URL=https://<projekat>.supabase.co VITRINA_SUPABASE_ANON_KEY=<anon ključ> \
FTP_HOST=ftp.<domen> FTP_USER=… FTP_PASS=… FTP_DIR=public_html bash scripts/objavi.sh
```

Skripta šalje samo fajlove sajta i pravi `config.js` sa javnim ključem. Uz njih pravi i `.htaccess`, koji:
- uvek preusmerava na HTTPS;
- podešava keširanje;
- dodaje bezbednosna zaglavlja.

Sa `--proba` skripta samo pripremi fasciklu, bez slanja.

### Sajt

```bash
python3 scripts/razvoj-server.py 8110
```

(Iz fascikle `vitrina/`. Za razliku od `python3 -m http.server`, ovaj server adrese kao `/oglas/5-naziv` vraća na `index.html`, isto kao `.htaccess` na hostingu.)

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
