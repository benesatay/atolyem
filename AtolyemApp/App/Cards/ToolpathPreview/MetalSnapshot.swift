import MetalKit

/// Önizleme çizicilerinin ekran dışı tek karesi; biçimler ve örnek sayısı `ToolpathRenderer`'ınkilerdir.
enum MetalSnapshot {
    @MainActor static func image(device: MTLDevice, queue: MTLCommandQueue, width: Int, height: Int,
                                 encode: (MTLCommandBuffer, MTLRenderPassDescriptor) -> Void) -> CGImage? {
        func texture(_ format: MTLPixelFormat, multisampled: Bool, usage: MTLTextureUsage, storage: MTLStorageMode) -> MTLTexture? {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: false)
            descriptor.textureType = multisampled ? .type2DMultisample : .type2D
            descriptor.sampleCount = multisampled ? ToolpathRenderer.sampleCount : 1
            descriptor.usage = usage
            descriptor.storageMode = storage
            return device.makeTexture(descriptor: descriptor)
        }
        guard let color = texture(ToolpathRenderer.colorFormat, multisampled: true, usage: .renderTarget, storage: .private),
              let resolved = texture(ToolpathRenderer.colorFormat, multisampled: false, usage: [.renderTarget, .shaderRead], storage: .managed),
              let depthTexture = texture(ToolpathRenderer.depthFormat, multisampled: true, usage: .renderTarget, storage: .private),
              let commands = queue.makeCommandBuffer() else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = color
        pass.colorAttachments[0].resolveTexture = resolved
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = ToolpathRenderer.background
        pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.depthAttachment.texture = depthTexture
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .dontCare
        encode(commands, pass)
        commands.makeBlitCommandEncoder().map { $0.synchronize(resource: resolved); $0.endEncoding() }
        commands.commit()
        commands.waitUntilCompleted()
        let rowBytes = width * 4
        var bytes = [UInt8](repeating: 0, count: rowBytes * height)
        resolved.getBytes(&bytes, bytesPerRow: rowBytes, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: rowBytes, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
