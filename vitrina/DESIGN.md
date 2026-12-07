---
name: Geek Srbija
description: Pijaca za kolekcionare. Kupuj, licitiraj i menjaj sa kolekcionarima iz cele Srbije.
colors:
  bg: "#0F0F0F"
  surface: "#1A1A1A"
  surface-2: "#242424"
  ink: "#FFFFFF"
  muted: "#A6A6A6"
  line: "#2E2E2E"
  orange: "#FD4B22"
  action: "#1A8FAD"
  action-text: "#5CC3DA"
  action-fill-light: "#0E7490"
  cyan: "#6FE0E9"
  amber: "#FFC94D"
  danger: "#FF5A5A"
  light-bg: "#FFFFFF"
  light-ink: "#0F0F0F"
  light-orange: "#E8401A"
  light-danger: "#D92D20"
typography:
  display:
    fontFamily: "Big Shoulders Display, Arial Narrow, system-ui, sans-serif"
    fontSize: "clamp(60px, 8.2vw, 118px)"
    fontWeight: 900
    lineHeight: 0.84
    textTransform: uppercase
  headline:
    fontFamily: "Big Shoulders Display, Arial Narrow, system-ui, sans-serif"
    fontSize: "clamp(30px, 4vw, 44px)"
    fontWeight: 900
    lineHeight: 0.9
    textTransform: uppercase
  button:
    fontFamily: "Big Shoulders Display, Arial Narrow, system-ui, sans-serif"
    fontSize: "17px"
    fontWeight: 900
    letterSpacing: "0.05em"
    textTransform: uppercase
  body:
    fontFamily: "Archivo, system-ui, sans-serif"
    fontSize: "16px"
    fontWeight: 400
    lineHeight: 1.5
  price:
    fontFamily: "Big Shoulders Display, Arial Narrow, system-ui, sans-serif"
    fontSize: "24px"
    fontWeight: 900
    fontFeature: "tnum"
rounded:
  sm: "7px"
  md: "10px"
  lg: "14px"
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
    backgroundColor: "transparent"
    textColor: "{colors.ink}"
    borderColor: "#3A3A3A"
    rounded: "{rounded.md}"
    height: "44px"
  button-primary-dark:
    backgroundColor: "transparent"
    textColor: "{colors.action-text}"
    borderColor: "{colors.action}"
    rounded: "{rounded.md}"
    height: "44px"
  button-primary-light:
    backgroundColor: "{colors.action-fill-light}"
    textColor: "#FFFFFF"
    rounded: "{rounded.md}"
    height: "44px"
  price-sticker:
    backgroundColor: "#FFE14D"
    textColor: "#0F0F0F"
    rounded: "{rounded.sm}"
---

# Design System: Geek Srbija

## Overview

