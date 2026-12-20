import Foundation
import ARKit
import RoomPlan

// MARK: - Model

enum ScanKind: String, Codable, Identifiable {
    case room   // RoomPlan: parametric walls / doors / windows / furniture
    case mesh   // Raw LiDAR scene-reconstruction mesh, colored from camera frames

    var id: String { rawValue }
    var title: String { self == .room ? "Room" : "Mesh" }
    var symbol: String { self == .room ? "square.split.bottomrightquarter" : "cube.transparent" }
}

struct RoomStats: Codable, Hashable {
    var floorArea: Double        // m²
    var ceilingHeight: Double?   // m
    var footprint: [Double]?     // [width, length] of floor bounding box, m
    var wallCount: Int
    var doorCount: Int
    var windowCount: Int
    var openingCount: Int
    var objectCount: Int
    var objects: [String: Int]?  // category -> count
}

struct MeshStats: Codable, Hashable {
    var vertexCount: Int
    var faceCount: Int
    var extent: [Float]          // x, y, z in meters
    var keyframeCount: Int
}

struct Scan: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var date: Date
    var kind: ScanKind
    var room: RoomStats?
    var mesh: MeshStats?
    var files: [String]          // exported files inside the scan folder
}

// MARK: - Persistence (Documents/Scans/<uuid>/scan.json — visible in the Files app)

final class ScanStore: ObservableObject {
    @Published private(set) var scans: [Scan] = []
    let root: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        root = docs.appendingPathComponent("Scans", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        reload()
    }

    func folder(for id: UUID) -> URL { root.appendingPathComponent(id.uuidString, isDirectory: true) }
    func fileURL(_ scan: Scan, _ name: String) -> URL { folder(for: scan.id).appendingPathComponent(name) }
    func thumbnailURL(_ scan: Scan) -> URL { fileURL(scan, "thumbnail.jpg") }
    func scan(id: UUID) -> Scan? { scans.first { $0.id == id } }

    func reload() {
        let dirs = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        scans = dirs.compactMap { dir in
            guard let data = try? Data(contentsOf: dir.appendingPathComponent("scan.json")) else { return nil }
            return try? dec.decode(Scan.self, from: data)
        }.sorted { $0.date > $1.date }
    }

    func save(_ scan: Scan) throws {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        let dir = folder(for: scan.id)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try enc.encode(scan).write(to: dir.appendingPathComponent("scan.json"), options: .atomic)
        reload()
    }

    func rename(_ scan: Scan, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var s = scan
        s.name = trimmed
        try? save(s)
    }

    func delete(_ scan: Scan) {
        try? FileManager.default.removeItem(at: folder(for: scan.id))
        reload()
    }

    static func defaultName(_ kind: ScanKind) -> String {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return "\(kind.title) · \(f.string(from: Date()))"
    }
}

// MARK: - Device support

enum Capabilities {
    static var hasLiDAR: Bool { ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) }
    static var supportsRoomPlan: Bool { RoomCaptureSession.isSupported }
}

// MARK: - Formatting (metric + imperial side by side)

enum Fmt {
    static func length(_ m: Double) -> String {
        let totalInches = m * 39.3701
        var ft = Int(totalInches / 12)
        var inch = Int((totalInches - Double(ft) * 12).rounded())
        if inch == 12 { ft += 1; inch = 0 }
        return String(format: "%.2f m · %d′ %d″", m, ft, inch)
    }

    static func area(_ m2: Double) -> String {
        String(format: "%.1f m² · %.0f ft²", m2, m2 * 10.7639)
    }

    static func count(_ n: Int) -> String {
        n >= 1_000_000 ? String(format: "%.1fM", Double(n) / 1e6)
            : n >= 1_000 ? String(format: "%.0fk", Double(n) / 1e3) : "\(n)"
    }

    static func fileSize(_ url: URL) -> String {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}
