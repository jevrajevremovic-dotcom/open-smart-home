<?php
// Geek Srbija: uvoz kolekcije sa BoardGameGeek-a po korisničkom imenu.
// ?status → da li je uvoz uključen (postoji token); ?korisnik=IME → igre koje korisnik ima (ili „ceka“: BGG priprema spisak, pitaj ponovo za par sekundi).
define('GS_SEO', 1);
require __DIR__ . '/seo/lib.php';
require __DIR__ . '/seo/bgg-lib.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');
header('X-Content-Type-Options: nosniff');
function izlaz($v, $kod = 200) { http_response_code($kod); echo json_encode($v, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES); }

if (isset($_GET['status'])) { izlaz(['aktivno' => bgg_aktivan()]); exit; }
if (!bgg_aktivan()) { izlaz(['status' => 'iskljuceno', 'poruka' => 'Uvoz sa BGG-a još nije uključen.'], 503); exit; }

$ime = trim((string)($_GET['korisnik'] ?? ''));
if (!preg_match('/^[A-Za-z0-9_ .-]{2,40}$/', $ime)) { izlaz(['status' => 'greska', 'poruka' => 'Upiši korisničko ime sa BGG-a.'], 400); exit; }
$r = bgg_kolekcija($ime);
izlaz($r, ['ok' => 200, 'ceka' => 202, 'nema' => 404][$r['status']] ?? 502);
