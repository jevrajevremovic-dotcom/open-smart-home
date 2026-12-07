// Demo katalog. Kasnije ovo dolazi iz baze (API).
const KATEGORIJE = [
  { id: "drustvene", naziv: "Društvene igre", ikona: "dice", boja: "#C2410C" },
  { id: "kartice", naziv: "Kartice (TCG)", ikona: "cards", boja: "#7C3AED" },
  { id: "figure", naziv: "Figure", ikona: "figure", boja: "#0E7490" },
  { id: "stripovi", naziv: "Stripovi i manga", ikona: "comic", boja: "#DC2626" },
  { id: "videoigre", naziv: "Video igre i konzole", ikona: "gamepad", boja: "#4338CA" },
  { id: "muzika", naziv: "Muzika: ploče, CD, kasete", ikona: "vinyl", boja: "#1F1A2E" },
  { id: "numizmatika", naziv: "Novac, marke i razglednice", ikona: "coins", boja: "#A16207" },
  { id: "lego", naziv: "LEGO", ikona: "brick", boja: "#BE123C" },
  { id: "slicice", naziv: "Sličice i albumi", ikona: "sticker", boja: "#047857" },
  { id: "modeli", naziv: "Modeli i autići", ikona: "car", boja: "#9A3412" },
  { id: "minijature", naziv: "Minijature i wargaming", ikona: "sword", boja: "#374151" },
  { id: "igracke", naziv: "Igračke", ikona: "robot", boja: "#0369A1" },
  { id: "film", naziv: "Filmovi i serije", ikona: "film", boja: "#7F1D1D" },
  { id: "odeca", naziv: "Odeća", ikona: "shirt", boja: "#86198F" },
  { id: "tablice", naziv: "Stare tablice", ikona: "plate", boja: "#1E3A8A" },
  { id: "knjige", naziv: "Knjige", ikona: "book", boja: "#3F6212" },
];
// Vrste stripova (podkategorije kategorije „stripovi“) i prepoznavanje iz naslova
const PODKATEGORIJE = {
  stripovi: [
    { id: "manga", naziv: "Manga", opis: "One Piece, Naruto, Berserk…", re: /manga|one piece|naruto|dragon ball|berserk|attack on titan|death note|bleach|jojo|chainsaw|demon slayer|my hero|tokyo ghoul|vagabond/ },
    { id: "bonelli", naziv: "Bonelli", opis: "Zagor, Tex, Dylan Dog, Mister No…", re: /zagor|\btex\b|dylan dog|dilan dog|mister no|martin myst|nathan never|julia|dampyr|ken parker|komandant mark|kapetan mark|bonelli|magi[cč]ni vetar/ },
    { id: "americki", naziv: "Američki", opis: "Marvel, DC, Image…", re: /batman|superman|spider|spajder|x-men|marvel|avengers|osvetnici|flash|hulk|wolverine|daredevil|wonder woman|watchmen|walking dead|sandman|\bsaga\b|hellboy|deadpool|justice league|dc comics|image comics/ },
    { id: "evropski", naziv: "Evropski", opis: "Asterix, Alan Ford, Thorgal…", re: /asterix|asteriks|tintin|lucky luke|tali[cč]ni tom|blueberry|thorgal|alan ford|corto maltese|spirou|largo winch|[sš]trumpf|smurf|valerian|\bblek\b|mirko i slavko|diabolik/ },
    { id: "ostalo", naziv: "Ostalo", opis: "Domaći, albumi, fanzini…" }],
  drustvene: [
    { id: "strateske", naziv: "Strateške (euro igre)", opis: "Wingspan, Terraforming Mars…", re: /wingspan|terraforming|brass|scythe|twilight|ark nova|everdell|agricola|strateg/ },
    { id: "porodicne", naziv: "Porodične", opis: "Catan, Carcassonne, Azul…", re: /carcassonne|ticket to ride|catan|azul|kingdomino|splendor|porodi/ },
    { id: "kooperativne", naziv: "Kooperativne", opis: "Pandemic, Gloomhaven…", re: /pandemic|spirit island|gloomhaven|hanabi|the crew|arkham|kooperativ/ },
    { id: "party", naziv: "Party igre", opis: "Codenames, Dixit, Alias…", re: /codenames|dixit|exploding|\buno\b|party|activity|alias|taboo/ },
    { id: "ostalo", naziv: "Ostalo", opis: "Šah, puzzle, dečije igre…" }],
  kartice: [
    { id: "pokemon", naziv: "Pokémon", opis: "", re: /pok[eé]mon|pikachu|charizard/ },
    { id: "magic", naziv: "Magic: The Gathering", opis: "", re: /magic|\bmtg\b/ },
    { id: "yugioh", naziv: "Yu-Gi-Oh!", opis: "", re: /yu-?gi/ },
    { id: "sportske", naziv: "Sportske kartice", opis: "Panini, Topps, NBA…", re: /topps|\bnba\b|sportsk|fudbalsk[ae] kartic/ },
    { id: "ostalo", naziv: "Ostalo", opis: "Lorcana, One Piece TCG…" }],
  figure: [
    { id: "funko", naziv: "Funko Pop!", opis: "", re: /funko/ },
    { id: "akcione", naziv: "Akcione figure", opis: "Marvel Legends, Hot Toys, NECA…", re: /marvel legends|action figure|hot toys|mcfarlane|neca|akcion/ },
    { id: "anime", naziv: "Anime figure", opis: "Figma, Nendoroid, Banpresto…", re: /anime|figma|nendoroid|banpresto/ },
    { id: "statue", naziv: "Statue i biste", opis: "", re: /statu|bista|\bbust\b|1\/4|1\/6/ },
    { id: "ostalo", naziv: "Ostalo", opis: "" }],
  videoigre: [
    { id: "konzole", naziv: "Konzole", opis: "PlayStation, Nintendo, Xbox…", re: /konzol|console/ },
    { id: "playstation", naziv: "PlayStation igre", opis: "PS3, PS4, PS5", re: /ps[345]\b|playstation [345]/ },
    { id: "nintendo", naziv: "Nintendo igre", opis: "Switch, Wii, 3DS", re: /switch|\bwii\b|3ds/ },
    { id: "xbox", naziv: "Xbox igre", opis: "", re: /xbox/ },
    { id: "pc", naziv: "PC igre", opis: "", re: /\bpc\b|steam/ },
    { id: "retro", naziv: "Retro", opis: "PS1, NES, Sega, Game Boy…", re: /\bps1\b|\bps2\b|\bnes\b|snes|sega|atari|commodore|game ?boy|retro/ },
    { id: "oprema", naziv: "Oprema i dodaci", opis: "Kontroleri, kablovi…", re: /d[žz]ojstik|kontroler|controller|punja[cč]/ }],
  muzika: [
    { id: "ploce", naziv: "Gramofonske ploče", opis: "LP, singlovi", re: /\blp\b|vinil|plo[čc]a|gramofon/ },
    { id: "cd", naziv: "CD", opis: "", re: /\bcd\b|compact disc/ },
    { id: "kasete", naziv: "Kasete", opis: "", re: /kaset|\bmc\b/ },
    { id: "ostalo", naziv: "Ostalo", opis: "Gramofoni, posteri, DVD koncerti…" }],
  numizmatika: [
    { id: "kovanice", naziv: "Kovanice", opis: "", re: /kovanic|nov[čc]i[ćc]|kovan/ },
    { id: "novcanice", naziv: "Novčanice", opis: "", re: /nov[čc]anic/ },
    { id: "marke", naziv: "Poštanske marke", opis: "", re: /mark[ae]\b|markic|filatel|\bfdc\b/ },
    { id: "razglednice", naziv: "Razglednice", opis: "", re: /razglednic/ },
    { id: "medalje", naziv: "Medalje i ordenje", opis: "", re: /medalj|orden/ },
    { id: "ostalo", naziv: "Ostalo", opis: "" }],
  lego: [
    { id: "starwars", naziv: "Star Wars", opis: "", re: /star wars/ },
    { id: "technic", naziv: "Technic", opis: "", re: /technic/ },
    { id: "city", naziv: "City", opis: "", re: /\bcity\b/ },
    { id: "ideas", naziv: "Ideas i Icons", opis: "Kompleti za odrasle", re: /ideas|creator expert|icons/ },
    { id: "harrypotter", naziv: "Harry Potter", opis: "", re: /harry potter/ },
    { id: "ostalo", naziv: "Ostalo", opis: "Ninjago, Friends, delovi…" }],
  slicice: [
    { id: "fudbal", naziv: "Fudbal i sport", opis: "Euro, Svetsko prvenstvo…", re: /euro|svetsko|mundijal|world cup|fudbal|liga|uefa/ },
    { id: "crtani", naziv: "Crtani i filmovi", opis: "Disney, Marvel…", re: /disney|diznij|crtan|film/ },
    { id: "anime", naziv: "Anime i igre", opis: "Pokémon, Dragon Ball…", re: /pok[eé]mon|anime|dragon ball/ },
    { id: "albumi", naziv: "Albumi", opis: "Puni i prazni albumi", re: /album/ },
    { id: "ostalo", naziv: "Ostalo", opis: "" }],
  modeli: [
    { id: "autici", naziv: "Autići", opis: "Hot Wheels, Matchbox…", re: /hot wheels|matchbox|auti[ćc]/ },
    { id: "modeli", naziv: "Modeli vozila", opis: "1:18, 1:24, 1:43", re: /1:18|1:24|1:43|diecast|die-cast/ },
    { id: "makete", naziv: "Makete i kitovi", opis: "Revell, Tamiya, Airfix…", re: /maket|\bkit\b|revell|tamiya|airfix/ },
    { id: "vozici", naziv: "Vozići", opis: "Märklin, Piko…", re: /vozi[ćc]|m[äa]rklin|piko/ },
    { id: "ostalo", naziv: "Ostalo", opis: "" }],
  minijature: [
    { id: "warhammer40k", naziv: "Warhammer 40k", opis: "", re: /40k|space marine|warhammer 40/ },
    { id: "sigmar", naziv: "Age of Sigmar", opis: "", re: /sigmar|\baos\b/ },
    { id: "rpg", naziv: "D&D i RPG", opis: "", re: /d&d|dungeons|\brpg\b|pathfinder/ },
    { id: "boje", naziv: "Boje i alat", opis: "", re: /citadel|boj[ae]\b|vallejo|kist/ },
    { id: "ostalo", naziv: "Ostalo", opis: "" }],
  igracke: [
    { id: "retro", naziv: "Retro igračke", opis: "He-Man, Transformers…", re: /he-man|transformers|tamagotchi|retro|gi joe/ },
    { id: "lutke", naziv: "Lutke", opis: "Barbie i druge", re: /barbie|lutk/ },
    { id: "plisane", naziv: "Plišane", opis: "", re: /pli[šs]/ },
    { id: "kinder", naziv: "Kinder figurice", opis: "", re: /kinder/ },
    { id: "ostalo", naziv: "Ostalo", opis: "" }],
  film: [
    { id: "dvd", naziv: "DVD", opis: "", re: /\bdvd\b/ },
    { id: "bluray", naziv: "Blu-ray i 4K", opis: "", re: /blu-?ray|\b4k\b|uhd|steelbook/ },
    { id: "vhs", naziv: "VHS", opis: "", re: /\bvhs\b/ },
    { id: "posteri", naziv: "Posteri", opis: "", re: /poster/ },
    { id: "ostalo", naziv: "Ostalo", opis: "" }],
  odeca: [
    { id: "majice", naziv: "Majice", opis: "", re: /majic|t-?shirt/ },
    { id: "duksevi", naziv: "Duksevi", opis: "", re: /duks|hoodie/ },
    { id: "jakne", naziv: "Jakne", opis: "", re: /jakn/ },
    { id: "kape", naziv: "Kape", opis: "", re: /\bkap[aeu]\b|ka[čc]ket/ },
    { id: "cosplay", naziv: "Cosplay", opis: "", re: /cosplay/ },
    { id: "ostalo", naziv: "Ostalo", opis: "" }],
  tablice: [
    { id: "jugoslovenske", naziv: "Jugoslovenske", opis: "SFRJ, SRJ", re: /sfrj|jugosl|\byu\b/ },
    { id: "srpske", naziv: "Srpske", opis: "", re: /srbij|srpsk/ },
    { id: "strane", naziv: "Strane", opis: "", re: /nema[čc]k|italij|austrij|strane|\busa\b/ },
    { id: "ostalo", naziv: "Ostalo", opis: "" }],
  knjige: [
    { id: "fantastika", naziv: "Fantastika i SF", opis: "Tolkin, Pračet, Sapkovski, Dina", re: /tolkien|tolkin|gospodar prstenova|hobit|hari poter|harry potter|pratchett|pra[čc]et|witcher|ve[šs]ter|sapkowski|sapkovski|pesma leda|game of thrones|igra prestola|\bdina\b|dune|asimov|fantastik|epska|naučna fantastika|naucna fantastika|\bsf\b/ },
    { id: "artbook", naziv: "Artbook i vodiči", opis: "The Art of, enciklopedije, knjige o igrama i filmovima", re: /artbook|art of|\bthe art\b|enciklopedij|encyclopedia|vodi[čc]|\bguide\b|making of|kuvar/ },
    { id: "prva", naziv: "Prva izdanja i retkosti", opis: "Prva izdanja, potpisane i stare knjige", re: /prvo izdanje|1\. ?izdanje|first edition|potpis|signed|retk[aoe]|antikvar|predratn/ },
    { id: "edicije", naziv: "Edicije i kompleti", opis: "Biblioteke, sabrana dela, kompleti", re: /edicij|komplet|sabran|biblioteka|kolekcija knjiga|\bset\b/ },
    { id: "strane", naziv: "Na stranom jeziku", opis: "Engleski i drugi jezici", re: /\beng\b|english|na engleskom|hardcover|paperback|\bnem\b/ },
    { id: "decje", naziv: "Dečje knjige", opis: "Slikovnice, bajke, omladinske", re: /de[čc]j|bajk|slikovnic|omladinsk|lektir/ },
    { id: "ostalo", naziv: "Ostalo", opis: "" }],
};
// Izdavači (stripovi i knjige): filter u pretrazi i polje u oglasu. Za oglase bez izabranog izdavača
// izdavač se prepoznaje iz naslova i opisa. „ostalo“ = drugi izdavači.
const IZDAVACI = {
  stripovi: [
    { id: "veseli-cetvrtak", naziv: "Veseli četvrtak", re: /veseli [čc]etvrtak/ },
    { id: "dnevnik", naziv: "Dnevnik", opis: "Lunov magnus strip, Zlatna serija, Stripoteka", re: /\bdnevnik\b|lunov magnus|\blms\b|zlatna serija|stripotek/ },
    { id: "decje-novine", naziv: "Dečje novine", re: /de[čc]je novine|eks almanah/ },
    { id: "politika", naziv: "Politika", opis: "Politikin Zabavnik", re: /politikin zabavnik|\bpolitika\b/ },
    { id: "vjesnik", naziv: "Vjesnik", re: /vjesnik/ },
    { id: "marketprint", naziv: "Marketprint", re: /market ?print/ },
    { id: "ludens", naziv: "Ludens", re: /ludens/ },
    { id: "libellus", naziv: "Libellus", re: /libellus/ },
    { id: "darkwood", naziv: "Darkwood", re: /darkwood/ },
    { id: "system-comics", naziv: "System Comics", re: /system comics/ },
    { id: "carobna-knjiga", naziv: "Čarobna knjiga", re: /[čc]arobna knjiga/ },
    { id: "makondo", naziv: "Makondo", re: /makondo/ },
    { id: "phoenix", naziv: "Phoenix Press", re: /phoenix press/ },
    { id: "golconda", naziv: "Golconda", re: /golconda/ },
    { id: "stripforum", naziv: "Stripforum", re: /stripforum/ },
    { id: "fibra", naziv: "Fibra", re: /\bfibra\b/ },
    { id: "strani", naziv: "Strani izdavači", opis: "Marvel, DC, Image, Viz, Bonelli…", re: /marvel comics|dc comics|image comics|\bviz\b|kodansha|dark horse|sergio bonelli editore|panini comics|dargaud|casterman/ },
    { id: "ostalo", naziv: "Ostali izdavači", opis: "" }],
  knjige: [
    { id: "laguna", naziv: "Laguna", re: /\blaguna\b/ },
    { id: "vulkan", naziv: "Vulkan", re: /vulkan/ },
    { id: "carobna-knjiga", naziv: "Čarobna knjiga", re: /[čc]arobna knjiga/ },
    { id: "prosveta", naziv: "Prosveta", re: /prosvet[ae]/ },
    { id: "nolit", naziv: "Nolit", re: /\bnolit/ },
    { id: "bigz", naziv: "BIGZ", re: /\bbigz\b/ },
    { id: "matica-srpska", naziv: "Matica srpska", re: /matic[ae] srpsk/ },
    { id: "skz", naziv: "Srpska književna zadruga", re: /srpsk[ae] knji[žz]evn[ae] zadrug|\bskz\b/ },
    { id: "narodna-knjiga", naziv: "Narodna knjiga", re: /narodn[ae] knjig/ },
    { id: "rad", naziv: "Rad", opis: "Reč i misao", re: /re[čc] i misao|izdava[čc]ko preduze[ćc]e rad/ },
    { id: "dereta", naziv: "Dereta", re: /dereta/ },
    { id: "geopoetika", naziv: "Geopoetika", re: /geopoetik/ },
    { id: "plato", naziv: "Plato", re: /\bplato\b/ },
    { id: "evro-book", naziv: "Evro Book", re: /evro[ -]?(book|giunti)/ },
    { id: "kreativni-centar", naziv: "Kreativni centar", re: /kreativni centar/ },
    { id: "booka", naziv: "Booka", re: /\bbooka\b/ },
    { id: "strani", naziv: "Strani izdavači", opis: "Penguin, Bloomsbury, HarperCollins…", re: /penguin|bloomsbury|harper ?collins|vintage books|tor books|gollancz|orbit books/ },
    { id: "ostalo", naziv: "Ostali izdavači", opis: "" }],
  drustvene: [
    { id: "asmodee", naziv: "Asmodee", re: /asmodee/ },
    { id: "kosmos", naziv: "Kosmos", re: /\bkosmos\b/ },
    { id: "days-of-wonder", naziv: "Days of Wonder", re: /days of wonder|ticket to ride/ },
    { id: "z-man", naziv: "Z-Man Games", re: /z-?man/ },
    { id: "fantasy-flight", naziv: "Fantasy Flight Games", re: /fantasy flight|\bffg\b/ },
    { id: "cmon", naziv: "CMON", re: /\bcmon\b|cool mini or not/ },
    { id: "stonemaier", naziv: "Stonemaier Games", re: /stonemaier|wingspan|scythe/ },
    { id: "czech-games", naziv: "Czech Games Edition", re: /czech games|\bcge\b|codenames/ },
    { id: "ravensburger", naziv: "Ravensburger", re: /ravensburger/ },
    { id: "hasbro", naziv: "Hasbro", re: /hasbro|monopoly|monopol\b/ },
    { id: "ostalo", naziv: "Ostali izdavači", opis: "" }],
  kartice: [
    { id: "pokemon-company", naziv: "The Pokémon Company", re: /pok[eé]mon/ },
    { id: "wizards", naziv: "Wizards of the Coast", re: /wizards of the coast|magic|\bmtg\b/ },
    { id: "konami", naziv: "Konami", re: /konami|yu-?gi/ },
    { id: "bandai", naziv: "Bandai", re: /bandai|one piece (tcg|card)|dragon ball (super )?card/ },
    { id: "ravensburger", naziv: "Ravensburger", opis: "Lorcana", re: /ravensburger|lorcana/ },
    { id: "topps", naziv: "Topps", re: /topps/ },
    { id: "panini", naziv: "Panini", re: /panini/ },
    { id: "upper-deck", naziv: "Upper Deck", re: /upper deck/ },
    { id: "ostalo", naziv: "Ostali izdavači", opis: "" }],
  figure: [
    { id: "funko", naziv: "Funko", re: /funko/ },
    { id: "hasbro", naziv: "Hasbro", opis: "Marvel Legends, Star Wars Black Series…", re: /hasbro|marvel legends|black series/ },
    { id: "mattel", naziv: "Mattel", re: /mattel|masters of the universe/ },
    { id: "mcfarlane", naziv: "McFarlane Toys", re: /mcfarlane/ },
    { id: "neca", naziv: "NECA", re: /\bneca\b/ },
    { id: "hot-toys", naziv: "Hot Toys", re: /hot toys/ },
    { id: "bandai", naziv: "Bandai", opis: "S.H.Figuarts, Banpresto, Tamashii", re: /bandai|banpresto|figuarts|tamashii|ichiban/ },
    { id: "good-smile", naziv: "Good Smile Company", opis: "Nendoroid, Figma", re: /good smile|nendoroid|figma|max factory/ },
    { id: "kotobukiya", naziv: "Kotobukiya", re: /kotobukiya/ },
    { id: "sideshow", naziv: "Sideshow", re: /sideshow/ },
    { id: "iron-studios", naziv: "Iron Studios", re: /iron studios/ },
    { id: "mezco", naziv: "Mezco", re: /mezco/ },
    { id: "ostalo", naziv: "Ostali proizvođači", opis: "" }],
  videoigre: [
    { id: "sony", naziv: "Sony PlayStation", re: /playstation|\bps[1-5]\b|\bpsp\b|ps vita|\bsony\b/ },
    { id: "nintendo", naziv: "Nintendo", re: /nintendo|switch|\bwii\b|\bds\b|3ds|game ?boy|\bnes\b|snes|gamecube/ },
    { id: "microsoft", naziv: "Microsoft Xbox", re: /xbox|microsoft/ },
    { id: "sega", naziv: "Sega", re: /\bsega\b|mega ?drive|dreamcast|saturn/ },
    { id: "atari", naziv: "Atari", re: /atari/ },
    { id: "commodore", naziv: "Commodore", re: /commodore|\bc64\b|amiga/ },
    { id: "valve", naziv: "Valve", opis: "Steam Deck", re: /steam deck|valve/ },
    { id: "ostalo", naziv: "Ostali proizvođači", opis: "" }],
  muzika: [
    { id: "pgp-rtb", naziv: "PGP RTB / PGP RTS", re: /\bpgp\b|rtb|\brts\b/ },
    { id: "jugoton", naziv: "Jugoton", re: /jugoton/ },
    { id: "zkp-rtlj", naziv: "ZKP RTLJ", re: /zkp|rtlj/ },
    { id: "diskoton", naziv: "Diskoton", re: /diskoton/ },
    { id: "suzy", naziv: "Suzy", re: /\bsuzy\b/ },
    { id: "beograd-disk", naziv: "Beograd Disk", re: /beograd ?disk/ },
    { id: "croatia-records", naziv: "Croatia Records", re: /croatia records/ },
    { id: "city-records", naziv: "City Records", re: /city records/ },
    { id: "komuna", naziv: "Komuna", re: /\bkomuna\b/ },
    { id: "strani", naziv: "Strane izdavačke kuće", opis: "EMI, Columbia, Warner, Universal…", re: /\bemi\b|columbia|warner|universal|polydor|atlantic records|capitol|\bcbs\b|\brca\b|sony music|virgin|island records|decca|parlophone/ },
    { id: "ostalo", naziv: "Ostale izdavačke kuće", opis: "" }],
  numizmatika: [
    { id: "kraljevina", naziv: "Kraljevina Srbija / Jugoslavija", re: /kraljevin|\bshs\b|kralj/ },
    { id: "nbj", naziv: "Narodna banka Jugoslavije", opis: "SFRJ, SRJ", re: /sfrj|\bsrj\b|\bfnrj\b|narodna banka jugoslavije|\bnbj\b/ },
    { id: "nbs", naziv: "Narodna banka Srbije", re: /narodna banka srbije|\bnbs\b|republika srbija/ },
    { id: "ptt", naziv: "PTT i Pošta Srbije", opis: "Marke, FDC, dopisnice", re: /\bptt\b|po[šs]ta srbije|\bfdc\b|dopisnic/ },
    { id: "strani", naziv: "Strane zemlje", re: /nema[čc]k|austrij|italij|\busa\b|\bsad\b|rusij|engleska|britanij|francusk|turs?k/ },
    { id: "ostalo", naziv: "Ostali izdavači", opis: "" }],
  slicice: [
    { id: "panini", naziv: "Panini", re: /panini/ },
    { id: "topps", naziv: "Topps", re: /topps/ },
    { id: "merlin", naziv: "Merlin", re: /merlin/ },
    { id: "ostalo", naziv: "Ostali izdavači", opis: "" }],
  modeli: [
    { id: "hot-wheels", naziv: "Hot Wheels", re: /hot wheels/ },
    { id: "matchbox", naziv: "Matchbox", re: /matchbox/ },
    { id: "majorette", naziv: "Majorette", re: /majorette/ },
    { id: "bburago", naziv: "Bburago", re: /bburago|burago/ },
    { id: "maisto", naziv: "Maisto", re: /maisto/ },
    { id: "welly", naziv: "Welly", re: /\bwelly\b/ },
    { id: "siku", naziv: "Siku", re: /\bsiku\b/ },
    { id: "minichamps", naziv: "Minichamps", re: /minichamps/ },
    { id: "autoart", naziv: "AutoArt", re: /auto ?art/ },
    { id: "revell", naziv: "Revell", re: /revell/ },
    { id: "tamiya", naziv: "Tamiya", re: /tamiya/ },
    { id: "airfix", naziv: "Airfix", re: /airfix/ },
    { id: "italeri", naziv: "Italeri", re: /italeri/ },
    { id: "marklin", naziv: "Märklin", re: /m[äa]rklin/ },
    { id: "piko", naziv: "Piko", re: /\bpiko\b/ },
    { id: "ostalo", naziv: "Ostali proizvođači", opis: "" }],
  minijature: [
    { id: "games-workshop", naziv: "Games Workshop", opis: "Warhammer, Citadel", re: /games workshop|warhammer|citadel|40k|sigmar|space marine/ },
    { id: "wizards", naziv: "Wizards of the Coast", opis: "D&D", re: /wizards of the coast|d&d|dungeons/ },
    { id: "wizkids", naziv: "WizKids", re: /wizkids/ },
    { id: "reaper", naziv: "Reaper", re: /reaper/ },
    { id: "mantic", naziv: "Mantic", re: /mantic/ },
    { id: "corvus-belli", naziv: "Corvus Belli", opis: "Infinity", re: /corvus belli|infinity/ },
    { id: "vallejo", naziv: "Vallejo", re: /vallejo/ },
    { id: "army-painter", naziv: "The Army Painter", re: /army painter/ },
    { id: "ostalo", naziv: "Ostali proizvođači", opis: "" }],
  igracke: [
    { id: "mattel", naziv: "Mattel", opis: "Barbie, He-Man…", re: /mattel|barbie|he-man/ },
    { id: "hasbro", naziv: "Hasbro", opis: "Transformers, G.I. Joe…", re: /hasbro|transformers|gi joe|g\.i\. joe|my little pony|furby/ },
    { id: "kenner", naziv: "Kenner", re: /kenner/ },
    { id: "playmobil", naziv: "Playmobil", re: /playmobil/ },
    { id: "bandai", naziv: "Bandai", opis: "Tamagotchi, Power Rangers…", re: /bandai|tamagotchi|power rangers/ },
    { id: "fisher-price", naziv: "Fisher-Price", re: /fisher[ -]?price/ },
    { id: "ty", naziv: "Ty", opis: "Beanie Babies", re: /beanie|\bty\b/ },
    { id: "ferrero", naziv: "Ferrero (Kinder)", re: /kinder|ferrero/ },
    { id: "ostalo", naziv: "Ostali proizvođači", opis: "" }],
  film: [
    { id: "criterion", naziv: "Criterion", re: /criterion/ },
    { id: "arrow", naziv: "Arrow Video", re: /arrow/ },
    { id: "warner", naziv: "Warner Bros.", re: /warner/ },
    { id: "disney", naziv: "Disney", opis: "Pixar, Marvel Studios, Lucasfilm", re: /disney|diznij|pixar|lucasfilm/ },
    { id: "universal", naziv: "Universal", re: /universal/ },
    { id: "sony", naziv: "Sony Pictures", re: /sony|columbia/ },
    { id: "paramount", naziv: "Paramount", re: /paramount/ },
    { id: "fox", naziv: "20th Century Fox", re: /20th century|\bfox\b/ },
    { id: "ostalo", naziv: "Ostali izdavači", opis: "" }],
  odeca: [
    { id: "difuzed", naziv: "Difuzed", re: /difuzed/ },
    { id: "bioworld", naziv: "Bioworld", re: /bioworld/ },
    { id: "jinx", naziv: "Jinx", re: /\bjinx\b/ },
    { id: "musterbrand", naziv: "Musterbrand", re: /musterbrand/ },
    { id: "insert-coin", naziv: "Insert Coin", re: /insert coin/ },
    { id: "nike", naziv: "Nike", re: /\bnike\b/ },
    { id: "adidas", naziv: "Adidas", re: /adidas/ },
    { id: "ostalo", naziv: "Ostali brendovi", opis: "" }],
};
// Kako se polje zove u kojoj kategoriji (izdavač, proizvođač ili brend)
const NAZIV_IZDAVACA = { figure: "Proizvođač", videoigre: "Proizvođač", modeli: "Proizvođač", minijature: "Proizvođač", igracke: "Proizvođač", muzika: "Izdavačka kuća", numizmatika: "Izdavač", odeca: "Brend" };
const MNOZINA_IZDAVACA = { "Izdavač": "Svi izdavači", "Proizvođač": "Svi proizvođači", "Izdavačka kuća": "Sve izdavačke kuće", "Brend": "Svi brendovi" };
const nazivIzdavaca = (k) => NAZIV_IZDAVACA[k] || "Izdavač";
const izdavac = (k, id) => (IZDAVACI[k] || []).find((p) => p.id === id);
const prepoznajIzdavaca = (k, tekst) => (IZDAVACI[k] || []).find((p) => p.re && p.re.test(String(tekst).toLowerCase()))?.id || "";
// Izdavač oglasa: izabran u oglasu, a ako nije, prepoznat iz naslova i opisa
const izdavacOglasa = (o) => (IZDAVACI[o.kat] ? o.izd || prepoznajIzdavaca(o.kat, o.naslov + " " + (o.opis || "")) : "");
const podkategorija = (k, id) => (PODKATEGORIJE[k] || []).find((p) => p.id === id);
const prepoznajPodkategoriju = (k, tekst) => (PODKATEGORIJE[k] || []).find((p) => p.re && p.re.test(String(tekst).toLowerCase()))?.id || "";
// Spojene kategorije (stari linkovi, keš u pregledaču, stari oglasi): stari id → novi
const STARE_KATEGORIJE = { retro: "videoigre", vinil: "muzika", cd: "muzika", manga: "stripovi", marke: "numizmatika" };
const novaKategorija = (id) => STARE_KATEGORIJE[id] || id;

