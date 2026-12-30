import Foundation
import CryptoKit
import AtolyemKit

struct SupportInterfaceMeasurement: Sendable, Encodable {
    struct Region: Encodable, Sendable {
        let segments: Int
        let minZ: Float?
        let maxZ: Float?
        let sha256: String
    }

    let plate: Int
    let splitZ: Float
    let below: Region
    let atOrAbove: Region

    init(path: String, plate: Int, splitZ: Float) throws {
        let toolpath = try ThreeMF.toolpath(path, plate: plate)
        self.init(plate: plate, splitZ: splitZ, toolpath: toolpath)
    }

    init(plate: Int, splitZ: Float, toolpath: Toolpath) {
        self.plate = plate
        self.splitZ = splitZ
        var lower = Accumulator(), upper = Accumulator()
        for layer in toolpath.layers {
            for index in layer.points.dropFirst() {
                let end = toolpath.points[index]
                guard !end.startsLine, end.kind == .supportInterface else { continue }
                let start = toolpath.points[index - 1]
                if layer.z < splitZ {
                    lower.add(layer, start, end)
                } else {
                    upper.add(layer, start, end)
                }
            }
        }
        below = lower.region
        atOrAbove = upper.region
    }

    private struct Accumulator {
        var count = 0
        var minimum: Float?
        var maximum: Float?
        var hash = SHA256()

        mutating func add(_ layer: Toolpath.Layer, _ start: Toolpath.Point, _ end: Toolpath.Point) {
            count += 1
            minimum = min(minimum ?? layer.z, layer.z)
            maximum = max(maximum ?? layer.z, layer.z)
            let fields = [layer.z.bitPattern, layer.height.bitPattern, UInt32(start.x), UInt32(start.y),
                          UInt32(end.x), UInt32(end.y), UInt32(end.width)]
            fields.withUnsafeBytes { hash.update(bufferPointer: $0) }
        }

        var region: Region {
            Region(segments: count, minZ: minimum, maxZ: maximum,
                   sha256: hash.finalize().map { String(format: "%02x", $0) }.joined())
        }
    }
}
