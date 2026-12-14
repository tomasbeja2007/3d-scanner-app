import SwiftUI
import SwiftData
import PhotosUI
import HomeScanCore

struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ProjectStore.self) private var store
    @Environment(\.modelContext) private var context
    @Query private var projects: [Project]
    @State private var logoItem: PhotosPickerItem?
    @State private var usedBytes: Int64 = 0
    @State private var freeBytes: Int64 = 0
    @State private var cleared = false
    @State private var showTips = false

    var body: some View {
        @Bindable var settings = settings
        ScrollView {
            VStack(alignment: .leading, spacing: HSSpace.xxl) {
                group("Your contact card", footer: "Shown in the tours you share, with buttons to call or message you on WhatsApp.") {
                    textRow("person", "Name", text: $settings.contactName, example: "Ana Ribeiro", content: .name)
                    divider
                    textRow("building.2", "Agency", text: $settings.contactAgency, example: "Imobiliária Exemplo", content: .organizationName)
                    divider
                    textRow("phone", "Phone", text: $settings.contactPhone, example: "+351 912 345 678", content: .telephoneNumber, keyboard: .phonePad)
                    divider
                    textRow("message", "WhatsApp (if different)", text: $settings.contactWhatsApp, example: "+351 912 345 678", content: .telephoneNumber, keyboard: .phonePad)
                    divider
                    PhotosPicker(selection: $logoItem, matching: .images) {
                        SettingsRow(systemImage: "photo", title: "Logo") {
                            if let img = logoImage {
                                Image(uiImage: img).resizable().scaledToFit().frame(width: 56, height: 32)
                            } else {
                                Text("Add").hsTertiaryText()
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    if !settings.contactLogo.isEmpty {
                        divider
                        Button("Remove logo", role: .destructive) { settings.contactLogo = "" }
                            .frame(minHeight: 44).foregroundStyle(.hsDanger)
                    }
                }

                group("Export defaults", footer: nil) {
                    SettingsRow(systemImage: "character.bubble", title: "Language of the files") {
                        Picker("Language of the files", selection: $settings.exportLanguage) {
                            Text("Português").tag(ExportLanguage.pt)
                            Text("English").tag(ExportLanguage.en)
                        }
                        .labelsHidden().tint(.hsTextSecondary)
                    }
                    divider
                    SettingsRow(systemImage: "mappin.and.ellipse", title: "Show the address") { Toggle("", isOn: $settings.showAddress).labelsHidden() }
                    divider
                    SettingsRow(systemImage: "person.crop.rectangle", title: "Contact card in the tour") { Toggle("", isOn: $settings.includeContact).labelsHidden() }
                }
                .tint(.hsAccent)

                group("Storage", footer: "Exports are kept so you can share them again. Scans and 360° photos are never removed here.") {
                    SettingsRow(systemImage: "internaldrive", title: "Used by Home Scan", subtitle: String(localized: "\(Fmt.bytes(freeBytes)) free on this iPhone")) {
                        Text(Fmt.bytes(usedBytes)).font(.subheadline.monospacedDigit()).hsSecondaryText()
                    }
                    divider
                    Button { clearExports() } label: {
                        SettingsRow(systemImage: "trash", title: cleared ? "Old exports removed" : "Remove old exports") { EmptyView() }
                            .foregroundStyle(.hsDanger)
                    }
                    .buttonStyle(.plain)
                    .disabled(cleared)
                }

                group("Help", footer: nil) {
                    Button { showTips = true } label: {
                        SettingsRow(systemImage: "lightbulb", title: "Scanning tips") { Image(systemName: "chevron.right").hsTertiaryText() }
                    }
                    .buttonStyle(.plain)
                    divider
                    Button { installDemo() } label: {
                        SettingsRow(systemImage: "house", title: "Add the demo home again") { EmptyView() }
                    }
                    .buttonStyle(.plain)
                }

                group("About", footer: "Everything stays on this iPhone: no account, no server, no tracking.") {
                    SettingsRow(systemImage: "info.circle", title: "Version") { Text(verbatim: version).hsTertiaryText() }
                    if AppEnvironment.isPrototypeBuild {
                        divider
                        SettingsRow(systemImage: "flask", title: "Prototype build") { EmptyView() }
                    }
                }

                #if DEBUG
                group("Developer", footer: nil) {
                    NavigationLink { ComponentGalleryView() } label: {
                        SettingsRow(systemImage: "square.grid.2x2", title: "Component gallery") { Image(systemName: "chevron.right").hsTertiaryText() }
                    }
                    .buttonStyle(.plain)
                    divider
                    SettingsRow(systemImage: "cpu", title: "Mock hardware",
                                subtitle: AppEnvironment.usesMockHardware ? "On (Simulator or -HomeScanMockHardware)" : "Off") { EmptyView() }
                    divider
                    SettingsRow(systemImage: "axis.3d", title: "Coordinate overlay") { Toggle("", isOn: $settings.showCoordinateOverlay).labelsHidden() }
                    divider
                    Button { settings.hasSeenWelcome = false } label: {
                        SettingsRow(systemImage: "arrow.counterclockwise", title: "Show welcome again") { EmptyView() }
                    }
                    .buttonStyle(.plain)
                }
                .tint(.hsAccent)
                #endif
            }
            .padding(.horizontal, HSSpace.margin)
            .padding(.vertical, HSSpace.l)
        }
        .scrollDismissesKeyboard(.interactively)
        .hsScreenBackground()
        .navigationTitle(Text("Settings"))
        .navigationBarTitleDisplayMode(.large)
        .task { refreshStorage() }
        .onChange(of: logoItem) { _, item in Task { await loadLogo(item) } }
        .sheet(isPresented: $showTips) { ScanningTipsView() }
    }

    private var divider: some View { Divider().overlay(Color.hsLineHairline) }

    private func group<C: View>(_ title: LocalizedStringKey, footer: LocalizedStringKey?, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: HSSpace.s) {
            SectionHeader(title: title)
            VStack(spacing: 0) { content() }
                .padding(.horizontal, HSSpace.l)
                .background(Color.hsBgCard, in: .rect(cornerRadius: HSRadius.card))
                .overlay(RoundedRectangle(cornerRadius: HSRadius.card).strokeBorder(Color.hsLineHairline, lineWidth: 1))
            if let footer { Text(footer).font(.footnote).hsTertiaryText().padding(.horizontal, HSSpace.xs) }
        }
    }

    private func textRow(_ symbol: String, _ label: LocalizedStringKey, text: Binding<String>, example: String, content: UITextContentType,
                         keyboard: UIKeyboardType = .default) -> some View {
        HStack(spacing: HSSpace.m) {
            Image(systemName: symbol).frame(width: 28, height: 28).foregroundStyle(.hsTextSecondary)
                .background(Color.hsBgElevated, in: .rect(cornerRadius: 8))
            Text(label).hsPrimaryText()
            Spacer(minLength: HSSpace.l)
            TextField(label, text: text, prompt: Text(verbatim: example).foregroundStyle(.hsTextTertiary))
                .multilineTextAlignment(.trailing)
                .textContentType(content)
                .keyboardType(keyboard)
                .hsSecondaryText()
        }
        .frame(minHeight: 52)
    }

    private var logoImage: UIImage? {
        guard let comma = settings.contactLogo.firstIndex(of: ","),
              let data = Data(base64Encoded: String(settings.contactLogo[settings.contactLogo.index(after: comma)...])) else { return nil }
        return UIImage(data: data)
    }

    /// Logo → ≤ 256 px PNG data URL (small enough to embed in every tour).
    private func loadLogo(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) else { return }
        let scale = min(1, 256 / max(img.size.width, img.size.height))
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let png = UIGraphicsImageRenderer(size: size, format: format).pngData { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        settings.contactLogo = "data:image/png;base64," + png.base64EncodedString()
    }

    private func refreshStorage() {
        usedBytes = ProjectStore.folderSize(store.baseURL)
        freeBytes = DiskSpace.available()
    }

    private func clearExports() {
        for p in projects { store.clearExports(p) }
        cleared = true
        refreshStorage()
    }

    private func installDemo() {
        _ = try? DemoProject.install(store: store, context: context)
    }

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
        return "\(v) (\(b))"
    }
}

