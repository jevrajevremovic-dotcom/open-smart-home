<?php
// Geek Srbija: spisak oglasa za besplatni prikaz u Google kartici „Kupovina“ (Google Merchant Center, RSS 2.0).
// Samo aktivni oglasi sa fiksnom cenom i fotografijom. Adresa za Merchant Center: https://www.geeksrbija.in.rs/feed-google.php
define('GS_SEO', 1);
require __DIR__ . '/seo/lib.php';

$oglasi = sb('listings?select=id,title,description,price,photos,condition,category,subcategory,city&status=eq.active&is_auction=is.false&order=created_at.desc&limit=5000', 600) ?: [];
// Google kategorije proizvoda (taksonomija Google Shopping-a)
$GKAT = ['drustvene' => 'Toys & Games > Games > Board Games', 'kartice' => 'Toys & Games > Games > Card Games', 'figure' => 'Toys & Games > Toys > Dolls, Playsets & Toy Figures > Action & Toy Figures',
  'stripovi' => 'Media > Books', 'videoigre' => 'Software > Video Game Software', 'muzika' => 'Media > Music & Sound Recordings', 'numizmatika' => 'Arts & Entertainment > Hobbies & Creative Arts > Collectibles > Collectible Coins & Currency',
  'lego' => 'Toys & Games > Toys > Building Toys > Interlocking Blocks', 'slicice' => 'Arts & Entertainment > Hobbies & Creative Arts > Collectibles > Collectible Trading Cards',
  'modeli' => 'Toys & Games > Toys > Vehicle Toys', 'minijature' => 'Toys & Games > Games > Tabletop Miniatures', 'igracke' => 'Toys & Games > Toys', 'film' => 'Media > DVDs & Videos',
  'odeca' => 'Apparel & Accessories > Clothing', 'tablice' => 'Arts & Entertainment > Hobbies & Creative Arts > Collectibles', 'knjige' => 'Media > Books'];
$x = function ($s) { return htmlspecialchars((string)$s, ENT_XML1 | ENT_QUOTES, 'UTF-8'); };

header('Content-Type: application/xml; charset=utf-8');
header('Cache-Control: public, max-age=1800');
echo '<?xml version="1.0" encoding="UTF-8"?>' . "\n" . '<rss version="2.0" xmlns:g="http://base.google.com/ns/1.0"><channel>' . "\n";
echo '<title>Geek Srbija – oglasi kolekcionara</title><link>' . GS_BAZA . '/</link><description>Kolekcionarski oglasi iz Srbije</description>' . "\n";
foreach ($oglasi as $o) {
  if (empty($o['photos'])) continue;
  $k = kategorija($o['category']);
  $slike = array_map('slika', array_slice($o['photos'], 0, 10));
  $opis = trim($o['description']) !== '' ? $o['description'] : $o['title'] . ' – ' . ($k['naziv'] ?? 'kolekcionarski predmet') . ', ' . $o['city'];
  echo '<item><g:id>' . (int)$o['id'] . '</g:id><g:title>' . $x(mb_substr($o['title'], 0, 150)) . '</g:title>'
    . '<g:description>' . $x(mb_substr($opis, 0, 4900)) . '</g:description>'
    . '<g:link>' . $x(GS_BAZA . url_oglasa($o['id'], $o['title'])) . '</g:link><g:image_link>' . $x($slike[0]) . '</g:image_link>';
  foreach (array_slice($slike, 1) as $d) echo '<g:additional_image_link>' . $x($d) . '</g:additional_image_link>';
  echo '<g:availability>in_stock</g:availability><g:price>' . (int)$o['price'] . '.00 RSD</g:price>'
    . '<g:condition>' . (in_array($o['condition'], ['Novo neotvoreno'], true) ? 'new' : 'used') . '</g:condition>'
    . '<g:identifier_exists>no</g:identifier_exists>'
    . (isset($GKAT[$o['category']]) ? '<g:google_product_category>' . $x($GKAT[$o['category']]) . '</g:google_product_category>' : '')
    . '<g:product_type>' . $x(($k['naziv'] ?? '') . ($o['subcategory'] ? ' > ' . $o['subcategory'] : '')) . '</g:product_type>'
    . "</item>\n";
}
echo '</channel></rss>';
