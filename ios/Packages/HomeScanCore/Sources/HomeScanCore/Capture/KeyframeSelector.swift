import Foundation

/// Decides which polled AR frames become keyframes for the 3D capture data (Nerfstudio).
/// Keep a frame if the camera moved > 25 cm or rotated > 15° since the last kept one. Cap 700 per project.
public struct KeyframeSelector: Sendable {
    public var minTranslation = 0.25
    public var minRotation = 15.0.radians
    public var cap = 700
    public private(set) var keptCount: Int
    private var last: (position: Vec3, rotation: Quat)?

    public init(alreadyKept: Int = 0) { keptCount = alreadyKept }

    public var isFull: Bool { keptCount >= cap }

    /// Returns true if this pose should be kept (and records it).
    public mutating func consider(position: Vec3, rotation: Quat) -> Bool {
        guard !isFull else { return false }
        if let l = last {
            let moved = position.distance(to: l.position) > minTranslation
            let turned = rotation.angle(to: l.rotation) > minRotation
            guard moved || turned else { return false }
        }
        last = (position, rotation)
        keptCount += 1
        return true
    }

    public mutating func consider(cameraToWorld m: Mat4) -> Bool {
        consider(position: m.translation, rotation: m.rotation)
    }
}
