# Home Scan (prototype)

Scan a flat room by room with an iPhone Pro (RoomPlan + LiDAR), add 360° photos, and export a
dollhouse 3D model, floor plans with m², and an offline HTML tour. Made for Portuguese estate agents.
**Everything runs on the phone**: no account, server, backend, payments or analytics.

| | |
|---|---|
| `ios/` | SwiftUI app (iOS 26, Swift 6, MainActor by default, SwiftData), XcodeGen `project.yml` |
| `ios/Packages/HomeScanCore` | Foundation‑only Swift package: geometry, plan layout, writers (GLB, OBJ, DXF, SVG, CSV, Nerfstudio), panorama planning and stitching, tour data. Builds and tests on Linux |
| `web/` | Offline tour viewer (Vite + strict TypeScript + three.js) → one self‑contained `viewer.html` |
| `shared/` | Design tokens, tour‑data schema, the demo T2 fixture |
| `tools/` | Generators (tokens, fixture, string catalogs) and checks (consistency, translations, contrast, export validation) |
| `design/` | DESIGN.md assets: SVG art, renders, HTML prototypes of every iOS screen, screenshots |

Start with **FIRST_BUILD.md** to run it. Rules for contributors (and agents): **CLAUDE.md**.
Status: **PROGRESS.md**. Why things are the way they are: **DECISIONS.md**. What might break on a real
device: **KNOWN_RISKS.md**. Axes and formulas: **COORDINATES.md**. Visual system: **DESIGN.md**.
Testing with real agents: **AGENT_TEST.md**.

## Checks
```bash
tools/check-consistency.sh
```
```bash
tools/validate-exports.sh
```
```bash
node tools/check-translations.mjs
```
```bash
node tools/contrast.mjs
```
```bash
cd ios/Packages/HomeScanCore && swift test
```
```bash
cd web && npm ci && npm run build && npm test && npm run e2e
```

## Exports
Offline tour (one HTML file, ≈ 8–15 MB, opens in any browser with no network) · floor plan PDF (A4,
1:100, one page per piso) · floor plan PNG · USDZ (RoomPlan's own model) · GLB · OBJ+MTL · DXF ·
SVG · 360° JPEGs with GPano metadata · rooms CSV · RoomPlan JSON · capture zip for 3D reconstruction
(Nerfstudio `transforms.json`). More than three files are shared as one zip. Every tour export also
writes a self‑contained `tour/` package (index.html + tour‑data.json + panos/) for a future hosted step.
