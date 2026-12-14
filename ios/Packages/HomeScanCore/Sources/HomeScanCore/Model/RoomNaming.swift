import Foundation

/// Export / tour language. The app's UI uses String Catalogs; exports use these Core strings so the
/// exported files can be in a language different from the device.
public enum ExportLanguage: String, Codable, Sendable, CaseIterable {
    case pt, en
    public var locale: Locale { Locale(identifier: self == .pt ? "pt_PT" : "en_GB") }
}

public enum RoomNaming {
    /// Name chips shown in Room review, in order (pt-PT is the canonical stored name).
    public static let chipNames = ["Sala", "Cozinha", "Quarto", "Casa de banho", "Hall", "Corredor", "Varanda", "Arrumos", "Escritório", "Lavandaria"]

    /// Suggested Portuguese name for a RoomPlan section label / room kind.
    public static func suggestedName(for kind: RoomKind) -> String {
        switch kind {
        case .livingRoom: "Sala"
        case .diningRoom: "Sala de jantar"
        case .kitchen: "Cozinha"
        case .bedroom: "Quarto"
        case .bathroom: "Casa de banho"
        case .hall: "Hall"
        case .corridor: "Corredor"
        case .balcony: "Varanda"
        case .storage: "Arrumos"
        case .office: "Escritório"
        case .laundry: "Lavandaria"
        case .other: "Divisão"
        }
    }

    /// Kind implied by a chosen chip name.
    public static func kind(forName name: String) -> RoomKind {
        let base = baseName(name).lowercased()
        switch base {
        case "sala": return .livingRoom
        case "sala de jantar": return .diningRoom
        case "cozinha": return .kitchen
        case "quarto", "suite", "suíte": return .bedroom
        case "casa de banho", "wc": return .bathroom
        case "hall", "entrada", "hall/entrada": return .hall
        case "corredor": return .corridor
        case "varanda", "terraço", "terraco": return .balcony
        case "arrumos", "despensa": return .storage
        case "escritório", "escritorio": return .office
        case "lavandaria": return .laundry
        default: return .other
        }
    }

    public static func isExteriorName(_ name: String) -> Bool {
        let b = baseName(name).lowercased()
        return b == "varanda" || b == "terraço" || b == "terraco" || b == "balcony" || b == "terrace"
    }

    /// True for rooms counted by the tipologia (T{n}).
    public static func isBedroomName(_ name: String) -> Bool {
        let b = baseName(name).lowercased()
        return b == "quarto" || b == "suite" || b == "suíte"
    }

    /// "Quarto 2" → "Quarto".
    public static func baseName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let parts = trimmed.split(separator: " ")
        if parts.count > 1, let last = parts.last, Int(last) != nil {
            return parts.dropLast().joined(separator: " ")
        }
        return trimmed
    }

    /// Auto-numbers duplicates: with ["Quarto"] existing, "Quarto" → "Quarto 2".
    public static func uniqueName(_ name: String, existing: [String]) -> String {
        let base = baseName(name)
        let taken = Set(existing)
        if !taken.contains(base) && !existing.contains(where: { baseName($0) == base }) { return base }
        var n = 2
        while taken.contains("\(base) \(n)") { n += 1 }
        return "\(base) \(n)"
    }

    /// English display name for a stored pt-PT chip name (used by EN exports).
    public static func displayName(_ name: String, language: ExportLanguage) -> String {
        guard language == .en else { return name }
        let base = baseName(name)
        let suffix = name.count > base.count ? String(name.dropFirst(base.count)) : ""
        let map: [String: String] = [
            "Sala": "Living room", "Sala de jantar": "Dining room", "Cozinha": "Kitchen", "Quarto": "Bedroom",
            "Casa de banho": "Bathroom", "Hall": "Hall", "Corredor": "Corridor", "Varanda": "Balcony", "Terraço": "Terrace",
            "Arrumos": "Storage", "Escritório": "Office", "Lavandaria": "Laundry", "Divisão": "Room",
        ]
        guard let en = map[base] else { return name }
        return en + suffix
    }
}

/// Strings used inside exported files (floor plans, CSV headers, tour chrome is in the viewer's own i18n).
public enum CoreStrings {
    public static func get(_ key: Key, _ lang: ExportLanguage) -> String {
        switch (key, lang) {
        case (.floorPlan, .pt): "Planta"
        case (.floorPlan, .en): "Floor plan"
        case (.floor, .pt): "Piso"
        case (.floor, .en): "Floor"
        case (.usableArea, .pt): "Área útil"
        case (.usableArea, .en): "Interior area"
        case (.exterior, .pt): "exterior"
        case (.exterior, .en): "exterior"
        case (.disclaimer, .pt): "Aproximado. Não é uma medição oficial."
        case (.disclaimer, .en): "Approximate. Not an official measurement."
        case (.madeWith, .pt): "Feito com Home Scan"
        case (.madeWith, .en): "Made with Home Scan"
        case (.units, .pt): "Unidades: metros"
        case (.units, .en): "Units: metres"
        case (.csvName, .pt): "Divisão"
        case (.csvName, .en): "Room"
        case (.csvFloor, .pt): "Piso"
        case (.csvFloor, .en): "Floor"
        case (.csvArea, .pt): "Área (m²)"
        case (.csvArea, .en): "Area (m²)"
        case (.csvMaterial, .pt): "Pavimento"
        case (.csvMaterial, .en): "Flooring"
        case (.csvSpots, .pt): "Fotos 360°"
        case (.csvSpots, .en): "360° photos"
        case (.csvExterior, .pt): "Exterior"
        case (.csvExterior, .en): "Exterior"
        case (.yes, .pt): "sim"
        case (.yes, .en): "yes"
        case (.no, .pt): "não"
        case (.no, .en): "no"
        }
    }

    public enum Key: Sendable { case floorPlan, floor, usableArea, exterior, disclaimer, madeWith, units, csvName, csvFloor, csvArea, csvMaterial, csvSpots, csvExterior, yes, no }

    public static func material(_ m: FloorMaterial, _ lang: ExportLanguage) -> String {
        switch (m, lang) {
        case (.wood, .pt): "Madeira"
        case (.wood, .en): "Wood"
        case (.laminate, .pt): "Flutuante"
        case (.laminate, .en): "Laminate"
        case (.tile, .pt): "Mosaico"
        case (.tile, .en): "Tile"
        case (.microcement, .pt): "Microcimento"
        case (.microcement, .en): "Microcement"
        case (.carpet, .pt): "Alcatifa"
        case (.carpet, .en): "Carpet"
        case (.other, .pt): "Outro"
        case (.other, .en): "Other"
        }
    }

    /// Locale-formatted area, e.g. "74,8 m²" (pt) / "74.8 m²" (en). Uses FormatStyle, never string maths.
    public static func area(_ value: Double, _ lang: ExportLanguage, approximate: Bool = false) -> String {
        let n = value.formatted(.number.precision(.fractionLength(1)).locale(lang.locale).grouping(.never))
        return (approximate ? "≈ " : "") + n + " m²"
    }

    public static func decimal(_ value: Double, _ lang: ExportLanguage, digits: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(digits)).locale(lang.locale).grouping(.never))
    }
}
