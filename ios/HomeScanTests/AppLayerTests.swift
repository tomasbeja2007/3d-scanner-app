import Testing
import Foundation
import UIKit
@testable import HomeScan
import HomeScanCore

/// App-layer tests (run in the Simulator with -HomeScanMockHardware). Core has its own suite on Linux.
@MainActor
struct AppLayerTests {
    static func demoGeometry() throws -> ProjectGeometry {
        let dir = try #require(Bundle.main.url(forResource: "DemoProject", withExtension: nil))
        return try ProjectGeometry.decode(Data(contentsOf: dir.appending(path: "geometry.json")))
    }

    static func tempDir() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "hs-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func whatsAppNumbers() {
        #expect(AppSettings.whatsAppNumber("+351 912 345 678") == "351912345678")
        #expect(AppSettings.whatsAppNumber("912 345 678") == "351912345678")
        #expect(AppSettings.whatsAppNumber("00351912345678") == "351912345678")
        #expect(AppSettings.whatsAppNumber("12") == nil)
        #expect(AppSettings.whatsAppNumber(nil) == nil)
    }

    @Test func viewerTemplateHasOneMarker() throws {
        let html = try TourHTMLBuilder.template()
        #expect(html.components(separatedBy: TourData.marker).count == 2)
        #expect(!html.contains("http://") || !html.contains("<script src=\"http"))
    }

    @Test func tourEmbedsPanoramasAsDataURLs() throws {
        let g = try Self.demoGeometry()
        let root = try #require(Bundle.main.url(forResource: "DemoProject", withExtension: nil))
        // The fixture references panos/<file>.jpg relative to DemoProject/.
        let html = try TourHTMLBuilder.build(template: TourHTMLBuilder.template(), geometry: g, panoFolder: root, lang: .pt,
                                             showAddress: false, tipologiaOverride: nil,
                                             contact: .init(name: "Ana Ribeiro", phone: "+351 912 345 678", whatsapp: "351912345678"))
        #expect(!html.contains(TourData.marker))
        #expect(html.contains("data:image/jpeg;base64,"))
        #expect(html.contains("Ana Ribeiro"))
    }

    @Test func plannedFilesAreWritten() async throws {
        let g = try Self.demoGeometry()
        let out = try Self.tempDir()
        defer { try? FileManager.default.removeItem(at: out) }
        let formats: [ExportFormat] = [.planPDF, .planPNG, .svg, .dxf, .glb, .obj, .csv]
        let planned = ExportPlanner.files(for: formats, geometry: g)
        for f in formats {
            let job = ExportJob(format: f, geometry: g, root: out, structureUSDZ: out.appending(path: "none.usdz"),
                                keyframes: out, rooms: out,
                                options: ExportOptions(formats: Set(formats), language: .pt, showAddress: true, contact: nil, tipologiaOverride: nil),
                                template: nil, destination: out, paths: planned.filter { $0.format == f }.map(\.path),
                                packageFolder: out.appending(path: "tour"))
            let urls = try await ExportJob.produce(job)
            #expect(!urls.isEmpty)
            for u in urls {
                let size = try #require(try u.resourceValues(forKeys: [.fileSizeKey]).fileSize)
                #expect(size > 100, "\(u.lastPathComponent) is too small")
            }
        }
        let pdf = try Data(contentsOf: out.appending(path: try #require(planned.first { $0.format == .planPDF }).path))
        #expect(pdf.starts(with: Data("%PDF".utf8)))
        let png = try Data(contentsOf: out.appending(path: try #require(planned.first { $0.format == .planPNG }).path))
        let image = try #require(UIImage(data: png))
        // A4 landscape at 200 dpi.
        #expect(abs(image.size.width - 2339) <= 2)
    }

    @Test func zipperMakesAZip() throws {
        let dir = try Self.tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let folder = dir.appending(path: "pkg", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for i in 0..<4 { try Data("file \(i)".utf8).write(to: folder.appending(path: "f\(i).txt")) }
        let zip = dir.appending(path: "out.zip")
        try Zipper.zip(folder: folder, to: zip)
        let head = try Data(contentsOf: zip).prefix(2)
        #expect(head == Data("PK".utf8))
    }

    @Test func areaFormattingUsesLocaleAndUnit() {
        let s = Fmt.area(42.25)
        #expect(s.contains("m²"))
        #expect(s.contains("42"))
    }
}
