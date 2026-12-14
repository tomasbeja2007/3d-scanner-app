import Foundation

/// Geometry → 2D floor plan primitives, in **plan metres (world x, z)**. Writers map to their page:
/// SVG/PDF use `page(_:)` (y down = world z), DXF uses `(x, −z)`. One layout per piso.
public struct FloorPlanLayout: Sendable {
    public struct RoomFill: Sendable { public var roomId: String; public var polygon: [Vec2]; public var exterior: Bool }
    /// A solid wall piece at floor level (closed polygon, 4 points).
    public struct WallPiece: Sendable { public var wallId: String; public var polygon: [Vec2] }
    /// Window symbol: outline polygon across the wall plus two parallel glazing lines.
    public struct WindowSymbol: Sendable { public var outline: [Vec2]; public var line1: (Vec2, Vec2); public var line2: (Vec2, Vec2) }
    /// Door swing: leaf from `hinge` to `leafEnd`, quarter arc from `leafEnd` to `closedEnd` around `hinge`.
    public struct DoorSymbol: Sendable { public var hinge: Vec2; public var leafEnd: Vec2; public var closedEnd: Vec2; public var radius: Double }
    public struct Label: Sendable {
        public var roomId: String
        public var position: Vec2
        public var name: String
        public var area: String
        /// 1 = full size; smaller for tiny rooms.
        public var scale: Double
        public var exterior: Bool
    }

    public var floorIndex: Int
    public var language: ExportLanguage
    public var rooms: [RoomFill] = []
    public var walls: [WallPiece] = []
    public var windows: [WindowSymbol] = []
    public var doors: [DoorSymbol] = []
    public var labels: [Label] = []
    public var boundsMin: Vec2 = .zero
    public var boundsMax: Vec2 = .zero

    // Title block
    public var title: String = ""
    public var subtitle: String = ""
    public var totals: String = ""
    public var disclaimer: String = ""
    public var footer: String = ""

    // Page (A4, millimetres) and placement
    public var pageWidthMM: Double = 297
    public var pageHeightMM: Double = 210
    /// Architectural scale denominator (1:N).
    public var scaleDenominator: Int = 100
    /// Millimetres on paper per metre.
    public var mmPerMetre: Double { 1000 / Double(scaleDenominator) }
    public var originMM: Vec2 = .zero

    /// Label text sizes in metres (at scale 1).
    public static let nameSizeM = 0.24
    public static let areaSizeM = 0.18
    public static let marginMM = 14.0
    public static let titleBlockMM = 30.0

    /// Plan metres → page millimetres (y down).
    public func page(_ p: Vec2) -> Vec2 {
        Vec2(originMM.x + (p.x - boundsMin.x) * mmPerMetre, originMM.y + (p.y - boundsMin.y) * mmPerMetre)
    }

    // MARK: Build

