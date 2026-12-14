import Foundation
import ModelIO
import HomeScanCore

/// USDZ: the merged RoomPlan export (`structure.usdz`, parametric, with RoomPlan's own materials) when
/// present; otherwise our Core mesh converted through ModelIO (OBJ → USDZ). The fallback is behind this
/// one function because ModelIO's USDZ export support is the uncertain part (see KNOWN_RISKS).
enum USDZExporter {
    enum USDZError: LocalizedError {
        case unsupported
        var errorDescription: String? { String(localized: "This iPhone could not write a USDZ file. Export GLB or OBJ instead.") }
    }

    nonisolated static func write(geometry g: ProjectGeometry, structure: URL?, language: ExportLanguage, to url: URL) throws {
        try? FileManager.default.removeItem(at: url)
        if let structure, FileManager.default.fileExists(atPath: structure.path(percentEncoded: false)) {
            try FileManager.default.copyItem(at: structure, to: url)
            return
        }
        guard MDLAsset.canExportFileExtension("usdz") else { throw USDZError.unsupported }
        let tmp = FileManager.default.temporaryDirectory.appending(path: "usdz-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        let mesh = HouseMeshBuilder.build(g, language: language)
        let obj = tmp.appending(path: "model.obj")
        try OBJWriter.write(mesh, mtlFileName: "model.mtl").write(to: obj, atomically: true, encoding: .utf8)
        try OBJWriter.writeMTL(mesh).write(to: tmp.appending(path: "model.mtl"), atomically: true, encoding: .utf8)
        let asset = MDLAsset(url: obj)
        try asset.export(to: url)
    }
}
