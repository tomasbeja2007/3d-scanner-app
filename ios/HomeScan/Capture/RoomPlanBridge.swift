// All RoomPlan / ARKit calls whose behaviour is uncertain live in this file, behind `RoomCaptureBackend`.
// Each one has an entry in KNOWN_RISKS.md. The Demo backend implements the same protocol for the
// Simulator and `-HomeScanMockHardware`.
import UIKit
import ARKit
import os
import RoomPlan
import AVFoundation
import HomeScanCore

@MainActor
protocol RoomCaptureBackend: AnyObject {
    /// The single capture view for the whole house (RoomCaptureView on device).
    var captureView: UIView { get }
    var arSession: ARSession? { get }
    var onInstruction: ((ScanInstruction) -> Void)? { get set }
    var onStats: ((LiveRoomStats) -> Void)? { get set }
    var onTracking: ((TrackingProblem?) -> Void)? { get set }
    var onFailure: ((String) -> Void)? { get set }

    func startRoom()
    /// Ends the room with `stop(pauseARSession: false)` and builds it.
    func finishRoom(existingNames: [String], floorHint: [(floorY: Double, floorIndex: Int)]) async throws -> FinishedRoom
    func cancelRoom()
    /// Merges all rooms of one ARKit section; falls back to the raw union on failure.
    func merge(capturedRooms: [Data], exportTo url: URL) async -> MergeResult
    func currentWorldMap() async -> Data?
    func relocalize(with worldMap: Data)
    func latestSample() -> CameraSample?
    /// Camera image of the latest frame, scaled so its long side is `maxSide` (never retains the frame).
    func latestImage(maxSide: Int) -> CGImage?
    /// Camera image for the live preview (holds only the pixel buffer, briefly).
    func latestPreviewImage() -> CIImage?
    func lockExposure(_ locked: Bool)
}

/// Unchecked box for SDK values that are not marked Sendable but are immutable value snapshots.
nonisolated struct UncheckedBox<T>: @unchecked Sendable { let value: T }

// MARK: - Live (RoomPlan)

final class LiveRoomBackend: NSObject, RoomCaptureBackend {
    let session = ARSession()
    var arSession: ARSession? { session }
    var onInstruction: ((ScanInstruction) -> Void)?
    var onStats: ((LiveRoomStats) -> Void)?
    var onTracking: ((TrackingProblem?) -> Void)?
    var onFailure: ((String) -> Void)?

    private let proxy = RoomPlanDelegateProxy()
    private var pendingEnd: CheckedContinuation<UncheckedBox<CapturedRoomData>, any Error>?
    private let ciContext = CIContext(options: [.cacheIntermediates: false])
    private var trackingTimer: Timer?

    /// One RoomCaptureView for the whole house, created once on the shared ARSession.
    private(set) lazy var roomView: RoomCaptureView = {
        let v = RoomCaptureView(frame: .zero, arSession: session)
        v.delegate = proxy
        v.captureSession.delegate = proxy
        v.isModelEnabled = true
        return v
    }()
    var captureView: UIView { roomView }

    override init() {
        super.init()
        proxy.owner = self
    }

    func startRoom() {
        roomView.captureSession.run(configuration: RoomCaptureSession.Configuration())
        startTrackingWatch()
    }

    func finishRoom(existingNames: [String], floorHint: [(floorY: Double, floorIndex: Int)]) async throws -> FinishedRoom {
        let data: UncheckedBox<CapturedRoomData> = try await withCheckedThrowingContinuation { cont in
            pendingEnd = cont
            roomView.captureSession.stop(pauseARSession: false)
        }
        stopTrackingWatch()
        let built = try await Self.build(data)
        let json = try JSONEncoder().encode(built.value)
        let room = RoomPlanConverter.convert(built.value, existingNames: existingNames, floorHint: floorHint)
        return FinishedRoom(capturedRoomJSON: json, room: room)
    }

    @concurrent nonisolated private static func build(_ data: UncheckedBox<CapturedRoomData>) async throws -> UncheckedBox<CapturedRoom> {
        let builder = RoomBuilder(options: [.beautifyObjects])
        return UncheckedBox(value: try await builder.capturedRoom(from: data.value))
    }

    func cancelRoom() {
        roomView.captureSession.stop(pauseARSession: false)
        stopTrackingWatch()
    }

