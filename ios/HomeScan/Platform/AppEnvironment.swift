import SwiftUI
import ARKit
import RoomPlan
import os

/// Process-wide facts about this run: real hardware or mocks, device capabilities, logging.
enum AppEnvironment {
    /// Simulator, or launched with `-HomeScanMockHardware` (scheme argument) → Demo* capture mocks.
    static let usesMockHardware: Bool = {
        #if targetEnvironment(simulator)
        return true
        #else
        return ProcessInfo.processInfo.arguments.contains("-HomeScanMockHardware")
        #endif
    }()

    /// True on LiDAR iPhones where RoomPlan runs.
    static var supportsRoomPlan: Bool {
        if usesMockHardware { return true }
        return RoomCaptureSession.isSupported && ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh)
    }

    static var isPrototypeBuild: Bool {
        #if DEBUG
        return true
        #else
        return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }

    nonisolated static let log = Logger(subsystem: "HomeScan", category: "app")
}

/// Unified logging (no print in release paths). Nonisolated so background work can log.
nonisolated enum AppLog {
    static let capture = Logger(subsystem: "HomeScan", category: "capture")
    static let export = Logger(subsystem: "HomeScan", category: "export")
    static let viewer = Logger(subsystem: "HomeScan", category: "viewer")
}

/// Free space check before a scan (spec: 1.5 GB).
enum DiskSpace {
    static let requiredForScan: Int64 = 1_500_000_000

    static func available() -> Int64 {
        let url = URL.documentsDirectory
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage ?? .max
    }

    static var hasRoomForScan: Bool { available() >= requiredForScan }
}

/// Thermal state, observed for the scanning HUD.
@Observable
final class ThermalMonitor {
    private(set) var state: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState
    @ObservationIgnored private var token: (any NSObjectProtocol)?

    init() {
        token = NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.state = ProcessInfo.processInfo.thermalState }
        }
    }

    isolated deinit {
        if let token { NotificationCenter.default.removeObserver(token) }
    }

    var isHot: Bool { state == .serious || state == .critical }
    var mustStop: Bool { state == .critical }
}
