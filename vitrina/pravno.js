// Pravila korišćenja i politika privatnosti nekomercijalnog projekta koji vodi fizičko lice (bez firme).
"use strict";

const PRAVNO_DATUM = "27. novembar 2026.";
const KONTAKT = "podrska@geeksrbija.in.rs";
const mejl = `<a class="link" href="mailto:${KONTAKT}">${KONTAKT}</a>`;
const pravnaStrana = (naslov, uvod, delovi) => `<article class="section legal">
  <span class="eyebrow">${ikona("shield", "sm")} Važi od ${PRAVNO_DATUM}</span><h1>${naslov}</h1>
  <p class="lead">${uvod}</p>
  <nav class="legal-toc" aria-label="Sadržaj"><ol>${delovi.map(([id, n]) => `<li><a href="#${id}" data-scroll="${id}">${n}</a></li>`).join("")}</ol></nav>
  ${delovi.map(([id, n, tekst]) => `<section id="${id}"><h2>${n}</h2>${tekst}</section>`).join("")}
  <p class="muted small" style="margin-top:32px">Pitanja: ${mejl}. Vidi i <a class="link" href="${naslov.startsWith("Pravila") ? "/privatnost" : "/uslovi"}">${naslov.startsWith("Pravila") ? "Politiku privatnosti" : "Pravila korišćenja"}</a>.</p>
</article>`;

