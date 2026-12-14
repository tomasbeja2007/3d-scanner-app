"""OBJ/GLB bounds (trimesh), DXF audit (ezdxf), CSV locale checks, demo USDZ (usd-core) — exits non-zero on failure."""
import json, sys, csv, io, pathlib
import numpy as np, trimesh, ezdxf
from ezdxf import recover

out, fixture = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
geo = json.loads((fixture / "geometry.json").read_text())
fail = []

# Expected world bounds from the geometry (walls extend by half thickness at their ends).
xs, zs = [], []
for r in geo["rooms"]:
    for w in r["walls"]:
        for p in (w["start"], w["end"]):
            xs += [p[0] - w["thickness"], p[0] + w["thickness"]]; zs += [p[1] - w["thickness"], p[1] + w["thickness"]]
exp_min, exp_max = np.array([min(xs), 0, min(zs)]), np.array([max(xs), 2.6, max(zs)])

print("== trimesh")
for name in ("house.obj", "house.glb"):
    m = trimesh.load(out / name, force="mesh")
    lo, hi = m.bounds
    ok = np.all(lo >= exp_min - 0.05) and np.all(hi <= exp_max + 0.05) and abs(hi[1] - 2.6) < 1e-3 and abs(lo[1]) < 1e-3
    print(f"  {name}: {len(m.vertices)} vertices, {len(m.faces)} faces, bounds {np.round(lo, 3)} → {np.round(hi, 3)} {'OK' if ok else 'BAD'}")
    if not ok: fail.append(f"{name} bounds")
    size = hi - lo
    if not (9 < size[0] < 11 and 9 < size[2] < 11): fail.append(f"{name} size {size}")

print("== ezdxf audit")
doc, auditor = recover.readfile(str(out / "plan.dxf"))
print(f"  dxfversion {doc.dxfversion}, {len(doc.modelspace())} entities, {len(auditor.errors)} errors, {len(auditor.fixes)} fixes")
for e in auditor.errors: print("  error:", e.message)
if auditor.has_errors: fail.append("dxf audit errors")
if doc.dxfversion != "AC1009": fail.append("dxf not R12")
layers = {e.dxf.layer for e in doc.modelspace()}
for l in ("WALLS", "DOORS", "WINDOWS", "ROOM_NAMES", "AREAS"):
    if l not in layers: fail.append(f"dxf layer {l} empty")
texts = [e.dxf.text for e in doc.modelspace().query("TEXT")]
if "Casa de banho" not in texts or not any("Área útil" in t for t in texts): fail.append("dxf text encoding")
# North is up: Sala (world z ≈ 0..-4.6) must be below Quarto (z ≈ -4.7..-8.2) in DXF y.
ypos = {e.dxf.text: e.dxf.insert.y for e in doc.modelspace().query("TEXT")}
if not ypos.get("Sala", 0) < ypos.get("Quarto", 0): fail.append("dxf orientation (plan_y = -world.z)")

print("== CSV")
pt = (out / "rooms-pt.csv").read_bytes().decode("utf-8-sig"); en = (out / "rooms-en.csv").read_bytes().decode("utf-8-sig")
rpt = list(csv.reader(io.StringIO(pt), delimiter=";")); ren = list(csv.reader(io.StringIO(en), delimiter=","))
print(f"  pt: {rpt[1]}\n  en: {ren[1]}")
if len(rpt) != 8 or len(ren) != 8 or any(len(r) != 6 for r in rpt + ren): fail.append("csv shape")
if "," not in rpt[1][2] or "." not in ren[1][2]: fail.append("csv decimals")
tot = sum(float(r[2].replace(",", ".")) for r in rpt[1:] if r[5] == "não")
if not 70 < tot < 78: fail.append(f"csv interior total {tot}")

usdz = fixture / "demo.usdz"
if usdz.exists():
    print("== USDZ (usd-core)")
    from pxr import Usd, UsdGeom, UsdUtils
    stage = Usd.Stage.Open(str(usdz))
    meshes = [p for p in stage.Traverse() if p.IsA(UsdGeom.Mesh)]
    print(f"  {len(meshes)} meshes, upAxis {UsdGeom.GetStageUpAxis(stage)}, metersPerUnit {UsdGeom.GetStageMetersPerUnit(stage)}")
    errs = []
    try:  # USD ≥ 24.08: UsdValidation framework (all registered validators, errors only)
        from pxr import UsdValidation
        reg = UsdValidation.ValidationRegistry()
        ctx = UsdValidation.ValidationContext(reg.GetOrLoadAllValidators())
        for e in ctx.Validate(stage):
            if e.GetType() == UsdValidation.ValidationErrorType.Error: errs.append(e.GetMessage())
        print(f"  UsdValidation: {len(errs)} errors")
    except ImportError:
        checker = UsdUtils.ComplianceChecker(arkit=True)
        checker.CheckCompliance(str(usdz))
        errs = checker.GetErrors() + checker.GetFailedChecks()
    for e in errs: print("  usd:", e)
    if errs: fail.append("usdz validation")
    if not meshes: fail.append("usdz empty")

if fail:
    print("FAIL:", "; ".join(fail)); sys.exit(1)
print("  formats OK")