const STANJA = ["Novo neotvoreno", "Mint", "Korišćeno", "Oštećeno"];
// Boja i nivo (4 = najbolje) po stanju, za oznake, čipove, skalu i izbor u formi
const STANJE_INFO = {
  "Novo neotvoreno": { k: "novo", n: 4, kratko: "Novo", opis: "Fabrički zapakovano, nikad otvoreno" },
  "Mint": { k: "mint", n: 3, kratko: "Mint", opis: "Kao novo, bez tragova korišćenja" },
  "Korišćeno": { k: "kor", n: 2, kratko: "Korišćeno", opis: "Vidljivi tragovi, sve radi i na broju je" },
  "Oštećeno": { k: "ost", n: 1, kratko: "Oštećeno", opis: "Oštećenje ili nedostaje deo" },
};
const stanjeInfo = (s) => STANJE_INFO[s] || { k: "kor", n: 2, kratko: s || "", opis: "" };
const meracStanja = (s) => `<span class="merac" aria-hidden="true">${[1, 2, 3, 4].map((i) => `<i${i > stanjeInfo(s).n ? ' class="prazno"' : ""}></i>`).join("")}</span>`;
const bedzStanja = (s) => `<span class="badge stanje st-${stanjeInfo(s).k}" title="Stanje: ${s}">${esc(stanjeInfo(s).kratko)}${meracStanja(s)}</span>`;
const skalaStanja = (s) => `<span class="skala-stanja st-${stanjeInfo(s).k}" role="img" aria-label="Stanje ${stanjeInfo(s).n} od 4">${[1, 2, 3, 4].map((i) => `<i${i <= stanjeInfo(s).n ? ' class="puno"' : ""}></i>`).join("")}</span>`;
// Izbor stanja u formi: četiri dugmeta sa kratkim opisom (radio, ime polja „stanje“)
const izborStanja = (izabrano, bezPodrazumevanog = false) => `<div class="field"><span id="stanjeLbl">Stanje</span>
  <div class="izbor-stanja" role="radiogroup" aria-labelledby="stanjeLbl">${STANJA.map((s) => `<label class="st-${stanjeInfo(s).k}"><input type="radio" name="stanje" value="${s}" ${(izabrano || (bezPodrazumevanog ? "" : "Korišćeno")) === s ? "checked" : ""} required>
    <b><i class="tacka"></i>${s}</b><small>${stanjeInfo(s).opis}</small></label>`).join("")}</div></div>`;

