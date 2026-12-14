import Foundation
import HomeScanCore

// homescan-core-cli — writes every Core-produced format from a geometry.json, without a device.
//
//   homescan-core-cli all <geometry.json> <outDir> [--lang pt|en]
//   homescan-core-cli tourdata <geometry.json> <out.json> [--lang pt|en]
//   homescan-core-cli segments <geometry.json> <out.json>
//   homescan-core-cli pano-tag <in.jpg> <out.jpg> <width> <height>

func fail(_ msg: String) -> Never {
    FileHandle.standardError.write(Data((msg + "\n").utf8))
    exit(1)
}

let args = Array(CommandLine.arguments.dropFirst())
func option(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    return args[i + 1]
}
let positional = args.enumerated().filter { i, a in !a.hasPrefix("--") && !(i > 0 && args[i - 1].hasPrefix("--")) }.map(\.element)
guard let command = positional.first else {
    fail("usage: homescan-core-cli all|tourdata|segments|pano-tag ...")
}
let lang = ExportLanguage(rawValue: option("--lang") ?? "pt") ?? .pt

func loadGeometry(_ path: String) -> ProjectGeometry {
    do { return try ProjectGeometry.decode(Data(contentsOf: URL(fileURLWithPath: path))) } catch { fail("cannot read \(path): \(error)") }
}
func write(_ data: Data, _ path: String) {
    do {
        try FileManager.default.createDirectory(at: URL(fileURLWithPath: path).deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: URL(fileURLWithPath: path))
        print("wrote \(path) (\(data.count) bytes)")
    } catch { fail("cannot write \(path): \(error)") }
}

/// Wall segments + clamped openings per wall, for the web viewer's cross-check.
func segmentsJSON(_ g: ProjectGeometry) throws -> Data {
    struct WallOut: Encodable { let wallId: String; let roomId: String; let segments: [WallSegment]; let openings: [ClampedOpening] }
    var out: [WallOut] = []
    for r in g.rooms { for w in r.walls {
        out.append(WallOut(wallId: w.id, roomId: r.id, segments: WallSegmenter.segments(wall: w, openings: r.openings(on: w)),
                           openings: WallSegmenter.clampedOpenings(wall: w, openings: r.openings(on: w))))
    } }
    let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
    return try e.encode(out)
}

do {
    switch command {
    case "tourdata":
        guard positional.count >= 3 else { fail("tourdata <geometry.json> <out.json>") }
        let g = loadGeometry(positional[1])
        write(try TourDataBuilder.build(geometry: g, lang: lang).encoded(pretty: true), positional[2])

    case "segments":
        guard positional.count >= 3 else { fail("segments <geometry.json> <out.json>") }
        write(try segmentsJSON(loadGeometry(positional[1])), positional[2])

    case "pano-tag":
        guard positional.count >= 5, let w = Int(positional[3]), let h = Int(positional[4]) else { fail("pano-tag <in.jpg> <out.jpg> <w> <h>") }
        let data = try Data(contentsOf: URL(fileURLWithPath: positional[1]))
        write(try GPanoXMP.inject(into: data, width: w, height: h), positional[2])

    case "all":
        guard positional.count >= 3 else { fail("all <geometry.json> <outDir>") }
        let g = loadGeometry(positional[1])
        let dir = positional[2]
        let mesh = HouseMeshBuilder.build(g, language: lang)
        write(try GLBWriter.write(mesh), "\(dir)/house.glb")
        write(Data(OBJWriter.write(mesh, mtlFileName: "house.mtl").utf8), "\(dir)/house.obj")
        write(Data(OBJWriter.writeMTL(mesh).utf8), "\(dir)/house.mtl")
        let layouts = (g.floorIndices.isEmpty ? [0] : g.floorIndices).map { FloorPlanLayout.make(g, floorIndex: $0, language: lang) }
        for L in layouts {
            write(Data(FloorPlanSVGWriter.write(L).utf8), layouts.count == 1 ? "\(dir)/plan.svg" : "\(dir)/plan-piso-\(L.floorIndex).svg")
        }
        write(DXFWriter.write(layouts), "\(dir)/plan.dxf")
        write(Data(RoomsCSVWriter.write(g, language: .pt).utf8), "\(dir)/rooms-pt.csv")
        write(Data(RoomsCSVWriter.write(g, language: .en).utf8), "\(dir)/rooms-en.csv")
        write(try TourDataBuilder.build(geometry: g, lang: lang).encoded(pretty: true), "\(dir)/tour-data.json")
        write(try segmentsJSON(g), "\(dir)/segments.json")
        let summary = AreaSummary(rooms: g.rooms)
        print(summary.metaLine(lang))

    case "bench-stitch":
        // Synthetic full-size stitch: planner targets, 1440×1080 frames, 4096×2048 output.
        let targets = CaptureTargetPlanner.plan(fx: 1442, fy: 1442, sensorWidth: 1920, sensorHeight: 1440)
        let frames = targets.map { t -> StitchFrame in
            let q = Quat.yaw(-t.longitude) * Quat(axis: Vec3(1, 0, 0), angle: t.latitude) * Quat(axis: Vec3(0, 0, 1), angle: .pi / 2)
            let cam = PinholeCamera(fx: 1442 * 0.75, fy: 1442 * 0.75, cx: 719.5, cy: 539.5, width: 1440, height: 1080, rotation: q)
            var px = [UInt8](repeating: 255, count: 1440 * 1080 * 4)
            for v in stride(from: 0, to: 1080, by: 1) { for u in 0..<1440 {
                let d = cam.ray(u: Double(u), v: Double(v)); let o = (v * 1440 + u) * 4
                px[o] = UInt8(128 + 90 * d.x); px[o + 1] = UInt8(128 + 90 * d.y); px[o + 2] = UInt8(128 + 60 * d.z)
            } }
            return StitchFrame(image: RGBAImage(width: 1440, height: 1080, pixels: px), camera: cam)
        }
        let t0 = Date()
        let r = await EquirectStitcher.stitch(frames: frames, width: 4096, height: 2048)
        print("stitched \(frames.count) frames → \(r.image.width)×\(r.image.height) in \(String(Date().timeIntervalSince(t0))) s; coverage \(r.coverageMinLat)…\(r.coverageMaxLat)°; cores \(ProcessInfo.processInfo.activeProcessorCount)")

    default:
        fail("unknown command \(command)")
    }
} catch {
    fail("error: \(error)")
}
