import SwiftUI

// MARK: - Buttons

enum HSButtonKind { case primary, secondary, ghost, destructive }

/// 52 pt button with optional SF Symbol and loading state (DESIGN.md › HSButton).
struct HSButton: View {
    let title: LocalizedStringKey
    var systemImage: String?
    var kind: HSButtonKind = .primary
    var isLoading = false
    /// false: hugs its label (secondary action beside a primary one).
    var expands = true
    let action: () -> Void

    init(_ title: LocalizedStringKey, systemImage: String? = nil, kind: HSButtonKind = .primary, isLoading: Bool = false,
         expands: Bool = true, action: @escaping () -> Void) {
        self.title = title; self.systemImage = systemImage; self.kind = kind; self.isLoading = isLoading
        self.expands = expands; self.action = action
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                HStack(spacing: HSSpace.s) {
                    if let systemImage { Image(systemName: systemImage).imageScale(.medium) }
                    Text(title).lineLimit(1).minimumScaleFactor(0.8)
                }
                .opacity(isLoading ? 0 : 1)
                if isLoading { ProgressRing(progress: nil, size: 22, lineWidth: 2.5, tint: kind == .primary ? .hsOnAccent : .hsAccent) }
            }
            .font(.headline)
            .padding(.horizontal, expands ? 0 : HSSpace.xl)
            .frame(maxWidth: expands ? .infinity : nil, minHeight: kind == .ghost ? 44 : 52)
            .fixedSize(horizontal: !expands, vertical: false)
        }
        .buttonStyle(HSButtonStyle(kind: kind))
        .disabled(isLoading)
        .accessibilityLabel(Text(title))
    }
}

struct HSButtonStyle: ButtonStyle {
    var kind: HSButtonKind
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .foregroundStyle(foreground)
            .background {
                switch kind {
                case .primary: RoundedRectangle(cornerRadius: HSRadius.button).fill(pressed ? Color.hsAccentPressed : Color.hsAccent)
                case .secondary, .destructive:
                    RoundedRectangle(cornerRadius: HSRadius.button).fill(pressed ? Color.hsLineHairline : Color.hsBgElevated)
                        .overlay(RoundedRectangle(cornerRadius: HSRadius.button).strokeBorder(Color.hsLineHairline, lineWidth: 1))
                case .ghost: Color.clear
                }
            }
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(pressed && kind != .ghost ? 0.98 : 1)
            .animation(.snappy(duration: HSMotion.snappy), value: pressed)
            .contentShape(.rect)
    }

    private var foreground: Color {
        switch kind {
        case .primary: .hsOnAccent
        case .secondary: .hsTextPrimary
        case .ghost: .hsTextSecondary
        case .destructive: .hsDanger
        }
    }
}

// MARK: - Surfaces

/// Card: bg.card, radius 20, hairline border.
struct HSCard<Content: View>: View {
    var padding: CGFloat = HSSpace.l
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.hsBgCard, in: .rect(cornerRadius: HSRadius.card))
            .overlay(RoundedRectangle(cornerRadius: HSRadius.card).strokeBorder(Color.hsLineHairline, lineWidth: 1))
    }
}

/// Glass capsule for HUDs over the camera; falls back to bg.elevated with Reduce Transparency.
struct HUDCapsule<Content: View>: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ViewBuilder var content: Content

    var body: some View {
        if reduceTransparency {
            content.padding(.horizontal, HSSpace.l).padding(.vertical, HSSpace.s + 2)
                .background(Color.hsBgElevated, in: .capsule)
        } else {
            content.padding(.horizontal, HSSpace.l).padding(.vertical, HSSpace.s + 2)
                .glassEffect(.regular, in: .capsule)
        }
    }
}

struct SectionHeader: View {
    let title: LocalizedStringKey
    var trailing: LocalizedStringKey?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.footnote.weight(.semibold)).hsSecondaryText()
            Spacer()
            if let trailing { Text(trailing).font(.footnote).hsTertiaryText() }
        }
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Chips

enum StatusKind { case scanning, ready, warning, neutral }

struct StatusChip: View {
    let title: LocalizedStringKey
    var kind: StatusKind = .neutral

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(dot).frame(width: 7, height: 7)
            Text(title).font(.caption.weight(.semibold)).hsPrimaryText()
        }
        .padding(.horizontal, 10).frame(height: 26)
        .background(Color.hsBgElevated, in: .capsule)
    }

    private var dot: Color {
        switch kind {
        case .scanning, .warning: .hsWarn
        case .ready: .hsAccent
        case .neutral: .hsTextTertiary
        }
    }
}

struct SelectChip: View {
    let title: String
    var isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Color.hsAccent : Color.hsTextPrimary)
                .padding(.horizontal, 14).frame(height: 36)
                .background(isSelected ? Color.hsAccentDim : Color.hsBgElevated, in: .capsule)
                .overlay(Capsule().strokeBorder(isSelected ? Color.hsAccent : Color.clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .animation(.snappy(duration: HSMotion.snappy), value: isSelected)
    }
}

