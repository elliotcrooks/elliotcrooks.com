import SwiftUI
import SceneKit
import QuickLook

struct ScanDetailView: View {
    @EnvironmentObject private var store: ScanStore
    @Environment(\.dismiss) private var dismiss
    let scanID: UUID

    @State private var scene: SCNScene?
    @State private var loadError: String?
    @State private var measuring = false
    @State private var distance: Float?
    @State private var renaming = false
    @State private var newName = ""
    @State private var quickLook: URL?

    init(scanID: UUID) { self.scanID = scanID }

    var body: some View {
        if let scan = store.scan(id: scanID) {
            content(scan)
        } else {
            ContentUnavailableView("Scan deleted", systemImage: "trash")
        }
    }

    private func content(_ scan: Scan) -> some View {
        List {
            Section {
                ZStack(alignment: .bottom) {
                    if let scene {
                        ModelViewer(scene: scene, measuring: measuring, distance: $distance)
                    } else if let loadError {
                        Text(loadError).foregroundStyle(.secondary)
                    } else {
                        ProgressView("Loading model…")
                    }
                    HStack {
                        if measuring {
                            Text(distance.map { Fmt.length(Double($0)) } ?? "Tap two points")
                                .font(.callout.monospacedDigit()).padding(8)
                                .background(.ultraThinMaterial, in: Capsule())
                        }
                        Spacer()
                        Button { measuring.toggle(); distance = nil } label: {
                            Image(systemName: "ruler").padding(10)
                        }
                        .background(measuring ? Color.yellow.opacity(0.9) : Color.black.opacity(0.5), in: Circle())
                        .foregroundStyle(measuring ? Color.black : Color.white)
                    }
                    .padding(10)
                }
                .frame(height: 380)
                .listRowInsets(EdgeInsets())
            }

            if let r = scan.room { roomSection(r) }
            if let m = scan.mesh { meshSection(m) }

            Section("Export") {
                ForEach(scan.files, id: \.self) { file in
                    let url = store.fileURL(scan, file)
                    ShareLink(item: url) {
                        HStack {
                            Label(file, systemImage: icon(for: file))
                            Spacer()
                            Text(Fmt.fileSize(url)).foregroundStyle(.secondary).font(.caption)
                        }
                    }
                }
                if let usdz = scan.files.first(where: { $0.hasSuffix(".usdz") }) {
                    Button { quickLook = store.fileURL(scan, usdz) } label: {
                        Label("View in AR (place at real scale)", systemImage: "arkit")
                    }
                }
            }

            Section {
                Button(role: .destructive) { store.delete(scan); dismiss() } label: {
                    Label("Delete scan", systemImage: "trash")
                }
            }
        }
        .navigationTitle(scan.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button { newName = scan.name; renaming = true } label: { Image(systemName: "pencil") }
        }
        .alert("Rename scan", isPresented: $renaming) {
            TextField("Name", text: $newName)
            Button("Save") { store.rename(scan, to: newName) }
            Button("Cancel", role: .cancel) {}
        }
        .quickLookPreview($quickLook)
        .task(id: scan.id) { await load(scan) }
    }

    private func roomSection(_ r: RoomStats) -> some View {
        Section("Room") {
            row("Floor area", Fmt.area(r.floorArea))
            if let fp = r.footprint, fp.count == 2 {
                row("Footprint", "\(Fmt.length(fp[0]))\n× \(Fmt.length(fp[1]))")
            }
            if let h = r.ceilingHeight { row("Ceiling height", Fmt.length(h)) }
            row("Walls · doors · windows", "\(r.wallCount) · \(r.doorCount) · \(r.windowCount)")
            if r.openingCount > 0 { row("Openings", "\(r.openingCount)") }
            if let objs = r.objects {
                ForEach(objs.sorted(by: { $0.value > $1.value }), id: \.key) { row($0.key, "\($0.value)") }
            }
        }
    }

