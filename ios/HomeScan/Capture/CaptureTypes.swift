import Foundation
import HomeScanCore

/// Coaching shown over the camera while a room is scanned (one at a time, ≥ 1.5 s each).
enum ScanInstruction: String, Sendable, Equatable {
    case moveCloseToWall, moveAwayFromWall, slowDown, turnOnLight, lowTexture, normal

    var text: LocalizedStringResource {
        switch self {
        case .moveCloseToWall: "Move closer to the wall"
        case .moveAwayFromWall: "Step back from the wall"
        case .slowDown: "Slow down a little"
        case .turnOnLight: "Turn on more lights"
        case .lowTexture: "Point at walls with more detail"
        case .normal: "Walk the edges of the room"
        }
    }
    var systemImage: String {
        switch self {
        case .moveCloseToWall: "arrow.up.forward"
        case .moveAwayFromWall: "arrow.down.backward"
        case .slowDown: "tortoise"
        case .turnOnLight: "lightbulb"
        case .lowTexture: "square.grid.3x3"
        case .normal: "figure.walk"
        }
    }
}

enum TrackingProblem: Sendable, Equatable {
    case initializing, excessiveMotion, insufficientFeatures, relocalizing, interrupted

    var text: LocalizedStringResource {
        switch self {
        case .initializing: "Getting ready. Move the iPhone slowly."
        case .excessiveMotion: "Slow down a little"
        case .insufficientFeatures: "Point at walls with more detail"
        case .relocalizing: "Point at a part of the home you already scanned"
        case .interrupted: "Camera paused. Hold still to resume."
        }
    }
}

/// Live numbers for the scanning HUD.
struct LiveRoomStats: Sendable, Equatable {
    var walls = 0
    var openings = 0
    var objects = 0
    /// Floor area from the in-progress room, if known.
    var area: Double?
}

/// What a finished room scan produces.
struct FinishedRoom: Sendable {
    /// RoomPlan's CapturedRoom as JSON (persisted, used for merging later).
    var capturedRoomJSON: Data
    /// Converted to Core types (with a suggested name/kind; the review screen edits it).
    var room: RoomGeometry
}

struct MergeResult: Sendable {
    /// USDZ of the whole house (RoomPlan StructureBuilder export), if it worked.
    var usdz: URL?
    /// True when StructureBuilder failed and we kept the raw union of rooms.
    var usedFallback: Bool
}

/// A camera frame reduced to what capture code needs. Never holds an ARFrame.
struct CameraSample: Sendable {
    var cameraToWorld: Mat4
    var fx: Double, fy: Double, cx: Double, cy: Double
    var imageWidth: Int, imageHeight: Int
    var timestamp: Double
    var isTrackingNormal: Bool
}
