#!/usr/bin/env bash
# Runs homescan-core-cli on the demo fixture, then checks every format with a real validator:
# gltf-validator (GLB, zero errors), trimesh (OBJ + GLB bounds), ezdxf audit (DXF), resvg (SVG renders),
# CSV locale checks, exiftool (GPano XMP on a tagged JPEG), USDZ (usd-core, if present).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/tmp-out/validate"
SWIFT="${SWIFT:-$(command -v swiftx || command -v swift)}"
rm -rf "$OUT" && mkdir -p "$OUT"
cd "$ROOT/ios/Packages/HomeScanCore"
"$SWIFT" run -q homescan-core-cli all "$ROOT/shared/fixtures/demo-t2/geometry.json" "$OUT" --lang pt > "$OUT/cli.log"
"$SWIFT" run -q homescan-core-cli pano-tag "$ROOT/shared/fixtures/demo-t2/panos/spot-sala.jpg" "$OUT/sala-360.jpg" 4096 2048 >> "$OUT/cli.log"
cd "$ROOT"
[ -d tools/node_modules ] || (cd tools && npm install --no-audit --no-fund >/dev/null)
node tools/lib/validate-glb.mjs "$OUT/house.glb"
node tools/lib/validate-svg.mjs "$OUT/plan.svg" "$OUT/plan-svg.png"
python3 tools/lib/validate_formats.py "$OUT" "$ROOT/shared/fixtures/demo-t2"
echo "== exiftool GPano"
TAGS=$(exiftool -s -XMP-GPano:all "$OUT/sala-360.jpg")
echo "$TAGS"
for t in "ProjectionType *: equirectangular" "UsePanoramaViewer *: True" "FullPanoWidthPixels *: 4096" "FullPanoHeightPixels *: 2048" \
         "CroppedAreaImageWidthPixels *: 4096" "CroppedAreaImageHeightPixels *: 2048" "CroppedAreaLeftPixels *: 0" "CroppedAreaTopPixels *: 0"; do
  echo "$TAGS" | grep -Eq "$t" || { echo "FAIL: GPano tag missing: $t"; exit 1; }
done
exiftool -validate -warning -a "$OUT/sala-360.jpg" | grep -E "Warning|Validate" || true
echo "PASS: all export formats validated"
