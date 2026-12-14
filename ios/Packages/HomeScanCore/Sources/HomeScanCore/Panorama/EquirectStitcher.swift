import Foundation

/// Tightly packed RGBA8 image (row-major, 4 bytes per pixel).
public struct RGBAImage: Sendable, Hashable {
    public var width: Int
    public var height: Int
    public var pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(pixels.count == width * height * 4, "RGBAImage: pixel buffer size mismatch")
        self.width = width; self.height = height; self.pixels = pixels
    }
    public init(width: Int, height: Int, fill: (UInt8, UInt8, UInt8) = (0, 0, 0)) {
        self.width = width; self.height = height
        var p = [UInt8](repeating: 255, count: width * height * 4)
        for i in 0..<(width * height) { p[i * 4] = fill.0; p[i * 4 + 1] = fill.1; p[i * 4 + 2] = fill.2 }
        pixels = p
    }
}

/// One captured frame: pixels plus the camera (intrinsics scaled to the pixels, world-from-camera rotation).
public struct StitchFrame: Sendable {
    public var image: RGBAImage
    public var camera: PinholeCamera
    public init(image: RGBAImage, camera: PinholeCamera) { self.image = image; self.camera = camera }
}

public struct StitchResult: Sendable {
    public var image: RGBAImage
    /// Covered latitude range in degrees (rows with real data, before pole fill).
    public var coverageMinLat: Double
    public var coverageMaxLat: Double
    /// Per-frame gains applied (after clamping).
    public var gains: [Double]
}

/// Equirectangular stitcher. Translation is ignored (drift is guarded to < 10 cm during capture).
/// Per output pixel: world ray → candidate frames (forward·ray > cos(half-diagonal FOV)) → project, bilinear sample,
/// weight by smoothstep of the distance to the frame edge → normalise. Then pole fill.
public enum EquirectStitcher {
    public static let gainRange = 0.8...1.25

    public static func stitch(frames: [StitchFrame], width: Int = 4096, height: Int = 2048, featherFraction: Double = 0.12,
                              bands: Int = 16, progress: (@Sendable (Double) -> Void)? = nil) async -> StitchResult {
        let gains = gainCompensation(frames: frames)
        let prepared = frames.enumerated().map { i, f in Prepared(frame: f, gain: gains[i]) }
        let bandCount = max(1, min(bands, height))
        let rowsPerBand = (height + bandCount - 1) / bandCount
        var out = [UInt8](repeating: 0, count: width * height * 4)
        var covered = [Bool](repeating: false, count: width * height)
        let done = Counter()

        await withTaskGroup(of: (Int, [UInt8], [Bool]).self) { group in
            for b in 0..<bandCount {
                let y0 = b * rowsPerBand, y1 = min(height, y0 + rowsPerBand)
                guard y0 < y1 else { continue }
                group.addTask {
                    let r = renderBand(prepared: prepared, width: width, height: height, y0: y0, y1: y1, feather: featherFraction)
                    return (y0, r.0, r.1)
                }
            }
            for await (y0, px, cov) in group {
                out.replaceSubrange((y0 * width * 4)..<(y0 * width * 4 + px.count), with: px)
                covered.replaceSubrange((y0 * width)..<(y0 * width + cov.count), with: cov)
                let n = await done.increment()
                progress?(Double(n) / Double(bandCount) * 0.9)
            }
        }

        let (minLat, maxLat) = fillPoles(&out, covered: covered, width: width, height: height)
        progress?(1)
        return StitchResult(image: RGBAImage(width: width, height: height, pixels: out), coverageMinLat: minLat, coverageMaxLat: maxLat, gains: gains)
    }

    struct Prepared: Sendable {
        let frame: StitchFrame
        let gain: Double
        let forward: Vec3
        let cosLimit: Double
        let inv: Quat
        init(frame: StitchFrame, gain: Double) {
            self.frame = frame; self.gain = gain
            forward = frame.camera.forward
            cosLimit = cos(min(frame.camera.halfDiagonalFOV, .pi / 2 - 0.01))
            inv = frame.camera.rotation.conjugate
        }
    }

    actor Counter {
        var n = 0
        func increment() -> Int { n += 1; return n }
    }

