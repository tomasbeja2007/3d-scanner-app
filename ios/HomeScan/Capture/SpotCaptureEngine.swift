import SwiftUI
import CoreImage
import ImageIO
import HomeScanCore

/// 360° spot capture on the shared ARSession: target dots, auto-capture when steady on a target,
/// drift guard, exposure lock, stitch (Core), face blur, JPEG + GPano XMP.
@Observable
final class SpotCaptureEngine {
    enum Phase: Equatable { case aiming, paused, stitching(Double), review, failed(String) }

    private(set) var phase: Phase = .aiming
    private(set) var targets: [CaptureTarget] = []
    private(set) var captured: Set<Int> = []
    private(set) var alignedTarget: Int?
    private(set) var forward = Vec3(0, 0, -1)
    private(set) var position = Vec3.zero
    /// World directions of the portrait screen's right and up axes (camera +Y and −X; sensor is landscape-right).
    private(set) var screenRight = Vec3(1, 0, 0)
    private(set) var screenUp = Vec3(0, 1, 0)
    /// Focal length in sensor pixels and the sensor's short side, for placing target dots on the preview.
    private(set) var focalPixels = 1450.0
    private(set) var sensorShortSide = 1440.0
    private(set) var sensorLongSide = 1920.0
    /// Bumps on each capture (haptic trigger).
    private(set) var captureTick = 0
    private(set) var driftTick = 0
    private(set) var resultImage: CGImage?
    private(set) var facesBlurred = 0
    private(set) var coverage: (min: Double, max: Double) = (-90, 90)

    @ObservationIgnored private var frames: [StitchFrame] = []
    @ObservationIgnored private var gate = AutoCaptureGate()
    @ObservationIgnored private var drift = DriftGuard()
    @ObservationIgnored private var lastForward: (Vec3, Double)?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private let backend: any RoomCaptureBackend
    @ObservationIgnored private var startTime = Date.now
    let isDemo: Bool
    static let frameMaxSide = 960

    init(backend: any RoomCaptureBackend) {
        self.backend = backend
        self.isDemo = AppEnvironment.usesMockHardware
    }

    var progress: Double { targets.isEmpty ? 0 : Double(captured.count) / Double(targets.count) }
    var progressLabel: String { "\(captured.count.formatted()) / \(targets.count.formatted())" }
    /// The equator ring alone gives a usable panorama; finishing early is allowed after it.
    var canFinishEarly: Bool { targets.filter { $0.ring == .equator }.allSatisfy { captured.contains($0.id) } }
    var nextTarget: CaptureTarget? {
        targets.filter { !captured.contains($0.id) }.min { angle($0.direction, forward) < angle($1.direction, forward) }
    }