    public static func make(_ g: ProjectGeometry, floorIndex: Int, language lang: ExportLanguage, tipologiaOverride: String? = nil,
                            showAddress: Bool = true) -> FloorPlanLayout {
        var L = FloorPlanLayout(floorIndex: floorIndex, language: lang)
        let rooms = g.rooms.filter { $0.floorIndex == floorIndex }.sorted { $0.order < $1.order }
        var pts: [Vec2] = []

        for r in rooms {
            L.rooms.append(RoomFill(roomId: r.id, polygon: r.floor, exterior: r.isExterior))
            pts += r.floor
            let centroid = PolygonMath.centroid(r.floor)
            for w in r.walls {
                let len = w.length
                guard len > 1e-6 else { continue }
                let t = w.direction, n = t.perp
                let th = w.effectiveThickness
                pts += [w.start + n * (th / 2), w.end - n * (th / 2)]
                let gaps = WallSegmenter.floorGaps(wall: w, openings: r.openings(on: w)).sorted { $0.u0 < $1.u0 }
                // Solid pieces = [0, len] minus gaps; extend the wall ends by th/2 to close corners.
                var u = -th / 2
                for gap in gaps {
                    if gap.u0 - u > 1e-4 { L.walls.append(WallPiece(wallId: w.id, polygon: rect(w, u, gap.u0, th))) }
                    u = max(u, gap.u1)
                }
                if len + th / 2 - u > 1e-4 { L.walls.append(WallPiece(wallId: w.id, polygon: rect(w, u, len + th / 2, th))) }

                // Room interior side: +1 if the room centroid is on the +n side.
                let side: Double = (centroid - w.start).dot(n) >= 0 ? 1 : -1
                for o in WallSegmenter.clampedOpenings(wall: w, openings: r.openings(on: w)) {
                    if o.kind == .window {
                        let a = w.point(at: o.u0), b = w.point(at: o.u1)
                        let outline = [a + n * (th / 2), b + n * (th / 2), b - n * (th / 2), a - n * (th / 2)]
                        let k = th / 6
                        L.windows.append(WindowSymbol(outline: outline, line1: (a + n * k, b + n * k), line2: (a - n * k, b - n * k)))
                    }
                    if o.kind == .door {
                        let width = o.u1 - o.u0
                        let hinge = w.point(at: o.u0) + n * (side * th / 2)
                        let closed = w.point(at: o.u1) + n * (side * th / 2)
                        let leaf = hinge + n * (side * width)
                        L.doors.append(DoorSymbol(hinge: hinge, leafEnd: leaf, closedEnd: closed, radius: width))
                    }
                }
            }
        }
        let (lo, hi) = PolygonMath.bounds(pts.isEmpty ? [.zero] : pts)
        L.boundsMin = lo; L.boundsMax = hi

        // Labels: pole of inaccessibility, shrunk for small rooms, nudged to avoid overlaps.
        var placed: [(min: Vec2, max: Vec2)] = L.doors.map { d in
            let (a, b) = PolygonMath.bounds([d.hinge, d.leafEnd, d.closedEnd, d.hinge + (d.leafEnd - d.hinge) + (d.closedEnd - d.hinge)])
            return (a, b)
        }
        for r in rooms {
            let name = RoomNaming.displayName(r.name, language: lang)
            let area = CoreStrings.area(r.area, lang)
            let (rlo, rhi) = PolygonMath.bounds(r.floor)
            let roomW = rhi.x - rlo.x, roomH = rhi.y - rlo.y
            let textW = max(Double(name.count) * nameSizeM * 0.6, Double(area.count) * areaSizeM * 0.62) + 0.2
            let textH = nameSizeM + areaSizeM * 1.3
            let scale = clamp(min((roomW * 0.9) / max(textW, 1e-6), (roomH * 0.9) / textH, 1), 0.55, 1)
            let ideal = PolygonMath.labelPoint(r.floor)
            func box(_ p: Vec2) -> (Vec2, Vec2) {
                let hw = textW * scale / 2, hh = textH * scale / 2
                return (Vec2(p.x - hw, p.y - hh), Vec2(p.x + hw, p.y + hh))
            }
            func overlaps(_ b: (Vec2, Vec2)) -> Bool {
                placed.contains { b.0.x < $0.max.x && b.1.x > $0.min.x && b.0.y < $0.max.y && b.1.y > $0.min.y }
            }
            func fits(_ p: Vec2) -> Bool {
                let b = box(p)
                return [b.0, b.1, Vec2(b.0.x, b.1.y), Vec2(b.1.x, b.0.y)].allSatisfy { PolygonMath.contains(r.floor, $0) }
            }
            var pos = ideal
            if overlaps(box(ideal)) || !fits(ideal) {
                // Search outward from the ideal point on a 10 cm grid; take the nearest free spot that fits.
                var best: (Vec2, Double)?
                for i in -25...25 { for j in -25...25 {
                    let c = Vec2(ideal.x + Double(i) * 0.1, ideal.y + Double(j) * 0.1)
                    let d = c.distance(to: ideal)
                    if let b = best, d >= b.1 { continue }
                    if fits(c), !overlaps(box(c)) { best = (c, d) }
                } }
                if let b = best { pos = b.0 }
            }
            placed.append(box(pos))
            L.labels.append(Label(roomId: r.id, position: pos, name: name, area: area, scale: scale, exterior: r.isExterior))
        }

        // Title block
        let summary = AreaSummary(rooms: g.rooms, tipologiaOverride: tipologiaOverride)
        let floorSummary = AreaSummary(rooms: rooms, tipologiaOverride: tipologiaOverride)
        L.title = g.title
        var sub = "\(CoreStrings.get(.floorPlan, lang)) · \(CoreStrings.get(.floor, lang)) \(floorIndex)"
        if showAddress, let a = g.address, !a.isEmpty { sub += " · \(a)" }
        L.subtitle = sub
        var totals = "\(summary.tipologia) · \(CoreStrings.get(.usableArea, lang)) \(CoreStrings.area(floorSummary.interior, lang, approximate: true))"
        if floorSummary.exterior > 0.05 { totals += " + \(CoreStrings.area(floorSummary.exterior, lang)) \(CoreStrings.get(.exterior, lang))" }
        L.totals = totals
        L.disclaimer = CoreStrings.get(.disclaimer, lang)
        L.footer = CoreStrings.get(.madeWith, lang)

        // Page: A4, orientation from the drawing aspect; largest standard scale that fits.
        let wM = max(hi.x - lo.x, 0.5), hM = max(hi.y - lo.y, 0.5)
        L.pageWidthMM = wM >= hM ? 297 : 210
        L.pageHeightMM = wM >= hM ? 210 : 297
        let availW = L.pageWidthMM - 2 * marginMM, availH = L.pageHeightMM - 2 * marginMM - titleBlockMM
        let scales = [20, 25, 50, 75, 100, 125, 150, 200, 250, 300, 400, 500]
        L.scaleDenominator = scales.first { s in wM * 1000 / Double(s) <= availW && hM * 1000 / Double(s) <= availH } ?? 500
        let drawW = wM * L.mmPerMetre, drawH = hM * L.mmPerMetre
        L.originMM = Vec2(marginMM + (availW - drawW) / 2, marginMM + (availH - drawH) / 2)
        return L
    }

    static func rect(_ w: Wall, _ u0: Double, _ u1: Double, _ th: Double) -> [Vec2] {
        let n = w.direction.perp
        let a = w.point(at: u0), b = w.point(at: u1)
        return [a + n * (th / 2), b + n * (th / 2), b - n * (th / 2), a - n * (th / 2)]
    }

    /// Scale bar length in metres (1, 2 or 5) that is 25–60 mm on paper.
    public var scaleBarMetres: Double {
        for m in [1.0, 2.0, 5.0, 10.0] where m * mmPerMetre >= 25 { return m }
        return 10
    }

    /// "1:100"
    public var scaleText: String { "1:\(scaleDenominator) (A4)" }
}
