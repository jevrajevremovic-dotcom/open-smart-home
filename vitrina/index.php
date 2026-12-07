<?php
// Geek Srbija: svaka strana dobija pravi naslov, opis, kanonsku adresu, podatke za Google (JSON-LD)
// i osnovni sadržaj u HTML-u, pre nego što se učita JavaScript. Pregledač posle crta celu aplikaciju kao i ranije.
// Nepostojeće strane vraćaju 404, privatne strane imaju noindex.
define('GS_SEO', 1);
require __DIR__ . '/seo/lib.php';

$uri = parse_url($_SERVER['REQUEST_URI'] ?? '/');
$put = rawurldecode($uri['path'] ?? '/');
parse_str($uri['query'] ?? '', $q);
$d = array_values(array_filter(explode('/', $put), 'strlen'));
$prvi = $d[0] ?? '';
$drugi = $d[1] ?? '';
// Katalog je sklonjen sa sajta: stare adrese trajno vode na početnu
if ($prvi === 'katalog') { header('Location: ' . GS_BAZA . '/', true, 301); exit; }

// Stari WordPress blog koji je ranije bio na ovom domenu: članci vode na najsrodniju stranu (301),
// a sve ostalo (kategorije, autor, feed, wp-*) javlja da je trajno uklonjeno (410), da Google brzo zaboravi blog
$STARO = [
  'dungeons-dragons-za-pocetnike-kako-zapoceti-svoju-avanturu' => '/oglasi?kat=drustvene',
  'najbolje-igre-2022-preporuke-za-pc-konzole-i-mobitele' => '/oglasi?kat=videoigre',
  'najnovije-trendove-u-razvoju-tehnologije' => '/',
];
if (isset($STARO[$prvi])) { header('Location: ' . GS_BAZA . $STARO[$prvi], true, 301); exit; }
if (in_array($prvi, ['category', 'author', 'feed', 'comments', 'tag', 'portfolio', 'page', 'embed'], true) || preg_match('/^(wp-|xmlrpc\.php|20\d\d$)/', $prvi) || isset($q['p']) || isset($q['page_id']) || isset($q['cat'])) {
  http_response_code(410);
  header('Content-Type: text/html; charset=utf-8');
  header('X-Robots-Tag: noindex');
  echo '<!doctype html><meta charset="utf-8"><meta name="robots" content="noindex"><title>Uklonjeno – Geek Srbija</title>'
    . '<p>Ova strana starog bloga više ne postoji. Geek Srbija je sada pijaca za kolekcionare: <a href="/">otvori naslovnu</a>.</p>';
  exit;
}

$OPIS = 'Pijaca za kolekcionare u Srbiji: kupuj, prodaj, licitiraj i menjaj figure, kartice, stripove, LEGO, retro igre, gramofonske ploče, CD-ove i društvene igre.';
$s = [
  'status' => 200, 'naslov' => 'Geek Srbija – kupoprodaja kolekcionarskih stvari', 'opis' => $OPIS,
  'kanon' => GS_BAZA . ($put === '/' ? '/' : rtrim($put, '/')), 'robots' => 'index,follow', 'slika' => GS_BAZA . '/og.png',
  'tip' => 'website', 'ld' => [], 'telo' => '',
];

// Spisak oglasa kao obični linkovi (Google preko njih nalazi oglase)
function spisak_oglasa($oglasi) {
  if (!$oglasi) return '';
  $h = '<ul class="seo-lista">';
  foreach ($oglasi as $o) {
    $h .= '<li><a href="' . h(url_oglasa($o['id'], $o['title'])) . '">' . h($o['title']) . '</a> · ' . rsd($o['price']) . ' · ' . h($o['city']) . '</li>';
  }
  return $h . '</ul>';
}
$POLJA = 'id,title,price,city,category,created_at';
function mrvice($stavke) {
  $l = [];
  foreach ($stavke as $i => $x) $l[] = ['@type' => 'ListItem', 'position' => $i + 1, 'name' => $x[0], 'item' => GS_BAZA . $x[1]];
  return ['@context' => 'https://schema.org', '@type' => 'BreadcrumbList', 'itemListElement' => $l];
}
function nema(&$s, $tekst) {
  $s['status'] = 404; $s['robots'] = 'noindex,follow';
  $s['naslov'] = 'Strana ne postoji – Geek Srbija';
  $s['telo'] = '<h1>' . h($tekst) . '</h1><p><a href="/oglasi">Pogledaj sve oglase</a></p>';
}

