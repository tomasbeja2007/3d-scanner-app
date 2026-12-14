import SwiftUI
import HomeScanCore

/// After each room: check it in 3D, name it, pick the floor material and the piso, then keep it.
struct RoomReviewView: View {
    let session: ScanSession
    @State var room: RoomGeometry
    @State private var customName = ""
    @State private var editingCustom = false
    @State private var previewURL: URL?
    @State private var viewer = ViewerController()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var nameFocused: Bool

    init(session: ScanSession, room: RoomGeometry) {
        self.session = session
        _room = State(initialValue: room)
    }

    private var otherNames: [String] { session.geometry.rooms.filter { $0.id != room.id }.map(\.name) }
    private var floorChoices: [Int] {
        let used = session.geometry.rooms.map(\.floorIndex)
        let top = max(session.project.plannedFloors - 1, used.max() ?? 0, room.floorIndex)
        return Array(0...top)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: HSSpace.xxl) {
                    header
                    preview
                    nameSection
                    materialSection
                    if floorChoices.count > 1 { floorSection }
                }
                .padding(.horizontal, HSSpace.margin)
                .padding(.top, HSSpace.xl)
                .padding(.bottom, HSSpace.xxl)
            }
            .scrollDismissesKeyboard(.interactively)
            actions
        }
        .background(Color.hsBgBase.ignoresSafeArea())
        .task { await preparePreview() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: HSSpace.xs) {
            Text("Room captured").font(.hsTitle1).hsPrimaryText()
            HStack(spacing: HSSpace.s) {
                Text("≈ \(Fmt.area(room.area))").font(.hsMetric).foregroundStyle(.hsAccent)
                Text("\(room.walls.count) walls · \(room.openings.count) openings").font(.subheadline).hsSecondaryText()
            }
        }
    }

    @ViewBuilder private var preview: some View {
        ZStack {
            Color.hsBgCard
            if let previewURL {
                ViewerWebView(htmlURL: previewURL, readAccess: previewURL.deletingLastPathComponent(), controller: viewer)
                    .opacity(viewer.isReady ? 1 : 0)
                    .onChange(of: viewer.isReady) { _, ready in if ready { viewer.singleRoom(room.id) } }
            }
            if !viewer.isReady { SkeletonShimmer(cornerRadius: HSRadius.card) }
        }
        .frame(height: 260)
        .clipShape(.rect(cornerRadius: HSRadius.card))
        .overlay(RoundedRectangle(cornerRadius: HSRadius.card).strokeBorder(Color.hsLineHairline, lineWidth: 1))
        .accessibilityLabel(Text("3D preview of the room"))
    }

    private var nameSection: some View {
        VStack(alignment: .leading, spacing: HSSpace.m) {
            SectionHeader(title: "Name")
            FlowLayout(spacing: HSSpace.s) {
                ForEach(RoomNaming.chipNames, id: \.self) { name in
                    SelectChip(title: Fmt.roomName(name), isSelected: !editingCustom && RoomNaming.baseName(room.name) == name) {
                        editingCustom = false
                        nameFocused = false
                        setName(name)
                    }
                }
                SelectChip(title: String(localized: "Other"), isSelected: editingCustom) {
                    editingCustom = true
                    nameFocused = true
                }
            }
            if editingCustom {
                TextField("Room name", text: $customName, prompt: Text("Suite").foregroundStyle(.hsTextTertiary))
                    .focused($nameFocused)
                    .submitLabel(.done)
                    .onSubmit { setName(customName) }
                    .onChange(of: customName) { _, v in if !v.trimmingCharacters(in: .whitespaces).isEmpty { setName(v) } }
                    .padding(.horizontal, HSSpace.l).frame(height: 52)
                    .background(Color.hsBgElevated, in: .rect(cornerRadius: HSRadius.button))
                    .hsPrimaryText()
            }
            Text("Saved as \(Fmt.roomName(room.name))").font(.footnote).hsTertiaryText()
        }
    }

    private var materialSection: some View {
        VStack(alignment: .leading, spacing: HSSpace.m) {
            SectionHeader(title: "Floor")
            FlowLayout(spacing: HSSpace.s) {
                ForEach(FloorMaterial.allCases, id: \.self) { m in
                    MaterialSwatchChip(title: Fmt.material(m), color: Color(rgb: m.color), isSelected: room.material == m) { room.material = m }
                }
            }
        }
    }

    private var floorSection: some View {
        VStack(alignment: .leading, spacing: HSSpace.m) {
            SectionHeader(title: "Level")
            HStack(spacing: HSSpace.s) {
                ForEach(floorChoices, id: \.self) { i in
                    SelectChip(title: String(localized: "Floor \(i)"), isSelected: room.floorIndex == i) { room.floorIndex = i }
                }
            }
            Text("We suggest a level from the room's height. Change it if it is wrong.").font(.footnote).hsTertiaryText()
        }
    }

    private var actions: some View {
        HStack(spacing: HSSpace.m) {
            HSButton("Scan again", kind: .secondary) {
                session.discardPendingRoom()
                session.startRoom()
            }
            .frame(maxWidth: 140)
            HSButton("Keep room", systemImage: "checkmark") { Task { await session.keep(room) } }
        }
        .padding(.horizontal, HSSpace.margin)
        .padding(.top, HSSpace.m)
        .padding(.bottom, HSSpace.s)
        .background(Color.hsBgRaised.ignoresSafeArea())
    }

    private func setName(_ raw: String) {
        let name = raw.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        room.name = RoomNaming.uniqueName(name, existing: otherNames)
        room.kind = RoomNaming.kind(forName: room.name)
    }

    private func preparePreview() async {
        var g = session.geometry
        g.rooms.removeAll { $0.id == room.id }
        g.rooms.append(room)
        let dir = FileManager.default.temporaryDirectory.appending(path: "review-preview", directoryHint: .isDirectory)
        previewURL = await ViewerDocument.prepare(geometry: g, files: ProjectFiles(root: dir), lang: Fmt.appLanguage, contact: nil)
    }
}

extension Color {
    init(rgb c: RGBColor) { self.init(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: 1) }
}

/// Wrapping row of chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > width { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing
            maxX = max(maxX, x - spacing)
            rowH = max(rowH, s.height)
        }
        return CGSize(width: maxX, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX && x + s.width > bounds.maxX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}
