import SwiftUI
import MetalKit
import AtolyemKit

/// SwiftUI'da Metal önizleme. Sürükleme döndürür, sağ tuş ya da ⌥ ile sürükleme kaydırır, kaydırma ve kıstırma yaklaştırır.
struct ToolpathMetalView: NSViewRepresentable {
    let scene: ToolpathScene?
    let topLayer: Int
    let onlyTopLayer: Bool
    let hidden: Set<Toolpath.Feature>
    var fitsDrawnLayers = false
    var scrollsPage = false

    func makeNSView(context: Context) -> InteractiveMTKView<ToolpathRenderer> {
        let view = InteractiveMTKView<ToolpathRenderer>(frame: .zero, device: nil)
        view.renderer = ToolpathRenderer()
        view.renderer?.attach(to: view)
        return view
    }

    func updateNSView(_ view: InteractiveMTKView<ToolpathRenderer>, context: Context) {
        view.scrollsPage = scrollsPage
        guard let renderer = view.renderer else { return }
        // Genel bakış süren baskıda sık yeniden çizilir; görünen bir şey değişmedikçe kare çizilmez.
        guard scene != renderer.scene || topLayer != renderer.topLayer || onlyTopLayer != renderer.onlyTopLayer || hidden != renderer.hidden
                || fitsDrawnLayers != renderer.fitsDrawnLayers else { return }
        renderer.show(scene)
        renderer.topLayer = topLayer
        renderer.onlyTopLayer = onlyTopLayer
        renderer.hidden = hidden
        renderer.fitsDrawnLayers = fitsDrawnLayers
        view.needsDisplay = true
    }
}
