import Foundation
import SwiftData

/// List-level project record. Geometry, panoramas and captures live on disk (see ProjectStore);
/// the cached numbers here keep the Projects screen fast.
@Model
final class Project {
    @Attribute(.unique) var id: UUID
    var title: String
    var reference: String
    var address: String
    var plannedFloors: Int
    var createdAt: Date
    var updatedAt: Date
    var isDemo: Bool
    var tipologiaOverride: String?
    // Cached summary
    var tipologia: String
    var areaInterior: Double
    var roomCount: Int
    var spotCount: Int
    /// Rooms scanned but not yet merged (StructureBuilder fell back to raw union, or not run yet).
    var needsMerge: Bool
    /// Number of ARKit sections (1 unless relocalisation failed and a new section was started).
    var sectionCount: Int

    init(id: UUID = UUID(), title: String, reference: String = "", address: String = "", plannedFloors: Int = 1, isDemo: Bool = false) {
        self.id = id
        self.title = title
        self.reference = reference
        self.address = address
        self.plannedFloors = plannedFloors
        self.createdAt = .now
        self.updatedAt = .now
        self.isDemo = isDemo
        self.tipologia = "T0"
        self.areaInterior = 0
        self.roomCount = 0
        self.spotCount = 0
        self.needsMerge = false
        self.sectionCount = 1
    }
}
