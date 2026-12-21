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
- **Lozinke zaposlenih:** čuvaju se kao PBKDF2-SHA256 (210.000 ponavljanja), najmanje 10 znakova. Posle 5 pogrešnih pokušaja prijava je zaključana 15 minuta.
- **Sesije:** kolačići su HttpOnly i SameSite=Strict (Secure iza https-a), a čuva se samo njihov SHA-256. Kad se zaposleni isključi ili mu se promeni lozinka, odjavljen je odmah svuda.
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
- `OSH_HUB_POLL_SECONDS`: koliko često se kuće čitaju (podrazumevano 120, najmanje 30).

Podaci su u volumenu `hub-data` (`/data`):

- `hub.json`: kuće, ugovori, dnevnik, zaposleni i zapis radnji;
- `hub.key`: ključ za tokene.

**Rezervna kopija:** pravite je za obe datoteke zajedno, a čuvajte ih odvojeno. Bez `hub.key` tokeni ne mogu da se otvore, pa kućama treba upisati nove.

### Pristup preko Tailscale-a

Server centra treba da bude u istoj Tailscale mreži (tailnet) kao kuće klijenata, ili da ih vidi preko njihovih https adresa.

```bash
tailscale serve --bg --https=443 http://127.0.0.1:8180
```

Posle toga je centar na `https://<ime-servera>.<tailnet>.ts.net` za svakoga u vašem tailnet-u. https je potreban i za `OSH_HUB_SECURE_COOKIES=true` i za ekran za zid koji ne sme da se ugasi (Wake Lock).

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

Web deo je običan HTML, CSS i JavaScript moduli (`web/`), bez alata za build. Server je Dart bez web okvira (`lib/src/server.dart`). Jedina zavisnost je `cryptography`.
