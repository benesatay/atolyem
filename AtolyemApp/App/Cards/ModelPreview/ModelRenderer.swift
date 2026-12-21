import MetalKit
import AtolyemKit

/// Plakadaki parçaları tablanın üstünde Metal ile çizer; tamponlar plaka değişince bir kez kurulur, kare yalnız görünüm değişince çizilir.
/// Ölçüm ve seçim: docs/memory-bank/model-preview.md.
@MainActor final class ModelRenderer: NSObject, MTKViewDelegate, CameraControlled {
    /// `ModelShaders` `ModelUniforms` ile aynı düzen.
    private struct Uniforms {
        var viewProjection: simd_float4x4
        var eye: SIMD3<Float>
    }

    private struct PartBuffers {
        let vertices: MTLBuffer
        let indices: MTLBuffer
        let indexCount: Int
        let color: SIMD4<Float>
    }

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let mesh: MTLRenderPipelineState
    private let bed: MTLRenderPipelineState
    private let depth: MTLDepthStencilState
    private var parts: [PartBuffers] = []
    private(set) var scene: ModelPlateScene?
    var camera = ToolpathCamera(fitting: [0, 0, 0], [256, 256, 10])
    /// Kullanıcı kamerayı oynatmadıysa kare oranı değişince kamera yeniden oturtulur.
    private var fitted: ToolpathCamera?
    private var fittedAspect: Float = 0

    init?(device: MTLDevice? = MTLCreateSystemDefaultDevice()) {
        guard let device, let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: ModelShaders.source, options: nil) else { return nil }
        func pipeline(_ vertex: String, _ fragment: String) -> MTLRenderPipelineState? {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: vertex)
            descriptor.fragmentFunction = library.makeFunction(name: fragment)
            descriptor.colorAttachments[0].pixelFormat = ToolpathRenderer.colorFormat
            descriptor.depthAttachmentPixelFormat = ToolpathRenderer.depthFormat
            descriptor.rasterSampleCount = ToolpathRenderer.sampleCount
            return try? device.makeRenderPipelineState(descriptor: descriptor)
        }
        let stencil = MTLDepthStencilDescriptor()
        stencil.depthCompareFunction = .lessEqual
        stencil.isDepthWriteEnabled = true
        guard let mesh = pipeline("modelVertex", "modelFragment"), let bed = pipeline("modelBedVertex", "modelBedFragment"),
              let depth = device.makeDepthStencilState(descriptor: stencil) else { return nil }
        self.device = device; self.queue = queue; self.mesh = mesh; self.bed = bed; self.depth = depth
        super.init()
        assert(MemoryLayout<SIMD3<Float>>.stride == 16 && MemoryLayout<Uniforms>.stride == 80)
    }

    func attach(to view: MTKView) {
        view.device = device
        view.colorPixelFormat = ToolpathRenderer.colorFormat
        view.depthStencilPixelFormat = ToolpathRenderer.depthFormat
        view.sampleCount = ToolpathRenderer.sampleCount
        view.clearColor = ToolpathRenderer.background
        view.isPaused = true
        view.enableSetNeedsDisplay = true
        view.delegate = self
    }

    func show(_ scene: ModelPlateScene?) {
        guard scene != self.scene else { return }
        self.scene = scene
        parts = scene.map { scene in
            zip(scene.parts, scene.colors).compactMap { part, color in
                guard !part.indices.isEmpty,
                      let vertices = part.vertices.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }),
                      let indices = part.indices.withUnsafeBytes({ device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) })
                else { return nil }
                return PartBuffers(vertices: vertices, indices: indices, indexCount: part.indices.count, color: color)
            }
        } ?? []
        fitted = nil
        fittedAspect = 0
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { view.needsDisplay = true }

    /// Studio'nun Hazırla görünümü gibi bütün tabla kareye girer.
    private func fitIfNeeded(aspect: Float) {
        guard let scene, fitted == nil || fitted == camera, aspect != fittedAspect else { return }
        camera = ToolpathCamera(fitting: scene.minimum, scene.maximum, aspect: aspect)
        fitted = camera
        fittedAspect = aspect
    }

    func draw(in view: MTKView) {
        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable, let commands = queue.makeCommandBuffer() else { return }
        encode(commands, pass: pass, size: view.drawableSize)
        commands.present(drawable)
        commands.commit()
    }

    func image(width: Int, height: Int) -> CGImage? {
        MetalSnapshot.image(device: device, queue: queue, width: width, height: height) { encode($0, pass: $1, size: CGSize(width: width, height: height)) }
    }

    private func encode(_ commands: MTLCommandBuffer, pass: MTLRenderPassDescriptor, size: CGSize) {
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        defer { encoder.endEncoding() }
        guard let scene else { return }
        let aspect = Float(size.width / max(size.height, 1))
        fitIfNeeded(aspect: aspect)
        var uniforms = Uniforms(viewProjection: camera.viewProjection(aspect: aspect), eye: camera.eye)
        encoder.setDepthStencilState(depth)
        encoder.setRenderPipelineState(bed)
        let (x, y) = (scene.bed.x, scene.bed.y)
        var corners: [SIMD4<Float>] = [[0, 0, -0.01, 1], [x, 0, -0.01, 1], [0, y, -0.01, 1], [x, 0, -0.01, 1], [x, y, -0.01, 1], [0, y, -0.01, 1]]
        encoder.setVertexBytes(&corners, length: corners.count * MemoryLayout<SIMD4<Float>>.stride, index: 0)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
        encoder.setRenderPipelineState(mesh)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        for part in parts {
            var color = part.color
            encoder.setVertexBuffer(part.vertices, offset: 0, index: 0)
            encoder.setFragmentBytes(&color, length: MemoryLayout<SIMD4<Float>>.stride, index: 2)
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: part.indexCount, indexType: .uint32, indexBuffer: part.indices, indexBufferOffset: 0)
        }
    }
}
