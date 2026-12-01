<?php
// Geek Srbija: čitanje foruma preko sajta. Cloudflare čuva odgovore 30 sekundi, pa većina čitanja ne stiže do Supabase-a.
// ?pregled · ?kat=ID&strana=N · ?tema=ID&strana=N · ?trazi=tekst. Parametar sveze=… (posle sopstvene objave) zaobilazi keš.
define('GS_SEO', 1);
require __DIR__ . '/seo/lib.php';

header('Content-Type: application/json; charset=utf-8');
header('X-Content-Type-Options: nosniff');
const TEMA_STRANA = 25, ODGOVOR_STRANA = 40;
const AUTOR = 'autor:profiles!forum_threads_author_id_fkey(username),poslednji:profiles!forum_threads_last_author_id_fkey(username)';

function citaj($putanja) { $t = sb_dohvati($putanja); return $t === null ? null : json_decode($t, true); }
function posalji($v, $kod = 200) {
  http_response_code($kod);
  header($kod === 200 ? 'Cache-Control: public, max-age=10, s-maxage=30' : 'Cache-Control: no-store');
  echo json_encode($v, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
  exit;
}
$strana = max(1, min(500, (int)($_GET['strana'] ?? 1)));

if (isset($_GET['pregled'])) {
  $kat = citaj('rpc/forum_pregled');
  $nove = citaj('forum_threads?select=id,category,title,created_at,last_post_at,replies,locked,pinned,' . AUTOR . '&removed=is.false&order=last_post_at.desc&limit=12');
  if ($kat === null || $nove === null) posalji(['greska' => 'Baza ne odgovara'], 502);
  posalji(['kategorije' => $kat, 'teme' => $nove]);
}

if (isset($_GET['kat'])) {
  $k = (string)$_GET['kat'];
  if (!preg_match('/^[a-z]{2,20}$/', $k)) posalji(['greska' => 'Nepoznata kategorija'], 400);
  $teme = citaj('forum_threads?select=id,category,title,created_at,last_post_at,replies,locked,pinned,' . AUTOR . '&removed=is.false&category=eq.' . $k
    . '&order=pinned.desc,last_post_at.desc&limit=' . (TEMA_STRANA + 1) . '&offset=' . (($strana - 1) * TEMA_STRANA));
  if ($teme === null) posalji(['greska' => 'Baza ne odgovara'], 502);
  posalji(['teme' => array_slice($teme, 0, TEMA_STRANA), 'jos' => count($teme) > TEMA_STRANA]);
}

if (isset($_GET['tema'])) {
  $id = (int)$_GET['tema'];
  $t = citaj('forum_threads?select=id,category,title,created_at,last_post_at,replies,locked,pinned,author_id,' . AUTOR . '&removed=is.false&id=eq.' . $id);
  if ($t === null) posalji(['greska' => 'Baza ne odgovara'], 502);
  if (!$t) posalji(['greska' => 'Tema ne postoji ili je uklonjena'], 404);
  $odgovori = citaj('forum_posts?select=id,body,photos,quote_id,created_at,edited_at,likes,author_id,autor:profiles!forum_posts_author_id_fkey(username)&removed=is.false&thread_id=eq.' . $id
    . '&order=id.asc&limit=' . (ODGOVOR_STRANA + 1) . '&offset=' . (($strana - 1) * ODGOVOR_STRANA));
  if ($odgovori === null) posalji(['greska' => 'Baza ne odgovara'], 502);
  $jos = count($odgovori) > ODGOVOR_STRANA;
  $odgovori = array_slice($odgovori, 0, ODGOVOR_STRANA);
  // Citati sa drugih strana teme
  $imam = array_column($odgovori, 'id');
  $treba = array_values(array_diff(array_filter(array_unique(array_column($odgovori, 'quote_id'))), $imam));
  $citati = $treba ? (citaj('forum_posts?select=id,body,autor:profiles!forum_posts_author_id_fkey(username)&removed=is.false&id=in.(' . implode(',', array_map('intval', $treba)) . ')') ?: []) : [];
  posalji(['tema' => $t[0], 'odgovori' => $odgovori, 'citati' => $citati, 'jos' => $jos, 'strana' => $strana, 'po_strani' => ODGOVOR_STRANA]);
}

if (isset($_GET['trazi'])) {
  $q = trim(preg_replace('/[^\p{L}\p{N} \-]/u', ' ', (string)$_GET['trazi']));
  if (mb_strlen($q, 'UTF-8') < 2) posalji(['teme' => []]);
  $teme = citaj('forum_threads?select=id,category,title,created_at,last_post_at,replies,locked,pinned,' . AUTOR . '&removed=is.false&title=ilike.' . rawurlencode('*' . mb_substr($q, 0, 60, 'UTF-8') . '*') . '&order=last_post_at.desc&limit=30');
  if ($teme === null) posalji(['greska' => 'Baza ne odgovara'], 502);
  posalji(['teme' => $teme]);
}

posalji(['greska' => 'Nepoznat zahtev'], 400);
