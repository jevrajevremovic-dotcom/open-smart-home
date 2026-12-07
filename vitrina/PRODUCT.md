# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

(Responsive website, installable as a PWA with push notifications. No native app.)

## Users

Primary: collectors in Serbia, plus small sellers who sell regularly without a registered business (people with a table at comic and toy fairs, people clearing out or rotating a collection). They buy, sell, auction and trade collectibles: board games, trading cards (Pokémon, Magic, Yu-Gi-Oh!), figures, comics and manga, video games and consoles, records/CDs/cassettes, coins/stamps/postcards, LEGO, sticker albums, models, miniatures, toys, film memorabilia.

Typical situation: on a phone, often coming from a Facebook group or a fair, wanting to post something quickly, find a missing issue or card, or check who is selling at an upcoming event.

Registered shops are not a target audience right now (the shop price-comparison feature exists in code but is hidden).

## Product Purpose

Geek Srbija (www.geeksrbija.in.rs) is a free marketplace and community tool for Serbian collectors. It exists because collectors currently trade through scattered Facebook groups and general classifieds, which have no collector-specific tools and little protection from scams.

Success in the next six months: collectors prefer posting and searching on Geek Srbija instead of Facebook groups.

## Positioning

A collector-specific marketplace run as a non-commercial hobby project by one private person (not a company): no fees, no commission, no paid placement, no ads. Payment and handover are arranged directly between buyer and seller; the site never holds money.

What a general classifieds site does not offer: series tracking with duplicate matching for trades (serijali), a community-built catalog with who-has / who-wants counts, collector grading scales (Cardmarket-style for cards, Goldmine for music, numismatic and philatelic codes), an events calendar showing which sellers attend each fair, and "Tražim" alerts when a wanted item gets listed.

## Operating Context

- Listings: fixed price, offers below price, auctions (1–14 days), trades, bundles with seller bundle discounts, shipping (Post Express) or personal pickup.
- Messaging between users, including direct messages without a listing; offers and trade proposals live inside conversations.
- Serijali (number ranges or named items), personal collection shelf, wishlist, follows, saved searches.
- Community-built catalog and series, moderated (proposal → approval).
- Events: fairs, tournaments, flea markets; "Dolazim" and sellers announcing attendance.
- Moderation: reports, automatic flags (scam phrases, suspiciously low price, reused photos), new-account limits, admin panel with error log.
- Notifications on site, by push and by email.
- Cities: listings and sellers by city; personal pickup is encouraged.

## Capabilities and Constraints

- Stack (existing): vanilla JS single-page app without a build step, Supabase (Postgres with RLS, Auth, Storage, Edge Functions, pg_cron), a PHP layer on shared cPanel hosting for server-rendered SEO and the sitemap, Cloudflare in front (DNS, cache, Turnstile). Deploy via `scripts/objavi.sh` (FTPS).
- Language: Serbian, Latin script only.
- 16 categories (ids: drustvene, kartice, figure, stripovi, videoigre, muzika, numizmatika, lego, slicice, modeli, minijature, igracke, film, odeca, tablice, knjige), each with subtypes and, for most, publisher or maker filters.
- Listing condition: four base states (Novo neotvoreno, Mint, Korišćeno, Oštećeno) plus optional category grading scales.
- Free-tier limits matter: Supabase storage and bandwidth, Brevo email (300/day).
- Undecided: whether shops or price comparison ever return; monetization (none planned).

## Brand Commitments

- Name: Geek Srbija (formerly "Vitrina"; old name must not reappear in the product). Domain www.geeksrbija.in.rs.
- Assets: `logo.svg`, `favicon.svg`, `favicon.ico`, `icon-*.png`, `og.png`.
- Voice: Serbian Latin, informal "ti", relaxed and collector-to-collector. Plain words over jargon (e.g. "Gramofonske ploče" rather than "vinil").
- Always honest about being a non-commercial private project; contact podrska@geeksrbija.in.rs.

## Evidence on Hand

- The site is newly launched: very few real listings, no testimonials, no user numbers, no press. Future work must not invent reviews, counts, partners or success claims.
- Real content available: imported upcoming events, safety guide (/bezbedna-kupovina), About page (/o-sajtu), legal pages, grading guide (/vodic-stanja), badge rules (/bedzevi).

## Product Principles

1. Collector first: features that help find, complete and trade a collection beat generic classifieds features.
2. Trust without middlemen: protect people from scams with warnings, limits and moderation, never by handling their money.
3. Free and honest: no fees, no dark patterns, no inflated numbers; say plainly that it is a hobby project.
4. Fast on a phone: posting, searching and replying must work quickly on a mid-range phone and a slow connection.
5. Better than a Facebook group: every common FB-group habit (posting, bumping, asking "ko ima…") should be easier here.

## Accessibility & Inclusion

Established in the current site and to be kept: WCAG AA contrast in both light and dark themes, visible focus states, touch targets around 44 px, labels on all form fields, and all motion disabled under `prefers-reduced-motion`. Layout must work from 320 px phones (including landscape) to desktop.
