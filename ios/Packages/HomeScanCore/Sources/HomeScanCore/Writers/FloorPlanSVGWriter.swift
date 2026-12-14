import Foundation

/// Light, printable A4 floor plan as SVG (millimetre user units, y down).
public enum FloorPlanSVGWriter {
    public static func write(_ L: FloorPlanLayout) -> String {
        let W = L.pageWidthMM, H = L.pageHeightMM
        let ink = CoreTokens.planInk.hex, muted = CoreTokens.planMuted.hex, fill = CoreTokens.planFill.hex, paper = CoreTokens.planPaper.hex
        let k = L.mmPerMetre
        var s = """
        <?xml version="1.0" encoding="UTF-8"?>
        <svg xmlns="http://www.w3.org/2000/svg" width="\(n(W))mm" height="\(n(H))mm" viewBox="0 0 \(n(W)) \(n(H))" font-family="Inter, Helvetica Neue, Helvetica, Arial, sans-serif">
        <title>\(xml(L.title))</title>
        <rect width="\(n(W))" height="\(n(H))" fill="\(paper)"/>

        """
        s += "<g id=\"rooms\">\n"
        for r in L.rooms {
            s += "<path d=\"\(path(r.polygon.map(L.page)))\" fill=\"\(r.exterior ? paper : fill)\"\(r.exterior ? " stroke=\"\(muted)\" stroke-width=\"0.2\" stroke-dasharray=\"1 0.8\"" : "")/>\n"
        }
        s += "</g>\n<g id=\"walls\" fill=\"\(ink)\">\n"
        for w in L.walls { s += "<path d=\"\(path(w.polygon.map(L.page)))\"/>\n" }
        s += "</g>\n<g id=\"windows\" stroke=\"\(ink)\" stroke-width=\"0.18\">\n"
        for win in L.windows {
            s += "<path d=\"\(path(win.outline.map(L.page)))\" fill=\"\(paper)\"/>\n"
            s += line(L.page(win.line1.0), L.page(win.line1.1)) + line(L.page(win.line2.0), L.page(win.line2.1))
        }
        s += "</g>\n<g id=\"doors\" stroke=\"\(ink)\" stroke-width=\"0.18\" fill=\"none\">\n"
        for d in L.doors {
            let h = L.page(d.hinge), a = L.page(d.leafEnd), b = L.page(d.closedEnd), r = d.radius * k
            // Sweep from the open leaf to the closed position, the short way round.
            let sweep = (a - h).cross(b - h) > 0 ? 1 : 0
            s += line(h, a)
            s += "<path d=\"M\(n(a.x)) \(n(a.y)) A\(n(r)) \(n(r)) 0 0 \(sweep) \(n(b.x)) \(n(b.y))\" stroke-dasharray=\"0.8 0.6\"/>\n"
        }
        s += "</g>\n<g id=\"labels\" text-anchor=\"middle\">\n"
        for l in L.labels {
            let p = L.page(l.position)
            let ns = FloorPlanLayout.nameSizeM * k * l.scale, asz = FloorPlanLayout.areaSizeM * k * l.scale
            s += "<text x=\"\(n(p.x))\" y=\"\(n(p.y - asz * 0.15))\" font-size=\"\(n(ns))\" font-weight=\"600\" fill=\"\(ink)\">\(xml(l.name))</text>\n"
            s += "<text x=\"\(n(p.x))\" y=\"\(n(p.y + asz * 1.15))\" font-size=\"\(n(asz))\" fill=\"\(muted)\">\(xml(l.area))</text>\n"
        }
        s += "</g>\n"

        // Scale bar + north arrow (bottom-left of the drawing area)
        let m = FloorPlanLayout.marginMM
        let barY = H - m - FloorPlanLayout.titleBlockMM + 8
        let barLen = L.scaleBarMetres * k
        s += "<g id=\"scale\" fill=\"\(ink)\" font-size=\"2.4\">\n"
        s += "<rect x=\"\(n(m))\" y=\"\(n(barY))\" width=\"\(n(barLen / 2))\" height=\"1.2\"/>"
        s += "<rect x=\"\(n(m + barLen / 2))\" y=\"\(n(barY))\" width=\"\(n(barLen / 2))\" height=\"1.2\" fill=\"none\" stroke=\"\(ink)\" stroke-width=\"0.2\"/>\n"
        s += "<text x=\"\(n(m))\" y=\"\(n(barY - 1.2))\">0</text><text x=\"\(n(m + barLen))\" y=\"\(n(barY - 1.2))\" text-anchor=\"middle\">\(CoreStrings.decimal(L.scaleBarMetres, L.language, digits: 0)) m</text>\n"
        s += "<text x=\"\(n(m + barLen + 4))\" y=\"\(n(barY + 1.2))\" fill=\"\(muted)\">\(xml(L.scaleText))</text>\n"
        let nx = W - m - 4, ny = barY - 2
        s += "<path d=\"M\(n(nx)) \(n(ny - 4)) L\(n(nx + 2)) \(n(ny + 2)) L\(n(nx)) \(n(ny + 0.8)) L\(n(nx - 2)) \(n(ny + 2)) Z\"/>"
        s += "<text x=\"\(n(nx))\" y=\"\(n(ny + 6))\" text-anchor=\"middle\" font-size=\"2.6\" font-weight=\"600\">N</text>\n</g>\n"

        // Title block
        let ty = H - m - FloorPlanLayout.titleBlockMM + 14
        s += "<g id=\"title\" fill=\"\(ink)\">\n"
        s += "<line x1=\"\(n(m))\" y1=\"\(n(ty - 2))\" x2=\"\(n(W - m))\" y2=\"\(n(ty - 2))\" stroke=\"\(muted)\" stroke-width=\"0.15\"/>\n"
        s += "<text x=\"\(n(m))\" y=\"\(n(ty + 5))\" font-size=\"5\" font-weight=\"700\">\(xml(L.title))</text>\n"
        s += "<text x=\"\(n(m))\" y=\"\(n(ty + 10.5))\" font-size=\"3\" fill=\"\(muted)\">\(xml(L.subtitle))</text>\n"
        s += "<text x=\"\(n(W - m))\" y=\"\(n(ty + 5))\" font-size=\"4\" font-weight=\"600\" text-anchor=\"end\">\(xml(L.totals))</text>\n"
        s += "<text x=\"\(n(W - m))\" y=\"\(n(ty + 10.5))\" font-size=\"2.6\" fill=\"\(muted)\" text-anchor=\"end\">\(xml(L.disclaimer)) · \(xml(L.footer))</text>\n"
        s += "</g>\n</svg>\n"
        return s
    }

    static func path(_ p: [Vec2]) -> String {
        guard let f = p.first else { return "" }
        return "M\(n(f.x)) \(n(f.y))" + p.dropFirst().map { " L\(n($0.x)) \(n($0.y))" }.joined() + " Z"
    }
    static func line(_ a: Vec2, _ b: Vec2) -> String {
        "<line x1=\"\(n(a.x))\" y1=\"\(n(a.y))\" x2=\"\(n(b.x))\" y2=\"\(n(b.y))\"/>\n"
    }
    static func n(_ v: Double) -> String {
        let r = v.rounded(toPlaces: 2)
        return r == r.rounded() ? String(Int(r)) : String(r)
    }
    static func xml(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
}
