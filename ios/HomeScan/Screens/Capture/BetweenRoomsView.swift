import SwiftUI
import HomeScanCore

/// Hub between rooms: next room, a 360° spot here, or finish the visit.
struct BetweenRoomsView: View {
    let session: ScanSession
    let onFinish: () -> Void

    private var rooms: [RoomGeometry] { session.geometry.rooms.sorted { ($0.floorIndex, $0.order) < ($1.floorIndex, $1.order) } }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(alignment: .leading, spacing: HSSpace.l) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Room saved").font(.hsTitle2).hsPrimaryText()
                        Text(summary).font(.subheadline).hsSecondaryText()
                    }
                    Spacer()
                    if session.isMerging {
                        HStack(spacing: 6) {
                            ProgressRing(progress: nil, size: 16, lineWidth: 2)
                            Text("Joining rooms").font(.caption).hsTertiaryText()
                        }
                    }
                }
                if let last = rooms.last {
                    HStack(spacing: HSSpace.m) {
                        RoundedRectangle(cornerRadius: 6).fill(Color(rgb: last.material.color)).frame(width: 28, height: 28)
                        VStack(alignment: .leading) {
                            Text(Fmt.roomName(last.name)).font(.headline).hsPrimaryText()
                            Text("≈ \(Fmt.area(last.area))").font(.subheadline).hsSecondaryText()
                        }
                        Spacer()
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.hsAccent).font(.title3)
                    }
                    .padding(HSSpace.m)
                    .background(Color.hsBgElevated, in: .rect(cornerRadius: HSRadius.button))
                }
                VStack(spacing: HSSpace.s) {
                    HSButton("Scan the next room", systemImage: "viewfinder") { session.startRoom() }
                    HSButton("Add a 360° photo here", systemImage: "pano", kind: .secondary) { session.beginSpot() }
                    HSButton("Finish for now", kind: .ghost) { onFinish() }
                }
                Text("Walk to the next room with the iPhone pointing ahead so it keeps track of where you are.")
                    .font(.footnote).hsTertiaryText().fixedSize(horizontal: false, vertical: true)
            }
            .padding(HSSpace.xl)
            .background(Color.hsBgRaised, in: .rect(cornerRadius: HSRadius.sheet))
            .padding(.horizontal, HSSpace.s)
            .padding(.bottom, HSSpace.s)
        }
        .background(Color.black.opacity(0.35).ignoresSafeArea())
    }

    private var summary: String {
        let total = rooms.filter { !$0.isExterior }.reduce(0) { $0 + $1.area }
        return String(localized: "\(rooms.count) rooms · ≈ \(Fmt.area(total))")
    }
}
