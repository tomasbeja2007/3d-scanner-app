import Foundation

// Versioned, Codable project geometry. All plan points are world (x, z) — see COORDINATES.md.

public enum RoomKind: String, Codable, Sendable, CaseIterable {
    case livingRoom, diningRoom, kitchen, bedroom, bathroom, hall, corridor, balcony, storage, office, laundry, other

    /// Decodes unknown raw values as `.other` (forward compatible).
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = RoomKind(rawValue: raw) ?? .other
    }
}

public enum FloorMaterial: String, Codable, Sendable, CaseIterable {
    case wood, laminate, tile, microcement, carpet, other

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = FloorMaterial(rawValue: raw) ?? .other
    }

    public var color: RGBColor {
        switch self {
        case .wood: CoreTokens.floorWood
        case .laminate: CoreTokens.floorLaminate
        case .tile: CoreTokens.floorTile
        case .microcement: CoreTokens.floorMicrocement
        case .carpet: CoreTokens.floorCarpet
        case .other: CoreTokens.floorOther
        }
    }
}

public enum OpeningKind: String, Codable, Sendable, CaseIterable {
    case door, window, opening

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = OpeningKind(rawValue: raw) ?? .opening
    }
}

public struct Wall: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var start: Vec2
    public var end: Vec2
    public var baseY: Double
    public var height: Double
    public var thickness: Double

    public init(id: String, start: Vec2, end: Vec2, baseY: Double = 0, height: Double = 2.6, thickness: Double = 0.12) {
        self.id = id; self.start = start; self.end = end; self.baseY = baseY; self.height = height; self.thickness = thickness
    }
    public var length: Double { start.distance(to: end) }
    public var direction: Vec2 { (end - start).normalized }
    /// Thickness used for geometry: zero-thickness walls get the RoomPlan default of 0.12 m.
    public var effectiveThickness: Double { thickness > 0.001 ? thickness : 0.12 }
    public func point(at offset: Double) -> Vec2 { start + direction * offset }
}

public struct Opening: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var wallId: String
    public var kind: OpeningKind
    /// Distance from the wall's start to the opening's centre (metres).
    public var offset: Double
    public var width: Double
    /// Bottom of the opening above the wall base.
    public var sill: Double
    public var height: Double

    public init(id: String, wallId: String, kind: OpeningKind, offset: Double, width: Double, sill: Double = 0, height: Double = 2.05) {
        self.id = id; self.wallId = wallId; self.kind = kind; self.offset = offset; self.width = width; self.sill = sill; self.height = height
    }
}

public struct RoomObject: Codable, Sendable, Hashable {
    /// RoomPlan object category raw value (sofa, bed, table, storage, ...).
    public var category: String
    public var center: Vec3
    /// (width along local X, height, depth along local Z)
    public var size: Vec3
    /// Rotation about +Y, radians.
    public var yaw: Double

    public init(category: String, center: Vec3, size: Vec3, yaw: Double = 0) {
        self.category = category; self.center = center; self.size = size; self.yaw = yaw
    }
}

public struct Spot: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    /// Mean capture position projected to the room's floor Y.
    public var position: Vec3
    /// Panorama path, relative to the project folder (or a data URL inside exported tours).
    public var pano: String
    public var coverageMinLat: Double
    public var coverageMaxLat: Double

    public init(id: String, position: Vec3, pano: String, coverageMinLat: Double = -90, coverageMaxLat: Double = 90) {
        self.id = id; self.position = position; self.pano = pano; self.coverageMinLat = coverageMinLat; self.coverageMaxLat = coverageMaxLat
    }
}

