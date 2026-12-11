---
name: TalkBuddy
description: A voice English tutor you call every day, on a road from A2 to B1.
colors:
  primary: "#82d5c8"
  on-primary: "#003731"
  primary-container: "#005048"
  on-primary-container: "#9ef2e4"
  secondary: "#b1ccc6"
  secondary-container: "#334b47"
  on-secondary-container: "#cce8e2"
  tertiary: "#adcae6"
  tertiary-container: "#2d4961"
  on-tertiary-container: "#cce5ff"
  surface: "#0e1513"
  surface-container-low: "#161d1c"
  surface-container: "#1a2120"
  surface-container-high: "#252b2a"
  surface-container-highest: "#303635"
  on-surface: "#dde4e1"
  on-surface-variant: "#bec9c6"
  outline: "#899390"
  outline-variant: "#3f4947"
  error: "#ffb4ab"
  error-container: "#93000a"
  on-error-container: "#ffdad6"
  stretch-violet: "#7c4dff"
typography:
  headline:
    fontFamily: "Roboto, sans-serif"
    fontSize: "24px"
    fontWeight: 700
    lineHeight: "32px"
  title:
    fontFamily: "Roboto, sans-serif"
    fontSize: "22px"
    fontWeight: 700
    lineHeight: "28px"
  title-small:
    fontFamily: "Roboto, sans-serif"
    fontSize: "14px"
    fontWeight: 600
    lineHeight: "20px"
    letterSpacing: "0.1px"
  body-large:
    fontFamily: "Roboto, sans-serif"
    fontSize: "16px"
    fontWeight: 400
    lineHeight: "24px"
    letterSpacing: "0.5px"
  body:
    fontFamily: "Roboto, sans-serif"
    fontSize: "14px"
    fontWeight: 400
    lineHeight: "20px"
    letterSpacing: "0.25px"
  body-small:
    fontFamily: "Roboto, sans-serif"
    fontSize: "12px"
    fontWeight: 400
    lineHeight: "16px"
    letterSpacing: "0.4px"
  label:
    fontFamily: "Roboto, sans-serif"
    fontSize: "12px"
    fontWeight: 500
    lineHeight: "16px"
    letterSpacing: "0.5px"
  label-small:
    fontFamily: "Roboto, sans-serif"
    fontSize: "11px"
    fontWeight: 500
    lineHeight: "16px"
    letterSpacing: "0.5px"
  cta:
    fontFamily: "Roboto, sans-serif"
    fontSize: "16px"
    fontWeight: 700
    lineHeight: "24px"
rounded:
  tag: "8px"
  inset: "12px"
  tile-icon: "14px"
  card: "16px"
  panel: "18px"
  stop: "20px"
  full: "999px"
spacing:
  xxs: "4px"
  xs: "8px"
  sm: "12px"
  md: "16px"
  lg: "20px"
  xl: "24px"
  xxl: "32px"
components:
  button-start:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.on-primary}"
    typography: "{typography.cta}"
    rounded: "{rounded.full}"
    height: "52px"
    width: "100%"
  today-stop:
    backgroundColor: "{colors.surface-container}"
    textColor: "{colors.on-surface}"
    rounded: "{rounded.stop}"
    padding: "16px 16px 4px"
  unit-node-today:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.on-primary}"
    typography: "{typography.title-small}"
    rounded: "{rounded.full}"
    size: "40px"
  unit-node-mastered:
    backgroundColor: "{colors.primary-container}"
    textColor: "{colors.on-primary-container}"
    rounded: "{rounded.full}"
    size: "40px"
  unit-node-upcoming:
    backgroundColor: "{colors.surface-container-high}"
    textColor: "{colors.outline}"
    typography: "{typography.title-small}"
    rounded: "{rounded.full}"
    size: "40px"
  tag-structure:
    backgroundColor: "{colors.secondary-container}"
    textColor: "{colors.on-secondary-container}"
    typography: "{typography.label}"
    rounded: "{rounded.tag}"
    padding: "5px 10px"
  tag-focus:
    textColor: "{colors.primary}"
    typography: "{typography.label}"
    rounded: "{rounded.tag}"
    padding: "5px 10px"
  phase-pill:
    backgroundColor: "{colors.primary-container}"
    textColor: "{colors.on-primary-container}"
    typography: "{typography.label}"
    rounded: "{rounded.full}"
    padding: "5px 10px"
  stretch-pill:
    backgroundColor: "{colors.stretch-violet}"
    textColor: "#ffffff"
    typography: "{typography.label-small}"
    rounded: "{rounded.full}"
    padding: "5px 9px"
  picker-compact:
    textColor: "{colors.on-surface}"
    typography: "{typography.label}"
    padding: "0 6px"
  cerebro-tile:
    textColor: "{colors.on-surface}"
    rounded: "{rounded.card}"
    padding: "12px 16px"
  cerebro-tile-icon:
    backgroundColor: "{colors.secondary-container}"
    textColor: "{colors.on-secondary-container}"
    rounded: "{rounded.tile-icon}"
    size: "44px"
  cerebro-tile-icon-highlighted:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.on-primary}"
    rounded: "{rounded.tile-icon}"
    size: "44px"
  section-card:
    backgroundColor: "{colors.surface-container-high}"
    textColor: "{colors.on-surface}"
    rounded: "{rounded.card}"
    padding: "16px"
