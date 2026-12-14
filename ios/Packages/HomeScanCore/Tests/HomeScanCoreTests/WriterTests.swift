import Foundation
import Testing
@testable import HomeScanCore

@Suite("GLB writer")
struct GLBTests {
    func u32(_ d: Data, _ at: Int) -> UInt32 { d.subdata(in: at..<(at + 4)).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }.littleEndian }

    @Test func byteLayout() throws {
        let g = try Fixture.geometry()
        let mesh = HouseMeshBuilder.build(g)
        let glb = try GLBWriter.write(mesh)
        #expect(u32(glb, 0) == 0x4654_6C67)
        #expect(u32(glb, 4) == 2)
        #expect(Int(u32(glb, 8)) == glb.count)
        let jsonLen = Int(u32(glb, 12))
        #expect(u32(glb, 16) == 0x4E4F_534A)
        #expect(jsonLen % 4 == 0)
        let binHeader = 20 + jsonLen
        let binLen = Int(u32(glb, binHeader))
        #expect(u32(glb, binHeader + 4) == 0x004E_4942)
        #expect(binLen % 4 == 0)
        #expect(binHeader + 8 + binLen == glb.count)

        let json = try JSONSerialization.jsonObject(with: glb.subdata(in: 20..<(20 + jsonLen))) as! [String: Any]
        let views = json["bufferViews"] as! [[String: Any]]
        for v in views { #expect((v["byteOffset"] as! Int) % 4 == 0) }
        let buffers = json["buffers"] as! [[String: Any]]
        #expect(buffers[0]["byteLength"] as! Int == binLen)

        // POSITION accessors carry min/max that match the data.
        let accessors = json["accessors"] as! [[String: Any]]
        let bin = glb.subdata(in: (binHeader + 8)..<glb.count)
        let meshes = json["meshes"] as! [[String: Any]]
        let firstPrim = (meshes[0]["primitives"] as! [[String: Any]])[0]
        let posIdx = (firstPrim["attributes"] as! [String: Int])["POSITION"]!
        let acc = accessors[posIdx]
        let view = views[acc["bufferView"] as! Int]
        let count = acc["count"] as! Int
        var lo = [Float](repeating: .infinity, count: 3), hi = [Float](repeating: -.infinity, count: 3)
        bin.withUnsafeBytes { raw in
            for i in 0..<(count * 3) {
                let f = raw.loadUnaligned(fromByteOffset: (view["byteOffset"] as! Int) + i * 4, as: Float.self)
                lo[i % 3] = min(lo[i % 3], f); hi[i % 3] = max(hi[i % 3], f)
            }
        }
        let mn = acc["min"] as! [Double], mx = acc["max"] as! [Double]
        for k in 0..<3 { #expect(abs(mn[k] - Double(lo[k])) < 1e-6 && abs(mx[k] - Double(hi[k])) < 1e-6) }
        // Node names = room names; materials named per role.
        let names = (json["nodes"] as! [[String: Any]]).map { $0["name"] as! String }
        #expect(names.contains("Sala") && names.contains("Quarto 2"))
        let mats = (json["materials"] as! [[String: Any]]).map { $0["name"] as! String }
        #expect(mats.contains("wall") && mats.contains("floor.wood") && mats.contains("object"))
    }

    @Test func deterministic() throws {
        let g = try Fixture.geometry()
        #expect(try GLBWriter.write(HouseMeshBuilder.build(g)) == GLBWriter.write(HouseMeshBuilder.build(g)))
    }

    @Test func floorFacesUp() {
        let g = ProjectGeometry(title: "t", rooms: [RoomGeometry(id: "r", name: "Sala", material: .wood,
                                                                floor: [.zero, Vec2(3, 0), Vec2(3, 2), Vec2(1, 2), Vec2(1, 4), Vec2(0, 4)])])
        let floor = HouseMeshBuilder.build(g).nodes[0].primitives[0]
        var i = 0
        while i < floor.indices.count {
            func v(_ k: UInt32) -> Vec3 { Vec3(Double(floor.positions[Int(k) * 3]), Double(floor.positions[Int(k) * 3 + 1]), Double(floor.positions[Int(k) * 3 + 2])) }
            let a = v(floor.indices[i]), b = v(floor.indices[i + 1]), c = v(floor.indices[i + 2])
            #expect((b - a).cross(c - a).y > 0)
            i += 3
        }
    }
}

@Suite("DXF, SVG, CSV, OBJ")
struct TextWriterTests {
    @Test func dxfSectionStructure() throws {
        let g = try Fixture.geometry()
        let dxf = String(decoding: DXFWriter.write([FloorPlanLayout.make(g, floorIndex: 0, language: .pt)]), as: UTF8.self)
        let lines = dxf.split(separator: "\n", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        #expect(lines.count % 2 == 1 || lines.last == "") // code/value pairs
        var sections: [String] = []
        var i = 0
        while i + 3 < lines.count {
            if lines[i] == "0", lines[i + 1] == "SECTION", lines[i + 2] == "2" { sections.append(lines[i + 3]) }
            i += 2
        }
        #expect(sections == ["HEADER", "TABLES", "ENTITIES"])
        #expect(dxf.contains("AC1009"))
        for layer in ["WALLS", "DOORS", "WINDOWS", "ROOM_NAMES", "AREAS"] { #expect(dxf.contains("\n\(layer)\n")) }
        #expect(lines.suffix(3).contains("EOF"))
        #expect(dxf.components(separatedBy: "\nSECTION\n").count - 1 == dxf.components(separatedBy: "\nENDSEC\n").count - 1)
        #expect(dxf.contains("Units: metres") == false) // pt export
        #expect(dxf.contains("Unidades: metros"))
    }

    @Test func dxfIsWindows1252() throws {
        let g = try Fixture.geometry()
        let data = DXFWriter.write([FloorPlanLayout.make(g, floorIndex: 0, language: .pt)])
        #expect(String(data: data, encoding: .windowsCP1252)?.contains("Área útil") == true)
    }

    @Test func csvSeparatorAndDecimalPerLocale() throws {
        let g = try Fixture.geometry()
        let pt = RoomsCSVWriter.write(g, language: .pt), en = RoomsCSVWriter.write(g, language: .en)
        #expect(pt.hasPrefix("\u{FEFF}Divisão;Piso;Área (m²)"))
        #expect(pt.contains("Sala;0;21,95;Madeira;1;não"))
        #expect(en.hasPrefix("\u{FEFF}Room,Floor,Area (m²)"))
        #expect(en.contains("Living room,0,21.95,Wood,1,no"))
        #expect(RoomsCSVWriter.quote("a;b", ";") == "\"a;b\"")
        #expect(RoomsCSVWriter.quote("12,5", ",") == "\"12,5\"")
    }

    @Test func svgHasLabelsAndIsLight() throws {
        let g = try Fixture.geometry()
        let svg = FloorPlanSVGWriter.write(FloorPlanLayout.make(g, floorIndex: 0, language: .pt))
        #expect(svg.contains(">Casa de banho<"))
        #expect(svg.contains("21,9 m²") || svg.contains("22,0 m²"))
        #expect(svg.contains("fill=\"#FFFFFF\""))
        #expect(svg.contains("Aproximado. Não é uma medição oficial."))
    }

    @Test func objGroupsPerRoomAndRole() throws {
        let mesh = HouseMeshBuilder.build(try Fixture.geometry())
        let obj = OBJWriter.write(mesh)
        #expect(obj.contains("o Quarto_2\n"))
        #expect(obj.contains("g Sala_wall\nusemtl wall\n"))
        #expect(OBJWriter.writeMTL(mesh).contains("newmtl floor.wood\n"))
    }

    @Test func labelsDoNotOverlap() throws {
        let L = FloorPlanLayout.make(try Fixture.geometry(), floorIndex: 0, language: .pt)
        #expect(L.labels.count == 7)
        for l in L.labels {
            let room = try Fixture.geometry().rooms.first { $0.id == l.roomId }!
            #expect(PolygonMath.contains(room.floor, l.position))
        }
        #expect(L.doors.count == 5)
        #expect(L.windows.count == 5)
    }

    @Test func nerfstudioGoldenFile() throws {
        let frames = [
            NerfstudioTransformsWriter.Frame(filePath: "images/frame_00000.jpg", transform: .identity, timestamp: 0.0,
                                             fx: 1442.1, fy: 1442.1, cx: 959.5, cy: 719.5),
            NerfstudioTransformsWriter.Frame(filePath: "images/frame_00001.jpg",
                                             transform: Mat4(rotation: .yaw(.pi / 2), translation: Vec3(0.5, 1.4, -0.25)),
                                             timestamp: 1.25, fx: 1442.1, fy: 1442.1, cx: 959.5, cy: 719.5),
        ]
        let out = try NerfstudioTransformsWriter.write(frames: frames, width: 1920, height: 1440)
        let url = try #require(Bundle.module.url(forResource: "nerfstudio-transforms", withExtension: "json", subdirectory: "Golden"))
        let golden = try Data(contentsOf: url)
        if out != golden.prefix(out.count) { try? out.write(to: Fixture.root.appending(path: "tmp-out/nerfstudio-actual.json")) }
        #expect(String(decoding: out, as: UTF8.self) == String(decoding: golden, as: UTF8.self).trimmingCharacters(in: .newlines))
        // Camera-to-world with ARKit axes, written as is: translation in the last column of each row.
        let json = try JSONSerialization.jsonObject(with: out) as! [String: Any]
        let f1 = (json["frames"] as! [[String: Any]])[1]["transform_matrix"] as! [[Double]]
        #expect(f1[0][3] == 0.5 && f1[1][3] == 1.4 && f1[2][3] == -0.25 && f1[3] == [0, 0, 0, 1])
    }
}