// Gradovi i opštinska središta u Srbiji (bez Kosova i Metohije), abecedno
const GRADOVI = ["Ada", "Aleksandrovac", "Aleksinac", "Alibunar", "Apatin", "Aranđelovac", "Arilje", "Babušnica", "Bač", "Bačka Palanka", "Bačka Topola", "Bački Petrovac", "Bajina Bašta", "Batočina", "Bečej", "Bela Crkva", "Bela Palanka", "Beočin", "Beograd", "Blace", "Bogatić", "Bojnik", "Boljevac", "Bor", "Bosilegrad", "Brus", "Bujanovac", "Crna Trava", "Čačak", "Čajetina", "Čoka", "Ćićevac", "Ćuprija", "Despotovac", "Dimitrovgrad", "Doljevac", "Gadžin Han", "Golubac", "Gornji Milanovac", "Inđija", "Irig", "Ivanjica", "Jagodina", "Kanjiža", "Kikinda", "Kladovo", "Knić", "Knjaževac", "Koceljeva", "Kosjerić", "Kostolac", "Kovačica", "Kovin", "Kragujevac", "Kraljevo", "Krupanj", "Kruševac", "Kučevo", "Kula", "Kuršumlija", "Lajkovac", "Lapovo", "Lazarevac", "Lebane", "Leskovac", "Loznica", "Lučani", "Ljig", "Ljubovija", "Majdanpek", "Mali Iđoš", "Mali Zvornik", "Malo Crniće", "Medveđa", "Merošina", "Mionica", "Mladenovac", "Negotin", "Niš", "Nova Crnja", "Nova Varoš", "Novi Bečej", "Novi Kneževac", "Novi Pazar", "Novi Sad", "Obrenovac", "Odžaci", "Opovo", "Osečina", "Pančevo", "Paraćin", "Pećinci", "Petrovac na Mlavi", "Pirot", "Plandište", "Požarevac", "Požega", "Preševo", "Priboj", "Prijepolje", "Prokuplje", "Rača", "Raška", "Ražanj", "Rekovac", "Ruma", "Sečanj", "Senta", "Sjenica", "Smederevo", "Smederevska Palanka", "Sokobanja", "Sombor", "Srbobran", "Sremska Mitrovica", "Sremski Karlovci", "Stara Pazova", "Subotica", "Surdulica", "Svilajnac", "Svrljig", "Šabac", "Šid", "Temerin", "Titel", "Topola", "Trgovište", "Trstenik", "Tutin", "Ub", "Užice", "Valjevo", "Varvarin", "Velika Plana", "Veliko Gradište", "Vladičin Han", "Vladimirci", "Vlasotince", "Vranje", "Vrbas", "Vrnjačka Banja", "Vršac", "Zaječar", "Zrenjanin", "Žabalj", "Žabari", "Žagubica", "Žitište", "Žitorađa"];

