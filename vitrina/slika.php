<?php
// Geek Srbija: fotografije oglasa preko sopstvenog domena (/slike/<putanja>.jpg), da ih Cloudflare čuva u kešu.
// Supabase šalje svaku fotografiju samo kad je Cloudflare nema, pa se besplatnih 5 GB prenosa mesečno gotovo ne troši.
// Imena fajlova su jedinstvena (vreme otpremanja u imenu), pa keš može dugo da traje.
define('GS_SEO', 1);
require __DIR__ . '/seo/lib.php';

$p = $_GET['p'] ?? '';
if (!preg_match('#^[0-9a-f-]{36}/(?:\d+|katalog|polica|avatar)/[A-Za-z0-9._-]{1,80}\.jpg$#', $p)) { http_response_code(404); header('Cache-Control: no-store'); exit; }
$c = curl_init(slika_izvor($p));
curl_setopt_array($c, [CURLOPT_RETURNTRANSFER => true, CURLOPT_TIMEOUT => 15, CURLOPT_CONNECTTIMEOUT => 4, CURLOPT_FOLLOWLOCATION => true]);
$telo = curl_exec($c);
$kod = curl_getinfo($c, CURLINFO_HTTP_CODE);
curl_close($c);
if ($kod !== 200 || $telo === false || strlen($telo) > 8e6) {
  http_response_code($kod === 404 || $kod === 400 ? 404 : 502);
  header('Cache-Control: no-store');
  exit;
}
header('Content-Type: image/jpeg');
header('Content-Length: ' . strlen($telo));
header('Cache-Control: public, max-age=2592000, s-maxage=31536000, immutable');
header('X-Content-Type-Options: nosniff');
echo $telo;
