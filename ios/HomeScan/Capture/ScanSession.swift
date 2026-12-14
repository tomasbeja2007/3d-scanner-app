import SwiftUI
import SwiftData
import HomeScanCore

/// Drives one visit to a home: room scans on one ARSession + RoomCaptureView, reviews, 360° spots,
/// world-map saves and relocalisation. Lives for as long as the capture screens are open.
@Observable
final class ScanSession {
    enum Stage: Equatable { case relocalizing, scanning, processing, reviewing, betweenRooms, spot }

    let project: Project
    let backend: any RoomCaptureBackend
    let keyframes = KeyframeRecorder()
    private(set) var stage: Stage = .scanning
    private(set) var stats = LiveRoomStats()
    /// Current coaching line, rate-limited to one every 1.5 s.
    private(set) var instruction: ScanInstruction?
    private(set) var tracking: TrackingProblem?
    private(set) var pendingRoom: RoomGeometry?
    private(set) var error: String?
    private(set) var roomsThisVisit = 0
    private(set) var roomDoneTick = 0
    /// Seconds spent trying to relocalise (after 60 s we offer a separate section).
    private(set) var relocalizationSeconds = 0
    private(set) var section = 0
    /// True while the section is being merged in the background (after keeping a room).
    private(set) var isMerging = false

    @ObservationIgnored private let store: ProjectStore
    @ObservationIgnored private var pendingJSON: Data?
    @ObservationIgnored private var lastInstructionAt = Date.distantPast
    @ObservationIgnored private var relocTimer: Timer?

    init(project: Project, store: ProjectStore) {
        self.project = project
        self.store = store
        backend = AppEnvironment.usesMockHardware ? DemoRoomBackend() : LiveRoomBackend()
        backend.onInstruction = { [weak self] i in self?.show(i) }
        backend.onStats = { [weak self] s in self?.stats = s }
        backend.onTracking = { [weak self] t in self?.tracking = t }
        backend.onFailure = { [weak self] m in self?.error = m }
        section = max(0, store.geometry(for: project).rooms.map(\.section).max() ?? 0)
    }

    var geometry: ProjectGeometry { store.geometry(for: project) }

    // MARK: Rooms

    /// First room of a project starts straight away; later visits relocalise on the saved world map first.
    func begin() {
        let f = store.files(project.id)
        try? store.prepareFolders(project.id)
        keyframes.start(backend: backend, folder: f.keyframes)
        if !geometry.rooms.isEmpty, let map = try? Data(contentsOf: f.worldMap), !AppEnvironment.usesMockHardware {
            stage = .relocalizing
            backend.relocalize(with: map)
            relocalizationSeconds = 0
            relocTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.relocTick() }
            }
        } else {
            startRoom()
        }
    }

    private func relocTick() {
        relocalizationSeconds += 1
        if tracking == nil && relocalizationSeconds > 2 { relocTimer?.invalidate(); startRoom() }
    }

    /// After 60 s without relocalising: continue in a new section (merged separately).
    func startSeparateSection() {
        relocTimer?.invalidate()
        section += 1
        project.sectionCount = section + 1
        startRoom()
    }

    func startRoom() {
        stage = .scanning
        stats = LiveRoomStats()
        instruction = .normal
        backend.startRoom()
    }

    func finishRoom() async {
        stage = .processing
        let g = geometry
        do {
            let done = try await backend.finishRoom(existingNames: g.rooms.map(\.name), floorHint: g.rooms.map { ($0.floorY, $0.floorIndex) })
            var room = done.room
            room.section = section
            pendingRoom = room
            pendingJSON = done.capturedRoomJSON
            stage = .reviewing
            roomDoneTick += 1
        } catch {
            self.error = String(localized: "That room could not be processed. Scan it again, a little slower.")
            startRoom()
        }
    }

    func cancelRoom() { backend.cancelRoom() }

    /// Saves the reviewed room: CapturedRoom JSON, geometry, world map; merges the section in the background.
    func keep(_ room: RoomGeometry) async {
        var g = geometry
        g.rooms.removeAll { $0.id == room.id }
        g.rooms.append(room)
        let f = store.files(project.id)
        if let json = pendingJSON { try? json.write(to: f.capturedRoom(room.id), options: .atomic) }
        do { try store.save(g, for: project) } catch { self.error = error.localizedDescription }
        pendingRoom = nil
        pendingJSON = nil
        roomsThisVisit += 1
        stage = .betweenRooms
        isMerging = true
        defer { isMerging = false }
        if let map = await backend.currentWorldMap() { try? map.write(to: f.worldMap, options: .atomic) }
        await merge()
    }

    func discardPendingRoom() {
        pendingRoom = nil
        pendingJSON = nil
    }

    /// Merges the current section's rooms with StructureBuilder; raw union if it fails.
    func merge() async {
        let g = geometry
        let f = store.files(project.id)
        let datas = g.rooms.filter { $0.section == section }.compactMap { try? Data(contentsOf: f.capturedRoom($0.id)) }
        guard !datas.isEmpty else { return }
        let result = await backend.merge(capturedRooms: datas, exportTo: f.structureUSDZ)
        project.needsMerge = result.usedFallback
    }

    // MARK: Spots

    func beginSpot() { stage = .spot }
    func endSpot() { stage = .betweenRooms }
    func pause() { stage = .betweenRooms }

    /// Adds a finished panorama to the room it was taken in (nearest room containing the point).
    func addSpot(jpeg: Data, at position: Vec3, coverage: (min: Double, max: Double), roomId: String?) throws {
        var g = geometry
        let target = roomId.flatMap { id in g.rooms.firstIndex { $0.id == id } }
            ?? g.rooms.firstIndex { PolygonMath.contains($0.floor, position.xz) }
            ?? g.rooms.indices.last
        guard let ri = target else { throw ProjectStoreError.missingGeometry }
        let id = "spot-" + UUID().uuidString.prefix(8).lowercased()
        let f = store.files(project.id)
        try jpeg.write(to: f.pano(id), options: .atomic)
        let floorY = g.rooms[ri].floorY
        g.rooms[ri].spots.append(Spot(id: id, position: Vec3(position.x, floorY, position.z), pano: "panos/\(id).jpg",
                                      coverageMinLat: coverage.min, coverageMaxLat: coverage.max))
        try store.save(g, for: project)
    }

    func end() {
        keyframes.stop()
        relocTimer?.invalidate()
        backend.cancelRoom()
    }

    private func show(_ i: ScanInstruction) {
        guard i != instruction, Date.now.timeIntervalSince(lastInstructionAt) * 1000 >= HSMotion.toastMinIntervalMs else { return }
        instruction = i
        lastInstructionAt = .now
    }

    func clearError() { error = nil }
}
