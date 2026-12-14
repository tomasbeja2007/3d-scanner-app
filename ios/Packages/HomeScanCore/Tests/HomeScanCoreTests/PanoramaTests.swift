import Foundation
import Testing
@testable import HomeScanCore

@Suite("Equirect projection")
struct EquirectTests {
    @Test func roundTripWithinHalfAPixel() {
        let W = 4096, H = 2048
        // Includes the ±180° seam and both poles' neighbourhoods.
        let us: [Double] = [0.5, 1, 100.25, 2048, 4095, 4095.5]
        let vs: [Double] = [0.5, 1, 512, 1024, 2047, 2047.5]
        for u in us { for v in vs {
            let d = EquirectProjection.direction(u: u, v: v, width: W, height: H)
            let p = EquirectProjection.pixel(for: d, width: W, height: H)
            var du = abs(p.u - u)
            du = min(du, Double(W) - du) // wrap at the seam
            // At the poles longitude is undefined; only v matters there.
            let nearPole = v < 1 || v > Double(H) - 1
            #expect(abs(p.v - v) < 0.5)
            if !nearPole { #expect(du < 0.5, "u \(u) v \(v) → \(p.u)") }
        } }
    }

    @Test func axesLandWhereCoordinatesSays() {
        let W = 2048, H = 1024
        func px(_ d: Vec3) -> (Double, Double) { let p = EquirectProjection.pixel(for: d, width: W, height: H); return (p.u, p.v) }
        #expect(px(Vec3(0, 0, -1)) == (1024, 512)) // −Z centre
        #expect(px(Vec3(1, 0, 0)) == (1536, 512))  // +X three quarters
        #expect(px(Vec3(0, 1, 0)).1 == 0)          // +Y top
        #expect(abs(px(Vec3(0, 0, 1)).0 - 2048) < 1e-9 || abs(px(Vec3(0, 0, 1)).0) < 1e-9) // +Z at the seam
    }

    @Test func pinholeRayAndProjectAgree() {
        let cam = PinholeCamera(fx: 1442, fy: 1442, cx: 959.5, cy: 719.5, width: 1920, height: 1440,
                                rotation: Quat(axis: Vec3(0.3, 1, 0.1), angle: 1.1))
        for (u, v) in [(0.0, 0.0), (959.5, 719.5), (1919.0, 1439.0), (400.0, 1200.0)] {
            let p = cam.project(cam.ray(u: u, v: v))!
            #expect(abs(p.u - u) < 1e-6 && abs(p.v - v) < 1e-6)
        }
        // −Z forward, +Y up in pixels-up direction
        let c0 = PinholeCamera(fx: 1000, fy: 1000, cx: 500, cy: 500, width: 1000, height: 1000)
        #expect(c0.ray(u: 500, v: 500) == Vec3(0, 0, -1))
        #expect(c0.ray(u: 500, v: 0).y > 0)
    }
}

@Suite("Capture target planner")
struct PlannerTests {
    // Wide camera at 1920×1440, typical ARKit intrinsics.
    @Test(arguments: [("iPhone 13 Pro", 1590.0), ("iPhone 15 Pro", 1442.0), ("iPhone 16 Pro", 1450.0), ("iPhone 17 Pro", 1395.0)])
    func plansRingsWithOverlap(device: String, f: Double) {
        let t = CaptureTargetPlanner.plan(fx: f, fy: f, sensorWidth: 1920, sensorHeight: 1440)
        let eq = t.filter { $0.ring == .equator }, up = t.filter { $0.ring == .up }, down = t.filter { $0.ring == .down }
        #expect(t.filter { $0.ring == .zenith }.count == 1)
        #expect((9...14).contains(eq.count), "\(device): \(eq.count) equator targets")
        #expect((6...10).contains(up.count) && up.count == down.count)
        // ≥ 25 % horizontal overlap between neighbours on the equator (portrait hFOV from the sensor height)
        let hfov = 2 * atan(720 / f)
        let step = 2 * Double.pi / Double(eq.count)
        #expect((hfov - step) / hfov >= 0.25 - 1e-9)
        #expect(up.allSatisfy { abs($0.latitude - 50.0.radians) < 1e-9 })
        #expect((20...34).contains(t.count))
    }

