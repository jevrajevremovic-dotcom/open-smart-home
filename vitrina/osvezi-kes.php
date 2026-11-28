<?php
// Osvežava keš serverskog SEO-a (seo/lib.php). Poziva ga pg_cron iz Supabase-a svakog minuta,
// sa tajnom u zaglavlju X-Cron-Tajna. Osvežava podatke starije od 50 sekundi i briše one
// koje niko nije čitao duže od jednog dana.
define('GS_SEO', 1);
require __DIR__ . '/seo/lib.php';
header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');
if (!defined('GS_CRON') || GS_CRON === '' || !hash_equals(GS_CRON, (string)($_SERVER['HTTP_X_CRON_TAJNA'] ?? ''))) { http_response_code(403); exit("zabranjeno\n"); }
@set_time_limit(50);
$pocetak = microtime(true); $osvezeno = 0; $obrisano = 0;
foreach (glob(sys_get_temp_dir() . '/gs-seo-*.put') ?: [] as $put) {
  $f = substr($put, 0, -4);
  if (time() - filemtime($put) > 86400) { @unlink($put); @unlink($f . '.json'); $obrisano++; continue; }
  if (is_file($f . '.json') && time() - filemtime($f . '.json') < 50) continue;
  if (microtime(true) - $pocetak > 40) break;
  $putanja = file_get_contents($put);
  $telo = sb_dohvati($putanja);
  if ($telo !== null) { @file_put_contents($f . '.json', $telo, LOCK_EX); $osvezeno++; }
}
echo "osveženo $osvezeno, obrisano $obrisano\n";