$STATICNE = [
  'katalog' => ['Katalog kolekcionarskih predmeta', 'Katalog figura, kartica, stripova, LEGO setova i drugih predmeta koji prave kolekcionari: ko ima, ko traži i koliko košta.'],
  'gradovi' => ['Kolekcionari po gradovima', 'Kolekcionarski oglasi, prodavci i događaji po gradovima Srbije. Kupuj blizu sebe i preuzmi lično.'],
  'serijali' => ['Serijali – prati šta ti fali', 'Prati kolekciju stripova, sličica i kartica po brojevima, označi duplikate i nađi kolekcionare za razmenu.'],
  'dogadjaji' => ['Kolekcionarski događaji u Srbiji', 'Sajmovi stripa, turniri, buvljaci i okupljanja kolekcionara u Srbiji: datumi, mesta i ko od prodavaca dolazi.'],
  'trazim' => ['Šta kolekcionari traže', 'Spisak predmeta koje kolekcionari u Srbiji traže. Javi se ako imaš nešto od ovoga.'],
  'vodic-stanja' => ['Vodič za stanje predmeta', 'Kako se ocenjuje stanje stripova, kartica, figura, ploča i igara: od „Novo neotvoreno“ do „Oštećeno“.'],
  'bedzevi' => ['Bedževi kolekcionara', 'Bedževi na Geek Srbiji: prva prodaja, pouzdan prodavac, odlične ocene, redovan na sajmovima i drugi. Kako se dobijaju.'],
  'proveren-prodavac' => ['Proveren prodavac', 'Šta znači oznaka Proveren prodavac na Geek Srbiji i kako se dobija.'],
  'bezbedna-kupovina' => ['Kako da kupuješ bezbedno', 'Saveti za bezbednu kupovinu kolekcionarskih stvari: najčešće prevare, plaćanje, slanje i šta da radiš ako nešto nije u redu.'],
  'o-sajtu' => ['Šta je Geek Srbija', 'Geek Srbija je besplatan oglasnik i pijaca za kolekcionare iz Srbije: kupovina, prodaja, licitacije, razmena, serijali i kolekcionarski događaji.'],
  'uslovi' => ['Pravila korišćenja', 'Pravila korišćenja sajta Geek Srbija.'],
  'privatnost' => ['Politika privatnosti', 'Kako Geek Srbija čuva i koristi lične podatke.'],
];
$PRIVATNE = ['poruke', 'prijava', 'nalog', 'admin', 'obavestenja', 'dodaj', 'zelje', 'kolekcija', 'nova-lozinka'];

