import SwiftUI
import SwiftData

@main
struct HomeScanApp: App {
    @State private var store = ProjectStore()
    @State private var settings = AppSettings()
    @State private var router = Router()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(settings)
                .environment(router)
                .preferredColorScheme(.dark)
                .tint(.hsAccent)
        }
        .modelContainer(for: Project.self)
    }
}

/// Navigation state: Projects → Project, plus the full-screen capture flow.
@Observable
final class Router {
    enum Route: Hashable { case project(UUID), settings }
    var path: [Route] = []
    /// Project whose capture flow is open.
    var capturing: CaptureTarget?
    var showNewScan = false
    /// Capture to open once the New scan sheet has finished dismissing (two presentations in one pass drop the second).
    var captureAfterSheet: CaptureTarget?

    struct CaptureTarget: Identifiable, Hashable { let id: UUID }

    func open(_ project: Project) { path = [.project(project.id)] }
    func capture(_ project: Project) { capturing = CaptureTarget(id: project.id) }
}

struct RootView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(Router.self) private var router
    @Environment(ProjectStore.self) private var store
    @Environment(\.modelContext) private var context
    @Query private var projects: [Project]

    var body: some View {
        @Bindable var router = router
        Group {
            if settings.hasSeenWelcome {
                NavigationStack(path: $router.path) {
                    ProjectsView()
                        .navigationDestination(for: Router.Route.self) { route in
                            switch route {
                            case .project(let id):
                                if let p = projects.first(where: { $0.id == id }) { ProjectView(project: p) }
                            case .settings: SettingsView()
                            }
                        }
                }
            } else {
                WelcomeView()
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: HSMotion.smooth), value: settings.hasSeenWelcome)
        .sheet(isPresented: $router.showNewScan, onDismiss: {
            if let next = router.captureAfterSheet { router.captureAfterSheet = nil; router.capturing = next }
        }) { NewScanSheet() }
        .fullScreenCover(item: $router.capturing) { target in
            if let p = projects.first(where: { $0.id == target.id }) {
                CaptureFlowView(project: p)
            }
        }
    }
}
