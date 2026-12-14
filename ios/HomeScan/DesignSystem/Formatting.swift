import Foundation
import HomeScanCore

/// Numbers in the UI go through FormatStyle (never concatenated). Approximate values carry "≈".
enum Fmt {
    /// "42,3 m²" / "42.3 m²" in the app's locale.
    static func area(_ m2: Double) -> String {
        Measurement(value: m2, unit: UnitArea.squareMeters)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(1))))
    }

    static func bytes(_ n: Int64) -> String { n.formatted(.byteCount(style: .file)) }

    static func count(_ n: Int) -> String { n.formatted() }

    /// UI language → export language for names shown in the app.
    static var appLanguage: ExportLanguage {
        Locale.current.language.languageCode?.identifier == "pt" ? .pt : .en
    }

    /// Room names are stored in pt-PT (the export default); shown in the app's language.
    static func roomName(_ name: String) -> String { RoomNaming.displayName(name, language: appLanguage) }

    static func material(_ m: FloorMaterial) -> String { CoreStrings.material(m, appLanguage) }
}