if ($prvi === '') {
  $s['naslov'] = 'Geek Srbija – pijaca za kolekcionare: figure, kartice, stripovi, LEGO';
  $s['ld'][] = ['@context' => 'https://schema.org', '@type' => 'Organization', 'name' => 'Geek Srbija', 'url' => GS_BAZA . '/',
    'logo' => GS_BAZA . '/icon-512.png', 'description' => $OPIS, 'email' => 'podrska@geeksrbija.in.rs'];
  $s['ld'][] = ['@context' => 'https://schema.org', '@type' => 'WebSite', 'name' => 'Geek Srbija', 'alternateName' => ['GeekSrbija', 'geeksrbija.in.rs'], 'url' => GS_BAZA . '/',
    'description' => $OPIS,
    'inLanguage' => 'sr', 'potentialAction' => ['@type' => 'SearchAction', 'target' => GS_BAZA . '/oglasi?q={search_term_string}', 'query-input' => 'required name=search_term_string']];
  $kat = '';
  foreach ($GS_PODACI['kategorije'] as $k) $kat .= '<li><a href="/oglasi?kat=' . h($k['id']) . '">' . h($k['naziv']) . '</a></li>';
  $s['telo'] = '<h1>Geek Srbija – pijaca za kolekcionare</h1><p>' . h($OPIS) . '</p>'
    . '<p>Geek Srbija je besplatan oglasnik za kolekcionare iz Srbije. Kolekcionari ovde objavljuju oglase, licitiraju, menjaju duplikate, '
    . 'vode svoju kolekciju i serijale (stripovi, sličice, kartice) i prate kolekcionarske događaje: sajmove stripa, turnire i buvljake. '
    . 'Dogovor i plaćanje su direktno između kupca i prodavca. <a href="/o-sajtu">Više o sajtu</a>.</p><h2>Kategorije</h2><ul class="seo-lista">' . $kat . '</ul>'
    . '<h2>Najnoviji oglasi</h2>' . spisak_oglasa(sb("listings?select=$POLJA&status=eq.active&order=created_at.desc&limit=60") ?: []);

} elseif ($prvi === 'oglasi') {
  // Spojene kategorije: stari linkovi trajno vode na novu
  $STARE = ['retro' => 'videoigre', 'vinil' => 'muzika', 'cd' => 'muzika', 'manga' => 'stripovi', 'marke' => 'numizmatika'];
  if (isset($q['kat']) && isset($STARE[$q['kat']])) {
    $q['kat'] = $STARE[$q['kat']];
    header('Location: ' . GS_BAZA . '/oglasi?' . http_build_query($q), true, 301); exit;
  }
  $k = isset($q['kat']) ? kategorija($q['kat']) : null;
  $filter = 'status=eq.active';
  $v = null;
  if ($k && isset($q['pod'])) foreach ($k['vrste'] ?? [] as $x) if ($x['id'] === $q['pod']) $v = $x;
  $iz = null;
  if ($k && !$v && isset($q['izd'])) foreach ($k['izdavaci'] ?? [] as $x) if ($x['id'] === $q['izd'] && $x['id'] !== 'ostalo') $iz = $x;
  if ($k && $iz) {
    // Izdavač u kategoriji (npr. stripovi Veselog četvrtka): svoja strana za Google
    $s['naslov'] = $k['naziv'] . ' – ' . $iz['naziv'] . ': oglasi kolekcionara | Geek Srbija';
    $s['opis'] = $k['naziv'] . ' (' . $iz['naziv'] . ') na prodaju u Srbiji. Kupuj, licitiraj i menjaj sa kolekcionarima na Geek Srbiji.';
    $s['kanon'] = GS_BAZA . '/oglasi?kat=' . rawurlencode($k['id']) . '&izd=' . rawurlencode($iz['id']);
    $filter .= '&category=eq.' . rawurlencode($k['id']) . '&publisher=eq.' . rawurlencode($iz['id']);
    $s['ld'][] = mrvice([['Oglasi', '/oglasi'], [$k['naziv'], '/oglasi?kat=' . $k['id']], [$iz['naziv'], '/oglasi?kat=' . $k['id'] . '&izd=' . $iz['id']]]);
  } elseif ($k && $v) {
    // Vrsta u kategoriji (npr. Bonelli stripovi, Funko Pop figure): svoja strana za Google
    $s['naslov'] = $v['naziv'] . ' – ' . $k['naziv'] . ': oglasi kolekcionara | Geek Srbija';
    $s['opis'] = $v['naziv'] . ($v['opis'] ? ' (' . rtrim($v['opis'], '…') . ')' : '') . ' – ' . mb_strtolower($k['naziv'], 'UTF-8') . ' na prodaju u Srbiji. Kupuj, licitiraj i menjaj sa kolekcionarima na Geek Srbiji.';
    $s['kanon'] = GS_BAZA . '/oglasi?kat=' . rawurlencode($k['id']) . '&pod=' . rawurlencode($v['id']);
    $filter .= '&category=eq.' . rawurlencode($k['id']) . '&subcategory=eq.' . rawurlencode($v['id']);
    $s['ld'][] = mrvice([['Oglasi', '/oglasi'], [$k['naziv'], '/oglasi?kat=' . $k['id']], [$v['naziv'], '/oglasi?kat=' . $k['id'] . '&pod=' . $v['id']]]);
  } elseif ($k) {
    $s['naslov'] = $k['naziv'] . ' – oglasi kolekcionara | Geek Srbija';
    $s['opis'] = $k['naziv'] . ': oglasi kolekcionara iz cele Srbije. Kupuj, licitiraj i menjaj na Geek Srbiji.';
    $s['kanon'] = GS_BAZA . '/oglasi?kat=' . rawurlencode($k['id']);
    $filter .= '&category=eq.' . rawurlencode($k['id']);
    $s['ld'][] = mrvice([['Oglasi', '/oglasi'], [$k['naziv'], '/oglasi?kat=' . $k['id']]]);
  } elseif (($q['tip'] ?? '') === 'licitacija') {
    $s['naslov'] = 'Licitacije kolekcionarskih stvari | Geek Srbija';
    $s['opis'] = 'Aktivne licitacije: figure, kartice, stripovi, LEGO i retro igre. Ponudi i pobedi na Geek Srbiji.';
    $s['kanon'] = GS_BAZA . '/oglasi?tip=licitacija';
    $filter .= '&is_auction=is.true';
  } else {
    $s['naslov'] = 'Svi kolekcionarski oglasi | Geek Srbija';
    $s['kanon'] = GS_BAZA . '/oglasi';
  }
  // Pretraga i ostali filteri: Google prati linkove, ali ih ne indeksira kao zasebne strane
  // vrsta i izdavač imaju svoje strane (u mapi sajta), pa se indeksiraju
  $poznato = array_intersect_key($q, array_filter(['kat' => 1, 'tip' => 1, 'pod' => (bool)$v, 'izd' => (bool)$iz]));
  if (count($q) > count($poznato) || (isset($q['kat']) && !$k)) $s['robots'] = 'noindex,follow';
  $s['telo'] = '<h1>' . h(preg_replace('/ \|.*$/', '', $s['naslov'])) . '</h1>' . spisak_oglasa(sb("listings?select=$POLJA&$filter&order=created_at.desc&limit=200") ?: []);

} elseif ($prvi === 'oglas' && preg_match('/^(\d+)(-[a-z0-9-]*)?$/', $drugi, $mo)) {
  $r = sb('listings?select=id,title,description,price,final_price,photos,status,condition,city,category,is_auction,ends_at,created_at,grade,seller:profiles!listings_seller_id_fkey(username)&id=eq.' . $mo[1]);
  $o = $r[0] ?? null;
  if ($r === null) { /* baza nije odgovorila: obična strana, bez 404 */ }
  elseif (!$o) nema($s, 'Oglas ne postoji ili je uklonjen');
  else {
    // stara adresa bez naziva (/oglas/123) trajno vodi na adresu sa nazivom
    if (empty($mo[2]) && slug_oglasa($o['title']) !== '') {
      header('Location: ' . GS_BAZA . url_oglasa($o['id'], $o['title']) . (($_SERVER['QUERY_STRING'] ?? '') !== '' ? '?' . $_SERVER['QUERY_STRING'] : ''), true, 301); exit;
    }
    $k = kategorija($o['category']);
    $cena = $o['final_price'] ?: $o['price'];
    $prodato = $o['status'] !== 'active';
    $oznaka = ['expired' => 'istekao', 'paused' => 'pauziran'][$o['status']] ?? 'prodato';
    $s['naslov'] = $o['title'] . ' – ' . rsd($cena) . ($prodato ? " ($oznaka)" : '') . ' | Geek Srbija';
    $s['opis'] = kratko(($prodato ? ucfirst($oznaka) . '. ' : '') . $o['title'] . ', ' . mb_strtolower($o['condition'], 'UTF-8') . ', ' . rsd($cena) . ', ' . $o['city'] . '. ' . $o['description']);
    $s['kanon'] = GS_BAZA . url_oglasa($o['id'], $o['title']);
    $s['tip'] = 'product';
    $slike = array_map('slika', $o['photos'] ?: []);
    // Slika za deljenje: fotografija oglasa sa cenom i logom (pravi je og-slika.php); v= menja adresu kad se oglas promeni
    $s['slika'] = GS_BAZA . '/og-slika.php?id=' . (int)$o['id'] . '&v=' . substr(md5($o['title'] . $cena . ($o['photos'][0] ?? '') . $o['status']), 0, 8);
    $novo = in_array($o['condition'], ['Novo neotvoreno', 'Mint'], true);
    $proizvod = ['@context' => 'https://schema.org', '@type' => 'Product', 'name' => $o['title'],
      'description' => kratko($o['description'] ?: $o['title'], 500), 'category' => $k['naziv'] ?? null,
      'offers' => ['@type' => 'Offer', 'url' => $s['kanon'], 'price' => (string)$cena, 'priceCurrency' => 'RSD',
        'availability' => $prodato ? 'https://schema.org/SoldOut' : 'https://schema.org/InStock',
        'itemCondition' => $o['condition'] === 'Oštećeno' ? 'https://schema.org/DamagedCondition' : ($o['condition'] === 'Novo neotvoreno' ? 'https://schema.org/NewCondition' : 'https://schema.org/UsedCondition'),
        'seller' => ['@type' => 'Person', 'name' => $o['seller']['username'] ?? 'kolekcionar'],
        'areaServed' => 'RS']];
    if ($slike) $proizvod['image'] = $slike;
    $s['ld'][] = array_filter($proizvod);
    $s['ld'][] = mrvice([['Oglasi', '/oglasi'], [$k['naziv'] ?? 'Oglasi', '/oglasi?kat=' . $o['category']], [$o['title'], url_oglasa($o['id'], $o['title'])]]);
    $s['telo'] = '<h1>' . h($o['title']) . '</h1><p><b>' . rsd($cena) . '</b>' . ($prodato ? " ($oznaka)" : '') . ' · ' . h($o['condition']) . ' · ' . h($o['city'])
      . ($o['is_auction'] ? ' · licitacija' : '') . '</p>'
      . ($slike ? '<img src="' . h($slike[0]) . '" alt="' . h($o['title']) . '" width="600" height="600" style="max-width:100%;height:auto">' : '')
      . '<p>' . nl2br(h($o['description'])) . '</p>'
      . '<p>Prodavac: <a href="/prodavac/' . rawurlencode($o['seller']['username'] ?? '') . '">@' . h($o['seller']['username'] ?? '') . '</a> · '
      . '<a href="/oglasi?kat=' . h($o['category']) . '">' . h($k['naziv'] ?? 'Oglasi') . '</a></p>';
  }

} elseif ($prvi === 'prodavac' && $drugi !== '') {
  $r = sb('profiles?select=id,username,city,bio,created_at&username=eq.' . rawurlencode($drugi));
  $p = $r[0] ?? null;
  if ($r !== null && !$p) nema($s, 'Kolekcionar ne postoji');
  elseif ($p) {
    $oglasi = sb("listings?select=$POLJA&status=eq.active&seller_id=eq." . $p['id'] . '&order=created_at.desc&limit=100') ?: [];
    $s['naslov'] = '@' . $p['username'] . ($p['city'] ? ' iz grada ' . $p['city'] : '') . ' – kolekcionar | Geek Srbija';
    $s['opis'] = kratko('Kolekcionar @' . $p['username'] . ($p['city'] ? ', ' . $p['city'] : '') . ': ' . count($oglasi) . ' aktivnih oglasa. ' . ($p['bio'] ?: ''));
    $s['kanon'] = GS_BAZA . '/prodavac/' . rawurlencode($p['username']);
    $s['tip'] = 'profile';
    if (!$oglasi) $s['robots'] = 'noindex,follow';   // profil bez oglasa nema šta da ponudi pretrazi
    $s['telo'] = '<h1>@' . h($p['username']) . '</h1><p>' . h($p['bio'] ?: '') . '</p><h2>Oglasi</h2>' . spisak_oglasa($oglasi);
  }

} elseif ($prvi === 'dogadjaj' && $drugi !== '') {
  $r = sb('events?select=id,title,kind,city,venue,starts_at,ends_at,description,organizer,link&status=eq.odobren&id=eq.' . rawurlencode($drugi));
  $e = $r[0] ?? null;
  if ($e) $e['description'] = trim(html_entity_decode(strip_tags(str_replace('\\n', "\n", (string)$e['description'])), ENT_QUOTES | ENT_HTML5, 'UTF-8'));
  if ($r !== null && !$e) nema($s, 'Događaj ne postoji');
  elseif ($e) {
    $dan = date('j.n.Y.', strtotime($e['starts_at']));
    $s['naslov'] = $e['title'] . ' – ' . $e['city'] . ', ' . $dan . ' | Geek Srbija';
    $s['opis'] = kratko($e['title'] . ', ' . $e['venue'] . ', ' . $e['city'] . ', ' . $dan . '. ' . $e['description']);
    $s['kanon'] = GS_BAZA . '/dogadjaj/' . rawurlencode($e['id']);
    $s['ld'][] = array_filter(['@context' => 'https://schema.org', '@type' => 'Event', 'name' => $e['title'],
      'startDate' => $e['starts_at'], 'endDate' => $e['ends_at'], 'description' => kratko($e['description'] ?: $e['title'], 500),
      'eventStatus' => 'https://schema.org/EventScheduled', 'eventAttendanceMode' => 'https://schema.org/OfflineEventAttendanceMode',
      'location' => ['@type' => 'Place', 'name' => $e['venue'], 'address' => ['@type' => 'PostalAddress', 'addressLocality' => $e['city'], 'addressCountry' => 'RS']],
      'organizer' => $e['organizer'] ? ['@type' => 'Organization', 'name' => $e['organizer'], 'url' => $e['link'] ?: null] : null]);
    $s['telo'] = '<h1>' . h($e['title']) . '</h1><p>' . h($dan) . ' · ' . h($e['venue']) . ', ' . h($e['city']) . '</p><p>' . nl2br(h($e['description'])) . '</p>';
  }

} elseif ($prvi === 'grad' && $drugi !== '') {
  $g = $GS_PODACI['gradovi'][$drugi] ?? null;
  if (!$g) nema($s, 'Taj grad nije na spisku');
  else {
    $oglasi = sb("listings?select=$POLJA&status=eq.active&city=eq." . rawurlencode($g) . '&order=created_at.desc&limit=100') ?: [];
    $s['naslov'] = $g . ': kolekcionarski oglasi | Geek Srbija';
    $s['opis'] = 'Kolekcionarski oglasi u gradu ' . $g . ': figure, kartice, stripovi, LEGO, retro igre i ploče. Kupuj blizu sebe i preuzmi lično.';
    if (!$oglasi) $s['robots'] = 'noindex,follow';
    $s['telo'] = '<h1>' . h($g) . ': kolekcionarski oglasi</h1>' . spisak_oglasa($oglasi);
  }

} elseif ($prvi === 'katalog' && $drugi !== '' && $drugi !== 'novi') {
  $r = sb('catalog_items?select=id,name,category,brand,year,number,description&status=eq.odobren&id=eq.' . rawurlencode($drugi));
  $x = $r[0] ?? null;
  if ($r !== null && !$x) nema($s, 'Predmet nije u katalogu');
  elseif ($x) {
    $pun = trim($x['name'] . ($x['number'] ? ' #' . $x['number'] : '') . ($x['year'] ? ' (' . $x['year'] . ')' : ''));
    $s['naslov'] = $pun . ' – katalog, cena, ko prodaje | Geek Srbija';
    $s['opis'] = kratko($pun . ($x['brand'] ? ', ' . $x['brand'] : '') . '. Ko ima, ko traži i oglasi za ovaj predmet na Geek Srbiji. ' . $x['description']);
    $s['kanon'] = GS_BAZA . '/katalog/' . rawurlencode($x['id']);
    $s['telo'] = '<h1>' . h($pun) . '</h1><p>' . nl2br(h($x['description'])) . '</p>';
  }

} elseif ($prvi === 'serijali' && $drugi !== '' && $drugi !== 'nova') {
  $r = sb('series?select=id,name,description&status=eq.odobren&id=eq.' . rawurlencode($drugi));
  $x = $r[0] ?? null;
  if ($r !== null && !$x) nema($s, 'Serijal ne postoji');
  elseif ($x) {
    $s['naslov'] = $x['name'] . ' – serijal, spisak i razmena | Geek Srbija';
    $s['opis'] = kratko($x['name'] . ': prati šta imaš, šta ti fali i nađi kolekcionare za razmenu duplikata. ' . $x['description']);
    $s['kanon'] = GS_BAZA . '/serijali/' . rawurlencode($x['id']);
    $s['telo'] = '<h1>' . h($x['name']) . '</h1><p>' . nl2br(h($x['description'])) . '</p>';
  }

} elseif ($prvi === 'vodic') {
  // Vodiči: isti tekst kao na sajtu (vodici.json), ceo članak za Google
  $vodici = json_decode(@file_get_contents(__DIR__ . '/vodici.json') ?: '[]', true) ?: [];
  if ($drugi === '') {
    $s['naslov'] = 'Vodiči za kolekcionare | Geek Srbija';
    $s['opis'] = 'Praktični vodiči za kolekcionare: procena stripova, prvo izdanje, pakovanje paketa, ocena stanja karata i popis kolekcije.';
    $s['kanon'] = GS_BAZA . '/vodic';
    $s['telo'] = '<h1>Vodiči za kolekcionare</h1><ul class="seo-lista">';
    foreach ($vodici as $v) $s['telo'] .= '<li><a href="/vodic/' . h($v['slug']) . '">' . h($v['naslov']) . '</a>: ' . h($v['kratko']) . '</li>';
    $s['telo'] .= '</ul>';
  } else {
    $v = null;
    foreach ($vodici as $x) if ($x['slug'] === $drugi) $v = $x;
    if (!$v) nema($s, 'Vodič ne postoji');
    else {
      $s['naslov'] = $v['naslov'] . ' | Geek Srbija';
      $s['opis'] = kratko($v['kratko']);
      $s['kanon'] = GS_BAZA . '/vodic/' . rawurlencode($v['slug']);
      $s['tip'] = 'article';
      $s['ld'][] = mrvice([['Vodiči', '/vodic'], [$v['naslov'], '/vodic/' . $v['slug']]]);
      $s['ld'][] = ['@context' => 'https://schema.org', '@type' => 'Article', 'headline' => $v['naslov'], 'description' => $v['kratko'],
        'url' => $s['kanon'], 'inLanguage' => 'sr', 'publisher' => ['@type' => 'Organization', 'name' => 'Geek Srbija', 'logo' => GS_BAZA . '/icon-512.png']];
      $s['telo'] = '<article><h1>' . h($v['naslov']) . '</h1><p>' . h($v['kratko']) . '</p>' . $v['telo'] . '</article>';
    }
  }

} elseif ($prvi === 'forum') {
  // Forum: naslovi i tekst tema za pretraživače (pregledač posle crta pravu stranu)
  $FORUM_OPSTE = ['pomoc' => 'Pomoć i pitanja', 'procena' => 'Procena i identifikacija', 'exyu' => 'Ex-YU kolekcionarstvo', 'susreti' => 'Sajmovi i susreti', 'caskanje' => 'Ćaskanje'];
  $forum_kat = function ($id) use ($FORUM_OPSTE) { if (isset($FORUM_OPSTE[$id])) return $FORUM_OPSTE[$id]; $k = kategorija($id); return $k['naziv'] ?? null; };
  $treci = $d[2] ?? '';
  $spisak_tema = function ($teme) {
    $o = '<ul class="seo-lista">';
    foreach ($teme ?: [] as $t) $o .= '<li><a href="/forum/tema/' . (int)$t['id'] . '">' . h($t['title']) . '</a> · ' . (int)$t['replies'] . ' odg.</li>';
    return $o . '</ul>';
  };
  if ($drugi === 'tema' && preg_match('/^(\d+)/', $treci, $m)) {
    $r = sb('forum_threads?select=id,title,category,created_at,last_post_at,replies&removed=is.false&id=eq.' . (int)$m[1]);
    $t = $r[0] ?? null;
    if ($r !== null && !$t) nema($s, 'Tema ne postoji');
    elseif ($t) {
      $objave = sb('forum_posts?select=id,body,created_at,autor:profiles!forum_posts_author_id_fkey(username)&removed=is.false&thread_id=eq.' . (int)$t['id'] . '&order=id.asc&limit=40') ?: [];
      $kn = $forum_kat($t['category']) ?: 'Forum';
      $s['naslov'] = $t['title'] . ' – Forum | Geek Srbija';
      $s['opis'] = kratko(($objave[0]['body'] ?? $t['title']));
      $s['kanon'] = GS_BAZA . '/forum/tema/' . (int)$t['id'];
      $s['tip'] = 'article';
      $s['ld'][] = mrvice([['Forum', '/forum'], [$kn, '/forum/k/' . $t['category']], [$t['title'], '/forum/tema/' . (int)$t['id']]]);
      $kom = [];
      foreach (array_slice($objave, 1) as $o) $kom[] = ['@type' => 'Comment', 'text' => kratko($o['body'], 500), 'datePublished' => $o['created_at'], 'author' => ['@type' => 'Person', 'name' => $o['autor']['username'] ?? 'član']];
      if ($objave) $s['ld'][] = ['@context' => 'https://schema.org', '@type' => 'DiscussionForumPosting', 'headline' => $t['title'], 'url' => $s['kanon'],
        'text' => kratko($objave[0]['body'], 1000), 'datePublished' => $t['created_at'], 'dateModified' => $t['last_post_at'],
        'author' => ['@type' => 'Person', 'name' => $objave[0]['autor']['username'] ?? 'član'], 'commentCount' => (int)$t['replies'], 'comment' => $kom];
      $s['telo'] = '<h1>' . h($t['title']) . '</h1><p><a href="/forum/k/' . h($t['category']) . '">' . h($kn) . '</a></p>';
      foreach ($objave as $o) $s['telo'] .= '<article><p><b>@' . h($o['autor']['username'] ?? 'član') . '</b></p><p>' . nl2br(h($o['body'])) . '</p></article>';
    }
  } elseif ($drugi === 'k' && $treci !== '' && $forum_kat($treci)) {
    $kn = $forum_kat($treci);
    $s['naslov'] = $kn . ' – forum kolekcionara | Geek Srbija';
    $s['opis'] = $kn . ': pitanja, procene i razgovori kolekcionara iz Srbije na forumu Geek Srbije.';
    $s['kanon'] = GS_BAZA . '/forum/k/' . rawurlencode($treci);
    $s['ld'][] = mrvice([['Forum', '/forum'], [$kn, '/forum/k/' . $treci]]);
    $teme = sb('forum_threads?select=id,title,replies&removed=is.false&category=eq.' . rawurlencode($treci) . '&order=last_post_at.desc&limit=50');
    if (!$teme) $s['robots'] = 'noindex,follow';
    $s['telo'] = '<h1>' . h($kn) . ' – forum</h1>' . $spisak_tema($teme);
  } elseif ($drugi === '') {
    $s['naslov'] = 'Forum kolekcionara | Geek Srbija';
    $s['opis'] = 'Forum kolekcionara iz Srbije: procena i identifikacija izdanja, ex-YU kolekcionarstvo, sajmovi, stripovi, kartice, figure, ploče i LEGO.';
    $s['kanon'] = GS_BAZA . '/forum';
    $s['telo'] = '<h1>Forum kolekcionara</h1><p>' . h($s['opis']) . '</p>' . $spisak_tema(sb('forum_threads?select=id,title,replies&removed=is.false&order=last_post_at.desc&limit=50'));
  } else {
    $s['robots'] = 'noindex,follow';   // nova tema, pretraga
  }

} elseif (isset($STATICNE[$prvi]) && $drugi === '') {
  [$n, $o] = $STATICNE[$prvi];
  $s['naslov'] = $n . ' | Geek Srbija';
  $s['opis'] = $o;
  $s['telo'] = '<h1>' . h($n) . '</h1><p>' . h($o) . '</p>';
  if ($prvi === 'dogadjaji') {
    $ev = sb('events?select=id,title,city,starts_at&status=eq.odobren&ends_at=gte.' . rawurlencode(gmdate('Y-m-d\TH:i:s\Z')) . '&order=starts_at.asc&limit=100') ?: [];
    $s['telo'] .= '<ul class="seo-lista">';
    foreach ($ev as $e) $s['telo'] .= '<li><a href="/dogadjaj/' . rawurlencode($e['id']) . '">' . h($e['title']) . '</a> · ' . h($e['city']) . ' · ' . date('j.n.Y.', strtotime($e['starts_at'])) . '</li>';
    $s['telo'] .= '</ul>';
  }
  if (count($q)) $s['robots'] = 'noindex,follow';

} elseif (in_array($prvi, $PRIVATNE, true)) {
  $s['robots'] = 'noindex,nofollow';

} elseif ($prvi === 'serije') {
  header('Location: ' . GS_BAZA . '/serijali' . ($drugi !== '' ? '/' . rawurlencode($drugi) : ''), true, 301); exit;
} elseif (in_array($prvi, ['cene', 'cena', 'za-prodavnice'], true)) {
  header('Location: ' . GS_BAZA . '/', true, 301); exit;
} else {
  nema($s, 'Strana ne postoji');
}

