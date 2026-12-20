import SwiftUI
import ARKit
import RealityKit
import SceneKit

/// Polycam-style "LiDAR mode": ARKit scene reconstruction mesh, live wireframe overlay,
/// keyframes captured while you move, vertex colors baked from those keyframes on finish.
final class MeshScanner: NSObject, ObservableObject, ARSessionDelegate {
    enum Phase: Equatable { case scanning, processing(String, Double), failed(String) }

    @Published var phase: Phase = .scanning
    @Published var trackingMessage: String?
    @Published var faceCount = 0
    @Published var keyframeCount = 0
    @Published var measuring = false { didSet { if !measuring { clearMeasurement() } } }
    @Published var measurement: Float?

    let arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)

    static let maxKeyframes = 180                 // ≈0.7 MB each → ~125 MB ceiling
    private var keyframes: [Keyframe] = []        // main-thread owned
    private var keyframeBusy = false
    private var lastKeyframeTime: TimeInterval = 0
    private var lastKeyframePose: simd_float4x4?
    private var lastStatsTime: TimeInterval = 0
    private let keyframeQueue = DispatchQueue(label: "roomscan.keyframes", qos: .userInitiated)

    private var measurePoints: [SIMD3<Float>] = []
    private var measureAnchor: AnchorEntity?

    override init() {
        super.init()
        arView.session.delegate = self
        arView.debugOptions.insert(.showSceneUnderstanding)   // live mesh wireframe
        arView.renderOptions.insert(.disableMotionBlur)
        arView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(handleTap(_:))))
    }

    func start() {
        guard Capabilities.hasLiDAR else { phase = .failed("This device has no LiDAR scanner."); return }
        let config = ARWorldTrackingConfiguration()
        config.sceneReconstruction = ARWorldTrackingConfiguration.supportsSceneReconstruction(.meshWithClassification)
            ? .meshWithClassification : .mesh
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) { config.frameSemantics.insert(.sceneDepth) }
        config.environmentTexturing = .none
        keyframes.removeAll(); keyframeCount = 0; faceCount = 0
        lastKeyframePose = nil
        phase = .scanning
        arView.session.run(config, options: [.resetTracking, .removeExistingAnchors])
    }

    func pause() { arView.session.pause() }

    // MARK: ARSessionDelegate

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard phase == .scanning else { return }

        if frame.timestamp - lastStatsTime > 1 {
            lastStatsTime = frame.timestamp
            faceCount = frame.anchors.reduce(0) { $0 + (($1 as? ARMeshAnchor)?.geometry.faces.count ?? 0) }
        }

        guard case .normal = frame.camera.trackingState,
              !keyframeBusy, keyframes.count < Self.maxKeyframes,
              frame.timestamp - lastKeyframeTime > 0.33,
              let depth = frame.sceneDepth?.depthMap else { return }

        let pose = frame.camera.transform
        if let last = lastKeyframePose {
            let moved = simd_distance(simd_make_float3(last.columns.3), simd_make_float3(pose.columns.3))
            let cosAngle = simd_dot(simd_make_float3(last.columns.2), simd_make_float3(pose.columns.2))
            guard moved > 0.12 || cosAngle < 0.985 else { return }   // ~12 cm or ~10°
        }
        lastKeyframeTime = frame.timestamp
        lastKeyframePose = pose
        keyframeBusy = true

        // Hold only the pixel buffers (never the ARFrame) so ARKit's frame pool isn't starved.
        let image = frame.capturedImage
        let K = frame.camera.intrinsics
        keyframeQueue.async { [weak self] in
            let kf = Keyframe.make(image: image, depthMap: depth, intrinsics: K, cameraTransform: pose)
            DispatchQueue.main.async {
                guard let self else { return }
                if let kf, self.phase == .scanning { self.keyframes.append(kf); self.keyframeCount = self.keyframes.count }
                self.keyframeBusy = false
            }
        }
    }

    func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
        switch camera.trackingState {
        case .normal: trackingMessage = nil
        case .notAvailable: trackingMessage = "Tracking unavailable"
        case .limited(.excessiveMotion): trackingMessage = "Slow down"
        case .limited(.insufficientFeatures): trackingMessage = "Point at more detail / add light"
        case .limited(.initializing): trackingMessage = "Initializing — move the phone slowly"
        case .limited(.relocalizing): trackingMessage = "Relocalizing…"
        case .limited: trackingMessage = "Tracking limited"
        }
    }

    func session(_ session: ARSession, didFailWithError error: Error) {
        phase = .failed(error.localizedDescription)
    }

    // MARK: Measure (tap two points on real surfaces)

    @objc private func handleTap(_ g: UITapGestureRecognizer) {
        guard measuring else { return }
        let pt = g.location(in: arView)
        guard let hit = arView.raycast(from: pt, allowing: .estimatedPlane, alignment: .any).first else { return }
        let p = simd_make_float3(hit.worldTransform.columns.3)
        if measurePoints.count >= 2 { clearMeasurement() }
        measurePoints.append(p)

        let anchor: AnchorEntity
        if let existing = measureAnchor {
            anchor = existing
        } else {
            anchor = AnchorEntity(world: .zero)
            arView.scene.addAnchor(anchor)
            measureAnchor = anchor
        }
        let dot = ModelEntity(mesh: .generateSphere(radius: 0.008), materials: [UnlitMaterial(color: .systemYellow)])
        dot.position = p
        anchor.addChild(dot)

        if measurePoints.count == 2 {
            let a = measurePoints[0], b = measurePoints[1]
            let len = simd_distance(a, b)
            let line = ModelEntity(mesh: .generateBox(size: [0.003, 0.003, len]), materials: [UnlitMaterial(color: .systemYellow)])
            line.position = (a + b) / 2
            line.orientation = simd_quatf(from: [0, 0, 1], to: simd_normalize(b - a))
            anchor.addChild(line)
            measurement = len
        }
    }

    private func clearMeasurement() {
        measurePoints.removeAll()
        measureAnchor?.removeFromParent()
        measureAnchor = nil
        measurement = nil
    }

    // MARK: Finish → extract, colorize, export

    func finish(into store: ScanStore, completion: @escaping (Scan) -> Void) {
        guard let frame = arView.session.currentFrame else { phase = .failed("No scan data yet."); return }
        let anchors = frame.anchors.compactMap { $0 as? ARMeshAnchor }
        guard !anchors.isEmpty else { phase = .failed("No mesh captured yet — move around the room a bit more."); return }

        measuring = false
        let kfs = keyframes
        phase = .processing("Extracting mesh", 0)
        arView.session.pause()

        let id = UUID()
        let dir = store.folder(for: id)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let report: (String, Double) -> Void = { label, p in
                DispatchQueue.main.async { self?.phase = .processing(label, p) }
            }
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                var mesh = MeshData.extract(from: anchors)

                var lastP = -1.0
                Colorizer.colorize(&mesh, keyframes: kfs) { p in
                    if p - lastP >= 0.05 || p >= 1 { lastP = p; report("Coloring from \(kfs.count) photos", p) }
                }

                report("Writing PLY", 0.2)
                try MeshExport.writePLY(mesh, to: dir.appendingPathComponent("mesh.ply"))
                report("Writing OBJ", 0.5)
                try MeshExport.writeOBJ(mesh, to: dir.appendingPathComponent("mesh.obj"))
                report("Writing USDZ", 0.8)
                var files = ["mesh.ply", "mesh.obj"]
                if MeshExport.writeUSDZ(mesh, to: dir.appendingPathComponent("mesh.usdz")) { files.append("mesh.usdz") }

                report("Rendering thumbnail", 0.95)
                let scene = SCNScene()
                scene.rootNode.addChildNode(MeshGeometry.node(for: mesh))
                Thumbnailer.write(scene: scene, to: dir.appendingPathComponent("thumbnail.jpg"))

                let (lo, hi) = mesh.bounds
                let ext = hi - lo
                let scan = Scan(id: id, name: ScanStore.defaultName(.mesh), date: Date(), kind: .mesh, room: nil,
                                mesh: MeshStats(vertexCount: mesh.vertexCount, faceCount: mesh.faceCount,
                                                extent: [ext.x, ext.y, ext.z], keyframeCount: kfs.count),
                                files: files)
                DispatchQueue.main.async {
                    do { try store.save(scan); completion(scan) }
                    catch { self?.phase = .failed(error.localizedDescription) }
                }
            } catch {
                DispatchQueue.main.async { self?.phase = .failed(error.localizedDescription) }
            }
        }
    }
}

