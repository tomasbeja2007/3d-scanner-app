import SwiftUI
import ARKit
import CoreImage
import HomeScanCore

/// Simulator / `-HomeScanMockHardware`: a scripted scan that returns the demo T2's rooms one by one.
final class DemoRoomBackend: RoomCaptureBackend {
    var arSession: ARSession? { nil }
    var onInstruction: ((ScanInstruction) -> Void)?
    var onStats: ((LiveRoomStats) -> Void)?
    var onTracking: ((TrackingProblem?) -> Void)?
    var onFailure: ((String) -> Void)?

    private let model = DemoScanModel()
    private lazy var host = UIHostingController(rootView: DemoScanView(model: model))
    var captureView: UIView { host.view.backgroundColor = UIColor(Color.hsBgBase); return host.view }

    private var rooms: [RoomGeometry] = []
    private var next = 0
    private var ticker: Task<Void, Never>?

    init() {
        if let dir = Bundle.main.url(forResource: "DemoProject", withExtension: nil),
           let data = try? Data(contentsOf: dir.appending(path: "geometry.json")),
           let g = try? ProjectGeometry.decode(data) {
            rooms = g.rooms.map { r in var r = r; r.spots = []; return r }
        }
    }

    func startRoom() {
        model.progress = 0
        model.room = rooms.isEmpty ? nil : rooms[next % rooms.count]
        let script: [ScanInstruction] = [.normal, .moveCloseToWall, .normal, .slowDown, .normal]
        ticker?.cancel()
        ticker = Task { [weak self] in
            var step = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard let self else { return }
                step += 1
                self.model.progress = min(1, self.model.progress + 0.025)
                if step % 12 == 0 { self.onInstruction?(script[(step / 12) % script.count]) }
                if let r = self.model.room {
                    let k = self.model.progress
                    self.onStats?(LiveRoomStats(walls: Int(Double(r.walls.count) * k), openings: Int(Double(r.openings.count) * k),
                                                objects: Int(Double(r.objects.count) * k), area: r.area * k))
                }
            }
        }
        onTracking?(nil)
    }

    func finishRoom(existingNames: [String], floorHint: [(floorY: Double, floorIndex: Int)]) async throws -> FinishedRoom {
        ticker?.cancel()
        try await Task.sleep(for: .milliseconds(700)) // "Processing…"
        guard !rooms.isEmpty else { throw CocoaError(.fileNoSuchFile) }
        var room = rooms[next % rooms.count]
        next += 1
        room.name = RoomNaming.uniqueName(RoomNaming.baseName(room.name), existing: existingNames)
        room.order = existingNames.count
        if next > rooms.count { room.id += "-\(next)" }
        return FinishedRoom(capturedRoomJSON: try room.encodedJSON(), room: room)
    }

    func cancelRoom() { ticker?.cancel() }

    func merge(capturedRooms: [Data], exportTo url: URL) async -> MergeResult {
        guard let src = Bundle.main.url(forResource: "DemoProject", withExtension: nil)?.appending(path: "demo.usdz") else {
            return MergeResult(usdz: nil, usedFallback: true)
        }
        try? FileManager.default.removeItem(at: url)
        do { try FileManager.default.copyItem(at: src, to: url); return MergeResult(usdz: url, usedFallback: false) }
        catch { return MergeResult(usdz: nil, usedFallback: true) }
    }

    func currentWorldMap() async -> Data? { Data("demo-world-map".utf8) }
    func relocalize(with worldMap: Data) { onTracking?(nil) }
    func latestSample() -> CameraSample? { nil }
    func latestImage(maxSide: Int) -> CGImage? { nil }
    func latestPreviewImage() -> CIImage? { nil }
    func lockExposure(_ locked: Bool) {}
}

private extension RoomGeometry {
    func encodedJSON() throws -> Data { try JSONEncoder().encode(self) }
}

@Observable
final class DemoScanModel {
    var progress: Double = 0
    var room: RoomGeometry?
}

/// Stand-in for the camera: the room's walls appear as the "scan" progresses.
struct DemoScanView: View {
    let model: DemoScanModel

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.hsBgBase
                Canvas { ctx, size in
                    // faint grid
                    var grid = Path()
                    stride(from: 0, through: size.width, by: 24).forEach { x in grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: size.height)) }
                    stride(from: 0, through: size.height, by: 24).forEach { y in grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y)) }
                    ctx.stroke(grid, with: .color(.hsLineHairline), lineWidth: 0.5)
                    guard let room = model.room, !room.walls.isEmpty else { return }
                    let pts = room.walls.flatMap { [$0.start, $0.end] }
                    let (lo, hi) = PolygonMath.bounds(pts)
                    let scale = min(size.width * 0.7 / max(hi.x - lo.x, 0.5), size.height * 0.5 / max(hi.y - lo.y, 0.5))
                    let ox = size.width / 2 - (lo.x + hi.x) / 2 * scale, oy = size.height * 0.45 - (lo.y + hi.y) / 2 * scale
                    func p(_ v: Vec2) -> CGPoint { CGPoint(x: ox + v.x * scale, y: oy + v.y * scale) }
                    let shown = Int((Double(room.walls.count) * model.progress).rounded(.up))
                    for w in room.walls.prefix(shown) {
                        var path = Path()
                        path.move(to: p(w.start)); path.addLine(to: p(w.end))
                        ctx.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    }
                    if !room.floor.isEmpty && model.progress > 0.6 {
                        var floor = Path()
                        floor.addLines(room.floor.map(p)); floor.closeSubpath()
                        ctx.fill(floor, with: .color(.hsAccent.opacity(0.12 * (model.progress - 0.6) / 0.4)))
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                Text("Demo scan").font(.caption.weight(.semibold)).hsTertiaryText()
                    .padding(.top, geo.size.height * 0.75)
            }
        }
        .ignoresSafeArea()
        .accessibilityLabel(Text("Demo scan in progress"))
    }
}
