import Foundation

/// Triangle list with per-vertex normals. Counter-clockwise front faces (glTF convention).
public struct MeshPrimitive: Sendable, Hashable {
    /// Material role: "wall", "floor.wood", "floor.tile", ..., "object".
    public var material: String
    public var positions: [Float] = []
    public var normals: [Float] = []
    public var indices: [UInt32] = []

    public init(material: String) { self.material = material }
    public var vertexCount: Int { positions.count / 3 }
    public var isEmpty: Bool { indices.isEmpty }

    mutating func addVertex(_ p: Vec3, _ n: Vec3) -> UInt32 {
        positions += [Float(p.x), Float(p.y), Float(p.z)]
        normals += [Float(n.x), Float(n.y), Float(n.z)]
        return UInt32(vertexCount - 1)
    }

    /// Adds a planar quad a-b-c-d (in order around the face) facing `normal`, fixing winding as needed.
    mutating func addQuad(_ a: Vec3, _ b: Vec3, _ c: Vec3, _ d: Vec3, normal: Vec3) {
        let ccw = (b - a).cross(c - a).dot(normal) >= 0
        let (q0, q1, q2, q3) = ccw ? (a, b, c, d) : (a, d, c, b)
        let i0 = addVertex(q0, normal), i1 = addVertex(q1, normal), i2 = addVertex(q2, normal), i3 = addVertex(q3, normal)
        indices += [i0, i1, i2, i0, i2, i3]
    }

    /// Oriented box: centre, half extents along its local axes ex, ey, ez (orthonormal).
    mutating func addBox(center c: Vec3, half h: Vec3, ex: Vec3, ey: Vec3, ez: Vec3) {
        let X = ex * h.x, Y = ey * h.y, Z = ez * h.z
        func p(_ sx: Double, _ sy: Double, _ sz: Double) -> Vec3 { c + X * sx + Y * sy + Z * sz }
        addQuad(p(1, -1, -1), p(1, 1, -1), p(1, 1, 1), p(1, -1, 1), normal: ex)
        addQuad(p(-1, -1, -1), p(-1, -1, 1), p(-1, 1, 1), p(-1, 1, -1), normal: -ex)
        addQuad(p(-1, 1, -1), p(-1, 1, 1), p(1, 1, 1), p(1, 1, -1), normal: ey)
        addQuad(p(-1, -1, -1), p(1, -1, -1), p(1, -1, 1), p(-1, -1, 1), normal: -ey)
        addQuad(p(-1, -1, 1), p(1, -1, 1), p(1, 1, 1), p(-1, 1, 1), normal: ez)
        addQuad(p(-1, -1, -1), p(-1, 1, -1), p(1, 1, -1), p(1, -1, -1), normal: -ez)
    }

    public var bounds: (min: [Float], max: [Float]) {
        var lo: [Float] = [.infinity, .infinity, .infinity], hi: [Float] = [-.infinity, -.infinity, -.infinity]
        var i = 0
        while i < positions.count {
            for k in 0..<3 { lo[k] = min(lo[k], positions[i + k]); hi[k] = max(hi[k], positions[i + k]) }
            i += 3
        }
        return (lo, hi)
    }
}

public struct MeshNode: Sendable, Hashable {
    public var name: String
    public var roomId: String
    public var primitives: [MeshPrimitive]
}

public struct HouseMesh: Sendable {
    public var nodes: [MeshNode]
    /// Material roles in first-use order with their colour.
    public var materials: [(role: String, color: RGBColor)]
    public var triangleCount: Int { nodes.reduce(0) { $0 + $1.primitives.reduce(0) { $0 + $1.indices.count / 3 } } }
}

public enum HouseMeshBuilder {
    public static func color(forRole role: String) -> RGBColor {
        if role == "wall" { return CoreTokens.wall }
        if role == "object" { return CoreTokens.object }
        if role.hasPrefix("floor."), let m = FloorMaterial(rawValue: String(role.dropFirst(6))) { return m.color }
        return CoreTokens.floorOther
    }

    /// Builds one node per room: walls as boxes split around openings, the floor as an ear-clipped polygon,
    /// objects as boxes. `language` picks node names (room display names).
    public static func build(_ g: ProjectGeometry, language: ExportLanguage = .pt, includeObjects: Bool = true) -> HouseMesh {
        var nodes: [MeshNode] = []
        var roles: [String] = []
        func use(_ r: String) { if !roles.contains(r) { roles.append(r) } }

        for room in g.rooms.sorted(by: { ($0.floorIndex, $0.order) < ($1.floorIndex, $1.order) }) {
            var walls = MeshPrimitive(material: "wall")
            for wall in room.walls {
                addWall(&walls, wall: wall, openings: room.openings(on: wall))
            }
            let floorRole = "floor.\(room.material.rawValue)"
            var floor = MeshPrimitive(material: floorRole)
            addFloor(&floor, polygon: room.floor, y: room.floorY)
            var objects = MeshPrimitive(material: "object")
            if includeObjects {
                for o in room.objects { addObject(&objects, o) }
            }
            let prims = [walls, floor, objects].filter { !$0.isEmpty }
            prims.forEach { use($0.material) }
            if !prims.isEmpty {
                nodes.append(MeshNode(name: RoomNaming.displayName(room.name, language: language), roomId: room.id, primitives: prims))
            }
        }
        return HouseMesh(nodes: nodes, materials: roles.map { ($0, color(forRole: $0)) })
    }

    static func addWall(_ prim: inout MeshPrimitive, wall: Wall, openings: [Opening]) {
        let len = wall.length
        guard len > 1e-6 else { return }
        let t2 = wall.direction
        let n2 = t2.perp
        let ex = Vec3(t2.x, 0, t2.y), ez = Vec3(n2.x, 0, n2.y)
        let th = wall.effectiveThickness
        for s in WallSegmenter.segments(wall: wall, openings: openings) {
            // Extend wall ends by half the thickness so corners close.
            let u0 = s.u0 <= 1e-6 ? -th / 2 : s.u0
            let u1 = s.u1 >= len - 1e-6 ? len + th / 2 : s.u1
            let mid = wall.point(at: (u0 + u1) / 2)
            prim.addBox(center: Vec3(mid.x, (s.y0 + s.y1) / 2, mid.y), half: Vec3((u1 - u0) / 2, (s.y1 - s.y0) / 2, th / 2),
                        ex: ex, ey: .up, ez: ez)
        }
    }

    static func addFloor(_ prim: inout MeshPrimitive, polygon: [Vec2], y: Double) {
        let poly = PolygonMath.cleaned(polygon)
        let tris = PolygonMath.triangulate(poly)
        let base = UInt32(prim.vertexCount)
        for p in poly { _ = prim.addVertex(Vec3(p.x, y, p.y), .up) }
        // CCW in (x, z) faces −Y; reverse to face +Y.
        for (a, b, c) in tris { prim.indices += [base + UInt32(a), base + UInt32(c), base + UInt32(b)] }
    }

    static func addObject(_ prim: inout MeshPrimitive, _ o: RoomObject) {
        let q = Quat.yaw(o.yaw)
        prim.addBox(center: o.center, half: Vec3(abs(o.size.x) / 2, abs(o.size.y) / 2, abs(o.size.z) / 2),
                    ex: q.rotate(Vec3(1, 0, 0)), ey: .up, ez: q.rotate(Vec3(0, 0, 1)))
    }
}
