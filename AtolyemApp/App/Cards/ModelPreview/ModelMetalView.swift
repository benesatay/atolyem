import SwiftUI
import MetalKit

/// SwiftUI'da plakanın 3B modeli; fare hareketleri katman önizlemesindekiyle aynıdır.
struct ModelMetalView: NSViewRepresentable {
    let scene: ModelPlateScene?

    func makeNSView(context: Context) -> InteractiveMTKView<ModelRenderer> {
        let view = InteractiveMTKView<ModelRenderer>(frame: .zero, device: nil)
        view.renderer = ModelRenderer()
        view.renderer?.attach(to: view)
        return view
    }

    func updateNSView(_ view: InteractiveMTKView<ModelRenderer>, context: Context) {
        guard let renderer = view.renderer, scene != renderer.scene else { return }
        renderer.show(scene)
        view.needsDisplay = true
    }
}
