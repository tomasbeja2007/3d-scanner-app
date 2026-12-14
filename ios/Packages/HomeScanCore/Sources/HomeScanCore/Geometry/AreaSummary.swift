import Foundation

/// Groups rooms into pisos by floor height: a vertical gap of more than 1.8 m starts a new piso.
/// Split levels (e.g. 0.5 m) stay on the same piso.
public enum FloorClustering {
    public static let gap = 1.8

    /// Returns a piso index for each input height, in input order. Pisos are numbered from the lowest (0).
    public static func cluster(_ heights: [Double]) -> [Int] {
        guard !heights.isEmpty else { return [] }
        let order = heights.indices.sorted { heights[$0] < heights[$1] }
        var result = Array(repeating: 0, count: heights.count)
        var piso = 0
        var last = heights[order[0]]
        for i in order {
            if heights[i] - last > gap { piso += 1 }
            last = heights[i]
            result[i] = piso
        }
        return result
    }

    /// Suggests a piso for a new room given the rooms already assigned.
    public static func suggestFloor(newFloorY: Double, existing: [(floorY: Double, floorIndex: Int)]) -> Int {
        guard let nearest = existing.min(by: { abs($0.floorY - newFloorY) < abs($1.floorY - newFloorY) }) else { return 0 }
        if abs(nearest.floorY - newFloorY) <= gap { return nearest.floorIndex }
        let above = newFloorY > nearest.floorY
        let maxIdx = existing.map(\.floorIndex).max() ?? 0
        let minIdx = existing.map(\.floorIndex).min() ?? 0
        return above ? maxIdx + 1 : max(0, minIdx - 1)
    }
}

public enum Tipologia {
    /// T{number of rooms named Quarto}, T0 if none. An override (user edit) wins.
    public static func code(for rooms: [RoomGeometry], override: String? = nil) -> String {
        if let o = override?.trimmingCharacters(in: .whitespaces), !o.isEmpty { return o }
        let n = rooms.count { RoomNaming.isBedroomName($0.name) }
        return "T\(n)"
    }
}

public struct AreaSummary: Sendable, Hashable, Codable {
    /// Área útil: interior rooms only (excludes Varanda/Terraço).
    public var interior: Double
    public var exterior: Double
    public var interiorRoomCount: Int
    public var exteriorRoomCount: Int
    public var spotCount: Int
    public var tipologia: String

    public init(rooms: [RoomGeometry], tipologiaOverride: String? = nil) {
        interior = rooms.filter { !$0.isExterior }.reduce(0) { $0 + $1.area }
        exterior = rooms.filter(\.isExterior).reduce(0) { $0 + $1.area }
        interiorRoomCount = rooms.count { !$0.isExterior }
        exteriorRoomCount = rooms.count(where: \.isExterior)
        spotCount = rooms.reduce(0) { $0 + $1.spots.count }
        tipologia = Tipologia.code(for: rooms, override: tipologiaOverride)
    }

    /// "T2 · ≈ 74,8 m² · 6 divisões · 4 × 360°" — the project card meta line, in the export language.
    public func metaLine(_ lang: ExportLanguage) -> String {
        let area = CoreStrings.area(interior, lang, approximate: true)
        let rooms = lang == .pt ? "\(interiorRoomCount) \(interiorRoomCount == 1 ? "divisão" : "divisões")" : "\(interiorRoomCount) \(interiorRoomCount == 1 ? "room" : "rooms")"
        return "\(tipologia) · \(area) · \(rooms) · \(spotCount) × 360°"
    }
}
