---
name: Geek Srbija
description: Pijaca za kolekcionare. Kupuj, licitiraj i menjaj sa kolekcionarima iz cele Srbije.
colors:
  primary: "#7C3AED"
  primary-soft: "#EDE5FF"
  on-primary: "#FFFFFF"
  ink: "#1E1338"
  muted: "#5B5675"
  bg: "#FAF7FF"
  surface: "#FFFFFF"
  surface-2: "#F1ECFD"
  line: "#E4DDF7"
  bid: "#15803D"
  bid-soft: "#DCFCE7"
  amber: "#B45309"
  amber-soft: "#FEF3C7"
  danger: "#DC2626"
typography:
  display:
    fontFamily: "Space Grotesk, system-ui, sans-serif"
    fontSize: "clamp(40px, 6vw, 72px)"
    fontWeight: 700
    lineHeight: 0.98
    letterSpacing: "-0.045em"
  headline:
    fontFamily: "Space Grotesk, system-ui, sans-serif"
    fontSize: "clamp(26px, 3vw, 34px)"
    fontWeight: 700
    lineHeight: 1.1
    letterSpacing: "-0.02em"
  title:
    fontFamily: "Public Sans, system-ui, sans-serif"
    fontSize: "16px"
    fontWeight: 600
    lineHeight: 1.3
  body:
    fontFamily: "Public Sans, system-ui, sans-serif"
    fontSize: "16px"
    fontWeight: 400
    lineHeight: 1.5
  label:
    fontFamily: "Space Grotesk, system-ui, sans-serif"
    fontSize: "12px"
    fontWeight: 700
    letterSpacing: "0.12em"
  price:
    fontFamily: "Space Grotesk, system-ui, sans-serif"
    fontSize: "20px"
    fontWeight: 700
    letterSpacing: "-0.02em"
    fontFeature: "tnum"
rounded:
  sm: "8px"
  md: "12px"
  lg: "14px"
  xl: "22px"
  pill: "999px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  xl: "20px"
  2xl: "24px"
  section: "40px"
components:
  button-default:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    rounded: "{rounded.md}"
    padding: "0 20px"
    height: "44px"
  button-primary:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.on-primary}"
    rounded: "{rounded.md}"
    padding: "0 20px"
    height: "44px"
  button-bid:
    backgroundColor: "{colors.bid}"
    textColor: "{colors.on-primary}"
    rounded: "{rounded.md}"
    padding: "0 20px"
    height: "44px"
  button-small:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.on-primary}"
    rounded: "{rounded.pill}"
    padding: "0 16px"
    height: "38px"
  chip:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    rounded: "{rounded.pill}"
    padding: "0 16px 0 12px"
    height: "44px"
  input:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    rounded: "{rounded.md}"
    padding: "10px 12px"
    height: "44px"
  card:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    rounded: "{rounded.lg}"
    padding: "14px 14px 16px"
  panel:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    rounded: "{rounded.lg}"
    padding: "20px"
  badge:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    typography: "{typography.label}"
    rounded: "7px"
    padding: "4px 8px"
---

# Design System: Geek Srbija

## Overview

**Creative North Star: "Tezga na sajmu stripa"** (the stall at a comic fair)

The site should feel like walking up to a well-run stall at a Serbian comic and toy fair: things laid out where you can pick them up, prices written clearly, a little hand-made energy, and a seller who talks to you like another collector. Every listing card is an object on the table. Thick dark outlines and short offset shadows make clickable things feel like printed cardboard you can press; the rest of the page stays flat so the objects stand out.

Density is medium: cards in an auto-filling grid, generous section spacing (40px), and a single violet accent for action and identity. Each category carries its own saturated colour tile, which is where the "stall" gets its variety; the chrome around it stays calm. Both a light theme (lavender-white paper) and a dark theme (deep ink-violet) are first-class, chosen by system preference or a toggle in the header.

Type pairs a geometric grotesk with character (Space Grotesk) for headings, prices, labels and buttons with a sober, readable sans (Public Sans) for body text and listing titles. Motion is short and physical: things lift on hover, press in on click, appear with a small upward step; all of it switches off under reduced motion.

**Key Characteristics:**
- Thick 2px dark outlines on interactive objects, with hard offset shadows (no blur).
- One violet accent; green only for bids and success; amber only for auctions and caution.
- Saturated colour tiles per category, white icon and text on top.
- Space Grotesk for anything that announces (headings, prices, buttons, labels), Public Sans for reading.
- Equal care for light and dark themes.

## Colors

A calm lavender-paper base with one confident violet, plus three functional signal colours and a set of category hues.

