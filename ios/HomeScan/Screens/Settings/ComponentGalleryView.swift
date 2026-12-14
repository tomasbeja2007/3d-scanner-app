#if DEBUG
import SwiftUI

/// Every design-system component in its states, for visual QA (Settings › Developer).
struct ComponentGalleryView: View {
    @State private var chip = 0
    @State private var progress = 0.35

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HSSpace.xxl) {
                SectionHeader(title: "Buttons")
                HSButton("Primary", systemImage: "viewfinder") {}
                HSButton("Secondary", kind: .secondary) {}
                HSButton("Ghost", kind: .ghost) {}
                HSButton("Destructive", kind: .destructive) {}
                HSButton("Loading", isLoading: true) {}
                HSButton("Disabled") {}.disabled(true)

                SectionHeader(title: "Chips")
                HStack { StatusChip(title: "Scanning", kind: .scanning); StatusChip(title: "Ready", kind: .ready); StatusChip(title: "Demo") }
                FlowLayout(spacing: HSSpace.s) {
                    ForEach(0..<4) { i in SelectChip(title: "Chip \(i)", isSelected: chip == i) { chip = i } }
                    MaterialSwatchChip(title: "Wood", color: .hsFloorWood, isSelected: true) {}
                    MaterialSwatchChip(title: "Tile", color: .hsFloorTile, isSelected: false) {}
                }

                SectionHeader(title: "Data")
                HSCard {
                    Grid { GridRow { MetricTile(value: "T2", label: "Type"); MetricTile(value: "72,4 m²", label: "Usable area", approximate: true) } }
                }
                HStack(spacing: HSSpace.xl) {
                    ProgressRing(progress: progress, label: progress.formatted(.percent.precision(.fractionLength(0))))
                    ProgressRing(progress: nil)
                    Slider(value: $progress)
                }

                SectionHeader(title: "Capture")
                ZStack {
                    Color.hsBgElevated
                    VStack(spacing: HSSpace.m) {
                        InstructionToast(text: "Walk the edges of the room", systemImage: "figure.walk")
                        HStack(spacing: HSSpace.l) { TargetDot(state: .pending); TargetDot(state: .aligned); TargetDot(state: .captured) }
                        Toast(text: "Room saved")
                    }
                    .padding()
                }
                .clipShape(.rect(cornerRadius: HSRadius.card))

                SectionHeader(title: "States")
                EmptyState(image: "ArtEmptyState", title: "No homes yet", message: "Start a new scan.")
                SkeletonShimmer().frame(height: 80)
                SettingsRow(systemImage: "gearshape", title: "Settings row", subtitle: "Subtitle") { Toggle("", isOn: .constant(true)).labelsHidden() }
            }
            .padding(HSSpace.margin)
        }
        .tint(.hsAccent)
        .hsScreenBackground()
        .navigationTitle(Text(verbatim: "Component gallery"))
    }
}
#endif
