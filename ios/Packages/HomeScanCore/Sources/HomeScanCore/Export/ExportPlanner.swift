import Foundation

public enum ExportFormat: String, CaseIterable, Codable, Sendable, Identifiable {
    case tour, planPDF, planPNG, usdz, glb, obj, dxf, svg, panoJPEG, csv, rawJSON, captureZIP
    public var id: String { rawValue }

    /// Default selection in the export sheet.
    public func isDefault(hasSpots: Bool) -> Bool {
        switch self {
        case .tour, .planPDF, .planPNG, .usdz: true
        case .panoJPEG: hasSpots
        default: false
        }
    }

    public var fileExtension: String {
        switch self {
        case .tour: "html"
        case .planPDF: "pdf"
        case .planPNG: "png"
        case .usdz: "usdz"
        case .glb: "glb"
        case .obj: "obj"
        case .dxf: "dxf"
        case .svg: "svg"
        case .panoJPEG: "jpg"
        case .csv: "csv"
        case .rawJSON: "json"
        case .captureZIP: "zip"
        }
    }
}

/// Inputs for size estimates (computed, not guessed per format).
public struct ExportEstimateInput: Sendable {
    public var geometry: ProjectGeometry
    public var floorCount: Int
    public var panoBytes: [Int]
    public var keyframeCount: Int
    public var averageKeyframeBytes: Int
    public var rawRoomBytes: Int
    public init(geometry: ProjectGeometry, panoBytes: [Int] = [], keyframeCount: Int = 0, averageKeyframeBytes: Int = 450_000, rawRoomBytes: Int = 0) {
        self.geometry = geometry; self.floorCount = max(1, geometry.floorIndices.count); self.panoBytes = panoBytes
        self.keyframeCount = keyframeCount; self.averageKeyframeBytes = averageKeyframeBytes; self.rawRoomBytes = rawRoomBytes
    }
}

public struct PlannedFile: Sendable, Hashable {
    public var format: ExportFormat
    /// Path relative to the export folder.
    public var path: String
}

public enum ExportPlanner {
    /// ASCII, lowercase, dash-separated file-name slug ("T2 Almada · Rua Capitão" → "t2-almada-rua-capitao").
    public static func slug(_ s: String, fallback: String = "home-scan") -> String {
        let folded = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")).lowercased()
        var out = ""
        var dash = false
        for ch in folded.unicodeScalars {
            if (ch >= "a" && ch <= "z") || (ch >= "0" && ch <= "9") { out.unicodeScalars.append(ch); dash = false }
            else if !dash && !out.isEmpty { out += "-"; dash = true }
        }
        while out.hasSuffix("-") { out.removeLast() }
        return out.isEmpty ? fallback : String(out.prefix(60))
    }

    /// File names for each format. Multi-piso plans get one file per piso for PNG/SVG.
    public static func files(for formats: [ExportFormat], geometry g: ProjectGeometry) -> [PlannedFile] {
        let base = slug(g.title)
        var out: [PlannedFile] = []
        let floors = g.floorIndices.isEmpty ? [0] : g.floorIndices
        for f in ExportFormat.allCases where formats.contains(f) {
            switch f {
            case .tour: out.append(.init(format: f, path: "\(base)-tour.html"))
            case .planPDF: out.append(.init(format: f, path: "\(base)-planta.pdf"))
            case .planPNG, .svg:
                if floors.count == 1 { out.append(.init(format: f, path: "\(base)-planta.\(f.fileExtension)")) }
                else { for i in floors { out.append(.init(format: f, path: "\(base)-planta-piso-\(i).\(f.fileExtension)")) } }
            case .usdz: out.append(.init(format: f, path: "\(base).usdz"))
            case .glb: out.append(.init(format: f, path: "\(base).glb"))
            case .obj:
                out.append(.init(format: f, path: "\(base).obj"))
                out.append(.init(format: f, path: "\(base).mtl"))
            case .dxf: out.append(.init(format: f, path: "\(base)-planta.dxf"))
            case .panoJPEG:
                for (room, spot) in g.allSpots {
                    let suffix = room.spots.count > 1 ? "-\((room.spots.firstIndex(of: spot) ?? 0) + 1)" : ""
                    out.append(.init(format: f, path: "\(base)-\(slug(room.name))\(suffix)-360.jpg"))
                }
            case .csv: out.append(.init(format: f, path: "\(base)-divisoes.csv"))
            case .rawJSON: out.append(.init(format: f, path: "\(base)-roomplan.json"))
            case .captureZIP: out.append(.init(format: f, path: "\(base)-captura-3d.zip"))
            }
        }
        return out
    }

    /// Estimated output size in bytes per format.
    public static func estimatedBytes(_ f: ExportFormat, _ input: ExportEstimateInput) -> Int {
        let mesh = HouseMeshBuilder.build(input.geometry)
        let verts = mesh.nodes.reduce(0) { $0 + $1.primitives.reduce(0) { $0 + $1.vertexCount } }
        let tris = mesh.triangleCount
        let panoTotal = input.panoBytes.reduce(0, +)
        switch f {
        case .tour: return 1_300_000 + Int(Double(panoTotal) * 0.33 * 1.37) + verts * 20
        case .planPDF: return 60_000 * input.floorCount
        case .planPNG: return 420_000 * input.floorCount
        case .usdz: return 40_000 + verts * 32 + tris * 12
        case .glb: return 2_000 + verts * 24 + tris * 12
        case .obj: return verts * 70 + tris * 40
        case .dxf: return 12_000 + input.geometry.rooms.reduce(0) { $0 + $1.walls.count * 900 }
        case .svg: return 8_000 + input.geometry.rooms.reduce(0) { $0 + $1.walls.count * 260 } * input.floorCount
        case .panoJPEG: return panoTotal
        case .csv: return 120 + input.geometry.rooms.count * 60
        case .rawJSON: return max(input.rawRoomBytes, 4_000)
        case .captureZIP: return input.keyframeCount * input.averageKeyframeBytes + input.keyframeCount * 400
        }
    }

    /// Share as one `.zip` when more than 3 files are produced.
    public static func shouldZip(fileCount: Int) -> Bool { fileCount > 3 }

    /// Self-contained "tour package" layout (for a future hosted upload step):
    /// `tour/index.html` (viewer, data injected), `tour/tour-data.json`, `tour/panos/<spot>.jpg`.
    public static let tourPackageFolder = "tour"
}
