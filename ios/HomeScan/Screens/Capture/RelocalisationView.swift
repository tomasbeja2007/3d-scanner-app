import SwiftUI

/// Coming back to a home (or after an interruption): find the saved world map again.
/// After 60 s, offer to continue as a separate section (merged on its own).
struct RelocalisationView: View {
    let session: ScanSession
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: HSSpace.l) {
            HStack {
                CaptureCloseButton(action: onClose)
                Spacer()
            }
            .padding(.horizontal, HSSpace.l)
            Spacer()
            HSCard(padding: HSSpace.xl) {
                VStack(alignment: .leading, spacing: HSSpace.m) {
                    HStack(spacing: HSSpace.m) {
                        if session.relocalizationSeconds >= 60 {
                            Image(systemName: "exclamationmark.triangle").font(.title3).foregroundStyle(.hsWarn).frame(width: 28)
                            Text("Still looking").font(.headline).hsPrimaryText()
                        } else {
                            ProgressRing(progress: nil, size: 28, lineWidth: 3)
                            Text("Finding where you left off").font(.headline).hsPrimaryText()
                        }
                    }
                    Text("Stand in a room you already scanned and slowly point the iPhone at its walls and furniture.")
                        .font(.subheadline).hsSecondaryText().fixedSize(horizontal: false, vertical: true)
                    if session.relocalizationSeconds >= 60 {
                        Divider().overlay(Color.hsLineHairline)
                        Text("Still not found. You can scan the next rooms as a separate part of the home. Its plan is placed next to the others.")
                            .font(.footnote).hsSecondaryText().fixedSize(horizontal: false, vertical: true)
                        HSButton("Continue as a separate part", kind: .secondary) { session.startSeparateSection() }
                    }
                }
            }
            .padding(.horizontal, HSSpace.margin)
            .padding(.bottom, HSSpace.xxl)
        }
        .padding(.top, HSSpace.s)
        .accessibilityElement(children: .contain)
    }
}
