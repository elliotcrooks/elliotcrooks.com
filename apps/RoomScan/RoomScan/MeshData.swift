import Foundation
import ARKit
import simd

/// A single world-space triangle mesh merged from all ARMeshAnchors.
/// ARKit world space: meters, Y-up, gravity aligned.
struct MeshData {
    var positions: [SIMD3<Float>] = []
    var normals: [SIMD3<Float>] = []
    var colors: [UInt8] = []          // RGB, 3 bytes per vertex
    var indices: [UInt32] = []

    var vertexCount: Int { positions.count }
    var faceCount: Int { indices.count / 3 }

    var bounds: (min: SIMD3<Float>, max: SIMD3<Float>) {
        guard let first = positions.first else { return (.zero, .zero) }
        return positions.reduce((first, first)) { (simd_min($0.0, $1), simd_max($0.1, $1)) }
    }

    /// Copies vertex/normal/index buffers out of ARKit's Metal buffers into world space.
    static func extract(from anchors: [ARMeshAnchor]) -> MeshData {
        var mesh = MeshData()
        let totalVerts = anchors.reduce(0) { $0 + $1.geometry.vertices.count }
        let totalIdx = anchors.reduce(0) { $0 + $1.geometry.faces.count * 3 }
        mesh.positions.reserveCapacity(totalVerts)
        mesh.normals.reserveCapacity(totalVerts)
        mesh.indices.reserveCapacity(totalIdx)

        for anchor in anchors {
            let g = anchor.geometry
            let t = anchor.transform
            let rot = simd_float3x3(simd_make_float3(t.columns.0), simd_make_float3(t.columns.1), simd_make_float3(t.columns.2))
            let base = UInt32(mesh.positions.count)

            let vs = g.vertices
            let vPtr = UnsafeRawPointer(vs.buffer.contents())
            let ns = g.normals
            let nPtr = UnsafeRawPointer(ns.buffer.contents())

            for i in 0..<vs.count {
                let p = read3(vPtr, vs.offset + vs.stride * i)
                let w = t * SIMD4<Float>(p, 1)
                mesh.positions.append(SIMD3(w.x, w.y, w.z))
                let n = i < ns.count ? read3(nPtr, ns.offset + ns.stride * i) : SIMD3<Float>(0, 1, 0)
                mesh.normals.append(simd_normalize(rot * n))
            }

            let faces = g.faces
            let fPtr = UnsafeRawPointer(faces.buffer.contents())
            let count = faces.count * faces.indexCountPerPrimitive
            if faces.bytesPerIndex == 4 {
                let ip = fPtr.bindMemory(to: UInt32.self, capacity: count)
                for k in 0..<count { mesh.indices.append(base + ip[k]) }
            } else {
                let ip = fPtr.bindMemory(to: UInt16.self, capacity: count)
                for k in 0..<count { mesh.indices.append(base + UInt32(ip[k])) }
            }
        }
        mesh.colors = [UInt8](repeating: 170, count: mesh.positions.count * 3)
        return mesh
    }

    private static func read3(_ ptr: UnsafeRawPointer, _ offset: Int) -> SIMD3<Float> {
        SIMD3(ptr.load(fromByteOffset: offset, as: Float.self),
              ptr.load(fromByteOffset: offset + 4, as: Float.self),
              ptr.load(fromByteOffset: offset + 8, as: Float.self))
    }
}

// MARK: - Keyframes (downsampled RGB + LiDAR depth + pose), used to color the mesh

struct Keyframe {
    let worldToCamera: simd_float4x4
    let cameraPosition: SIMD3<Float>
    let fx: Float, fy: Float, cx: Float, cy: Float    // full-resolution pixel intrinsics
    let imageW: Float, imageH: Float                  // full-resolution image size
    let colorW: Int, colorH: Int
    let rgb: [UInt8]
    let depthW: Int, depthH: Int
    let depth: [Float]                                // meters

