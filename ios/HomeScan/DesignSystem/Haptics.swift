import SwiftUI

/// Named haptic moments (DESIGN.md › Motion & haptics). Use with `.sensoryFeedback(_, trigger:)`.
extension SensoryFeedback {
    static var targetCaptured: SensoryFeedback { .impact(weight: .light) }
    static var roomDone: SensoryFeedback { .success }
    static var drift: SensoryFeedback { .warning }
    static var exportComplete: SensoryFeedback { .success }
}
