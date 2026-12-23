---
name: Open Smart Home
description: The warm, local-first face of a Home Assistant home, on the phone and the family's wall panel.
colors:
  hearth-terracotta: "#A94C17"
  hearth-terracotta-night: "#FFB27A"
  ember-wash: "#FFE2CC"
  on-ember-wash: "#4A2006"
  linen-canvas: "#F5F1EB"
  card-white: "#FFFFFF"
  oat: "#EFEAE3"
  oat-deep: "#E9E3DB"
  stone-line: "#E2DBD1"
  pebble: "#9C9286"
  sand: "#F1E4D6"
  hearth-ink: "#26221E"
  ink-muted: "#6B6258"
  night-page: "#100E0B"
  night-card: "#1F1C19"
  night-raised: "#2F2C29"
  night-ink: "#F2F0EC"
  status-ok: "#1B7F3B"
  status-warning: "#B45F06"
  status-critical: "#BA1A1A"
  status-unavailable: "#7B7570"
  lamp-glow: "#FFD98A"
  lamp-glow-icon: "#B07A0E"
  cool-air: "#CFE6FF"
  warm-air: "#FFD3C2"
  power-mint: "#CDEFD9"
  media-lilac: "#E3DAFF"
  motion-sea: "#D3EEF0"
typography:
  display:
    fontFamily: "Atkinson Hyperlegible Next, sans-serif"
    fontSize: "36px"
    fontWeight: 600
    lineHeight: 1.22
    letterSpacing: "-0.5px"
    fontFeature: "tnum"
  headline:
    fontFamily: "Atkinson Hyperlegible Next, sans-serif"
    fontSize: "28px"
    fontWeight: 600
    lineHeight: 1.29
    letterSpacing: "-0.3px"
    fontFeature: "tnum"
  title:
    fontFamily: "Atkinson Hyperlegible Next, sans-serif"
    fontSize: "16px"
    fontWeight: 600
    lineHeight: 1.5
    letterSpacing: "0px"
    fontFeature: "tnum"
  body:
    fontFamily: "Atkinson Hyperlegible Next, sans-serif"
    fontSize: "16px"
    fontWeight: 400
    lineHeight: 1.5
    letterSpacing: "0.1px"
    fontFeature: "tnum"
  label:
    fontFamily: "Atkinson Hyperlegible Next, sans-serif"
    fontSize: "14px"
    fontWeight: 600
    lineHeight: 1.43
    letterSpacing: "0px"
    fontFeature: "tnum"
rounded:
  field: "16px"
  tile: "18px"
  card: "24px"
  dialog: "28px"
  pill: "999px"
spacing:
  xxs: "4px"
  xs: "8px"
  sm: "12px"
  md: "16px"
  lg: "24px"
  xl: "32px"
components:
  button-primary:
    backgroundColor: "{colors.hearth-terracotta}"
    textColor: "{colors.card-white}"
    typography: "{typography.label}"
    rounded: "{rounded.pill}"
    height: "52px"
    padding: "0 24px"
  button-outlined:
    backgroundColor: "transparent"
    textColor: "{colors.hearth-terracotta}"
    typography: "{typography.label}"
    rounded: "{rounded.pill}"
    height: "52px"
    padding: "0 24px"
  card:
    backgroundColor: "{colors.card-white}"
    textColor: "{colors.hearth-ink}"
    rounded: "{rounded.card}"
    padding: "16px"
  device-tile-off:
    backgroundColor: "{colors.card-white}"
    textColor: "{colors.hearth-ink}"
    rounded: "{rounded.tile}"
    padding: "16px"
  device-tile-on:
    backgroundColor: "{colors.lamp-glow}"
    textColor: "#4A3305"
    rounded: "{rounded.tile}"
    padding: "16px"
  chip:
    backgroundColor: "{colors.card-white}"
    textColor: "{colors.hearth-ink}"
    typography: "{typography.label}"
    rounded: "{rounded.pill}"
    padding: "8px 10px"
  chip-selected:
    backgroundColor: "{colors.ember-wash}"
    textColor: "{colors.on-ember-wash}"
    rounded: "{rounded.pill}"
  input:
    backgroundColor: "{colors.card-white}"
    textColor: "{colors.hearth-ink}"
    rounded: "{rounded.field}"
    padding: "16px"
  nav-indicator:
    backgroundColor: "{colors.ember-wash}"
    textColor: "{colors.on-ember-wash}"
    rounded: "{rounded.pill}"
    height: "72px"