    /// Converts ARKit's 420f YCbCr capturedImage to downsampled RGB without touching Core Image,
    /// so pixel layout is guaranteed to match the intrinsics (sensor-native landscape orientation).
    static func make(image: CVPixelBuffer, depthMap: CVPixelBuffer, intrinsics K: simd_float3x3,
                     cameraTransform: simd_float4x4, step: Int = 4) -> Keyframe? {
        guard CVPixelBufferGetPlaneCount(image) >= 2 else { return nil }

        CVPixelBufferLockBaseAddress(image, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let yRaw = CVPixelBufferGetBaseAddressOfPlane(image, 0),
              let cRaw = CVPixelBufferGetBaseAddressOfPlane(image, 1) else { return nil }
        let yW = CVPixelBufferGetWidthOfPlane(image, 0), yH = CVPixelBufferGetHeightOfPlane(image, 0)
        let yStride = CVPixelBufferGetBytesPerRowOfPlane(image, 0)
        let cStride = CVPixelBufferGetBytesPerRowOfPlane(image, 1)
        let yP = yRaw.assumingMemoryBound(to: UInt8.self)
        let cP = cRaw.assumingMemoryBound(to: UInt8.self)

        let w = yW / step, h = yH / step
        var rgb = [UInt8](repeating: 0, count: w * h * 3)
        rgb.withUnsafeMutableBufferPointer { out in
            for row in 0..<h {
                let sy = row * step
                for col in 0..<w {
                    let sx = col * step
                    let Y = Float(yP[sy * yStride + sx])
                    let ci = (sy / 2) * cStride + (sx / 2) * 2
                    let cb = Float(cP[ci]) - 128, cr = Float(cP[ci + 1]) - 128
                    let o = (row * w + col) * 3
                    out[o]     = clamp(Y + 1.402 * cr)
                    out[o + 1] = clamp(Y - 0.344136 * cb - 0.714136 * cr)
                    out[o + 2] = clamp(Y + 1.772 * cb)
                }
            }
        }

        CVPixelBufferLockBaseAddress(depthMap, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(depthMap, .readOnly) }
        guard let dRaw = CVPixelBufferGetBaseAddress(depthMap) else { return nil }
        let dW = CVPixelBufferGetWidth(depthMap), dH = CVPixelBufferGetHeight(depthMap)
        let dStride = CVPixelBufferGetBytesPerRow(depthMap)
        var depth = [Float](repeating: 0, count: dW * dH)
        depth.withUnsafeMutableBufferPointer { out in
            for row in 0..<dH {
                let rowPtr = (dRaw + row * dStride).assumingMemoryBound(to: Float32.self)
                for col in 0..<dW { out[row * dW + col] = rowPtr[col] }
            }
        }

        return Keyframe(worldToCamera: cameraTransform.inverse,
                        cameraPosition: simd_make_float3(cameraTransform.columns.3),
                        fx: K[0][0], fy: K[1][1], cx: K[2][0], cy: K[2][1],
                        imageW: Float(yW), imageH: Float(yH),
                        colorW: w, colorH: h, rgb: rgb, depthW: dW, depthH: dH, depth: depth)
    }

    @inline(__always) private static func clamp(_ v: Float) -> UInt8 { UInt8(max(0, min(255, v))) }
}

// MARK: - Vertex colorization: project each vertex into every keyframe, keep the best visible view

enum Colorizer {
    static func colorize(_ mesh: inout MeshData, keyframes: [Keyframe], progress: @escaping (Double) -> Void) {
        let n = mesh.vertexCount
        guard n > 0, !keyframes.isEmpty else { return }
        let positions = mesh.positions
        let normals = mesh.normals
        var colors = mesh.colors

        let chunks = 64
        let chunkSize = (n + chunks - 1) / chunks
        let lock = NSLock()
        var done = 0

        colors.withUnsafeMutableBufferPointer { out in
            DispatchQueue.concurrentPerform(iterations: chunks) { c in
                let start = c * chunkSize
                let end = min(n, start + chunkSize)
                if start < end {
                    for i in start..<end {
                        if let rgb = sample(positions[i], normals[i], keyframes) {
                            out[i * 3] = rgb.0; out[i * 3 + 1] = rgb.1; out[i * 3 + 2] = rgb.2
                        }
                    }
                }
                lock.lock(); done += 1; progress(Double(done) / Double(chunks)); lock.unlock()
            }
        }
        mesh.colors = colors
    }

    @inline(__always)
    private static func sample(_ p: SIMD3<Float>, _ normal: SIMD3<Float>, _ kfs: [Keyframe]) -> (UInt8, UInt8, UInt8)? {
        var bestScore = Float.greatestFiniteMagnitude
        var best: (UInt8, UInt8, UInt8)?
        let p4 = SIMD4<Float>(p, 1)

        for kf in kfs {
            let pc = kf.worldToCamera * p4
            let z = -pc.z                                   // ARKit camera looks down -Z
            if z < 0.05 { continue }
            let u = kf.fx * pc.x / z + kf.cx
            let v = -kf.fy * pc.y / z + kf.cy               // image v grows downward, camera +Y is up
            if u < 0 || v < 0 || u >= kf.imageW || v >= kf.imageH { continue }

            // Facing check: reject grazing / back-facing views
            let toCam = simd_normalize(kf.cameraPosition - p)
            let facing = simd_dot(normal, toCam)
            if facing < 0.15 { continue }

            // Occlusion check against the LiDAR depth map of that frame
            let du = min(kf.depthW - 1, Int(u * Float(kf.depthW) / kf.imageW))
            let dv = min(kf.depthH - 1, Int(v * Float(kf.depthH) / kf.imageH))
            let d = kf.depth[dv * kf.depthW + du]
            if d > 0, abs(d - z) > 0.04 + 0.03 * z { continue }

            // Prefer close, frontal, centered views (less blur / distortion)
            let nx = u / kf.imageW - 0.5, ny = v / kf.imageH - 0.5
            let score = z / facing * (1 + 1.5 * (nx * nx + ny * ny))
            if score < bestScore {
                bestScore = score
                let cu = min(kf.colorW - 1, Int(u * Float(kf.colorW) / kf.imageW))
                let cv = min(kf.colorH - 1, Int(v * Float(kf.colorH) / kf.imageH))
                let o = (cv * kf.colorW + cu) * 3
                best = (kf.rgb[o], kf.rgb[o + 1], kf.rgb[o + 2])
            }
        }
        return best
    }
}
