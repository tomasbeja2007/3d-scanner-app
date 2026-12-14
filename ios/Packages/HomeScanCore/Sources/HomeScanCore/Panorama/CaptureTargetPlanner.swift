import Foundation

public struct CaptureTarget: Sendable, Hashable, Identifiable {
    public enum Ring: String, Sendable, Hashable { case equator, up, down, zenith }
    public var id: Int
    public var ring: Ring
    /// Longitude (yaw) and latitude (pitch), radians, in the equirect convention.
    public var longitude: Double
    public var latitude: Double
    public var direction: Vec3 { EquirectProjection.direction(longitude: longitude, latitude: latitude) }
}

/// Plans the 360° capture targets from live intrinsics.
/// Rings at 0° and ±50°, a zenith target; the nadir is skipped and filled in the stitch.
/// The phone is held in **portrait**, so the sensor's short side is horizontal.
public enum CaptureTargetPlanner {
    public static let ringLatitude = 50.0.radians

    /// - Parameters:
    ///   - sensorWidth/sensorHeight: landscape sensor image size the intrinsics refer to.
    ///   - overlap: minimum horizontal overlap between neighbours (≥ 0.25).
    public static func plan(fx: Double, fy: Double, sensorWidth: Int, sensorHeight: Int, overlap: Double = 0.25,
                            startLongitude: Double = 0) -> [CaptureTarget] {
        // Portrait: horizontal FOV comes from the sensor height (short side).
        let hfov = 2 * atan(Double(sensorHeight) / 2 / fy)
        let step = hfov * (1 - max(overlap, 0.25))
        func count(atLatitude lat: Double) -> Int { max(3, Int(ceil(2 * .pi * cos(lat) / step))) }
        var out: [CaptureTarget] = []
        func ring(_ r: CaptureTarget.Ring, _ lat: Double) {
            let n = count(atLatitude: lat)
            // Offset alternate rings by half a step so seams don't line up.
            let phase = r == .equator ? 0 : .pi / Double(n)
            for i in 0..<n {
                var lon = startLongitude + phase + Double(i) * 2 * .pi / Double(n)
                lon = atan2(sin(lon), cos(lon))
                out.append(CaptureTarget(id: out.count, ring: r, longitude: lon, latitude: lat))
            }
        }
        ring(.equator, 0)
        ring(.up, ringLatitude)
        ring(.down, -ringLatitude)
        out.append(CaptureTarget(id: out.count, ring: .zenith, longitude: startLongitude, latitude: .pi / 2))
        return out
    }
}

/// Auto-capture: forward axis within 3° of the target and angular velocity under 0.15 rad/s for 250 ms.
public struct AutoCaptureGate: Sendable {
    public var maxAngle = 3.0.radians
    public var maxAngularVelocity = 0.15
    public var holdSeconds = 0.25
    private var steadySince: Double?

    public init() {}

    /// Feed every frame. Returns true once when the capture should fire.
    public mutating func update(forward: Vec3, target: Vec3, angularVelocity: Double, time: Double) -> Bool {
        let angle = acos(clamp(forward.normalized.dot(target.normalized), -1, 1))
        guard angle <= maxAngle, angularVelocity < maxAngularVelocity else { steadySince = nil; return false }
        if let s = steadySince {
            if time - s >= holdSeconds { steadySince = nil; return true }
        } else {
            steadySince = time
        }
        return false
    }

    public mutating func reset() { steadySince = nil }
}

/// Drift guard: pause when the camera moves more than 10 cm from the first frame; resume within 6 cm.
public struct DriftGuard: Sendable {
    public var origin: Vec3?
    public var pauseDistance = 0.10
    public var resumeDistance = 0.06
    public private(set) var isPaused = false

    public init() {}

    /// Returns the paused state after this sample.
    public mutating func update(position: Vec3) -> Bool {
        guard let o = origin else { origin = position; return false }
        let d = position.distance(to: o)
        if isPaused { if d <= resumeDistance { isPaused = false } } else if d > pauseDistance { isPaused = true }
        return isPaused
    }
}

extension Vec3 {
    public func distance(to b: Vec3) -> Double { (self - b).length }
}

/// Which latitudes a set of captured frames covers (for pitch clamping in the viewer).
public enum CoverageAnalyzer {
    /// Returns (minLat, maxLat) in degrees covered by frames with the given vertical half-FOV (portrait: sensor width).
    public static func latitudeRange(capturedLatitudes: [Double], verticalHalfFOV: Double) -> (min: Double, max: Double) {
        guard let lo = capturedLatitudes.min(), let hi = capturedLatitudes.max() else { return (0, 0) }
        return (max(-90, (lo - verticalHalfFOV).degrees), min(90, (hi + verticalHalfFOV).degrees))
    }

    /// Fraction of the sphere (area-weighted) covered by at least one camera.
    public static func coveredFraction(cameras: [PinholeCamera], samples: Int = 64) -> Double {
        var covered = 0.0, total = 0.0
        for j in 0..<samples {
            let v = (Double(j) + 0.5) / Double(samples)
            let lat = (0.5 - v) * .pi
            let w = cos(lat)
            for i in 0..<(samples * 2) {
                let lon = ((Double(i) + 0.5) / Double(samples * 2) - 0.5) * 2 * .pi
                let d = EquirectProjection.direction(longitude: lon, latitude: lat)
                total += w
                if cameras.contains(where: { c in
                    guard let p = c.project(d) else { return false }
                    return p.u >= 0 && p.v >= 0 && p.u < Double(c.width) && p.v < Double(c.height)
                }) { covered += w }
            }
        }
        return total > 0 ? covered / total : 0
    }
}
