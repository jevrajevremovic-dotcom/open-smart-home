// Bedževi kolekcionara: računaju se iz javnih podataka (oglasi, prodaje, ocene, sajmovi, katalog).
// Prikazuju se na profilu, kod prodavca na oglasu i na strani /bedzevi.
"use strict";

// Do ovog datuma napravljen nalog = „Član od početka“
const POCETAK_SAJTA = Date.parse("2027-02-01T00:00:00+01:00");

function statistikaKolekcionara(ime) {
  const p = PRODAVCI[ime] || {};
  const aktivnih = sviOglasi().filter((o) => o.prodavac === ime).length;
  return {
    oglasa: aktivnih + (p.prodato || 0),
    prodato: p.prodato || 0,
    kupljeno: p.kupljeno || 0,
    recenzija: p.recenzija || 0,
    ocena: p.ocena || 0,
    kupacOcena: p.kupacOcena || 0,
    kupacRecenzija: p.kupacRecenzija || 0,
    sajmova: new Set(PRODAJU_NA.filter((x) => x.ime === ime).map((x) => x.dogadjaj)).size,
    katalog: p.id ? KATALOG.filter((k) => k.autor === p.id && k.status === "odobren").length : 0,
    clan: p.clan || 0,
  };
}

// grupa: iz iste grupe se prikazuje samo najviši osvojeni nivo
const BEDZEVI = [
  { id: "osnivac", naziv: "Član od početka", ikona: "flag", boja: "#7C3AED", opis: "Napravio nalog u prvim mesecima Geek Srbije.",
    uslov: (s) => s.clan > 0 && s.clan < POCETAK_SAJTA },
  { id: "prvi-oglas", naziv: "Prvi oglas", ikona: "tag", boja: "#0E7490", opis: "Objavio prvi oglas.", uslov: (s) => s.oglasa >= 1 },
  { id: "prodaja-1", grupa: "prodaja", nivo: 1, naziv: "Prva prodaja", ikona: "check", boja: "#15803D", opis: "Prodao prvi predmet.",
    uslov: (s) => s.prodato >= 1, napredak: (s) => [s.prodato, 1] },
  { id: "prodaja-20", grupa: "prodaja", nivo: 2, naziv: "Pouzdan prodavac", ikona: "package", boja: "#15803D", opis: "20 uspešnih prodaja.",
    uslov: (s) => s.prodato >= 20, napredak: (s) => [s.prodato, 20] },
  { id: "prodaja-50", grupa: "prodaja", nivo: 3, naziv: "Veteran pijace", ikona: "gavel", boja: "#B45309", opis: "50 uspešnih prodaja.",
    uslov: (s) => s.prodato >= 50, napredak: (s) => [s.prodato, 50] },
  { id: "ocene", naziv: "Odlične ocene", ikona: "star", boja: "#CA8A04", opis: "Najmanje 5 recenzija i prosečna ocena 4,8 ili više.",
    uslov: (s) => s.recenzija >= 5 && s.ocena >= 4.8, napredak: (s) => [s.recenzija, 5] },
  { id: "kupac-ocene", naziv: "Odličan kupac", ikona: "star", boja: "#0369A1", opis: "Najmanje 5 ocena od prodavaca i prosečna ocena kao kupac 4,8 ili više.",
    uslov: (s) => s.kupacRecenzija >= 5 && s.kupacOcena >= 4.8, napredak: (s) => [s.kupacRecenzija, 5] },
  { id: "kupac-20", grupa: "kupovina", nivo: 1, naziv: "Pouzdan kupac", ikona: "check", boja: "#0E7490", opis: "20 uspešnih kupovina preko sajta.",
    uslov: (s) => s.kupljeno >= 20, napredak: (s) => [s.kupljeno, 20] },
  { id: "kupac", grupa: "kupovina", nivo: 2, naziv: "Strastveni kolekcionar", ikona: "heart", boja: "#BE185D", opis: "50 kupljenih predmeta preko sajta.",
    uslov: (s) => s.kupljeno >= 50, napredak: (s) => [s.kupljeno, 50] },
  { id: "sajmovi", naziv: "Redovan na sajmovima", ikona: "calendar", boja: "#1D4ED8", opis: "Prodaje na najmanje 2 kolekcionarska događaja.",
    uslov: (s) => s.sajmova >= 2, napredak: (s) => [s.sajmova, 2] },
  ...!KATALOG_UKLJUCEN ? [] : [{ id: "katalog", naziv: "Graditelj kataloga", ikona: "shelf", boja: "#4D7C0F", opis: "Dodao 3 ili više odobrena predmeta u katalog.",
    uslov: (s) => s.katalog >= 3, napredak: (s) => [s.katalog, 3] }],
];

