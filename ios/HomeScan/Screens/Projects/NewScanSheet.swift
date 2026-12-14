import SwiftUI
import SwiftData

/// New scan: a name, optional reference and address, number of pisos. Checks free space first (1.5 GB).
struct NewScanSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(ProjectStore.self) private var store
    @Environment(Router.self) private var router
    @State private var title = ""
    @State private var reference = ""
    @State private var address = ""
    @State private var floors = 1
    @State private var freeBytes = DiskSpace.available()
    @FocusState private var focused: Field?

    enum Field { case title, reference, address }

    private var enoughSpace: Bool { freeBytes >= DiskSpace.requiredForScan }
    private var canStart: Bool { !title.trimmingCharacters(in: .whitespaces).isEmpty && enoughSpace && AppEnvironment.supportsRoomPlan }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HSSpace.xxl) {
                    VStack(alignment: .leading, spacing: HSSpace.m) {
                        SectionHeader(title: "Home")
                        field("Name", text: $title, prompt: "e.g. T2 Almada", field: .title)
                        field("Reference (optional)", text: $reference, prompt: "e.g. REF-0423", field: .reference)
                        field("Address (optional)", text: $address, prompt: "e.g. Rua Capitão Leitão 12, Almada", field: .address)
                    }
                    VStack(alignment: .leading, spacing: HSSpace.m) {
                        SectionHeader(title: "Floors")
                        HStack(spacing: HSSpace.s) {
                            ForEach(1...4, id: \.self) { n in
                                SelectChip(title: n.formatted(), isSelected: floors == n) { floors = n }
                            }
                        }
                        Text("Used to suggest the floor of each room. You can add floors later.").font(.footnote).hsTertiaryText()
                    }
                    tips
                    if !enoughSpace { spaceWarning }
                    if !AppEnvironment.supportsRoomPlan {
                        HSCard {
                            Label("Scanning needs an iPhone Pro with LiDAR. You can still open the demo home.", systemImage: "exclamationmark.triangle")
                                .font(.subheadline).foregroundStyle(.hsWarn)
                        }
                    }
                }
                .padding(.horizontal, HSSpace.margin)
                .padding(.vertical, HSSpace.l)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                HSButton("Start scanning", systemImage: "viewfinder") { start() }
                    .disabled(!canStart)
                    .padding(.horizontal, HSSpace.margin).padding(.bottom, HSSpace.s)
                    .background(Color.hsBgRaised)
            }
            .background(Color.hsBgRaised.ignoresSafeArea())
            .navigationTitle(Text("New scan"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .onAppear { focused = .title; freeBytes = DiskSpace.available() }
        }
        .presentationDetents([.large])
        .presentationCornerRadius(HSRadius.sheet)
    }

    private func field(_ label: LocalizedStringKey, text: Binding<String>, prompt: LocalizedStringKey, field: Field) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.footnote).hsSecondaryText()
            TextField(label, text: text, prompt: Text(prompt).foregroundStyle(.hsTextTertiary))
                .focused($focused, equals: field)
                .textInputAutocapitalization(.words)
                .submitLabel(field == .address ? .done : .next)
                .onSubmit { focused = field == .title ? .reference : field == .reference ? .address : nil }
                .padding(.horizontal, HSSpace.l).frame(height: 52)
                .background(Color.hsBgElevated, in: .rect(cornerRadius: HSRadius.button))
                .overlay(RoundedRectangle(cornerRadius: HSRadius.button).strokeBorder(focused == field ? Color.hsAccent : Color.hsLineHairline, lineWidth: 1))
                .hsPrimaryText()
        }
    }

    private var tips: some View {
        VStack(alignment: .leading, spacing: HSSpace.m) {
            SectionHeader(title: "Before you start")
            HStack(spacing: HSSpace.m) {
                tip("ArtTipDo", "Lights on, doors open", good: true)
                tip("ArtTipDont", "Don't rush or point at the floor", good: false)
            }
        }
    }

    private func tip(_ image: String, _ text: LocalizedStringKey, good: Bool) -> some View {
        VStack(alignment: .leading, spacing: HSSpace.s) {
            Image(image).resizable().scaledToFit().clipShape(.rect(cornerRadius: HSRadius.thumb)).accessibilityHidden(true)
            Label(text, systemImage: good ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.footnote).foregroundStyle(good ? Color.hsTextPrimary : Color.hsTextSecondary)
                .labelStyle(TipLabelStyle(tint: good ? .hsAccent : .hsDanger))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var spaceWarning: some View {
        HSCard {
            VStack(alignment: .leading, spacing: HSSpace.xs) {
                Label("Not enough free space", systemImage: "externaldrive.badge.exclamationmark").font(.headline).foregroundStyle(.hsWarn)
                Text("A scan needs about \(Fmt.bytes(DiskSpace.requiredForScan)) free. This iPhone has \(Fmt.bytes(freeBytes)). Remove old exports in Settings or free space in iPhone Storage.")
                    .font(.subheadline).hsSecondaryText()
            }
        }
    }

    private func start() {
        let p = Project(title: title.trimmingCharacters(in: .whitespaces), reference: reference.trimmingCharacters(in: .whitespaces),
                        address: address.trimmingCharacters(in: .whitespaces), plannedFloors: floors)
        context.insert(p)
        try? store.prepareFolders(p.id)
        try? context.save()
        router.open(p)
        router.captureAfterSheet = Router.CaptureTarget(id: p.id)
        dismiss()
    }
}

private struct TipLabelStyle: LabelStyle {
    let tint: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .top, spacing: 6) {
            configuration.icon.foregroundStyle(tint)
            configuration.title
        }
    }
}
