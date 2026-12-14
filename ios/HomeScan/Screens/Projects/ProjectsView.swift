import SwiftUI
import SwiftData

struct ProjectsView: View {
    @Environment(ProjectStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var context
    @Query(sort: \Project.updatedAt, order: .reverse) private var projects: [Project]
    @State private var pendingDelete: Project?
    @State private var renaming: Project?
    @State private var newTitle = ""

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: HSSpace.l) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Projects").font(.hsTitle1).hsPrimaryText().accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { router.path.append(.settings) } label: {
                        Image(systemName: "gearshape").font(.title3).hsSecondaryText().frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(Text("Settings"))
                }
                .padding(.top, HSSpace.s)

                if projects.isEmpty {
                    EmptyState(image: "ArtEmptyState", title: "No homes yet",
                               message: "Start a new scan, or open the demo home to see what you will get.")
                        .frame(maxWidth: .infinity)
                        .padding(.top, HSSpace.x4)
                    HSButton("Open the demo home", kind: .secondary) { openDemo() }
                } else {
                    ForEach(projects) { project in
                        Button { router.open(project) } label: { ProjectCard(project: project) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Rename", systemImage: "pencil") { newTitle = project.title; renaming = project }
                                Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = project }
                            }
                    }
                }
            }
            .padding(.horizontal, HSSpace.margin)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom) {
            HSButton("New scan", systemImage: "plus") { router.showNewScan = true }
                .padding(.horizontal, HSSpace.margin)
                .padding(.bottom, HSSpace.s)
                .background(LinearGradient(colors: [.hsBgBase.opacity(0), .hsBgBase], startPoint: .top, endPoint: .center).ignoresSafeArea())
        }
        .hsScreenBackground()
        .toolbarVisibility(.hidden, for: .navigationBar)
        .confirmationDialog("Delete this home?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            titleVisibility: .visible, presenting: pendingDelete) { p in
            Button("Delete", role: .destructive) { store.delete(p, in: context) }
        } message: { _ in
            Text("Scans, 360° photos and exports on this iPhone are removed. Files you already shared are not affected.")
        }
        .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newTitle)
            Button("Save") {
                let t = newTitle.trimmingCharacters(in: .whitespaces)
                if let p = renaming, !t.isEmpty { p.title = t; p.updatedAt = .now }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }

    private func openDemo() {
        if let p = try? DemoProject.install(store: store, context: context) { router.open(p) }
    }
}

struct ProjectCard: View {
    let project: Project
    @Environment(ProjectStore.self) private var store

    var body: some View {
        HSCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                cover
                    .frame(height: 168)
                    .frame(maxWidth: .infinity)
                    .clipped()
                VStack(alignment: .leading, spacing: HSSpace.xs) {
                    HStack {
                        Text(project.title).font(.headline).hsPrimaryText().lineLimit(1)
                        Spacer()
                        if project.isDemo { StatusChip(title: "Demo") }
                    }
                    Text(meta).font(.subheadline).hsSecondaryText().lineLimit(1)
                    Text(project.updatedAt, format: .relative(presentation: .named)).font(.footnote).hsTertiaryText()
                }
                .padding(HSSpace.l)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Opens the home"))
    }

    private var meta: String {
        if project.roomCount == 0 { return String(localized: "No rooms yet") }
        let area = Fmt.area(project.areaInterior)
        let rooms = String(localized: "\(project.roomCount) rooms")
        // Skip the tipologia when the title already starts with it ("T2 Almada").
        if project.title.hasPrefix(project.tipologia + " ") { return "≈ \(area) · \(rooms)" }
        return "\(project.tipologia) · ≈ \(area) · \(rooms)"
    }

    @ViewBuilder private var cover: some View {
        let url = store.files(project.id).cover
        if let img = UIImage(contentsOfFile: url.path(percentEncoded: false)) {
            Image(uiImage: img).resizable().scaledToFill()
        } else {
            ZStack {
                Color.hsBgElevated
                Image("ArtFormatCube").resizable().scaledToFit().frame(height: 110).opacity(0.9)
            }
            .accessibilityHidden(true)
        }
    }
}
