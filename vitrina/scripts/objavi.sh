#!/usr/bin/env bash
# Objavljuje sajt na hosting preko FTPS-a (npr. Superhosting, fascikla public_html).
# Šalje samo fajlove sajta. Baza, skripte, feedovi i README ostaju lokalno.
#
#   VITRINA_SUPABASE_URL=https://xxxx.supabase.co \
#   VITRINA_SUPABASE_ANON_KEY=eyJ... \
#   FTP_HOST=ftp.tvoj-domen.rs FTP_USER=... FTP_PASS=... FTP_DIR=public_html \
#   bash scripts/objavi.sh            # dodaj --proba da samo napravi fasciklu bez slanja
#
# config.js se pravi iz VITRINA_SUPABASE_*. U njega ide samo javni anon ključ, nikad service_role.
set -euo pipefail
cd "$(dirname "$0")/.."
PODESAVANJA="${VITRINA_ENV:-$HOME/.config/vitrina/produkcija.env}"
# shellcheck disable=SC1090
# Fajl se čita samo ako vrednosti nisu već zadate u komandnoj liniji
[ -z "${VITRINA_SUPABASE_URL:-}" ] && [ -f "$PODESAVANJA" ] && { set -a; . "$PODESAVANJA"; set +a; }

: "${VITRINA_SUPABASE_URL:?Postavi VITRINA_SUPABASE_URL}"
: "${VITRINA_SUPABASE_ANON_KEY:?Postavi VITRINA_SUPABASE_ANON_KEY}"
# Zaštita: u javni config.js sme samo anon ključ. Proverava se uloga upisana u JWT ključ.
uloga_kljuca() { local p; p="$(echo "$1" | cut -d. -f2 | tr '_-' '/+')"; while [ $(( ${#p} % 4 )) -ne 0 ]; do p="$p="; done; echo "$p" | base64 -d 2>/dev/null; }
case "$VITRINA_SUPABASE_ANON_KEY" in sb_secret_*) echo "To je tajni ključ, ne anon ključ. Prekidam." >&2; exit 1;; esac
if uloga_kljuca "$VITRINA_SUPABASE_ANON_KEY" | grep -q '"role" *: *"service_role"'; then echo "To je service_role ključ, ne anon ključ. Prekidam." >&2; exit 1; fi

IZLAZ="$(mktemp -d)/vitrina-sajt"
mkdir -p "$IZLAZ/seo" "$IZLAZ/vendor"
# Fotografije sa foruma (pravi ih forum-slika.php): u fascikli se ništa ne izvršava, samo se služe slike
mkdir -p "$IZLAZ/forum-slike"
cat > "$IZLAZ/forum-slike/.htaccess" <<'EOF2'
Options -Indexes -ExecCGI
RemoveHandler .php .phtml .php5 .php7 .phar .cgi .pl .py
RemoveType .php .phtml .php5 .php7 .phar
<FilesMatch "\.(php|phtml|php5|php7|phar|cgi|pl|py|sh|htaccess)$">
  Require all denied
</FilesMatch>
<FilesMatch "\.jpg$">
  Header set Cache-Control "public, max-age=31536000, immutable"
  Header set X-Content-Type-Options "nosniff"
</FilesMatch>
EOF2
cp vendor/*.js "$IZLAZ/vendor/"
cp seo/lib.php seo/bgg-lib.php "$IZLAZ/seo/"
mkdir -p "$IZLAZ/seo/fontovi" && cp seo/fontovi/*.ttf "$IZLAZ/seo/fontovi/"
mkdir -p "$IZLAZ/fonts"
cp fonts/*.woff2 "$IZLAZ/fonts/"
# Sve skripte iz korena (config.js se posle pravi iznova, ostale spaja spoji-skripte.mjs)
cp index.php sitemap.php osvezi-kes.php og-slika.php kalendar.php feed-google.php slika.php slika-predmeta.php bgg.php forum-api.php forum-slika.php index.html logo.svg logo-tamna.png logo-svetla.png favicon.svg favicon.ico favicon-96.png og.png apple-touch-icon.png styles.css strip.css vodici.json manifest.webmanifest icon-192.png icon-512.png icon-maskable-512.png badge-96.png *.js "$IZLAZ/"
node scripts/napravi-sitemap.mjs "$IZLAZ" "www.${DOMEN:-geeksrbija.in.rs}"

# Serverski SEO (index.php, sitemap.php) čita javne podatke istim anon ključem
# BGG token (boardgamegeek.com/applications) nije obavezan; bez njega je uvoz sa BGG-a isključen
case "${BGG_TOKEN:-}" in *\'*|*\\*) echo "BGG_TOKEN sadrži nedozvoljen znak" >&2; exit 1;; esac
cat > "$IZLAZ/seo/config.php" <<EOF
<?php
if (!defined('GS_SEO')) { http_response_code(403); exit; }
const GS_SB_URL = '${VITRINA_SUPABASE_URL}';
const GS_SB_KEY = '${VITRINA_SUPABASE_ANON_KEY}';
const GS_BAZA = 'https://www.${DOMEN:-geeksrbija.in.rs}';
const GS_CRON = '${CRON_SECRET:-}';
const GS_BGG = '${BGG_TOKEN:-}';
EOF

cat > "$IZLAZ/config.js" <<EOF
// Napravljeno skriptom scripts/objavi.sh $(date -u +%Y-%m-%dT%H:%MZ)
window.VITRINA_SUPABASE = { url: "${VITRINA_SUPABASE_URL}", anonKey: "${VITRINA_SUPABASE_ANON_KEY}", vapidPublicKey: "${VAPID_PUBLIC:-}", turnstileSiteKey: "${TURNSTILE_SITE_KEY:-}" };
EOF

# Verzija u ?v= se menja pri svakoj objavi, da pregledači ne drže stare fajlove
VERZIJA="$(date +%Y%m%d%H%M%S)"
sed -i -E "s/\?v=[0-9]+/?v=${VERZIJA}/g" "$IZLAZ/index.html"
# Pregledač se odmah povezuje sa bazom, dok još učitava skripte (štedi jedan krug na mobilnoj mreži)
sed -i "0,/  <link rel=\"preload\" href=\"\/fonts\//s##  <link rel=\"preconnect\" href=\"${VITRINA_SUPABASE_URL}\" crossorigin>\n&#" "$IZLAZ/index.html"
grep -q "rel=\"preconnect\" href=\"${VITRINA_SUPABASE_URL}\"" "$IZLAZ/index.html" || { echo "Nije ubačen preconnect" >&2; exit 1; }
# Sve skripte u jedan fajl (jedan zahtev umesto petnaestak)
node scripts/spoji-skripte.mjs "$IZLAZ"
# Service worker dobija istu verziju, pa telefoni posle objave preuzmu nove fajlove
sed -i -E "s/^const VERZIJA = \"[^\"]*\";/const VERZIJA = \"${VERZIJA}\";/" "$IZLAZ/sw.js"

# Apache (.htaccess): obavezan HTTPS, keširanje i bezbednosna zaglavlja
cat > "$IZLAZ/.htaccess" <<'EOF'
RewriteEngine On
# Iza Cloudflare-a server ne vidi HTTPS direktno; preusmerava se samo kad Cloudflare javi da je zahtev bio http
RewriteCond %{HTTP:X-Forwarded-Proto} =http
RewriteRule ^ https://%{HTTP_HOST}%{REQUEST_URI} [L,R=301]
# Jedna adresa sajta za Google: bez www → www
RewriteCond %{HTTP_HOST} ^geeksrbija\.in\.rs$ [NC]
RewriteRule ^ https://www.geeksrbija.in.rs%{REQUEST_URI} [L,R=301]

<IfModule mod_headers.c>
  Header always set Strict-Transport-Security "max-age=31536000"
  Header always set X-Content-Type-Options "nosniff"
  Header always set Referrer-Policy "strict-origin-when-cross-origin"
  Header always set X-Frame-Options "DENY"
  Header always set Permissions-Policy "camera=(), microphone=(), geolocation=()"
  # CSP samo za Geek Srbiju (ne za druge sajtove u podfasciklama)
  <If "%{REQUEST_URI} !~ m#^/(andrijana-portfolio|portfolio(/|$))#">
    Header always set Content-Security-Policy "__CSP__"
  </If>
  <FilesMatch "\.(js|css|woff2)$">
    Header set Cache-Control "public, max-age=31536000, immutable"
  </FilesMatch>
  <FilesMatch "^(index\.html|config\.js|sw\.js|manifest\.webmanifest)$">
    Header set Cache-Control "no-cache"
  </FilesMatch>
</IfModule>

AddType application/manifest+json .webmanifest
Options -Indexes
DirectoryIndex index.php index.html

# Pomoćni PHP fajlovi nisu za javnost; mapa sajta se pravi iz baze
RewriteRule ^seo/ - [F,L]
RewriteRule ^sitemap\.xml$ /sitemap.php [L]
# Fotografije oglasa preko sopstvenog domena (Cloudflare ih čuva u kešu, štedi prenos sa Supabase-a)
RewriteRule ^slike/(.+)$ /slika.php?p=$1 [L,B]

# Prave adrese (/oglas/5): sve što nije postojeći fajl ili fascikla vodi na index.php
# (serverski naslov, opis i sadržaj za Google), a ruter u pregledaču crta stranu
RewriteCond %{REQUEST_FILENAME} !-f
RewriteCond %{REQUEST_FILENAME} !-d
RewriteRule ^ /index.php [L]
EOF

# Content-Security-Policy: skripte samo sa sajta (i supabase-js je na sajtu, u vendor/), Cloudflare Turnstile i analitika;
# jedina skripta u strani (tema pre crtanja) je dozvoljena preko svog SHA-256 otiska
TEMA_HASH="$(python3 -c 'import re,sys,hashlib,base64; s=open(sys.argv[1],encoding="utf-8").read(); m=re.search(r"<script>(.*?)</script>", s, re.S); print(base64.b64encode(hashlib.sha256(m.group(1).encode()).digest()).decode())' "$IZLAZ/index.html")"
SB_HOST="${VITRINA_SUPABASE_URL#https://}"
CSP="default-src 'self'; script-src 'self' 'sha256-${TEMA_HASH}' https://challenges.cloudflare.com https://static.cloudflareinsights.com; style-src 'self' 'unsafe-inline'; font-src 'self'; img-src 'self' data: blob: https:; connect-src 'self' ${VITRINA_SUPABASE_URL} wss://${SB_HOST} https://challenges.cloudflare.com https://cloudflareinsights.com; frame-src https://www.google.com https://challenges.cloudflare.com; worker-src 'self'; manifest-src 'self'; object-src 'none'; base-uri 'self'; form-action 'self'; frame-ancestors 'none'; upgrade-insecure-requests"
sed -i "s#__CSP__#${CSP}#" "$IZLAZ/.htaccess"

echo "Pripremljeno u $IZLAZ:"; ls -A "$IZLAZ"
[ "${1:-}" = "--proba" ] && exit 0

: "${FTP_HOST:?Postavi FTP_HOST}"; : "${FTP_USER:?Postavi FTP_USER}"; : "${FTP_PASS:?Postavi FTP_PASS}"
if [ -n "${DODATNO:-}" ]; then cp -r "$DODATNO"/. "$IZLAZ"/; fi
CILJ="ftp://${FTP_HOST}/${FTP_DIR:+$FTP_DIR/}"
N="$(mktemp)"; chmod 600 "$N"; trap 'rm -f "$N"' EXIT
printf 'machine %s login %s password %s\n' "$FTP_HOST" "$FTP_USER" "$FTP_PASS" > "$N"
( cd "$IZLAZ" && find . -type f | sed 's#^\./##' ) | while read -r rel; do
  curl -sS --ssl-reqd --ftp-create-dirs --netrc-file "$N" -T "$IZLAZ/$rel" "${CILJ}${rel}" || { echo "GREŠKA: $rel" >&2; exit 1; }
done
echo "Poslato: $(cd "$IZLAZ" && find . -type f | wc -l) fajlova."
echo "Gotovo. Otvori https://${DOMEN:-$FTP_HOST} i proveri."
