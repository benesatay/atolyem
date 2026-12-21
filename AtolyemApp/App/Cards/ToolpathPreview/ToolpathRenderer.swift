import MetalKit
import AtolyemKit

/// Plaka yolunu Metal ile çizer: ekranda yalnız görünüm değişince (`MTKView` bekletilir), ajan için ekran dışında tek kare.
/// Teknik seçim: docs/memory-bank/plate-previews.md.
@MainActor final class ToolpathRenderer: NSObject, MTKViewDelegate, CameraControlled {
    /// `ToolpathShaders` `ToolpathUniforms` ile aynı düzen.
    private struct Uniforms {
        var viewProjection: simd_float4x4
        var eye: SIMD3<Float>
        var unit: Float
        var origin: Float
        var hiddenFeatures: UInt32
        var pad0: Float = 0
        var pad1: Float = 0
    }

    private struct LayerUniforms {
        var z: Float
        var height: Float
        var shade: Float
        var pad: Float = 0
    }

    static let sampleCount = 4
    static let colorFormat = MTLPixelFormat.bgra8Unorm
    static let depthFormat = MTLPixelFormat.depth32Float
    static let background = MTLClearColor(red: 0.17, green: 0.17, blue: 0.18, alpha: 1)
    /// A1 tablası 256 × 256 mm.
    static let bedSize: Float = 256

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let ribbon: MTLRenderPipelineState
    private let bed: MTLRenderPipelineState
    private let depth: MTLDepthStencilState
    private let bedVertices: MTLBuffer
    private var points: MTLBuffer?
    private(set) var scene: ToolpathScene?
    var camera = ToolpathCamera(fitting: [0, 0, 0], [256, 256, 10])
    /// Süren baskıda kamera basılmış katmanlara oturur; basılmamış üst kısım boş kalmaz.
    var fitsDrawnLayers = false
    /// Son oturtulan kamera ve oturtulduğu kare oranı ile yükseklik; kullanıcı kamerayı oynatmadıysa bunlar değişince yeniden oturtulur.
    private var fitted: ToolpathCamera?
    private var fittedFrame = SIMD2<Float>(0, 0)
    var topLayer = 0
    var onlyTopLayer = false
    var hidden: Set<Toolpath.Feature> = []