RUTE.uslovi = () => ({ naslov: "Pravila korišćenja", html: pravnaStrana("Pravila korišćenja",
  "Geek Srbija je mesto gde kolekcionari objavljuju oglase, licitiraju, menjaju se i dogovaraju kupovinu. Korišćenjem sajta i pravljenjem naloga prihvataš ova pravila.", [
  ["sta-je", "1. Šta je Geek Srbija", `<p>Geek Srbija (u daljem tekstu: „mi“, „sajt“) je <b>nekomercijalni projekat</b> koji je napravio jedan kolekcionar, kao fizičko lice, da pomogne ljudima iz istog hobija. Iza sajta ne stoji firma. Korišćenje je besplatno: ne naplaćujemo objavu oglasa ni proviziju na prodaju i ne prikazujemo reklame.</p>
    <p>Sajt je oglasna platforma. Kupoprodaja, razmena i dogovor o plaćanju i slanju odvijaju se direktno između korisnika. <b>Mi nismo strana u tim ugovorima</b>, ne primamo novac u ime korisnika i ne garantujemo za predmete, njihov opis ni za ispunjenje dogovora.</p>`],
  ["nalog", "2. Nalog", `<ul><li>Za objavu oglasa, licitiranje, ponude, poruke i ocene potreban je nalog. Nalog smeju da prave osobe starije od 15 godina; za mlađe od 18 kupovinu treba da odobri roditelj.</li>
    <li>Podaci pri registraciji moraju biti tačni. Jedna osoba koristi jedan nalog; korisničko ime ne sme da vređa ili da se lažno predstavlja kao druga osoba ili prodavnica.</li>
    <li>Ti si odgovoran za čuvanje lozinke i za sve što se radi sa tvog naloga.</li></ul>`],
  ["oglasi", "3. Oglasi", `<ul><li>Oglašavaš samo ono što stvarno imaš i smeš da prodaš. Opis, stanje i fotografije moraju odgovarati predmetu; nedostaci i oštećenja moraju biti navedeni.</li>
    <li>Fotografije moraju biti tvoje ili moraš imati pravo da ih koristiš.</li>
    <li>Cena je u dinarima i odnosi se na ceo predmet ili paket iz oglasa. Kada je predmet prodat, označi oglas kao prodat.</li>
    <li>Objavom nam daješ besplatno pravo da tekst i fotografije oglasa prikazujemo na sajtu i u aplikaciji, dok je oglas objavljen.</li></ul>`],
  ["zabranjeno", "4. Šta je zabranjeno", `<ul><li>Falsifikati, kopije i replike predstavljene kao originali; ukradeni predmeti.</li>
    <li>Oružje i municija, droge, lekovi, predmeti čija je prodaja zakonom zabranjena ili zahteva dozvolu, kao i kulturna dobra koja se ne smeju iznositi ili prodavati bez odobrenja.</li>
    <li>Nacistička i druga obeležja koja podstiču mržnju (osim ako je reč o istorijskim predmetima uz jasan kontekst i u skladu sa zakonom).</li>
    <li>Spam, lažni oglasi, podizanje cene sopstvenim ponudama na licitaciji, ocene koje nisu posledica stvarne kupovine.</li>
    <li>Uvrede, pretnje, uznemiravanje i deljenje tuđih ličnih podataka.</li>
    <li>Navođenje kupaca da plate van dogovora na sumnjive račune ili da otkriju podatke sa kartice.</li></ul>`],
  ["licitacije", "5. Licitacije, ponude i razmena", `<ul><li><b>Ponuda na licitaciji je obavezujuća.</b> Kada licitacija istekne, najviša ponuda pobeđuje i kupac i prodavac treba da se dogovore o plaćanju i preuzimanju u razumnom roku.</li>
    <li>Ako u poslednja dva minuta stigne nova ponuda, licitacija se produžava za dva minuta.</li>
    <li>Ponuda za nižu cenu postaje dogovor kada je prodavac prihvati; oglas se tada označava kao prodat tom kupcu.</li>
    <li>Ko više puta ne ispoštuje dobijenu licitaciju ili prihvaćenu ponudu, može dobiti ograničenje ili gubi nalog.</li></ul>`],
  ["placanje", "6. Plaćanje, slanje i rizik", `<p>Način plaćanja i slanja dogovaraju kupac i prodavac. Preporučujemo lično preuzimanje ili slanje sa otkupninom za skuplje predmete i proveru recenzija pre plaćanja. Oznaka „Proveren prodavac“ znači da prodavac ima istoriju dobrih prodaja ili je proveren, ali <b>nije garancija</b>. Ako prodavac posluje kao firma ili preduzetnik, kupac ima i prava iz Zakona o zaštiti potrošača prema tom prodavcu.</p>`],
  ["ocene", "7. Recenzije i događaji", `<p>Recenziju možeš ostaviti samo prodavcu sa kojim si stvarno trgovao. Mora biti istinita i pristojna. Događaje koje predlažu korisnici ili koji su preuzeti sa javnih kalendara pregledamo pre objave, ali za tačnost termina i organizaciju odgovara organizator.</p>`],
  ["moderacija", "8. Prijave i moderacija", `<p>Svaki oglas, poruku i korisnika možeš prijaviti. Moderatori mogu ukloniti sadržaj, ograničiti ili blokirati nalog ako se krše ova pravila ili zakon. Odluke se upisuju u interni dnevnik. Na odluku se možeš žaliti na ${mejl}.</p>`],
  ["odgovornost", "9. Ograničenje odgovornosti", `<p>Sajt pružamo „takav kakav jeste“ i trudimo se da radi bez prekida, ali ne odgovaramo za štetu nastalu iz dogovora između korisnika, netačnih oglasa, prekida u radu ili gubitka podataka, osim kada je šteta nastala našom namerom ili krajnjom nepažnjom. Cene „novo u prodavnicama“ i podaci sa spoljnih izvora su informativni.</p>`],
  ["prestanak", "10. Brisanje naloga i izmene pravila", `<p>Nalog možeš ugasiti u svakom trenutku: piši nam na ${mejl} sa adrese naloga. Pravila možemo menjati; o bitnim izmenama obaveštavamo na sajtu najmanje 8 dana unapred, a nastavak korišćenja posle toga znači prihvatanje.</p>`],
  ["pravo", "11. Merodavno pravo", `<p>Na ova pravila primenjuje se pravo Republike Srbije. Sporove pokušavamo da rešimo dogovorom; u suprotnom je nadležan stvarno nadležan sud u Beogradu, osim ako zakon za potrošače ne određuje drugačije.</p>`],
]) });