// ---------------------------------------------------------------- sklapanje strane
$html = file_get_contents(__DIR__ . '/index.html');
$zameni = function ($obrazac, $novo) use (&$html) { $html = preg_replace($obrazac, $novo, $html, 1); };
$zameni('#<title>.*?</title>#s', '<title>' . h($s['naslov']) . '</title>');
$zameni('#<meta name="description" content="[^"]*">#', '<meta name="description" content="' . h($s['opis']) . '">');
$zameni('#<meta property="og:type" content="[^"]*">#', '<meta property="og:type" content="' . h($s['tip']) . '">');
$zameni('#<meta property="og:title" content="[^"]*">#', '<meta property="og:title" content="' . h(preg_replace('/ \| Geek Srbija$/', '', $s['naslov'])) . '">');
$zameni('#<meta property="og:description" content="[^"]*">#', '<meta property="og:description" content="' . h($s['opis']) . '">');
$zameni('#<meta property="og:image" content="[^"]*">#', '<meta property="og:image" content="' . h($s['slika']) . '">');
if ($s['slika'] !== GS_BAZA . '/og.png' && strpos($s['slika'], '/og-slika.php') === false) $html = preg_replace('#\s*<meta property="og:image:(width|height)" content="\d+">#', '', $html);

$glava = '  <link rel="canonical" href="' . h($s['kanon']) . "\">\n"
  . '  <meta property="og:url" content="' . h($s['kanon']) . "\">\n"
  . '  <meta name="robots" content="' . h($s['robots']) . "\">\n";
foreach ($s['ld'] as $ld) {
  $glava .= '  <script type="application/ld+json">' . json_encode($ld, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_HEX_TAG) . "</script>\n";
}
$html = str_replace('</head>', $glava . '</head>', $html);
if ($s['telo'] !== '') {
  $html = str_replace('<main id="app" class="wrap" tabindex="-1"></main>',
    '<main id="app" class="wrap" tabindex="-1"><div class="section seo-pre">' . $s['telo'] . '</div></main>', $html);
}

http_response_code($s['status']);
header('Content-Type: text/html; charset=utf-8');
// Strana je ista za sve posetioce (lični delovi se crtaju u pregledaču), pa je Cloudflare može čuvati:
// 60 s sveža, a do 10 min se šalje odmah dok se u pozadini osvežava (štiti od zastoja hostinga).
// Pregledač uvek proverava novu verziju (max-age=0).
header('Cache-Control: public, max-age=0, s-maxage=60, stale-while-revalidate=600, stale-if-error=86400');
gs_posalji($html);
