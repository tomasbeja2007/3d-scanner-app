import Foundation
import Observation
import HomeScanCore
import os

struct ExportOptions: Sendable, Equatable {
    var formats: Set<ExportFormat>
    var language: ExportLanguage
    var showAddress: Bool
    var contact: TourData.Contact?
    var tipologiaOverride: String?
}

enum ExportRowState: Equatable, Sendable {
    case idle, queued, working, done(bytes: Int64), failed(String)
}

struct ExportResult: Sendable {
    /// exports/<timestamp>/
    var folder: URL
    /// What the share sheet gets: the files, or one zip when there are more than 3.
    var shareItems: [URL]
    var fileCount: Int
    var zipped: Bool
    /// Self-contained tour package (index.html + tour-data.json + panos/), when the tour was exported.
    var tourPackage: URL?
}

/// Produces every selected format into a fresh folder, one row at a time so the sheet can show progress.
/// Heavy work runs off the main actor; only row state changes happen here.
@Observable
final class ExportService {
    private(set) var rows: [ExportFormat: ExportRowState] = [:]
    private(set) var isRunning = false
    private(set) var result: ExportResult?
    private(set) var lastError: String?

    func reset() { rows = [:]; result = nil; lastError = nil }

    func estimates(geometry g: ProjectGeometry, files: ProjectFiles) -> [ExportFormat: Int] {
        let panoBytes = g.allSpots.map { Int((try? files.root.appending(path: $0.spot.pano).resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 1_800_000) }
        let keyframes = (try? FileManager.default.contentsOfDirectory(atPath: files.keyframes.appending(path: "images").path(percentEncoded: false)).count) ?? 0
        let raw = (try? FileManager.default.contentsOfDirectory(at: files.rooms, includingPropertiesForKeys: [.fileSizeKey]))?
            .reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) } ?? 0
        let input = ExportEstimateInput(geometry: g, panoBytes: panoBytes, keyframeCount: keyframes, rawRoomBytes: raw)
        var out: [ExportFormat: Int] = [:]
        for f in ExportFormat.allCases { out[f] = ExportPlanner.estimatedBytes(f, input) }
        return out
    }

    /// Formats that cannot be produced for this project (and why), shown disabled in the sheet.
    static func unavailable(geometry g: ProjectGeometry, files: ProjectFiles) -> [ExportFormat: LocalizedStringResource] {
        var out: [ExportFormat: LocalizedStringResource] = [:]
        if g.allSpots.isEmpty { out[.panoJPEG] = "Add a 360° spot first" }
        let frames = files.keyframes.appending(path: "frames.json")
        if !FileManager.default.fileExists(atPath: frames.path(percentEncoded: false)) { out[.captureZIP] = "No capture frames in this project" }
        let rooms = (try? FileManager.default.contentsOfDirectory(atPath: files.rooms.path(percentEncoded: false))) ?? []
        if !rooms.contains(where: { $0.hasSuffix(".json") }) { out[.rawJSON] = "Only available for rooms scanned on this iPhone" }
        return out
    }

    func run(geometry g: ProjectGeometry, files: ProjectFiles, options: ExportOptions) async {
        guard !isRunning else { return }
        isRunning = true
        defer { isRunning = false }
        lastError = nil
        result = nil
        let ordered = ExportFormat.allCases.filter { options.formats.contains($0) }
        rows = Dictionary(uniqueKeysWithValues: ordered.map { ($0, .queued) })

        let stamp = Date.now.formatted(.iso8601.year().month().day().dateSeparator(.dash).time(includingFractionalSeconds: false).timeSeparator(.omitted))
            .replacingOccurrences(of: "T", with: "-")
        let folder = files.exports.appending(path: stamp, directoryHint: .isDirectory)
        let shareDir = folder.appending(path: ExportPlanner.slug(g.title), directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: shareDir, withIntermediateDirectories: true)
        } catch {
            lastError = String(localized: "Could not create the export folder. Free some space and try again.")
            return
        }
        let template: String? = options.formats.contains(.tour) ? try? TourHTMLBuilder.template() : nil
        let planned = ExportPlanner.files(for: ordered, geometry: g)
        var written: [URL] = []
        var tourPackage: URL?

        for format in ordered {
            rows[format] = .working
            let job = ExportJob(format: format, geometry: g, root: files.root, structureUSDZ: files.structureUSDZ,
                                keyframes: files.keyframes, rooms: files.rooms, options: options, template: template,
                                destination: shareDir, paths: planned.filter { $0.format == format }.map(\.path),
                                packageFolder: folder.appending(path: ExportPlanner.tourPackageFolder, directoryHint: .isDirectory))
            do {
                let urls = try await ExportJob.produce(job)
                written += urls
                if format == .tour { tourPackage = job.packageFolder }
                let bytes = urls.reduce(Int64(0)) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
                rows[format] = .done(bytes: bytes)
            } catch {
                rows[format] = .failed(error.localizedDescription)
                AppLog.export.error("export \(format.rawValue, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            }
        }

        guard !written.isEmpty else {
            lastError = String(localized: "Nothing was exported. Check the formats above and try again.")
            return
        }
        var share = written
        var zipped = false
        if ExportPlanner.shouldZip(fileCount: written.count) {
            let zip = folder.appending(path: "\(ExportPlanner.slug(g.title)).zip")
            do {
                try await Self.zip(shareDir, to: zip)
                share = [zip]
                zipped = true
            } catch {
                AppLog.export.error("zip failed: \(error.localizedDescription, privacy: .public)")
            }
        }
        result = ExportResult(folder: folder, shareItems: share, fileCount: written.count, zipped: zipped, tourPackage: tourPackage)
    }

    @concurrent nonisolated private static func zip(_ folder: URL, to url: URL) async throws {
        try Zipper.zip(folder: folder, to: url)
    }
}