RUTE.privatnost = () => ({ naslov: "Politika privatnosti", html: pravnaStrana("Politika privatnosti",
  "Ovde piše koje podatke o tebi obrađujemo, zašto, koliko dugo i koja prava imaš, u skladu sa Zakonom o zaštiti podataka o ličnosti („Sl. glasnik RS“, br. 87/2018).", [
  ["rukovalac", "1. Ko obrađuje podatke", `<p>Rukovalac podacima je fizičko lice koje vodi nekomercijalni projekat Geek Srbija (sajt geeksrbija.in.rs), bez firme i bez komercijalne namere. Podatke obrađujemo samo da bi sajt radio, ne prodajemo ih i ne koristimo za reklame. Za sva pitanja o podacima i za ostvarivanje prava piši na ${mejl}; na zahtev ti dostavljamo i lične podatke rukovaoca.</p>`],
  ["podaci", "2. Koje podatke prikupljamo", `<ul>
    <li><b>Nalog:</b> e-mail adresa, korisničko ime, lozinka (čuva se samo u šifrovanom obliku), ime i prezime, broj telefona, grad i opis profila ako ih uneseš. Ime i prezime i broj telefona su privatni: drugi ih vide samo ako sam izabereš da ih prikažeš (telefon samo prijavljenim korisnicima).</li>
    <li><b>Ono što objaviš:</b> oglasi sa fotografijama, ponude na licitacijama, ponude za nižu cenu, kolekcija (polica), potrage „Tražim“, recenzije, predlozi događaja, prijave na događaje.</li>
    <li><b>Poruke</b> koje razmenjuješ sa drugim korisnicima, uključujući ponude za razmenu. Poruke vide samo dvoje učesnika razgovora. Kad je poruka prijavljena (od strane korisnika ili automatske zaštite od prevara), moderator vidi tu poruku i najviše 10 poruka pre i posle nje iz istog razgovora, samo radi provere prijave; svaki takav pregled se beleži.</li>
    <li><b>Podešavanja:</b> lista želja, praćeni prodavci i oglasi, blokirani korisnici, oznake „imam / želim“, izbor e-mail i push obaveštenja.</li>
    <li><b>Push obaveštenja:</b> ako ih uključiš, adresa push servisa tvog pregledača i ključevi za šifrovanje poruka (bez broja telefona).</li>
    <li><b>Tehnički podaci:</b> IP adresa i podaci o pregledaču u sistemskim zapisima servera i servisa za zaštitu (kratkotrajno, radi bezbednosti).</li></ul>
    <p>Ne prikupljamo JMBG, podatke o platnim karticama ni brojeve računa. Plaćanje se dogovara direktno između korisnika.</p>`],
  ["svrhe", "3. Zašto i na osnovu čega", `<ul>
    <li><b>Rad naloga i sajta</b> (objava, licitacije, poruke, obaveštenja o tvojim oglasima i ponudama): izvršenje ugovora, odnosno ovih Pravila korišćenja.</li>
    <li><b>Bezbednost, sprečavanje prevara i moderacija</b> (prijave, filter reči, blokade): legitimni interes da sajt bude bezbedan.</li>
    <li><b>E-mail i push obaveštenja:</b> tvoja saglasnost, koju isključuješ u podešavanjima naloga ili na uređaju u svakom trenutku.</li>
    <li><b>Ispunjavanje zakonskih obaveza</b> kada to zatraži nadležni organ.</li></ul>
    <p>Podatke ne prodajemo, ne koristimo za reklame i nemamo pratioce za oglašavanje ni analitiku trećih strana.</p>`],
  ["javno", "4. Šta je javno vidljivo", `<p>Korisničko ime, grad, opis profila, ime i prezime i broj telefona ako si izabrao da ih prikažeš, oglasi, ponude na licitacijama (korisničko ime i iznos), recenzije, javna polica i javne potrage, kao i to da dolaziš kao prodavac na događaj. Tvoja e-mail adresa, poruke, lista želja, koga pratiš i koga si blokirao <b>nisu javni</b>.</p>`],
  ["obradjivaci", "5. Ko još učestvuje u obradi", `<ul>
    <li><b>Supabase</b> (baza podataka, nalozi, fotografije, slanje obaveštenja), serveri u Evropskoj uniji (Irska).</li>
    <li><b>Superhosting</b> (Srbija): hosting sajta i slanje e-mailova.</li>
    <li><b>Cloudflare</b>: zaštita i brže učitavanje sajta.</li>
    <li><b>Google Fonts i jsDelivr</b>: fontovi i biblioteka za vezu sa bazom; <b>Google mape</b> na stranama događaja (učitavaju se samo kada otvoriš događaj).</li>
    <li><b>Push servisi</b> proizvođača pregledača (npr. Google za Chrome), samo za isporuku push obaveštenja koja si uključio.</li></ul>
    <p>Sa obrađivačima postoje ugovori ili uslovi koji obezbeđuju zaštitu podataka; prenos u treće zemlje ide uz mehanizme zaštite propisane zakonom.</p>`],
  ["rokovi", "6. Koliko dugo čuvamo", `<ul><li>Podatke naloga i objavljeni sadržaj dok imaš nalog. Posle brisanja naloga brišemo ih u roku od 30 dana, osim ako zakon ne traži duže čuvanje ili traje spor.</li>
    <li>Obaveštenja i tehničke zapise do 90 dana; dnevnik moderacije do 2 godine.</li>
    <li>Rezervne kopije baze se prepisuju u redovnim ciklusima.</li></ul>`],
  ["prava", "7. Tvoja prava", `<p>Imaš pravo na pristup podacima, ispravku, brisanje, ograničenje obrade, prenosivost i prigovor, kao i da u svakom trenutku povučeš saglasnost (bez uticaja na raniju obradu). Zahtev pošalji na ${mejl} sa adrese naloga; odgovaramo u roku od 30 dana. Ako smatraš da su ti prava povređena, možeš podneti pritužbu <a class="link" href="https://www.poverenik.rs" target="_blank" rel="noopener">Povereniku za informacije od javnog značaja i zaštitu podataka o ličnosti</a>.</p>`],
  ["kolacici", "8. Kolačići i lokalno skladište", `<p>Ne koristimo reklamne ni analitičke kolačiće. Pregledač čuva samo ono što je neophodno za rad: prijavu (sesiju), izbor teme, nacrte i podešavanja, kao i kopiju aplikacije za rad bez interneta. Cloudflare može postaviti tehnički kolačić radi zaštite od napada.</p>`],
  ["deca", "9. Maloletnici", `<p>Sajt nije namenjen deci mlađoj od 15 godina. Ako saznamo da je nalog napravilo dete mlađe od 15 godina bez saglasnosti roditelja, brišemo ga.</p>`],
  ["izmene", "10. Izmene", `<p>O bitnim izmenama ove politike obaveštavamo na sajtu. Datum poslednje izmene piše na vrhu strane.</p>`],
]) });