**Creative North Star: "Stripska radnja"** (a comic shop at a collectors' fair)

The site feels like a Serbian comic and toy shop: black walls, white paper, orange price stickers, tape, halftone dots and torn page edges. Listings are objects on the table: cards tilt slightly, prices sit on orange stickers, the seller's avatar is a trading card. Dark is the default theme; a light theme (white paper, black ink) is a full equal.

The logo is a dragon wrapped around the letter G (red G, black dragon; the dragon turns white on dark backgrounds). Files: `logo-tamna.png` (dark theme), `logo-svetla.png` (light theme).

**Key characteristics:**
- Black, white and orange. Orange belongs to the logo, discount bursts, the „Prodaj“ button in the bottom bar and the user's avatar; price stickers are yellow (#FFE14D).
- Actions are petrol teal: outlined in the dark theme, filled in the light theme. Links use the same teal.
- Big Shoulders Display, uppercase and condensed, for headings, prices and buttons; Archivo for reading.
- Hard offset shadows and torn edges are part of the comic world, used on hero blocks, cards on hover and the main form blocks.
- Category colours carry variety on category tiles and placeholder art only.

## Colors

### Dark theme (default)
- **Page** `#0F0F0F`, **surface** `#1A1A1A`, **surface-2** `#242424`, **line** `#2E2E2E`.
- **Ink** `#FFFFFF`, **muted** `#A6A6A6`. Placeholder text `#8F8F8F` (5.3:1 on surface).
- **Orange** `#FD4B22`: logo tile, hero accent word, discount bursts, the centre „Prodaj“ button and the avatar circle. Not for links or other buttons.
- **Sticker yellow** `#FFE14D`: price stickers on listing cards, with black text.
- **Action teal**: outline `#1A8FAD`, text `#5CC3DA`, hover wash `rgba(14,116,144,.22)`.
- **Cyan** `#6FE0E9`: eyebrows and the bid colour.
- **Amber** `#FFC94D`, **danger** `#FF5A5A` (dark text on it, never white).

### Light theme
- **Page** `#FFFFFF`, **ink** `#0F0F0F`, **muted** `#555555`, **line** `#E1E1DC`.
- **Action teal** filled `#0E7490` with white text; links `#0B5E75`.
- **Orange** `#E8401A` for stickers; eyebrow text uses the darker `#B93A17` for contrast.
- **Danger** `#D92D20` with white text.

### Condition colours
Novo (cyan), Mint (green), Korišćeno (amber), Oštećeno (red), shown as a dot plus a 4-segment meter. They only ever describe condition.

### Named rules
**The Price Sticker Rule.** Prices sit on yellow stickers. Orange means "Geek Srbija" (logo, „Prodaj“, avatar, discounts). Every other clickable thing is teal, never orange: active menu items, sliders, links, tiles.
**The One Action Colour Rule.** Every primary action is petrol teal; secondary buttons are a quiet grey outline with no shadow at rest.

## Typography

**Display:** Big Shoulders Display 800–900, self-hosted woff2 (latin + latin-ext), uppercase.
**Body:** Archivo 400–700, self-hosted woff2.

- **Display** (900, clamp 60–118px, line-height .84): home hero only.
- **Headline** (900, clamp 30–44px, .9): page and section titles.
- **Button / label** (900, 15–17px, .05em, uppercase).
- **Body** (Archivo 16px / 1.5); help text 13–14px. Nothing on a phone smaller than 11px.
- **Price** (Big Shoulders 900, tabular). Format `4.200 RSD`, never wrapped.

## Layout

Centred container up to about 1180px, 16px gutters on phones. Listing grid auto-fills; the listing page is gallery left, info right, stacked on phones with a sticky bottom bar (price + one main action) above the bottom navigation. Under 760px a five-item bottom navigation appears. Under 900px filters open as a bottom sheet with a live "Prikaži N oglasa" button. Touch targets are at least 44px.

## Elevation and depth

- Hard offset shadows with no blur, in orange on dark (`6px 6px 0 #FD4B22`) and black on light, for hero blocks, the main cards of a page and cards on hover.
- Buttons have no shadow at rest; on hover they lift 2px with a 3px shadow in their own colour.
- Form blocks on the new-listing page use a neutral grey shadow in the dark theme.
- Anything `position: fixed` must live where no transformed ancestor captures it (the page entrance animation does not keep a transform).

## Components

- **Buttons:** 10px radius, 2px border, uppercase Big Shoulders. Primary: teal (outline on dark, filled on light). Default: grey outline. Danger: red.
- **Choice cards** (listing type, sale method, pickup): selected = teal outline with a teal wash on dark, filled teal on light.
- **Toggles:** 44×26 switch, teal when on.
- **Listing card:** surface face, image on top, condition badge, price sticker, heart (44px target).
- **Price sticker:** yellow #FFE14D, black text, rotated a few degrees, 2px black border.
- **Header:** logo, search, icon actions with labels on wide screens (Obaveštenja, Želje, Poruke), theme toggle, "Dodaj oglas". Section bar below on desktop.

## Do's and Don'ts

### Do
- Keep orange for prices and identity; use teal for anything you can press or follow.
- Design every change in dark and light; check WCAG AA (4.5:1 text, placeholders included).
- Keep decorative motion to one pass; skeletons and loaders may loop. Respect `prefers-reduced-motion`.
- Self-host fonts and scripts; the CSP blocks other origins.
- Show invitations instead of zero counts ("Budi prvi", "Budi prvi koji ide").

### Don't
- Don't put white text on the light red or cyan of the dark theme; use near-black.
- Don't add a second visible search field next to the header search; section searches (forum) open from a button.
- Don't use the speech-bubble icon for anything but messages; Forum has its own two-bubble icon and comics have a panel icon.
- Don't reintroduce the old violet / Space Grotesk look.
