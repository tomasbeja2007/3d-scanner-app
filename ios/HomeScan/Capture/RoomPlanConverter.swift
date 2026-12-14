import Foundation
import RoomPlan
import simd
import HomeScanCore

/// RoomPlan CapturedRoom → Core RoomGeometry. After this point nothing touches RoomPlan types.
/// Walls run along their local +X (dimensions.x = length, .y = height); openings sit on a parent wall.
enum RoomPlanConverter {
    static func convert(_ r: CapturedRoom, existingNames: [String], floorHint: [(floorY: Double, floorIndex: Int)]) -> RoomGeometry {
        let roomId = "room-" + UUID().uuidString.prefix(8).lowercased()
        var walls: [Wall] = []
        var wallByUUID: [UUID: Wall] = [:]
        for (i, s) in r.walls.enumerated() {
            let t = s.transform
            let dir = SIMD3<Float>(t.columns.0.x, t.columns.0.y, t.columns.0.z)
            let c = t.translation
            let half = s.dimensions.x / 2
            let a = c - dir * half, b = c + dir * half
            let w = Wall(id: "\(roomId)-w\(i + 1)", start: Vec2(Double(a.x), Double(a.z)), end: Vec2(Double(b.x), Double(b.z)),
                         baseY: Double(c.y - s.dimensions.y / 2), height: Double(s.dimensions.y), thickness: max(0.08, Double(s.dimensions.z)))
            walls.append(w)
            wallByUUID[s.identifier] = w
        }

        var openings: [Opening] = []
        func add(_ s: CapturedRoom.Surface, kind: OpeningKind, index: Int) {
            let c = s.transform.translation
            let p = Vec2(Double(c.x), Double(c.z))
            let wall = RoomPlanConverter.parentWallID(s).flatMap { wallByUUID[$0] } ?? nearestWall(to: p, in: walls)
            guard let wall else { return }
            let offset = (p - wall.start).dot(wall.direction)
            let bottom = Double(c.y - s.dimensions.y / 2)
            openings.append(Opening(id: "\(wall.id)-\(kind.rawValue)\(index)", wallId: wall.id, kind: kind, offset: offset,
                                    width: Double(s.dimensions.x), sill: max(0, bottom - wall.baseY), height: Double(s.dimensions.y)))
        }
        for (i, s) in r.doors.enumerated() { add(s, kind: .door, index: i + 1) }
        for (i, s) in r.windows.enumerated() { add(s, kind: .window, index: i + 1) }
        for (i, s) in r.openings.enumerated() { add(s, kind: .opening, index: i + 1) }

        let objects = r.objects.map { o -> RoomObject in
            let t = o.transform
            let c = t.translation
            let yaw = atan2(-Double(t.columns.0.z), Double(t.columns.0.x))
            return RoomObject(category: String(describing: o.category), center: Vec3(Double(c.x), Double(c.y), Double(c.z)),
                              size: Vec3(Double(o.dimensions.x), Double(o.dimensions.y), Double(o.dimensions.z)), yaw: yaw)
        }

        let floor = floorPolygon(r) ?? outline(from: walls)
        let floorY = floorY(r) ?? 0
        let kind = sectionKind(r) ?? .other
        let name = RoomNaming.uniqueName(RoomNaming.suggestedName(for: kind), existing: existingNames)
        let floorIndex = FloorClustering.suggestFloor(newFloorY: floorY, existing: floorHint)
        return RoomGeometry(id: roomId, name: name, kind: kind, floorIndex: floorIndex, material: defaultMaterial(for: kind),
                            floorY: floorY, order: existingNames.count, floor: floor.map { $0.rounded3 }, walls: walls, openings: openings,
                            objects: objects)
    }

    static func defaultMaterial(for kind: RoomKind) -> FloorMaterial {
        switch kind {
        case .kitchen, .bathroom, .laundry, .balcony: .tile
        case .storage: .other
        default: .wood
        }
    }

    static func nearestWall(to p: Vec2, in walls: [Wall]) -> Wall? {
        walls.min { PolygonMath.distanceToSegment(p, $0.start, $0.end) < PolygonMath.distanceToSegment(p, $1.start, $1.end) }
    }

    /// Fallback outline: chain wall endpoints into a loop; else the walls' bounding rectangle.
    static func outline(from walls: [Wall]) -> [Vec2] {
        guard walls.count >= 3 else {
            let pts = walls.flatMap { [$0.start, $0.end] }
            let (lo, hi) = PolygonMath.bounds(pts.isEmpty ? [.zero] : pts)
            return [lo, Vec2(hi.x, lo.y), hi, Vec2(lo.x, hi.y)]
        }
        var remaining = Array(walls.dropFirst())
        var loop = [walls[0].start, walls[0].end]
        while !remaining.isEmpty, let last = loop.last {
            var best = 0, bestD = Double.infinity, flip = false
            for (i, w) in remaining.enumerated() {
                let ds = w.start.distance(to: last), de = w.end.distance(to: last)
                if ds < bestD { bestD = ds; best = i; flip = false }
                if de < bestD { bestD = de; best = i; flip = true }
            }
            let w = remaining.remove(at: best)
            loop.append(flip ? w.start : w.end)
        }
        if let f = loop.first, let l = loop.last, f.distance(to: l) < 0.3 { loop.removeLast() }
        let cleaned = PolygonMath.cleaned(loop)
        if PolygonMath.area(cleaned) > 0.5 { return cleaned }
        let (lo, hi) = PolygonMath.bounds(walls.flatMap { [$0.start, $0.end] })
        return [lo, Vec2(hi.x, lo.y), hi, Vec2(lo.x, hi.y)]
    }
}

private extension Vec2 {
    var rounded3: Vec2 { Vec2(x.rounded(toPlaces: 3), y.rounded(toPlaces: 3)) }
}
