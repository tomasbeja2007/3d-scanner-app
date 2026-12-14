# Home Scan — rules for every session

Prototype: an iPhone Pro scans a flat room by room (RoomPlan + LiDAR), adds 360° spots, and exports
a dollhouse 3D model, floor plans with m², and an offline HTML tour. **Everything on the phone.**
No accounts, login, server, backend, paywall, StoreKit, subscriptions, analytics. Don't add them.

Resume with: read `PROGRESS.md`, then `DECISIONS.md`, `KNOWN_RISKS.md`, `COORDINATES.md`, `DESIGN.md`.

## Stack (fixed)
- iOS 26 minimum, SwiftUI, Swift 6 language mode, **MainActor default isolation**, approachable
  concurrency, `@Observable`, SwiftData. **Zero third‑party dependencies.** XcodeGen `ios/project.yml`.
- Team ID + bundle prefix live only in `ios/Config/Base.xcconfig`.
- `ios/Packages/HomeScanCore`: plain Swift package, **Foundation only** (no simd, ARKit, UIKit,
  CoreGraphics). Must build and test on Linux. Own `Vec2`/`Vec3`/`Quat`/`Mat4`.
- Everything downstream of capture uses **Core types**. Only the live scanner, the merger and the USDZ
  export touch RoomPlan.
- Offline viewer `web/`: Vite + strict TypeScript + three.js (pinned) → **one self‑contained HTML file**.
  No network at runtime (no CDN, no web fonts, no analytics).
- Swift toolchain in this container: `swiftx` (Swift 6.2 in a chroot at `/opt/swiftroot`).

## Coordinates (full spec in COORDINATES.md)
- World = ARKit world: right‑handed, +Y up, metres. three.js and glTF use it as is. No axis swaps.
- Core `Vec2` in plan geometry = world **(x, z)**. DXF: `plan_y = -world.z`. SVG/PDF: `svg_y = world.z`.
- Camera: +X right, +Y up, −Z forward (sensor landscape‑right).
- Equirect: `λ = atan2(d.x, −d.z)`, `φ = asin(d.y)`, `u = (λ/2π + 0.5)W`, `v = (0.5 − φ/π)H`.
  Panoramas are stored in world orientation.
- Opening `offset` = distance from wall `start` to the opening **centre**.

## RoomPlan hard rules
One `ARSession` + one `RoomCaptureView` for the whole house · end rooms with
`stop(pauseARSession: false)` · `shouldPresent` returns false · persist each `CapturedRoom` JSON ·
merge with `StructureBuilder` per piso, fall back to raw union · never retain `ARFrame`s · no second
ARView/RealityView on the session · interruptions → relocalisation with the last `ARWorldMap` ·
Simulator/`-HomeScanMockHardware` → `Demo*` mocks.

## Design tokens
Source of truth `shared/tokens.json` → `node tools/gen-tokens.mjs` → `DesignTokens.swift` + `web/src/ui/tokens.css`
(+ `design/prototype/tokens.css`). Never hand‑edit generated files. Dark‑only app; exported plans are light.
One accent `#3DF2C6` per screen. Radii: card 20 · button 16 · chip capsule · thumb 12. 4‑pt spacing, margins 20.
Display font Space Grotesk; UI SF Pro; viewer Inter + JetBrains Mono (embedded).

## Copy
EN + **pt‑PT** (never Brazilian: no "você", "tela", "celular", "arquivo", "baixar"). Informal "tu".
Sentence case, no exclamation marks, no emoji in UI. Approximate numbers carry "≈". Numbers via
`FormatStyle` (never concatenate). Never blame the user; say what to do next.

## Hard rules
- No default `List`/`Form` styling on visible screens. No system blue. No `print(` in release paths.
- Uncertain iOS APIs live in one small file behind a protocol + an entry in `KNOWN_RISKS.md`.
- Log every judgment call in `DECISIONS.md` (one line, with a reason).
- Checks that must pass: `tools/check-consistency.sh`, `tools/validate-exports.sh`,
  `node tools/check-translations.mjs`, `node tools/contrast.mjs`, `swiftx test` (Core), `npm test` + e2e (web).
