import Foundation

/// AutoCAD R12 ASCII DXF (AC1009) — the most widely readable flavour.
/// Coordinates: `plan_x = world.x`, `plan_y = −world.z`, metres (R12 has no units header; the TITLE layer says so).
/// Layers: WALLS, DOORS, WINDOWS, ROOM_NAMES, AREAS, TITLE. Text is Windows-1252 ($DWGCODEPAGE ANSI_1252).
public enum DXFWriter {
    public static let layers: [(name: String, color: Int)] = [("WALLS", 7), ("DOORS", 3), ("WINDOWS", 5), ("ROOM_NAMES", 7), ("AREAS", 8), ("TITLE", 8)]

    /// One layout per piso; pisos are laid side by side along +x with a 3 m gap.
    public static func write(_ layouts: [FloorPlanLayout]) -> Data {
        var e = Entities()
        var xOffset = 0.0
        var lo = Vec2(Double.infinity, Double.infinity), hi = Vec2(-Double.infinity, -Double.infinity)
        for L in layouts {
            let dx = xOffset - L.boundsMin.x
            func P(_ p: Vec2) -> Vec2 { Vec2(p.x + dx, -p.y) }
            for w in L.walls { e.polyline("WALLS", w.polygon.map(P), closed: true) }
            for win in L.windows {
                e.polyline("WINDOWS", win.outline.map(P), closed: true)
                e.line("WINDOWS", P(win.line1.0), P(win.line1.1))
                e.line("WINDOWS", P(win.line2.0), P(win.line2.1))
            }
            for d in L.doors {
                let h = P(d.hinge), a = P(d.leafEnd), b = P(d.closedEnd)
                e.line("DOORS", h, a)
                var a0 = atan2(a.y - h.y, a.x - h.x).degrees, a1 = atan2(b.y - h.y, b.x - h.x).degrees
                // DXF arcs run counter-clockwise from start to end; keep the 90° sweep.
                var sweep = a1 - a0
                while sweep < 0 { sweep += 360 }
                if sweep > 180 { swap(&a0, &a1) }
                e.arc("DOORS", h, d.radius, norm(a0), norm(a1))
            }
            for l in L.labels {
                let p = P(l.position)
                e.text("ROOM_NAMES", Vec2(p.x, p.y + FloorPlanLayout.areaSizeM * 0.2 * l.scale), FloorPlanLayout.nameSizeM * l.scale, l.name)
                e.text("AREAS", Vec2(p.x, p.y - FloorPlanLayout.areaSizeM * 1.1 * l.scale), FloorPlanLayout.areaSizeM * l.scale, l.area)
            }
            let tx = xOffset, ty = -L.boundsMax.y - 1.0
            e.text("TITLE", Vec2(tx, ty), 0.35, L.title, centred: false)
            e.text("TITLE", Vec2(tx, ty - 0.5), 0.22, L.subtitle, centred: false)
            e.text("TITLE", Vec2(tx, ty - 0.9), 0.22, L.totals, centred: false)
            e.text("TITLE", Vec2(tx, ty - 1.3), 0.18, "\(CoreStrings.get(.units, L.language)) · \(L.disclaimer)", centred: false)
            lo = Vec2(min(lo.x, xOffset), min(lo.y, ty - 1.5)); hi = Vec2(max(hi.x, xOffset + L.boundsMax.x - L.boundsMin.x), max(hi.y, -L.boundsMin.y))
            xOffset += (L.boundsMax.x - L.boundsMin.x) + 3
        }
        if lo.x == .infinity { lo = .zero; hi = .zero }

        var s = ""
        func g(_ code: Int, _ v: String) { s += "\(String(repeating: " ", count: max(0, 3 - String(code).count)))\(code)\n\(v)\n" }
        g(0, "SECTION"); g(2, "HEADER")
        g(9, "$ACADVER"); g(1, "AC1009")
        g(9, "$DWGCODEPAGE"); g(3, "ANSI_1252")
        g(9, "$INSBASE"); g(10, "0.0"); g(20, "0.0"); g(30, "0.0")
        g(9, "$EXTMIN"); g(10, f(lo.x)); g(20, f(lo.y)); g(30, "0.0")
        g(9, "$EXTMAX"); g(10, f(hi.x)); g(20, f(hi.y)); g(30, "0.0")
        g(0, "ENDSEC")
        g(0, "SECTION"); g(2, "TABLES")
        g(0, "TABLE"); g(2, "LTYPE"); g(70, "1")
        g(0, "LTYPE"); g(2, "CONTINUOUS"); g(70, "0"); g(3, "Solid line"); g(72, "65"); g(73, "0"); g(40, "0.0")
        g(0, "ENDTAB")
        g(0, "TABLE"); g(2, "LAYER"); g(70, "\(layers.count + 1)")
        g(0, "LAYER"); g(2, "0"); g(70, "0"); g(62, "7"); g(6, "CONTINUOUS")
        for l in layers { g(0, "LAYER"); g(2, l.name); g(70, "0"); g(62, "\(l.color)"); g(6, "CONTINUOUS") }
        g(0, "ENDTAB")
        g(0, "TABLE"); g(2, "STYLE"); g(70, "1")
        g(0, "STYLE"); g(2, "STANDARD"); g(70, "0"); g(40, "0.0"); g(41, "1.0"); g(50, "0.0"); g(71, "0"); g(42, "0.2"); g(3, "txt"); g(4, "")
        g(0, "ENDTAB")
        g(0, "ENDSEC")
        g(0, "SECTION"); g(2, "ENTITIES")
        for item in e.items { for (c, v) in item { g(c, v) } }
        g(0, "ENDSEC")
        g(0, "EOF")
        return s.data(using: .windowsCP1252, allowLossyConversion: true) ?? Data(s.utf8)
    }

