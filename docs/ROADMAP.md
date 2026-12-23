# Plan razvoja

Stanje na dan 21. 12. 2026. Izdanja: [CHANGELOG](CHANGELOG.md).

## Prvobitni plan (MVP): završen

| Faza | Sadržaj | Status |
|---|---|---|
| 1 | Flutter projekat, struktura, lint, Riverpod, go_router, tema, lokalizacija, error model, logging | ✅ |
| 2 | Onboarding, adresa servera, validacija, provera dostupnosti, token, bezbedno čuvanje, odjava | ✅ |
| 3 | REST klijent, HA modeli, mapiranje grešaka, mock API | ✅ |
| 4 | WebSocket menadžer, auth, `state_changed`, reconnect, backoff | ✅ |
| — | Web platforma (JS/Wasm), hostovanje iz HA | ✅ |
| 5 | `SmartHomeDevice`, capability model, mapper, registri oblasti/uređaja | ✅ |
| 6 | Dashboard, prostorije, lista i detalji uređaja, favorites, scene | ✅ |
| 7 | Tablet grid, landscape, fullscreen, osnovni kiosk, velike kontrole | ✅ |
| 8 | Offline keš, poslednja stanja, oznaka zastarelih podataka, sinhronizacija posle reconnect-a | ✅ |
| 9 | Integration testovi, performanse, curenje memorije, dokumentacija, build | ✅ |

Spisak „kasnije” iz prvog plana je takođe urađen:

- OAuth2 prijava, mDNS otkrivanje servera, energy dashboard, kamere, alarmni panel, biometrijska potvrda;
- više domova, uloge (režim za decu i goste, privremeni gost, ko koristi tablet), instalaterski režim, vizuelni editor automatizacija;
- obaveštenja, lokalno preko HA (`mobile_app`) i Android servisa, bez cloud push-a;
- Docker Compose gateway ([GATEWAY.md](GATEWAY.md)).

„Sopstveni backend” postoji samo za instalatere (centar za kuće, ispod). Za ukućane je Home Assistant i dalje jedini server.

## Izdanja

| Verzija | Datum | Ukratko |
|---|---|---|
| 0.1.0 | 13. 10. | MVP, faze 1–9 |
| 0.2.x | 20. 10. – | kiosk, Assist, kamere, dodavanje uređaja, recepti, potpisivanje release ključem, ažuriranje iz aplikacije |
| 0.3.0 | 28. 10. | sređivanje: pregled koda, krupan tekst, pristupačnost, bezbednost ulaza |
| 1.0.0 | 28. 10. | prvo stabilno izdanje, posle dve nedelje probnog rada |
| 1.1.0 | 9. 11. | Android Auto, Wear OS, recepti, cena struje, briga o starijima, „Zašto ne radi?” |
| 1.2.0 | 21. 12. | posao instalatera (centar za kuće, servisna knjiga, ponude, nova kuća za sat vremena), Zigbee mapa, predlozi iz navika, provera veze, pregled dizajna i pristupačnosti |

## Urađeno posle 1.0 (za instalatere i posao)

- **Nova kuća za sat vremena:** `app/tool/provision.dart` sa zapisnikom o primopredaji, i spisak provere uređaja ([UREDJAJI.md](UREDJAJI.md)).
- **Instalater na telefonu:**
  - pregled svih kuća;
  - servisna knjiga: ugovor, uplate, dnevnik, mesečni izveštaj;
  - backup, ažuriranja i restart na daljinu;
  - obaveštenje kad kuća padne;
  - ponuda iz sopstvenog cenovnika.
- **Centar za kuće** ([hub/](../hub/README.md)): server za firmu sa više ljudi, ekranom za zid koji radi 24/7, ulogama i zapisom radnji.
- **Priprema za Google Play** ([PLAY_STORE.md](PLAY_STORE.md)) i politika privatnosti kao web stranica.

## Sledeće

### Centar za kuće („enterprise”)

1. ✅ Obaveštenja dežurnom kad kuća padne (mejl ili Telegram; posle N minuta, noću samo kritično), sa rasporedom dežurstava. SMS ostaje za kasnije (traži plaćenog posrednika).
2. ✅ Prijava u dva koraka (TOTP), obavezna za administratore.
3. Pristup samo dodeljenim kućama (po serviseru ili regionu).
4. Tiketi (otvaraju se sami kad kuća padne) i istorija dostupnosti po kući; to je osnova za ugovor sa garancijom (SLA).
5. Portal za klijenta: izveštaji, ugovor, prijava kvara i odobravanje radnji na daljinu.
6. Zakazano održavanje: noćni backup i ažuriranja u terminu koji je klijent odobrio.
7. Prava baza (SQLite/Postgres) kad kuća bude mnogo, i metrike. ✅ Dnevna šifrovana rezervna kopija, `/healthz` i spoljni nadzor već postoje.
8. Inventar po kući (uređaji, serijski brojevi, garancije) i zajednički cenovnik i ponude u centru.
9. Prijava firmenim nalogom (Google Workspace / Microsoft 365).

Traže poslovnu odluku pre koda:

- fakture, kasnije e-fakture (SEF);
- više firmi na jednom centru (centar kao usluga drugim instalaterima);
- API i webhookovi ka CRM-u i knjigovodstvu.

### Aplikacija

- **Pristupačnost:** ručni prolaz sa TalkBack-om. Automatske provere naziva, veličine dugmadi i krupnog teksta do 200 % već postoje.
- **Distribucija:** objava na Google Play (sve je pripremljeno, potrebni su nalog i slanje) i F-Droid.
- **Manji APK:** čitač QR koda nosi oko 6 MB. Verzija bez ugrađenog modela je manja, ali traži Google Play usluge, pa ne bi radila na uređajima bez njih.
- **iOS:** kod postoji, ali nije deo izdanja. Potrebni su Mac i uređaj za proveru.

### Van koda

- Probni rad kod pravih klijenata, naročito centar i radnje na daljinu na pravom Home Assistantu.
- Centar na sopstvenom serveru (NAS ili mini PC) iza Tailscale-a.
- Ugovor o održavanju sa delom o tome koji podaci idu instalateru ([PRIVACY.md](PRIVACY.md)).