    /// Renders rows [y0, y1). Pure function of immutable inputs; one output slice per task.
    static func renderBand(prepared: [Prepared], width: Int, height: Int, y0: Int, y1: Int, feather: Double) -> ([UInt8], [Bool]) {
        let rows = y1 - y0
        var px = [UInt8](repeating: 0, count: rows * width * 4)
        var cov = [Bool](repeating: false, count: rows * width)
        px.withUnsafeMutableBufferPointer { outBuf in
            cov.withUnsafeMutableBufferPointer { covBuf in
                for y in y0..<y1 {
                    for x in 0..<width {
                        let d = EquirectProjection.direction(u: Double(x) + 0.5, v: Double(y) + 0.5, width: width, height: height)
                        var r = 0.0, g = 0.0, b = 0.0, wsum = 0.0
                        for p in prepared {
                            if d.dot(p.forward) <= p.cosLimit { continue }
                            let c = p.inv.rotate(d)
                            if c.z >= -1e-9 { continue }
                            let cam = p.frame.camera
                            let u = cam.cx + cam.fx * (c.x / -c.z), v = cam.cy - cam.fy * (c.y / -c.z)
                            let W = Double(p.frame.image.width), H = Double(p.frame.image.height)
                            if u < 0 || v < 0 || u > W - 1 || v > H - 1 { continue }
                            let edge = min(min(u, W - 1 - u), min(v, H - 1 - v))
                            let w = smoothstep(0, feather * min(W, H), edge)
                            if w <= 1e-6 { continue }
                            let s = bilinear(p.frame.image, u, v)
                            r += s.0 * p.gain * w; g += s.1 * p.gain * w; b += s.2 * p.gain * w; wsum += w
                        }
                        let o = ((y - y0) * width + x)
                        if wsum > 0 {
                            outBuf[o * 4] = UInt8(clamp(r / wsum, 0, 255).rounded())
                            outBuf[o * 4 + 1] = UInt8(clamp(g / wsum, 0, 255).rounded())
                            outBuf[o * 4 + 2] = UInt8(clamp(b / wsum, 0, 255).rounded())
                            covBuf[o] = true
                        }
                        outBuf[o * 4 + 3] = 255
                    }
                }
            }
        }
        return (px, cov)
    }

    @inline(__always)
    static func bilinear(_ img: RGBAImage, _ u: Double, _ v: Double) -> (Double, Double, Double) {
        let x0 = Int(u), y0 = Int(v)
        let x1 = min(x0 + 1, img.width - 1), y1 = min(y0 + 1, img.height - 1)
        let fx = u - Double(x0), fy = v - Double(y0)
        return img.pixels.withUnsafeBufferPointer { p in
            func at(_ x: Int, _ y: Int, _ c: Int) -> Double { Double(p[(y * img.width + x) * 4 + c]) }
            func mix(_ c: Int) -> Double {
                let top = at(x0, y0, c) * (1 - fx) + at(x1, y0, c) * fx
                let bot = at(x0, y1, c) * (1 - fx) + at(x1, y1, c) * fx
                return top * (1 - fy) + bot * fy
            }
            return (mix(0), mix(1), mix(2))
        }
    }

    // MARK: Gain compensation

    /// Least squares on overlap luminance (Brown & Lowe style): minimise Σ(gᵢIᵢ − gⱼIⱼ)² + λΣ(gᵢ − 1)², clamped to 0.8–1.25.
    public static func gainCompensation(frames: [StitchFrame], samples: Int = 48, lambda: Double = 0.02) -> [Double] {
        let n = frames.count
        guard n > 1 else { return Array(repeating: 1, count: n) }
        let prepared = frames.map { Prepared(frame: $0, gain: 1) }
        var A = [[Double]](repeating: [Double](repeating: 0, count: n), count: n)
        var bv = [Double](repeating: 0, count: n)
        var pairs = 0
        for j in 0..<samples {
            for i in 0..<(samples * 2) {
                let d = EquirectProjection.direction(u: Double(i) + 0.5, v: Double(j) + 0.5, width: samples * 2, height: samples)
                var hits: [(Int, Double)] = []
                for (k, p) in prepared.enumerated() {
                    guard d.dot(p.forward) > p.cosLimit, let uv = p.frame.camera.project(d) else { continue }
                    let W = Double(p.frame.image.width), H = Double(p.frame.image.height)
                    guard uv.u >= 1, uv.v >= 1, uv.u < W - 2, uv.v < H - 2 else { continue }
                    let s = bilinear(p.frame.image, uv.u, uv.v)
                    hits.append((k, 0.2126 * s.0 + 0.7152 * s.1 + 0.0722 * s.2))
                }
                guard hits.count > 1 else { continue }
                for a in 0..<hits.count { for b in (a + 1)..<hits.count {
                    let (ia, la) = hits[a], (ib, lb) = hits[b]
                    A[ia][ia] += la * la; A[ib][ib] += lb * lb
                    A[ia][ib] -= la * lb; A[ib][ia] -= la * lb
                    pairs += 1
                } }
            }
        }
        guard pairs > 0 else { return Array(repeating: 1, count: n) }
        // Regularise toward 1 (scaled to the data magnitude).
        let scale = (0..<n).map { A[$0][$0] }.max() ?? 1
        let reg = lambda * max(scale, 1)
        for i in 0..<n { A[i][i] += reg; bv[i] += reg }
        let g = solve(A, bv) ?? Array(repeating: 1, count: n)
        return g.map { clamp($0.isFinite ? $0 : 1, gainRange.lowerBound, gainRange.upperBound) }
    }