public struct RoomGeometry: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var kind: RoomKind
    public var floorIndex: Int
    public var material: FloorMaterial
    public var floorY: Double
    public var order: Int
    /// Floor polygon, world (x, z).
    public var floor: [Vec2]
    public var walls: [Wall]
    public var openings: [Opening]
    public var objects: [RoomObject]
    public var spots: [Spot]
    /// Section label in a group that could not be aligned with the rest ("Start a separate section").
    public var section: Int

    public init(id: String, name: String, kind: RoomKind = .other, floorIndex: Int = 0, material: FloorMaterial = .other,
                floorY: Double = 0, order: Int = 0, floor: [Vec2] = [], walls: [Wall] = [], openings: [Opening] = [],
                objects: [RoomObject] = [], spots: [Spot] = [], section: Int = 0) {
        self.id = id; self.name = name; self.kind = kind; self.floorIndex = floorIndex; self.material = material
        self.floorY = floorY; self.order = order; self.floor = floor; self.walls = walls; self.openings = openings
        self.objects = objects; self.spots = spots; self.section = section
    }

    enum CodingKeys: String, CodingKey { case id, name, kind, floorIndex, material, floorY, order, floor, walls, openings, objects, spots, section }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        kind = try c.decodeIfPresent(RoomKind.self, forKey: .kind) ?? .other
        floorIndex = try c.decodeIfPresent(Int.self, forKey: .floorIndex) ?? 0
        material = try c.decodeIfPresent(FloorMaterial.self, forKey: .material) ?? .other
        floorY = try c.decodeIfPresent(Double.self, forKey: .floorY) ?? 0
        order = try c.decodeIfPresent(Int.self, forKey: .order) ?? 0
        floor = try c.decodeIfPresent([Vec2].self, forKey: .floor) ?? []
        walls = try c.decodeIfPresent([Wall].self, forKey: .walls) ?? []
        openings = try c.decodeIfPresent([Opening].self, forKey: .openings) ?? []
        objects = try c.decodeIfPresent([RoomObject].self, forKey: .objects) ?? []
        spots = try c.decodeIfPresent([Spot].self, forKey: .spots) ?? []
        section = try c.decodeIfPresent(Int.self, forKey: .section) ?? 0
    }

    /// Floor area in m² (shoelace on the floor polygon).
    public var area: Double { PolygonMath.area(floor) }
    /// Exterior rooms (varanda, terraço) are excluded from área útil.
    public var isExterior: Bool { kind == .balcony || RoomNaming.isExteriorName(name) }
    public func openings(on wall: Wall) -> [Opening] { openings.filter { $0.wallId == wall.id } }
}

public struct ProjectGeometry: Codable, Sendable, Hashable {
    public static let currentVersion = 1
    public var version: Int
    public var title: String
    public var reference: String?
    public var address: String?
    public var rooms: [RoomGeometry]

    public init(version: Int = ProjectGeometry.currentVersion, title: String, reference: String? = nil, address: String? = nil, rooms: [RoomGeometry] = []) {
        self.version = version; self.title = title; self.reference = reference; self.address = address; self.rooms = rooms
    }

    public var allSpots: [(room: RoomGeometry, spot: Spot)] { rooms.flatMap { r in r.spots.map { (r, $0) } } }
    public var floorIndices: [Int] { Array(Set(rooms.map(\.floorIndex))).sorted() }

    public static func decode(_ data: Data) throws -> ProjectGeometry {
        let g = try JSONDecoder().decode(ProjectGeometry.self, from: data)
        guard g.version <= currentVersion else { throw CoreError.unsupportedVersion(g.version) }
        return g
    }
    public func encoded(pretty: Bool = true) throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
        return try e.encode(self)
    }

    /// Axis-aligned bounds of all walls, floors and objects.
    public var bounds: (min: Vec3, max: Vec3) {
        var lo = Vec3(.infinity, .infinity, .infinity), hi = Vec3(-.infinity, -.infinity, -.infinity)
        func add(_ p: Vec3) {
            lo = Vec3(min(lo.x, p.x), min(lo.y, p.y), min(lo.z, p.z))
            hi = Vec3(max(hi.x, p.x), max(hi.y, p.y), max(hi.z, p.z))
        }
        for r in rooms {
            for p in r.floor { add(Vec3(p.x, r.floorY, p.y)) }
            for w in r.walls {
                add(Vec3(w.start.x, w.baseY, w.start.y)); add(Vec3(w.end.x, w.baseY + w.height, w.end.y))
            }
        }
        if lo.x == .infinity { return (.zero, .zero) }
        return (lo, hi)
    }
}

public enum CoreError: Error, Equatable, Sendable {
    case unsupportedVersion(Int)
    case invalidInput(String)
}
