import SwiftUI
import HomeScanCore

/// 360° spot: live preview, target dots to fill by turning on the spot; auto-capture when steady.
struct SpotCaptureView: View {
    let session: ScanSession
    @State private var engine: SpotCaptureEngine
    @State private var saving = false
    @State private var saveError: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(session: ScanSession) {
        self.session = session
        _engine = State(initialValue: SpotCaptureEngine(backend: session.backend))
    }

    var body: some View {
        ZStack {
            switch engine.phase {
            case .aiming, .paused:
                aiming
            case .stitching(let p):
                stitching(p)
            case .review:
                review
            case .failed(let message):
                failed(message)
            }
        }
        .sensoryFeedback(.targetCaptured, trigger: engine.captureTick)
        .sensoryFeedback(.drift, trigger: engine.driftTick)
        .onAppear { engine.start() }
        .onDisappear { engine.cancel() }
    }

    // MARK: Aiming

    private var aiming: some View {
        GeometryReader { geo in
            ZStack {
                if engine.isDemo { Color.hsBgBase } else { FramePreviewView(backend: session.backend) }
                // Scrims keep the HUD readable over white walls.
                VStack {
                    LinearGradient(colors: [.black.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom).frame(height: 140)
                    Spacer()
                    LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom).frame(height: 160)
                }
                .allowsHitTesting(false)
                targetsLayer(size: geo.size)
                crosshair.position(x: geo.size.width / 2, y: geo.size.height / 2)
                VStack(spacing: HSSpace.m) {
                    HStack {
                        CaptureCloseButton { engine.cancel(); session.endSpot() }
                        Spacer()
                        ProgressRing(progress: engine.progress, size: 60, lineWidth: 3, label: engine.progressLabel)
                            .background(.ultraThinMaterial, in: .circle)
                    }
                    .padding(.horizontal, HSSpace.l)
                    if engine.phase == .paused {
                        InstructionToast(text: "Step back to where you started", systemImage: "location.north.circle")
                    } else {
                        InstructionToast(text: engine.captured.isEmpty ? "Stand still and point at the first dot" : "Turn slowly to the next dot",
                                         systemImage: "arrow.turn.up.right")
                    }
                    Spacer()
                    Text("Keep the iPhone in one spot and turn slowly. Exposure is locked so the photo stays even.")
                        .font(.footnote).foregroundStyle(.white).multilineTextAlignment(.center)
                        .padding(.horizontal, HSSpace.xxl)
                    if engine.canFinishEarly && engine.captured.count < engine.targets.count {
                        Button { Task { await engine.finish() } } label: {
                            HUDCapsule { Text("Finish now").font(.headline).hsPrimaryText() }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, HSSpace.s)
                .padding(.bottom, HSSpace.l)
            }
        }
        .ignoresSafeArea(edges: .horizontal)
    }

    private var crosshair: some View {
        Circle().strokeBorder(Color.white.opacity(0.8), lineWidth: 2).frame(width: 46, height: 46)
            .shadow(color: .black.opacity(0.4), radius: 4)
            .accessibilityHidden(true)
    }

    /// Projects each target direction onto the portrait preview (aspect-fill of the landscape sensor).
    private func targetsLayer(size: CGSize) -> some View {
        let scale = max(size.width / engine.sensorShortSide, size.height / engine.sensorLongSide)
        let f = engine.focalPixels * scale
        let fwd = engine.forward, right = engine.screenRight, up = engine.screenUp
        return ZStack {
            ForEach(engine.targets) { t in
                let d = t.direction
                let z = d.dot(fwd)
                if z > 0.15 {
                    let x = size.width / 2 + f * d.dot(right) / z
                    let y = size.height / 2 - f * d.dot(up) / z
                    if x > -40 && x < size.width + 40 && y > -40 && y < size.height + 40 {
                        TargetDot(state: engine.captured.contains(t.id) ? .captured : (engine.alignedTarget == t.id ? .aligned : .pending))
                            .position(x: x, y: y)
                    }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("\(engine.captured.count) of \(engine.targets.count) photos taken"))
    }

    // MARK: Stitching / review

    private func stitching(_ p: Double) -> some View {
        VStack(spacing: HSSpace.l) {
            ProgressRing(progress: p, size: 72, lineWidth: 4, label: p.formatted(.percent.precision(.fractionLength(0))))
            Text("Making the 360° photo").font(.headline).hsPrimaryText()
            Text("Faces are blurred automatically.").font(.subheadline).hsSecondaryText()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.hsBgBase.ignoresSafeArea())
    }

    private var review: some View {
        VStack(alignment: .leading, spacing: HSSpace.l) {
            Text("Check the 360° photo").font(.hsTitle1).hsPrimaryText()
            if let room = session.geometry.rooms.last { Text(Fmt.roomName(room.name)).font(.subheadline).hsSecondaryText() }
            if let img = engine.resultImage {
                Image(decorative: img, scale: 1).resizable().scaledToFill()
                    .frame(maxWidth: .infinity).frame(height: 240).clipped()
                    .clipShape(.rect(cornerRadius: HSRadius.thumb))
                    .overlay(RoundedRectangle(cornerRadius: HSRadius.thumb).strokeBorder(Color.hsLineHairline, lineWidth: 1))
            }
            if engine.facesBlurred > 0 {
                Label("\(engine.facesBlurred) faces blurred", systemImage: "person.crop.circle.badge.checkmark").font(.footnote).hsSecondaryText()
            }
            Text("Look for doubled edges or missing patches. If you see them, take it again and turn more slowly.")
                .font(.subheadline).hsSecondaryText().fixedSize(horizontal: false, vertical: true)
            if let saveError { Text(saveError).font(.footnote).foregroundStyle(.hsDanger) }
            Spacer()
            HStack(spacing: HSSpace.m) {
                HSButton("Take again", kind: .secondary, expands: false) { engine.redo() }
                HSButton("Keep 360°", systemImage: "checkmark", isLoading: saving) { keep() }
            }
        }
        .padding(.horizontal, HSSpace.margin)
        .padding(.top, HSSpace.x3)
        .padding(.bottom, HSSpace.s)
        .background(Color.hsBgBase.ignoresSafeArea())
    }

    private func failed(_ message: String) -> some View {
        VStack(spacing: HSSpace.l) {
            Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(.hsWarn)
            Text(message).font(.headline).hsPrimaryText().multilineTextAlignment(.center)
            HSButton("Try again") { engine.redo() }
            HSButton("Back", kind: .ghost) { session.endSpot() }
        }
        .padding(HSSpace.xxl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.hsBgBase.ignoresSafeArea())
    }

    private func keep() {
        guard let jpeg = engine.encodedResult() else { saveError = String(localized: "The photo could not be saved. Take it again."); return }
        saving = true
        defer { saving = false }
        do {
            let pos = engine.isDemo ? demoPosition() : engine.position
            try session.addSpot(jpeg: jpeg, at: pos, coverage: engine.coverage, roomId: nil)
            session.endSpot()
        } catch {
            saveError = error.localizedDescription
        }
    }

    /// Demo: put the spot in the middle of the last room.
    private func demoPosition() -> Vec3 {
        guard let r = session.geometry.rooms.last, !r.floor.isEmpty else { return .zero }
        let c = PolygonMath.centroid(r.floor)
        return Vec3(c.x, r.floorY, c.y)
    }
}
