import UIKit
import HomeScanCore

/// Draws Core's FloorPlanLayout (same primitives as the SVG and DXF writers) with Core Graphics:
/// A4 PDF (one page per piso) and PNG at 200 dpi.
enum FloorPlanRenderer {
    nonisolated static let pointsPerMM = 72.0 / 25.4

    nonisolated static func pdf(_ layouts: [FloorPlanLayout], title: String) -> Data {
        let first = layouts.first
        let bounds = CGRect(x: 0, y: 0, width: (first?.pageWidthMM ?? 297) * pointsPerMM, height: (first?.pageHeightMM ?? 210) * pointsPerMM)
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: title, kCGPDFContextCreator as String: "Home Scan"]
        let renderer = UIGraphicsPDFRenderer(bounds: bounds, format: format)
        return renderer.pdfData { ctx in
            for L in layouts {
                let page = CGRect(x: 0, y: 0, width: L.pageWidthMM * pointsPerMM, height: L.pageHeightMM * pointsPerMM)
                ctx.beginPage(withBounds: page, pageInfo: [:])
                draw(L, in: ctx.cgContext, scale: pointsPerMM)
            }
        }
    }

    nonisolated static func png(_ L: FloorPlanLayout, dpi: Double = 200) -> Data {
        let pxPerMM = dpi / 25.4
        let size = CGSize(width: L.pageWidthMM * pxPerMM, height: L.pageHeightMM * pxPerMM)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).pngData { ctx in
            draw(L, in: ctx.cgContext, scale: pxPerMM)
        }
    }

    /// `scale` = output units per millimetre.
    nonisolated static func draw(_ L: FloorPlanLayout, in g: CGContext, scale k: Double) {
        let ink = UIColor(rgb: CoreTokens.planInk), muted = UIColor(rgb: CoreTokens.planMuted)
        let fill = UIColor(rgb: CoreTokens.planFill), paper = UIColor(rgb: CoreTokens.planPaper)
        func pt(_ v: Vec2) -> CGPoint { let p = L.page(v); return CGPoint(x: p.x * k, y: p.y * k) }
        func path(_ poly: [Vec2]) -> CGPath {
            let p = CGMutablePath()
            p.addLines(between: poly.map(pt)); p.closeSubpath()
            return p
        }
        UIGraphicsPushContext(g)
        defer { UIGraphicsPopContext() }
        g.setFillColor(paper.cgColor)
        g.fill(CGRect(x: 0, y: 0, width: L.pageWidthMM * k, height: L.pageHeightMM * k))

        for r in L.rooms {
            g.addPath(path(r.polygon))
            g.setFillColor((r.exterior ? paper : fill).cgColor)
            g.fillPath()
            if r.exterior {
                g.addPath(path(r.polygon))
                g.setStrokeColor(muted.cgColor); g.setLineWidth(0.2 * k); g.setLineDash(phase: 0, lengths: [1 * k, 0.8 * k])
                g.strokePath()
                g.setLineDash(phase: 0, lengths: [])
            }
        }
        g.setFillColor(ink.cgColor)
        for w in L.walls { g.addPath(path(w.polygon)) }
        g.fillPath()

        g.setStrokeColor(ink.cgColor); g.setLineWidth(0.18 * k)
        for w in L.windows {
            g.addPath(path(w.outline)); g.setFillColor(paper.cgColor); g.drawPath(using: .fillStroke)
            for (a, b) in [w.line1, w.line2] { g.move(to: pt(a)); g.addLine(to: pt(b)) }
            g.strokePath()
        }
        for d in L.doors {
            let h = pt(d.hinge), a = pt(d.leafEnd), b = pt(d.closedEnd)
            g.move(to: h); g.addLine(to: a); g.strokePath()
            let r = d.radius * L.mmPerMetre * k
            let a0 = atan2(a.y - h.y, a.x - h.x), a1 = atan2(b.y - h.y, b.x - h.x)
            var delta = a1 - a0
            while delta > .pi { delta -= 2 * .pi }
            while delta < -.pi { delta += 2 * .pi }
            g.setLineDash(phase: 0, lengths: [0.8 * k, 0.6 * k])
            g.addArc(center: h, radius: r, startAngle: a0, endAngle: a0 + delta, clockwise: delta < 0)
            g.strokePath()
            g.setLineDash(phase: 0, lengths: [])
        }

        for l in L.labels {
            let p = pt(l.position)
            let ns = FloorPlanLayout.nameSizeM * L.mmPerMetre * k * l.scale, asz = FloorPlanLayout.areaSizeM * L.mmPerMetre * k * l.scale
            text(l.name, at: CGPoint(x: p.x, y: p.y - asz * 0.15), size: ns, weight: .semibold, color: ink, anchor: .center)
            text(l.area, at: CGPoint(x: p.x, y: p.y + asz * 1.15), size: asz, weight: .regular, color: muted, anchor: .center)
        }

        // Scale bar + north arrow, title block (mirrors FloorPlanSVGWriter).
        let m = FloorPlanLayout.marginMM
        let barY = L.pageHeightMM - m - FloorPlanLayout.titleBlockMM + 8
        let barLen = L.scaleBarMetres * L.mmPerMetre
        g.setFillColor(ink.cgColor)
        g.fill(CGRect(x: m * k, y: barY * k, width: barLen / 2 * k, height: 1.2 * k))
        g.setLineWidth(0.2 * k)
        g.stroke(CGRect(x: (m + barLen / 2) * k, y: barY * k, width: barLen / 2 * k, height: 1.2 * k))
        text("0", at: CGPoint(x: m * k, y: (barY - 1.2) * k), size: 2.4 * k, weight: .regular, color: ink, anchor: .left)
        text("\(CoreStrings.decimal(L.scaleBarMetres, L.language, digits: 0)) m", at: CGPoint(x: (m + barLen) * k, y: (barY - 1.2) * k), size: 2.4 * k, weight: .regular, color: ink, anchor: .center)
        text(L.scaleText, at: CGPoint(x: (m + barLen + 4) * k, y: (barY + 1.2) * k), size: 2.4 * k, weight: .regular, color: muted, anchor: .left)
        let nx = L.pageWidthMM - m - 4, ny = barY - 2
        let arrow = CGMutablePath()
        arrow.addLines(between: [CGPoint(x: nx * k, y: (ny - 4) * k), CGPoint(x: (nx + 2) * k, y: (ny + 2) * k),
                                 CGPoint(x: nx * k, y: (ny + 0.8) * k), CGPoint(x: (nx - 2) * k, y: (ny + 2) * k)])
        arrow.closeSubpath()
        g.addPath(arrow); g.setFillColor(ink.cgColor); g.fillPath()
        text("N", at: CGPoint(x: nx * k, y: (ny + 6) * k), size: 2.6 * k, weight: .semibold, color: ink, anchor: .center)

        let ty = L.pageHeightMM - m - FloorPlanLayout.titleBlockMM + 14
        g.setStrokeColor(muted.cgColor); g.setLineWidth(0.15 * k)
        g.move(to: CGPoint(x: m * k, y: (ty - 2) * k)); g.addLine(to: CGPoint(x: (L.pageWidthMM - m) * k, y: (ty - 2) * k)); g.strokePath()
        text(L.title, at: CGPoint(x: m * k, y: (ty + 5) * k), size: 5 * k, weight: .bold, color: ink, anchor: .left)
        text(L.subtitle, at: CGPoint(x: m * k, y: (ty + 10.5) * k), size: 3 * k, weight: .regular, color: muted, anchor: .left)
        text(L.totals, at: CGPoint(x: (L.pageWidthMM - m) * k, y: (ty + 5) * k), size: 4 * k, weight: .semibold, color: ink, anchor: .right)
        text("\(L.disclaimer) · \(L.footer)", at: CGPoint(x: (L.pageWidthMM - m) * k, y: (ty + 10.5) * k), size: 2.6 * k, weight: .regular, color: muted, anchor: .right)
    }

    enum Anchor { case left, center, right }

    /// Draws text with its baseline at `p` (SVG semantics).
    nonisolated static func text(_ s: String, at p: CGPoint, size: Double, weight: UIFont.Weight, color: UIColor, anchor: Anchor) {
        let font = UIFont.systemFont(ofSize: size, weight: weight)
        let str = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
        let w = str.size().width
        let x: Double = switch anchor { case .left: p.x; case .center: p.x - w / 2; case .right: p.x - w }
        str.draw(at: CGPoint(x: x, y: p.y - font.ascender))
    }
}

extension UIColor {
    nonisolated convenience init(rgb c: RGBColor) { self.init(red: c.r, green: c.g, blue: c.b, alpha: 1) }
}
