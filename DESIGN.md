# Home Scan — design

**"An architect's lightbox at night."** Deep graphite surfaces, crisp white linework, and **one electric
accent** (`accent #3DF2C6`, "Signal") that always means *measured · live · tappable*. Mono digits,
hairline rules, generous negative space. The camera feed and the 3D model are the heroes; the chrome
is quiet glass.

- The app is **dark‑only** (`.preferredColorScheme(.dark)` at the root). Exported floor plans (PDF,
  PNG, SVG) are **light**, for printing. The offline tour is **dark**.
- Visual spec for every screen: `design/prototype/index.html?screen=<id>&lang=<en|pt>` at 393×852,
  screenshots in `design/renders/`. SwiftUI must match them.

## Tokens
Source: `shared/tokens.json` (generated to Swift/CSS/TS by `tools/gen-tokens.mjs`).

| Role | Token |
|---|---|
| Screen | `bg.base` |
| Grouped section | `bg.raised` |
| Card | `bg.card` + 1 px `line.hairline` border |
| Sheet / pressed | `bg.elevated` |
| Inputs / outlines | `line.strong` |
| Text | `text.primary` / `text.secondary` / `text.tertiary` (tertiary **never** on `bg.elevated`: 4.1:1) |
| Accent | primary buttons, live dots, spot discs, selected chips (`accent.dim` fill + accent text) |
| Warn / danger | drift, thermal, storage / destructive, errors |

**One accent per screen.** If a screen has a primary button, chips use `accent.dim` fills, not solid accent.

## Type
| Style | Size/line | Font |
|---|---|---|
| display | 34/40 bold | Space Grotesk (fallback: system bold) |
| title1 | 28/34 bold | Space Grotesk |
| title2 | 22/28 semibold | SF Pro |
| headline | 17 semibold | SF Pro |
| body | 17 | SF Pro |
| subhead | 15 | SF Pro |
| footnote | 13 | SF Pro |
| caption | 12 | SF Pro |
| metric | 28/32 medium, monospaced digits | Space Grotesk |

All Dynamic Type via `relativeTo:`. Numbers that measure use `.monospacedDigit()` and `FormatStyle`
("74,8 m²" in pt‑PT). Approximate values carry "≈".

## Layout
- 4‑pt scale: 4, 8, 12, 16, 20, 24, 32, 40, 56. Screen margins 20.
- Radii, one per role: cards 20 · buttons 16 · chips capsule · thumbnails 12 · sheets 28.
- Shadows: none on cards (hairline borders instead). Glass elements may use a soft 24 pt blur shadow
  at 35% black — never a harsh black shadow.

## Components (`ios/HomeScan/DesignSystem/`, all in DEBUG ▸ Component Gallery)
HSButton (primary / secondary / ghost / destructive, loading state) · HSCard · StatusChip · SelectChip ·
MaterialSwatchChip · MetricTile · ProgressRing · InstructionToast · HUDCapsule · TargetDot · ViewerView ·
ProjectCard · EmptyState · SectionHeader · SettingsRow · ExportFormatRow · Toast · SkeletonShimmer.

- **HSButton primary**: accent fill, `onAccent` label, 52 pt tall, radius 16. Pressed → `accent.pressed`.
  Loading → ProgressRing replaces the label, width kept.
- **Secondary**: `bg.elevated` fill, `text.primary` label, hairline border. **Ghost**: text only, `text.secondary`.
  **Destructive**: `danger` label on `bg.elevated`.
- **HUDCapsule / floating Scan button**: iOS 26 `.glassEffect()`; with Reduce Transparency → `bg.elevated`.
- **StatusChip**: capsule, caption semibold. "Scanning" = warn dot + text; "Ready" = accent dot + text.
- **SelectChip**: capsule, 36 pt tall, `bg.elevated` → selected `accent.dim` fill + accent label + accent 1 px border.
- **MetricTile**: metric digits on top, caption label below, left aligned.
- **ProgressRing**: 3 pt accent stroke on `line.hairline` track, mono count in the middle ("18 / 29").

## Illustrations (no mascot)
One line‑art language: 2 px strokes in `text.primary` at 85%, isometric 30°, accent used once
(a scan plane or a dot). Files in `design/svg/`: `icon.svg` (+ dark/tinted), `empty-state.svg`,
`welcome.svg`, `tip-do.svg`, `tip-dont.svg`, `format-*.svg`.

## App icon
Dark graphite squircle; an **isometric cutaway room** (floor + two walls + a door gap) in white
linework; one **accent scan plane** sweeping diagonally through it and a small glowing accent dot.
Must read at 60 px. Variants: light, dark, tinted (1024, `AppIcon` appearances).

## Motion & haptics
- Springs: `.snappy(0.3)` chips · `.smooth(0.45)` cards and sheets · `.bouncy(0.5, extraBounce 0.08)`
  only for "Room done" and "Export complete".
- Haptics: target captured → light impact · room done → success · drift → warning · chip → selection ·
  export complete → success.
- Reduce Motion: springs become 0.2 s fades. Reduce Transparency: glass becomes `bg.elevated`.

### Signature moment: "The Dive"
Tapping a 360° spot disc in the dollhouse flies the camera along a smooth arc to the spot at eye height
(1.55 m) over **900 ms, ease‑in‑out cubic**. Walls fade, FOV 50° → 75°, the panorama fades in over the
last **350 ms**. "Rise" reverses it. Reduce Motion / `prefers-reduced-motion` → 200 ms crossfade.

## Voice
Short, calm, competent, a little warm. Sentence case. No exclamation marks. pt‑PT uses informal "tu"
("Toca", "Abre", "Aponta"). Never blame the user; always say what to do next.
Examples: "Room done. 14,2 m², nice and square." · "Turn around the phone, not around the room." ·
"Lights on, blinds up. The camera loves a bright room." · "Exported. 6 files ready to share." ·
"That room didn't come out right. Scan it once more?"

## Things that look cheap (don't)
Default `List`/`Form` styling on visible screens · system blue · harsh black shadows · bare "No items"
states · inconsistent radii · more than one accent per screen · gradient overload · spinners where
progress is possible · raw numbers without units · English leaking into pt‑PT · Brazilian words
("você", "tela", "celular", "arquivo", "baixar") · emoji in UI.
