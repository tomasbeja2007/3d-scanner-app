import Foundation

/// What the offline viewer consumes. Must match `shared/tour-data.schema.json` exactly.
public struct TourData: Codable, Sendable, Hashable {
    public static let schemaVersion = 1

    public struct Project: Codable, Sendable, Hashable {
        public var title: String
        public var reference: String?
        public var address: String?
        public var tipologia: String
        public var areaInterior: Double
        public var areaExterior: Double
        public var roomCount: Int
        public var spotCount: Int
        public var floorCount: Int
    }

    public struct Contact: Codable, Sendable, Hashable {
        public var name: String
        public var agency: String?
        public var phone: String?
        /// E.164 without "+", e.g. "351912345678".
        public var whatsapp: String?
        /// data:image/... URL or nil.
        public var logo: String?
        public init(name: String, agency: String? = nil, phone: String? = nil, whatsapp: String? = nil, logo: String? = nil) {
            self.name = name; self.agency = agency; self.phone = phone; self.whatsapp = whatsapp; self.logo = logo
        }
    }

    public struct Floor: Codable, Sendable, Hashable {
        public var index: Int
        public var elevation: Double
        public var area: Double
    }

    public struct Room: Codable, Sendable, Hashable {
        public var id: String
        public var name: String
        public var kind: RoomKind
        public var floorIndex: Int
        public var material: FloorMaterial
        public var area: Double
        public var exterior: Bool
        public var floorY: Double
        public var floor: [Vec2]
        /// Label anchor (pole of inaccessibility), world (x, z).
        public var label: Vec2
        public var walls: [Wall]
        public var openings: [Opening]
        public var objects: [RoomObject]
    }

    public struct SpotRef: Codable, Sendable, Hashable {
        public var id: String
        public var roomId: String
        public var position: Vec3
        public var pano: String
        /// [min, max] covered latitude in degrees.
        public var coverage: [Double]
    }

    public struct Bounds: Codable, Sendable, Hashable {
        public var min: Vec3
        public var max: Vec3
    }

    public var schemaVersion: Int
    public var generator: String
    public var lang: ExportLanguage
    public var showAddress: Bool
    public var project: Project
    public var contact: Contact?
    public var floors: [Floor]
    public var rooms: [Room]
    public var spots: [SpotRef]
    public var bounds: Bounds

    public func encoded(pretty: Bool = false) throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes] : [.sortedKeys, .withoutEscapingSlashes]
        return try e.encode(self)
    }

    /// JSON safe to place inside `<script type="application/json">`: every `</` becomes `<\/`
    /// (valid JSON, and the HTML parser can no longer see `</script>`). U+2028/2029 are escaped too.
    public func scriptSafeJSON() throws -> String {
        TourData.escapeForScript(String(decoding: try encoded(), as: UTF8.self))
    }

    public static func escapeForScript(_ json: String) -> String {
        json.replacingOccurrences(of: "</", with: "<\\/")
            .replacingOccurrences(of: "<!--", with: "<\\u0021--")
            .replacingOccurrences(of: "\u{2028}", with: "\\u2028")
            .replacingOccurrences(of: "\u{2029}", with: "\\u2029")
    }

    /// The marker the built viewer.html carries; the app replaces it with `scriptSafeJSON()`.
    public static let marker = "__HOMESCAN_TOUR_DATA__"

    /// Injects tour data into the viewer template. Throws if the marker is missing.
    public static func inject(_ data: TourData, into template: String) throws -> String {
        guard let range = template.range(of: marker) else { throw CoreError.invalidInput("viewer template has no \(marker) marker") }
        var out = template
        out.replaceSubrange(range, with: try data.scriptSafeJSON())
        return out
    }
}

public enum TourDataBuilder {
    /// - Parameter panoURL: maps a spot to the string the viewer loads (relative path or data URL).
    public static func build(geometry g: ProjectGeometry, lang: ExportLanguage, showAddress: Bool = true,
                             tipologiaOverride: String? = nil, contact: TourData.Contact? = nil,
                             panoURL: (Spot) -> String = { $0.pano }) -> TourData {
        let summary = AreaSummary(rooms: g.rooms, tipologiaOverride: tipologiaOverride)
        let rooms = g.rooms.sorted { ($0.floorIndex, $0.order) < ($1.floorIndex, $1.order) }
        let floors = g.floorIndices.map { idx in
            let rs = g.rooms.filter { $0.floorIndex == idx }
            return TourData.Floor(index: idx, elevation: (rs.map(\.floorY).min() ?? 0).rounded(toPlaces: 3),
                                  area: rs.filter { !$0.isExterior }.reduce(0) { $0 + $1.area }.rounded(toPlaces: 2))
        }
        let b = g.bounds
        return TourData(
            schemaVersion: TourData.schemaVersion,
            generator: "Home Scan",
            lang: lang,
            showAddress: showAddress,
            project: .init(title: g.title, reference: g.reference, address: showAddress ? g.address : nil,
                           tipologia: summary.tipologia, areaInterior: summary.interior.rounded(toPlaces: 2),
                           areaExterior: summary.exterior.rounded(toPlaces: 2), roomCount: summary.interiorRoomCount,
                           spotCount: summary.spotCount, floorCount: max(1, floors.count)),
            contact: contact,
            floors: floors,
            rooms: rooms.map { r in
                TourData.Room(id: r.id, name: RoomNaming.displayName(r.name, language: lang), kind: r.kind, floorIndex: r.floorIndex,
                              material: r.material, area: r.area.rounded(toPlaces: 2), exterior: r.isExterior, floorY: r.floorY,
                              floor: r.floor, label: PolygonMath.labelPoint(r.floor), walls: r.walls, openings: r.openings, objects: r.objects)
            },
            spots: rooms.flatMap { r in
                r.spots.map { s in
                    TourData.SpotRef(id: s.id, roomId: r.id, position: s.position, pano: panoURL(s),
                                     coverage: [s.coverageMinLat.rounded(toPlaces: 1), s.coverageMaxLat.rounded(toPlaces: 1)])
                }
            },
            bounds: .init(min: b.min, max: b.max)
        )
    }
}