    static func norm(_ a: Double) -> Double { var x = a.truncatingRemainder(dividingBy: 360); if x < 0 { x += 360 }; return x.rounded(toPlaces: 4) }
    static func f(_ v: Double) -> String { String(v.rounded(toPlaces: 4)) }

    struct Entities {
        var items: [[(Int, String)]] = []
        mutating func line(_ layer: String, _ a: Vec2, _ b: Vec2) {
            items.append([(0, "LINE"), (8, layer), (10, f(a.x)), (20, f(a.y)), (30, "0.0"), (11, f(b.x)), (21, f(b.y)), (31, "0.0")])
        }
        mutating func polyline(_ layer: String, _ pts: [Vec2], closed: Bool) {
            var it: [(Int, String)] = [(0, "POLYLINE"), (8, layer), (66, "1"), (10, "0.0"), (20, "0.0"), (30, "0.0"), (70, closed ? "1" : "0")]
            for p in pts { it += [(0, "VERTEX"), (8, layer), (10, f(p.x)), (20, f(p.y)), (30, "0.0")] }
            it += [(0, "SEQEND"), (8, layer)]
            items.append(it)
        }
        mutating func arc(_ layer: String, _ c: Vec2, _ r: Double, _ a0: Double, _ a1: Double) {
            items.append([(0, "ARC"), (8, layer), (10, f(c.x)), (20, f(c.y)), (30, "0.0"), (40, f(r)), (50, f(a0)), (51, f(a1))])
        }
        mutating func text(_ layer: String, _ p: Vec2, _ h: Double, _ t: String, centred: Bool = true) {
            let clean = t.replacingOccurrences(of: "\n", with: " ")
            if centred {
                items.append([(0, "TEXT"), (8, layer), (10, f(p.x)), (20, f(p.y)), (30, "0.0"), (40, f(h)), (1, clean), (72, "1"), (11, f(p.x)), (21, f(p.y)), (31, "0.0")])
            } else {
                items.append([(0, "TEXT"), (8, layer), (10, f(p.x)), (20, f(p.y)), (30, "0.0"), (40, f(h)), (1, clean)])
            }
        }
    }
}
