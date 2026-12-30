# Centar za kuće (Open Smart Home hub)

Jedan server za celu instalatersku firmu. Vidi Home Assistant svake kuće koju ste ugradili i koju održavate. Ceo tim radi u njemu iz pregledača, a na zidu kancelarije stoji ekran koji radi 24 sata dnevno.

- **Kuće:** za svaku kuću stanje (da li se javlja, uređaji koji ne rade, prazne baterije, star backup, ažuriranja na čekanju), sa najhitnijim na vrhu.
- **Servis:** ugovor sa klijentom, mesečno održavanje i do kada je plaćeno, dnevnik servisa (ko je šta uradio), mesečni izveštaj za klijenta.
- **Prijave:** kvarovi koje prijavi klijent ili serviser, a kad kuća padne centar prijavu otvori sam. Uz to ide dostupnost po danima i rokovi iz ugovora.
- **Portal za klijenta:** klijent na svojoj stranici vidi kuću, ugovor i izveštaje, prijavljuje kvar i odobrava radnje na daljinu.
- **Na daljinu:** backup, ažuriranja i restart Home Assistanta, svaki put uz potvrdu.
- **Zakazano održavanje:** rezervna kopija i ažuriranja sami od sebe, u dogovoreno vreme (vidi dole).
- **Tim:** administratori i serviseri, svako sa svojom prijavom, i zapis svake radnje. Serviser može da vidi sve kuće ili samo dodeljene.
- **Ekran za zid:** tamna tabla na kojoj su kuće koje traže nekoga velike i čitaju se sa druge strane sobe, a kuće koje su u redu stoje u traci na dnu.

Ovo je poseban program pored aplikacije. Aplikacija na telefonu i dalje ima svoj „Pregled svih kuća” bez servera; centar je za firmu sa više ljudi.

## Šta izlazi iz kuće klijenta

Centar sa vašeg servera čita Home Assistant klijenta preko njegovog REST API-ja (`/api/config`, `/api/states`, `/api/services`), sa dugotrajnim tokenom servisnog naloga. Čuva samo sažetak:

- nazive i oznake (entity ID) uređaja koji ne rade i baterija koje su pri kraju, i ko je od zaposlenih rekao „Znam za ovo” sa kojom napomenom;
- vreme poslednjeg backup-a;
- nazive ažuriranja na čekanju;
- verziju Home Assistanta;
- od kada do kada se kuća nije javljala;
- plan zakazanog održavanja i poslednjih 20 termina: šta je instalirano i šta posle toga nije radilo.

Stanja svetala, kamera, prisutnosti i ostalog ne čuva. To ipak jesu podaci koji napuštaju kuću klijenta, pa **klijent to treba da zna i da odobri u ugovoru o održavanju**. Centar to piše i na svojoj početnoj strani.

## Bezbednost

- **Tokeni kuća:** šifrovani su (AES-256-GCM), a ključ je u posebnoj datoteci `hub.key` pored podataka. Sama kopija `hub.json` ne otvara nijednu kuću. Token se posle unosa nikad više ne šalje pregledaču.
- **Lozinke zaposlenih:** čuvaju se kao PBKDF2-SHA256 (210.000 ponavljanja), najmanje 10 znakova. Posle 5 pogrešnih pokušaja (lozinke ili koda) ta adresa čeka 15 minuta; vlasnik naloga sa svoje adrese i dalje može da uđe. Isto važi i za promenu lozinke, nove rezervne kodove i isključivanje prijave u dva koraka.
- **Prijava u dva koraka:** uz lozinku traži se šestocifreni kod iz aplikacije za kodove (TOTP, RFC 6238: Google Authenticator, Microsoft Authenticator, Aegis…). Obavezna je za administratore, a u Podešavanjima može za sve. Tajna je šifrovana kao i tokeni, svaki kod važi samo jednom, a 10 rezervnih kodova (za izgubljen telefon) čuva se samo kao SHA-256. Administrator može drugome poništiti prijavu u dva koraka; to se upisuje u zapis radnji.
- **Sesije:** kolačići su HttpOnly i SameSite=Strict (Secure iza https-a), a čuva se samo njihov SHA-256. Prijava traje najviše 90 dana (30 bez korišćenja), a u **Moj nalog** svako vidi gde je prijavljen i može da odjavi ostale. Kad se zaposleni isključi ili mu se promeni lozinka, odjavljen je odmah svuda.
- **Zaštita od lažnih zahteva:** izmene traže zaglavlje koje samo stranice centra šalju, a CORS se ne odobrava. Stroga CSP ne dozvoljava nijednu tuđu skriptu ni stil.
- **Pristup po kućama:** serviser kome nisu dodeljene sve kuće ostale ne vidi nigde: ni na spisku, ni u prijavama, ni u upozorenjima, a server mu za njih odgovara kao da ne postoje.
- **Klijenti:** odvojeni su od zaposlenih, sa svojim kolačićem i svojim delom API-ja (`/api/client/`). Vide samo svoju kuću, bez adrese, tokena, internih beleški i imena zaposlenih. Pozivnica važi 7 dana i radi jednom, a čuva se samo njen SHA-256.
- **Ekrani za zid:** nemaju lozinku. Povezuju se kodom koji administrator upiše u centar. Ekran vidi samo stanje kuća i imena klijenata, bez iznosa i kontakata, i može se odvezati u svakom trenutku.
- **Sertifikati:** ispravnost sertifikata se proverava. Nevažeći sertifikat znači grešku, a ne prihvatanje.
- **Otvoreni internet:** centar ne treba da bude na njemu. Pristup ide preko Tailscale-a (ili VPN-a). Izuzetak je poseban port samo sa klijentskim stranicama (vidi „Portal za klijenta”).