    func merge(capturedRooms: [Data], exportTo url: URL) async -> MergeResult {
        let decoder = JSONDecoder()
        let rooms = capturedRooms.compactMap { try? decoder.decode(CapturedRoom.self, from: $0) }
        guard !rooms.isEmpty else { return MergeResult(usdz: nil, usedFallback: true) }
        do {
            try await Self.mergeAndExport(UncheckedBox(value: rooms), to: url)
            return MergeResult(usdz: url, usedFallback: false)
        } catch {
            AppEnvironment.log.error("StructureBuilder failed: \(error.localizedDescription, privacy: .public)")
            // Raw union: Core geometry stays per room; USDZ comes from ModelIO in USDZExporter.
            return MergeResult(usdz: nil, usedFallback: true)
        }
    }

    @concurrent nonisolated private static func mergeAndExport(_ rooms: UncheckedBox<[CapturedRoom]>, to url: URL) async throws {
        let builder = StructureBuilder(options: [.beautifyObjects])
        let structure = try await builder.capturedStructure(from: rooms.value)
        try? FileManager.default.removeItem(at: url)
        try structure.export(to: url, exportOptions: .parametric)
    }

    func currentWorldMap() async -> Data? {
        await withCheckedContinuation { cont in
            session.getCurrentWorldMap { @Sendable map, _ in
                let data = map.flatMap { try? NSKeyedArchiver.archivedData(withRootObject: $0, requiringSecureCoding: true) }
                cont.resume(returning: data)
            }
        }
    }

    /// Restarts tracking with the saved world map; RoomPlan resumes on the same coordinates once relocalised.
    func relocalize(with worldMap: Data) {
        guard let map = try? NSKeyedUnarchiver.unarchivedObject(ofClass: ARWorldMap.self, from: worldMap) else { return }
        let config = ARWorldTrackingConfiguration()
        config.initialWorldMap = map
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) { config.sceneReconstruction = .mesh }
        session.run(config, options: [.resetTracking, .removeExistingAnchors])
        startTrackingWatch()
    }

    func latestSample() -> CameraSample? {
        guard let frame = session.currentFrame else { return nil }
        let cam = frame.camera
        let k = cam.intrinsics
        let res = cam.imageResolution
        var normal = false
        if case .normal = cam.trackingState { normal = true }
        return CameraSample(cameraToWorld: Mat4(cam.transform), fx: Double(k.columns.0.x), fy: Double(k.columns.1.y),
                            cx: Double(k.columns.2.x), cy: Double(k.columns.2.y), imageWidth: Int(res.width), imageHeight: Int(res.height),
                            timestamp: frame.timestamp, isTrackingNormal: normal)
    }

    func latestImage(maxSide: Int) -> CGImage? {
        guard let buffer = session.currentFrame?.capturedImage else { return nil }
        let image = CIImage(cvPixelBuffer: buffer)
        let scale = CGFloat(maxSide) / max(image.extent.width, image.extent.height)
        let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return ciContext.createCGImage(scaled, from: scaled.extent.integral)
    }

    func latestPreviewImage() -> CIImage? {
        guard let buffer = session.currentFrame?.capturedImage else { return nil }
        return CIImage(cvPixelBuffer: buffer).oriented(.right)
    }

    /// Locks exposure and white balance on ARKit's capture device for even panoramas.
    func lockExposure(_ locked: Bool) {
        guard let device = ARWorldTrackingConfiguration.configurableCaptureDeviceForPrimaryCamera else { return }
        do {
            try device.lockForConfiguration()
            if locked {
                if device.isExposureModeSupported(.locked) { device.exposureMode = .locked }
                if device.isWhiteBalanceModeSupported(.locked) { device.whiteBalanceMode = .locked }
            } else {
                if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
                if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { device.whiteBalanceMode = .continuousAutoWhiteBalance }
            }
            device.unlockForConfiguration()
        } catch {
            AppEnvironment.log.error("Exposure lock failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    // Called by the proxy on the main actor.
    fileprivate func didEnd(_ data: UncheckedBox<CapturedRoomData>?, error: (any Error)?) {
        guard let cont = pendingEnd else { return }
        pendingEnd = nil
        if let data { cont.resume(returning: data) } else { cont.resume(throwing: error ?? CocoaError(.featureUnsupported)) }
    }

    fileprivate func didUpdate(_ room: UncheckedBox<CapturedRoom>) {
        let r = room.value
        let area = RoomPlanConverter.floorPolygon(r).map { PolygonMath.area($0) }
        onStats?(LiveRoomStats(walls: r.walls.count, openings: r.doors.count + r.windows.count + r.openings.count, objects: r.objects.count, area: area))
    }

    fileprivate func didProvide(_ instruction: ScanInstruction) { onInstruction?(instruction) }

    // Tracking state is polled (2 Hz) rather than taking over the ARSession delegate that RoomPlan uses.
    private func startTrackingWatch() {
        trackingTimer?.invalidate()
        trackingTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollTracking() }
        }
    }
    private func stopTrackingWatch() { trackingTimer?.invalidate(); trackingTimer = nil }

    private func pollTracking() {
        guard let cam = session.currentFrame?.camera else { onTracking?(.interrupted); return }
        switch cam.trackingState {
        case .normal: onTracking?(nil)
        case .notAvailable: onTracking?(.interrupted)
        case .limited(let reason):
            switch reason {
            case .initializing: onTracking?(.initializing)
            case .excessiveMotion: onTracking?(.excessiveMotion)
            case .insufficientFeatures: onTracking?(.insufficientFeatures)
            case .relocalizing: onTracking?(.relocalizing)
            @unknown default: onTracking?(.initializing)
            }
        }
    }
}