/// One format's work, fully Sendable so it can leave the main actor.
struct ExportJob: Sendable {
    var format: ExportFormat
    var geometry: ProjectGeometry
    var root: URL
    var structureUSDZ: URL
    var keyframes: URL
    var rooms: URL
    var options: ExportOptions
    var template: String?
    var destination: URL
    var paths: [String]
    var packageFolder: URL

    enum JobError: LocalizedError {
        case missingViewer, nothingToWrite
        var errorDescription: String? {
            switch self {
            case .missingViewer: String(localized: "The tour viewer is missing from this build. Reinstall the app.")
            case .nothingToWrite: String(localized: "There is nothing to export in this format yet.")
            }
        }
    }

    @concurrent nonisolated static func produce(_ job: ExportJob) async throws -> [URL] {
        try job.write()
    }

    nonisolated private func url(_ i: Int = 0) -> URL { destination.appending(path: paths[i]) }

    nonisolated private var floors: [Int] { geometry.floorIndices.isEmpty ? [0] : geometry.floorIndices }

    nonisolated private func layouts() -> [FloorPlanLayout] {
        floors.map { FloorPlanLayout.make(geometry, floorIndex: $0, language: options.language,
                                          tipologiaOverride: options.tipologiaOverride, showAddress: options.showAddress) }
    }

