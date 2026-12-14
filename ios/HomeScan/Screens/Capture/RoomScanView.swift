import SwiftUI
import HomeScanCore

/// Live room scan HUD over RoomCaptureView: one coaching line at a time, live counts, one action.
struct RoomScanView: View {
    let session: ScanSession
    let thermal: ThermalMonitor
    let onClose: () -> Void
    @State private var confirmClose = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var processing: Bool { session.stage == .processing }
    private var roomNumber: Int { session.geometry.rooms.count + 1 }

    var body: some View {
        VStack(spacing: HSSpace.m) {
            HStack(alignment: .center) {
                CaptureCloseButton { confirmClose = true }
                Spacer()
                HUDCapsule {
                    HStack(spacing: HSSpace.s) {
                        Circle().fill(processing ? Color.hsTextTertiary : Color.hsWarn).frame(width: 8, height: 8)
                        Text(processing ? "Room \(roomNumber)" : "Scanning room \(roomNumber)").font(.subheadline.weight(.semibold)).hsPrimaryText()
                    }
                }
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .padding(.horizontal, HSSpace.l)

            if let line = coachingLine {
                InstructionToast(text: line.text, systemImage: line.symbol)
                    .id(line.id)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
            if thermal.isHot {
                HUDCapsule {
                    Label(thermal.mustStop ? "iPhone is too warm. Finish this room and let it cool." : "iPhone is getting warm. Finish this room soon.",
                          systemImage: "thermometer.high")
                        .font(.footnote.weight(.semibold)).foregroundStyle(.hsWarn)
                }
            }
            Spacer()
            counts
            bottom
        }
        .padding(.top, HSSpace.s)
        .animation(reduceMotion ? .easeInOut(duration: HSMotion.reducedFade) : .snappy(duration: HSMotion.snappy), value: coachingLine?.id)
        .confirmationDialog("Stop scanning?", isPresented: $confirmClose, titleVisibility: .visible) {
            Button("Stop and keep saved rooms", role: .destructive) { onClose() }
            Button("Keep scanning", role: .cancel) {}
        } message: {
            Text("The room you are scanning now is not saved. Rooms you already kept stay in the project.")
        }
        .alert("Something went wrong", isPresented: Binding(get: { session.error != nil }, set: { if !$0 { session.clearError() } })) {
            Button("OK") { session.clearError() }
        } message: { Text(session.error ?? "") }
    }

    private struct Line: Equatable { var id: String; var text: LocalizedStringResource; var symbol: String
        static func == (a: Line, b: Line) -> Bool { a.id == b.id } }

    /// Tracking problems take priority over coaching.
    private var coachingLine: Line? {
        if processing { return nil }
        if let t = session.tracking { return Line(id: "t-\(t)", text: t.text, symbol: "exclamationmark.triangle") }
        if let i = session.instruction { return Line(id: "i-\(i.rawValue)", text: i.text, symbol: i.systemImage) }
        return nil
    }

    private var counts: some View {
        HUDCapsule {
            HStack(spacing: HSSpace.l) {
                count(session.stats.walls, "Walls")
                count(session.stats.openings, "Openings")
                count(session.stats.objects, "Objects")
            }
        }
        .opacity(processing ? 0 : 1)
        .accessibilityElement(children: .combine)
    }

    private func count(_ n: Int, _ label: LocalizedStringKey) -> some View {
        VStack(spacing: 0) {
            Text(n.formatted()).font(.hsMetric).hsPrimaryText().contentTransition(.numericText())
            Text(label).font(.caption2).hsSecondaryText()
        }
        .frame(minWidth: 64)
    }

    @ViewBuilder private var bottom: some View {
        if processing {
            HUDCapsule {
                HStack(spacing: HSSpace.m) {
                    ProgressRing(progress: nil, size: 22, lineWidth: 2.5)
                    Text("Building the room").font(.subheadline.weight(.semibold)).hsPrimaryText()
                }
            }
            .padding(.bottom, HSSpace.xxl)
        } else {
            HSButton("Done with this room", systemImage: "checkmark") { Task { await session.finishRoom() } }
                .padding(.horizontal, HSSpace.margin)
                .padding(.bottom, HSSpace.l)
        }
    }
}
