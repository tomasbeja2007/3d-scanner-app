import Foundation

// Small Foundation-only math types. The app converts to/from simd at the boundary.
// Codable as compact arrays: Vec2 → [x, y], Vec3 → [x, y, z], Quat → [x, y, z, w], Mat4 → 16 numbers column-major.

public struct Vec2: Hashable, Sendable, Codable, CustomStringConvertible {
    public var x: Double
    public var y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    public static let zero = Vec2(0, 0)

    public static func + (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x + b.x, a.y + b.y) }
    public static func - (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x - b.x, a.y - b.y) }
    public static func * (a: Vec2, s: Double) -> Vec2 { Vec2(a.x * s, a.y * s) }
    public static func / (a: Vec2, s: Double) -> Vec2 { Vec2(a.x / s, a.y / s) }
    public static prefix func - (a: Vec2) -> Vec2 { Vec2(-a.x, -a.y) }
    public func dot(_ b: Vec2) -> Double { x * b.x + y * b.y }
    public func cross(_ b: Vec2) -> Double { x * b.y - y * b.x }
    public var length: Double { (x * x + y * y).squareRoot() }
    public var normalized: Vec2 { let l = length; return l > 1e-12 ? self / l : .zero }
    /// Left-hand perpendicular (rotated +90° in the x/y plane).
    public var perp: Vec2 { Vec2(-y, x) }
    public func distance(to b: Vec2) -> Double { (self - b).length }
    public var description: String { "(\(x), \(y))" }

    public init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        x = try c.decode(Double.self); y = try c.decode(Double.self)
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(x.rounded(toPlaces: 4)); try c.encode(y.rounded(toPlaces: 4))
    }
}

public struct Vec3: Hashable, Sendable, Codable, CustomStringConvertible {
    public var x: Double
    public var y: Double
    public var z: Double
    public init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }
    public static let zero = Vec3(0, 0, 0)
    public static let up = Vec3(0, 1, 0)

    public static func + (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x + b.x, a.y + b.y, a.z + b.z) }
    public static func - (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x - b.x, a.y - b.y, a.z - b.z) }
    public static func * (a: Vec3, s: Double) -> Vec3 { Vec3(a.x * s, a.y * s, a.z * s) }
    public static func / (a: Vec3, s: Double) -> Vec3 { Vec3(a.x / s, a.y / s, a.z / s) }
    public static prefix func - (a: Vec3) -> Vec3 { Vec3(-a.x, -a.y, -a.z) }
    public func dot(_ b: Vec3) -> Double { x * b.x + y * b.y + z * b.z }
    public func cross(_ b: Vec3) -> Vec3 { Vec3(y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x) }
    public var length: Double { (x * x + y * y + z * z).squareRoot() }
    public var normalized: Vec3 { let l = length; return l > 1e-12 ? self / l : .zero }
    /// Plan projection (world x, z).
    public var xz: Vec2 { Vec2(x, z) }
    public var description: String { "(\(x), \(y), \(z))" }

    public init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        x = try c.decode(Double.self); y = try c.decode(Double.self); z = try c.decode(Double.self)
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(x.rounded(toPlaces: 4)); try c.encode(y.rounded(toPlaces: 4)); try c.encode(z.rounded(toPlaces: 4))
    }
}

/// Unit quaternion (x, y, z, w).
public struct Quat: Hashable, Sendable, Codable {
    public var x: Double, y: Double, z: Double, w: Double
    public init(x: Double, y: Double, z: Double, w: Double) { self.x = x; self.y = y; self.z = z; self.w = w }
    public static let identity = Quat(x: 0, y: 0, z: 0, w: 1)

    public init(axis: Vec3, angle: Double) {
        let a = axis.normalized, s = sin(angle / 2)
        self.init(x: a.x * s, y: a.y * s, z: a.z * s, w: cos(angle / 2))
    }
    /// Rotation about +Y (right-handed, counter-clockwise seen from above).
    public static func yaw(_ angle: Double) -> Quat { Quat(axis: .up, angle: angle) }

    public static func * (a: Quat, b: Quat) -> Quat {
        Quat(x: a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
             y: a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
             z: a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
             w: a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z)
    }
    public var conjugate: Quat { Quat(x: -x, y: -y, z: -z, w: w) }
    public var normalized: Quat {
        let l = (x * x + y * y + z * z + w * w).squareRoot()
        return l > 0 ? Quat(x: x / l, y: y / l, z: z / l, w: w / l) : .identity
    }
    public func rotate(_ v: Vec3) -> Vec3 {
        let u = Vec3(x, y, z)
        let t = u.cross(v) * 2
        return v + t * w + u.cross(t)
    }
    /// Angle between two rotations, radians in [0, π].
    public func angle(to b: Quat) -> Double {
        let d = abs(x * b.x + y * b.y + z * b.z + w * b.w)
        return 2 * acos(min(1, d))
    }
    public init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        x = try c.decode(Double.self); y = try c.decode(Double.self); z = try c.decode(Double.self); w = try c.decode(Double.self)
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(x); try c.encode(y); try c.encode(z); try c.encode(w)
    }
}