    /// Gaussian elimination with partial pivoting.
    static func solve(_ A0: [[Double]], _ b0: [Double]) -> [Double]? {
        var A = A0, b = b0
        let n = b.count
        for c in 0..<n {
            guard let p = (c..<n).max(by: { abs(A[$0][c]) < abs(A[$1][c]) }), abs(A[p][c]) > 1e-12 else { return nil }
            A.swapAt(c, p); b.swapAt(c, p)
            for r in (c + 1)..<n {
                let f = A[r][c] / A[c][c]
                if f == 0 { continue }
                for k in c..<n { A[r][k] -= f * A[c][k] }
                b[r] -= f * b[c]
            }
        }
        var x = [Double](repeating: 0, count: n)
        for r in stride(from: n - 1, through: 0, by: -1) {
            var s = b[r]
            for k in (r + 1)..<n { s -= A[r][k] * x[k] }
            x[r] = s / A[r][r]
        }
        return x
    }

    // MARK: Pole fill

    /// Rows that are mostly uncovered get the mean colour of the nearest covered band, a gentle gradient
    /// toward it and a light horizontal blur; isolated holes in covered rows take the row's mean.
    /// Returns the covered latitude range in degrees.
    static func fillPoles(_ px: inout [UInt8], covered: [Bool], width: Int, height: Int) -> (Double, Double) {
        var rowCovered = [Bool](repeating: false, count: height)
        for y in 0..<height {
            var c = 0
            for x in 0..<width where covered[y * width + x] { c += 1 }
            rowCovered[y] = Double(c) / Double(width) > 0.5
        }
        guard let top = rowCovered.firstIndex(of: true), let bottom = rowCovered.lastIndex(of: true) else { return (0, 0) }
        func bandMean(_ ys: Range<Int>) -> (Double, Double, Double) {
            var r = 0.0, g = 0.0, b = 0.0, n = 0.0
            for y in ys { for x in 0..<width where covered[y * width + x] {
                let o = (y * width + x) * 4
                r += Double(px[o]); g += Double(px[o + 1]); b += Double(px[o + 2]); n += 1
            } }
            return n > 0 ? (r / n, g / n, b / n) : (0, 0, 0)
        }
        let band = max(2, height / 64)
        let topMean = bandMean(top..<min(height, top + band))
        let botMean = bandMean(max(0, bottom - band + 1)..<(bottom + 1))

        func fillRow(_ y: Int, mean: (Double, Double, Double), edgeRow: Int, t: Double) {
            // t: 0 at the covered edge → 1 at the pole. Blend the edge row (per column) into the band mean.
            for x in 0..<width {
                let e = (edgeRow * width + x) * 4, o = (y * width + x) * 4
                let k = smoothstep(0, 1, min(1, t * 3))
                px[o] = UInt8(clamp(Double(px[e]) * (1 - k) + mean.0 * k, 0, 255))
                px[o + 1] = UInt8(clamp(Double(px[e + 1]) * (1 - k) + mean.1 * k, 0, 255))
                px[o + 2] = UInt8(clamp(Double(px[e + 2]) * (1 - k) + mean.2 * k, 0, 255))
                px[o + 3] = 255
            }
        }
        if top > 0 { for y in 0..<top { fillRow(y, mean: topMean, edgeRow: top, t: Double(top - y) / Double(top)) } }
        if bottom < height - 1 { for y in (bottom + 1)..<height { fillRow(y, mean: botMean, edgeRow: bottom, t: Double(y - bottom) / Double(height - 1 - bottom)) } }
        // Holes inside covered rows: nearest covered pixel in the row.
        for y in top...bottom {
            var last: Int?
            for x in 0..<width {
                if covered[y * width + x] { last = x; continue }
                let src = last ?? (0..<width).first(where: { covered[y * width + $0] }) ?? x
                let o = (y * width + x) * 4, s = (y * width + src) * 4
                px[o] = px[s]; px[o + 1] = px[s + 1]; px[o + 2] = px[s + 2]; px[o + 3] = 255
            }
        }
        // Light horizontal blur on filled rows (wraps around the seam).
        func blurRows(_ ys: Range<Int>) {
            guard !ys.isEmpty else { return }
            for y in ys {
                let row = Array(px[(y * width * 4)..<((y + 1) * width * 4)])
                for x in 0..<width {
                    for c in 0..<3 {
                        var s = 0
                        for k in -3...3 { s += Int(row[(((x + k) % width + width) % width) * 4 + c]) }
                        px[(y * width + x) * 4 + c] = UInt8(s / 7)
                    }
                }
            }
        }
        blurRows(0..<top)
        blurRows((bottom + 1)..<height)
        let maxLat = (0.5 - Double(top) / Double(height)) * 180
        let minLat = (0.5 - Double(bottom + 1) / Double(height)) * 180
        return (minLat.rounded(toPlaces: 1), maxLat.rounded(toPlaces: 1))
    }
}