    private func meshSection(_ m: MeshStats) -> some View {
        Section("Mesh") {
            row("Triangles", Fmt.count(m.faceCount))
            row("Vertices", Fmt.count(m.vertexCount))
            if m.extent.count == 3 {
                row("Width (X)", Fmt.length(Double(m.extent[0])))
                row("Depth (Z)", Fmt.length(Double(m.extent[2])))
                row("Height (Y)", Fmt.length(Double(m.extent[1])))
            }
            row("Color keyframes", "\(m.keyframeCount)")
        }
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(k)
            Spacer()
            Text(v).foregroundStyle(.secondary).multilineTextAlignment(.trailing).font(.callout.monospacedDigit())
        }
    }

    private func icon(for file: String) -> String {
        switch (file as NSString).pathExtension {
        case "usdz": return "arkit"
        case "json": return "curlybraces"
        default: return "cube"
        }
    }

    private func load(_ scan: Scan) async {
        let folder = store.folder(for: scan.id)
        do {
            let s = try await Task.detached(priority: .userInitiated) {
                try SCNSceneLoader.scene(for: scan, in: folder)
            }.value
            scene = s
        } catch {
            loadError = error.localizedDescription
        }
    }
}

// MARK: - SceneKit viewer with orbit controls + tap-to-measure

struct ModelViewer: UIViewRepresentable {
    let scene: SCNScene
    let measuring: Bool
    @Binding var distance: Float?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.scene = scene
        v.backgroundColor = UIColor(white: 0.08, alpha: 1)
        v.antialiasingMode = .multisampling4X
        v.autoenablesDefaultLighting = true
        v.allowsCameraControl = true
        v.defaultCameraController.interactionMode = .orbitTurntable
        v.defaultCameraController.inertiaEnabled = true

        let cam = Thumbnailer.frameCamera(for: scene)
        scene.rootNode.addChildNode(cam)
        v.pointOfView = cam
        let (center, radius) = Thumbnailer.bounds(of: scene)
        v.defaultCameraController.target = center
        context.coordinator.markerRadius = CGFloat(max(0.006, radius * 0.008))

        v.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap(_:))))
        context.coordinator.view = v
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        context.coordinator.parent = self
        if !measuring { context.coordinator.clear() }
    }

    final class Coordinator: NSObject {
        var parent: ModelViewer
        weak var view: SCNView?
        var markerRadius: CGFloat = 0.01
        private var points: [SCNVector3] = []
        private let group = SCNNode()

        init(_ parent: ModelViewer) {
            self.parent = parent
            super.init()
            group.name = "measure"
        }

        func clear() {
            points.removeAll()
            group.childNodes.forEach { $0.removeFromParentNode() }
        }

        @objc func tap(_ g: UITapGestureRecognizer) {
            guard parent.measuring, let view, let scene = view.scene else { return }
            if group.parent == nil { scene.rootNode.addChildNode(group) }
            let hits = view.hitTest(g.location(in: view), options: [
                .searchMode: SCNHitTestSearchMode.all.rawValue, .ignoreHiddenNodes: true,
            ])
            guard let hit = hits.first(where: { !isMeasureNode($0.node) }) else { return }
            if points.count >= 2 { clear() }
            let p = hit.worldCoordinates
            points.append(p)

            let dot = SCNNode(geometry: SCNSphere(radius: markerRadius))
            dot.geometry?.firstMaterial?.diffuse.contents = UIColor.systemYellow
            dot.geometry?.firstMaterial?.lightingModel = .constant
            dot.geometry?.firstMaterial?.readsFromDepthBuffer = false
            dot.renderingOrder = 100
            dot.position = p
            group.addChildNode(dot)

            if points.count == 2 {
                let a = SIMD3<Float>(points[0]), b = SIMD3<Float>(points[1])
                let len = simd_distance(a, b)
                let line = SCNNode(geometry: SCNCylinder(radius: markerRadius * 0.35, height: CGFloat(len)))
                line.geometry?.firstMaterial?.diffuse.contents = UIColor.systemYellow
                line.geometry?.firstMaterial?.lightingModel = .constant
                line.geometry?.firstMaterial?.readsFromDepthBuffer = false
                line.renderingOrder = 100
                line.simdPosition = (a + b) / 2
                if len > 0 { line.simdOrientation = simd_quatf(from: [0, 1, 0], to: simd_normalize(b - a)) }
                group.addChildNode(line)
                parent.distance = len
            } else {
                parent.distance = nil
            }
        }

        private func isMeasureNode(_ node: SCNNode) -> Bool {
            var n: SCNNode? = node
            while let cur = n { if cur === group { return true }; n = cur.parent }
            return false
        }
    }
}