const PRODAVCI = {
  kolekcionar_ns: { ime: "kolekcionar_ns", grad: "Novi Sad", proveren: true, ocena: 4.9, prodato: 63, kupljeno: 18, paketPopust: { od: 3, pct: 10 } },
  retro_mile: { ime: "retro_mile", grad: "Beograd", proveren: true, ocena: 4.8, prodato: 41, kupljeno: 25 },
  strip_kutak: { ime: "strip_kutak", grad: "Niš", proveren: false, ocena: 4.6, prodato: 12, kupljeno: 30, paketPopust: { od: 2, pct: 15 } },
  ana_kocke: { ime: "ana_kocke", grad: "Kragujevac", proveren: true, ocena: 5.0, prodato: 27, kupljeno: 9, paketPopust: { od: 2, pct: 10 } },
  vinilmanija: { ime: "vinilmanija", grad: "Subotica", proveren: false, ocena: 4.4, prodato: 8, kupljeno: 3 },
  pozarevac_vault: { ime: "pozarevac_vault", grad: "Požarevac", proveren: true, ocena: 4.9, prodato: 112, kupljeno: 6 },
};

const DAN = 86400000;
const SAD = Date.now();

const OGLASI_DEMO = [
  { id: 1, dostava: ["posta", "licno"], naslov: "Gloomhaven (1. izdanje) ENG", kat: "drustvene", stanje: "Mint", cena: 14500, prodavac: "kolekcionar_ns", razmena: true, istaknuto: true, dana: 1, opis: "Sve kartice u sleevovima, kutija bez oštećenja. Igrano 3 puta." },
  { id: 2, ocenaStanja: "EX", naslov: "Pokémon Base Set Charizard (Unlimited)", kat: "kartice", stanje: "Korišćeno", cena: 38000, prodavac: "retro_mile", licitacija: { kraj: SAD + 3 * DAN + 5 * 3600e3, start: 25000, ponude: [{ ko: "pika99", iznos: 31000 }, { ko: "tcg_bg", iznos: 33500 }] }, dana: 2, opis: "Lagano izlizane ivice, bez ogrebotina na hologramu. PSA nije rađen." },
  { id: 3, dostava: ["posta"], stavke: [{ naziv: "Zagor 1–10", cena: 4500 }, { naziv: "Zagor 11–25", cena: 6500 }, { naziv: "Zagor 26–50", cena: 11000 }], naslov: "Zagor – Lunov magnus strip, br. 1–50", kat: "stripovi", stanje: "Korišćeno", cena: 22000, prodavac: "strip_kutak", paket: true, razmena: true, dana: 3, opis: "Kompletan niz od 1 do 50, par brojeva sa potpisom na koricama." },
  { id: 4, dostava: ["posta", "licno"], naslov: "Nintendo Game Boy (DMG-01) + Tetris", kat: "videoigre", stanje: "Korišćeno", cena: 9500, staraCena: 11000, prodavac: "retro_mile", dana: 1, opis: "Radi ispravno, ekran bez mrtvih linija. Poklopac baterije original." },
  { id: 5, gtin: "2000000000066", naslov: "Azul: Summer Pavilion", kat: "drustvene", stanje: "Novo neotvoreno", cena: 4200, prodavac: "ana_kocke", dana: 0, opis: "U celofanu, nikad otvoreno." },
  { id: 6, ocenaStanja: "VG+", naslov: "Riblja Čorba – Kost u grlu (prvo izdanje, PGP)", kat: "muzika", stanje: "Korišćeno", cena: 6500, prodavac: "vinilmanija", razmena: true, dana: 4, opis: "Ploča VG+, omot VG. Pušta bez preskakanja." },
  { id: 7, naslov: "Warhammer 40k – Space Marine kutija (neobojeno)", kat: "figure", stanje: "Novo neotvoreno", cena: 11000, prodavac: "pozarevac_vault", licitacija: { kraj: SAD + 6 * DAN, start: 8000, ponude: [] }, dana: 1, opis: "Fabrički zatvoreno." },
  { id: 8, ocenaStanja: "CIB", dostava: ["licno"], gtin: "2000000000011", naslov: "LEGO Star Wars 75192 Millennium Falcon UCS", kat: "lego", stanje: "Mint", cena: 89000, prodavac: "pozarevac_vault", istaknuto: true, dana: 5, opis: "Sklopljen jednom, sve kese i uputstvo, originalna kutija." },
  { id: 9, ocenaStanja: "VF", naslov: "Srebrni dinar 1904 – Petar I", kat: "numizmatika", stanje: "Korišćeno", cena: 7800, staraCena: 9000, prodavac: "kolekcionar_ns", dana: 6, opis: "Stanje VF, bez čišćenja." },
  { id: 10, gtin: "2000000000103", naslov: "Magic: The Gathering – Dominaria United booster box", kat: "kartice", stanje: "Novo neotvoreno", cena: 16500, prodavac: "ana_kocke", dana: 2, opis: "36 bustera, originalno pakovanje." },
  { id: 11, dostava: ["posta"], stavke: [{ naziv: "Wingspan (osnovna igra)", cena: 5800 }, { naziv: "European ekspanzija", cena: 2200 }, { naziv: "Oceania ekspanzija", cena: 2400 }], naslov: "Wingspan + European i Oceania ekspanzije", kat: "drustvene", stanje: "Mint", cena: 8900, prodavac: "ana_kocke", paket: true, dana: 0, opis: "Sve komponente na broju, organizer od pene uključen." },
  { id: 12, ocenaStanja: "CIB", gtin: "2000000000035", naslov: "Funko Pop! The Witcher – Geralt (Chase)", kat: "figure", stanje: "Mint", cena: 5200, staraCena: 6000, prodavac: "retro_mile", razmena: true, dana: 3, opis: "Kutija bez ulubljenja, u zaštitnom kućištu." },
  { id: 13, dostava: ["posta"], naslov: "Sega Mega Drive II + 6 kertridža", kat: "videoigre", stanje: "Korišćeno", cena: 14000, prodavac: "pozarevac_vault", paket: true, licitacija: { kraj: SAD + 1 * DAN + 7 * 3600e3, start: 10000, ponude: [{ ko: "segafan", iznos: 11500 }] }, dana: 2, opis: "Sonic 2, Streets of Rage 2, Mortal Kombat, Aladdin, Lion King, FIFA 98." },
  { id: 14, ocenaStanja: "GD", naslov: "Dylan Dog – Prva serija, br. 1 (Dnevnik)", kat: "stripovi", stanje: "Oštećeno", cena: 2500, prodavac: "strip_kutak", dana: 7, opis: "Korica malo pocepana na hrbatu, unutrašnjost odlična." },
  { id: 15, ocenaStanja: "NM", naslov: "Pink Floyd – The Dark Side of the Moon (UK press)", kat: "muzika", stanje: "Mint", cena: 12500, prodavac: "vinilmanija", istaknuto: true, dana: 1, opis: "Sa oba postera i stikerima." },
  { id: 16, dostava: ["posta", "licno"], naslov: "Kolekcija maraka SFRJ 1960–1975 (album)", kat: "numizmatika", stanje: "Korišćeno", cena: 9900, prodavac: "kolekcionar_ns", paket: true, razmena: true, dana: 5, opis: "Oko 400 maraka, neke serije kompletne." },
  { id: 17, gtin: "2000000000080", naslov: "Terraforming Mars ENG", kat: "drustvene", stanje: "Korišćeno", cena: 4500, staraCena: 5200, prodavac: "kolekcionar_ns", dana: 4, opis: "Kartice u sleevovima, kocke na broju." },
  { id: 18, gtin: "2000000000028", naslov: "LEGO Ideas 21318 Tree House", kat: "lego", stanje: "Novo neotvoreno", cena: 27000, prodavac: "ana_kocke", licitacija: { kraj: SAD + 9 * DAN + 3 * 3600e3, start: 22000, ponude: [] }, dana: 0, opis: "Zatvorena kutija, bez oštećenja." },
  { id: 19, ocenaStanja: "GD", naslov: "Yu-Gi-Oh! Blue-Eyes White Dragon LOB 1st Edition", kat: "kartice", stanje: "Korišćeno", cena: 18000, prodavac: "strip_kutak", razmena: true, dana: 8, opis: "Blago belo na ivicama pozadine." },
  { id: 20, gtin: "2000000000059", naslov: "Hot Toys – Iron Man Mark III 1:6", kat: "figure", stanje: "Mint", cena: 42000, staraCena: 48000, prodavac: "pozarevac_vault", dana: 3, opis: "Kompletno sa svim šakama i postoljem, LED radi." },
  { id: 21, naslov: "PlayStation 1 SCPH-1002 + Memory Card", kat: "videoigre", stanje: "Korišćeno", cena: 8000, prodavac: "retro_mile", dana: 6, opis: "Čita sve diskove, jedan džojstik." },
  { id: 22, dostava: ["licno"], stavke: [{ naziv: "Alan Ford 1–15", cena: 4800 }, { naziv: "Alan Ford 16–30", cena: 4800 }], naslov: "Alan Ford – Super strip, br. 1–30", kat: "stripovi", stanje: "Korišćeno", cena: 9000, prodavac: "strip_kutak", paket: true, dana: 2, opis: "Lepo očuvano, čuvano u kutiji." },
];