---

# Design System: Open Smart Home

## Overview

**Creative North Star: "The Lit Room"**

The app is a room at dusk. The canvas is calm and warm, linen by day and near-black by night, and nothing on it competes for attention until something in the house is on. Then it glows: a lamp's card takes the lamp's warmth, the heating its ember, the music its lilac. State is light. A glance from across the hall should read the house the way you read a window from the street.

Everything else steps back. Cards carry no borders and no shadows; they sit on the canvas by tone alone. Controls are soft and certain: pill-shaped buttons and chips, generous rounded cards, targets of 52 dp because the wall panel is touched by children, grandparents and wet hands. Hearth Terracotta is the one voice of the brand, kept for the action that matters and the selection you are on, so the glowing device tiles stay the brightest things on screen.

The look must survive an installer's rebrand: accent colour, name and logo change at build time; the warm canvas, the glow-as-state grammar and the shapes do not.

**Key Characteristics:**
- Warm neutral canvas, flat tonal cards (no borders, no shadows at rest).
- Device tiles fill with a pastel of their kind when on: lamp, heat, cool, power, media, motion.
- One brand accent (Hearth Terracotta), replaceable per installer.
- Pill controls, 52 dp minimum touch target; text up to 150 % and beyond.
- Tabular figures everywhere: temperatures, watts and clocks never jitter.

## Colors

A warm, clay-and-linen palette with one terracotta voice and a family of soft pastels that mean "on".

### Primary
- **Hearth Terracotta** ({colors.hearth-terracotta}; at night {colors.hearth-terracotta-night}): the filled button, the selected navigation item, the room you are in, links and focus rings. Installers may replace it; its Material tones are regenerated so contrast holds.
- **Ember Wash** ({colors.ember-wash}, text {colors.on-ember-wash}): the soft fill behind a selection: navigation indicator, selected chip, selected segment.

### Neutral
- **Linen Canvas** ({colors.linen-canvas}): the page behind everything in light mode.
- **Card White** ({colors.card-white}): cards, sheets, dialogs, fields and off tiles. Cards are white on linen; that contrast is the whole depth system.
- **Oat / Oat Deep** ({colors.oat}, {colors.oat-deep}): quieter containers inside a card (search field, tool tiles, track backgrounds).
- **Stone Line** ({colors.stone-line}): the only hairline: dividers, field outlines, outlined chips.
- **Pebble** ({colors.pebble}): outlined-button borders, low-emphasis decoration (the light-theme snowflakes).
- **Sand** ({colors.sand}): secondary container, e.g. badges and quiet highlights.
- **Hearth Ink / Ink Muted** ({colors.hearth-ink}, {colors.ink-muted}): primary and secondary text; muted text is never lighter than this.
- **Night Page / Night Card / Night Raised / Night Ink** ({colors.night-page}, {colors.night-card}, {colors.night-raised}, {colors.night-ink}): the dark theme's near-blacks are tinted toward the hearth (OKLCH hue ~65, chroma ≤ 0.01), so the screen reads as a room in evening light rather than a black panel. The kiosk's dark cards use the same three. Their lightness matches plain greys, so contrast is the same. An OLED variant drops the page to true black and keeps the cards warm.

