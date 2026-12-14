import SwiftUI
import MetalKit
import CoreImage

/// Live camera preview for 360° capture: an MTKView drawing the shared ARSession's latest image.
/// Not a second ARView/RealityView, and no ARFrame is kept — only the pixel buffer for one draw.
struct FramePreviewView: UIViewRepresentable {
    let backend: any RoomCaptureBackend

    func makeCoordinator() -> Renderer { Renderer(backend: backend) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: context.coordinator.device)
        view.framebufferOnly = false
        view.preferredFramesPerSecond = 30
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColor(red: 0.04, green: 0.047, blue: 0.059, alpha: 1)
        view.delegate = context.coordinator
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {}

    final class Renderer: NSObject, MTKViewDelegate {
        let device = MTLCreateSystemDefaultDevice()
        private let queue: MTLCommandQueue?
        private let context: CIContext?
        private weak var backend: (any RoomCaptureBackend)?

        init(backend: any RoomCaptureBackend) {
            self.backend = backend
            queue = device?.makeCommandQueue()
            context = device.map { CIContext(mtlDevice: $0, options: [.cacheIntermediates: false]) }
        }

        nonisolated func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        nonisolated func draw(in view: MTKView) {
            MainActor.assumeIsolated { render(view) }
        }

        private func render(_ view: MTKView) {
            guard let image = backend?.latestPreviewImage(), let drawable = view.currentDrawable,
                  let buffer = queue?.makeCommandBuffer(), let context else { return }
            let size = view.drawableSize
            // Aspect fill.
            let scale = max(size.width / image.extent.width, size.height / image.extent.height)
            var scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            scaled = scaled.transformed(by: CGAffineTransform(translationX: (size.width - scaled.extent.width) / 2 - scaled.extent.minX,
                                                              y: (size.height - scaled.extent.height) / 2 - scaled.extent.minY))
            let dest = CIRenderDestination(width: Int(size.width), height: Int(size.height), pixelFormat: view.colorPixelFormat,
                                           commandBuffer: buffer) { drawable.texture }
            _ = try? context.startTask(toRender: scaled, to: dest)
            buffer.present(drawable)
            buffer.commit()
        }
    }
}
