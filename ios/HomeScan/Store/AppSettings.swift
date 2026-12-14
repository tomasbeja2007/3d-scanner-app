import SwiftUI
import HomeScanCore

/// User preferences (UserDefaults, reason CA92.1). The contact card is embedded in exported tours.
@Observable
final class AppSettings {
    private let defaults: UserDefaults

    var contactName: String { didSet { defaults.set(contactName, forKey: "contact.name") } }
    var contactAgency: String { didSet { defaults.set(contactAgency, forKey: "contact.agency") } }
    var contactPhone: String { didSet { defaults.set(contactPhone, forKey: "contact.phone") } }
    var contactWhatsApp: String { didSet { defaults.set(contactWhatsApp, forKey: "contact.whatsapp") } }
    /// Logo as PNG data URL (≤ 64 KB after downscaling) so it travels inside the tour.
    var contactLogo: String { didSet { defaults.set(contactLogo, forKey: "contact.logo") } }
    var exportLanguage: ExportLanguage { didSet { defaults.set(exportLanguage.rawValue, forKey: "export.lang") } }
    var showAddress: Bool { didSet { defaults.set(showAddress, forKey: "export.showAddress") } }
    var includeContact: Bool { didSet { defaults.set(includeContact, forKey: "export.includeContact") } }
    var hasSeenWelcome: Bool { didSet { defaults.set(hasSeenWelcome, forKey: "welcome.seen") } }
    var showCoordinateOverlay: Bool { didSet { defaults.set(showCoordinateOverlay, forKey: "debug.coordinates") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        contactName = defaults.string(forKey: "contact.name") ?? ""
        contactAgency = defaults.string(forKey: "contact.agency") ?? ""
        contactPhone = defaults.string(forKey: "contact.phone") ?? ""
        contactWhatsApp = defaults.string(forKey: "contact.whatsapp") ?? ""
        contactLogo = defaults.string(forKey: "contact.logo") ?? ""
        let deviceLang: ExportLanguage = Locale.current.language.languageCode?.identifier == "pt" ? .pt : .en
        exportLanguage = ExportLanguage(rawValue: defaults.string(forKey: "export.lang") ?? "") ?? deviceLang
        showAddress = defaults.object(forKey: "export.showAddress") as? Bool ?? true
        includeContact = defaults.object(forKey: "export.includeContact") as? Bool ?? true
        hasSeenWelcome = defaults.bool(forKey: "welcome.seen")
        showCoordinateOverlay = defaults.bool(forKey: "debug.coordinates")
    }

    var hasContact: Bool { !contactName.trimmingCharacters(in: .whitespaces).isEmpty }

    var tourContact: TourData.Contact? {
        guard hasContact else { return nil }
        func opt(_ s: String) -> String? { let t = s.trimmingCharacters(in: .whitespaces); return t.isEmpty ? nil : t }
        return TourData.Contact(name: contactName.trimmingCharacters(in: .whitespaces), agency: opt(contactAgency), phone: opt(contactPhone),
                                whatsapp: Self.whatsAppNumber(opt(contactWhatsApp) ?? opt(contactPhone)), logo: opt(contactLogo))
    }

    /// wa.me wants E.164 digits without "+": "+351 912 345 678" → "351912345678"; a bare
    /// 9-digit Portuguese number gets 351 in front.
    static func whatsAppNumber(_ raw: String?) -> String? {
        guard let raw else { return nil }
        var digits = raw.filter(\.isNumber)
        if digits.hasPrefix("00") { digits.removeFirst(2) }
        if digits.count == 9 && (digits.hasPrefix("9") || digits.hasPrefix("2")) { digits = "351" + digits }
        return digits.count >= 8 ? digits : nil
    }
}