// Profili prodavaca: recenzije i „polica“ (kolekcija koju pokazuju, a ne prodaju)
const PROFILI = {
  kolekcionar_ns: { clanOd: "2022-03", opis: "Društvene igre i stari novac. Sve čuvam u sleevovima i kutijama.",
    recenzije: [{ ko: "milan_k", ocena: 5, tekst: "Igra kao nova, odlično upakovana.", dana: 4 }, { ko: "jeca", ocena: 5, tekst: "Brz dogovor, preporuka.", dana: 21 }, { ko: "stefan88", ocena: 4, tekst: "Sve u redu, slanje kasnilo dan.", dana: 40 }],
    polica: [{ naziv: "Brass: Birmingham Deluxe", kat: "drustvene", stanje: "Mint" }, { naziv: "Zlatni dukat 1882", kat: "numizmatika", stanje: "Korišćeno" }, { naziv: "Spirit Island", kat: "drustvene", stanje: "Mint" }] },
  retro_mile: { clanOd: "2021-11", opis: "Sakupljam Nintendo i Sega opremu od devedesetih.",
    recenzije: [{ ko: "gamerbg", ocena: 5, tekst: "Game Boy radi savršeno.", dana: 9 }, { ko: "ana_m", ocena: 5, tekst: "Pošten prodavac, tačan opis.", dana: 33 }],
    polica: [{ naziv: "Nintendo 64 Gold kontroler", kat: "videoigre", stanje: "Mint" }, { naziv: "Pokémon Red (kertridž)", kat: "videoigre", stanje: "Korišćeno" }, { naziv: "Funko Pop! Mario #01", kat: "figure", stanje: "Novo neotvoreno" }, { naziv: "Sega Game Gear", kat: "videoigre", stanje: "Korišćeno" }] },
  strip_kutak: { clanOd: "2024-06", opis: "Zagor, Tex i Dylan Dog. Menjam duplikate.",
    recenzije: [{ ko: "bonelli_fan", ocena: 4, tekst: "Stripovi kako je opisano.", dana: 15 }],
    polica: [{ naziv: "Tex Willer, Zlatna serija 1", kat: "stripovi", stanje: "Korišćeno" }, { naziv: "Mister No – kompletna serija", kat: "stripovi", stanje: "Korišćeno" }] },
  ana_kocke: { clanOd: "2023-01", opis: "Euro igre i LEGO Ideas. Prodajem samo ono što više ne igram.",
    recenzije: [{ ko: "lazar", ocena: 5, tekst: "Najbolje upakovan paket ikada.", dana: 2 }, { ko: "sanja_ki", ocena: 5, tekst: "Ljubazna i brza.", dana: 18 }, { ko: "boardgame_nis", ocena: 5, tekst: "Sve komponente na broju.", dana: 50 }],
    polica: [{ naziv: "LEGO Ideas 21323 Grand Piano", kat: "lego", stanje: "Mint" }, { naziv: "Gloomhaven: Jaws of the Lion", kat: "drustvene", stanje: "Mint" }] },
  vinilmanija: { clanOd: "2025-02", opis: "Ex-YU rok na vinilu.",
    recenzije: [{ ko: "rokenrol", ocena: 4, tekst: "Ploča dobra, omot malo lošiji od opisa.", dana: 12 }],
    polica: [{ naziv: "Bijelo Dugme – Kad bi' bio bijelo dugme", kat: "muzika", stanje: "Korišćeno" }, { naziv: "EKV – S vetrom uz lice", kat: "muzika", stanje: "Mint" }] },
  pozarevac_vault: { clanOd: "2020-09", opis: "Figure, LEGO i retro. Licitacije svake nedelje.",
    recenzije: [{ ko: "vader_rs", ocena: 5, tekst: "Falcon stigao bez ogrebotine.", dana: 6 }, { ko: "minijature", ocena: 5, tekst: "Fer licitacija, brzo slanje.", dana: 25 }, { ko: "pera_p", ocena: 4, tekst: "Sve ok.", dana: 61 }],
    polica: [{ naziv: "Hot Toys Darth Vader 1:6", kat: "figure", stanje: "Mint" }, { naziv: "LEGO 10179 Millennium Falcon (2007)", kat: "lego", stanje: "Korišćeno" }, { naziv: "Warhammer 40k Imperial Knight", kat: "figure", stanje: "Mint" }] },
};

