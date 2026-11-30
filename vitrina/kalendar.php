<?php
// Geek Srbija: jedan događaj kao .ics (iPhone/Apple kalendar ga otvara direktno, ostali ga preuzimaju).
// ?d=ID ili ?d=ID~GGGG-MM-DD za jedan termin događaja koji se ponavlja (isto vreme, drugi dan).
define('GS_SEO', true);
require __DIR__ . '/seo/lib.php';

$d = $_GET['d'] ?? '';
if (!preg_match('/^([A-Za-z0-9_-]{1,64})(?:~(\d{4}-\d{2}-\d{2}))?$/', $d, $m)) { http_response_code(404); exit('Događaj nije pronađen'); }
$r = sb('events?select=id,title,city,venue,starts_at,ends_at,description,status&id=eq.' . rawurlencode($m[1]), 600);
$e = $r[0] ?? null;
if (!$e || ($e['status'] ?? 'odobren') !== 'odobren') { http_response_code(404); exit('Događaj nije pronađen'); }

$tz = new DateTimeZone('Europe/Belgrade');
$pocetak = (new DateTime($e['starts_at']))->setTimezone($tz);
$kraj = (new DateTime($e['ends_at']))->setTimezone($tz);
if (!empty($m[2])) {
  // termin ponavljajućeg događaja: isti sat i trajanje, izabrani dan
  $trajanje = $kraj->getTimestamp() - $pocetak->getTimestamp();
  $pocetak = new DateTime($m[2] . ' ' . $pocetak->format('H:i:s'), $tz);
  $kraj = (clone $pocetak)->modify('+' . $trajanje . ' seconds');
}
$utc = function (DateTime $t) { return (clone $t)->setTimezone(new DateTimeZone('UTC'))->format('Ymd\THis\Z'); };
// .ics: zarez, tačka-zarez i obrnuta kosa crta se zaštićuju, novi red je \n, redovi duži od 75 bajtova se lome
$zastiti = function ($s) { return str_replace(["\\", ";", ",", "\r\n", "\n"], ["\\\\", "\\;", "\\,", "\\n", "\\n"], (string)$s); };
$prelomi = function ($red) {
  $out = ''; while (strlen($red) > 74) { $n = 74; while ($n > 0 && (ord($red[$n]) & 0xC0) === 0x80) $n--; $out .= substr($red, 0, $n) . "\r\n "; $red = substr($red, $n); }
  return $out . $red;
};
$url = GS_BAZA . '/dogadjaj/' . rawurlencode($d);
$redovi = ['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//Geek Srbija//SR', 'CALSCALE:GREGORIAN', 'METHOD:PUBLISH', 'BEGIN:VEVENT',
  'UID:' . preg_replace('/[^A-Za-z0-9_~-]/', '', $d) . '@geeksrbija.in.rs', 'DTSTAMP:' . gmdate('Ymd\THis\Z'),
  'DTSTART:' . $utc($pocetak), 'DTEND:' . $utc($kraj), 'SUMMARY:' . $zastiti($e['title']),
  'LOCATION:' . $zastiti($e['venue'] . ', ' . $e['city']),
  'DESCRIPTION:' . $zastiti(trim($e['description'] . "\n\n" . $url)), 'URL:' . $url,
  'BEGIN:VALARM', 'TRIGGER:-PT2H', 'ACTION:DISPLAY', 'DESCRIPTION:' . $zastiti($e['title']), 'END:VALARM',
  'END:VEVENT', 'END:VCALENDAR'];
header('Content-Type: text/calendar; charset=utf-8');
header('Content-Disposition: ' . (isset($_GET['preuzmi']) ? 'attachment' : 'inline') . '; filename="geek-srbija-' . preg_replace('/[^A-Za-z0-9_-]/', '', $m[1]) . '.ics"');
header('Cache-Control: public, max-age=3600');
echo implode("\r\n", array_map($prelomi, $redovi)) . "\r\n";