/// Short field guide (same advice as FIRST_BUILD.md › Field test).
struct ScanningTipsView: View {
    @Environment(\.dismiss) private var dismiss
    private let tips: [(String, LocalizedStringKey, LocalizedStringKey)] = [
        ("lightbulb", "Lights on, blinds open", "RoomPlan needs to see the walls. Dark rooms give missing walls."),
        ("door.left.hand.open", "Open every door", "Open doors are found as openings and join rooms together."),
        ("figure.walk", "Walk the edges", "Move along the walls at arm's length, slowly, with the iPhone upright."),
        ("arrow.triangle.turn.up.right.diamond", "Keep the iPhone up between rooms", "Point it ahead as you walk so it never loses where it is."),
        ("pano", "360° photos from the middle", "Stand where a buyer would. Turn the iPhone around itself, not around you."),
        ("thermometer.medium", "Mind the heat", "Long scans warm the iPhone. Finish the room and rest a few minutes if asked."),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HSSpace.l) {
                    ForEach(tips.indices, id: \.self) { i in
                        HStack(alignment: .top, spacing: HSSpace.m) {
                            Image(systemName: tips[i].0).foregroundStyle(.hsAccent).frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tips[i].1).font(.headline).hsPrimaryText()
                                Text(tips[i].2).font(.subheadline).hsSecondaryText().fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .padding(HSSpace.margin)
            }
            .background(Color.hsBgRaised.ignoresSafeArea())
            .navigationTitle(Text("Scanning tips"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationCornerRadius(HSRadius.sheet)
    }
}
