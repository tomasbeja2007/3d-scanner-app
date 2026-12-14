import Foundation
import Testing
@testable import HomeScanCore

enum Fixture {
    static var root: URL {
        var u = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<5 { u = u.deletingLastPathComponent() }
        return u
    }
    static var demoDir: URL { root.appending(path: "shared/fixtures/demo-t2") }
    static func geometry() throws -> ProjectGeometry { try ProjectGeometry.decode(Data(contentsOf: demoDir.appending(path: "geometry.json"))) }
}

@Suite("Polygon maths")
struct PolygonTests {
    let lShape = [Vec2(0, 0), Vec2(4, 0), Vec2(4, 2), Vec2(2, 2), Vec2(2, 4), Vec2(0, 4)]

    @Test func lShapedConcaveArea() {
        #expect(abs(PolygonMath.area(lShape) - 12) < 1e-9)
        #expect(abs(PolygonMath.area(lShape.reversed()) - 12) < 1e-9)
    }

    @Test func degeneratePolygonsHaveZeroArea() {
        #expect(PolygonMath.area([]) == 0)
        #expect(PolygonMath.area([Vec2(0, 0), Vec2(1, 1)]) == 0)
        #expect(PolygonMath.area([Vec2(0, 0), Vec2(1, 1), Vec2(2, 2)]) == 0)
        #expect(PolygonMath.triangulate([Vec2(0, 0), Vec2(1, 1), Vec2(2, 2)]).isEmpty)
    }

    @Test(arguments: [false, true])
    func earClippingCoversTheShoelaceArea(reversed: Bool) {
        let shapes: [[Vec2]] = [
            lShape,
            [Vec2(0, 0), Vec2(5, 0), Vec2(5, 1), Vec2(1, 1), Vec2(1, 3), Vec2(5, 3), Vec2(5, 4), Vec2(0, 4)], // C shape
            [Vec2(0, 0), Vec2(6, 0), Vec2(6, 5), Vec2(3, 2), Vec2(0, 5)], // deep notch
        ]
        for s0 in shapes {
            let s = reversed ? s0.reversed() : s0
            let tris = PolygonMath.triangulate(s)
            #expect(tris.count == s.count - 2)
            let sum = tris.reduce(0.0) { acc, t in acc + PolygonMath.area([s[t.0], s[t.1], s[t.2]]) }
            #expect(abs(sum - PolygonMath.area(s)) < 1e-9)
        }
    }

    @Test func containsAndLabelPointStayInside() {
        #expect(PolygonMath.contains(lShape, Vec2(1, 3)))
        #expect(!PolygonMath.contains(lShape, Vec2(3, 3)))
        let p = PolygonMath.labelPoint(lShape)
        #expect(PolygonMath.contains(lShape, p))
    }
}

@Suite("Wall segmenter")
struct WallSegmenterTests {
    let wall = Wall(id: "w", start: Vec2(0, 0), end: Vec2(4, 0), baseY: 0, height: 2.5, thickness: 0.12)

    func area(_ s: [WallSegment]) -> Double { s.reduce(0) { $0 + ($1.u1 - $1.u0) * ($1.y1 - $1.y0) } }

    @Test func plainWallIsOneBox() {
        let s = WallSegmenter.segments(wall: wall, openings: [])
        #expect(s.count == 1)
        #expect(abs(area(s) - 10) < 1e-9)
    }

    @Test func doorAtEachEndOfAWall() {
        let ops = [Opening(id: "a", wallId: "w", kind: .door, offset: 0.4, width: 0.8, sill: 0, height: 2),
                   Opening(id: "b", wallId: "w", kind: .door, offset: 3.6, width: 0.8, sill: 0, height: 2)]
        let s = WallSegmenter.segments(wall: wall, openings: ops)
        #expect(abs(area(s) - (10 - 2 * 0.8 * 2)) < 1e-9)
        #expect(s.allSatisfy { $0.u0 >= 0 && $0.u1 <= 4 })
        // Lintels above both doors + the middle piece
        #expect(s.contains { $0.u0 == 0 && abs($0.u1 - 0.8) < 1e-9 && $0.y0 == 2 })
        #expect(s.contains { abs($0.u0 - 3.2) < 1e-9 && $0.u1 == 4 && $0.y0 == 2 })
    }

