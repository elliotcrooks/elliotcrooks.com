import Foundation
import SceneKit
import UIKit
import simd

/// PLY (binary, vertex colors + normals): MeshLab, CloudCompare, Blender, Meshroom.
/// OBJ (vertex colors via the common `v x y z r g b` extension): Blender, SketchUp, Rhino, Unity.
/// USDZ (via SceneKit): AR Quick Look, Reality Composer, macOS Preview.
enum MeshExport {
    // Fixed binary layout the reader below relies on:
    // vertex = 3×float pos + 3×float normal + 3×uchar rgb = 27 bytes; face = uchar(3) + 3×uint32 = 13 bytes
    static func writePLY(_ m: MeshData, to url: URL) throws {
        let header = """
        ply
        format binary_little_endian 1.0
        comment RoomScan LiDAR mesh (meters, Y-up)
        element vertex \(m.vertexCount)
        property float x
        property float y
        property float z
        property float nx
        property float ny
        property float nz
        property uchar red
        property uchar green
        property uchar blue
        element face \(m.faceCount)
        property list uchar uint vertex_indices
        end_header

        """
        var data = Data(header.utf8)
        data.reserveCapacity(data.count + m.vertexCount * 27 + m.faceCount * 13)

        var buf = [UInt8](repeating: 0, count: 27)
        for i in 0..<m.vertexCount {
            let p = m.positions[i], n = m.normals[i]
            buf.withUnsafeMutableBytes { raw in
                raw.storeBytes(of: p.x.bitPattern.littleEndian, toByteOffset: 0, as: UInt32.self)
                raw.storeBytes(of: p.y.bitPattern.littleEndian, toByteOffset: 4, as: UInt32.self)
                raw.storeBytes(of: p.z.bitPattern.littleEndian, toByteOffset: 8, as: UInt32.self)
                raw.storeBytes(of: n.x.bitPattern.littleEndian, toByteOffset: 12, as: UInt32.self)
                raw.storeBytes(of: n.y.bitPattern.littleEndian, toByteOffset: 16, as: UInt32.self)
                raw.storeBytes(of: n.z.bitPattern.littleEndian, toByteOffset: 20, as: UInt32.self)
            }
            buf[24] = m.colors[i * 3]; buf[25] = m.colors[i * 3 + 1]; buf[26] = m.colors[i * 3 + 2]
            data.append(contentsOf: buf)
        }

        var fbuf = [UInt8](repeating: 0, count: 13)
        fbuf[0] = 3
        for f in 0..<m.faceCount {
            fbuf.withUnsafeMutableBytes { raw in
                for k in 0..<3 {
                    raw.storeBytes(of: m.indices[f * 3 + k].littleEndian, toByteOffset: 1 + k * 4, as: UInt32.self)
                }
            }
            data.append(contentsOf: fbuf)
        }
        try data.write(to: url, options: .atomic)
    }

    static func readPLY(_ url: URL) throws -> MeshData {
        let data = try Data(contentsOf: url)
        let marker = Data("end_header\n".utf8)
        guard let r = data.range(of: marker),
              let header = String(data: data[..<r.lowerBound], encoding: .utf8) else {
            throw NSError(domain: "PLY", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid PLY header"])
        }
        var nv = 0, nf = 0
        for line in header.split(separator: "\n") {
            let parts = line.split(separator: " ")
            if parts.count == 3, parts[0] == "element" {
                if parts[1] == "vertex" { nv = Int(parts[2]) ?? 0 }
                if parts[1] == "face" { nf = Int(parts[2]) ?? 0 }
            }
        }
        var m = MeshData()
        m.positions.reserveCapacity(nv); m.normals.reserveCapacity(nv)
        m.colors.reserveCapacity(nv * 3); m.indices.reserveCapacity(nf * 3)

        try data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            var o = r.upperBound - data.startIndex
            guard raw.count >= o + nv * 27 + nf * 13 else {
                throw NSError(domain: "PLY", code: 2, userInfo: [NSLocalizedDescriptionKey: "Truncated PLY"])
            }
            func f(_ off: Int) -> Float { Float(bitPattern: UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: off, as: UInt32.self))) }
            for _ in 0..<nv {
                m.positions.append(SIMD3(f(o), f(o + 4), f(o + 8)))
                m.normals.append(SIMD3(f(o + 12), f(o + 16), f(o + 20)))
                m.colors.append(raw[o + 24]); m.colors.append(raw[o + 25]); m.colors.append(raw[o + 26])
                o += 27
            }
            for _ in 0..<nf {
                for k in 0..<3 {
                    m.indices.append(UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: o + 1 + k * 4, as: UInt32.self)))
                }
                o += 13
            }
        }
        return m
    }

    static func writeOBJ(_ m: MeshData, to url: URL) throws {
        var s = "# RoomScan LiDAR mesh (meters, Y-up). Vertex colors: v x y z r g b\n"
        s.reserveCapacity(m.vertexCount * 80 + m.faceCount * 40)
        for i in 0..<m.vertexCount {
            let p = m.positions[i]
            let r = Float(m.colors[i * 3]) / 255, g = Float(m.colors[i * 3 + 1]) / 255, b = Float(m.colors[i * 3 + 2]) / 255
            s += "v \(p.x) \(p.y) \(p.z) \(r) \(g) \(b)\n"
        }
        for n in m.normals { s += "vn \(n.x) \(n.y) \(n.z)\n" }
        for f in 0..<m.faceCount {
            let a = m.indices[f * 3] + 1, b = m.indices[f * 3 + 1] + 1, c = m.indices[f * 3 + 2] + 1
            s += "f \(a)//\(a) \(b)//\(b) \(c)//\(c)\n"
        }
        try s.write(to: url, atomically: true, encoding: .utf8)
    }

    static func writeUSDZ(_ m: MeshData, to url: URL) -> Bool {
        let scene = SCNScene()
        scene.rootNode.addChildNode(MeshGeometry.node(for: m))
        return scene.write(to: url, options: nil, delegate: nil, progressHandler: nil)
    }
}

