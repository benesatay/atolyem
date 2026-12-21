import Foundation
@testable import Atolyem
@testable import AtolyemKit

/// Katman önizlemesi testlerinin küçük yolu ve yüklemenin bitmesini bekleme.
@MainActor enum ToolpathSamples {
    nonisolated static func toolpath(layers: Int) -> Toolpath {
        var points: [Toolpath.Point] = [], ranges: [Toolpath.Layer] = []
        for layer in 0..<layers {
            let start = points.count
            points.append(.init(x: 8192, y: 8192, width: 42, feature: Toolpath.Feature.outerWall.rawValue | Toolpath.Point.startFlag))
            points.append(.init(x: 9472, y: 8192, width: 42, feature: (layer == 0 ? Toolpath.Feature.brim : .support).rawValue))
            ranges.append(.init(z: Float(layer + 1) * 0.2, height: 0.2, points: start..<points.count))
        }
        return Toolpath(points: points, layers: ranges, features: layers > 1 ? [.brim, .support, .outerWall] : [.brim])
    }

    static func settle(_ model: ToolpathPreviewViewModel) async {
        for _ in 0..<200 {
            if case .loading = model.state { try? await Task.sleep(nanoseconds: 5_000_000) } else { return }
        }
    }
}
