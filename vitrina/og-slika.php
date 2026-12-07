<?php
// Geek Srbija: slika za deljenje jednog oglasa (Facebook, Viber, WhatsApp…), 1200×630 JPEG.
// Prva fotografija oglasa nakrivljena u belom okviru, naslov, grad i stanje, žuta nalepnica sa cenom i logo.
// Gotova slika se čuva na disku; nova se pravi samo kad se promene naslov, cena, fotografija ili status.
define('GS_SEO', true);
require __DIR__ . '/seo/lib.php';

function gs_nazad() { header('Location: ' . GS_BAZA . '/og.png', true, 302); exit; }
$id = $_GET['id'] ?? '';
if (!ctype_digit($id) || !function_exists('imagecreatetruecolor')) gs_nazad();

$r = sb('listings?select=id,title,price,final_price,old_price,photos,status,condition,city,category,is_auction,trade&id=eq.' . $id, 600);
$o = $r[0] ?? null;
if (!$o) gs_nazad();
$cena = $o['final_price'] ?: $o['price'];
if ($o['is_auction'] && !$o['final_price']) {
  $b = sb('bids?select=amount&listing_id=eq.' . $id . '&order=amount.desc&limit=1', 300);
  if (!empty($b[0]['amount'])) $cena = $b[0]['amount'];
}
$foto = $o['photos'][0] ?? null;
$kljuc = md5(json_encode([$o['title'], $cena, $o['old_price'], $foto, $o['status'], $o['city'], $o['condition'], $o['trade'], 5]));
$kes = sys_get_temp_dir() . '/gs-og-' . $id . '-' . $kljuc . '.jpg';
header('Content-Type: image/jpeg');
header('Cache-Control: public, max-age=86400, s-maxage=86400');
if (is_file($kes)) { readfile($kes); exit; }

$W = 1200; $H = 630;
$NASLOV = __DIR__ . '/seo/fontovi/naslov.ttf';
$TEKST = __DIR__ . '/seo/fontovi/tekst.ttf';
$im = imagecreatetruecolor($W, $H);
imagealphablending($im, true);
$boja = function ($hex, $alfa = 0) use ($im) {
  $hex = ltrim($hex, '#');
  return imagecolorallocatealpha($im, hexdec(substr($hex, 0, 2)), hexdec(substr($hex, 2, 2)), hexdec(substr($hex, 4, 2)), $alfa);
};
$CRNA = $boja('0F0F0F'); $BELA = $boja('FFFFFF'); $NAR = $boja('FD4B22'); $ZUTA = $boja('FFE14D'); $SIVA = $boja('BDBDBD'); $CIJAN = $boja('6FE0E9');
imagefilledrectangle($im, 0, 0, $W, $H, $CRNA);

// štamparske tačke koje blede u donjem levom uglu
for ($y = 330; $y < $H; $y += 16) for ($x = 0; $x < 520; $x += 16) {
  $d = hypot($x, $H - $y); if ($d > 470) continue;
  $rr = 6 * (1 - $d / 470); if ($rr < 1) continue;
  imagefilledellipse($im, $x, $y, (int)($rr * 2), (int)($rr * 2), $boja('FD4B22', 80));
}

// mnogougao zarotiran oko tačke (ugao u stepenima, pozitivan = suprotno od kazaljke, kao u GD tekstu)
function rotiraj($tacke, $cx, $cy, $ugao) {
  $a = deg2rad(-$ugao); $iz = [];
  for ($i = 0; $i < count($tacke); $i += 2) {
    $x = $tacke[$i] - $cx; $y = $tacke[$i + 1] - $cy;
    $iz[] = (int)round($cx + $x * cos($a) - $y * sin($a)); $iz[] = (int)round($cy + $x * sin($a) + $y * cos($a));
  }
  return $iz;
}
function mnogougao($im, $tacke, $b) { if (PHP_VERSION_ID >= 80000) imagefilledpolygon($im, $tacke, $b); else imagefilledpolygon($im, $tacke, count($tacke) / 2, $b); }

