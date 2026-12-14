#!/usr/bin/env python3
"""Builds the demo fixture's USDZ from the Core GLB (usd-core). Y-up, metres, one Xform per room,
one Mesh per material role with a UsdPreviewSurface. On device the app uses RoomPlan's own USDZ export;
this file is only the demo/Simulator stand-in."""
import sys, pathlib, re, tempfile
import numpy as np, trimesh
from pxr import Usd, UsdGeom, UsdShade, Sdf, Gf, Vt, UsdUtils

glb, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
scene = trimesh.load(glb, force="scene")
tmpdir = pathlib.Path(tempfile.mkdtemp())
usdc = tmpdir / "demo.usdc"
stage = Usd.Stage.CreateNew(str(usdc))
UsdGeom.SetStageUpAxis(stage, UsdGeom.Tokens.y)
UsdGeom.SetStageMetersPerUnit(stage, 1.0)
root = UsdGeom.Xform.Define(stage, "/House")
stage.SetDefaultPrim(root.GetPrim())
safe = lambda s: re.sub(r"[^A-Za-z0-9_]", "_", s) or "_"
mats = {}

def material(name, rgba):
    if name in mats: return mats[name]
    m = UsdShade.Material.Define(stage, f"/House/Materials/{safe(name)}")
    sh = UsdShade.Shader.Define(stage, f"/House/Materials/{safe(name)}/Surface")
    sh.CreateIdAttr("UsdPreviewSurface")
    sh.CreateInput("diffuseColor", Sdf.ValueTypeNames.Color3f).Set(Gf.Vec3f(*[float(c) for c in rgba[:3]]))
    sh.CreateInput("roughness", Sdf.ValueTypeNames.Float).Set(0.9)
    sh.CreateInput("metallic", Sdf.ValueTypeNames.Float).Set(0.0)
    m.CreateSurfaceOutput().ConnectToSource(sh.ConnectableAPI(), "surface")
    mats[name] = m
    return m

used = {}
for node_name in scene.graph.nodes_geometry:
    transform, geom_name = scene.graph[node_name]
    g = scene.geometry[geom_name]
    room = safe(node_name.split("_")[0] if node_name not in scene.graph.nodes else node_name)
    path = f"/House/{room}"
    if path not in used:
        UsdGeom.Xform.Define(stage, path); used[path] = 0
    used[path] += 1
    mat = g.visual.material
    mname = getattr(mat, "name", None) or f"mat{used[path]}"
    rgba = np.array(getattr(mat, "baseColorFactor", None) if getattr(mat, "baseColorFactor", None) is not None else [200, 200, 200, 255], dtype=float)
    if rgba.max() > 1.0: rgba = rgba / 255.0
    rgba[:3] = np.where(rgba[:3] <= 0.0031308, rgba[:3] * 12.92, 1.055 * np.power(rgba[:3], 1 / 2.4) - 0.055)  # linear → sRGB display
    mesh = UsdGeom.Mesh.Define(stage, f"{path}/{safe(mname)}_{used[path]}")
    v = trimesh.transform_points(g.vertices, transform)
    mesh.CreatePointsAttr(Vt.Vec3fArray([Gf.Vec3f(*map(float, p)) for p in v]))
    mesh.CreateFaceVertexCountsAttr(Vt.IntArray([3] * len(g.faces)))
    mesh.CreateFaceVertexIndicesAttr(Vt.IntArray([int(i) for i in g.faces.flatten()]))
    mesh.CreateSubdivisionSchemeAttr(UsdGeom.Tokens.none)
    mesh.CreateDisplayColorAttr(Vt.Vec3fArray([Gf.Vec3f(*map(float, rgba[:3]))]))
    lo, hi = v.min(0), v.max(0)
    mesh.CreateExtentAttr(Vt.Vec3fArray([Gf.Vec3f(*map(float, lo)), Gf.Vec3f(*map(float, hi))]))
    UsdShade.MaterialBindingAPI.Apply(mesh.GetPrim()).Bind(material(mname, rgba))
stage.GetRootLayer().Save()
out.unlink(missing_ok=True)
if not UsdUtils.CreateNewARKitUsdzPackage(Sdf.AssetPath(str(usdc)), str(out)):
    sys.exit("usdz packaging failed")
print(f"wrote {out} ({out.stat().st_size} bytes)")
