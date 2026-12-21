import Foundation
import ImageIO

/// Sürüm önizlemesini 160 px'e küçültüp bir kez çözer; satır her çizildiğinde yeniden çözülmez.
actor VersionPreviewLoader {
    static let shared = VersionPreviewLoader()
    /// `NSCache` bellek baskısında girdiyi kendisi atar ve aynı satır yeniden okunur; sınır burada sayılır, en eski atılır.
    private let costLimit: Int
    private var cache: [String: CGImage] = [:]
    private var order: [String] = []
    private var cost = 0
    private var inFlight: [String: Task<CGImage?, Never>] = [:]

    init(costLimit: Int = 16 * 1024 * 1024) { self.costLimit = costLimit }

    func preview(key: String, read: @escaping @Sendable () async -> Data?) async -> CGImage? {
        if let image = cache[key] {
            order.removeAll { $0 == key }; order.append(key)
            return image
        }
        if let task = inFlight[key] { return await task.value }
        let task = Task { () -> CGImage? in
            guard let data = await read(), let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 160,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true
            ] as CFDictionary)
        }
        inFlight[key] = task
        let result = await task.value
        inFlight[key] = nil
        if let result { store(result, key: key) }
        return result
    }

    private func store(_ image: CGImage, key: String) {
        guard cache[key] == nil else { return }
        cache[key] = image; order.append(key); cost += Self.cost(image)
        while cost > costLimit, let oldest = order.first {
            order.removeFirst()
            if let removed = cache.removeValue(forKey: oldest) { cost -= Self.cost(removed) }
        }
    }

    private static func cost(_ image: CGImage) -> Int { image.bytesPerRow * image.height }
}