## Zakazano održavanje

Na strani kuće izaberete koliko često (svakog dana, jednom nedeljno ili mesečno), dan i sat, i da li se posle kopije instaliraju i ažuriranja. Ako po ugovoru klijent odobrava radnje, plan prvo odobrava on. Njegovo „da” važi za sve termine dok ga ne povuče ili dok se plan ne izmeni.

Kad dođe vreme, centar:

1. traži od Home Assistanta automatsku rezervnu kopiju i čeka da je on potvrdi (najduže sat vremena). Bez potvrde se ništa ne instalira;
2. instalira ažuriranja jedno po jedno, a sam Home Assistant poslednji. Firmver uređaja preskače, jer prekinut firmver može da pokvari uređaj;
3. posle najmanje 10 minuta poredi uređaje sa stanjem pre početka.

Ako nešto ne uspe, centar staje i otvara prijavu, a poruka dežurnom ide posle tihih sati. Kratak prekid zbog restarta nikoga ne budi. Ako se kuća ni posle pola sata ne javi, stiže obično upozorenje. Prekid tokom ažuriranja ulazi u dostupnost kuće.

Termin traje 3 sata: toliko centar pokušava ako se kuća ne javlja, i posle toga ne počinje novo ažuriranje. Vreme je po satu centra (`TZ`).

Uslov: u Home Assistantu klijenta moraju biti podešene automatske rezervne kopije (Podešavanja → Sistem → Rezervne kopije). Centar ne ume da vrati kopiju; to radi serviser.

## Pokretanje (Docker)

```bash
cd hub
docker compose up -d --build
docker compose logs hub
```

Log ispiše **jednokratni kod** za prvog administratora. Otvorite centar, upišite kod i napravite svoj nalog. Kod se nigde ne čuva i važi dok se ne napravi prvi nalog.

U `docker-compose.yml` podesite:

- `OSH_HUB_NAME`: ime firme, prikazano na svim ekranima;
- `OSH_HUB_POLL_SECONDS`: koliko često se kuće čitaju (podrazumevano 120, najmanje 30);
- `OSH_HUB_URL`: adresa centra (npr. `https://centar.tailnet.ts.net`), za link u upozorenjima;
- `OSH_HUB_LANG`: jezik upozorenja, `sr` (podrazumevano) ili `en`;
- `TZ`: vremenska zona za zakazano održavanje, tihe sate i vremena u porukama (podrazumevano `Europe/Belgrade`);
- `OSH_HUB_TRUST_PROXY`: `true` samo kad do centra može isključivo proxy (kao u datom `docker-compose.yml`, gde je port otvoren samo na 127.0.0.1). Tada se pogrešni pokušaji broje po adresi pregledača;
- `OSH_HUB_BACKUP_DIR`: fascikla za rezervne kopije (podrazumevano `/data/backups`);
- `OSH_HUB_CLIENT_PORT` i `OSH_HUB_CLIENT_URL`: poseban port za klijentske stranice i njegova adresa (vidi „Portal za klijenta”);
- `OSH_HUB_PING_URL`: adresa spoljnog nadzora (vidi dole).

Podaci su u volumenu `hub-data` (`/data`):

- `hub.json`: kuće, ugovori, dnevnik, prijave, istorija dostupnosti, zaposleni, klijenti i zapis radnji;
- `hub.key`: ključ za tokene.

### Rezervne kopije