/// RoomPlan delegates are not main-actor isolated; this proxy hops to the main actor and never keeps SDK objects.
private final class RoomPlanDelegateProxy: NSObject, RoomCaptureViewDelegate, RoomCaptureSessionDelegate, @unchecked Sendable {
    nonisolated(unsafe) weak var owner: LiveRoomBackend?

    nonisolated override init() { super.init() }
    nonisolated required init?(coder: NSCoder) { super.init() }
    nonisolated func encode(with coder: NSCoder) {}

    // RoomCaptureViewDelegate: we build rooms ourselves, so the view never presents its own result.
    nonisolated func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: (any Error)?) -> Bool { false }
    nonisolated func captureView(didPresent processedResult: CapturedRoom, error: (any Error)?) {}

    // RoomCaptureSessionDelegate
    nonisolated func captureSession(_ session: RoomCaptureSession, didEndWith data: CapturedRoomData, error: (any Error)?) {
        let box = UncheckedBox(value: data)
        let message = error.map { UncheckedBox(value: $0) }
        Task { @MainActor [weak self] in self?.owner?.didEnd(box, error: message?.value) }
    }

    nonisolated func captureSession(_ session: RoomCaptureSession, didUpdate room: CapturedRoom) {
        let box = UncheckedBox(value: room)
        Task { @MainActor [weak self] in self?.owner?.didUpdate(box) }
    }

    nonisolated func captureSession(_ session: RoomCaptureSession, didProvide instruction: RoomCaptureSession.Instruction) {
        let mapped: ScanInstruction = switch instruction {
        case .moveCloseToWall: .moveCloseToWall
        case .moveAwayFromWall: .moveAwayFromWall
        case .slowDown: .slowDown
        case .turnOnLight: .turnOnLight
        case .lowTexture: .lowTexture
        case .normal: .normal
        @unknown default: .normal
        }
        Task { @MainActor [weak self] in self?.owner?.didProvide(mapped) }
    }
}

// MARK: - simd → Core

extension Mat4 {
    init(_ t: simd_float4x4) {
        let c = [t.columns.0, t.columns.1, t.columns.2, t.columns.3]
        self.init(columnMajor: c.flatMap { [Double($0.x), Double($0.y), Double($0.z), Double($0.w)] })
    }
}

extension simd_float4x4 {
    var translation: SIMD3<Float> { SIMD3(columns.3.x, columns.3.y, columns.3.z) }
}

// MARK: - RoomPlan reading (uncertain: polygonCorners frame, sections, parentIdentifier)

extension RoomPlanConverter {
    /// Floor outline in world (x, z), from the floor surface's polygon corners (iOS 17).
    static func floorPolygon(_ room: CapturedRoom) -> [Vec2]? {
        guard let floor = room.floors.first, floor.polygonCorners.count >= 3 else { return nil }
        let pts = floor.polygonCorners.map { c -> Vec2 in
            let w = floor.transform * SIMD4<Float>(c.x, c.y, c.z, 1)
            return Vec2(Double(w.x), Double(w.z))
        }
        return PolygonMath.area(pts) > 0.5 ? pts : nil
    }

    static func floorY(_ room: CapturedRoom) -> Double? {
        if let f = room.floors.first { return Double(f.transform.translation.y) }
        let bases = room.walls.map { Double($0.transform.translation.y - $0.dimensions.y / 2) }
        return bases.isEmpty ? nil : bases.reduce(0, +) / Double(bases.count)
    }

    /// RoomPlan's own room label (iOS 17 sections), as a Core kind.
    static func sectionKind(_ room: CapturedRoom) -> RoomKind? {
        guard let label = room.sections.first?.label else { return nil }
        switch label {
        case .livingRoom: return .livingRoom
        case .bedroom: return .bedroom
        case .bathroom: return .bathroom
        case .kitchen: return .kitchen
        case .diningRoom: return .diningRoom
        default: return nil
        }
    }

    static func parentWallID(_ surface: CapturedRoom.Surface) -> UUID? { surface.parentIdentifier }
}
