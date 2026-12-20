import SwiftUI
import RoomPlan
import simd
import SceneKit

/// RoomPlan capture: Apple's guided room scanner. Produces a parametric USDZ
/// (walls, doors, windows, openings, furniture as labeled boxes) plus JSON metadata.
final class RoomCaptureModel: NSObject, ObservableObject, RoomCaptureViewDelegate {
    enum Phase { case scanning, processing, review(CapturedRoom), saving, failed(String) }

    @Published var phase: Phase = .scanning
    let captureView = RoomCaptureView(frame: .zero)

    override init() {
        super.init()
        captureView.delegate = self
    }

    required init?(coder: NSCoder) { fatalError("Not used") }
    func encode(with coder: NSCoder) {}

    func start() {
        phase = .scanning
        captureView.captureSession.run(configuration: RoomCaptureSession.Configuration())
    }

    func stop() {
        phase = .processing
        captureView.captureSession.stop()
    }

    func cancel() { captureView.captureSession.stop() }

    // MARK: RoomCaptureViewDelegate
    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool { true }

    func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
        if let error {
            phase = .failed(error.localizedDescription)
        } else {
            phase = .review(processedResult)
        }
    }

    // MARK: Saving
    func save(_ room: CapturedRoom, into store: ScanStore) throws -> Scan {
        let id = UUID()
        let dir = store.folder(for: id)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let usdz = dir.appendingPathComponent("room.usdz")
        try room.export(to: usdz, exportOptions: .parametric)

        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted]
        try enc.encode(room).write(to: dir.appendingPathComponent("room.json"))

        let scan = Scan(id: id, name: ScanStore.defaultName(.room), date: Date(), kind: .room,
                        room: Self.stats(for: room), mesh: nil, files: ["room.usdz", "room.json"])
        try store.save(scan)

        let thumbURL = store.thumbnailURL(scan)
        DispatchQueue.global(qos: .utility).async {
            if let scene = try? SCNSceneLoader.roomScene(usdz) { Thumbnailer.write(scene: scene, to: thumbURL) }
            DispatchQueue.main.async { store.reload() }
        }
        return scan
    }

    static func stats(for room: CapturedRoom) -> RoomStats {
        // Floor area: sum of floor polygons (true shape, handles L-shaped rooms)
        var area = 0.0
        var footprint: [Double]?
        for floor in room.floors {
            let a = polygonArea(floor.polygonCorners)
            area += a > 0 ? a : Double(floor.dimensions.x * floor.dimensions.y)
            footprint = [Double(floor.dimensions.x), Double(floor.dimensions.y)]
        }
        let ceiling = room.walls.map { Double($0.dimensions.y) }.max()

        var objects: [String: Int] = [:]
        for obj in room.objects { objects[String(describing: obj.category).capitalized, default: 0] += 1 }

        return RoomStats(floorArea: area, ceilingHeight: ceiling, footprint: footprint,
                         wallCount: room.walls.count, doorCount: room.doors.count,
                         windowCount: room.windows.count, openingCount: room.openings.count,
                         objectCount: room.objects.count, objects: objects.isEmpty ? nil : objects)
    }

    /// Area of a planar 3D polygon (Newell / cross-product sum) — plane-orientation agnostic.
    private static func polygonArea(_ pts: [simd_float3]) -> Double {
        guard pts.count >= 3 else { return 0 }
        var sum = simd_float3.zero
        for i in 0..<pts.count { sum += simd_cross(pts[i], pts[(i + 1) % pts.count]) }
        return Double(simd_length(sum)) / 2
    }
}

struct RoomCaptureContainer: UIViewRepresentable {
    let model: RoomCaptureModel
    func makeUIView(context: Context) -> RoomCaptureView { model.captureView }
    func updateUIView(_ uiView: RoomCaptureView, context: Context) {}
}

struct RoomCaptureScreen: View {
    @EnvironmentObject private var store: ScanStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = RoomCaptureModel()
    private let onSaved: (Scan) -> Void

    init(onSaved: @escaping (Scan) -> Void = { _ in }) { self.onSaved = onSaved }

    var body: some View {
        ZStack {
            RoomCaptureContainer(model: model).ignoresSafeArea()

            VStack {
                HStack {
                    Button("Cancel") { model.cancel(); dismiss() }
                        .buttonStyle(.bordered)
                    Spacer()
                    if case .scanning = model.phase {
                        Label("Walk the perimeter slowly", systemImage: "figure.walk")
                            .font(.footnote).padding(8).background(.ultraThinMaterial, in: Capsule())
                    }
                }
                Spacer()
                controls
            }
            .padding()
        }
        .onAppear { model.start() }
        .statusBarHidden()
    }

    @ViewBuilder private var controls: some View {
        switch model.phase {
        case .scanning:
            Button { model.stop() } label: {
                Label("Done", systemImage: "checkmark").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
        case .processing:
            ProgressView("Building room model…").padding().background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        case .saving:
            ProgressView("Saving…").padding().background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        case .review(let room):
            HStack {
                Button { model.start() } label: { Label("Rescan", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered).controlSize(.large)
                Button {
                    model.phase = .saving
                    do { let scan = try model.save(room, into: store); onSaved(scan); dismiss() }
                    catch { model.phase = .failed(error.localizedDescription) }
                } label: { Label("Save", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
            }
        case .failed(let message):
            VStack(spacing: 12) {
                Text(message).font(.footnote).multilineTextAlignment(.center)
                Button("Try again") { model.start() }.buttonStyle(.borderedProminent)
            }
            .padding().background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
    }
}
