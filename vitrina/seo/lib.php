<?php
// Geek Srbija: zajednički deo za serverski SEO (index.php i sitemap.php).
// Čita javne podatke iz Supabase-a preko anon ključa (isti kao u config.js, RLS važi i ovde).
if (!defined('GS_SEO')) { http_response_code(403); exit; }
date_default_timezone_set('Europe/Belgrade');

require __DIR__ . '/config.php';          // pravi ga scripts/objavi.sh: GS_SB_URL, GS_SB_KEY, GS_BAZA
$GS_PODACI = json_decode(file_get_contents(__DIR__ . '/podaci.json'), true);

function h($s) { return htmlspecialchars((string)$s, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8'); }

// Kratak keš odgovora baze (2 minuta), da strana ne čeka bazu na svaki zahtev
function sb($putanja, $ttl = 120) {
  $f = sys_get_temp_dir() . '/gs-seo-' . md5(GS_SB_URL . $putanja) . '.json';
  if (is_file($f) && time() - filemtime($f) < $ttl) {
    $d = json_decode(file_get_contents($f), true);
    if (is_array($d)) return $d;
  }
  $c = curl_init(GS_SB_URL . '/rest/v1/' . $putanja);
  curl_setopt_array($c, [
    CURLOPT_RETURNTRANSFER => true, CURLOPT_TIMEOUT => 4, CURLOPT_CONNECTTIMEOUT => 2,
    CURLOPT_HTTPHEADER => ['apikey: ' . GS_SB_KEY, 'Authorization: Bearer ' . GS_SB_KEY, 'Accept: application/json'],
  ]);
  $telo = curl_exec($c);
  $kod = curl_getinfo($c, CURLINFO_HTTP_CODE);
  curl_close($c);
  if ($kod !== 200 || $telo === false) return null;   // greška baze: strana radi i bez serverskog sadržaja
  $d = json_decode($telo, true);
  if (!is_array($d)) return null;
  @file_put_contents($f, $telo, LOCK_EX);
  return $d;
}

function slika($put) {
  return GS_SB_URL . '/storage/v1/object/public/oglasi/' . str_replace('%2F', '/', rawurlencode($put));
}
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