U **Podešavanjima** administrator postavi lozinku za kopije. Od tada centar jednom dnevno sačuva jednu šifrovanu datoteku (AES-256-GCM, ključ iz lozinke) sa svim podacima i ključem, i čuva poslednjih 14. Kopija na istom disku ne pomaže kad disk otkaže, zato je preuzmite ili usmerite `OSH_HUB_BACKUP_DIR` na drugi disk. Lozinku zapišite van servera: bez nje kopija ne može da se otvori.

Vraćanje (centar mora biti zaustavljen; postojeći podaci ostaju pored, kao `.before-restore`):

```bash
docker compose stop hub
docker compose run --rm -it hub /app/hub restore /data/backups/hub-20261223-030000.oshb
docker compose up -d
```

### Kad stane sam centar

Centar javlja za kuće, ali za njega mora da javi neko drugi. `/healthz` vraća 200 dok centar radi i čita kuće na vreme, a 503 kad stane; Docker ga proverava sam, a možete ga dodati i u Uptime Kuma. Druga mogućnost je `OSH_HUB_PING_URL`: posle svakog čitanja kuća centar pozove tu adresu (npr. healthchecks.io), pa vas ta usluga obavesti kad pozivi prestanu. Tada ta usluga vidi samo adresu vašeg servera i vreme poziva.

### Pristup preko Tailscale-a

Server centra treba da bude u istoj Tailscale mreži (tailnet) kao kuće klijenata, ili da ih vidi preko njihovih https adresa.

```bash
tailscale serve --bg --https=443 http://127.0.0.1:8180
```

Posle toga je centar na `https://<ime-servera>.<tailnet>.ts.net` za svakoga u vašem tailnet-u. https je potreban i za `OSH_HUB_SECURE_COOKIES=true` i za ekran za zid koji ne sme da se ugasi (Wake Lock).

## Upozorenja dežurnom

U **Podešavanjima** administrator uključuje upozorenja i bira ko dežura i kojim redom (smena traje 7 dana ili koliko podesite).

- Kad se kuća ne javi 10 minuta (podesivo), upozorenje ide dežurnom.
- Ako ga niko ne preuzme za 15 minuta, ide sledećem dežurnom i administratorima.
- Ako poruka ne stigne nikome (nema interneta, ne radi mejl server), pokušava ponovo posle 1, 2, 5, 10… minuta i javlja i administratorima.
- Kad se nijedna kuća ne javlja, a ne javljaju se ni serveri za slanje, centar zaključuje da je sam ostao bez interneta. Tada to piše na ekranima i ne prijavljuje sve kuće kao da ne rade.
- „Preuzimam” u centru svima pokazuje ko radi na tome, i u centru i na ekranu za zid.
- Kad se kuća ponovo javi, svi koji su dobili upozorenje dobijaju i poruku da je prošlo.
- Po želji: upozorenje i kad kuća dugo traži pažnju (npr. 24 sata). Ono noću (tiši sati, podrazumevano 22–7) čeka jutro. Kuća koja se ne javlja ne čeka.

Bez rasporeda upozorenja idu svim administratorima. Svaki zaposleni u **Moj nalog** upisuje gde mu stižu upozorenja i šalje sebi probnu poruku.

Kanali:

- **Mejl** preko SMTP servera vaše firme. STARTTLS je obavezan (ili TLS od početka na portu 465), a sertifikat se proverava.
- **Telegram** preko bota koga napravite kod @BotFather. Poruka prolazi kroz Telegramove servere i sadrži naziv kuće, ime klijenta, šta ne radi i tekst prijave koju je klijent poslao. Zato je Telegram samo opcija; ako to ne želite, koristite samo mejl.

Lozinka SMTP-a i token bota čuvaju se šifrovani i nikad se ne vraćaju pregledaču. Svako slanje (i neuspelo) upisuje se u zapis radnji, bez sadržaja poruke.

## Ko vidi koju kuću

Kuća može da ima **region** (npr. Beograd). U **Tim i ekrani → Izmeni** za svakog servisera birate: sve kuće, cele regione (važi i za kuće koje kasnije dodate) ili pojedinačne kuće. Administrator uvek vidi sve, kao i ekran za zid. Upozorenje preskače dežurnog koji ne vidi tu kuću i ide sledećem.

Nalozi koji su postojali pre ove mogućnosti i dalje vide sve kuće.

## Prijave i dostupnost

- Kad se kuća ne javlja onoliko minuta koliko čeka i upozorenje, centar sam otvori prijavu. Ako se kuća javi pre nego što je iko preuzme, prijava se sama zatvori. Isključuje se u **Podešavanjima**.
- „Preuzimam” na upozorenju preuzima i prijavu.
- Poruka u prijavi je interna ili je vidi i klijent. Pri zatvaranju se upisuje šta je urađeno, po želji i u dnevnik servisa.
- U ugovoru možete upisati rok za odgovor i rok za rešenje, u satima. Sati teku i noću i vikendom. Odgovor je kad neko preuzme prijavu ili piše klijentu. Prijava pamti rokove koji su važili kad je otvorena.