### Device glow (the "on" family)
Each kind of device has a pastel fill, a dark text tone and an icon tone; all pairs keep ≥ 4.5:1 for text and ≥ 3:1 for the icon on its disc.
- **Lamp Glow** ({colors.lamp-glow}, icon {colors.lamp-glow-icon}): lights. A coloured light tints its own card in its hue instead.
- **Warm Air** ({colors.warm-air}): heating, a thermostat calling for heat.
- **Cool Air** ({colors.cool-air}): cooling, fans, water.
- **Power Mint** ({colors.power-mint}): plugs and switches.
- **Media Lilac** ({colors.media-lilac}): speakers and TVs.
- **Motion Sea** ({colors.motion-sea}): presence and motion.

### Status
- **OK / Warning / Critical** ({colors.status-ok}, {colors.status-warning}, {colors.status-critical}): connection, batteries, alarms and leaks; dark-theme tones are lighter equivalents.
- **Unavailable** ({colors.status-unavailable}): a device that is offline or unknown. A warm grey, so it sits with the linen rather than looking clinical; 4.5:1 on a white card.

### Named Rules
**The Glow Means On Rule.** A device pastel appears only when that device is on (or needs attention). An off device is a white tile with a muted icon. Never use a glow colour as decoration.

**The Night Keeps The Pastels Rule.** In dark mode, on-tiles keep their light-mode pastels: bright cards on a near-black page are the clearest "this is on".

**The No Cold Grey Rule.** Every neutral, light or dark, leans warm (hue 60–80). A blue or green grey anywhere is a bug. Strong colour stays reserved for meaning: on, attention, the primary action.

### Sky (the light of the hour)
Behind the greeting, on the phone's header and the wall panel, a soft band fades downward in the colour of the window right now: pale cool blue in the morning, the weather alone at midday, amber in late afternoon, plum at dusk, deep blue at night (`skyLight`, `WeatherSky`). The clock sets the hour and Home Assistant's sun says whether it is already dark, so a December 17:00 is dusk. Weather mixes in (a rainy evening is a greyer amber). The band drifts with the clock and every change, a sunset included, fades over 20 seconds. Its strength is capped against the page so muted text under it keeps 4.5:1; in the light theme the deep night blue stays faint for that reason.

**The Pair Every Colour Rule.** Status colour never carries meaning alone; it always comes with an icon or words.

## Typography

**Display Font:** Atkinson Hyperlegible Next (bundled from `app/assets/fonts`, SIL OFL 1.1, weights 300–700)
**Body Font:** Atkinson Hyperlegible Next
**Label/Mono Font:** Atkinson Hyperlegible Next; monospace only for codes and certificates.

**Character:** Made for low vision: open counters and letters that cannot be mistaken for each other (I l 1, O 0, rn m), which matters for a panel read from across the room and for older family members. Headings sit at weight 600 with gentle negative tracking; body text gets a touch of positive tracking, because the face is already wide. Figures are tabular in every style. Full Serbian Latin (č ć đ š ž) and the degree sign are covered. The wall panel scales all text by 1.2; user text size up to 150 % and beyond must not break a layout. The font is never fetched at run time.

### Hierarchy
- **Display** (600, 36px, 1.22, -0.5px): greeting on the wall panel, a room's name, the thermostat's set point. The two larger display sizes (57/45px, clock and thermostat value) stay at weight 400.
- **Headline** (600, 24–32px, ~1.3, -0.2 to -0.4px): home name, big values (energy total, temperature in a card).
- **Title** (600, 14–22px, ~1.4, -0.1 to 0px): card titles, app bar, device names on tiles.
- **Body** (400, 14–16px, 1.43–1.5, 0.1px): sentences, status lines, agenda entries. Small body is 13px (line 18px, 0.15px), never 12. The home sentence uses title size at weight 400.
- **Label** (600 at 14px, 500 at 11–12px with 0.2–0.3px tracking): buttons, chips, navigation ("Podešavanja" fits one line at 360 dp), tool tiles.

### Named Rules
**The Steady Numbers Rule.** Every style carries tabular figures; a changing temperature or wattage never shifts the layout.

**The Sentence Case Rule.** Section titles and labels are written in sentence case; no uppercase eyebrows above headings.

## Layout