### Primary
- **Fair Violet** (`primary`): the brand and action colour. Primary buttons, links in section heads, eyebrows, active nav, focus rings, the highlighter behind "fali" in the hero. In dark theme it lightens to #A78BFA with dark text (#160B33) on top.
- **Violet Wash** (`primary-soft`): selected and active backgrounds (active nav item, trade badge, soft highlights). Dark theme #2A2150.

### Secondary
- **Bid Green** (`bid`): auctions in progress, current bid prices, verified sellers, success states. Its wash (`bid-soft`) backs the auction bid panel. Dark theme #4ADE80 / #12321F.
- **Auction Amber** (`amber`): auction badges, "ending soon" and waiting states. Wash `amber-soft`. Dark theme #FBBF24 / #3A2A0A.
- **Alarm Red** (`danger`): destructive actions, errors, report and block, a pressed wishlist heart. Dark theme #F87171.

### Neutral
- **Ink Plum** (`ink`): text, and the outline and shadow colour of every interactive object (`--edge`). Dark theme text #F5F3FF; outlines there become pure black.
- **Dusty Violet Grey** (`muted`): secondary text, meta lines, help text. Dark theme #A9A4C7.
- **Lavender Paper** (`bg`): page background. Dark theme #0D0B17.
- **White Card** (`surface`) and **Pale Lilac** (`surface-2`): card and panel faces, hover fills. Dark theme #17142A / #211D3A.
- **Soft Rule** (`line`): quiet borders on inputs, ghost buttons, dividers. Dark theme #2E2950; in dark theme cards and panels use this instead of the ink outline.

### Category hues
Each category tile has its own colour with white content: Društvene igre #C2410C, Kartice #7C3AED, Figure #0E7490, Stripovi i manga #DC2626, Video igre i konzole #4338CA, Muzika #1F1A2E, Novac i marke #A16207, LEGO #BE123C, Sličice #047857, Modeli #9A3412, Minijature #374151, Igračke #0369A1, Filmovi #7F1D1D. The same hue marks the category on placeholder art and filter chips.

### Named Rules
**The One Violet Rule.** Violet means "you can act here" or "this is Geek Srbija". Never use it for decoration, charts or category art.
**The Signal Discipline Rule.** Green is bids and success, amber is auctions and caution, red is danger. Do not borrow them for anything else.

## Typography

**Display Font:** Space Grotesk (system-ui fallback), self-hosted woff2, weights 500–700
**Body Font:** Public Sans (system-ui fallback), self-hosted woff2, weights 400–700

**Character:** Space Grotesk brings the poster and price-tag energy; Public Sans keeps listings, descriptions and forms easy to read in Serbian Latin with full diacritics (latin-ext subset is required).

### Hierarchy
- **Display** (700, clamp 40–72px, line-height 0.98, -0.045em): hero headline only.
- **Headline** (700, clamp 26–34px, 1.1, -0.02em): section titles and page h1s on inner pages.
- **Title** (Public Sans 600, 16px, 1.3): listing titles on cards, clamped to two lines.
- **Body** (Public Sans 400, 16px, 1.5): descriptions, messages, legal and guide text; lead paragraphs 18px in muted colour, max about 540px wide.
- **Label** (Space Grotesk 700, 12px, 0.12em, uppercase): eyebrows above headings, in violet, often with a small icon.
- **Price** (Space Grotesk 700, 20px, tabular numbers): prices on cards; 40px on the listing page.

### Named Rules
**The Price Tag Rule.** Every price is Space Grotesk with tabular figures and the "RSD" suffix formatted as 4.200 RSD. Prices never wrap.

## Layout

Single centred container (max 1240px) with 16px side gutters on phones, 14px on very narrow screens and 32px from 900px up. Sections are separated by 40px vertical padding, each opened by a section head (eyebrow, headline, optional "Sve →" link aligned right).

Listings sit in an auto-filling grid (min 230px columns, 20px gap). Category tiles use a fixed 4-column grid that drops to 2 columns under 760px (and 3 under 340px). The listing page is a two-column detail (gallery left, info right) that stacks on phones.

Breakpoints in use: 1100, 900, 760, 560, 520, 420, 380, 340px wide, plus a short-landscape rule (height ≤ 520px) where the sticky header stops sticking. Under 760px a fixed bottom navigation (Početna, Traži, Prodaj, Poruke, Događaji) appears with the safe-area inset, and the page gets matching bottom padding. Touch targets are at least 44px.

## Elevation & Depth

