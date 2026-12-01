<?php
// Geek Srbija: pronalazi sliku predmeta sa police po nazivu i kategoriji.
// Izvori po kategoriji: Deezer i iTunes (omoti albuma), Scryfall (Magic), YGOPRODeck (Yu-Gi-Oh!), Brickset (LEGO po broju seta),
// Open Library (korice knjiga) i Wikipedija (igre, filmovi, stripovi, konzole, knjige). Vraća do 6 predloga, najbolji prvi.
// Odgovor se čuva 30 dana u privremenoj fascikli servera, pa se isti predmet traži samo jednom.
define('GS_SEO', 1);
require __DIR__ . '/seo/lib.php';
require __DIR__ . '/seo/bgg-lib.php';

ini_set('serialize_precision', '-1');
header('Content-Type: application/json; charset=utf-8');
header('X-Content-Type-Options: nosniff');
$q = trim(preg_replace('/\s+/u', ' ', (string)($_GET['q'] ?? '')));
$kat = (string)($_GET['kat'] ?? '');
if (mb_strlen($q, 'UTF-8') < 2 || mb_strlen($q, 'UTF-8') > 90 || !kategorija($kat)) { http_response_code(400); echo '{"kandidati":[]}'; exit; }

$kes = sys_get_temp_dir() . '/gs-slp4-' . md5($kat . '|' . mb_strtolower($q, 'UTF-8')) . '.json';
if (is_file($kes) && time() - filemtime($kes) < 30 * 86400) { header('Cache-Control: public, max-age=86400'); readfile($kes); exit; }

const UA = 'GeekSrbija/1.0 (+https://www.geeksrbija.in.rs; slike za kolekcionarsku policu)';
function dohvati($url, $json = true) {
  $c = curl_init($url);
  curl_setopt_array($c, [CURLOPT_RETURNTRANSFER => true, CURLOPT_TIMEOUT => 6, CURLOPT_CONNECTTIMEOUT => 3, CURLOPT_FOLLOWLOCATION => true,
    CURLOPT_USERAGENT => UA, CURLOPT_HTTPHEADER => ['Accept: application/json'], CURLOPT_ENCODING => '']);
  $telo = curl_exec($c); $kod = curl_getinfo($c, CURLINFO_HTTP_CODE); curl_close($c);
  if ($kod !== 200 || $telo === false) return null;
  return $json ? json_decode($telo, true) : $telo;
}
function postoji($url) {
  $c = curl_init($url);
  curl_setopt_array($c, [CURLOPT_NOBODY => true, CURLOPT_TIMEOUT => 5, CURLOPT_FOLLOWLOCATION => true, CURLOPT_USERAGENT => UA]);
  curl_exec($c); $kod = curl_getinfo($c, CURLINFO_HTTP_CODE); curl_close($c);
  return $kod === 200;
}
// Reči bez dijakritika, malim slovima, bez interpunkcije i reči koje ništa ne govore
function reci($t) {
  $t = mb_strtolower((string)$t, 'UTF-8');
  // ćirilica u latinicu (srpska Wikipedija ima naslove na ćirilici)
  $t = strtr($t, ['а' => 'a', 'б' => 'b', 'в' => 'v', 'г' => 'g', 'д' => 'd', 'ђ' => 'dj', 'е' => 'e', 'ж' => 'z', 'з' => 'z', 'и' => 'i', 'ј' => 'j', 'к' => 'k',
    'л' => 'l', 'љ' => 'lj', 'м' => 'm', 'н' => 'n', 'њ' => 'nj', 'о' => 'o', 'п' => 'p', 'р' => 'r', 'с' => 's', 'т' => 't', 'ћ' => 'c', 'у' => 'u', 'ф' => 'f',
    'х' => 'h', 'ц' => 'c', 'ч' => 'c', 'џ' => 'dz', 'ш' => 's']);
  $t = strtr($t, ['č' => 'c', 'ć' => 'c', 'š' => 's', 'ž' => 'z', 'đ' => 'dj', 'é' => 'e', 'ö' => 'o', 'ü' => 'u', 'ä' => 'a']);
  $t = preg_replace('/[^a-z0-9]+/', ' ', $t);
  $bez = array_flip(['the', 'a', 'an', 'of', 'and', 'i', 'u', 'na', 'za', 'od', 'sa', 'lp', 'cd', 'album', 'ploca', 'vinil', 'vinyl', 'knjiga', 'igra',
    'drustvena', 'board', 'game', 'video', 'eng', 'srp', 'komplet', 'original', 'originalno', 'novo', 'nova', 'nov', 'mint', 'izdanje', 'edition', 'kutija', 'box']);
  return array_values(array_filter(explode(' ', $t), fn($r) => $r !== '' && !isset($bez[$r])));
}
// Koliko reči iz naziva predmeta ima u nazivu predloga (0–1)
function slicnost($upit, $naslov) {
  $u = array_unique(reci($upit)); $n = array_flip(reci($naslov));
  if (!$u) return 0;
  $pogodak = count(array_filter($u, fn($r) => isset($n[$r])));
  return $pogodak / count($u);
}

