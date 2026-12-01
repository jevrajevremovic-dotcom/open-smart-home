<?php
// Geek Srbija: BoardGameGeek XML API2 (od jeseni 2025. traži token registrovane aplikacije: boardgamegeek.com/applications).
// Bez tokena (GS_BGG prazan) sve funkcije vraćaju „nije aktivno“, a sajt radi kao i pre.
// Uslovi BGG-a: samo nekomercijalna upotreba, uz navođenje BoardGameGeek-a kao izvora.
if (!defined('GS_SEO')) { http_response_code(403); exit; }

function bgg_aktivan() { return defined('GS_BGG') && GS_BGG !== ''; }

// Vraća [kod, SimpleXMLElement|null]. 202 = BGG još priprema odgovor (kolekcija), treba pokušati ponovo.
function bgg_xml($putanja) {
  $c = curl_init('https://boardgamegeek.com/xmlapi2/' . $putanja);
  curl_setopt_array($c, [CURLOPT_RETURNTRANSFER => true, CURLOPT_TIMEOUT => 12, CURLOPT_CONNECTTIMEOUT => 4, CURLOPT_FOLLOWLOCATION => true, CURLOPT_ENCODING => '',
    CURLOPT_USERAGENT => 'GeekSrbija/1.0 (+https://www.geeksrbija.in.rs)', CURLOPT_HTTPHEADER => ['Authorization: Bearer ' . GS_BGG, 'Accept: application/xml']]);
  $telo = curl_exec($c); $kod = curl_getinfo($c, CURLINFO_HTTP_CODE); curl_close($c);
  if ($telo === false || $telo === '') return [$kod ?: 502, null];
  libxml_use_internal_errors(true);
  $x = simplexml_load_string($telo, 'SimpleXMLElement', LIBXML_NONET);
  return [$kod, $x ?: null];
}

function bgg_kes($kljuc, $ttl, $f) {
  $fajl = sys_get_temp_dir() . '/gs-bgg-' . md5($kljuc) . '.json';
  if (is_file($fajl) && time() - filemtime($fajl) < $ttl) return json_decode(file_get_contents($fajl), true);
  $v = $f();
  if ($v !== null) @file_put_contents($fajl, json_encode($v, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES), LOCK_EX);
  return $v;
}

// Igre koje korisnik ima (own=1). ['status' => 'ok'|'ceka'|'nema'|'greska', 'igre' => [...]]
function bgg_kolekcija($korisnik) {
  $fajl = sys_get_temp_dir() . '/gs-bgg-kol-' . md5(mb_strtolower($korisnik, 'UTF-8')) . '.json';
  if (is_file($fajl) && time() - filemtime($fajl) < 1800) return json_decode(file_get_contents($fajl), true);
  [$kod, $x] = bgg_xml('collection?own=1&username=' . rawurlencode($korisnik));
  if ($kod === 202) return ['status' => 'ceka'];
  if ($kod === 429) return ['status' => 'greska', 'poruka' => 'BGG trenutno prima previše zahteva. Pokušaj za minut.'];
  if ($kod === 401 || $kod === 403) return ['status' => 'greska', 'poruka' => 'BGG nije prihvatio token sajta.'];
  if (!$x) return ['status' => 'greska', 'poruka' => 'BGG ne odgovara. Pokušaj kasnije.'];
  if ($x->getName() === 'errors' || isset($x->error)) return ['status' => 'nema', 'poruka' => 'Na BGG-u nema korisnika sa tim imenom.'];
  $igre = [];
  foreach ($x->item as $i) {
    $naziv = trim((string)$i->name);
    if ($naziv === '') continue;
    $igre[] = ['id' => (int)$i['objectid'], 'naziv' => $naziv, 'godina' => (int)$i->yearpublished ?: null,
      'slika' => (string)$i->image ?: null, 'mala' => (string)$i->thumbnail ?: null, 'prosirenje' => (string)$i['subtype'] === 'boardgameexpansion'];
  }
  $r = ['status' => 'ok', 'igre' => $igre];
  @file_put_contents($fajl, json_encode($r, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES), LOCK_EX);
  return $r;
}

// Slike za naziv igre (za sliku na polici): tačan naziv prvo, pa obična pretraga; slike iz /thing
function bgg_slike($q) {
  if (!bgg_aktivan()) return [];
  return bgg_kes('slike|' . mb_strtolower($q, 'UTF-8'), 30 * 86400, function () use ($q) {
    $ids = [];
    foreach (['&exact=1', ''] as $exact) {
      [$kod, $x] = bgg_xml('search?type=boardgame,boardgameexpansion' . $exact . '&query=' . rawurlencode($q));
      if ($kod !== 200 || !$x) return null; // greška: ne pamti se, pokušaće ponovo
      foreach ($x->item as $i) { $ids[(int)$i['id']] = (string)($i->name['value'] ?? ''); if (count($ids) >= 5) break; }
      if ($ids) break;
    }
    if (!$ids) return [];
    [$kod, $x] = bgg_xml('thing?id=' . implode(',', array_keys($ids)));
    if ($kod !== 200 || !$x) return null;
    $out = [];
    foreach ($x->item as $i) {
      $slika = (string)$i->image;
      if (!$slika) continue;
      $ime = '';
      foreach ($i->name as $n) if ((string)$n['type'] === 'primary') $ime = (string)$n['value'];
      $out[] = ['url' => $slika, 'naslov' => $ime . ((string)$i->yearpublished['value'] ? ' (' . $i->yearpublished['value'] . ')' : '')];
    }
    return $out;
  }) ?: [];
}