    init?(device: MTLDevice? = MTLCreateSystemDefaultDevice()) {
        guard let device, let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: ToolpathShaders.source, options: nil) else { return nil }
        self.device = device
        self.queue = queue
        func pipeline(_ vertex: String, _ fragment: String) -> MTLRenderPipelineState? {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: vertex)
            descriptor.fragmentFunction = library.makeFunction(name: fragment)
            descriptor.colorAttachments[0].pixelFormat = Self.colorFormat
            descriptor.depthAttachmentPixelFormat = Self.depthFormat
            descriptor.rasterSampleCount = Self.sampleCount
            return try? device.makeRenderPipelineState(descriptor: descriptor)
        }
        let stencil = MTLDepthStencilDescriptor()
        stencil.depthCompareFunction = .lessEqual
        stencil.isDepthWriteEnabled = true
        let size = Self.bedSize
        let corners: [SIMD4<Float>] = [[0, 0, -0.01, 1], [size, 0, -0.01, 1], [0, size, -0.01, 1], [size, 0, -0.01, 1], [size, size, -0.01, 1], [0, size, -0.01, 1]]
        guard let ribbon = pipeline("toolpathVertex", "toolpathFragment"), let bed = pipeline("bedVertex", "bedFragment"),
              let depth = device.makeDepthStencilState(descriptor: stencil),
              let bedVertices = device.makeBuffer(bytes: corners, length: corners.count * MemoryLayout<SIMD4<Float>>.stride) else { return nil }
        self.ribbon = ribbon; self.bed = bed; self.depth = depth; self.bedVertices = bedVertices
        super.init()
        assert(MemoryLayout<Toolpath.Point>.stride == 6 && MemoryLayout<Uniforms>.stride == 112)
    }

    func attach(to view: MTKView) {
        view.device = device
        view.colorPixelFormat = Self.colorFormat
        view.depthStencilPixelFormat = Self.depthFormat
        view.sampleCount = Self.sampleCount
        view.clearColor = Self.background
        view.isPaused = true
        view.enableSetNeedsDisplay = true
        view.delegate = self
    }

    /// Yeni yol gelince tampon bir kez kurulur ve kamera basılan alana oturur.
    func show(_ scene: ToolpathScene?) {
        guard scene != self.scene else { return }
        self.scene = scene
        points = scene.flatMap { scene in
            scene.toolpath.points.withUnsafeBytes { bytes in
                bytes.baseAddress.flatMap { device.makeBuffer(bytes: $0, length: bytes.count, options: .storageModeShared) }
            }
        }
        fitted = nil
        fittedFrame = [0, 0]
    }

    /// SwiftUI boyut değişikliğinde kareyi istemez; kamera yeni orana burada yeniden çizilir.
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { view.needsDisplay = true }

    /// Oran ancak çizimde bilinir; sahne yeni geldiyse ya da kamera oturtulduğu gibi duruyorsa bu orana yeniden oturtulur.
    private func fitIfNeeded(aspect: Float) {
        guard let scene, fitted == nil || fitted == camera else { return }
        let layers = scene.toolpath.layers
        let top = fitsDrawnLayers && !layers.isEmpty ? layers[min(max(topLayer, 0), layers.count - 1)].z : scene.maximum.z
        guard SIMD2(aspect, top) != fittedFrame else { return }
        camera = ToolpathCamera(fitting: scene.minimum, [scene.maximum.x, scene.maximum.y, top], aspect: aspect)
        fitted = camera
        fittedFrame = [aspect, top]
    }

    func draw(in view: MTKView) {
        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable, let commands = queue.makeCommandBuffer() else { return }
        encode(commands, pass: pass, size: view.drawableSize)
        commands.present(drawable)
        commands.commit()
    }

    /// Ekran dışında tek kare; ajanın `preview_toolpath` görüntüsü.
    func image(width: Int, height: Int) -> CGImage? {
        MetalSnapshot.image(device: device, queue: queue, width: width, height: height) { encode($0, pass: $1, size: CGSize(width: width, height: height)) }
    }

    private func encode(_ commands: MTLCommandBuffer, pass: MTLRenderPassDescriptor, size: CGSize) {
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        let aspect = Float(size.width / max(size.height, 1))
        fitIfNeeded(aspect: aspect)
        var uniforms = Uniforms(viewProjection: camera.viewProjection(aspect: aspect), eye: camera.eye,
                                unit: Toolpath.unit, origin: Toolpath.origin,
                                hiddenFeatures: hidden.reduce(0) { $0 | (1 << UInt32($1.rawValue)) })
        encoder.setDepthStencilState(depth)
        encoder.setRenderPipelineState(bed)
        encoder.setVertexBuffer(bedVertices, offset: 0, index: 0)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        var bedColor = SIMD4<Float>(0.32, 0.32, 0.34, 1)
        encoder.setVertexBytes(&bedColor, length: MemoryLayout<SIMD4<Float>>.stride, index: 2)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
        if let scene, let points, !scene.toolpath.layers.isEmpty {
            encoder.setRenderPipelineState(ribbon)
            encoder.setVertexBuffer(points, offset: 0, index: 0)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
            ToolpathPalette.table.withUnsafeBytes { encoder.setVertexBytes($0.baseAddress!, length: $0.count, index: 3) }
            let layers = scene.toolpath.layers
            let top = min(max(topLayer, 0), layers.count - 1)
            for index in (onlyTopLayer ? top : 0)...top where layers[index].points.count > 1 {
                let layer = layers[index]
                // Altta kalan katmanlar biraz koyulaşır; incelenen katman öne çıkar.
                var values = LayerUniforms(z: layer.z, height: layer.height, shade: index == top || top == layers.count - 1 ? 1 : 0.7)
                encoder.setVertexBytes(&values, length: MemoryLayout<LayerUniforms>.stride, index: 2)
                encoder.drawPrimitives(type: .triangle, vertexStart: (layer.points.lowerBound + 1) * 6, vertexCount: (layer.points.count - 1) * 6)
            }
        }
        encoder.endEncoding()
    }
}
