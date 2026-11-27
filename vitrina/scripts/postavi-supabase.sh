#!/usr/bin/env bash
# Postavlja hostovani Supabase projekat: migracije (bez demo podataka), funkciju za e-mail i njene tajne.
# Skripta menja produkcijski projekat bez dodatnog pitanja (--yes); pokreći je svesno.
# Pre toga: napravi projekat na supabase.com, popuni ~/.config/vitrina/produkcija.env i prijavi se: npx supabase@3.1.0 login
set -euo pipefail
cd "$(dirname "$0")/.."
PODESAVANJA="${VITRINA_ENV:-$HOME/.config/vitrina/produkcija.env}"
set -a; . "$PODESAVANJA"; set +a
SB="${SB:-npx -y supabase@3.1.0}"

for v in SUPABASE_PROJECT_REF SUPABASE_DB_PASSWORD CRON_SECRET; do
  [ -n "${!v:-}" ] || { echo "U $PODESAVANJA nije popunjeno: $v" >&2; exit 1; }
done
# E-mail tajne se postavljaju tek kada su domen i SMTP popunjeni (skripta može ponovo da se pokrene)
IMA_EMAIL=1
for v in DOMEN SMTP_HOST SMTP_USER SMTP_PASS SMTP_FROM; do [ -n "${!v:-}" ] || IMA_EMAIL=0; done

echo "1/4 Povezujem projekat $SUPABASE_PROJECT_REF…"
$SB link --project-ref "$SUPABASE_PROJECT_REF"   # lozinku CLI čita iz SUPABASE_DB_PASSWORD

echo "2/4 Šaljem migracije (šema, pravila, cron)…"
$SB db push --remote --yes

echo "3/4 Objavljujem funkciju za e-mail…"
$SB functions deploy posalji-obavestenja --project-ref "$SUPABASE_PROJECT_REF" --yes

if [ "$IMA_EMAIL" = 0 ]; then
  echo "4/4 Preskačem e-mail tajne: domen ili SMTP još nisu popunjeni. Popuni ih i pokreni skriptu ponovo."
  exit 0
fi
echo "4/4 Postavljam tajne funkcije…"
TMP="$(mktemp)"; trap 'rm -f "$TMP"' EXIT; chmod 600 "$TMP"
{
  printf 'SMTP_HOST=%s\nSMTP_PORT=%s\nSMTP_SECURE=%s\nSMTP_USER=%s\nSMTP_PASS=%s\n' "$SMTP_HOST" "${SMTP_PORT:-465}" "${SMTP_SECURE:-true}" "$SMTP_USER" "$SMTP_PASS"
  printf 'SMTP_FROM="%s"\nSITE_URL=https://%s\nCRON_SECRET=%s\n' "$SMTP_FROM" "$DOMEN" "$CRON_SECRET"
} > "$TMP"
$SB secrets set --env-file "$TMP" --project-ref "$SUPABASE_PROJECT_REF" --yes

echo "    i adresu funkcije i tajni ključ u Vault (za cron)…"
cat > "$TMP" <<SQL
do \$\$ begin
  perform vault.update_secret(id, 'https://${SUPABASE_PROJECT_REF}.supabase.co/functions/v1') from vault.secrets where name = 'vitrina_funkcije_url';
  if not found then perform vault.create_secret('https://${SUPABASE_PROJECT_REF}.supabase.co/functions/v1', 'vitrina_funkcije_url'); end if;
  perform vault.update_secret(id, '${CRON_SECRET}') from vault.secrets where name = 'vitrina_cron_tajna';
  if not found then perform vault.create_secret('${CRON_SECRET}', 'vitrina_cron_tajna'); end if;
end \$\$;
SQL
$SB db query --remote --yes -f "$TMP" > /dev/null

cat <<UPUTSTVO

Gotovo sa terminalom. Još dve stvari u Supabase panelu (supabase.com → projekat):

B) Authentication → URL Configuration:
   Site URL: https://${DOMEN}
   Redirect URLs: https://${DOMEN}, https://www.${DOMEN}

C) Authentication → Emails → SMTP Settings → Enable custom SMTP:
   Host ${SMTP_HOST}, port ${SMTP_PORT:-465}, korisnik ${SMTP_USER}, lozinka (ista kao u produkcija.env),
   pošiljalac ${SMTP_FROM}

Kada se registruješ na sajtu, u SQL Editoru sebe postavi za administratora:
   update public.profiles set role = 'admin' where username = '<tvoje korisničko ime>';
UPUTSTVO
