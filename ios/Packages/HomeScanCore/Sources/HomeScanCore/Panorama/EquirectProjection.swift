import Foundation

/// Equirectangular mapping (COORDINATES.md):
/// λ = atan2(d.x, −d.z), φ = asin(d.y), u = (λ/2π + 0.5)·W, v = (0.5 − φ/π)·H.
public enum EquirectProjection {
    /// Continuous pixel coordinates (u right, v down) for a unit world direction.
    public static func pixel(for d: Vec3, width: Int, height: Int) -> (u: Double, v: Double) {
        let n = d.normalized
        let lam = atan2(n.x, -n.z)
        let phi = asin(clamp(n.y, -1, 1))
        return ((lam / (2 * .pi) + 0.5) * Double(width), (0.5 - phi / .pi) * Double(height))
    }

    /// Unit world direction for continuous pixel coordinates.
    public static func direction(u: Double, v: Double, width: Int, height: Int) -> Vec3 {
        let lam = (u / Double(width) - 0.5) * 2 * .pi
        let phi = (0.5 - v / Double(height)) * .pi
        return Vec3(cos(phi) * sin(lam), sin(phi), -cos(phi) * cos(lam))
    }

    public static func direction(longitude lam: Double, latitude phi: Double) -> Vec3 {
        Vec3(cos(phi) * sin(lam), sin(phi), -cos(phi) * cos(lam))
    }

    public static func longitudeLatitude(_ d: Vec3) -> (lon: Double, lat: Double) {
        let n = d.normalized
        return (atan2(n.x, -n.z), asin(clamp(n.y, -1, 1)))
    }
}

/// Pinhole camera with ARKit conventions: +X right, +Y up, −Z forward; pixels (u right, v down).
public struct PinholeCamera: Sendable, Hashable {
    public var fx: Double, fy: Double, cx: Double, cy: Double
    public var width: Int, height: Int
    /// World-from-camera rotation.
    public var rotation: Quat

    public init(fx: Double, fy: Double, cx: Double, cy: Double, width: Int, height: Int, rotation: Quat = .identity) {
        self.fx = fx; self.fy = fy; self.cx = cx; self.cy = cy; self.width = width; self.height = height; self.rotation = rotation
    }

    /// Intrinsics rescaled to another image size (e.g. 1920×1440 → 1440×1080).
    public func scaled(toWidth w: Int, height h: Int) -> PinholeCamera {
        let sx = Double(w) / Double(width), sy = Double(h) / Double(height)
        return PinholeCamera(fx: fx * sx, fy: fy * sy, cx: cx * sx, cy: cy * sy, width: w, height: h, rotation: rotation)
    }

    public var forward: Vec3 { rotation.rotate(Vec3(0, 0, -1)) }
    public var up: Vec3 { rotation.rotate(Vec3(0, 1, 0)) }

    /// World ray through a pixel: `normalize(((u−cx)/fx, −(v−cy)/fy, −1))` rotated to world.
    public func ray(u: Double, v: Double) -> Vec3 {
        rotation.rotate(Vec3((u - cx) / fx, -(v - cy) / fy, -1).normalized)
    }

    /// Projects a world direction; nil when behind the camera.
    public func project(_ d: Vec3) -> (u: Double, v: Double)? {
        let c = rotation.conjugate.rotate(d)
        guard c.z < -1e-9 else { return nil }
        return (cx + fx * (c.x / -c.z), cy - fy * (c.y / -c.z))
    }

    /// Half of the diagonal field of view, radians.
    public var halfDiagonalFOV: Double {
        let dx = max(cx, Double(width) - cx) / fx, dy = max(cy, Double(height) - cy) / fy
        return atan((dx * dx + dy * dy).squareRoot())
    }
    public var horizontalFOV: Double { 2 * atan(Double(width) / 2 / fx) }
    public var verticalFOV: Double { 2 * atan(Double(height) / 2 / fy) }
}
