# First build

The app was written without Xcode (Linux container): HomeScanCore and the web viewer are built and
tested; the iOS app target has been reviewed but never compiled. Expect a handful of small compile
errors on the first build — KNOWN_RISKS.md lists the likely ones with their fixes, most likely first.

## 1. Tools
```bash
brew install xcodegen node
```
Xcode 26 (iOS 26 SDK, Swift 6.2). Node 22+ is only needed to rebuild the viewer or run the checks.

## 2. Set your team (one place)
Edit `ios/Config/Base.xcconfig`:
```
DEVELOPMENT_TEAM = ABCDE12345      ← your Team ID (Xcode › Settings › Accounts)
BUNDLE_PREFIX = com.example        ← your reverse domain
```
Nothing else in the repo mentions the team or bundle prefix.

## 3. Generate and open
```bash
cd ios && xcodegen generate && open HomeScan.xcodeproj
```
The bundled viewer (`ios/HomeScan/Resources/Viewer/viewer.html`) is committed. To rebuild it after
changing `web/`:
```bash
cd web && npm ci && npm run build
```
(`postbuild` copies `dist/viewer.html` into the app.)

## 4. Simulator (no LiDAR needed)
Scheme **HomeScan**, any iPhone 17 Pro simulator, Run. In the Simulator the app uses the `Demo*`
mocks automatically: "Explore the demo home" opens the bundled T2; "New scan" plays a scripted scan
that returns the demo rooms one by one; 360° capture fills its targets by itself and uses a demo
panorama. Export every format and open the tour HTML from the Files app.
To force the mocks on a device, add `-HomeScanMockHardware` to the scheme's arguments (Edit Scheme ›
Run › Arguments; it is there, unticked).

Run the tests: ⌘U (HomeScanTests, with mocks on). Core tests also run on any Mac/Linux:
```bash
cd ios/Packages/HomeScanCore && swift test
```

## 5. Device test (iPhone 12 Pro or newer with LiDAR; 13 Pro is the reference)
1. Install from Xcode with your team. Allow the camera.
2. New scan → name "Teste" → Start scanning. Scan one room slowly with the lights on.
3. Done with this room → check the 3D preview, pick a name and floor, Keep room.
4. Add a 360° photo here → turn on the spot until all dots are filled (or Finish now after the middle
   ring) → Keep 360°.
5. Scan the next room → walk there with the phone up → scan → Keep room. Watch for "Joining rooms".
6. Finish for now → Project view: the dollhouse should show both rooms joined, the 360° disc in the
   first room. Tap the disc (the Dive), look around, Plan tab.
7. Export → defaults → Export → Share → AirDrop to a Mac. Open the tour HTML with Wi‑Fi off.
8. Kill the app, reopen, Continue scanning: it should say "Finding where you left off" and resume.

## 6. Field test (a real flat)
- Lights on, blinds up, every interior door open. Start in the room with the most light.
- Walk each room along the walls at arm's length, phone upright, slowly. Doorways: point through them.
- Between rooms, keep the phone up and pointing ahead. Don't cover the camera.
- 360° photos from where a buyer would stand (living room first), turning the phone around itself.
- Measure 2–3 rooms with a laser meter and compare (≈ 2–5 % is normal; RoomPlan measures inner faces).
- If the iPhone gets warm, finish the room and let it rest. Note any "Rooms placed side by side".

## 7. Top 10 known risks
See KNOWN_RISKS.md for all of them with `file:line`, symptom and fix.

<!-- top10:start -->
1. **50 %** `ExportService.swift:129` (and other plain data types used off the main actor, e.g. `CaptureTypes.swift:45`) — Swift 6.2 with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` infers `@MainActor` on app types. *Fix:* Add `nonisolated` to the type or member the compiler names (`nonisolated struct …`, `nonisolated static let …`).
2. **45 %** `RoomPlanBridge.swift:222` — The delegate proxy fails to conform: "main actor‑isolated instance method … cannot satisfy nonisolated requirement", or the reverse, depending on how the iOS 26 SDK annotates `RoomCaptureSessionDelegate`. *Fix:* If the SDK marks the protocols `@MainActor`, drop `nonisolated` from the delegate methods and the `Task { @MainActor … }` hops.
3. **40 %** `RoomPlanBridge.swift:292` — `room.sections` / `section.label` not found, or the label cases are named differently (`.livingRoom`, `.diningRoom`). *Fix:* Return `nil` from `sectionKind`; the name chips still work.
4. **35 %** `RoomPlanBridge.swift:277` — Floor outlines appear rotated or shifted by the room's own transform in the plan (`polygonCorners` already in world space, or in a different local frame). *Fix:* Drop the `floor.transform *` multiply, or swap to `(c.x, -c.y)`.
5. **30 %** `RoomPlanBridge.swift:115` — `export(to:exportOptions:)` on `CapturedStructure` rejects `.parametric`, or the merge throws for rooms captured in one session. *Fix:* Use `.mesh` or `try structure.export(to: url)`.
6. **30 %** `RoomPlanBridge.swift:57` — `RoomCaptureView(frame:arSession:)` missing or the shared‑session init has a different label. *Fix:* Use `RoomCaptureView(frame:)` and read `roomView.captureSession.arSession`, keeping that session for the whole house (DECISIONS: one session).
7. **25 %** `ios/project.yml:81` — XcodeGen rejects `link: false` on a package dependency of the test target, or the tests link HomeScanCore twice ("duplicate symbols"). *Fix:* Remove `link: false` and the HomeScanCore dependency from HomeScanTests (it gets Core through the app's `@testable import HomeScan` re‑export), or keep it and drop it from the app.
8. **25 %** `ios/project.yml:8` — XcodeGen ignores `localizationLanguages` (older XcodeGen) so pt‑PT is missing from Known Regions and the app shows English on a Portuguese iPhone. *Fix:* Add `knownRegions: [en, pt-PT, Base]` under `options`, or add Portuguese (Portugal) in Project › Info › Localizations.
9. **20 %** `SpotCaptureEngine.swift:164` — The equirect stitch looks smeared or rotated 90° on device (sensor orientation assumptions in `screenRight`/`screenUp`, `focalPixels`). *Fix:* Compare a stitched panorama of a doorway with the dollhouse: if rotated, swap the camera axes in `screenRight`/`screenUp` (see COORDINATES.md › Camera).
10. **20 %** `RoomPlanBridge.swift:164` — Locking exposure on `configurableCaptureDeviceForPrimaryCamera` throws or is ignored while RoomPlan owns the session. *Fix:* Harmless if ignored (logged).
<!-- top10:end -->