Dostupnost je deo vremena u kome se Home Assistant javljao, po danima i mesecima, i ulazi u mesečni izveštaj. Računa se od prvog čitanja kuće, a tačnost zavisi od toga koliko često centar čita kuće (podrazumevano na 2 minuta). Ne računa se:

- vreme kad je sam centar bio ugašen ili bez interneta;
- odbijen token ili neispravan sertifikat: server tada radi, pa se samo otvara prijava.

Istorija se čuva 400 dana.

## Portal za klijenta

Na strani kuće administrator izabere **Dodaj pristup** i dobije link koji šalje klijentu. Klijent sam bira lozinku. Ako je zaboravi, pošaljite mu novi link.

Klijent vidi stanje svoje kuće, dostupnost, ugovor, mesečni izveštaj i svoje prijave. Tekst iz dnevnika servisa vidi u izveštaju, a **Napomene** iz ugovora ne vidi. Kvar prijavljuje dugmetom; ako su upozorenja uključena, prijava odmah stiže dežurnom (noću samo ako je označena kao hitna).

Ako u ugovoru uključite **Klijent odobrava svaku radnju na daljinu**, backup, ažuriranja i restart prvo čekaju klijenta. Njegov pristanak važi 7 dana i za jedno pokretanje, a kod ažuriranja samo za ona koja su bila na spisku.

Klijent dobija i mejl (zahtev za odobrenje, odgovor na prijavu) kad je podešen SMTP firme.

Klijenti obično nisu u vašem tailnet-u. Zato centar može da otvori **poseban port** na kome postoje samo klijentske stranice, bez prijave za zaposlene i bez ijednog njihovog API-ja. Samo taj port sme na internet:

```bash
tailscale funnel --bg --https=8443 http://127.0.0.1:8181
```

Uz `OSH_HUB_CLIENT_PORT=8181` upišite i `OSH_HUB_CLIENT_URL` (npr. `https://centar.tailnet.ts.net:8443`), da linkovi u pozivnicama i mejlovima vode na njega. Bez posebnog porta stranice su na `/klijent`, za svakoga ko već može da otvori centar.

Klijentska prijava je samo mejl i lozinka, bez drugog koraka.

## Prva kuća

U kući klijenta, u njegovom Home Assistantu:

1. Napravite poseban nalog, npr. „servis”, sa administratorskim pravima. Bez administratora nema backup-a ni restarta na daljinu.
2. Prijavite se tim nalogom: **Profil → Bezbednost → Dugotrajni pristupni tokeni → Napravi token**.
3. U centru izaberite **Dodaj kuću** i upišite naziv, adresu (npr. Tailscale `http://100.x.y.z:8123`) i token. Centar odmah proveri da li token radi.

Kad klijent ode, kuću uklonite iz centra, a token opozovite i u njegovom Home Assistantu.

## Ekran za zid

Na računaru ili televizoru otvorite `https://<adresa-centra>/ekran`. Ekran pokaže kod. U centru izaberite **Tim i ekrani → Poveži ekran**, upišite kod i naziv ekrana.

Ekran posle toga:

- osvežava se sam svakih 15 sekundi;
- pomera sadržaj za nekoliko piksela svakog minuta, da se ekran ne ureže;
- traži da ostane upaljen (Wake Lock, samo preko https-a);
- kaže kad podaci nisu sveži, pa se vidi i kad centar ne radi.

Za kiosk:

- Chrome/Chromium sa `--kiosk https://…/ekran`;
- na televizoru njegov pregledač u režimu celog ekrana.

## Razvoj

```bash
cd hub
dart pub get
dart test
tool/dev.sh
```

`tool/dev.sh` pokreće dve probne kuće i centar na `http://127.0.0.1:8180`:

- `:18123` sa tokenom `dev-token-a` (u redu);
- `:18124` sa tokenom `dev-token-b` (traži pažnju).

Adresa `:18125` namerno ne radi.

`dart run tool/demo.dart` pokreće centar pun izmišljenih kuća, prijava i ispada, za razgledanje: centar na `http://localhost:8180`, klijentske stranice na `:8181`. Nalozi su opisani na početku te datoteke. Sve se briše kad se program zaustavi.

Web deo je običan HTML, CSS i JavaScript moduli (`web/`), bez alata za build. Server je Dart bez web okvira (`lib/src/server.dart`). Zavisnosti su `cryptography`, `mailer` i `qr`.
