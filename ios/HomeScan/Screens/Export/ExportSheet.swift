import SwiftUI
import QuickLook
import HomeScanCore
import os

/// Pick formats, language and what to show; export with per-row progress; then share, save or preview.
struct ExportSheet: View {
    let project: Project
    let geometry: ProjectGeometry
    @Environment(\.dismiss) private var dismiss
    @Environment(ProjectStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @State private var service = ExportService()
    @State private var selected: Set<ExportFormat> = []
    @State private var language: ExportLanguage = .pt
    @State private var includeContact = true
    @State private var showAddress = true
    @State private var estimates: [ExportFormat: Int] = [:]
    @State private var unavailable: [ExportFormat: LocalizedStringResource] = [:]
    @State private var showMore = false
    @State private var showShare = false
    @State private var showSave = false
    @State private var quickLook: URL?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var files: ProjectFiles { store.files(project.id) }
    private var hasSpots: Bool { !geometry.allSpots.isEmpty }
    private var primary: [ExportFormat] { ExportFormat.allCases.filter { [.tour, .planPDF, .planPNG, .usdz, .panoJPEG].contains($0) } }
    private var more: [ExportFormat] { ExportFormat.allCases.filter { !primary.contains($0) } }
    private var totalBytes: Int64 { Int64(selected.reduce(0) { $0 + (estimates[$1] ?? 0) }) }
    private var plannedCount: Int { ExportPlanner.files(for: Array(selected), geometry: geometry).count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HSSpace.xxl) {
                    if let r = service.result { doneHeader(r) }
                    options
                    formatGroup("Most used", primary)
                    DisclosureGroup(isExpanded: $showMore) {
                        VStack(spacing: 0) { rows(more) }.padding(.top, HSSpace.m)
                    } label: {
                        SectionHeader(title: "More formats")
                    }
                    .tint(.hsTextTertiary)
                    if let error = service.lastError {
                        Label(error, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.hsWarn)
                    }
                }
                .padding(.horizontal, HSSpace.margin)
                .padding(.vertical, HSSpace.l)
            }
            .safeAreaInset(edge: .bottom) { footer }
            .background(Color.hsBgRaised.ignoresSafeArea())
            .navigationTitle(Text("Export"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .presentationDetents([.large])
        .presentationCornerRadius(HSRadius.sheet)
        .interactiveDismissDisabled(service.isRunning)
        .sensoryFeedback(.exportComplete, trigger: service.result != nil)
        .hsCelebrate(service.result != nil, reduceMotion: reduceMotion)
        .sheet(isPresented: $showShare) { if let r = service.result { ShareSheet(items: r.shareItems).ignoresSafeArea() } }
        .sheet(isPresented: $showSave) { if let r = service.result { SaveToFilesPicker(urls: r.shareItems).ignoresSafeArea() } }
        .quickLookPreview($quickLook)
        .onAppear(perform: setUp)
    }

    // MARK: Options

    private var options: some View {
        VStack(alignment: .leading, spacing: HSSpace.m) {
            SectionHeader(title: "Language of the files")
            HStack(spacing: HSSpace.s) {
                SelectChip(title: "Português", isSelected: language == .pt) { language = .pt }
                SelectChip(title: "English", isSelected: language == .en) { language = .en }
            }
            VStack(spacing: 0) {
                Toggle(isOn: $includeContact) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Contact card in the tour").hsPrimaryText()
                        Group {
                            if settings.hasContact { Text(verbatim: settings.contactName) } else { Text("Add your details in Settings first") }
                        }
                        .font(.footnote).hsTertiaryText()
                    }
                }
                .disabled(!settings.hasContact)
                .frame(minHeight: 56)
                Divider().overlay(Color.hsLineHairline)
                Toggle(isOn: $showAddress) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Show the address").hsPrimaryText()
                        Text("Turn off for listings that hide it").font(.footnote).hsTertiaryText()
                    }
                }
                .frame(minHeight: 56)
            }
            .tint(.hsAccent)
            .padding(.horizontal, HSSpace.l)
            .background(Color.hsBgCard, in: .rect(cornerRadius: HSRadius.card))
        }
        .disabled(service.isRunning)
    }

    private func formatGroup(_ title: LocalizedStringKey, _ formats: [ExportFormat]) -> some View {
        VStack(alignment: .leading, spacing: HSSpace.m) {
            SectionHeader(title: title)
            VStack(spacing: 0) { rows(formats) }
        }
    }

    @ViewBuilder private func rows(_ formats: [ExportFormat]) -> some View {
        ForEach(formats) { f in
            ExportRow(format: f, isSelected: selected.contains(f), estimate: estimates[f], state: service.rows[f] ?? .idle,
                      unavailable: unavailable[f], onToggle: { toggle(f) },
                      onPreview: f == .usdz ? previewUSDZ : nil)
            if f != formats.last { Divider().overlay(Color.hsLineHairline).padding(.leading, 68) }
        }
    }

    // MARK: Footer

    @ViewBuilder private var footer: some View {
        VStack(spacing: HSSpace.s) {
            if service.result != nil {
                HSButton("Share", systemImage: "square.and.arrow.up") { showShare = true }
                HSButton("Save to Files", kind: .ghost) { showSave = true }
            } else {
                if !selected.isEmpty {
                    Text("\(plannedCount) files · about \(Fmt.bytes(totalBytes))\(ExportPlanner.shouldZip(fileCount: plannedCount) ? String(localized: " · shared as one zip") : "")")
                        .font(.footnote).hsSecondaryText()
                }
                HSButton("Export", systemImage: "arrow.down.doc", isLoading: service.isRunning) { run() }
                    .disabled(selected.isEmpty)
            }
        }
        .padding(.horizontal, HSSpace.margin)
        .padding(.top, HSSpace.m)
        .padding(.bottom, HSSpace.s)
        .background(Color.hsBgRaised)
    }

    private func doneHeader(_ r: ExportResult) -> some View {
        HStack(spacing: HSSpace.l) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 44)).foregroundStyle(.hsAccent)
            VStack(alignment: .leading, spacing: 2) {
                Text("Exported. \(r.fileCount) files ready to share.").font(.hsTitle2).hsPrimaryText()
                    .fixedSize(horizontal: false, vertical: true)
                if r.zipped { Text("Shared as one zip").font(.footnote).hsSecondaryText() }
            }
        }
        .transition(.scale(scale: 0.9).combined(with: .opacity))
    }

    // MARK: Actions

    private func setUp() {
        language = settings.exportLanguage
        includeContact = settings.includeContact && settings.hasContact
        showAddress = settings.showAddress
        unavailable = ExportService.unavailable(geometry: geometry, files: files)
        selected = Set(ExportFormat.allCases.filter { $0.isDefault(hasSpots: hasSpots) && unavailable[$0] == nil })
        estimates = service.estimates(geometry: geometry, files: files)
    }

    private func toggle(_ f: ExportFormat) {
        guard unavailable[f] == nil, !service.isRunning else { return }
        if service.result != nil { service.reset() }
        if selected.contains(f) { selected.remove(f) } else { selected.insert(f) }
    }

    private func run() {
        settings.exportLanguage = language
        settings.showAddress = showAddress
        if settings.hasContact { settings.includeContact = includeContact }
        let opts = ExportOptions(formats: selected, language: language, showAddress: showAddress,
                                 contact: includeContact ? settings.tourContact : nil, tipologiaOverride: project.tipologiaOverride)
        Task { await service.run(geometry: geometry, files: files, options: opts) }
    }

    private func previewUSDZ() {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(ExportPlanner.slug(geometry.title)).usdz")
        do {
            try USDZExporter.write(geometry: geometry, structure: files.structureUSDZ, language: language, to: url)
            quickLook = url
        } catch {
            AppLog.export.error("usdz preview failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

/// One format: art, name, what it is for, size estimate, and its progress while exporting.
struct ExportRow: View {
    let format: ExportFormat
    let isSelected: Bool
    let estimate: Int?
    let state: ExportRowState
    let unavailable: LocalizedStringResource?
    let onToggle: () -> Void
    var onPreview: (() -> Void)?

    var body: some View {
        HStack(spacing: HSSpace.m) {
            Image(format.art).resizable().scaledToFit().frame(width: 44, height: 44)
                .clipShape(.rect(cornerRadius: 10)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(format.title).font(.body).hsPrimaryText()
                Group {
                    if let unavailable { Text(unavailable) }
                    else if case .failed(let message) = state { Text(message).foregroundStyle(.hsDanger) }
                    else { Text(format.subtitle) }
                }
                .font(.footnote).hsTertiaryText().lineLimit(2)
            }
            Spacer(minLength: HSSpace.s)
            if let onPreview, unavailable == nil {
                Button(action: onPreview) { Image(systemName: "eye").hsSecondaryText().frame(width: 36, height: 36) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Preview in 3D"))
            }
            trailing
        }
        .padding(.horizontal, HSSpace.l)
        .frame(minHeight: 68)
        .background(Color.hsBgCard)
        .contentShape(.rect)
        .onTapGesture(perform: onToggle)
        .opacity(unavailable == nil ? 1 : 0.5)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder private var trailing: some View {
        switch state {
        case .working: ProgressRing(progress: nil, size: 24, lineWidth: 2.5)
        case .queued: ProgressRing(progress: 0, size: 24, lineWidth: 2.5)
        case .done(let bytes):
            HStack(spacing: 6) {
                Text(Fmt.bytes(bytes)).font(.caption.monospacedDigit()).hsTertiaryText()
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.hsTextSecondary)
            }
        case .failed: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.hsDanger)
        case .idle:
            HStack(spacing: HSSpace.s) {
                if let estimate, unavailable == nil { Text("≈ \(Fmt.bytes(Int64(estimate)))").font(.caption.monospacedDigit()).hsTertiaryText() }
                // Neutral checks: the accent belongs to the Export button on this screen.
                ZStack {
                    Circle().strokeBorder(Color.hsLineStrong, lineWidth: 1.5).opacity(isSelected ? 0 : 1)
                    if isSelected {
                        Circle().fill(Color.hsTextPrimary)
                        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.hsBgBase)
                    }
                }
                .frame(width: 24, height: 24)
            }
        }
    }
}

extension ExportFormat {
    var title: LocalizedStringResource {
        switch self {
        case .tour: "Offline tour"
        case .planPDF: "Floor plan (PDF)"
        case .planPNG: "Floor plan (image)"
        case .usdz: "3D model (USDZ)"
        case .glb: "3D model (GLB)"
        case .obj: "3D model (OBJ)"
        case .dxf: "Floor plan (DXF)"
        case .svg: "Floor plan (SVG)"
        case .panoJPEG: "360° photos"
        case .csv: "Room table (CSV)"
        case .rawJSON: "Scan data (JSON)"
        case .captureZIP: "Photos for 3D reconstruction"
        }
    }

    var subtitle: LocalizedStringResource {
        switch self {
        case .tour: "Opens offline in any browser"
        case .planPDF: "A4 at 1:100 with m², one page per floor"
        case .planPNG: "For WhatsApp and listing sites"
        case .usdz: "Opens on iPhone, iPad and Mac"
        case .glb: "For web 3D viewers and Blender"
        case .obj: "For 3D and CAD tools"
        case .dxf: "For AutoCAD and architects"
        case .svg: "Vector plan you can edit"
        case .panoJPEG: "JPEG with 360° metadata, for listing sites"
        case .csv: "Area of each room, for spreadsheets"
        case .rawJSON: "RoomPlan output, for developers"
        case .captureZIP: "Photos with camera poses (Nerfstudio)"
        }
    }

    var art: String {
        switch self {
        case .tour: "ArtFormatTour"
        case .planPDF, .planPNG, .svg: "ArtFormatPlan"
        case .usdz, .glb, .obj: "ArtFormatCube"
        case .dxf: "ArtFormatCad"
        case .panoJPEG: "ArtFormatPano"
        case .csv: "ArtFormatTable"
        case .rawJSON: "ArtFormatCode"
        case .captureZIP: "ArtFormatCapture"
        }
    }
}