Depth comes from hard offset shadows, not blur. A resting button carries a 2px offset (`2px 2px 0` ink); cards and chips have no shadow at rest and gain a 3–4px offset while lifting on hover; pressing translates the element into its shadow so it looks pushed down. Non-interactive containers (panels, legal text, guides) are flat with an outline only. The sticky header is the one translucent layer: 90% page colour with a 12px backdrop blur and a 2px ink bottom rule.

### Shadow Vocabulary
- **Hard small** (`box-shadow: 2px 2px 0 var(--edge)`): buttons at rest, badges in focus, earned badge chips.
- **Hard** (`box-shadow: 4px 4px 0 var(--edge)`): cards, category tiles and seller cards on hover; the toast uses the same offset in violet.
- **Focus ring** (`box-shadow: 0 0 0 3px` violet at 25%): inputs on focus; other elements use a 3px violet outline with 2px offset.

### Named Rules
**The Pressable Only Rule.** Hard shadows belong to things you can press: buttons, cards, chips, tiles, badges that link. Static containers stay flat with an outline. If it does not respond to a click, it does not cast a shadow.

## Shapes

Friendly, slightly chunky rounding with a consistent 2px outline. Buttons and inputs 12px, cards and panels 14px, modals 22px, small markers 7–8px, pills (small buttons, chips, earned badges, counters) fully round. Category tiles and cards clip their contents to the corner radius; listing images are square (1:1).

## Components

### Buttons
Chunky, printed and pressable.
- **Shape:** 12px radius, 2px ink outline, 44px tall, Space Grotesk 700 15px.
- **Default:** white face, ink text, 2px hard shadow.
- **Primary:** violet face, white text (dark text in dark theme).
- **Bid:** green face for "Licitiraj".
- **Hover / Active:** lifts 1px up-left with a 3px shadow; on press moves 2px down-right and the shadow disappears.
- **Ghost:** soft outline, no shadow; outline turns ink on hover.
- **Small:** 38px pill, no outline, brightens on hover.
- **Danger:** red face, white text, for account deletion and similar.

### Chips
- **Style:** pill, 44px, white face, 2px ink outline, 600 weight; may start with a coloured square category dot.
- **State:** lifts with the small hard shadow on hover; active chips use the violet wash.

### Cards / Containers
- **Listing card:** white face, 2px ink outline, 14px radius, square image on top separated by a 2px rule, title, meta line, price row; heart button in the top-right corner. Lifts 3px with the 4px hard shadow on hover, the photo zooms 5% and placeholder icons tilt.
- **Panel:** white face, 2px outline, 14px radius, 20px padding, flat. Auction panel uses the green wash.
- **Category tile:** saturated category colour, white icon and name, at least 140px tall, lifts on hover and its icon wobbles.

### Inputs / Fields
- **Style:** white face, 2px soft-rule border, 12px radius, 44px tall, label above in 600 weight, help text below in muted 14px.
- **Focus:** border turns violet plus a 3px violet halo.
- **Error:** message in an alert region under the form; invalid fields get `aria-invalid`.

### Navigation
- **Header:** sticky translucent bar, logo left, search pill in the middle (2px ink outline, violet "Traži" button), icon actions right. Desktop links are 44px pills, hover in pale lilac, active in violet wash with violet text.
- **Bottom nav (phones):** five items with icon and label, the centre "Prodaj" is a raised violet square button.

### Badges and signals
Small uppercase Space Grotesk labels with 2px outline and 7px radius: auction (amber wash), trade (violet wash), bundle (inverted ink). "Nov korisnik" is a soft amber pill; scam warnings are a soft red-orange note with a shield icon; earned collector badges are outlined pills with a coloured round icon.

## Do's and Don'ts

### Do:
- **Do** give every clickable object the 2px ink outline and the press interaction (lift on hover, push on click).
- **Do** keep violet for actions and identity only; let category hues carry the colour variety.
- **Do** use Space Grotesk for prices, buttons, labels and headings, and Public Sans for everything people read.
- **Do** design every screen in both light and dark theme, and check WCAG AA contrast in both.
- **Do** keep touch targets at least 44px and test from 320px wide, including phones in landscape.
- **Do** keep motion short (150–500ms) and wrap it so `prefers-reduced-motion` turns it off.

### Don't:
- **Don't** put hard shadows on static containers (panels, guide text, legal pages); they stay flat.
- **Don't** use blurred drop shadows, glows or gradient text; depth here is offset and outline.
- **Don't** introduce a second accent colour or use green, amber or red outside their signal roles.
- **Don't** load fonts or scripts from third-party CDNs; fonts are self-hosted and the CSP blocks other origins.
- **Don't** show zero counts on an empty marketplace ("0 oglasa"); use an invitation such as "Budi prvi".
