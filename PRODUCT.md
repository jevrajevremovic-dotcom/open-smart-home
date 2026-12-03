# Product

<!-- impeccable:product-schema 1 -->

## Platform

android

## Users

Primary: household members (ukućani) running their home day to day from an Android phone and from a wall-mounted Android tablet in kiosk mode that the whole family shares, including older people and children.

Secondary: installers who set the app up for clients (provisioning, service screen, branded builds, overview of several homes).

## Product Purpose

Open Smart Home is the everyday interface to a home run by a local Home Assistant server: lights, climate, blinds, locks, alarm, cameras, media, energy and automations, from phone or wall panel. Home Assistant does all device communication (Zigbee, Z-Wave, Matter, Thread, Wi-Fi, MQTT); the app is the face of it. Success is a household that uses the wall panel and phone instead of Home Assistant's own UI, and an installer who can hand over a home with confidence.

## Positioning

Local-first and open source: no cloud account, no home data leaving the house, Home Assistant as the only backend. Built for a family on a shared wall panel as much as for one person on a phone, with installer tooling (branding, provisioning, device-owner kiosk) included rather than bolted on.

## Operating Context

- Android phones and tablets (7.0+); the wall tablet runs as a managed kiosk (device owner) with PIN-gated exit and critical actions.
- Web build hosted from Home Assistant (`/local/opensmarthome/`) exists with the same look; it is secondary to Android.
- iOS code exists but is not built or tested and is not part of releases.
- Connects over local network, optionally a remote address (Nabu Casa, HTTPS domain, Tailscale).
- Mock mode (demo home) for development and screenshots.

## Capabilities and Constraints

- Flutter app in `app/` (Riverpod, go_router); charts are hand-drawn with `CustomPainter`, dependencies added only with a concrete role.
- All communication is local through Home Assistant; no cloud services, no accounts, no home data sent outside the house.
- Every user-facing string exists in Serbian (Latin) and English (ARB + gen-l10n).
- Installer branding: name, accent colour, logo and support contact are replaceable at build time (`tool/build_brand.sh`); design must not hard-code the brand.
- Critical actions (unlocking, alarm) require confirmation, biometrics or a personal PIN.

## Brand Commitments

- Name: Open Smart Home (replaceable per installer brand).
- Existing app icon/assets in `app/assets/brand` and `app/assets/branding`.

## Evidence on Hand

- Screenshots from the built-in demo home: `docs/screenshots/` (phone home, rooms, room, tablet kiosk, tablet "Još").
- Two-week trial on a wall tablet and phones before 1.0; releases on GitHub Releases (current 1.1.0).
- No testimonials, user counts or press exist; do not invent them.

## Product Principles

1. Local and private by default: nothing leaves the house unless the user opts in.
2. The wall panel is for everyone in the household, so the obvious action must be obvious to a child or a grandparent.
3. Safety-critical controls are deliberate: confirm before unlocking or disarming.
4. Home Assistant stays the source of truth; the app never becomes a second system to configure.
5. Installers can make it theirs without forking.

## Accessibility & Inclusion

Older people and children are core users, not an edge case: simple mode (up to 8 large buttons), large text up to 150 %+, screen reader labels and adequate touch targets are required on every screen.
