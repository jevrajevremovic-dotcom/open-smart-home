# Centar za kuće (Open Smart Home hub)

Jedan server za celu instalatersku firmu. Vidi Home Assistant svake kuće koju ste ugradili i koju održavate. Ceo tim radi u njemu iz pregledača, a na zidu kancelarije stoji ekran koji radi 24 sata dnevno.

- **Kuće:** za svaku kuću stanje (da li se javlja, uređaji koji ne rade, prazne baterije, star backup, ažuriranja na čekanju), sa najhitnijim na vrhu.
- **Servis:** ugovor sa klijentom, mesečno održavanje i do kada je plaćeno, dnevnik servisa (ko je šta uradio), mesečni izveštaj za klijenta.
- **Na daljinu:** backup, ažuriranja i restart Home Assistanta, svaki put uz potvrdu.
- **Tim:** administratori i serviseri, svako sa svojom prijavom, i zapis svake radnje.
- **Ekran za zid:** tamna tabla na kojoj su kuće koje traže nekoga velike i čitaju se sa druge strane sobe, a kuće koje su u redu stoje u traci na dnu.

Ovo je poseban program pored aplikacije. Aplikacija na telefonu i dalje ima svoj „Pregled svih kuća” bez servera; centar je za firmu sa više ljudi.

## Šta izlazi iz kuće klijenta

Centar sa vašeg servera čita Home Assistant klijenta preko njegovog REST API-ja (`/api/config`, `/api/states`, `/api/services`), sa dugotrajnim tokenom servisnog naloga. Čuva samo sažetak:

- nazive uređaja koji ne rade i baterija koje su pri kraju;
- vreme poslednjeg backup-a;
- nazive ažuriranja na čekanju;
- verziju Home Assistanta.

Stanja svetala, kamera, prisutnosti i ostalog ne čuva. To ipak jesu podaci koji napuštaju kuću klijenta, pa **klijent to treba da zna i da odobri u ugovoru o održavanju**. Centar to piše i na svojoj početnoj strani.

## Bezbednost

- **Tokeni kuća:** šifrovani su (AES-256-GCM), a ključ je u posebnoj datoteci `hub.key` pored podataka. Sama kopija `hub.json` ne otvara nijednu kuću. Token se posle unosa nikad više ne šalje pregledaču.
- **Lozinke zaposlenih:** čuvaju se kao PBKDF2-SHA256 (210.000 ponavljanja), najmanje 10 znakova. Posle 5 pogrešnih pokušaja (lozinke ili koda) ta adresa čeka 15 minuta; vlasnik naloga sa svoje adrese i dalje može da uđe. Isto važi i za promenu lozinke, nove rezervne kodove i isključivanje prijave u dva koraka.
- **Prijava u dva koraka:** uz lozinku traži se šestocifreni kod iz aplikacije za kodove (TOTP, RFC 6238: Google Authenticator, Microsoft Authenticator, Aegis…). Obavezna je za administratore, a u Podešavanjima može za sve. Tajna je šifrovana kao i tokeni, svaki kod važi samo jednom, a 10 rezervnih kodova (za izgubljen telefon) čuva se samo kao SHA-256. Administrator može drugome poništiti prijavu u dva koraka; to se upisuje u zapis radnji.
- **Sesije:** kolačići su HttpOnly i SameSite=Strict (Secure iza https-a), a čuva se samo njihov SHA-256. Prijava traje najviše 90 dana (30 bez korišćenja), a u **Moj nalog** svako vidi gde je prijavljen i može da odjavi ostale. Kad se zaposleni isključi ili mu se promeni lozinka, odjavljen je odmah svuda.
- **Zaštita od lažnih zahteva:** izmene traže zaglavlje koje samo stranice centra šalju, a CORS se ne odobrava. Stroga CSP ne dozvoljava nijednu tuđu skriptu ni stil.
- **Ekrani za zid:** nemaju lozinku. Povezuju se kodom koji administrator upiše u centar. Ekran vidi samo stanje kuća i imena klijenata, bez iznosa i kontakata, i može se odvezati u svakom trenutku.
- **Sertifikati:** ispravnost sertifikata se proverava. Nevažeći sertifikat znači grešku, a ne prihvatanje.
- **Otvoreni internet:** centar ne treba da bude na njemu. Pristup ide preko Tailscale-a (ili VPN-a).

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
- `TZ`: vremenska zona za tihe sate i vremena u porukama (podrazumevano `Europe/Belgrade`);
- `OSH_HUB_TRUST_PROXY`: `true` samo kad do centra može isključivo proxy (kao u datom `docker-compose.yml`, gde je port otvoren samo na 127.0.0.1). Tada se pogrešni pokušaji broje po adresi pregledača;
- `OSH_HUB_BACKUP_DIR`: fascikla za rezervne kopije (podrazumevano `/data/backups`);
- `OSH_HUB_PING_URL`: adresa spoljnog nadzora (vidi dole).

Podaci su u volumenu `hub-data` (`/data`):

- `hub.json`: kuće, ugovori, dnevnik, zaposleni i zapis radnji;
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
- **Telegram** preko bota koga napravite kod @BotFather. Poruka prolazi kroz Telegramove servere i sadrži naziv kuće, ime klijenta i šta ne radi. Zato je Telegram samo opcija; ako to ne želite, koristite samo mejl.

Lozinka SMTP-a i token bota čuvaju se šifrovani i nikad se ne vraćaju pregledaču. Svako slanje (i neuspelo) upisuje se u zapis radnji, bez sadržaja poruke.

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

Web deo je običan HTML, CSS i JavaScript moduli (`web/`), bez alata za build. Server je Dart bez web okvira (`lib/src/server.dart`). Zavisnosti su `cryptography`, `mailer` i `qr`.