$kandidati = [];
$dodaj = function ($url, $izvor, $naslov, $ocena) use (&$kandidati) {
  if (!$url || !preg_match('#^https://#', $url) || $ocena < 0.5) return;
  foreach ($kandidati as $k) if ($k['url'] === $url) return;
  $kandidati[] = ['url' => $url, 'izvor' => $izvor, 'naslov' => $naslov, 'ocena' => round($ocena, 2)];
};
$enc = rawurlencode($q);
$mala = mb_strtolower($q, 'UTF-8');

// Wikipedija: naslov stranice mora da liči na naziv; dodatak u zagradi („(board game)“) pomaže da se izabere pravi članak
$wiki = function ($jezik, $upit, $nagovestaj = '') use ($dodaj, $q) {
  $d = dohvati("https://$jezik.wikipedia.org/w/api.php?action=query&format=json&generator=search&gsrlimit=5&prop=pageimages&piprop=thumbnail&pithumbsize=600&pilicense=any&gsrsearch=" . rawurlencode(trim("$upit $nagovestaj")));
  foreach (($d['query']['pages'] ?? []) as $p) {
    $src = $p['thumbnail']['source'] ?? null;
    if (!$src) continue;
    $osnova = preg_replace('/\s*\(.*\)$/', '', $p['title']);
    $o = min(slicnost($q, $osnova), slicnost($osnova, $q) + 0.25);
    if ($nagovestaj && stripos($p['title'], "($nagovestaj") !== false) $o += 0.15;
    if (implode(' ', reci($osnova)) === implode(' ', reci($q))) $o += 0.1; // tačan naslov ispred rimejkova i nastavaka
    if (preg_match('/\((?:\d{4}|.*remake|.*remaster)/i', $p['title'])) $o -= 0.12; // „(2026 video game)“: novija verzija istog naslova
    $o -= ($p['index'] ?? 1) * 0.02;
    $dodaj(preg_replace('/\?.*$/', '', $src), 'Wikipedija', $p['title'], $o);
  }
};

