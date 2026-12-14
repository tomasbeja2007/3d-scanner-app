import SwiftUI
import SwiftData
import HomeScanCore

/// One home: the viewer as hero, the numbers an agent quotes, anything to fix, rooms, then actions.
struct ProjectView: View {
    @Bindable var project: Project
    @Environment(ProjectStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var context
    @State private var viewer = ViewerController()
    @State private var viewerURL: URL?
    @State private var geometry = ProjectGeometry(title: "")
    @State private var showExport = false
    @State private var renamingRoom: RoomGeometry?
    @State private var roomName = ""
    @State private var deletingRoom: RoomGeometry?
    @State private var confirmDelete = false

    private var files: ProjectFiles { store.files(project.id) }
    private var summary: AreaSummary { AreaSummary(rooms: geometry.rooms, tipologiaOverride: project.tipologiaOverride) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HSSpace.xxl) {
                hero
                metrics
                issues
                if !geometry.rooms.isEmpty { roomsSection }
            }
            .padding(.bottom, 140)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom) { actions }
        .hsScreenBackground()
        .navigationTitle(project.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .task(id: store.revision) { await reload() }
        .onChange(of: viewer.isReady) { _, ready in if ready { Task { await saveCoverIfNeeded() } } }
        .sheet(isPresented: $showExport) { ExportSheet(project: project, geometry: geometry) }
        .alert("Rename room", isPresented: Binding(get: { renamingRoom != nil }, set: { if !$0 { renamingRoom = nil } })) {
            TextField("Name", text: $roomName)
            Button("Save") { renameRoom() }
            Button("Cancel", role: .cancel) { renamingRoom = nil }
        }
        .confirmationDialog("Delete this room?", isPresented: Binding(get: { deletingRoom != nil }, set: { if !$0 { deletingRoom = nil } }),
                            titleVisibility: .visible, presenting: deletingRoom) { r in
            Button("Delete \(Fmt.roomName(r.name))", role: .destructive) { deleteRoom(r) }
        } message: { _ in Text("Its 360° photos are removed too. You can scan it again with Continue scanning.") }
        .confirmationDialog("Delete this home?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                // Pop first; delete once the view is gone so nothing reads a deleted model mid-animation.
                router.path.removeAll()
                let (p, s, c) = (project, store, context)
                Task { try? await Task.sleep(for: .milliseconds(600)); s.delete(p, in: c) }
            }
        } message: { Text("Scans, 360° photos and exports on this iPhone are removed. Files you already shared are not affected.") }
    }

    // MARK: Hero

    private var hero: some View {
        ZStack(alignment: .bottom) {
            Color.hsBgRaised
            if let viewerURL, !geometry.rooms.isEmpty {
                ViewerWebView(htmlURL: viewerURL, readAccess: files.root, controller: viewer, revision: store.revision)
                    .opacity(viewer.isReady ? 1 : 0)
                if !viewer.isReady { SkeletonShimmer(cornerRadius: 0) }
            } else if geometry.rooms.isEmpty {
                EmptyState(image: "ArtFormatCube", title: "No rooms yet", message: "Tap Continue scanning to scan the first room.")
            }
            if !geometry.rooms.isEmpty {
                HStack(spacing: HSSpace.xs) {
                    modeChip(.dollhouse, "3D")
                    modeChip(.plan, "Plan")
                    if !geometry.allSpots.isEmpty { modeChip(.pano, "360°") }
                }
                .padding(HSSpace.xs)
                .background(.ultraThinMaterial, in: .capsule)
                .padding(.bottom, HSSpace.l)
            }
        }
        .frame(height: 420)
        .clipped()
    }

    private func modeChip(_ mode: ViewerMode, _ title: LocalizedStringKey) -> some View {
        Button {
            if mode == .pano, let first = geometry.allSpots.first { viewer.diveTo(first.spot.id) } else { viewer.setMode(mode) }
        } label: {
            Text(title).font(.subheadline.weight(.semibold))
                .foregroundStyle(viewer.mode == mode ? Color.hsTextPrimary : Color.hsTextSecondary)
                .padding(.horizontal, HSSpace.l).frame(height: 36)
                .background(viewer.mode == mode ? Color.hsBgElevated : .clear, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(viewer.mode == mode ? .isSelected : [])
    }

    // MARK: Numbers

    private var metrics: some View {
        HSCard {
            Grid(alignment: .leading, horizontalSpacing: HSSpace.l, verticalSpacing: HSSpace.l) {
                GridRow {
                    MetricTile(value: summary.tipologia, label: "Type")
                    MetricTile(value: Fmt.area(summary.interior), label: "Usable area", approximate: true)
                }
                GridRow {
                    MetricTile(value: Fmt.count(summary.interiorRoomCount), label: "Rooms")
                    MetricTile(value: Fmt.count(summary.spotCount), label: "360° photos")
                }
                if summary.exterior > 0 {
                    GridRow {
                        MetricTile(value: Fmt.area(summary.exterior), label: "Outdoor area", approximate: true)
                        Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    }
                }
            }
            if !project.address.isEmpty || !project.reference.isEmpty {
                Divider().overlay(Color.hsLineHairline).padding(.vertical, HSSpace.m)
                VStack(alignment: .leading, spacing: 2) {
                    if !project.address.isEmpty { Text(project.address).font(.subheadline).hsSecondaryText() }
                    if !project.reference.isEmpty { Text(project.reference).font(.footnote.monospacedDigit()).hsTertiaryText() }
                }
            }
        }
        .padding(.horizontal, HSSpace.margin)
    }

    @ViewBuilder private var issues: some View {
        let list = issueList
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: HSSpace.m) {
                SectionHeader(title: "To check")
                ForEach(list, id: \.title) { issue in
                    HStack(alignment: .top, spacing: HSSpace.m) {
                        Image(systemName: issue.symbol).foregroundStyle(.hsWarn).frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(issue.title).font(.subheadline.weight(.semibold)).hsPrimaryText()
                            Text(issue.detail).font(.footnote).hsSecondaryText().fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(HSSpace.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.hsBgCard, in: .rect(cornerRadius: HSRadius.button))
                }
            }
            .padding(.horizontal, HSSpace.margin)
        }
    }

    private struct Issue { var symbol: String; var title: LocalizedStringResource; var detail: LocalizedStringResource }

    private var exportIsPrimary: Bool { !geometry.rooms.isEmpty && issueList.isEmpty }

    private var issueList: [Issue] {
        var out: [Issue] = []
        if project.needsMerge {
            out.append(Issue(symbol: "square.on.square.dashed", title: "Rooms placed side by side",
                             detail: "Rooms could not be joined into one model. Plans and tours still work; the USDZ uses our own model."))
        }
        if project.sectionCount > 1 {
            out.append(Issue(symbol: "rectangle.split.2x1", title: "Scanned in separate parts",
                             detail: "Some rooms were scanned after the iPhone lost track. Check that walls line up in the plan."))
        }
        if !geometry.rooms.isEmpty && geometry.allSpots.isEmpty {
            out.append(Issue(symbol: "pano", title: "No 360° photos yet",
                             detail: "Add one in the living room at least, so buyers can look around."))
        }
        return out
    }

    // MARK: Rooms

    private var roomsSection: some View {
        VStack(alignment: .leading, spacing: HSSpace.m) {
            ForEach(geometry.floorIndices, id: \.self) { floor in
                let rooms = geometry.rooms.filter { $0.floorIndex == floor }.sorted { $0.order < $1.order }
                let floorArea = rooms.filter { !$0.isExterior }.reduce(0) { $0 + $1.area }
                SectionHeader(title: geometry.floorIndices.count > 1 ? "Floor \(floor)" : "Rooms",
                              trailing: "≈ \(Fmt.area(floorArea))")
                VStack(spacing: 0) {
                    ForEach(rooms) { room in
                        Button { viewer.focusRoom(room.id) } label: { roomRow(room) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Rename", systemImage: "pencil") { roomName = room.name; renamingRoom = room }
                                Button("Delete", systemImage: "trash", role: .destructive) { deletingRoom = room }
                            }
                        if room.id != rooms.last?.id { Divider().overlay(Color.hsLineHairline).padding(.leading, 56) }
                    }
                }
                .background(Color.hsBgCard, in: .rect(cornerRadius: HSRadius.card))
                .overlay(RoundedRectangle(cornerRadius: HSRadius.card).strokeBorder(Color.hsLineHairline, lineWidth: 1))
            }
        }
        .padding(.horizontal, HSSpace.margin)
    }

    private func roomRow(_ room: RoomGeometry) -> some View {
        HStack(spacing: HSSpace.m) {
            RoundedRectangle(cornerRadius: 6).fill(Color(rgb: room.material.color)).frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(Fmt.roomName(room.name)).font(.body).hsPrimaryText()
                Text(Fmt.material(room.material)).font(.footnote).hsTertiaryText()
            }
            Spacer()
            if !room.spots.isEmpty {
                Image(systemName: "pano").font(.footnote).foregroundStyle(.hsTextTertiary).accessibilityLabel(Text("Has a 360° photo"))
            }
            Text("≈ \(Fmt.area(room.area))").font(.subheadline.monospacedDigit()).hsSecondaryText()
        }
        .padding(.horizontal, HSSpace.l)
        .frame(minHeight: 56)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    // MARK: Actions

    private var actions: some View {
        HStack(spacing: HSSpace.m) {
            // When nothing is left to check, exporting is the next step; otherwise scanning is.
            if exportIsPrimary {
                HSButton("Continue scanning", kind: .secondary, expands: false) { router.capture(project) }
                HSButton("Export") { showExport = true }
            } else {
                HSButton("Export", kind: .secondary, expands: false) { showExport = true }
                    .disabled(geometry.rooms.isEmpty)
                HSButton("Continue scanning") { router.capture(project) }
            }
                .disabled(!AppEnvironment.supportsRoomPlan)
        }
        .padding(.horizontal, HSSpace.margin)
        .padding(.top, HSSpace.m)
        .padding(.bottom, HSSpace.s)
        .background(LinearGradient(colors: [.hsBgBase.opacity(0), .hsBgBase], startPoint: .top, endPoint: .center).ignoresSafeArea())
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Picker("Type", selection: Binding(get: { project.tipologiaOverride ?? "" }, set: { setTipologia($0) })) {
                    Text("Automatic (\(AreaSummary(rooms: geometry.rooms, tipologiaOverride: nil).tipologia))").tag("")
                    ForEach(["T0", "T1", "T2", "T3", "T4", "T5"], id: \.self) { Text($0).tag($0) }
                }
                Button("Delete home", systemImage: "trash", role: .destructive) { confirmDelete = true }
            } label: {
                Image(systemName: "ellipsis").frame(width: 44, height: 44)
            }
            .accessibilityLabel(Text("More"))
        }
    }

    // MARK: Data

    private func reload() async {
        geometry = store.geometry(for: project)
        guard !geometry.rooms.isEmpty else { viewerURL = nil; return }
        viewerURL = await ViewerDocument.prepare(geometry: geometry, files: files, lang: Fmt.appLanguage, contact: settings.tourContact)
    }

    private func saveCoverIfNeeded() async {
        let coverDate = (try? files.cover.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        let geoDate = (try? files.geometry.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        guard coverDate < geoDate else { return }
        try? await Task.sleep(for: .milliseconds(1200))
        if let jpeg = await viewer.captureCover() { try? jpeg.write(to: files.cover, options: .atomic) }
    }

    private func setTipologia(_ value: String) {
        project.tipologiaOverride = value.isEmpty ? nil : value
        store.refreshSummary(project, geometry: geometry)
    }

    private func renameRoom() {
        guard let r = renamingRoom else { return }
        let name = roomName.trimmingCharacters(in: .whitespaces)
        renamingRoom = nil
        guard !name.isEmpty, let i = geometry.rooms.firstIndex(where: { $0.id == r.id }) else { return }
        var g = geometry
        g.rooms[i].name = RoomNaming.uniqueName(name, existing: g.rooms.filter { $0.id != r.id }.map(\.name))
        g.rooms[i].kind = RoomNaming.kind(forName: g.rooms[i].name)
        try? store.save(g, for: project)
    }

    private func deleteRoom(_ r: RoomGeometry) {
        var g = geometry
        g.rooms.removeAll { $0.id == r.id }
        for s in r.spots { try? FileManager.default.removeItem(at: files.root.appending(path: s.pano)) }
        try? FileManager.default.removeItem(at: files.capturedRoom(r.id))
        try? store.save(g, for: project)
        project.needsMerge = true
    }
}
