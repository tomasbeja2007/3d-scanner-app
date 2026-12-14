import Foundation
import SwiftData
import HomeScanCore

/// Installs the bundled demo T2 (Resources/DemoProject) as a normal project.
enum DemoProject {
    static func install(store: ProjectStore, context: ModelContext) throws -> Project {
        guard let dir = Bundle.main.url(forResource: "DemoProject", withExtension: nil),
              let data = try? Data(contentsOf: dir.appending(path: "geometry.json")) else {
            throw CocoaError(.fileNoSuchFile)
        }
        var g = try ProjectGeometry.decode(data)
        let project = Project(title: g.title, reference: g.reference ?? "", address: g.address ?? "", plannedFloors: 1, isDemo: true)
        context.insert(project)
        try store.prepareFolders(project.id)
        let f = store.files(project.id)
        let fm = FileManager.default
        // Panoramas are referenced as "panos/<file>" in the fixture; store them under the spot id.
        for ri in g.rooms.indices {
            for si in g.rooms[ri].spots.indices {
                let spot = g.rooms[ri].spots[si]
                let src = dir.appending(path: spot.pano)
                let dst = f.pano(spot.id)
                if fm.fileExists(atPath: src.path(percentEncoded: false)) && !fm.fileExists(atPath: dst.path(percentEncoded: false)) { try fm.copyItem(at: src, to: dst) }
                g.rooms[ri].spots[si].pano = "panos/\(spot.id).jpg"
            }
        }
        let usdz = dir.appending(path: "demo.usdz")
        if fm.fileExists(atPath: usdz.path(percentEncoded: false)) { try? fm.copyItem(at: usdz, to: f.structureUSDZ) }
        try store.save(g, for: project)
        try context.save()
        return project
    }
}
