import simd
import AtolyemKit

/// Model önizlemesinin çizdiği tek plaka: parçalar, parça başına renk ve tablanın boyu. Yükleme ve plaka değişmedikçe aynı sayılır.
struct ModelPlateScene: Equatable {
    let id: Int
    let plate: Int
    let bed: SIMD2<Float>
    let parts: [ModelScene.Part]
    /// `parts` ile aynı sırada, sRGB 0…1.
    let colors: [SIMD4<Float>]
    /// Parçaları ve tablayı içine alan kutu (mm); kamera buna oturur.
    let minimum: SIMD3<Float>
    let maximum: SIMD3<Float>

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id && lhs.plate == rhs.plate }

    var triangleCount: Int { parts.reduce(0) { $0 + $1.triangleCount } }

    /// Dosyada rengi olmayan yuvalar birbirinden ayırt edilsin diye sırayla verilen renkler.
    static let fallbackColors: [SIMD4<Float>] = [[0.78, 0.78, 0.80, 1], [0.95, 0.62, 0.20, 1], [0.30, 0.60, 0.95, 1], [0.85, 0.30, 0.35, 1]]

    /// Dosyanın bütün plakaları; büyük ağda bütün köşeler tarandığı için ana iş parçacığı dışında çağrılır.
    static func plates(_ scene: ModelScene, id: Int) -> [Int: ModelPlateScene] {
        Dictionary(uniqueKeysWithValues: scene.plates.map { plate in
            let colors = plate.parts.map { part in
                scene.color(slot: part.slot).flatMap(color(hex:)) ?? fallbackColors[(max(part.slot, 1) - 1) % fallbackColors.count]
            }
            var minimum = SIMD3<Float>(0, 0, 0), maximum = SIMD3<Float>(scene.bed.x, scene.bed.y, 1)
            for part in plate.parts {
                for vertex in part.vertices {
                    minimum = simd_min(minimum, vertex)
                    maximum = simd_max(maximum, vertex)
                }
            }
            return (plate.number, ModelPlateScene(id: id, plate: plate.number, bed: scene.bed, parts: plate.parts, colors: colors,
                                                  minimum: minimum, maximum: maximum))
        })
    }

    static func empty(plate: Int, bed: SIMD2<Float>, id: Int) -> ModelPlateScene {
        ModelPlateScene(id: id, plate: plate, bed: bed, parts: [], colors: [], minimum: [0, 0, 0], maximum: [bed.x, bed.y, 1])
    }

    /// Kit'in verdiği `#RRGGBB`.
    static func color(hex: String) -> SIMD4<Float>? {
        let digits = hex.hasPrefix("#") ? hex.dropFirst() : Substring(hex)
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit), let value = UInt32(digits, radix: 16) else { return nil }
        return [Float(value >> 16 & 0xFF) / 255, Float(value >> 8 & 0xFF) / 255, Float(value & 0xFF) / 255, 1]
    }
}