struct ARViewContainer: UIViewRepresentable {
    let arView: ARView
    func makeUIView(context: Context) -> ARView { arView }
    func updateUIView(_ uiView: ARView, context: Context) {}
}

struct MeshCaptureScreen: View {
    @EnvironmentObject private var store: ScanStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var scanner = MeshScanner()
    private let onSaved: (Scan) -> Void

    init(onSaved: @escaping (Scan) -> Void = { _ in }) { self.onSaved = onSaved }

    var body: some View {
        ZStack {
            ARViewContainer(arView: scanner.arView).ignoresSafeArea()

            VStack(spacing: 10) {
                HStack {
                    Button("Cancel") { scanner.pause(); dismiss() }.buttonStyle(.bordered)
                    Spacer()
                    HStack(spacing: 12) {
                        Label(Fmt.count(scanner.faceCount), systemImage: "triangle")
                        Label("\(scanner.keyframeCount)/\(MeshScanner.maxKeyframes)", systemImage: "camera")
                    }
                    .font(.footnote.monospacedDigit()).padding(8).background(.ultraThinMaterial, in: Capsule())
                }
                if let msg = scanner.trackingMessage {
                    Text(msg).font(.footnote).padding(8).background(.orange.opacity(0.85), in: Capsule())
                }
                Spacer()

                if scanner.measuring {
                    Text(scanner.measurement.map { Fmt.length(Double($0)) } ?? "Tap two points to measure")
                        .font(.headline.monospacedDigit()).padding(10)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                }

                bottomBar
            }
            .padding()
        }
        .onAppear { scanner.start() }
        .onDisappear { scanner.pause() }
        .statusBarHidden()
    }

    @ViewBuilder private var bottomBar: some View {
        switch scanner.phase {
        case .scanning:
            HStack {
                Button { scanner.measuring.toggle() } label: {
                    Image(systemName: "ruler").frame(width: 44, height: 30)
                }
                .buttonStyle(.bordered).tint(scanner.measuring ? Color.yellow : Color.white).controlSize(.large)

                Button { scanner.finish(into: store) { onSaved($0); dismiss() } } label: {
                    Label("Finish", systemImage: "stop.circle.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(.red).controlSize(.large)
            }
        case .processing(let label, let p):
            VStack(alignment: .leading) {
                Text(label).font(.footnote)
                ProgressView(value: p)
            }
            .padding().background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        case .failed(let msg):
            VStack(spacing: 10) {
                Text(msg).font(.footnote).multilineTextAlignment(.center)
                Button("Restart scan") { scanner.start() }.buttonStyle(.borderedProminent)
            }
            .padding().background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
    }
}
