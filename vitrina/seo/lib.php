<?php
// Geek Srbija: zajednički deo za serverski SEO (index.php i sitemap.php).
// Čita javne podatke iz Supabase-a preko anon ključa (isti kao u config.js, RLS važi i ovde).
if (!defined('GS_SEO')) { http_response_code(403); exit; }
date_default_timezone_set('Europe/Belgrade');

require __DIR__ . '/config.php';          // pravi ga scripts/objavi.sh: GS_SB_URL, GS_SB_KEY, GS_BAZA
$GS_PODACI = json_decode(file_get_contents(__DIR__ . '/podaci.json'), true);

function h($s) { return htmlspecialchars((string)$s, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8'); }

// Keš odgovora baze. Posetilac uvek dobija stranu iz keša (do jednog dana starog), bez čekanja baze;
// keš svakog minuta osvežava osvezi-kes.php, koji poziva pg_cron iz Supabase-a.
// Prazan odgovor (npr. oglas još ne postoji) se ne služi zastareo, da novi oglas ne bi dobio 404.
function sb_dohvati($putanja) {
  $c = curl_init(GS_SB_URL . '/rest/v1/' . $putanja);
  curl_setopt_array($c, [
    CURLOPT_RETURNTRANSFER => true, CURLOPT_TIMEOUT => 4, CURLOPT_CONNECTTIMEOUT => 2, CURLOPT_ENCODING => '',
    CURLOPT_HTTPHEADER => ['apikey: ' . GS_SB_KEY, 'Authorization: Bearer ' . GS_SB_KEY, 'Accept: application/json'],
  ]);
  $telo = curl_exec($c);
  $kod = curl_getinfo($c, CURLINFO_HTTP_CODE);
  curl_close($c);
  if ($kod !== 200 || $telo === false || !is_array(json_decode($telo, true))) return null;
  return $telo;
}
function sb_fajl($putanja) { return sys_get_temp_dir() . '/gs-seo-' . md5(GS_SB_URL . $putanja); }
function sb_upisi($putanja, $telo) {
  $f = sb_fajl($putanja);
  @file_put_contents($f . '.json', $telo, LOCK_EX);
  if (!is_file($f . '.put')) @file_put_contents($f . '.put', $putanja);
}
function sb($putanja, $ttl = 120) {
  $f = sb_fajl($putanja);
  if (is_file($f . '.json')) {
    $staro = time() - filemtime($f . '.json');
    $d = json_decode(file_get_contents($f . '.json'), true);
    if (is_array($d) && ($staro < $ttl || ($staro < 86400 && $d))) {
      // Oznaka da se strana i dalje posećuje (osvežava se samo ono što se čita)
      if (is_file($f . '.put') && time() - filemtime($f . '.put') > 600) @touch($f . '.put');
      return $d;
    }
  }
  $telo = sb_dohvati($putanja);
  if ($telo === null) return null;   // greška baze: strana radi i bez serverskog sadržaja
  sb_upisi($putanja, $telo);
  return json_decode($telo, true);
}
function gs_posalji($telo) { echo $telo; }

// Fotografija oglasa: javna adresa ide preko sopstvenog domena i Cloudflare keša (slika.php), izvor je Supabase skladište
function slika($put) {
  return GS_BAZA . '/slike/' . str_replace('%2F', '/', rawurlencode($put));
}
function slika_izvor($put) {
  return GS_SB_URL . '/storage/v1/object/public/oglasi/' . str_replace('%2F', '/', rawurlencode($put));
}
// Adresa oglasa: /oglas/123-naziv-proizvoda (isto pravilo kao urlOglasa u app.js)
function slug_oglasa($naslov) {
  $s = mb_strtolower((string)$naslov, 'UTF-8');
  $s = strtr($s, ['đ' => 'dj', 'č' => 'c', 'ć' => 'c', 'š' => 's', 'ž' => 'z', 'á' => 'a', 'à' => 'a', 'â' => 'a', 'ä' => 'a', 'ã' => 'a', 'å' => 'a',
    'é' => 'e', 'è' => 'e', 'ê' => 'e', 'ë' => 'e', 'í' => 'i', 'ì' => 'i', 'î' => 'i', 'ï' => 'i', 'ó' => 'o', 'ò' => 'o', 'ô' => 'o', 'ö' => 'o', 'õ' => 'o',
    'ú' => 'u', 'ù' => 'u', 'û' => 'u', 'ü' => 'u', 'ñ' => 'n', 'ç' => 'c', 'ý' => 'y', 'ÿ' => 'y']);
  $s = trim(preg_replace('/[^a-z0-9]+/', '-', $s), '-');
  if (strlen($s) <= 60) return $s;
  $k = substr($s, 0, 60); $p = strrpos($k, '-');
  return rtrim($p > 30 ? substr($k, 0, $p) : $k, '-');
}
function url_oglasa($id, $naslov) { $s = slug_oglasa($naslov); return '/oglas/' . (int)$id . ($s !== '' ? '-' . $s : ''); }
function rsd($n) { return number_format((float)$n, 0, ',', '.') . ' RSD'; }
function kratko($t, $n = 155) {
  $t = trim(preg_replace('/\s+/u', ' ', (string)$t));
  if (mb_strlen($t, 'UTF-8') <= $n) return $t;
  $t = mb_substr($t, 0, $n - 1, 'UTF-8');
  $r = mb_strrpos($t, ' ', 0, 'UTF-8');
  return ($r > $n * 0.6 ? mb_substr($t, 0, $r, 'UTF-8') : $t) . '…';
}
function kategorija($id) {
  global $GS_PODACI;
  foreach ($GS_PODACI['kategorije'] as $k) if ($k['id'] === $id) return $k;
  return null;
}
function slug_grada($g) {
  $t = mb_strtolower($g, 'UTF-8');
  $t = strtr($t, ['đ' => 'dj', 'č' => 'c', 'ć' => 'c', 'ž' => 'z', 'š' => 's']);
  return trim(preg_replace('/[^a-z0-9]+/', '-', $t), '-');
}
