import AtolyemKit

/// Yüklenen plaka yolu ve basılan alanın sınırları; çizici kamerayı buna oturtur. `id` her yüklemede değişir.
struct ToolpathScene: Equatable {
    let id: Int
    let plate: Int
    let toolpath: Toolpath
    let minimum: SIMD3<Float>
    let maximum: SIMD3<Float>

    init(id: Int, plate: Int, toolpath: Toolpath) {
        self.id = id; self.plate = plate; self.toolpath = toolpath
        var low = SIMD2<UInt16>(.max, .max), high = SIMD2<UInt16>(0, 0)
        for point in toolpath.points {
            low = pointwiseMin(low, SIMD2(point.x, point.y)); high = pointwiseMax(high, SIMD2(point.x, point.y))
        }
        guard low.x <= high.x else {
            minimum = [0, 0, 0]; maximum = [256, 256, 1]
            return
        }
        minimum = [Toolpath.millimetres(low.x), Toolpath.millimetres(low.y), 0]
        maximum = [Toolpath.millimetres(high.x), Toolpath.millimetres(high.y), toolpath.layers.last?.z ?? 1]
    }

    static func == (lhs: ToolpathScene, rhs: ToolpathScene) -> Bool { lhs.id == rhs.id }
}
