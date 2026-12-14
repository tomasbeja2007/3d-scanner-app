import Foundation
import SwiftData
import HomeScanCore

/// Files of one project:
/// Documents/Projects/<uuid>/
///   geometry.json            Core ProjectGeometry (source of truth for everything downstream of capture)
///   rooms/<roomId>.json      CapturedRoom JSON as RoomPlan produced it (kept for re-merging)
///   panos/<spotId>.jpg       4096×2048 equirect with GPano XMP
///   worldmap.arworldmap      last ARWorldMap (relocalisation)
///   keyframes/…              Nerfstudio frames + frames.json
///   structure.usdz           last merged RoomPlan export
///   cover.jpg                dollhouse cover from the viewer
///   exports/                 last export package
struct ProjectFiles: Sendable {
    let root: URL
    var geometry: URL { root.appending(path: "geometry.json") }
    var rooms: URL { root.appending(path: "rooms", directoryHint: .isDirectory) }
    var panos: URL { root.appending(path: "panos", directoryHint: .isDirectory) }
    var worldMap: URL { root.appending(path: "worldmap.arworldmap") }
    var keyframes: URL { root.appending(path: "keyframes", directoryHint: .isDirectory) }
    var structureUSDZ: URL { root.appending(path: "structure.usdz") }
    var cover: URL { root.appending(path: "cover.jpg") }
    var exports: URL { root.appending(path: "exports", directoryHint: .isDirectory) }
    func capturedRoom(_ roomId: String) -> URL { rooms.appending(path: "\(roomId).json") }
    func pano(_ spotId: String) -> URL { panos.appending(path: "\(spotId).jpg") }
}

enum ProjectStoreError: LocalizedError {
    case missingGeometry
    var errorDescription: String? { String(localized: "This project has no rooms yet. Scan a room to start.") }
}

/// Reads and writes project folders. All file work is small (JSON) except panoramas and exports,
/// which their writers handle off the main actor.
@Observable
final class ProjectStore {
    let baseURL: URL
    /// Bumped on every geometry save so views reload.
    private(set) var revision = 0
    /// Decoded geometry per project; views read it many times per frame during capture.
    /// Cleared by `save` and `delete`, the only writers of geometry.json.
    @ObservationIgnored private var cache: [UUID: ProjectGeometry] = [:]

    init(baseURL: URL = URL.documentsDirectory.appending(path: "Projects", directoryHint: .isDirectory)) {
        self.baseURL = baseURL
        try? FileManager.default.createDirectory(at: baseURL, withIntermediateDirectories: true)
    }

    func files(_ id: UUID) -> ProjectFiles { ProjectFiles(root: baseURL.appending(path: id.uuidString, directoryHint: .isDirectory)) }

    func prepareFolders(_ id: UUID) throws {
        let f = files(id)
        for dir in [f.root, f.rooms, f.panos, f.keyframes, f.exports] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }

    func geometry(for project: Project) -> ProjectGeometry {
        _ = revision // observe saves
        let f = files(project.id)
        if var g = cache[project.id] ?? (try? Data(contentsOf: f.geometry)).flatMap({ try? ProjectGeometry.decode($0) }) {
            cache[project.id] = g
            g.title = project.title
            g.reference = project.reference.isEmpty ? nil : project.reference
            g.address = project.address.isEmpty ? nil : project.address
            return g
        }
        return ProjectGeometry(title: project.title, reference: project.reference.isEmpty ? nil : project.reference,
                               address: project.address.isEmpty ? nil : project.address)
    }

    func save(_ geometry: ProjectGeometry, for project: Project) throws {
        try prepareFolders(project.id)
        try geometry.encoded(pretty: true).write(to: files(project.id).geometry, options: .atomic)
        cache[project.id] = geometry
        refreshSummary(project, geometry: geometry)
        revision += 1
    }

    func refreshSummary(_ project: Project, geometry g: ProjectGeometry) {
        let s = AreaSummary(rooms: g.rooms, tipologiaOverride: project.tipologiaOverride)
        project.tipologia = s.tipologia
        project.areaInterior = s.interior
        project.roomCount = s.interiorRoomCount
        project.spotCount = s.spotCount
        project.updatedAt = .now
    }

    func delete(_ project: Project, in context: ModelContext) {
        try? FileManager.default.removeItem(at: files(project.id).root)
        cache[project.id] = nil
        context.delete(project)
        try? context.save()
        revision += 1
    }

    /// Bytes used by a project folder.
    func size(of project: Project) -> Int64 { Self.folderSize(files(project.id).root) }

    nonisolated static func folderSize(_ url: URL) -> Int64 {
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey]) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in e {
            let v = try? file.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey])
            if v?.isRegularFile == true { total += Int64(v?.totalFileAllocatedSize ?? 0) }
        }
        return total
    }

    /// Removes old export packages (Settings › Storage).
    func clearExports(_ project: Project) {
        let dir = files(project.id).exports
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    func hasCover(_ project: Project) -> Bool { FileManager.default.fileExists(atPath: files(project.id).cover.path(percentEncoded: false)) }
}
