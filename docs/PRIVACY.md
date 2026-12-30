# Privatnost

Open Smart Home je aplikacija za **vaš** Home Assistant. Nema naloga, servera ni oblaka autora aplikacije: aplikacija razgovara samo sa vašim Home Assistantom, a sa ostatkom interneta samo kad to sami uključite.

## Šta ostaje u kući

- Stanja uređaja, prostorije, kamere, kalendari, liste, poruke ukućanima, istorija i dnevnik dolaze iz vašeg Home Assistanta i ne idu nigde drugde.
- Token za prijavu je u zaštićenom skladištu uređaja (Android Keystore / iOS Keychain), nikad u logovima ni u rezervnoj kopiji.
- Obaveštenja (upozorenja, poruke iz HA, muzika) pravi sam uređaj iz podataka koje prima od HA — nema push servera.
- Podešavanja aplikacije su na uređaju; „Rezervna kopija u Home Assistantu” ih po vašem izboru čuva u **vašem** HA (bez tokena, PIN-ova i fotografija).
- Fotografije soba, tlocrt i foto-okvir su samo na uređaju.
- Lični PIN-ovi ukućana i PIN tableta su samo na tom tabletu, kao heš.
- Šifra Wi-Fi mreže za goste je u zaštićenom skladištu uređaja.
- Sat (Wear OS) dobija od telefona samo nazive i stanje dugmadi za auto i sat, a telefonu šalje samo koje je dugme pritisnuto — direktno preko Google Play services (Bluetooth/Wi-Fi), samo između aplikacija potpisanih istim ključem. Android Auto dobija isto. Adresa servera i token ostaju samo u aplikaciji na telefonu.
- Predlozi iz navika i ostale analize dnevnika (baterije, nedeljni pregled) računaju se na uređaju iz podataka vašeg HA.
- MAC adresa servera za buđenje (Wake-on-LAN) čuva se u podešavanjima aplikacije; paket za buđenje ide samo na kućnu mrežu.
- Slike događaja kamere (ako ih uključite) čuva vaš HA u svom /media folderu; aplikacija ih samo prikazuje i briše starije od 7 dana.
- Instalaterski ugovori, uplate, dnevnik servisa i cenovnik postoje samo na telefonu instalatera; u kuću klijenta i na druge servere ne idu.
- Obrada kamere tableta za buđenje ekrana i ključne reči (ako je uključeno) radi na uređaju ili u vašem HA.

## Šta izlazi na internet — samo ako uključite

| Šta | Kome | Kada | Šta tačno |
|---|---|---|---|
| Vremenska prognoza | MET Norway (`api.met.no`) | Ako HA nema prognozu, a vi izaberete MET | Koordinate doma ili telefona zaokružene na ~1 km, najviše na 30 min |
| Provera ažuriranja | GitHub (`api.github.com`) | Ako uključite proveru (ili je ručno pokrenete); u verziji sa Google Play-a je nema, ažurira Play | Vaša IP adresa i da aplikacija traži novu verziju |
| Prepoznavanje govora preko interneta | Google/Apple servis telefona | Samo ako ga izričito izaberete (podrazumevano je na uređaju) | Snimak glasa dok držite dugme |
| Pristup van kuće | Vaš Tailscale, Nabu Casa ili domen | Ako podesite spoljnu adresu | Isto što i kod kuće, šifrovano |
| Assist preko Home Assistant Clouda | Nabu Casa | Ako je tako podešeno u vašem HA | Tekst komande |
| Automatizacija opisana rečima | AI servis podešen u vašem HA (AI Task: OpenAI, Google, Anthropic… ili lokalni Ollama, koji ostaje kod kuće) | Samo kad pritisnete „Napravi predlog” | Vaš opis i spisak uređaja (id i ime) |
| Dodavanje novog Matter uređaja preko Bluetooth-a | Google Play services | Samo dok dodajete uređaj | Ono što Google Play services koristi za uparivanje |

Ništa od ovoga nije uključeno samo od sebe. Analitike, praćenja i reklama nema.

## Centar za kuće (instalaterski server)

Samo ako vaš instalater koristi centar (`hub/`), on sa svog servera čita vaš Home Assistant. Pristupa mu tokenom posebnog servisnog naloga, koji možete opozvati u svakom trenutku.

| Šta se čuva kod instalatera | Šta se ne čuva |
|---|---|
| Nazivi i oznake (entity ID) uređaja koji ne rade i baterija pri kraju, vreme poslednjeg backup-a, nazivi ažuriranja na čekanju, verzija Home Assistanta | Stanja svetala, grejanja, brava i alarma, kamere, prisutnost, istorija |
| Kada se kuća nije javljala (400 dana) | |
| Ugovor o održavanju, uplate, dnevnik servisa | Lozinka vašeg Home Assistanta |
| Ako dobijete pristup klijentskim stranicama: ime, mejl, vreme poslednje prijave, IP adresa i pregledač dok ste prijavljeni, vaše prijave kvara i odobrenja | Lozinka za te stranice (čuva se samo njen PBKDF2 heš) |

Ako instalater uključi upozorenja dežurnom, kad vaša kuća ne odgovara njegov server šalje dežurnom serviseru naziv kuće, vaše ime i šta ne radi: mejlom preko SMTP servera firme ili, ako ga firma koristi, Telegramom (tada poruka prolazi kroz Telegramove servere).

Na isti način serviser dobija i kvar koji prijavite, sa tekstom prijave. Vama na mejl stižu odgovori i zahtevi za odobrenje.

Centar po izboru instalatera pravi rezervne kopije svih ovih podataka. Uvek su šifrovane lozinkom koju zna samo on.

Radnje na daljinu (backup, ažuriranja, restart) instalater pokreće ručno, uz potvrdu (ako je tako ugovoreno, tek kad ih odobrite), i svaka se upisuje u dnevnik koji dobijate u mesečnom izveštaju. Izuzetak je zakazano održavanje: ako ga dogovorite, server instalatera u izabrano vreme sam pravi rezervnu kopiju i, ako je tako dogovoreno, instalira ažuriranja. Plan vidite na svojoj stranici, a ako je ugovoreno da odobravate radnje, bez vašeg odobrenja se ne pokreće i možete ga povući u svakom trenutku. Ovo treba da stoji u ugovoru o održavanju.

## Dozvole na Androidu

| Dozvola | Zašto | Kada se traži |
|---|---|---|
| Internet, multicast | Veza sa Home Assistantom; pronalaženje servera na mreži (mDNS) | Uvek |
| Približna lokacija | Vreme na mestu gde je telefon | Samo ako to izaberete |
| Mikrofon | Glasovne komande, ključna reč na tabletu, pljesak | Samo pri uključivanju |
| Kamera | Skeniranje QR koda; buđenje tableta kad neko priđe | Samo pri korišćenju |
| NFC | NFC nalepnice | Kad se koriste |
| Obaveštenja | Upozorenja, poruke iz HA, muzika | Samo pri uključivanju |
| Usluga u prvom planu, pokretanje posle restarta | Poruke iz HA i kad je aplikacija zatvorena | Samo ako to uključite |
| Instaliranje paketa | Ažuriranje sa GitHub izdanja (posle provere SHA-256) | Pri prvom ažuriranju |

## Demo aplikacija

„Open Smart Home Demo” radi sa izmišljenom kućom ugrađenom u aplikaciju, bez Home Assistanta i bez interneta.

Pitanja i prijave: GitHub → Issues (za bezbednosne propuste: Security → Report a vulnerability).