Width classes follow Material 3 and are defined in one place (`Breakpoints`): compact < 600px, medium < 840px, expanded < 1200px, large beyond. Compact phones get a single scrolling column with 16px side padding, cards stacked with 12–16px gaps and a bottom navigation bar (72px); from medium up the bar becomes a navigation rail and dashboard cards flow into 2 / 3 / 4 columns. Single-column forms (onboarding, settings) are capped at 560px and centred.

Wall panel (kiosk): three columns in landscape at ≥ 1100px: a 300px sidebar (tools, people, search, scenes, rooms), the flexible middle (home overview or a room's tiles) and a 380px detail column. Portrait drops the detail column into a sheet; under 720px the sidebar becomes a drawer, opened from a button top-left in a row of its own above the content. Device tiles form a grid of ~170px columns, 148px tall, 12px apart.

Spacing follows a 4px base with 8 / 12 / 16 / 24 as the working steps: 16px inside cards, 24px around the wall panel's columns, 8px between related items, 24px between groups.

## Elevation & Depth

Flat by default. Depth is tonal: white cards on a linen page (light), warm dark cards on a warm near-black page (dark). Shadows appear only as state: a selected device tile lifts slightly (Material elevation 3 with a 20 % shadow) and gains a 2px terracotta outline; floating things (snack bars, menus, dialogs) use Material's own elevation. Surface tint is always off.

### Named Rules
**The Tone Not Shadow Rule.** A card separates from the page by colour, never by a drop shadow or border at rest.

## Shapes

Soft rounded rectangles in a few deliberate sizes: cards 24px, device tiles 18px (a little squarer than cards, so controls and places read differently), fields, list items and snack bars 16px, dialogs 28px. Buttons, chips, segmented controls and navigation indicators are full pills. Icon badges on tiles are circles.

With text at 150 % or more (`largeText`) side-by-side choices and tiles stack, so words wrap between and never inside; stacked segments take a 16px box instead of the pill (`segmentStyle`).

## Components

### Buttons
Soft and certain: pills with a 52px minimum height.
- **Shape:** full pill ({rounded.pill}).
- **Primary (filled):** Hearth Terracotta with white text; one per view, for the action that moves the user forward.
- **Outlined:** Pebble border, terracotta text; the secondary choice beside a primary.
- **Text:** terracotta text in a pill hit area (min 48 × 52); inline actions like "Dodaj" or "Ceo mesec".
- **Icon buttons:** 48px targets, tooltips always set; tonal-filled for floating controls on the wall panel.

### Chips
- **Style:** pill, Card White, no border, 8 × 10px padding, label type.
- **Inside a card, sheet or dialog:** Oat instead of Card White (`CardChips`), or an unselected chip is only words on white.
- **Weekdays:** always `WeekdayPicker`, seven equal pills in one row, the chosen ones in Ember Wash with a 2px terracotta outline.
- **State:** selected chips take Ember Wash. "On now" chips take their device's glow and carry a power button at the end.

### Cards / Containers
- **Corner Style:** 24px.
- **Background:** Card White (Night Card in dark).
- **Shadow Strategy:** none; see Elevation & Depth.
- **Border:** none at rest; outlined variant only for quiet notices.
- **Internal Padding:** 16px (14–18px on the wall panel).

### Device tile (signature)
The heart of the system. A tile shows one physical device: a 48px circular icon badge, name and status at the bottom. Off: white tile, muted icon on a Stone Line disc. On, on the phone: the whole tile fills with its kind's glow. On, on the wall panel: the tile stays white with a Stone Line hairline, the badge fills with the glow's icon tone (white icon) and nothing glows around the card; the panel's tile also carries an info button top-right. Tapping the tile switches it, with progress on the badge and a 10-second Undo in a snack bar; the info button shows details. A device made of several parts wears a small layers badge with the count.

**The card shows the amount, not just on/off.** A lamp's light pools out from its icon: a dim lamp is a small warm spot, full brightness fills the card, and the pool follows the finger while brightness is dragged. A blind's card is covered from the top as far as the blind is down, with faint slats and a bottom rail; a curtain closes from both sides. On the phone the pool is a lighter tone of the tile's own glow; on the panel's plain cards it is the glow itself, kept faint (at most 16 % in dark) so text stays at 4.5:1 at its brightest point. Changes glide over 450 ms and jump with reduced motion. The layer is decoration only: the status line still says the number (`DeviceStateLayer`).

**The Switch-On Spread (the one authored motion).** When a device turns on, its colour spreads out from the icon to the card's far corner, the way a lamp fills a room: 600 ms, `Cubic(0.16, 1, 0.3, 1)`, fast out of the switch and settling at the edges. On the phone the spread carries the tile's pastel fill (`SpreadFill`); on the panel's plain card a wash of the glow spreads and lets go over 900 ms (`SpreadWash`). Turning off is a 200 ms fade, because leaving is faster than arriving. With Remove animations on (or the panel dimmed) every change is a 200 ms crossfade. No other control on the screen gets its own flourish: this is the moment.

### Quiet hour (the wall panel at rest)
When nobody has touched the panel for a while it settles into the quiet hour (`_QuietHour` in `kiosk_ambient.dart`): warm near-black (#100E0B), who is home as small avatars top-left, the weather top-right, a 200px thin clock with the chosen thing under it (next event, a list, the home sentence…), and along the bottom what is running right now as pastel labels in their kind's glow: lights on, heating with its set point, what is playing. The more lights are on, the warmer the glow rising from the bottom edge (up to 24 %). A faint line says a tap wakes the panel. Nothing on it is a button: the first tap only wakes, so a passing hand never switches anything. The whole layout drifts a few pixels each minute against burn-in. Mornings keep the day-ahead screen, nights the dim red clock, and the photo frame replaces it when chosen.

### Inputs / Fields
- **Style:** filled Card White, 16px radius, Stone Line outline.
- **Focus:** outline turns Hearth Terracotta at 2px.
- **Error / Disabled:** Material defaults with status critical.

### Navigation
Bottom bar on phones (72px, Card White, Ember Wash pill indicator, label medium at 600 without extra tracking); navigation rail with the same indicator on wide screens; on the wall panel a sidebar list where the current room is a full Hearth Terracotta pill with white text.

## Centar (the hub's web pages)

The hub (`hub/web/`) wears its own look, chosen by the owner: clear dark glass over one photograph, a mountain lake at dusk. The app keeps "The Lit Room".

- **The picture** (`background.webp`) stands still while the page scrolls, darkened towards the top where titles lie on it directly; at 60% brightness on the wall screen.
- **Glass:** panels, home cards, wall tiles and the floating bar are a tint (`--card`), a 14px blur and a rim of light (`--rim`). In Chromium the edge of the bar and of smaller panels also bends the picture (`glass.js`); large ones stay frosted, because bending is slow without a graphics card.
- **Text** is white or `--muted` on the tint, never straight on the picture without a shadow. Status colors keep their meaning, with an icon and a word.
- **Fallbacks:** less transparency asked for, or no `backdrop-filter`, gives solid panels.

## Do's and Don'ts

### Do:
- **Do** let only on devices glow; everything else stays on the warm neutral canvas.
- **Do** let a card show how much (how bright, how far down) when the device has a level, so the house reads from across the room.
- **Do** keep every touch target at 52px or more and every text pair at 4.5:1.
- **Do** use the radius scale: 24 cards, 18 tiles, 16 fields, 28 dialogs, pills for controls.
- **Do** pair every status colour with an icon or words.
- **Do** read colours from the theme (scheme roles, `statusColors`, `deviceAccents`) so an installer's accent and the dark theme carry through.

### Don't:
- **Don't** add drop shadows or borders to cards at rest.
- **Don't** hard-code the brand accent or brand name; installers replace them.
- **Don't** use emoji or Unicode glyphs as icons; use Material icons.
- **Don't** put uppercase eyebrow labels above headings.
- **Don't** let decoration (seasonal snow, confetti) cross body text or controls. The one exception: it may drift faintly behind the top of the large greeting, and is gone before the sentence below it.
