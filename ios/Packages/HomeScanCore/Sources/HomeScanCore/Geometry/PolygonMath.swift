import Foundation

public enum PolygonMath {
    /// Signed shoelace area (positive when counter-clockwise in the x/y plane of the Vec2s).
    public static func signedArea(_ p: [Vec2]) -> Double {
        guard p.count >= 3 else { return 0 }
        var s = 0.0
        for i in 0..<p.count {
            let a = p[i], b = p[(i + 1) % p.count]
            s += a.x * b.y - b.x * a.y
        }
        return s / 2
    }

    /// Absolute area; 0 for degenerate polygons.
    public static func area(_ p: [Vec2]) -> Double { abs(signedArea(p)) }

    /// Area centroid; falls back to the vertex mean for degenerate polygons.
    public static func centroid(_ p: [Vec2]) -> Vec2 {
        guard !p.isEmpty else { return .zero }
        let a = signedArea(p)
        if abs(a) < 1e-9 { return p.reduce(.zero, +) / Double(p.count) }
        var cx = 0.0, cy = 0.0
        for i in 0..<p.count {
            let a0 = p[i], b0 = p[(i + 1) % p.count]
            let f = a0.x * b0.y - b0.x * a0.y
            cx += (a0.x + b0.x) * f; cy += (a0.y + b0.y) * f
        }
        return Vec2(cx / (6 * a), cy / (6 * a))
    }

    /// Even-odd point-in-polygon.
    public static func contains(_ p: [Vec2], _ q: Vec2) -> Bool {
        guard p.count >= 3 else { return false }
        var inside = false
        var j = p.count - 1
        for i in 0..<p.count {
            let a = p[i], b = p[j]
            if (a.y > q.y) != (b.y > q.y), q.x < (b.x - a.x) * (q.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
            j = i
        }
        return inside
    }

    public static func distanceToSegment(_ q: Vec2, _ a: Vec2, _ b: Vec2) -> Double {
        let ab = b - a
        let l2 = ab.dot(ab)
        guard l2 > 1e-18 else { return q.distance(to: a) }
        let t = clamp((q - a).dot(ab) / l2, 0, 1)
        return q.distance(to: a + ab * t)
    }

    public static func distanceToBoundary(_ p: [Vec2], _ q: Vec2) -> Double {
        var d = Double.infinity
        for i in 0..<p.count { d = min(d, distanceToSegment(q, p[i], p[(i + 1) % p.count])) }
        return d
    }

    public static func bounds(_ p: [Vec2]) -> (min: Vec2, max: Vec2) {
        guard let f = p.first else { return (.zero, .zero) }
        var lo = f, hi = f
        for v in p { lo = Vec2(min(lo.x, v.x), min(lo.y, v.y)); hi = Vec2(max(hi.x, v.x), max(hi.y, v.y)) }
        return (lo, hi)
    }

    /// Removes duplicate consecutive points and collinear vertices.
    public static func cleaned(_ p: [Vec2], epsilon: Double = 1e-6) -> [Vec2] {
        var out: [Vec2] = []
        for v in p where out.last.map({ $0.distance(to: v) > epsilon }) ?? true { out.append(v) }
        if out.count > 1, let f = out.first, let l = out.last, f.distance(to: l) <= epsilon { out.removeLast() }
        var changed = true
        while changed && out.count > 3 {
            changed = false
            for i in 0..<out.count {
                let a = out[(i + out.count - 1) % out.count], b = out[i], c = out[(i + 1) % out.count]
                if abs((b - a).cross(c - b)) < epsilon { out.remove(at: i); changed = true; break }
            }
        }
        return out
    }

    /// Ear-clipping triangulation. Returns index triples into `p`, counter-clockwise (in x/y) when the input is.
    /// Works for simple (possibly concave) polygons of either winding.
    public static func triangulate(_ p: [Vec2]) -> [(Int, Int, Int)] {
        let n = p.count
        guard n >= 3 else { return [] }
        let ccw = signedArea(p) >= 0
        var idx = ccw ? Array(0..<n) : Array((0..<n).reversed())
        var tris: [(Int, Int, Int)] = []
        var guardCount = 0
        while idx.count > 3 && guardCount < n * n {
            guardCount += 1
            var clipped = false
            for i in 0..<idx.count {
                let i0 = idx[(i + idx.count - 1) % idx.count], i1 = idx[i], i2 = idx[(i + 1) % idx.count]
                let a = p[i0], b = p[i1], c = p[i2]
                let convex = (b - a).cross(c - b) > 1e-12
                if !convex { continue }
                var containsOther = false
                for j in idx where j != i0 && j != i1 && j != i2 {
                    if pointInTriangle(p[j], a, b, c) { containsOther = true; break }
                }
                if containsOther { continue }
                tris.append((i0, i1, i2))
                idx.remove(at: i)
                clipped = true
                break
            }
            if !clipped { // degenerate leftovers (collinear): drop a vertex to make progress
                idx.remove(at: 0)
            }
        }
        if idx.count == 3 {
            let a = p[idx[0]], b = p[idx[1]], c = p[idx[2]]
            if abs((b - a).cross(c - a)) > 1e-12 { tris.append((idx[0], idx[1], idx[2])) }
        }
        return tris
    }

    static func pointInTriangle(_ q: Vec2, _ a: Vec2, _ b: Vec2, _ c: Vec2) -> Bool {
        let d1 = (b - a).cross(q - a), d2 = (c - b).cross(q - b), d3 = (a - c).cross(q - c)
        let hasNeg = d1 < -1e-12 || d2 < -1e-12 || d3 < -1e-12
        let hasPos = d1 > 1e-12 || d2 > 1e-12 || d3 > 1e-12
        return !(hasNeg && hasPos)
    }

    /// Pole of inaccessibility (point inside the polygon farthest from its edges), by iterative grid refinement.
    /// Deterministic; used for room label placement.
    public static func labelPoint(_ p: [Vec2]) -> Vec2 {
        guard p.count >= 3 else { return centroid(p) }
        let c = centroid(p)
        let (lo, hi) = bounds(p)
        var best = contains(p, c) ? c : p[0]
        var bestD = contains(p, best) ? distanceToBoundary(p, best) : -1
        var cell = max(hi.x - lo.x, hi.y - lo.y) / 16
        var center = Vec2((lo.x + hi.x) / 2, (lo.y + hi.y) / 2)
        var half = max(hi.x - lo.x, hi.y - lo.y) / 2
        for _ in 0..<6 {
            var x = center.x - half
            while x <= center.x + half + 1e-9 {
                var y = center.y - half
                while y <= center.y + half + 1e-9 {
                    let q = Vec2(x, y)
                    if contains(p, q) {
                        // Prefer points near the centroid when distances tie (within 2 cm)
                        let d = distanceToBoundary(p, q) - 0.05 * q.distance(to: c) / max(half, 1e-6)
                        if d > bestD + 1e-9 { bestD = d; best = q }
                    }
                    y += cell
                }
                x += cell
            }
            center = best; half = cell * 2; cell /= 4
        }
        return best
    }
}
