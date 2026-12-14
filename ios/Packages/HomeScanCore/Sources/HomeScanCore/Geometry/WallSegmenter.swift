import Foundation

/// A solid box piece of a wall, in the wall's local frame: `u` along the wall from its start, `y` world height.
public struct WallSegment: Codable, Sendable, Hashable {
    public var wallId: String
    public var u0: Double
    public var u1: Double
    public var y0: Double
    public var y1: Double
}

/// An opening after clamping to its wall (local frame).
public struct ClampedOpening: Codable, Sendable, Hashable {
    public var openingId: String
    public var wallId: String
    public var kind: OpeningKind
    public var u0: Double
    public var u1: Double
    public var y0: Double
    public var y1: Double
}

public enum WallSegmenter {
    /// Clamps openings to the wall: widths larger than the wall shrink to the wall; offsets keep the opening inside;
    /// heights are clipped to the wall's height.
    public static func clampedOpenings(wall: Wall, openings: [Opening]) -> [ClampedOpening] {
        let len = wall.length
        guard len > 1e-6 else { return [] }
        return openings.compactMap { o in
            let w = min(max(o.width, 0), len)
            guard w > 1e-4 else { return nil }
            let c = clamp(o.offset, w / 2, len - w / 2)
            let y0 = wall.baseY + clamp(o.sill, 0, wall.height)
            let y1 = min(wall.baseY + wall.height, y0 + max(o.height, 0))
            guard y1 - y0 > 1e-4 else { return nil }
            return ClampedOpening(openingId: o.id, wallId: wall.id, kind: o.kind, u0: c - w / 2, u1: c + w / 2, y0: y0, y1: y1)
        }
    }

    /// Splits a wall into solid boxes around its openings. Overlapping openings are handled by sweeping the
    /// opening edges: each interval between breakpoints is solid except where any opening covers it.
    public static func segments(wall: Wall, openings: [Opening]) -> [WallSegment] {
        let len = wall.length
        guard len > 1e-6, wall.height > 1e-6 else { return [] }
        let ops = clampedOpenings(wall: wall, openings: openings)
        let base = wall.baseY, top = wall.baseY + wall.height
        guard !ops.isEmpty else { return [WallSegment(wallId: wall.id, u0: 0, u1: len, y0: base, y1: top)] }

        var cuts = Set<Double>([0, len])
        for o in ops { cuts.insert(o.u0); cuts.insert(o.u1) }
        let xs = cuts.sorted()
        var out: [WallSegment] = []
        for i in 0..<(xs.count - 1) {
            let a = xs[i], b = xs[i + 1]
            guard b - a > 1e-6 else { continue }
            let mid = (a + b) / 2
            // Union of vertical ranges of the openings covering this interval
            var holes = ops.filter { $0.u0 <= mid && $0.u1 >= mid }.map { ($0.y0, $0.y1) }.sorted { $0.0 < $1.0 }
            var merged: [(Double, Double)] = []
            for h in holes {
                if let last = merged.last, h.0 <= last.1 + 1e-6 { merged[merged.count - 1].1 = max(last.1, h.1) } else { merged.append(h) }
            }
            holes = merged
            var y = base
            for (h0, h1) in holes {
                if h0 - y > 1e-6 { out.append(WallSegment(wallId: wall.id, u0: a, u1: b, y0: y, y1: h0)) }
                y = max(y, h1)
            }
            if top - y > 1e-6 { out.append(WallSegment(wallId: wall.id, u0: a, u1: b, y0: y, y1: top)) }
        }
        return mergeAdjacent(out)
    }

    /// Merges horizontally adjacent pieces with identical vertical extents (keeps box counts low).
    static func mergeAdjacent(_ s: [WallSegment]) -> [WallSegment] {
        var out: [WallSegment] = []
        for seg in s.sorted(by: { ($0.y0, $0.u0) < ($1.y0, $1.u0) }) {
            if let i = out.lastIndex(where: { abs($0.y0 - seg.y0) < 1e-6 && abs($0.y1 - seg.y1) < 1e-6 && abs($0.u1 - seg.u0) < 1e-6 }) {
                out[i].u1 = seg.u1
            } else { out.append(seg) }
        }
        return out.sorted { ($0.u0, $0.y0) < ($1.u0, $1.y0) }
    }

    /// Wall intervals (u) that are open at floor level — doors and floor-level openings — used by 2D plans.
    public static func floorGaps(wall: Wall, openings: [Opening]) -> [ClampedOpening] {
        clampedOpenings(wall: wall, openings: openings).filter { $0.kind != .window && $0.y0 - wall.baseY < 0.3 }
    }
}