    nonisolated private func write() throws -> [URL] {
        guard !paths.isEmpty else { throw JobError.nothingToWrite }
        let lang = options.language
        switch format {
        case .tour:
            guard let template else { throw JobError.missingViewer }
            let html = try TourHTMLBuilder.build(template: template, geometry: geometry, panoFolder: root, lang: lang,
                                                 showAddress: options.showAddress, tipologiaOverride: options.tipologiaOverride,
                                                 contact: options.contact)
            try html.write(to: url(), atomically: true, encoding: .utf8)
            try writeTourPackage(template: template)
            return [url()]
        case .planPDF:
            try FloorPlanRenderer.pdf(layouts(), title: geometry.title).write(to: url(), options: .atomic)
            return [url()]
        case .planPNG:
            return try zip(layouts(), paths).map { L, p in
                let u = destination.appending(path: p)
                try FloorPlanRenderer.png(L).write(to: u, options: .atomic)
                return u
            }
        case .svg:
            return try zip(layouts(), paths).map { L, p in
                let u = destination.appending(path: p)
                try FloorPlanSVGWriter.write(L).write(to: u, atomically: true, encoding: .utf8)
                return u
            }
        case .dxf:
            try DXFWriter.write(layouts()).write(to: url(), options: .atomic)
            return [url()]
        case .usdz:
            try USDZExporter.write(geometry: geometry, structure: structureUSDZ, language: lang, to: url())
            return [url()]
        case .glb:
            try GLBWriter.write(HouseMeshBuilder.build(geometry, language: lang)).write(to: url(), options: .atomic)
            return [url()]
        case .obj:
            let mesh = HouseMeshBuilder.build(geometry, language: lang)
            let mtl = paths.first { $0.hasSuffix(".mtl") } ?? "house.mtl"
            let obj = paths.first { $0.hasSuffix(".obj") } ?? paths[0]
            try OBJWriter.write(mesh, mtlFileName: mtl).write(to: destination.appending(path: obj), atomically: true, encoding: .utf8)
            try OBJWriter.writeMTL(mesh).write(to: destination.appending(path: mtl), atomically: true, encoding: .utf8)
            return [destination.appending(path: obj), destination.appending(path: mtl)]
        case .panoJPEG:
            let spots = geometry.allSpots
            guard spots.count == paths.count else { throw JobError.nothingToWrite }
            return try zip(spots, paths).map { pair, p in
                let u = destination.appending(path: p)
                try? FileManager.default.removeItem(at: u)
                try FileManager.default.copyItem(at: root.appending(path: pair.spot.pano), to: u)
                return u
            }
        case .csv:
            try Data(RoomsCSVWriter.write(geometry, language: lang).utf8).write(to: url(), options: .atomic)
            return [url()]
        case .rawJSON:
            let files = try FileManager.default.contentsOfDirectory(at: rooms, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
            guard !files.isEmpty else { throw JobError.nothingToWrite }
            // {"rooms":[{"id":"…","capturedRoom":{…}}, …]} — RoomPlan's own Codable JSON, untouched.
            var out = Data("{\"generator\":\"Home Scan\",\"rooms\":[".utf8)
            for (i, f) in files.enumerated() {
                if i > 0 { out.append(Data(",".utf8)) }
                let id = f.deletingPathExtension().lastPathComponent
                out.append(Data("{\"id\":\(jsonString(id)),\"capturedRoom\":".utf8))
                out.append(try Data(contentsOf: f))
                out.append(Data("}".utf8))
            }
            out.append(Data("]}".utf8))
            try out.write(to: url(), options: .atomic)
            return [url()]
        case .captureZIP:
            guard let transforms = try KeyframeRecorder.transformsJSON(folder: keyframes) else { throw JobError.nothingToWrite }
            let staging = FileManager.default.temporaryDirectory.appending(path: "capture-\(UUID().uuidString)", directoryHint: .isDirectory)
            let inner = staging.appending(path: url().deletingPathExtension().lastPathComponent, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: staging) }
            try FileManager.default.copyItem(at: keyframes.appending(path: "images", directoryHint: .isDirectory),
                                             to: inner.appending(path: "images", directoryHint: .isDirectory))
            try transforms.write(to: inner.appending(path: "transforms.json"), options: .atomic)
            try Zipper.zip(folder: inner, to: url())
            return [url()]
        }
    }

    /// tour/index.html + tour/tour-data.json + tour/panos/<spot>.jpg (2048 px). Not shared by default;
    /// it is what a future hosted-tour upload would send.
    nonisolated private func writeTourPackage(template: String) throws {
        let fm = FileManager.default
        let panos = packageFolder.appending(path: "panos", directoryHint: .isDirectory)
        try fm.createDirectory(at: panos, withIntermediateDirectories: true)
        for (_, spot) in geometry.allSpots {
            guard let data = try? Data(contentsOf: root.appending(path: spot.pano)) else { continue }
            let small = JPEG.resizedPano(data, width: TourHTMLBuilder.exportPanoWidth, quality: 0.8) ?? data
            try small.write(to: panos.appending(path: "\(spot.id).jpg"), options: .atomic)
        }
        let tour = TourDataBuilder.build(geometry: geometry, lang: options.language, showAddress: options.showAddress,
                                         tipologiaOverride: options.tipologiaOverride, contact: options.contact,
                                         panoURL: { "panos/\($0.id).jpg" })
        try TourData.inject(tour, into: template).write(to: packageFolder.appending(path: "index.html"), atomically: true, encoding: .utf8)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(tour).write(to: packageFolder.appending(path: "tour-data.json"), options: .atomic)
    }

    nonisolated private func jsonString(_ s: String) -> String {
        String(data: (try? JSONEncoder().encode(s)) ?? Data("\"\"".utf8), encoding: .utf8) ?? "\"\""
    }
}
