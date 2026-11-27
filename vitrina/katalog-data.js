// Katalog predmeta (kao Discogs): svaki predmet ima svoju stranu sa svim oglasima, istorijom prodaja i „Imam / Želim“.
// id je trajna adresa (/katalog/<id>) i čuva se u oglasu (catalog_id) i u oznakama korisnika, pa se ne menja.
// gtin povezuje predmet sa cenama u prodavnicama. reci: dodatne reči po kojima se oglas prepoznaje.
"use strict";

const KATALOG = [
  // Društvene igre
  { id: "gloomhaven", naziv: "Gloomhaven", kat: "drustvene", brend: "Cephalofair", godina: 2017, opis: "Kooperativna kampanja za 1–4 igrača, 95 scenarija." },
  { id: "azul-summer-pavilion", naziv: "Azul: Summer Pavilion", kat: "drustvene", brend: "Next Move", godina: 2019, gtin: "2000000000066", opis: "Treća igra iz Azul porodice, 2–4 igrača." },
  { id: "wingspan", naziv: "Wingspan", kat: "drustvene", brend: "Stonemaier", godina: 2019, gtin: "2000000000073", opis: "Igra o pticama, 1–5 igrača, osnovna kutija." },
  { id: "terraforming-mars", naziv: "Terraforming Mars", kat: "drustvene", brend: "FryxGames", godina: 2016, gtin: "2000000000080", opis: "Strateška igra za 1–5 igrača." },
  { id: "catan", naziv: "Catan – osnovna igra", kat: "drustvene", brend: "Kosmos", godina: 1995, gtin: "2000000000097", opis: "Srpsko izdanje osnovne igre." },
  { id: "brass-birmingham", naziv: "Brass: Birmingham", kat: "drustvene", brend: "Roxley", godina: 2018 },
  { id: "spirit-island", naziv: "Spirit Island", kat: "drustvene", brend: "Greater Than Games", godina: 2017 },
  // Kartice
  { id: "pokemon-base-charizard", naziv: "Pokémon Base Set Charizard (Unlimited)", kat: "kartice", brend: "Pokémon", godina: 1999, broj: "4/102", reci: ["charizard", "base"], opis: "Holo kartica iz prvog engleskog seta." },
  { id: "yugioh-blue-eyes-lob", naziv: "Yu-Gi-Oh! Blue-Eyes White Dragon LOB 1st Edition", kat: "kartice", brend: "Konami", godina: 2002, broj: "LOB-001", reci: ["blue-eyes", "lob"] },
  { id: "mtg-dominaria-united-box", naziv: "MTG Dominaria United Draft Booster Box", kat: "kartice", brend: "Wizards of the Coast", godina: 2022, gtin: "2000000000103", opis: "36 draft bustera." },
  { id: "pokemon-sv-etb", naziv: "Pokémon Scarlet & Violet Elite Trainer Box", kat: "kartice", brend: "Pokémon", godina: 2023, gtin: "2000000000127" },
  { id: "pokemon-sv-booster", naziv: "Pokémon Scarlet & Violet Booster Pack", kat: "kartice", brend: "Pokémon", godina: 2023, gtin: "2000000000110" },
  // Figure
  { id: "funko-witcher-geralt", naziv: "Funko Pop! The Witcher – Geralt", kat: "figure", brend: "Funko", godina: 2020, gtin: "2000000000035", reci: ["geralt"] },
  { id: "funko-darth-vader-01", naziv: "Funko Pop! Star Wars Darth Vader #01", kat: "figure", brend: "Funko", godina: 2011, broj: "01", gtin: "2000000000042" },
  { id: "hot-toys-iron-man-mk3", naziv: "Hot Toys Iron Man Mark III 1:6", kat: "figure", brend: "Hot Toys", godina: 2008, gtin: "2000000000059" },
  { id: "w40k-combat-patrol-space-marines", naziv: "Warhammer 40k Space Marines (Combat Patrol)", kat: "figure", brend: "Games Workshop", godina: 2023, gtin: "2000000000134", reci: ["space marine"] },
  // Stripovi
  { id: "zagor-knjiga-1", naziv: "Zagor – knjiga 1 (Veseli četvrtak)", kat: "stripovi", brend: "Veseli četvrtak", gtin: "zagor-knjiga-1" },
  { id: "dylan-dog-1", naziv: "Dylan Dog br. 1 – Zora živih mrtvaca", kat: "stripovi", brend: "Dnevnik", godina: 1986, broj: "1" },
  { id: "alan-ford-1", naziv: "Alan Ford br. 1 – Grupa TNT", kat: "stripovi", brend: "Vjesnik", godina: 1972, broj: "1" },
  // Retro
  { id: "game-boy-dmg-01", naziv: "Nintendo Game Boy (DMG-01)", kat: "retro", brend: "Nintendo", godina: 1989, reci: ["dmg-01", "game boy"] },
  { id: "playstation-1-scph-1002", naziv: "Sony PlayStation (SCPH-1002)", kat: "retro", brend: "Sony", godina: 1995, reci: ["playstation 1", "scph-1002"] },
  { id: "sega-mega-drive-2", naziv: "Sega Mega Drive II", kat: "retro", brend: "Sega", godina: 1993, reci: ["mega drive"] },
  { id: "8bitdo-sn30-pro", naziv: "8BitDo SN30 Pro kontroler", kat: "retro", brend: "8BitDo", godina: 2018, gtin: "2000000000141" },
  // Vinil
  { id: "pink-floyd-dark-side", naziv: "Pink Floyd – The Dark Side of the Moon", kat: "vinil", brend: "Harvest", godina: 1973, reci: ["dark side"] },
  { id: "riblja-corba-kost-u-grlu", naziv: "Riblja Čorba – Kost u grlu", kat: "vinil", brend: "PGP RTB", godina: 1979, reci: ["kost u grlu"] },
  // Numizmatika
  { id: "dinar-1904-petar-i", naziv: "Srebrni dinar 1904 – Petar I", kat: "numizmatika", brend: "Kraljevina Srbija", godina: 1904 },
  // LEGO
  { id: "lego-75192", naziv: "LEGO Star Wars 75192 Millennium Falcon UCS", kat: "lego", brend: "LEGO", godina: 2017, broj: "75192", gtin: "2000000000011" },
  { id: "lego-21318", naziv: "LEGO Ideas 21318 Tree House", kat: "lego", brend: "LEGO", godina: 2019, broj: "21318", gtin: "2000000000028" },
  { id: "lego-75252", naziv: "LEGO Star Wars 75252 Imperial Star Destroyer UCS", kat: "lego", brend: "LEGO", godina: 2019, broj: "75252" },
  { id: "lego-75313", naziv: "LEGO Star Wars 75313 AT-AT UCS", kat: "lego", brend: "LEGO", godina: 2021, broj: "75313" },
];

// Demo: koliko kolekcionara ima / želi predmet (na serveru dolazi iz baze)
const KATALOG_BROJEVI = {
  "gloomhaven": { imam: 14, zelim: 9 }, "wingspan": { imam: 22, zelim: 6 }, "pokemon-base-charizard": { imam: 5, zelim: 31 },
  "lego-75192": { imam: 4, zelim: 17 }, "game-boy-dmg-01": { imam: 11, zelim: 8 }, "pink-floyd-dark-side": { imam: 9, zelim: 12 },
  "funko-witcher-geralt": { imam: 7, zelim: 5 }, "yugioh-blue-eyes-lob": { imam: 3, zelim: 14 }, "terraforming-mars": { imam: 18, zelim: 4 },
};