/* ---------- o sajtu ---------- */
RUTE["o-sajtu"] = () => ({ naslov: "O sajtu", html: `<article class="section legal">
  <span class="eyebrow">${ikona("shield", "sm")} O sajtu</span><h1>Šta je Geek Srbija</h1>
  <p class="lead">Geek Srbija je besplatan oglasnik i pijaca za kolekcionare iz Srbije: figure, kartice (Pokémon, Magic, Yu-Gi-Oh!), stripovi, LEGO, retro konzole i igre, gramofonske ploče, CD-ovi i kasete, odeća, stare tablice, knjige, društvene igre, manga, sličice, modeli, minijature, novac i marke.</p>
  <section><h2>Šta možeš da radiš</h2><ul>
    <li><b>Kupuj i prodaj</b> po fiksnoj ceni, šalji ponude ili pokreni <a class="link" href="/oglasi?tip=licitacija">licitaciju</a>.</li>
    <li><b>Menjaj</b>: ponudi razmenu za oglas ili nađi kolekcionare kojima je višak baš ono što tebi fali.</li>
    <li><b>Vodi kolekciju</b> i <a class="link" href="/serijali">serijale</a> (npr. Zagor, Alan Ford, albumi sličica): označi šta imaš, šta ti fali i duplikate.</li>
    ${KATALOG_UKLJUCEN ? `<li><b>Katalog</b>: kolekcionari zajedno prave <a class="link" href="/katalog">katalog predmeta</a> sa podacima ko ima i ko traži.</li>` : ""}
    <li><b>Događaji</b>: <a class="link" href="/dogadjaji">sajmovi stripa, turniri i buvljaci</a> širom Srbije, i ko od prodavaca dolazi.</li>
  </ul></section>
  <section><h2>Ko stoji iza sajta</h2>
    <p>Sajt je nekomercijalni projekat jednog kolekcionara, napravljen da pomogne ljudima u istom hobiju. Objavljivanje oglasa je besplatno, a sajt ne učestvuje u plaćanju: dogovor je direktno između kupca i prodavca. Saveti za sigurnu kupovinu su na strani <a class="link" href="/bezbedna-kupovina">Kako da kupuješ bezbedno</a>.</p>
    <p>Kontakt: ${mejl}.</p></section>
</article>` });
