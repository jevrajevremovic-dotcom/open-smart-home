<?php
// Geek Srbija: fotografije u objavama foruma čuvaju se na hostingu (/forum-slike/<korisnik>/), ne u Supabase skladištu.
// POST slika=<fajl> → {url}. POST obrisi[]=<url> → briše svoje fotografije (moderator i tuđe).
// Prijava: zaglavlje Authorization: Bearer <Supabase pristupni token>; korisnika potvrđuje Supabase.
define('GS_SEO', 1);
require __DIR__ . '/seo/lib.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');
header('X-Content-Type-Options: nosniff');
function kraj($v, $kod = 200) { http_response_code($kod); echo json_encode($v, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES); exit; }
if ($_SERVER['REQUEST_METHOD'] !== 'POST') kraj(['greska' => 'Samo POST'], 405);

// Ko šalje: Supabase proverava token i vraća korisnika
function supabase($putanja, $token, $telo = null) {
  $c = curl_init(GS_SB_URL . $putanja);
  $o = [CURLOPT_RETURNTRANSFER => true, CURLOPT_TIMEOUT => 6, CURLOPT_CONNECTTIMEOUT => 3,
    CURLOPT_HTTPHEADER => ['apikey: ' . GS_SB_KEY, 'Authorization: Bearer ' . $token, 'Content-Type: application/json']];
  if ($telo !== null) { $o[CURLOPT_POST] = true; $o[CURLOPT_POSTFIELDS] = $telo; }
  curl_setopt_array($c, $o);
  $r = curl_exec($c); $kod = curl_getinfo($c, CURLINFO_HTTP_CODE); curl_close($c);
  return $kod === 200 ? json_decode($r, true) : null;
}
// Token stiže u polju forme (neki hostinzi brišu zaglavlje Authorization pre PHP-a)
$token = (string)($_POST['token'] ?? preg_replace('/^Bearer\s+/i', '', $_SERVER['HTTP_AUTHORIZATION'] ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? ''));
if (!preg_match('/^[A-Za-z0-9._-]{20,4000}$/', $token)) kraj(['greska' => 'Prijavi se'], 401);
$ja = supabase('/auth/v1/user', $token);
$uid = $ja['id'] ?? '';
if (!preg_match('/^[0-9a-f-]{36}$/', $uid)) kraj(['greska' => 'Prijavi se ponovo'], 401);

$koren = __DIR__ . '/forum-slike';

// Brisanje: svoje fotografije, ili tuđe ako je moderator
if (isset($_POST['obrisi'])) {
  $mod = null; $obrisano = 0;
  foreach ((array)$_POST['obrisi'] as $url) {
    if (!preg_match('#/forum-slike/([0-9a-f-]{36})/([0-9]{6}-[a-f0-9]{16}\.jpg)$#', (string)$url, $m)) continue;
    if ($m[1] !== $uid) { if ($mod === null) $mod = supabase('/rest/v1/rpc/je_moderator', $token, '{}') === true; if (!$mod) continue; }
    $f = "$koren/{$m[1]}/{$m[2]}";
    if (is_file($f) && @unlink($f)) $obrisano++;
  }
  kraj(['obrisano' => $obrisano]);
}

// Otpremanje
if (supabase('/rest/v1/rpc/je_blokiran', $token, json_encode(['p_user' => $uid])) === true) kraj(['greska' => 'Nalog je privremeno blokiran'], 403);
$f = $_FILES['slika'] ?? null;
if (!$f || $f['error'] !== UPLOAD_ERR_OK || $f['size'] > 4e6) kraj(['greska' => 'Fotografija nije stigla ili je veća od 4 MB'], 400);
$info = @getimagesize($f['tmp_name']);
if (!$info || !in_array($info[2], [IMAGETYPE_JPEG, IMAGETYPE_PNG, IMAGETYPE_WEBP], true)) kraj(['greska' => 'Dozvoljene su samo fotografije (JPG, PNG, WebP)'], 400);

$dir = "$koren/$uid";
if (!is_dir($dir) && !@mkdir($dir, 0755, true)) kraj(['greska' => 'Fotografija ne može da se sačuva'], 500);
$danas = 0;
foreach (glob("$dir/*.jpg") ?: [] as $x) if (filemtime($x) > time() - 86400) $danas++;
if ($danas >= 40) kraj(['greska' => 'Najviše 40 fotografija dnevno'], 429);

$ime = date('Ym') . '-' . bin2hex(random_bytes(8)) . '.jpg';
$cilj = "$dir/$ime";
// Slika se crta iznova (GD): ostaje samo slika, bez skrivenih podataka (lokacija, model telefona) i bez tuđeg sadržaja u fajlu
if (function_exists('imagecreatefromstring')) {
  $img = @imagecreatefromstring(file_get_contents($f['tmp_name']));
  if (!$img) kraj(['greska' => 'Fotografija je oštećena'], 400);
  $w = imagesx($img); $h = imagesy($img); $k = min(1, 1600 / max($w, $h));
  if ($k < 1) { $m = imagecreatetruecolor((int)round($w * $k), (int)round($h * $k)); imagecopyresampled($m, $img, 0, 0, 0, 0, imagesx($m), imagesy($m), $w, $h); imagedestroy($img); $img = $m; }
  $ok = imagejpeg($img, $cilj, 82); imagedestroy($img);
  if (!$ok) kraj(['greska' => 'Fotografija ne može da se sačuva'], 500);
} else {
  if ($info[2] !== IMAGETYPE_JPEG || !move_uploaded_file($f['tmp_name'], $cilj)) kraj(['greska' => 'Pošalji JPG fotografiju'], 400);
}
@chmod($cilj, 0644);
kraj(['url' => GS_BAZA . "/forum-slike/$uid/$ime"]);