/// 4×4 matrix, column-major storage (same as simd_float4x4 / ARKit): `m[col * 4 + row]`.
public struct Mat4: Hashable, Sendable, Codable {
    public var m: [Double]
    public init(columnMajor m: [Double]) {
        precondition(m.count == 16, "Mat4 needs 16 values")
        self.m = m
    }
    public static let identity = Mat4(columnMajor: [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1])

    public init(rotation q: Quat, translation t: Vec3) {
        let c0 = q.rotate(Vec3(1, 0, 0)), c1 = q.rotate(Vec3(0, 1, 0)), c2 = q.rotate(Vec3(0, 0, 1))
        self.init(columnMajor: [c0.x, c0.y, c0.z, 0, c1.x, c1.y, c1.z, 0, c2.x, c2.y, c2.z, 0, t.x, t.y, t.z, 1])
    }
    public subscript(row: Int, col: Int) -> Double { m[col * 4 + row] }
    public var translation: Vec3 { Vec3(m[12], m[13], m[14]) }
    /// Applies the rotation/scale part only.
    public func transformDirection(_ v: Vec3) -> Vec3 {
        Vec3(m[0] * v.x + m[4] * v.y + m[8] * v.z, m[1] * v.x + m[5] * v.y + m[9] * v.z, m[2] * v.x + m[6] * v.y + m[10] * v.z)
    }
    public func transformPoint(_ v: Vec3) -> Vec3 { transformDirection(v) + translation }
    /// Rows as nested arrays (Nerfstudio's `transform_matrix`).
    public var rows: [[Double]] { (0..<4).map { r in (0..<4).map { c in self[r, c] } } }

    /// Rotation part as a quaternion (assumes orthonormal rotation).
    public var rotation: Quat {
        let m00 = self[0, 0], m11 = self[1, 1], m22 = self[2, 2]
        let tr = m00 + m11 + m22
        if tr > 0 {
            let s = (tr + 1).squareRoot() * 2
            return Quat(x: (self[2, 1] - self[1, 2]) / s, y: (self[0, 2] - self[2, 0]) / s, z: (self[1, 0] - self[0, 1]) / s, w: 0.25 * s).normalized
        } else if m00 > m11 && m00 > m22 {
            let s = (1 + m00 - m11 - m22).squareRoot() * 2
            return Quat(x: 0.25 * s, y: (self[0, 1] + self[1, 0]) / s, z: (self[0, 2] + self[2, 0]) / s, w: (self[2, 1] - self[1, 2]) / s).normalized
        } else if m11 > m22 {
            let s = (1 + m11 - m00 - m22).squareRoot() * 2
            return Quat(x: (self[0, 1] + self[1, 0]) / s, y: 0.25 * s, z: (self[1, 2] + self[2, 1]) / s, w: (self[0, 2] - self[2, 0]) / s).normalized
        } else {
            let s = (1 + m22 - m00 - m11).squareRoot() * 2
            return Quat(x: (self[0, 2] + self[2, 0]) / s, y: (self[1, 2] + self[2, 1]) / s, z: 0.25 * s, w: (self[1, 0] - self[0, 1]) / s).normalized
        }
    }

    public init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        var v: [Double] = []
        while !c.isAtEnd { v.append(try c.decode(Double.self)) }
        guard v.count == 16 else { throw DecodingError.dataCorruptedError(in: c, debugDescription: "Mat4 needs 16 numbers") }
        m = v
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        for v in m { try c.encode(v) }
    }
}

/// sRGB colour with components in 0…1 (exporters only; UI uses DesignTokens).
public struct RGBColor: Hashable, Sendable {
    public var r: Double, g: Double, b: Double
    public var hex: String
    public init(r: Double, g: Double, b: Double, hex: String) { self.r = r; self.g = g; self.b = b; self.hex = hex }
    /// Linear-light components (glTF baseColorFactor is linear).
    public var linear: (Double, Double, Double) {
        func l(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return (l(r), l(g), l(b))
    }
}

extension Double {
    public func rounded(toPlaces p: Int) -> Double {
        let f = pow(10.0, Double(p))
        return (self * f).rounded() / f
    }
    public var degrees: Double { self * 180 / .pi }
    public var radians: Double { self * .pi / 180 }
}

public func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }
public func smoothstep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
    let t = clamp((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)
}
