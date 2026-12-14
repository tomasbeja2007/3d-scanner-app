import Foundation
import HomeScanCore

/// The offline tour: the bundled viewer template + TourData with panoramas as 2048×1024 q0.8 data URLs.
/// One self-contained HTML file, typically 8–15 MB with a few panoramas.
enum TourHTMLBuilder {
    nonisolated static let exportPanoWidth = 2048

    nonisolated static func template() throws -> String {
        guard let url = Bundle.main.url(forResource: "viewer", withExtension: "html") else { throw CocoaError(.fileNoSuchFile) }
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// - Parameter panoFolder: project folder the spots' relative `pano` paths resolve against.
    nonisolated static func build(template: String, geometry g: ProjectGeometry, panoFolder: URL, lang: ExportLanguage, showAddress: Bool,
                                  tipologiaOverride: String?, contact: TourData.Contact?) throws -> String {
        var urls: [String: String] = [:]
        for (_, spot) in g.allSpots {
            let file = panoFolder.appending(path: spot.pano)
            guard let data = try? Data(contentsOf: file) else { continue }
            let small = JPEG.resizedPano(data, width: exportPanoWidth, quality: 0.8) ?? data
            urls[spot.id] = "data:image/jpeg;base64," + small.base64EncodedString()
        }
        let tour = TourDataBuilder.build(geometry: g, lang: lang, showAddress: showAddress, tipologiaOverride: tipologiaOverride,
                                         contact: contact, panoURL: { urls[$0.id] ?? $0.pano })
        return try TourData.inject(tour, into: template)
    }

    /// In-app viewer: same template, panoramas referenced as files next to it (full 4096 resolution).
    nonisolated static func buildInApp(template: String, geometry g: ProjectGeometry, lang: ExportLanguage, contact: TourData.Contact?) throws -> String {
        let tour = TourDataBuilder.build(geometry: g, lang: lang, showAddress: true, contact: contact, panoURL: { $0.pano })
        return try TourData.inject(tour, into: template)
    }
}
