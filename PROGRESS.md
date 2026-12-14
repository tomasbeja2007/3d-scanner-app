# Progress

"Continue from PROGRESS.md": pick the first unticked box, read CLAUDE.md first.

## M0 Setup
- [x] Toolchains (Swift 6.2 via `swiftx`, Node 22, Python validators, exiftool, rsvg)
- [x] Skills (see DECISIONS.md for what was installed/skipped)
- [x] Repo skeleton, CLAUDE.md, PROGRESS.md, DECISIONS.md, KNOWN_RISKS.md, COORDINATES.md

## M1 Visual target
- [x] DESIGN.md
- [x] shared/tokens.json → gen-tokens.mjs → DesignTokens.swift + tokens.css
- [x] contrast.mjs (WCAG AA) passes
- [x] App icon SVG (≥3 render/look/iterate rounds), light/dark/tinted 1024 PNGs
- [x] Illustrations (empty state, welcome, tips do/don't, export format icons)
- [x] HTML prototypes of every key screen (EN + pt-PT), screenshots, 3 critique rounds (1 by design-critic subagent) — design/prototype, design/screenshots/prototype (tools/shoot-prototypes.mjs)

## M2 Fixture and Core
- [x] tools/gen-fixture.mjs → shared/fixtures/demo-t2 (geometry, tour-data, 4 panos, calibration pano, demo.usdz)
- [x] shared/tour-data.schema.json
- [x] Core: Math, Model, TourData, PolygonMath, WallSegmenter, FloorClustering, Tipologia/AreaSummary
- [x] Core: HouseMeshBuilder, writers (GLB, OBJ/MTL, FloorPlanLayout, SVG, DXF, CSV, Nerfstudio)
- [x] Core: panoramas (CaptureTargetPlanner, EquirectProjection, EquirectStitcher, CoverageAnalyzer), GPano XMP
- [x] Core: KeyframeSelector, ExportPlanner
- [x] homescan-core-cli
- [x] Swift Testing suite incl. all 7.2 edge cases

## M3 Export formats validated (43 Core tests pass; validate-exports.sh PASS)
- [x] tools/validate-exports.sh: gltf-validator 0 errors, trimesh OBJ/GLB bounds, ezdxf audit, resvg SVG, CSV locales, Nerfstudio golden, exiftool GPano

## M4 Offline viewer
_Done: 51 vitest (incl. cross-check of segments + plan layout against Core's plan.svg), 16 Playwright e2e (modes, Dive timing, reduced motion, calibration, zero network, size, bridge, no-WebGL), screenshots in design/screenshots/viewer/._
- [x] Dollhouse
- [x] Planta
- [x] 360°
- [x] The Dive
- [x] Contact card + rooms drawer
- [x] i18n PT/EN
- [x] Single-file build + data injection marker
- [x] Playwright: screenshots, calibration test, zero-network test, size check (< 15 MB)

## M5 iOS foundation
_Written blind (no Xcode here); reviewed by a cold compiler-review subagent, see M10._
- [x] project.yml, Base.xcconfig, Info.plist keys, PrivacyInfo, xcstrings
- [x] Brand, DesignSystem + Component Gallery
- [x] SwiftData models, ProjectStore (files on disk)
- [x] Viewer bridge (WKWebView)

## M6 iOS screens
- [x] 1 Welcome + device check
- [x] 2 Projects (full + empty)
- [x] 3 New scan
- [x] 4 Room scanning
- [x] 5 Room review
- [x] 6 Spot capture
- [x] 7 Relocalisation
- [x] 8 Project view
- [x] 9 Export sheet
- [x] 10 Settings

## M7 Capture integration
- [x] LiveRoomScanner + RoomPlanConverter, StructureMerger + fallback
- [x] KeyframeRecorder, WorldMapStore
- [x] SpotCaptureEngine (targets, auto-capture, drift, exposure, face blur, stitch), mocks

## M8 Export integration
- [x] USDZ, PDF/PNG plans, 360° JPEG + GPano, tour HTML builder, zip, share/save, Quick Look

## M9 Polish
- [x] Accessibility: icon-only buttons labelled, headers marked, Reduce Motion respected (celebration, Dive), Dynamic Type text styles
- [x] Full pt-PT pass (223 app strings + 24 debug-only; `check-translations.mjs` clean), privacy manifest (no tracking, no collected data)
- [x] Performance: geometry cached per project in `ProjectStore` (was decoded on every view read during capture)
- [x] Design critique: 3 rounds (2 own + 1 fresh design-critic subagent, 6.5/10 → fixes applied, prototypes re-shot)
- [ ] Viewer on small phones (critique item 18: footer safe area, 360° header scrim, clipped room labels): deferred, see DECISIONS

## M10 Blind-build verification
- [x] check-consistency.sh passes
- [x] compiler-review subagent pass done (4 confirmed errors, 2 likely errors, 1 bundle bug, 5 runtime issues), all fixed; fix patterns re-type-checked with swiftc 6.2 `-default-isolation MainActor`
- [x] KNOWN_RISKS.md sorted by likelihood (22 rows, checked by tools/lib/check-risks-sorted.mjs)
- [x] FIRST_BUILD.md (with top 10 risks), README.md, AGENT_TEST.md
- [x] Final report