// Šta drugi kolekcionari traže (demo)
const TRAZENO_DEMO = [
  { ko: "pika99", pojam: "Charizard", kat: "kartice", maxCena: 40000, grad: "Beograd", dana: 1 },
  { ko: "bonelli_fan", pojam: "Zagor", kat: "stripovi", maxCena: 1500, grad: "Niš", dana: 2 },
  { ko: "gamerbg", pojam: "Game Boy", kat: "videoigre", maxCena: 12000, grad: "Beograd", dana: 3 },
  { ko: "vader_rs", pojam: "Hot Toys", kat: "figure", maxCena: 50000, grad: "Novi Sad", dana: 1 },
  { ko: "sanja_ki", pojam: "LEGO Ideas", kat: "lego", maxCena: 30000, grad: "Kragujevac", dana: 5 },
  { ko: "rokenrol", pojam: "Riblja Čorba", kat: "muzika", maxCena: 8000, grad: "Subotica", dana: 4 },
  { ko: "lazar", pojam: "Wingspan", kat: "drustvene", maxCena: 7000, grad: "Čačak", dana: 2 },
  { ko: "numizmatika_rs", pojam: "dinar 1904", kat: "numizmatika", maxCena: 10000, grad: "Pančevo", dana: 6 },
];

// Kolekcionarski događaji (demo, izmišljeni)
const DOGADJAJI = [
  { id: "d1", naziv: "Zimski sajam stripa i kolekcionarstva", tip: "Sajam", grad: "Beograd", mesto: "Kulturni centar, velika sala", pocetak: "2026-12-05T10:00", kraj: "2026-12-05T18:00", opis: "Stripovi, figure, ploče i stari novac. Ulaz slobodan.", ide: 64 },
  { id: "d2", naziv: "Pokémon TCG turnir za početnike", tip: "Turnir", grad: "Novi Sad", mesto: "Klub društvenih igara „Kocka“", pocetak: "2026-12-12T12:00", kraj: "2026-12-12T17:00", opis: "Standard format, prijava na licu mesta. Nagrade u booster paketima.", ide: 22 },
  { id: "d3", naziv: "Retro gaming susret", tip: "Susret", grad: "Niš", mesto: "Omladinski centar", pocetak: "2026-12-19T16:00", kraj: "2026-12-19T22:00", opis: "Donesi konzolu, menjaj kertridže i igraj klasike na CRT televizorima.", ide: 31 },
  { id: "d4", naziv: "MTG draft veče", tip: "Turnir", grad: "Beograd", mesto: "Klub „Kartaški dvor“", pocetak: "2026-12-03T18:00", kraj: "2026-12-03T22:00", opis: "Draft sa Dominaria United paketima, 8 mesta.", ide: 8 },
  { id: "d5", naziv: "Razmena LEGO kockica i figurica", tip: "Razmena", grad: "Kragujevac", mesto: "Gradska biblioteka, čitaonica", pocetak: "2027-01-09T11:00", kraj: "2027-01-09T15:00", opis: "Donesi višak kockica i minifigura, nađi delove koji ti fale.", ide: 17 },
  { id: "d6", naziv: "Vinil sajam", tip: "Sajam", grad: "Subotica", mesto: "Pozorišni hol", pocetak: "2027-01-16T10:00", kraj: "2027-01-16T16:00", opis: "Ex-YU i strani vinil, gramofoni i oprema.", ide: 40 },
  { id: "d8", naziv: "Nedeljni kolekcionarski buvljak", tip: "Buvljak", grad: "Novi Sad", mesto: "Plato ispred SPENS-a", pocetak: "2026-11-29T08:00", kraj: "2026-11-29T13:00", ponavljanje: { tip: "nedeljno" }, opis: "Stari stripovi, ploče, igračke i sitnice. Prodavci dolaze od 7h.", ide: 14 },
  { id: "d7", naziv: "Numizmatička berza", tip: "Sajam", grad: "Pančevo", mesto: "Dom kulture", pocetak: "2027-01-24T09:00", kraj: "2027-01-24T13:00", opis: "Kupoprodaja i razmena novca, maraka i medalja.", ide: 25 },
];