// fotografija u belom okviru, nakrivljena
$kw = 340; $kh = 450; $ram = 14;
$karta = imagecreatetruecolor($kw + 2 * $ram, $kh + 2 * $ram);
imagefilledrectangle($karta, 0, 0, $kw + 2 * $ram, $kh + 2 * $ram, imagecolorallocate($karta, 255, 255, 255));
$slika = null;
if ($foto) {
  $c = curl_init(slika_izvor($foto));
  curl_setopt_array($c, [CURLOPT_RETURNTRANSFER => true, CURLOPT_TIMEOUT => 6, CURLOPT_CONNECTTIMEOUT => 3, CURLOPT_FOLLOWLOCATION => true]);
  $bajt = curl_exec($c); curl_close($c);
  if ($bajt && strlen($bajt) < 8e6) $slika = @imagecreatefromstring($bajt);
}
if ($slika) {
  $sw = imagesx($slika); $sh = imagesy($slika); $odnos = $kw / $kh;
  if ($sw / $sh > $odnos) { $cw = (int)($sh * $odnos); $ch = $sh; $cx = (int)(($sw - $cw) / 2); $cy = 0; }
  else { $cw = $sw; $ch = (int)($sw / $odnos); $cx = 0; $cy = (int)(($sh - $ch) / 3); }
  imagecopyresampled($karta, $slika, $ram, $ram, $cx, $cy, $kw, $kh, $cw, $ch);
  imagedestroy($slika);
} else {
  $k = kategorija($o['category']);
  $hex = ltrim($k['boja'] ?? '#FD4B22', '#');
  imagefilledrectangle($karta, $ram, $ram, $kw + $ram - 1, $kh + $ram - 1, imagecolorallocate($karta, hexdec(substr($hex, 0, 2)), hexdec(substr($hex, 2, 2)), hexdec(substr($hex, 4, 2))));
  $kn = mb_strtoupper($k['naziv'] ?? '', 'UTF-8');
  imagettftext($karta, 34, 0, $ram + 22, $kh + $ram - 30, imagecolorallocate($karta, 255, 255, 255), $NASLOV, wordwrap($kn, 14, "\n"));
}
$prazno = imagecolorallocatealpha($karta, 0, 0, 0, 127);
$okrenuta = imagerotate($karta, 4, $prazno);
imagedestroy($karta);
imagesavealpha($okrenuta, true);
// senka
$sx = 70; $sy = (int)(($H - imagesy($okrenuta)) / 2) - 6;
mnogougao($im, rotiraj([$sx + 40, $sy + 34, $sx + 40 + $kw + 2 * $ram, $sy + 34, $sx + 40 + $kw + 2 * $ram, $sy + 34 + $kh + 2 * $ram, $sx + 40, $sy + 34 + $kh + 2 * $ram], $sx + 240, $sy + 280, 4), $boja('000000', 60));
imagecopy($im, $okrenuta, $sx, $sy, 0, 0, imagesx($okrenuta), imagesy($okrenuta));
$sredinaKarte = $sx + imagesx($okrenuta) / 2;
imagedestroy($okrenuta);
// selotejp
mnogougao($im, rotiraj([$sredinaKarte - 60, $sy + 4, $sredinaKarte + 60, $sy + 4, $sredinaKarte + 60, $sy + 38, $sredinaKarte - 60, $sy + 38], $sredinaKarte, $sy + 21, 6), $boja('EBEBE1', 35));

// logo gore desno
$lx = 950; $ly = 44;
// znak sajta (zmaj u slovu G), bela verzija za tamnu pozadinu
$znak = @imagecreatefrompng(__DIR__ . '/logo-tamna.png');
if ($znak) { $zv = 62; $zs = (int)round(imagesx($znak) * $zv / imagesy($znak)); imagealphablending($im, true); imagecopyresampled($im, $znak, $lx + 46 - $zs, $ly - 12, 0, 0, $zs, $zv, imagesx($znak), imagesy($znak)); imagedestroy($znak); }
imagettftext($im, 24, 0, $lx + 60, $ly + 36, $BELA, $NASLOV, 'GEEK SRBIJA');