    @Test func autoCaptureNeedsSteadyAim() {
        var gate = AutoCaptureGate()
        let target = Vec3(0, 0, -1)
        let aim = Quat.yaw(2.0.radians).rotate(target)
        do { let r = gate.update(forward: aim, target: target, angularVelocity: 0.05, time: 0); #expect(!r) }
        do { let r = gate.update(forward: aim, target: target, angularVelocity: 0.05, time: 0.2); #expect(!r) }
        do { let r = gate.update(forward: aim, target: target, angularVelocity: 0.05, time: 0.26); #expect(r) }
        // Too fast resets
        do { let r = gate.update(forward: aim, target: target, angularVelocity: 0.3, time: 0.3); #expect(!r) }
        // Too far off
        let off = Quat.yaw(5.0.radians).rotate(target)
        do { let r = gate.update(forward: off, target: target, angularVelocity: 0, time: 0.4); #expect(!r) }
        do { let r = gate.update(forward: off, target: target, angularVelocity: 0, time: 1.0); #expect(!r) }
    }

    @Test func driftGuardHysteresis() {
        var g = DriftGuard()
        do { let r = g.update(position: .zero); #expect(!r) }
        do { let r = g.update(position: Vec3(0.09, 0, 0)); #expect(!r) }
        do { let r = g.update(position: Vec3(0.11, 0, 0)); #expect(r) }
        do { let r = g.update(position: Vec3(0.08, 0, 0)); #expect(r) }
        do { let r = g.update(position: Vec3(0.05, 0, 0)); #expect(!r) }
    }

    @Test func keyframeSelector() {
        var k = KeyframeSelector()
        do { let r = k.consider(position: .zero, rotation: .identity); #expect(r) }
        do { let r = k.consider(position: Vec3(0.1, 0, 0), rotation: .yaw(10.0.radians)); #expect(!r) }
        do { let r = k.consider(position: Vec3(0.3, 0, 0), rotation: .identity); #expect(r) }
        do { let r = k.consider(position: Vec3(0.3, 0, 0), rotation: .yaw(16.0.radians)); #expect(r) }
        var full = KeyframeSelector(alreadyKept: 700)
        let kept = full.consider(position: Vec3(9, 9, 9), rotation: .identity)
        #expect(full.isFull && !kept)
    }
}

@Suite("Stitcher")
struct StitcherTests {
    /// Smooth procedural sphere colour for a world direction.
    static func sphere(_ d: Vec3) -> (Double, Double, Double) {
        (128 + 90 * d.x, 128 + 90 * d.y, 128 + 60 * sin(3 * d.z + d.x))
    }

    static func render(_ cam: PinholeCamera, gain: Double = 1) -> RGBAImage {
        var px = [UInt8](repeating: 255, count: cam.width * cam.height * 4)
        for v in 0..<cam.height { for u in 0..<cam.width {
            let c = sphere(cam.ray(u: Double(u), v: Double(v)))
            let o = (v * cam.width + u) * 4
            px[o] = UInt8(clamp(c.0 * gain, 0, 255).rounded()); px[o + 1] = UInt8(clamp(c.1 * gain, 0, 255).rounded()); px[o + 2] = UInt8(clamp(c.2 * gain, 0, 255).rounded())
        } }
        return RGBAImage(width: cam.width, height: cam.height, pixels: px)
    }

    /// Portrait-held camera (sensor landscape-right) aimed at a target: device rotated so the sensor's long side is vertical.
    static func camera(for t: CaptureTarget, w: Int = 240, h: Int = 180) -> PinholeCamera {
        let f = 1442.0 * Double(w) / 1920
        // Look direction yaw/pitch, then roll −90° about the view axis (portrait).
        let q = Quat.yaw(-t.longitude) * Quat(axis: Vec3(1, 0, 0), angle: t.latitude) * Quat(axis: Vec3(0, 0, 1), angle: .pi / 2)
        return PinholeCamera(fx: f, fy: f, cx: Double(w) / 2 - 0.5, cy: Double(h) / 2 - 0.5, width: w, height: h, rotation: q)
    }

    @Test func cameraAimMatchesTarget() {
        for t in CaptureTargetPlanner.plan(fx: 1442, fy: 1442, sensorWidth: 1920, sensorHeight: 1440) where t.ring != .zenith {
            let fwd = Self.camera(for: t).forward
            #expect(fwd.distance(to: t.direction) < 1e-9)
        }
    }

    @Test func stitchAccuracy() async {
        let targets = CaptureTargetPlanner.plan(fx: 1442, fy: 1442, sensorWidth: 1920, sensorHeight: 1440)
        let frames = targets.map { t in let c = Self.camera(for: t); return StitchFrame(image: Self.render(c), camera: c) }
        let W = 512, H = 256
        let r = await EquirectStitcher.stitch(frames: frames, width: W, height: H, bands: 8)
        var err = 0.0, n = 0.0
        let rowLo = Int((0.5 - r.coverageMaxLat / 180) * Double(H)), rowHi = Int((0.5 - r.coverageMinLat / 180) * Double(H))
        for y in rowLo..<rowHi { for x in 0..<W {
            let d = EquirectProjection.direction(u: Double(x) + 0.5, v: Double(y) + 0.5, width: W, height: H)
            let e = Self.sphere(d)
            let o = (y * W + x) * 4
            err += abs(Double(r.image.pixels[o]) - e.0) + abs(Double(r.image.pixels[o + 1]) - e.1) + abs(Double(r.image.pixels[o + 2]) - e.2)
            n += 3
        } }
        #expect(err / n < 6, "mean abs error \(err / n)")
        #expect(r.coverageMaxLat >= 89)
        #expect(r.coverageMinLat <= -60 && r.coverageMinLat > -90)
        #expect(r.gains.allSatisfy { abs($0 - 1) < 0.05 })
    }

    @Test func gainCompensationEvensExposureAndClamps() {
        let targets = CaptureTargetPlanner.plan(fx: 1442, fy: 1442, sensorWidth: 1920, sensorHeight: 1440).prefix(10)
        let frames = targets.enumerated().map { i, t in
            let c = Self.camera(for: t, w: 160, h: 120)
            return StitchFrame(image: Self.render(c, gain: i == 3 ? 0.8 : 1), camera: c)
        }
        let g = EquirectStitcher.gainCompensation(frames: Array(frames))
        #expect(g[3] > 1.1) // the dark frame is lifted
        #expect(g.allSatisfy { EquirectStitcher.gainRange.contains($0) })
        // An absurdly dark frame is clamped at 1.25
        let dark = frames.enumerated().map { i, f in i == 2 ? StitchFrame(image: Self.render(f.camera, gain: 0.3), camera: f.camera) : f }
        let g2 = EquirectStitcher.gainCompensation(frames: dark)
        #expect(g2[2] == 1.25)
    }
}

@Suite("GPano XMP")
struct XMPTests {
    @Test func injectsAfterAPP0AndReplacesOldXMP() throws {
        // SOI, APP0 JFIF (16 bytes), fake XMP APP1, DQT stub, EOI
        let app0: [UInt8] = [0xFF, 0xE0, 0x00, 0x10] + Array("JFIF".utf8) + [0, 1, 1, 0, 0, 1, 0, 1, 0, 0]
        let oldPayload = Array("http://ns.adobe.com/xap/1.0/".utf8) + [0] + Array("<old/>".utf8)
        let old: [UInt8] = [0xFF, 0xE1, UInt8((oldPayload.count + 2) >> 8), UInt8((oldPayload.count + 2) & 0xFF)] + oldPayload
        let rest: [UInt8] = [0xFF, 0xDB, 0x00, 0x03, 0x00, 0xFF, 0xD9]
        let jpeg = Data([0xFF, 0xD8] + app0 + old + rest)
        let out = try GPanoXMP.inject(into: jpeg, width: 4096, height: 2048)
        let s = String(decoding: out, as: UTF8.self)
        #expect(out.prefix(2) == Data([0xFF, 0xD8]))
        #expect(Array(out[2..<(2 + app0.count)]) == app0)
        #expect(out[2 + app0.count] == 0xFF && out[3 + app0.count] == 0xE1)
        #expect(!s.contains("<old/>"))
        #expect(s.contains("<GPano:ProjectionType>equirectangular</GPano:ProjectionType>"))
        #expect(s.contains("<GPano:FullPanoWidthPixels>4096</GPano:FullPanoWidthPixels>"))
        #expect(s.contains("<GPano:CroppedAreaTopPixels>0</GPano:CroppedAreaTopPixels>"))
        #expect(out.suffix(rest.count) == Data(rest))
    }

    @Test func rejectsNonJPEG() {
        #expect(throws: CoreError.self) { try GPanoXMP.inject(into: Data([0x89, 0x50, 0x4E, 0x47]), width: 1, height: 1) }
    }
}
