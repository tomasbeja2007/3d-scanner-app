import SwiftUI
import HomeScanCore

/// The whole visit, full screen. The single RoomCaptureView sits underneath every stage so the ARSession
/// and its world map carry from room to room; each stage is an overlay on top of it.
struct CaptureFlowView: View {
    let project: Project
    @Environment(ProjectStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @State private var session: ScanSession?
    @State private var thermal = ThermalMonitor()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let session {
                CaptureHostView(view: session.backend.captureView)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
                stage(session)
                #if DEBUG
                if settings.showCoordinateOverlay { CoordinateOverlay(backend: session.backend) }
                #endif
            }
        }
        .sensoryFeedback(.roomDone, trigger: session?.roomDoneTick ?? 0)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            if session == nil {
                let s = ScanSession(project: project, store: store)
                session = s
                s.begin()
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            session?.end()
        }
    }

    @ViewBuilder private func stage(_ s: ScanSession) -> some View {
        switch s.stage {
        case .relocalizing:
            RelocalisationView(session: s, onClose: close)
        case .scanning, .processing:
            RoomScanView(session: s, thermal: thermal, onClose: close)
        case .reviewing:
            if let room = s.pendingRoom {
                RoomReviewView(session: s, room: room).transition(.move(edge: .bottom))
            }
        case .betweenRooms:
            BetweenRoomsView(session: s, onFinish: close)
        case .spot:
            SpotCaptureView(session: s)
        }
    }

    private func close() {
        session?.end()
        dismiss()
    }
}

/// Hosts the backend's capture view (RoomCaptureView on device, the demo canvas in the Simulator).
struct CaptureHostView: UIViewRepresentable {
    let view: UIView
    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .black
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            view.topAnchor.constraint(equalTo: container.topAnchor),
            view.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        return container
    }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

/// Close button used on every capture overlay.
struct CaptureCloseButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.body.weight(.semibold)).hsPrimaryText().frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: .circle)
        }
        .accessibilityLabel(Text("Close"))
    }
}

#if DEBUG
/// Settings › Developer › Coordinate overlay: live camera position and heading in world coordinates.
struct CoordinateOverlay: View {
    let backend: any RoomCaptureBackend
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            let s = backend.latestSample()
            let p = s?.cameraToWorld.translation
            let f = s?.cameraToWorld.transformDirection(Vec3(0, 0, -1))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: p.map { String(format: "x %+.2f  y %+.2f  z %+.2f", $0.x, $0.y, $0.z) } ?? "no pose")
                Text(verbatim: f.map { String(format: "fwd %+.2f %+.2f %+.2f  yaw %+.0f°", $0.x, $0.y, $0.z, atan2($0.x, -$0.z) * 180 / .pi) } ?? "")
            }
            .font(.system(size: 11, design: .monospaced)).foregroundStyle(.white)
            .padding(6).background(.black.opacity(0.6), in: .rect(cornerRadius: 6))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .padding(.leading, HSSpace.s).padding(.bottom, 120)
        .allowsHitTesting(false)
    }
}
#endif
