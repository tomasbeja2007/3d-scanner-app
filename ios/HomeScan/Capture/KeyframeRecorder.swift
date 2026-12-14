import Foundation
import Observation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import HomeScanCore

/// Keeps 3D-capture keyframes during room scans (Nerfstudio layout): a JPEG every 25 cm or 15°,
/// at most 700, plus `frames.json` with poses and intrinsics. Exported as the "3D capture data" zip.
@Observable
final class KeyframeRecorder {
    private(set) var count = 0
    @ObservationIgnored private var selector = KeyframeSelector()
    @ObservationIgnored private var frames: [NerfstudioTransformsWriter.Frame] = []
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var folder: URL?
    @ObservationIgnored private weak var backend: (any RoomCaptureBackend)?
    @ObservationIgnored private(set) var imageSize = (width: 0, height: 0)
    static let maxSide = 1440

    func start(backend: any RoomCaptureBackend, folder: URL) {
        self.backend = backend
        self.folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: folder.appending(path: "frames.json")),
           let saved = try? JSONDecoder().decode([NerfstudioTransformsWriter.Frame].self, from: data) {
            frames = saved
            selector = KeyframeSelector(alreadyKept: saved.count)
            count = saved.count
        }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        persist()
    }

    private func tick() {
        guard let backend, let folder, !selector.isFull, let sample = backend.latestSample(), sample.isTrackingNormal else { return }
        guard selector.consider(cameraToWorld: sample.cameraToWorld) else { return }
        guard let image = backend.latestImage(maxSide: Self.maxSide) else { return }
        let s = Double(image.width) / Double(max(sample.imageWidth, 1))
        let name = String(format: "frame_%05d.jpg", frames.count + 1)
        frames.append(.init(filePath: "images/\(name)", transform: sample.cameraToWorld, timestamp: sample.timestamp,
                            fx: sample.fx * s, fy: sample.fy * s, cx: sample.cx * s, cy: sample.cy * s))
        imageSize = (image.width, image.height)
        count = frames.count
        let url = folder.appending(path: "images", directoryHint: .isDirectory)
        let box = UncheckedBox(value: image)
        Task.detached(priority: .utility) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            if let data = JPEG.encode(box.value, quality: 0.8) { try? data.write(to: url.appending(path: name)) }
        }
        if frames.count % 10 == 0 { persist() }
    }

    private func persist() {
        guard let folder, let data = try? JSONEncoder().encode(frames) else { return }
        try? data.write(to: folder.appending(path: "frames.json"), options: .atomic)
    }

    /// Nerfstudio `transforms.json` for the export zip.
    nonisolated static func transformsJSON(folder: URL) throws -> Data? {
        guard let data = try? Data(contentsOf: folder.appending(path: "frames.json")) else { return nil }
        let frames = try JSONDecoder().decode([NerfstudioTransformsWriter.Frame].self, from: data)
        guard let first = frames.first else { return nil }
        let img = folder.appending(path: first.filePath)
        var w = 1440, h = 1080
        if let src = CGImageSourceCreateWithURL(img as CFURL, nil),
           let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
            w = props[kCGImagePropertyPixelWidth] as? Int ?? w
            h = props[kCGImagePropertyPixelHeight] as? Int ?? h
        }
        return try NerfstudioTransformsWriter.write(frames: frames, width: w, height: h)
    }
}

/// JPEG encoding via ImageIO.
enum JPEG {
    nonisolated static func encode(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }

    nonisolated static func cgImage(from rgba: RGBAImage) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(rgba.pixels) as CFData) else { return nil }
        return CGImage(width: rgba.width, height: rgba.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: rgba.width * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    nonisolated static func rgba(from image: CGImage) -> RGBAImage? {
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let ok = pixels.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? RGBAImage(width: w, height: h, pixels: pixels) : nil
    }

    /// Box-downsamples a JPEG to `width` (export panoramas: 2048×1024, q0.8) and keeps GPano metadata.
    nonisolated static func resizedPano(_ data: Data, width: Int, quality: Double) -> Data? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: width,
                                     kCGImageSourceCreateThumbnailWithTransform: false]
        guard let thumb = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary),
              let jpeg = encode(thumb, quality: quality) else { return nil }
        return (try? GPanoXMP.inject(into: jpeg, width: thumb.width, height: thumb.height)) ?? jpeg
    }
}