switch ($kat) {
  case 'muzika':
    $d = dohvati("https://api.deezer.com/search/album?limit=6&q=$enc");
    foreach (($d['data'] ?? []) as $a) $dodaj($a['cover_xl'] ?? $a['cover_big'] ?? null, 'Deezer', $a['artist']['name'] . ' – ' . $a['title'], slicnost($q, $a['artist']['name'] . ' ' . $a['title']));
    if (count($kandidati) < 2) {
      $d = dohvati("https://itunes.apple.com/search?entity=album&limit=6&term=$enc");
      foreach (($d['results'] ?? []) as $a) $dodaj(str_replace('100x100bb', '600x600bb', $a['artworkUrl100'] ?? ''), 'iTunes', $a['artistName'] . ' – ' . $a['collectionName'], slicnost($q, $a['artistName'] . ' ' . $a['collectionName']) - 0.05);
    }
    break;
  case 'kartice':
    if (preg_match('/booster|display|deck|\bbox\b|kutij|starter|bundle|\betb\b|album|sleeve/u', $mala)) break; // zatvoren proizvod, nije jedna karta
    $ime = preg_replace('/magic:?|the gathering|\bmtg\b|yu-?gi-?oh!?|pok[eé]mon|\bkart[aei]c?[ae]?\b|\btcg\b|\b(1st|first|unlimited) edition\b|\b(ultra|super|secret|ghost) rare\b|\bholo\b|\(.*?\)|\b[A-Z]{2,5}-[A-Z]{0,3}\d{2,4}\b|[–—|].*$/iu', ' ', $q);
    $ime = trim(preg_replace('/\s+/', ' ', preg_replace('/\b[A-Z]{2,5}\b|\b\d+(st|nd|rd|th)?\b/u', ' ', $ime))); // kod seta (LOB, SDK) i brojevi
    if (mb_strlen($ime, 'UTF-8') < 3) break;
    if (preg_match('/yu-?gi/u', $mala)) {
      $d = dohvati('https://db.ygoprodeck.com/api/v7/cardinfo.php?fname=' . rawurlencode($ime));
      if (!$d && str_word_count($ime) > 2) $d = dohvati('https://db.ygoprodeck.com/api/v7/cardinfo.php?fname=' . rawurlencode(implode(' ', array_slice(explode(' ', $ime), 0, 3))));
      foreach (array_slice($d['data'] ?? [], 0, 4) as $c) $dodaj($c['card_images'][0]['image_url'] ?? null, 'YGOPRODeck', $c['name'], slicnost($ime, $c['name']));
    } elseif (!preg_match('/pok[eé]mon|pikachu|charizard/u', $mala)) {
      $c = dohvati('https://api.scryfall.com/cards/named?fuzzy=' . rawurlencode($ime));
      if ($c) $dodaj($c['image_uris']['normal'] ?? $c['card_faces'][0]['image_uris']['normal'] ?? null, 'Scryfall', $c['name'], max(0.6, slicnost($ime, $c['name'])));
    }
    break;
  case 'lego':
    if (preg_match('/\b(\d{4,6})(?:-\d)?\b/', $q, $m)) {
      $url = "https://images.brickset.com/sets/images/{$m[1]}-1.jpg";
      if (postoji($url)) $dodaj($url, 'Brickset', "LEGO {$m[1]}", 1);
    }
    break;
  case 'knjige':
    $d = dohvati('https://openlibrary.org/search.json?limit=6&fields=title,author_name,cover_i&q=' . $enc);
    foreach (($d['docs'] ?? []) as $b) if (!empty($b['cover_i']))
      $dodaj("https://covers.openlibrary.org/b/id/{$b['cover_i']}-L.jpg", 'Open Library', $b['title'] . (isset($b['author_name'][0]) ? ' – ' . $b['author_name'][0] : ''), slicnost($q, $b['title'] . ' ' . implode(' ', $b['author_name'] ?? [])));
    $wiki('en', $q, 'novel');
    $wiki('sr', $q);
    break;
  case 'drustvene':
    foreach (bgg_slike($q) as $b) $dodaj($b['url'], 'BoardGameGeek', $b['naslov'], slicnost($q, preg_replace('/\s*\(\d{4}\)$/', '', $b['naslov'])) + 0.05);
    $wiki('en', $q, 'board game');
    break;
  case 'videoigre': $wiki('en', $q, preg_match('/konzol|console|playstation \d?$|game ?boy|mega drive|genesis|nintendo 64|\bnes\b|snes|xbox( one| 360)?$/u', $mala) ? '' : 'video game'); break;
  case 'film': $wiki('en', $q, 'film'); break;
  case 'stripovi': $wiki('en', $q, 'comics'); $wiki('sr', $q); break;
  case 'minijature': $wiki('en', $q, 'game'); break;
}

usort($kandidati, fn($a, $b) => $b['ocena'] <=> $a['ocena']);
$telo = json_encode(['kandidati' => array_slice($kandidati, 0, 6)], JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
@file_put_contents($kes, $telo, LOCK_EX);
header('Cache-Control: public, max-age=86400');
echo $telo;
