import Foundation
import Vision
import CoreImage
import CoreGraphics

/// Blurs faces in a finished panorama (Vision, on device). Faces near the poles are rare and skipped.
enum FaceBlur {
    @concurrent nonisolated static func blurFaces(in image: CGImage) async -> (image: CGImage, faces: Int) {
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do { try handler.perform([request]) } catch { return (image, 0) }
        let faces = request.results ?? []
        guard !faces.isEmpty else { return (image, 0) }
        let base = CIImage(cgImage: image)
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let blurred = base.clampedToExtent().applyingGaussianBlur(sigma: max(8, w / 300)).cropped(to: base.extent)
        var mask = CIImage(color: .black).cropped(to: base.extent)
        for f in faces {
            // Vision boxes are normalised with origin bottom-left, like Core Image.
            let r = VNImageRectForNormalizedRect(f.boundingBox, Int(w), Int(h)).insetBy(dx: -w * 0.004, dy: -h * 0.008)
            let ellipse = CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": CIVector(x: r.midX, y: r.midY), "inputRadius0": min(r.width, r.height) * 0.45,
                "inputRadius1": max(r.width, r.height) * 0.75, "inputColor0": CIColor.white, "inputColor1": CIColor.black,
            ])?.outputImage?.cropped(to: base.extent)
            if let ellipse { mask = ellipse.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: mask]) }
        }
        let out = blurred.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: base, kCIInputMaskImageKey: mask])
        let ctx = CIContext(options: [.cacheIntermediates: false])
        guard let cg = ctx.createCGImage(out, from: base.extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)) else { return (image, faces.count) }
        return (cg, faces.count)
    }
}
