import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var store: ScanStore
    @State private var capture: ScanKind?
    @State private var path: [UUID] = []
    @State private var unsupported: String?

    init() {}

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if store.scans.isEmpty {
                    ContentUnavailableView("No scans yet", systemImage: "cube.transparent",
                        description: Text("**Room** builds a clean floor plan with walls, doors, windows and furniture.\n**Mesh** captures a photo-colored 3D model of everything."))
                } else {
                    List {
                        ForEach(store.scans) { scan in
                            NavigationLink(value: scan.id) { ScanRow(scan: scan) }
                        }
                        .onDelete { offsets in
                            let targets = offsets.map { store.scans[$0] }
                            targets.forEach(store.delete)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("RoomScan")
            .navigationDestination(for: UUID.self) { ScanDetailView(scanID: $0) }
            .safeAreaInset(edge: .bottom) { captureBar }
        }
        .fullScreenCover(item: $capture) { kind in
            switch kind {
            case .room: RoomCaptureScreen { path = [$0.id] }.environmentObject(store)
            case .mesh: MeshCaptureScreen { path = [$0.id] }.environmentObject(store)
            }
        }
        .alert("Not supported", isPresented: Binding(get: { unsupported != nil }, set: { if !$0 { unsupported = nil } }), presenting: unsupported) { _ in
            Button("OK") { unsupported = nil }
        } message: { Text($0) }
    }

    private var captureBar: some View {
        HStack(spacing: 12) {
            captureButton(.room, enabled: Capabilities.supportsRoomPlan)
            captureButton(.mesh, enabled: Capabilities.hasLiDAR)
        }
        .padding()
        .background(.bar)
    }

    private func captureButton(_ kind: ScanKind, enabled: Bool) -> some View {
        Button {
            if enabled { capture = kind } else { unsupported = "\(kind.title) scanning needs a LiDAR-equipped iPhone Pro or iPad Pro." }
        } label: {
            Label(kind.title, systemImage: kind.symbol).frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(kind == .room ? Color.blue : Color.red)
        .controlSize(.large)
    }
}

struct ScanRow: View {
    @EnvironmentObject private var store: ScanStore
    let scan: Scan

    init(scan: Scan) { self.scan = scan }

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let img = UIImage(contentsOfFile: store.thumbnailURL(scan).path) {
                    Image(uiImage: img).resizable().scaledToFill()
                } else {
                    Image(systemName: scan.kind.symbol).font(.title2).foregroundStyle(.secondary)
                }
            }
            .frame(width: 64, height: 64)
            .background(Color(white: 0.12))
            .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 4) {
                Text(scan.name).font(.headline).lineLimit(1)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }

    private var subtitle: String {
        if let r = scan.room {
            return "\(Fmt.area(r.floorArea)) · \(r.wallCount) walls · \(r.objectCount) objects"
        }
        if let m = scan.mesh {
            return "\(Fmt.count(m.faceCount)) triangles · \(String(format: "%.1f × %.1f m", m.extent[0], m.extent[2]))"
        }
        return scan.kind.title
    }
}
