<?php
// Geek Srbija: mapa sajta za pretraživače, uvek sveža (oglasi, događaji, prodavci, katalog, serijali, gradovi).
define('GS_SEO', 1);
require __DIR__ . '/seo/lib.php';

$adrese = [];
$dodaj = function ($put, $izmena = null) use (&$adrese) { $adrese[] = [GS_BAZA . $put, $izmena]; };

foreach (['/', '/oglasi', '/oglasi?tip=licitacija', '/katalog', '/gradovi', '/serijali', '/dogadjaji', '/trazim',
          '/vodic-stanja', '/proveren-prodavac', '/bedzevi', '/bezbedna-kupovina', '/o-sajtu', '/uslovi', '/privatnost'] as $p) $dodaj($p);
foreach ($GS_PODACI['kategorije'] as $k) {
  $dodaj('/oglasi?kat=' . rawurlencode($k['id']));
  foreach ($k['vrste'] ?? [] as $v) if ($v['id'] !== 'ostalo') $dodaj('/oglasi?kat=' . rawurlencode($k['id']) . '&pod=' . rawurlencode($v['id']));
}

$oglasi = sb('listings?select=id,title,city,seller_id,created_at,category,publisher&status=eq.active&order=created_at.desc&limit=10000', 600) ?: [];
$gradovi = []; $prodavci = []; $izdavaci = [];
foreach ($oglasi as $o) {
  $dodaj(url_oglasa($o['id'], $o['title']), substr($o['created_at'], 0, 10));
  $gradovi[$o['city']] = true; $prodavci[$o['seller_id']] = true;
  if (!empty($o['publisher']) && $o['publisher'] !== 'ostalo') $izdavaci[$o['category'] . '|' . $o['publisher']] = true;
}
foreach (array_keys($izdavaci) as $ki) { [$kk, $ii] = explode('|', $ki, 2); $dodaj('/oglasi?kat=' . rawurlencode($kk) . '&izd=' . rawurlencode($ii)); }
foreach (array_keys($gradovi) as $g) if (isset($GS_PODACI['gradovi'][slug_grada($g)])) $dodaj('/grad/' . slug_grada($g));
if ($prodavci) {
  foreach (sb('profiles?select=id,username', 600) ?: [] as $p) if (isset($prodavci[$p['id']])) $dodaj('/prodavac/' . rawurlencode($p['username']));
}
foreach (sb('events?select=id,created_at&status=eq.odobren&ends_at=gte.' . rawurlencode(gmdate('Y-m-d\TH:i:s\Z')), 600) ?: [] as $e) $dodaj('/dogadjaj/' . rawurlencode($e['id']));
foreach (sb('catalog_items?select=id&status=eq.odobren&limit=10000', 600) ?: [] as $x) $dodaj('/katalog/' . rawurlencode($x['id']));
foreach (sb('series?select=id&status=eq.odobren', 600) ?: [] as $x) $dodaj('/serijali/' . rawurlencode($x['id']));
$dodaj('/forum');
$dodaj('/vodic');
foreach (json_decode(@file_get_contents(__DIR__ . '/vodici.json') ?: '[]', true) ?: [] as $v) $dodaj('/vodic/' . rawurlencode($v['slug']));
$forum_kat = [];
foreach (sb('forum_threads?select=id,category,last_post_at&removed=is.false&order=last_post_at.desc&limit=5000', 600) ?: [] as $t) {
  $dodaj('/forum/tema/' . (int)$t['id'], substr($t['last_post_at'], 0, 10));
  $forum_kat[$t['category']] = true;
}
foreach (array_keys($forum_kat) as $k) $dodaj('/forum/k/' . rawurlencode($k));

header('Content-Type: application/xml; charset=utf-8');
header('Cache-Control: public, max-age=600');
$x = '<?xml version="1.0" encoding="UTF-8"?>' . "\n" . '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">' . "\n";
foreach ($adrese as [$u, $m]) $x .= '  <url><loc>' . htmlspecialchars($u, ENT_XML1) . '</loc>' . ($m ? "<lastmod>$m</lastmod>" : '') . "</url>\n";
gs_posalji($x . "</urlset>\n");