    func start() {
        captured = []
        frames = []
        phase = .aiming
        startTime = .now
        if isDemo {
            targets = CaptureTargetPlanner.plan(fx: 1450, fy: 1450, sensorWidth: 1920, sensorHeight: 1440)
            timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.demoTick() } }
            return
        }
        guard let s = backend.latestSample() else { phase = .failed(String(localized: "The camera is not ready. Go back and try again.")); return }
        let startLon = EquirectProjection.longitudeLatitude(s.cameraToWorld.transformDirection(Vec3(0, 0, -1))).lon
        targets = CaptureTargetPlanner.plan(fx: s.fx, fy: s.fy, sensorWidth: s.imageWidth, sensorHeight: s.imageHeight, startLongitude: startLon)
        drift = DriftGuard()
        _ = drift.update(position: s.cameraToWorld.translation)
        backend.lockExposure(true)
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
    }

    func cancel() {
        timer?.invalidate(); timer = nil
        backend.lockExposure(false)
        frames = []
    }

    private func angle(_ a: Vec3, _ b: Vec3) -> Double { acos(max(-1, min(1, a.normalized.dot(b.normalized)))) }

    private func tick() {
        guard let s = backend.latestSample() else { return }
        let fwd = s.cameraToWorld.transformDirection(Vec3(0, 0, -1)).normalized
        forward = fwd
        position = s.cameraToWorld.translation
        screenRight = s.cameraToWorld.transformDirection(Vec3(0, 1, 0)).normalized
        screenUp = s.cameraToWorld.transformDirection(Vec3(-1, 0, 0)).normalized
        focalPixels = s.fy
        sensorShortSide = Double(min(s.imageWidth, s.imageHeight))
        sensorLongSide = Double(max(s.imageWidth, s.imageHeight))
        let wasPaused = drift.isPaused
        let paused = drift.update(position: position)
        if paused != wasPaused { phase = paused ? .paused : .aiming; if paused { driftTick += 1 } }
        guard !paused, s.isTrackingNormal, case .aiming = phase else { gate.reset(); return }
        var velocity = 0.0
        if let last = lastForward, s.timestamp > last.1 { velocity = angle(last.0, fwd) / (s.timestamp - last.1) }
        lastForward = (fwd, s.timestamp)
        guard let target = nextTarget else { return }
        alignedTarget = angle(target.direction, fwd) < 8 * .pi / 180 ? target.id : nil
        if gate.update(forward: fwd, target: target.direction, angularVelocity: velocity, time: s.timestamp) {
            grab(target: target, sample: s)
        }
    }

    private func grab(target: CaptureTarget, sample s: CameraSample) {
        guard let image = backend.latestImage(maxSide: Self.frameMaxSide), let rgba = JPEG.rgba(from: image) else { return }
        let k = Double(image.width) / Double(max(s.imageWidth, 1))
        let cam = PinholeCamera(fx: s.fx * k, fy: s.fy * k, cx: s.cx * k, cy: s.cy * k, width: image.width, height: image.height,
                                rotation: s.cameraToWorld.rotation)
        frames.append(StitchFrame(image: rgba, camera: cam))
        captured.insert(target.id)
        captureTick += 1
        gate.reset()
        if captured.count == targets.count { Task { await finish() } }
    }

    private func demoTick() {
        guard case .aiming = phase, let t = nextTarget else { return }
        forward = t.direction
        let right = t.direction.cross(Vec3(0, 1, 0))
        screenRight = right.length > 1e-6 ? right.normalized : Vec3(1, 0, 0)
        screenUp = screenRight.cross(t.direction).normalized
        alignedTarget = t.id
        captured.insert(t.id)
        captureTick += 1
        if captured.count == targets.count { Task { await finish() } }
    }

    /// Stitches what was captured (all targets, or the equator ring and up).
    func finish() async {
        timer?.invalidate(); timer = nil
        backend.lockExposure(false)
        phase = .stitching(0)
        if isDemo {
            for i in 1...10 { try? await Task.sleep(for: .milliseconds(120)); phase = .stitching(Double(i) / 10) }
            if let url = Bundle.main.url(forResource: "DemoProject", withExtension: nil)?.appending(path: "panos/spot-sala.jpg"),
               let src = CGImageSourceCreateWithURL(url as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil) {
                resultImage = img
                coverage = (-90, 90)
                phase = .review
            } else { phase = .failed(String(localized: "The demo panorama is missing.")) }
            return
        }
        let input = frames
        frames = []
        let progress = StitchProgress()
        let watcher = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                self?.phase = .stitching(progress.value)
            }
        }
        let result = await Self.stitch(input, progress: progress)
        watcher.cancel()
        guard let cg = JPEG.cgImage(from: result.image) else { phase = .failed(String(localized: "The panorama could not be made. Try again in better light.")); return }
        let blurred = await FaceBlur.blurFaces(in: cg)
        resultImage = blurred.image
        facesBlurred = blurred.faces
        coverage = (result.coverageMinLat, result.coverageMaxLat)
        phase = .review
    }

    @concurrent nonisolated private static func stitch(_ frames: [StitchFrame], progress: StitchProgress) async -> StitchResult {
        await EquirectStitcher.stitch(frames: frames, width: 4096, height: 2048, progress: { p in progress.value = p })
    }

    /// JPEG (q0.85) with GPano XMP for the project folder.
    func encodedResult() -> Data? {
        guard let img = resultImage, let jpeg = JPEG.encode(img, quality: 0.85) else { return nil }
        return (try? GPanoXMP.inject(into: jpeg, width: img.width, height: img.height)) ?? jpeg
    }

    func redo() {
        resultImage = nil
        start()
    }
}

/// Lock-free enough for a progress bar: written by the stitcher, read by the UI poller.
final class StitchProgress: @unchecked Sendable {
    nonisolated(unsafe) var value: Double = 0
    nonisolated init() {}
}