function bedzeviZa(ime) {
  const s = statistikaKolekcionara(ime);
  const osvojeni = BEDZEVI.filter((b) => b.uslov(s));
  // iz grupe ostaje samo najviši nivo
  return osvojeni.filter((b) => !b.grupa || !osvojeni.some((x) => x.grupa === b.grupa && x.nivo > b.nivo));
}

const bedzIkona = (b, klasa = "") => `<span class="bedz-ikona ${klasa}" style="--bedz:${b.boja}" aria-hidden="true">${ikona(b.ikona, "sm")}</span>`;

// Profil: čipovi sa nazivom
function bedzeviHtml(ime, pinovi = false) {
  const lista = bedzeviZa(ime);
  if (!lista.length) return "";
  // Profil: bedževi kao značke zakačene na teksas jaknu
  if (pinovi) return `<ul class="jakna" aria-label="Bedževi">${lista.map((b, i) => `<li style="--i:${i};--r:${[-8, 6, -3, 9, -5, 4][i % 6]}deg"><a class="pin" href="/bedzevi#${b.id}" title="${esc(b.opis)}" style="--bedz:${b.boja}">${ikona(b.ikona, "sm")}<span>${esc(b.naziv)}</span></a></li>`).join("")}</ul>`;
  return `<ul class="bedzevi" aria-label="Bedževi">${lista.map((b, i) => `<li style="--i:${i}"><a class="bedz" href="/bedzevi#${b.id}" title="${esc(b.opis)}">${bedzIkona(b)}<span>${esc(b.naziv)}</span></a></li>`).join("")}</ul>`;
}
// Oglas i kartice prodavaca: samo ikonice (najviše 3)
function bedzeviMali(ime) {
  const lista = bedzeviZa(ime).slice(0, 3);
  if (!lista.length) return "";
  return `<a class="bedzevi-mali" href="/bedzevi" aria-label="Bedževi: ${esc(lista.map((b) => b.naziv).join(", "))}">${lista.map((b) => `<span title="${esc(b.naziv)}">${bedzIkona(b, "mala")}</span>`).join("")}</a>`;
}

/* ---------- strana: bedževi ---------- */
RUTE.bedzevi = () => {
  const moje = ja() && PRODAVCI[ja()] ? statistikaKolekcionara(ja()) : null;
  return { naslov: "Bedževi", html: `<section class="section">
    <span class="eyebrow">${ikona("star", "sm")} Zajednica</span><h1>Bedževi kolekcionara</h1>
    <p class="muted" style="max-width:640px;margin-top:8px">Bedževi se dobijaju sami, kroz ono što radiš na sajtu: oglase, prodaje, dobre ocene, dolaske na sajmove i dodavanje u katalog. Vide se na tvom profilu i kod tvojih oglasa.${moje ? "" : ` <a class="link" href="/prijava?posle=%2Fbedzevi">Prijavi se</a> da vidiš svoje.`}</p>
    <div class="bedz-grid">${BEDZEVI.map((b, i) => {
      const ima = moje && b.uslov(moje), n = moje && b.napredak ? b.napredak(moje) : null;
      return `<article class="bedz-karta ${moje ? (ima ? "osvojen" : "zakljucan") : ""}" id="${b.id}" style="--i:${i}">
        ${bedzIkona(b, "velika")}
        <div><h2>${esc(b.naziv)}</h2><p class="small muted">${esc(b.opis)}</p>
        ${moje ? (ima ? `<p class="small bedz-status">${ikona("check", "sm")} Osvojen</p>` : n ? `<div class="bedz-napredak" role="progressbar" aria-valuemin="0" aria-valuemax="${n[1]}" aria-valuenow="${Math.min(n[0], n[1])}" aria-label="Napredak"><span style="width:${Math.min(100, (n[0] / n[1]) * 100)}%"></span></div><p class="small muted">${Math.min(n[0], n[1])} od ${n[1]}</p>` : "") : ""}</div>
      </article>`;
    }).join("")}</div></section>` };
};
