import SwiftUI

/// Type scale (DESIGN.md): Space Grotesk for display numbers and titles, SF Pro for UI.
extension Font {
    static func hsDisplay(_ size: CGFloat = HSTypeScale.display.size, weight: Font.Weight = .bold) -> Font {
        .custom(weight == .bold ? "SpaceGrotesk-Bold" : "SpaceGrotesk-Medium", size: size, relativeTo: .largeTitle)
    }
    static var hsTitle1: Font { .custom("SpaceGrotesk-Bold", size: HSTypeScale.title1.size, relativeTo: .title) }
    static var hsTitle2: Font { .custom("SpaceGrotesk-Medium", size: HSTypeScale.title2.size, relativeTo: .title2) }
    static var hsMetric: Font { .custom("SpaceGrotesk-Medium", size: HSTypeScale.metric.size, relativeTo: .title).monospacedDigit() }
    static var hsHeadline: Font { .system(.headline) }
    static var hsBody: Font { .system(.body) }
    static var hsSubhead: Font { .system(.subheadline) }
    static var hsFootnote: Font { .system(.footnote) }
    static var hsCaption: Font { .system(.caption) }
}

extension View {
    /// Primary text on dark backgrounds.
    func hsPrimaryText() -> some View { foregroundStyle(.hsTextPrimary) }
    func hsSecondaryText() -> some View { foregroundStyle(.hsTextSecondary) }
    func hsTertiaryText() -> some View { foregroundStyle(.hsTextTertiary) }
}
