# Coordinates — everything obeys this file

## World
- **ARKit world**: right‑handed, **+Y up**, metres. Heading is arbitrary but consistent within one
  project (one long‑lived `ARSession` for the whole house).
- **three.js** and **glTF 2.0** use exactly the same convention (right‑handed, Y up, metres).
  **No axis swaps anywhere in 3D.** GLB/OBJ/USDZ vertices = world coordinates.

## Plan geometry in Core
- Core stores walls, floor polygons and opening positions in the horizontal plane as `Vec2(x, y)`
  where **`Vec2.x = world.x` and `Vec2.y = world.z`**. Heights are separate scalars (`baseY`, `height`, `floorY`).
- A wall runs from `start` to `end` (plan points). Its local axis `t = normalize(end − start)`.
- An opening's **`offset` is the distance from the wall's `start` to the opening's centre**, measured along `t`.
  `sill` is the height of the opening's bottom above the wall base; `height` is the opening's own height.
- Object `center` is a world `Vec3`; `size` = (width along local X, height, depth along local Z);
  `yaw` = rotation about +Y in radians, right‑handed (counter‑clockwise seen from above, +Y toward the eye).

## Camera
- ARKit camera axes: **+X right, +Y up, −Z forward**, in **sensor (landscape‑right) orientation**.
- Pixel `(u right, v down)` with intrinsics `fx, fy, cx, cy`:
  `ray_cam = normalize(((u − cx)/fx, −(v − cy)/fy, −1))` → `ray_world = R(camera.transform) · ray_cam`.
- Nerfstudio `transforms.json`: write `camera.transform` (camera‑to‑world, column‑major in ARKit,
  emitted row‑major as a 4×4 array of rows) **as is** — ARKit's camera axes equal the OpenGL/Nerfstudio convention.

## Equirectangular panoramas
- Direction `d` (unit, world) → longitude **`λ = atan2(d.x, −d.z)`** (0 looks along world −Z, +π/2 looks along +X),
  latitude **`φ = asin(d.y)`**.
- Pixel: **`u = (λ/2π + 0.5)·W`**, **`v = (0.5 − φ/π)·H`**. The image centre looks along −Z; the top row is +Y.
- Inverse: `λ = (u/W − 0.5)·2π`, `φ = (0.5 − v/H)·π`, `d = (cos φ sin λ, sin φ, −cos φ cos λ)`.
- Panoramas are stored in **world orientation**, so hotspot directions line up across spots.
- In three.js the 360° sphere uses a custom shader that applies exactly this formula to the world‑space
  view direction (no reliance on three's `SphereGeometry` UVs). Textures: `LinearFilter`, no mipmaps (no seam).

## 2D plans (top view)
- **DXF / CAD (y up):** `plan_x = world.x`, `plan_y = −world.z`. Units: metres (R12 has no units header; the title text says "Units: metres").
- **SVG and PDF (y down):** `svg_x = world.x`, `svg_y = world.z` (then scaled/translated to the page).
- Both give the same picture: north (world −Z) is up on the page.

## Calibration pano (fixture)
- Red at −Z, green at +X, blue at +Y, yellow at +Z (−X magenta, −Y dark grey).
- Playwright points the viewer's 360° camera along each axis and asserts the centre pixel colour.

## Spots
- Spot position = mean camera position during capture, **projected to the room's floor Y** (`y = floorY`).
- Viewers place the eye at `floorY + 1.55 m`.

## On device
- DEBUG ▸ "Show coordinate overlay" projects the world axes (X red, Y green, Z blue, 1 m) and the scanned
  walls onto the live camera. FIRST_BUILD.md tells you to check it once: the overlay walls must sit on
  the real walls, and +Y must point up.