// naslov: do tri reda, font se smanjuje dok ne stane
$naslov = mb_strtoupper(trim($o['title']), 'UTF-8');
$tx = 500; $maxW = 640;
for ($vel = 66; $vel >= 34; $vel -= 4) {
  $reci = preg_split('/\s+/u', $naslov); $redovi = []; $red = '';
  foreach ($reci as $rec) {
    $probni = $red === '' ? $rec : "$red $rec";
    $bb = imagettfbbox($vel, 0, $NASLOV, $probni);
    if ($bb[2] - $bb[0] > $maxW && $red !== '') { $redovi[] = $red; $red = $rec; } else $red = $probni;
  }
  $redovi[] = $red;
  if (count($redovi) <= 3) break;
}
if (count($redovi) > 3) { $redovi = array_slice($redovi, 0, 3); $redovi[2] = rtrim(mb_substr($redovi[2], 0, max(1, mb_strlen($redovi[2], 'UTF-8') - 2), 'UTF-8')) . '…'; }
$visinaReda = (int)($vel * 1.18);
$ty = 150 + $vel;
foreach ($redovi as $i => $red) imagettftext($im, $vel, 0, $tx, $ty + $i * $visinaReda, $BELA, $NASLOV, $red);
$posle = $ty + (count($redovi) - 1) * $visinaReda;

// grad · stanje · razmena/licitacija
$delovi = array_filter([$o['city'], $o['condition'], $o['is_auction'] ? 'licitacija' : null, $o['trade'] ? 'ili razmena' : null]);
imagettftext($im, 19, 0, $tx + 2, $posle + 52, $SIVA, $TEKST, implode('  ·  ', $delovi));

// nalepnica sa cenom (strelica nalevo), ili pečat „PRODATO“
$prodato = $o['status'] !== 'active';
$tekstCene = rsd($cena);
$bb = imagettfbbox(44, 0, $NASLOV, $tekstCene);
$nw = $bb[2] - $bb[0] + 70; $nh = 84; $nx = 1130 - $nw; $ny = 470;
$ncx = $nx + $nw / 2; $ncy = $ny + $nh / 2; $ugao = 4;
mnogougao($im, rotiraj([$nx + 26 + 6, $ny + 6, $nx + $nw + 6, $ny + 6, $nx + $nw + 6, $ny + $nh + 6, $nx + 26 + 6, $ny + $nh + 6, $nx + 6, $ny + $nh / 2 + 6], $ncx, $ncy, $ugao), $CRNA);
mnogougao($im, rotiraj([$nx + 26, $ny, $nx + $nw, $ny, $nx + $nw, $ny + $nh, $nx + 26, $ny + $nh, $nx, $ny + $nh / 2], $ncx, $ncy, $ugao), $o['is_auction'] ? $CIJAN : $ZUTA);
$rupa = rotiraj([$nx + 22, $ny + $nh / 2], $ncx, $ncy, $ugao);
imagefilledellipse($im, $rupa[0], $rupa[1], 12, 12, $CRNA);
$t = rotiraj([$nx + 46, $ny + $nh / 2 + 22], $ncx, $ncy, $ugao);
imagettftext($im, 44, $ugao, $t[0], $t[1], $CRNA, $NASLOV, $tekstCene);
if ($o['old_price'] && !$o['is_auction'] && !$prodato) {
  $st = rsd($o['old_price']);
  $s = rotiraj([$nx + 40, $ny - 12], $ncx, $ncy, $ugao);
  imagettftext($im, 22, $ugao, $s[0], $s[1], $SIVA, $NASLOV, $st);
  $sb = imagettfbbox(22, $ugao, $NASLOV, $st);
  imagesetthickness($im, 3); imageline($im, $s[0], $s[1] - 9, $s[0] + ($sb[2] - $sb[0]), $s[1] - 9 - 3, $SIVA); imagesetthickness($im, 1);
}
if ($prodato) {
  $pc = $boja('FF3B30');
  imagettftext($im, 64, 12, 640, 470, $pc, $NASLOV, 'PRODATO');
}

// narandžasta traka na dnu
imagefilledrectangle($im, 0, $H - 36, $W, $H, $NAR);
imagettftext($im, 17, 0, 500, $H - 11, $CRNA, $NASLOV, 'WWW.GEEKSRBIJA.IN.RS  ·  PIJACA ZA KOLEKCIONARE');

foreach (glob(sys_get_temp_dir() . '/gs-og-' . $id . '-*.jpg') ?: [] as $star) @unlink($star);
imagejpeg($im, $kes, 86);
imagedestroy($im);
readfile($kes);