// Ranije prodato na Geek Srbiji (demo): osnova za „istoriju prodaja“
const PRODATO_DEMO = [
  { naslov: "Azul: Summer Pavilion", kat: "drustvene", stanje: "Mint", cena: 3800, dana: 12 },
  { naslov: "Azul Summer Pavilion (ENG)", kat: "drustvene", stanje: "Korišćeno", cena: 3300, dana: 40 },
  { naslov: "Pokémon Base Set Charizard Unlimited", kat: "kartice", stanje: "Korišćeno", cena: 31000, dana: 25 },
  { naslov: "Charizard Base Set (Unlimited)", kat: "kartice", stanje: "Oštećeno", cena: 19500, dana: 70 },
  { naslov: "Nintendo Game Boy DMG-01", kat: "videoigre", stanje: "Korišćeno", cena: 8500, dana: 9 },
  { naslov: "Game Boy DMG-01 + kutija", kat: "videoigre", stanje: "Korišćeno", cena: 11500, dana: 33 },
  { naslov: "Terraforming Mars", kat: "drustvene", stanje: "Korišćeno", cena: 4200, dana: 18 },
  { naslov: "Wingspan sa ekspanzijama", kat: "drustvene", stanje: "Mint", cena: 8000, dana: 21 },
  { naslov: "Funko Pop Witcher Geralt", kat: "figure", stanje: "Mint", cena: 4600, dana: 15 },
  { naslov: "Hot Toys Iron Man Mark III", kat: "figure", stanje: "Mint", cena: 39000, dana: 60 },
];

// Prodavci koji su javili da dolaze na događaj (dan: termin događaja koji se ponavlja)
const PRODAJU_NA = [
  { dogadjaj: "d1", dan: null, ime: "strip_kutak", napomena: "Sto 4: Zagor, Alan Ford i Dylan Dog" },
  { dogadjaj: "d1", dan: null, ime: "vinilmanija", napomena: "Ex-YU vinil" },
  { dogadjaj: "d3", dan: null, ime: "retro_mile", napomena: "Game Boy i Sega kertridži" },
  { dogadjaj: "d8", dan: "2026-11-29", ime: "kolekcionar_ns", napomena: "Stari novac i marke" },
];
// Oglasi koje prodavac nosi na događaj (oglas: id oglasa; dan: termin događaja koji se ponavlja)
const NOSI_NA = [];

// Kolekcionarske serije: šta korisnik ima i šta mu fali
// Kolekcionarske serije prave korisnici (predlog → odobrenje); api.js ih puni iz baze
const SERIJE = [];