/// Material chip with a swatch of the floor colour.
struct MaterialSwatchChip: View {
    let title: String
    let color: Color
    var isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: HSSpace.s) {
                RoundedRectangle(cornerRadius: 5).fill(color).frame(width: 18, height: 18)
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.black.opacity(0.25), lineWidth: 1))
                Text(title).font(.subheadline.weight(isSelected ? .semibold : .regular))
            }
            .foregroundStyle(isSelected ? Color.hsAccent : Color.hsTextPrimary)
            .padding(.leading, 9).padding(.trailing, 14).frame(height: 36)
            .background(isSelected ? Color.hsAccentDim : Color.hsBgElevated, in: .capsule)
            .overlay(Capsule().strokeBorder(isSelected ? Color.hsAccent : Color.clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Data

struct MetricTile: View {
    let value: String
    let label: LocalizedStringKey
    /// Shows a light "≈" before the value (approximate measurements).
    var approximate = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if approximate { Text(verbatim: "≈").font(.title3).hsSecondaryText() }
                Text(value).font(.hsMetric).hsPrimaryText()
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption).hsTertiaryText()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// 3 pt accent ring on a hairline track; indeterminate when progress is nil.
struct ProgressRing: View {
    var progress: Double?
    var size: CGFloat = 56
    var lineWidth: CGFloat = 3
    var tint: Color = .hsAccent
    var label: String?
    @State private var spin = false

    var body: some View {
        ZStack {
            Circle().stroke(Color.hsLineHairline, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(progress.map { max(0.02, min($0, 1)) } ?? 0.25))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90 + (progress == nil && spin ? 360 : 0)))
                .animation(progress == nil ? .linear(duration: 0.9).repeatForever(autoreverses: false) : .smooth(duration: 0.3), value: spin)
                .animation(.smooth(duration: 0.3), value: progress)
            if let label {
                Text(label).font(.system(size: size < 64 ? 11 : 13, weight: .semibold).monospacedDigit()).hsPrimaryText()
                    .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, lineWidth + 2)
            }
        }
        .frame(width: size, height: size)
        .onAppear { spin = true }
        .accessibilityElement()
        .accessibilityLabel(Text("Progress"))
        .accessibilityValue(Text(progress.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? ""))
    }
}

/// One instruction at a time over the camera, with a minimum display interval.
struct InstructionToast: View {
    let text: LocalizedStringResource
    var systemImage: String = "info.circle"

    var body: some View {
        HUDCapsule {
            HStack(spacing: HSSpace.s) {
                Image(systemName: systemImage).foregroundStyle(.hsWarn)
                Text(text).font(.subheadline.weight(.semibold)).hsPrimaryText().multilineTextAlignment(.leading)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// Spot capture target: hollow until aligned, accent fill when captured.
struct TargetDot: View {
    enum Phase { case pending, aligned, captured }
    var state: Phase

    var body: some View {
        ZStack {
            Circle().strokeBorder(state == .pending ? Color.white.opacity(0.9) : Color.hsAccent, lineWidth: 2.5)
            if state != .pending { Circle().fill(Color.hsAccent).padding(state == .captured ? 0 : 7) }
            if state == .captured { Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(.hsOnAccent) }
        }
        .frame(width: 34, height: 34)
        .shadow(color: .black.opacity(0.35), radius: 6)
        .animation(.snappy(duration: HSMotion.snappy), value: state)
    }
}

struct EmptyState: View {
    let image: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey

    var body: some View {
        VStack(spacing: HSSpace.l) {
            Image(image).resizable().scaledToFit().frame(maxWidth: 220).accessibilityHidden(true)
            Text(title).font(.hsTitle2).hsPrimaryText().multilineTextAlignment(.center)
            Text(message).font(.subheadline).hsSecondaryText().multilineTextAlignment(.center).frame(maxWidth: 300)
        }
        .padding(HSSpace.xxl)
    }
}

struct SettingsRow<Trailing: View>: View {
    let systemImage: String
    let title: LocalizedStringKey
    var subtitle: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: HSSpace.m) {
            Image(systemName: systemImage).frame(width: 28, height: 28).foregroundStyle(.hsTextSecondary)
                .background(Color.hsBgElevated, in: .rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body).hsPrimaryText()
                if let subtitle { Text(subtitle).font(.footnote).hsTertiaryText() }
            }
            Spacer(minLength: HSSpace.s)
            trailing
        }
        .frame(minHeight: 52)
        .contentShape(.rect)
    }
}

/// Transient confirmation at the bottom of a screen.
struct Toast: View {
    let text: LocalizedStringKey
    var systemImage = "checkmark.circle.fill"

    var body: some View {
        HUDCapsule {
            HStack(spacing: HSSpace.s) {
                Image(systemName: systemImage).foregroundStyle(.hsAccent)
                Text(text).font(.subheadline.weight(.semibold)).hsPrimaryText()
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct SkeletonShimmer: View {
    var cornerRadius: CGFloat = HSRadius.thumb
    @State private var phase: CGFloat = -1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(Color.hsBgElevated)
            .overlay {
                if !reduceMotion {
                    GeometryReader { geo in
                        LinearGradient(colors: [.clear, .white.opacity(0.06), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.6)
                            .offset(x: phase * geo.size.width)
                    }
                    .clipShape(.rect(cornerRadius: cornerRadius))
                }
            }
            .onAppear { withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { phase = 1.4 } }
            .accessibilityHidden(true)
    }
}

// MARK: - Screen chrome

extension View {
    /// Standard dark screen background.
    func hsScreenBackground() -> some View {
        background(Color.hsBgBase.ignoresSafeArea())
    }

    /// Bouncy spring for "room done" / "export complete", 0.2 s fade with Reduce Motion.
    func hsCelebrate<V: Equatable>(_ value: V, reduceMotion: Bool) -> some View {
        animation(reduceMotion ? .easeInOut(duration: HSMotion.reducedFade) : .bouncy(duration: HSMotion.bouncy, extraBounce: HSMotion.bouncyExtra), value: value)
    }
}
