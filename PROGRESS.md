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
- [ ] HTML prototypes of every key screen (EN + pt-PT), screenshots, 3 critique rounds (1 by design-critic subagent)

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
- [ ] project.yml, Base.xcconfig, Info.plist keys, PrivacyInfo, xcstrings
- [ ] Brand, DesignSystem + Component Gallery
- [ ] SwiftData models, ProjectStore (files on disk)
- [ ] Viewer bridge (WKWebView)

## M6 iOS screens
- [ ] 1 Welcome + device check
- [ ] 2 Projects (full + empty)
- [ ] 3 New scan
- [ ] 4 Room scanning
- [ ] 5 Room review
- [ ] 6 Spot capture
- [ ] 7 Relocalisation
- [ ] 8 Project view
- [ ] 9 Export sheet
- [ ] 10 Settings

## M7 Capture integration
- [ ] LiveRoomScanner + RoomPlanConverter, StructureMerger + fallback
- [ ] KeyframeRecorder, WorldMapStore
- [ ] SpotCaptureEngine (targets, auto-capture, drift, exposure, face blur, stitch), mocks

## M8 Export integration
- [ ] USDZ, PDF/PNG plans, 360° JPEG + GPano, tour HTML builder, zip, share/save, Quick Look

## M9 Polish
- [ ] Accessibility, full pt-PT pass, privacy manifest, performance

## M10 Blind-build verification
- [ ] check-consistency.sh passes
- [ ] compiler-review subagent pass(es) done, findings fixed
- [ ] KNOWN_RISKS.md sorted by likelihood
- [ ] FIRST_BUILD.md, README.md, AGENT_TEST.md
- [ ] Final report
