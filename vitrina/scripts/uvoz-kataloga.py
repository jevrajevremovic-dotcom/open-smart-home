#!/usr/bin/env python3
"""Pravi katalog-uvoz.json: LEGO setovi (Rebrickable) i klasične Pokémon holo karte (pokemontcg.io).

    python3 -I scripts/uvoz-kataloga.py

Izvori su javni: Rebrickable CSV (cdn.rebrickable.com/media/downloads) i Pokémon TCG API bez ključa.
Uzimaju se samo teme i setovi koje kolekcionari stvarno preprodaju, da fajl ostane mali.
"""
import csv, gzip, io, json, os, re, sys, urllib.request

KOREN = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UA = {"User-Agent": "GeekSrbijaKatalog/1.0 (geeksrbija.in.rs)"}

def preuzmi(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=90) as r:
        return r.read()

# Tema → najmanji broj delova (manji setovi i kese se ne preprodaju kao kolekcionarski)
TEME = {
    "Star Wars": 150, "Harry Potter": 150, "Super Heroes Marvel": 200, "Super Heroes DC": 200, "LEGO Ideas and CUUSOO": 1,
    "Icons": 1, "Technic": 400, "Architecture": 1, "Botanicals": 1, "Creator": 700, "Ninjago": 500, "Disney": 400,
    "Jurassic World": 300, "Minecraft": 300, "Super Mario": 300, "Bionicle": 1, "Castle": 150, "Space": 150, "Pirates": 150,
    "Indiana Jones": 150, "Lord of the Rings": 150, "The Hobbit": 150, "Speed Champions": 250, "Back to the Future": 1,
}

def lego():
    teme = {r["id"]: r for r in csv.DictReader(io.TextIOWrapper(gzip.GzipFile(fileobj=io.BytesIO(preuzmi("https://cdn.rebrickable.com/media/downloads/themes.csv.gz"))), "utf-8"))}
    def koren(i):
        while teme[i]["parent_id"]:
            i = teme[i]["parent_id"]
        return teme[i]["name"]
    out = []
    for s in csv.DictReader(io.TextIOWrapper(gzip.GzipFile(fileobj=io.BytesIO(preuzmi("https://cdn.rebrickable.com/media/downloads/sets.csv.gz"))), "utf-8")):
        tema, god, delova = koren(s["theme_id"]), int(s["year"]), int(s["num_parts"])
        if tema not in TEME or delova < TEME[tema] or god < 1980:
            continue
        broj = re.sub(r"-1$", "", s["set_num"])
        if not re.fullmatch(r"[0-9]{4,6}(-[0-9]+)?", broj):
            continue  # kompleti i posebne oznake
        naziv = re.sub(r"\s+", " ", s["name"]).strip()
        out.append([f"lego-{broj.lower()}", f"LEGO {broj} {naziv}"[:110], god, broj, tema, delova])
    out.sort(key=lambda x: (-x[2], x[3]))
    return out

def pokemon():
    q = "(set.series:Base%20OR%20set.series:Gym%20OR%20set.series:Neo)%20rarity:%22Rare%20Holo%22"
    # API ume da vrati 5xx; tada se pokušava ponovo, a može i sa ranije sačuvanim odgovorom (POKEMON_JSON=putanja)
    d = None
    for pokusaj in range(3):
        try:
            d = json.loads(preuzmi(f"https://api.pokemontcg.io/v2/cards?q={q}&select=id,name,number,set&pageSize=250"))["data"]
            break
        except Exception as e:
            print(f"Pokémon API, pokušaj {pokusaj + 1}: {e}", file=sys.stderr)
            __import__("time").sleep(5)
    if d is None:
        if not os.environ.get("POKEMON_JSON"):
            raise SystemExit("Pokémon API nije dostupan; pokreni ponovo kasnije ili postavi POKEMON_JSON")
        d = json.load(open(os.environ["POKEMON_JSON"], encoding="utf-8"))["data"]
    out = []
    for c in d:
        s = c["set"]
        broj = f'{c["number"]}/{s["printedTotal"]}'
        out.append([f'pkmn-{c["id"].lower()}', f'Pokémon {c["name"]} ({s["name"]}) {broj}'[:110], int(s["releaseDate"][:4]), broj, s["name"], 0])
    out.sort(key=lambda x: (x[2], x[4], int(re.match(r"\d+", x[3]).group())))
    return out

if __name__ == "__main__":
    podaci = {"izvori": "LEGO: Rebrickable (rebrickable.com); Pokémon: pokemontcg.io", "lego": lego(), "pokemon": pokemon()}
    putanja = os.path.join(KOREN, "katalog-uvoz.json")
    with open(putanja, "w", encoding="utf-8") as f:
        json.dump(podaci, f, ensure_ascii=False, separators=(",", ":"))
    print(f"LEGO: {len(podaci['lego'])}, Pokémon: {len(podaci['pokemon'])}, {os.path.getsize(putanja) // 1024} KB")