// MARK: - SceneKit geometry from MeshData

enum MeshGeometry {
    static func node(for m: MeshData) -> SCNNode {
        let n = m.vertexCount
        let vData = m.positions.withUnsafeBufferPointer { Data(buffer: $0) }
        let nData = m.normals.withUnsafeBufferPointer { Data(buffer: $0) }
        var rgba = [SIMD4<Float>](repeating: .one, count: n)
        for i in 0..<n {
            rgba[i] = SIMD4(Float(m.colors[i * 3]) / 255, Float(m.colors[i * 3 + 1]) / 255, Float(m.colors[i * 3 + 2]) / 255, 1)
        }
        let cData = rgba.withUnsafeBufferPointer { Data(buffer: $0) }
        let stride3 = MemoryLayout<SIMD3<Float>>.stride   // 16, SIMD3 is padded
        let stride4 = MemoryLayout<SIMD4<Float>>.stride

        let sources = [
            SCNGeometrySource(data: vData, semantic: .vertex, vectorCount: n, usesFloatComponents: true,
                              componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: stride3),
            SCNGeometrySource(data: nData, semantic: .normal, vectorCount: n, usesFloatComponents: true,
                              componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: stride3),
            SCNGeometrySource(data: cData, semantic: .color, vectorCount: n, usesFloatComponents: true,
                              componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: stride4),
        ]
        let iData = m.indices.withUnsafeBufferPointer { Data(buffer: $0) }
        let element = SCNGeometryElement(data: iData, primitiveType: .triangles,
                                         primitiveCount: m.faceCount, bytesPerIndex: 4)
        let geo = SCNGeometry(sources: sources, elements: [element])
        let mat = SCNMaterial()
        mat.lightingModel = .constant          // colors are baked from photos: render unlit, like Polycam
        mat.diffuse.contents = UIColor.white
        mat.isDoubleSided = true
        geo.materials = [mat]
        let node = SCNNode(geometry: geo)
        node.name = "scan-mesh"
        return node
    }
}

// MARK: - Scene loading + thumbnails

enum SCNSceneLoader {
    static func roomScene(_ usdz: URL) throws -> SCNScene { try SCNScene(url: usdz, options: nil) }

    static func scene(for scan: Scan, in folder: URL) throws -> SCNScene {
        switch scan.kind {
        case .room:
            return try roomScene(folder.appendingPathComponent("room.usdz"))
        case .mesh:
            let mesh = try MeshExport.readPLY(folder.appendingPathComponent("mesh.ply"))
            let scene = SCNScene()
            scene.rootNode.addChildNode(MeshGeometry.node(for: mesh))
            return scene
        }
    }
}

enum Thumbnailer {
    static func bounds(of scene: SCNScene) -> (center: SCNVector3, radius: Float) {
        var (lo, hi) = scene.rootNode.boundingBox
        if lo.x > hi.x { lo = SCNVector3Zero; hi = SCNVector3(1, 1, 1) }
        let c = SCNVector3((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, (lo.z + hi.z) / 2)
        let r = simd_length(SIMD3<Float>(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z)) / 2
        return (c, max(r, 0.25))
    }

    /// 3/4 bird's-eye camera that frames the whole scan.
    static func frameCamera(for scene: SCNScene) -> SCNNode {
        let (c, r) = bounds(of: scene)
        let cam = SCNCamera()
        cam.fieldOfView = 50
        cam.zNear = 0.01
        cam.zFar = Double(r * 20)
        let node = SCNNode()
        node.name = "framing-camera"
        node.camera = cam
        let dist = r / tan(25 * .pi / 180) * 1.05
        node.position = SCNVector3(c.x + dist * 0.35, c.y + dist * 0.75, c.z + dist * 0.55)
        node.look(at: c)
        return node
    }

    static func write(scene: SCNScene, to url: URL, size: CGSize = CGSize(width: 480, height: 480)) {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let renderer = SCNRenderer(device: device, options: nil)
        scene.background.contents = UIColor(white: 0.08, alpha: 1)
        let cam = frameCamera(for: scene)
        scene.rootNode.addChildNode(cam)
        renderer.scene = scene
        renderer.pointOfView = cam
        renderer.autoenablesDefaultLighting = true
        let image = renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
        cam.removeFromParentNode()
        try? image.jpegData(compressionQuality: 0.85)?.write(to: url, options: .atomic)
    }
}
