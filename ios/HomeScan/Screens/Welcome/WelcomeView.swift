import SwiftUI
import SwiftData

/// First run: what the app does, in three lines, and a way into the demo home.
struct WelcomeView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ProjectStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var context
    @State private var installingDemo = false

    var body: some View {
        VStack(spacing: 0) {
            Image("ArtWelcome")
                .resizable().scaledToFit()
                .frame(maxHeight: 220)
                .padding(.top, HSSpace.l)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: HSSpace.xl) {
                Text("Scan a home in minutes")
                    .font(.hsDisplay()).hsPrimaryText()
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: HSSpace.l) {
                    point("cube.transparent", "Walk each room with your iPhone. Walls, doors and windows appear as you go.")
                    point("pano", "Add 360° photos from the spots buyers will see the home from.")
                    point("square.and.arrow.up", "Share a floor plan with m², a 3D model and a tour that opens offline.")
                }
                Text("Everything stays on this iPhone. No account needed.")
                    .font(.footnote).hsTertiaryText()
            }
            .padding(.horizontal, HSSpace.margin)
            .padding(.top, HSSpace.xxl)
            Spacer(minLength: HSSpace.xl)
            VStack(spacing: HSSpace.s) {
                HSButton("Get started", systemImage: "arrow.right") { settings.hasSeenWelcome = true }
                HSButton("Explore the demo home", kind: .ghost, isLoading: installingDemo) { openDemo() }
            }
            .padding(.horizontal, HSSpace.margin)
            .padding(.bottom, HSSpace.l)
        }
        .hsScreenBackground()
    }

    private func point(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: HSSpace.m) {
            Image(systemName: symbol).font(.body.weight(.semibold)).foregroundStyle(.hsTextSecondary).frame(width: 24)
            Text(text).font(.body).hsSecondaryText().fixedSize(horizontal: false, vertical: true)
        }
    }

    private func openDemo() {
        installingDemo = true
        let project = try? DemoProject.install(store: store, context: context)
        settings.hasSeenWelcome = true
        installingDemo = false
        if let project { router.open(project) }
    }
}