---

# Design System: TalkBuddy

## Overview

**Creative North Star: "The Lit Stop on the Road"**

TalkBuddy is stock Material 3, seeded from a single teal (`Colors.teal`, #009688) for both themes, worn dark by default on the phone. Nothing is hand-picked: every role comes from the seed at runtime, so the app reads as a calm, low-chroma green-black room where one mint-teal voice speaks. The identity lives in two shapes, not in a custom palette: round nodes on a thin rail (the road from A2 to B1) and the breathing two-ring glow that the tutor orb and today's unit share.

Density is phone-native and quiet. On the path, one open stop carries the day's content and the other units dim to outline tones. Depth is tonal, never shadowed, apart from the tutor orb's own halo. Motion is slow and organic (a 2.2s breath) for presence and quick and plain (300ms size, 220ms fade) for structure, and all of it stops when the system asks for no animations.

The tutor screens speak English; the Cerebro core screens speak Spanish. Both share the same seed, shapes and tonal surfaces.

**Key Characteristics:**
- One teal seed, M3 tonal-spot roles, light and dark derived, never hand-tuned.
- Dark-first: surface #0e1513 with stepped surface containers for depth.
- Circles carry progress and presence: 40dp unit nodes, the 90dp tutor orb, pill buttons.
- On the unit path, one open stop; the rest stays dim.
- Breathing glow (2.2s) marks "now"; it is still under Remove animations.

## Colors

A single low-chroma teal family, with mint primary as the only bright voice and a violet reserved for the B1 stretch.

### Primary
- **Mint Teal** (primary): the "now" color. Today's node fill and glow rings, the Start pill, the A2 level label, the streak flame, the focus tag outline, "Recommended next" notes, the drill speaker icon. On light it resolves to #006a60.
- **Deep Lagoon** (primary-container): mastered node fill and border, the active call phase pill, an active call control, the highlighted Cerebro tile wash (at 45% alpha).

### Secondary
- **Sage Slate** (secondary-container): structure tags on today's stop and the default Cerebro tile icon square. Secondary text tone (secondary) labels the recap's next-task heading.

### Tertiary
- **Harbor Blue** (tertiary / tertiary-container): micro-drill state only. The orb, the phase pill and the correction-tip title switch to tertiary while a micro-drill runs.

### Stretch
- **Stretch Violet** (stretch-violet, Flutter `Colors.deepPurpleAccent`): the B1 Stretch signal and nothing else. Solid pill with white text in the call header and on the recap chip, a 14% wash with a 35% border on the stretch hint card, and the orb's accent while stretched. It is fixed across themes, deliberately outside the seed.

### Neutral
- **Night Lagoon** (surface): app background.
- **Surface steps** (surface-container-low → highest): low for the call control dock and transcript bubbles, container for today's stop, high for upcoming node fills, recap and call section cards and the offline card, highest for the road-bar track and correction cards.
- **Mist** (on-surface) for primary text; **Lichen** (on-surface-variant) for secondary lines, notes and picker hints.
- **Outline** (outline) for upcoming node numerals and the unlit streak flame; **Rail** (outline-variant) for the path rail, upcoming node rings and today's stop border.

Light theme roles come from the same seed with `Brightness.light` (surface #f4fbf8, primary #006a60, primary-container #9ef2e4, secondary-container #cce8e2, outline-variant #bec9c6). They are derived, never authored.

### Named Rules
**The One Seed Rule.** Every color except Stretch Violet is a `ColorScheme` role read through `Theme.of(context).colorScheme`. A new hex literal in a widget is a defect.

**The Mint Means Now Rule.** Primary marks the current or next action (today's node, Start, the live streak, the focus). Completed and upcoming states step down to primary-container and outline tones.

**The Violet Is Earned Rule.** Stretch Violet appears only when the tutor has raised the learner to B1 stretch. It never decorates.

## Typography

**Display Font:** Roboto (platform default, no custom family)
**Body Font:** Roboto
**Label Font:** Roboto

**Character:** One family, the stock M3 type scale, with weight doing the hierarchy. Titles and headings are pushed to 700, so a dark screen still reads at a glance and survives 1.3x font scale.

### Hierarchy
- **Headline** (700, 24/32): the unit title on today's stop and on the recap. One per screen.
- **Title** (700, 22/28): sheet titles ("Cerebro") and recap stat values.
- **Title Small** (600, 14/20; 700 to 800 on node numerals and the road labels): unit titles on closed stops, card headings, node numbers, A2 and B1.
- **Body Large** (400, 16/24): the daily drill quote, recap summary, tip sentences.
- **Body** (400, 14/20): list items, request text, transcript.
- **Body Small** (400, 12/16): notes under unit titles, "N of 12 units mastered", correction explanations.
- **Label** (500, 12/16): tags, phase pill, picker labels. **Label Small** (500, 11/16): stat captions, status pills, control captions.
- **CTA** (700, 16/24): the Start pill label only.

### Named Rules
**The Weight Not Size Rule.** Hierarchy comes from M3 roles plus weight overrides (600 to 800). Do not introduce custom font sizes outside the M3 scale, except the 16/700 Start label.

## Layout

A single scrolling column per screen inside `SafeArea`, 16dp side gutters (20dp on the recap and the call dock). The Home path is a two-column row: a 44dp rail column (40dp node, 2dp rail with 4dp vertical margin) then 12dp gap then the stop content, 16dp between stops. The road bar sits pinned above the scroll at 16/4/16/12 padding. Spacing steps are 4, 8, 12, 16, 20, 24 and 32dp; 16 is the default rhythm, 12 the inner gap, 4 to 6 the tag gap.

On open and on tap, the path scrolls only as far as needed to reveal the open stop (300ms ease-out-cubic, instant on first load and under Remove animations). Every tappable row keeps a 48dp minimum height. Text wraps rather than truncates at large font scales, except notes (2 lines) and the focus tag (1 line).

## Elevation & Depth

Flat and tonal. Depth is the surface-container ladder: background surface, then container for the one open stop, then container-high for secondary cards and container-highest for inset notes. Borders (outline-variant, 1dp) separate the open stop from the background. No widget in the tutor or Cerebro screens adds a `BoxShadow` except the tutor orb.

### Shadow Vocabulary
- **Orb halo** (accent at 35% alpha, blur 24, spread 3): the tutor orb core only. It is light emitted by the tutor, not elevation.

### Named Rules
**The Glow Is Presence Rule.** Translucent primary rings (10% and 18% alpha) mark the living thing: the tutor orb and today's node. They are not used as hover or elevation effects.

## Shapes

Circles for progress and presence (unit nodes, the orb, filled icon buttons), full pills for actions and status (Start, Send now, phase and status pills, progress track), and soft rectangles for content: 8dp tags and inset notes, 12dp correction cards, 14dp icon squares, 16dp cards, tiles and the node tap ripple, 18dp call panels, 20dp for today's stop, the largest container on screen.

## Components

### Buttons
- **Start pill (signature):** full-width filled button, primary on on-primary, stadium shape, 52dp tall, play icon at 24dp, label 16/700 "Start with {tutor}". One per Home.
- **Tonal:** `FilledButton.tonal` for secondary actions (Retry, Send now as a 999dp pill, "Your latest build").
- **Text:** `TextButton` for low-weight actions (Refresh in banners, pickers, Cancelar in dialogs).
- **Hang up:** filled circular icon button on error-container / on-error-container, 28dp icon, 16dp padding.
- **Call controls:** tonal circular icon buttons, primary-container when active, surface-container-high when idle, with a label-small caption beneath.

### Chips and Tags
- **Structure tag:** secondary-container fill, label type, 8dp corners, 10x5 padding, wraps to multiple lines.
- **Focus tag:** no fill, 1dp primary border, primary text, 14dp flag icon, single line with ellipsis, announced as "Focus: {label}".
- **Phase pill:** 999dp, primary-container (tertiary-container in micro-drill), label 700.
- **Status pill (Cerebro requests):** 999dp, label-small 700; primary-container built, tertiary-container approved or running, error-container rejected or failed, surface-container-highest otherwise.

### Cards / Containers
- **Today's stop:** surface-container, 20dp corners, 1dp outline-variant border, 16/16/16/4 padding. Holds headline title, optional "Last time" line, tags, drill quote with a 20dp speaker icon, the Start pill and the compact pickers.
- **Section card:** surface-container-high, 16dp corners (18dp in the call), 16dp padding, title-small 700 heading.
- **Inset note:** surface-container-highest, 8 to 12dp corners.
- No shadow on any card.

### Navigation
- Top app bar with the 700-weight "TalkBuddy" title and the Cerebro icon button (with an update badge "vN") as the only action. Call and recap hide the Cerebro entry. Sheets use the M3 modal bottom sheet with a drag handle.

### Unit Path (signature)
- **Rail:** 2dp line, outline-variant; primary at 60% alpha below a mastered unit.
- **Today node:** 40dp primary circle, on-primary numeral at 800, wrapped in two primary rings (10% and 18% alpha) that breathe from 1.25x to 1.40x and 1.08x to 1.14x on a 2.2s sine cycle.
- **Mastered node:** primary-container fill and border, 20dp check icon.
- **In-progress node:** surface-container-high fill, 2dp primary ring, primary numeral.
- **Upcoming node:** surface-container-high fill, 2dp outline-variant ring, outline numeral.
- **Closed stop:** title-small title (500 when pending, 600 otherwise) plus an optional body-small note ("Last time…", "Mastered", "In progress", or "Recommended next" in primary). The whole row is one button with a 16dp ripple.
- **Open/close motion:** size change 300ms ease-out-cubic plus a 220ms fade-through between closed and open content. Both drop to zero under Remove animations.

### Road Bar
- Level label (primary, 700), an 8dp full-radius progress track on surface-container-highest with a 3% minimum fill, "B1" in on-surface-variant, then a wrap row: mastered count (body-small) and the streak (16dp flame, primary when live, outline when not). Read as one semantics label.

### Compact Pickers
- Voice and model sit as text buttons centered under the Start pill: icons in primary, the model name in label type on on-surface. Voice shows icon plus chevron only; model shows a sparkle icon, name and chevron. Both open M3 `MenuAnchor` menus.

### Cerebro Sheet Tiles
- `ListTile` with 16dp shape, 12dp min vertical padding, a 44dp leading square at 14dp corners (secondary-container, or primary with on-primary when highlighted), title at 600, subtitle, and a trailing chevron in on-surface-variant. The highlighted tile (new version) washes primary-container at 45% alpha.

### Tutor Orb (signature)
- 144dp frame: 90dp radial-gradient core (accent 92% to 65%), a 112dp 12% fill halo and a 106dp 2.5dp ring that breathes or radiates, all on a 2.2s loop. The accent follows state: primary speaking, secondary thinking, tertiary micro-drill, Stretch Violet when stretched, outline idle.

## Do's and Don'ts

### Do:
- **Do** read every color from `Theme.of(context).colorScheme`; the teal seed (#009688) is the only source.
- **Do** use the 2.2s breathing two-ring glow for "now" (the orb, today's node) and nothing else.
- **Do** gate every animation on `MediaQuery.disableAnimationsOf(context)`: breathing stops, size and fade go to zero, scrolls jump.
- **Do** keep tappable rows at 48dp minimum and expose composite rows as one semantics label.
- **Do** use stadium pills for the primary call-to-action and full-radius pills for status.

### Don't:
- **Don't** add `BoxShadow` elevation to cards; depth is the surface-container ladder.
- **Don't** use Stretch Violet (#7c4dff) for anything other than the B1 stretch state.
- **Don't** introduce a custom font family or sizes outside the M3 scale.
- **Don't** hard-code hex or `Colors.*` values for new surfaces or text.
