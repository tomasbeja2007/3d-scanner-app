import Foundation

/// Room list for spreadsheets. pt: `;` separator + decimal comma (Portuguese Excel); en: `,` + decimal point.
/// UTF-8 with BOM so Excel detects the encoding.
public enum RoomsCSVWriter {
    public static func write(_ g: ProjectGeometry, language lang: ExportLanguage) -> String {
        let sep = lang == .pt ? ";" : ","
        var rows: [[String]] = [[
            CoreStrings.get(.csvName, lang), CoreStrings.get(.csvFloor, lang), CoreStrings.get(.csvArea, lang),
            CoreStrings.get(.csvMaterial, lang), CoreStrings.get(.csvSpots, lang), CoreStrings.get(.csvExterior, lang),
        ]]
        for r in g.rooms.sorted(by: { ($0.floorIndex, $0.order) < ($1.floorIndex, $1.order) }) {
            rows.append([
                RoomNaming.displayName(r.name, language: lang), String(r.floorIndex), CoreStrings.decimal(r.area, lang, digits: 2),
                CoreStrings.material(r.material, lang), String(r.spots.count),
                CoreStrings.get(r.isExterior ? .yes : .no, lang),
            ])
        }
        return "\u{FEFF}" + rows.map { $0.map { quote($0, sep) }.joined(separator: sep) }.joined(separator: "\r\n") + "\r\n"
    }

    static func quote(_ s: String, _ sep: String) -> String {
        if s.contains(sep) || s.contains("\"") || s.contains("\n") || s.contains(",") && sep == "," {
            return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return s
    }
}

/// Nerfstudio `transforms.json` for the 3D capture data. ARKit camera axes (+X right, +Y up, −Z forward)
/// already match Nerfstudio's OpenGL convention, so `camera.transform` is written as is.
public enum NerfstudioTransformsWriter {
    public struct Frame: Sendable, Hashable, Codable {
        public var filePath: String
        /// Camera-to-world, column-major (simd/ARKit layout).
        public var transform: Mat4
        public var timestamp: Double
        public var fx: Double, fy: Double, cx: Double, cy: Double
        public init(filePath: String, transform: Mat4, timestamp: Double, fx: Double, fy: Double, cx: Double, cy: Double) {
            self.filePath = filePath; self.transform = transform; self.timestamp = timestamp; self.fx = fx; self.fy = fy; self.cx = cx; self.cy = cy
        }
    }

    /// Shared intrinsics at the top level come from the first frame (images are all the same size).
    public static func write(frames: [Frame], width: Int, height: Int) throws -> Data {
        struct Out: Encodable {
            struct F: Encodable { let file_path: String; let transform_matrix: [[Double]]; let fl_x: Double; let fl_y: Double; let cx: Double; let cy: Double; let timestamp: Double }
            let camera_model = "OPENCV"
            let fl_x: Double, fl_y: Double, cx: Double, cy: Double
            let w: Int, h: Int
            let k1 = 0.0, k2 = 0.0, p1 = 0.0, p2 = 0.0
            let frames: [F]
        }
        let f0 = frames.first
        let out = Out(fl_x: f0?.fx ?? 0, fl_y: f0?.fy ?? 0, cx: f0?.cx ?? 0, cy: f0?.cy ?? 0, w: width, h: height,
                      frames: frames.map { fr in
                          .init(file_path: fr.filePath, transform_matrix: fr.transform.rows.map { $0.map { $0.rounded(toPlaces: 6) } },
                                fl_x: fr.fx, fl_y: fr.fy, cx: fr.cx, cy: fr.cy, timestamp: fr.timestamp.rounded(toPlaces: 4))
                      })
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try e.encode(out)
    }
}
