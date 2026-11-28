#!/usr/bin/env bash
# Rezervna kopija produkcione baze Geek Srbije (šema, podaci i uloge), čuva poslednjih 8.
# Pokreće se nedeljno preko systemd tajmera (scripts/rezervna-kopija.timer), ili ručno:
#   bash scripts/rezervna-kopija.sh
# Podešavanja iz ~/.config/vitrina/produkcija.env: SUPABASE_PROJECT_REF, SUPABASE_DB_PASSWORD
# i po želji REZERVA_DIR (npr. fascikla na NAS-u), podrazumevano ~/Rezervne-kopije/geek-srbija.
# Potreban je Docker (pg_dump radi u kontejneru Supabase CLI-ja).
set -euo pipefail
cd "$(dirname "$0")/.."

set -a; . "${HOME}/.config/vitrina/produkcija.env"; set +a
: "${SUPABASE_PROJECT_REF:?Postavi SUPABASE_PROJECT_REF}"; : "${SUPABASE_DB_PASSWORD:?Postavi SUPABASE_DB_PASSWORD}"
# Treba CLI 3.x (zastavica --remote); bira se najnovija verzija iz npx keša
SUPABASE="${SUPABASE_CLI:-$(for c in $(command -v supabase) ~/.npm/_npx/*/node_modules/.bin/supabase; do [ -x "$c" ] && echo "$("$c" --version 2>/dev/null | tr -d '\n') $c"; done | sort -V | tail -1 | cut -d' ' -f2)}"
[ -x "$SUPABASE" ] || { echo "Nema Supabase CLI-ja (npx supabase)" >&2; exit 1; }

DIR="${REZERVA_DIR:-$HOME/Rezervne-kopije/geek-srbija}"
DAN="$(date +%Y-%m-%d)"
CILJ="$DIR/$DAN"
mkdir -p "$CILJ"; chmod 700 "$DIR" "$CILJ"
export SUPABASE_DB_PASSWORD

"$SUPABASE" db dump --remote="$SUPABASE_PROJECT_REF" -f "$CILJ/sema.sql"
"$SUPABASE" db dump --remote="$SUPABASE_PROJECT_REF" --data-only --use-copy -f "$CILJ/podaci.sql"
"$SUPABASE" db dump --remote="$SUPABASE_PROJECT_REF" --role-only -f "$CILJ/uloge.sql"
gzip -f "$CILJ"/*.sql
chmod 600 "$CILJ"/*

# Provera: kopija sa podacima mora da postoji i da nije prazna
[ "$(stat -c %s "$CILJ/podaci.sql.gz")" -gt 200 ] || { echo "Kopija podataka je sumnjivo mala" >&2; exit 1; }

# Čuva se poslednjih 8 kopija
ls -1d "$DIR"/20??-??-?? 2>/dev/null | sort | head -n -8 | xargs -r rm -rf
echo "Rezervna kopija: $CILJ ($(du -sh "$CILJ" | cut -f1))"
