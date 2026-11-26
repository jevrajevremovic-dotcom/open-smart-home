# Vitrina – dizajn sistem (MASTER)

Napravljeno uz ui-ux-pro-max (v2.15.0). Ovo je izvor istine za izgled; izmene po stranicama idu u `pages/<stranica>.md`.

## Pravac
- **Tip proizvoda:** P2P marketplace + licitacije (skill: "Marketplace (P2P)" i "Auction Platform").
- **Stil:** Vibrant & Block-based, sa bento mrežom za istaknute oglase. Kartice imaju jasne ivice i tvrdu senku pri prelasku mišem.
- **Početna:** sekcija sa oglasima i licitacijama koje ističu, sa odbrojavanjem (skill: "Live Auction Feed + Countdown"), pa bento sa istaknutim oglasima i provereni prodavci (social proof).
- **Odstupanje od predloga skilla:** predlog za ceo sistem je bio "Dark Mode (OLED)" sa fontovima Abril Fatface i Merriweather (namenjeni vintage pivarama). Za pijacu sa mnogo teksta i cena to je preteško, pa je izabran blokovski stil iz preporuke za P2P marketplace. Podržane su i svetla i tamna tema.

## Boje (semantički tokeni)
| Token | Svetla | Tamna | Uloga |
|---|---|---|---|
| `--bg` | #FAF7FF | #0D0B17 | pozadina |
| `--surface` | #FFFFFF | #17142A | kartice |
| `--ink` | #1E1338 | #F5F3FF | tekst, ivice blokova |
| `--muted` | #5B5675 | #A9A4C7 | sporedni tekst (≥4.5:1) |
| `--primary` | #7C3AED | #A78BFA | poverenje, glavni CTA |
| `--bid` | #15803D | #4ADE80 | ponuda, cena kod licitacije |
| `--amber` | #B45309 | #FBBF24 | odbrojavanje |
| `--danger` | #DC2626 | #F87171 | popust, ističe za < 1 dan |

Boje kategorija su pune i tamne da beo tekst ima ≥4.5:1: društvene #C2410C, kartice #7C3AED, figure #0E7490, stripovi #DC2626, retro #4338CA, vinil #1F1A2E, numizmatika #A16207, LEGO #BE123C.

## Tipografija
- Naslovi i cene: **Space Grotesk** 600/700, cene sa `tabular-nums`.
- Tekst: **Public Sans** 400/500/600, osnovna veličina 16px, line-height 1.5.

## Ikone
SVG ikone u jednom stilu (24×24, stroke 2, round), bez emodžija. Ikone pored teksta imaju `aria-hidden`, a dugmad sa samo ikonom imaju `aria-label`.

## Interakcija i pristupačnost
- Dodirne površine su najmanje 44×44px. Fokus je vidljiv: prsten od 3px u boji `--primary`.
- Prelazi traju 150–250ms. Kartica se pri prelasku diže i dobija tvrdu senku. Ako korisnik traži manje animacija (`prefers-reduced-motion`), animacije se gase.
- Stanje licitacije se uvek vidi: trenutna ponuda (zelena), vreme (žuto, a crveno kada je ostalo manje od 24h) i broj ponuda.
