import MetalKit

/// Fare ve iz dörtgeni hareketlerini kameraya çevirir. Çiziciyi görünüm tutar; `MTKView.delegate` zayıftır.
final class InteractiveMTKView<Renderer: CameraControlled>: MTKView {
    var renderer: Renderer?
    var scrollsPage = false

    override var acceptsFirstResponder: Bool { true }

    private func change(_ body: (inout ToolpathCamera) -> Void) {
        guard let renderer else { return }
        body(&renderer.camera)
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        if event.modifierFlags.contains(.option) || event.modifierFlags.contains(.shift) {
            change { $0.pan(dx: Float(event.deltaX), dy: Float(event.deltaY), height: Float(bounds.height)) }
        } else {
            change { $0.orbit(dx: Float(event.deltaX), dy: Float(event.deltaY)) }
        }
    }

    override func rightMouseDragged(with event: NSEvent) {
        change { $0.pan(dx: Float(event.deltaX), dy: Float(event.deltaY), height: Float(bounds.height)) }
    }

    override func scrollWheel(with event: NSEvent) {
        if scrollsPage, !event.modifierFlags.contains(.option), let scroll = enclosingScrollView {
            scroll.scrollWheel(with: event)
            return
        }
        let delta = Float(event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 8)
        change { $0.zoom(exp(-delta * 0.01)) }
    }

    override func magnify(with event: NSEvent) {
        change { $0.zoom(1 / max(1 + Float(event.magnification), 0.1)) }
    }
}