    @Test func windowOverlappingADoorsRange() {
        let ops = [Opening(id: "d", wallId: "w", kind: .door, offset: 1.5, width: 1.0, sill: 0, height: 2.0),
                   Opening(id: "win", wallId: "w", kind: .window, offset: 2.2, width: 1.0, sill: 1.0, height: 1.2)]
        let s = WallSegmenter.segments(wall: wall, openings: ops)
        // Union of holes: door [1,2]×[0,2] ∪ window [1.7,2.7]×[1,2.2] → overlap [1.7,2]×[1,2] counted once
        let holes = 1.0 * 2.0 + 1.0 * 1.2 - 0.3 * 1.0
        #expect(abs(area(s) - (10 - holes)) < 1e-9)
        // No piece overlaps another
        for (i, a) in s.enumerated() { for b in s[(i + 1)...] {
            let ox = min(a.u1, b.u1) - max(a.u0, b.u0), oy = min(a.y1, b.y1) - max(a.y0, b.y0)
            #expect(!(ox > 1e-9 && oy > 1e-9))
        } }
    }

    @Test func openingWiderThanItsWallIsClamped() {
        let ops = [Opening(id: "o", wallId: "w", kind: .opening, offset: 1, width: 9, sill: 0, height: 2.1)]
        let c = WallSegmenter.clampedOpenings(wall: wall, openings: ops)
        #expect(c.count == 1 && c[0].u0 == 0 && c[0].u1 == 4)
        let s = WallSegmenter.segments(wall: wall, openings: ops)
        #expect(s.count == 1 && abs(s[0].y0 - 2.1) < 1e-9) // only the lintel remains
    }

    @Test func zeroThicknessWallsGetTheDefault() {
        let w = Wall(id: "z", start: .zero, end: Vec2(2, 0), thickness: 0)
        #expect(w.effectiveThickness == 0.12)
        let g = ProjectGeometry(title: "t", rooms: [RoomGeometry(id: "r", name: "Sala", floor: [.zero, Vec2(2, 0), Vec2(2, 2), Vec2(0, 2)], walls: [w])])
        let mesh = HouseMeshBuilder.build(g)
        let walls = mesh.nodes[0].primitives.first { $0.material == "wall" }
        let b = walls?.bounds
        #expect(b.map { abs(Double($0.max[2] - $0.min[2]) - 0.12) < 1e-5 } == true)
    }
}

@Suite("Areas, pisos and tipologia")
struct AreaTests {
    func room(_ name: String, _ size: Double, floorY: Double = 0, kind: RoomKind = .other) -> RoomGeometry {
        RoomGeometry(id: name, name: name, kind: kind, floorY: floorY, floor: [.zero, Vec2(size, 0), Vec2(size, size), Vec2(0, size)])
    }

    @Test func splitLevelStaysOnTheSamePiso() {
        #expect(FloorClustering.cluster([0, 0.5, 0.1]) == [0, 0, 0])
        #expect(FloorClustering.cluster([0, 2.9, 0.4, 5.8]) == [0, 1, 0, 2])
        #expect(FloorClustering.suggestFloor(newFloorY: 0.5, existing: [(0, 0)]) == 0)
        #expect(FloorClustering.suggestFloor(newFloorY: 2.8, existing: [(0, 0)]) == 1)
    }

    @Test func tipologiaCountsQuartos() {
        #expect(Tipologia.code(for: [room("Sala", 4)]) == "T0")
        #expect(Tipologia.code(for: [room("Quarto", 3), room("Quarto 2", 3), room("Sala", 4)]) == "T2")
        #expect(Tipologia.code(for: [room("Quarto", 3)], override: "T1+1") == "T1+1")
    }

    @Test func varandaIsExcludedFromAreaUtil() {
        let s = AreaSummary(rooms: [room("Sala", 4), room("Varanda", 2), room("Terraço", 1)])
        #expect(abs(s.interior - 16) < 1e-9)
        #expect(abs(s.exterior - 5) < 1e-9)
        #expect(s.interiorRoomCount == 1)
    }

    @Test func autoNumbersDuplicateNames() {
        #expect(RoomNaming.uniqueName("Quarto", existing: ["Sala"]) == "Quarto")
        #expect(RoomNaming.uniqueName("Quarto", existing: ["Quarto"]) == "Quarto 2")
        #expect(RoomNaming.uniqueName("Quarto", existing: ["Quarto", "Quarto 2"]) == "Quarto 3")
    }

    @Test func demoFixtureSummary() throws {
        let g = try Fixture.geometry()
        let s = AreaSummary(rooms: g.rooms)
        #expect(s.tipologia == "T2")
        #expect(s.interiorRoomCount == 6)
        #expect(s.spotCount == 4)
        #expect(s.interior > 70 && s.interior < 78)
        #expect(abs(s.exterior - 6.09) < 0.01)
        #expect(s.metaLine(.pt) == "T2 · ≈ 73,7 m² · 6 divisões · 4 × 360°")
        #expect(s.metaLine(.en) == "T2 · ≈ 73.7 m² · 6 rooms · 4 × 360°")
    }
}
