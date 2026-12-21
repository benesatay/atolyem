import simd

/// Önizlemenin yörünge kamerası: hedef etrafında döner, yaklaşır, kayar. Z yukarıdır (tabla düzlemi XY).
struct ToolpathCamera: Equatable {
    var target: SIMD3<Float>
    var distance: Float
    /// Yatay açı (radyan), +X'ten saat yönü tersine.
    var yaw: Float = -.pi / 3
    /// Tabladan yukarı açı (radyan).
    var pitch: Float = .pi / 4
    static let fieldOfView: Float = 0.6

    /// Kutunun köşeleri bu bakış açısından `aspect` oranlı kareye sığacak kadar yakın, kutunun ortasına bakan kamera.
    init(fitting minimum: SIMD3<Float>, _ maximum: SIMD3<Float>, aspect: Float = 1.5) {
        target = (minimum + maximum) / 2
        distance = 1
        fit(minimum, maximum, aspect: aspect)
    }

    private mutating func fit(_ minimum: SIMD3<Float>, _ maximum: SIMD3<Float>, aspect: Float) {
        let center = (minimum + maximum) / 2
        let (side, up, forward) = axes
        let corners = (0..<8).map { i in SIMD3(i & 1 == 0 ? minimum.x : maximum.x, i & 2 == 0 ? minimum.y : maximum.y, i & 4 == 0 ? minimum.z : maximum.z) - center }
        let xs = corners.map { simd_dot($0, side) }, ys = corners.map { simd_dot($0, up) }
        target = center + side * (xs.min()! + xs.max()!) / 2 + up * (ys.min()! + ys.max()!) / 2
        let tanY = tan(Self.fieldOfView / 2), tanX = tanY * max(aspect, 0.01), margin: Float = 1.06
        distance = corners.map { corner in
            let offset = corner + center - target
            let depth = simd_dot(offset, forward)
            return max(abs(simd_dot(offset, side)) * margin / tanX, abs(simd_dot(offset, up)) * margin / tanY) - depth
        }.max().map { max($0, 20) } ?? 40
    }

    /// Ekranın sağı, yukarısı ve bakış yönü; bakış yönü göze değil hedefe doğrudur.
    private var axes: (side: SIMD3<Float>, up: SIMD3<Float>, forward: SIMD3<Float>) {
        let forward = -SIMD3(cos(pitch) * cos(yaw), cos(pitch) * sin(yaw), sin(pitch))
        let side = simd_normalize(simd_cross(forward, [0, 0, 1]))
        return (side, simd_cross(side, forward), forward)
    }

    var eye: SIMD3<Float> {
        target + distance * SIMD3(cos(pitch) * cos(yaw), cos(pitch) * sin(yaw), sin(pitch))
    }

    mutating func orbit(dx: Float, dy: Float) {
        yaw -= dx * 0.01
        pitch = min(max(pitch + dy * 0.01, -0.1), .pi / 2 - 0.01)
    }

    mutating func zoom(_ factor: Float) {
        distance = min(max(distance * factor, 5), 2000)
    }

    /// Ekranda `dx`, `dy` nokta kaydırma; `height` görünümün nokta yüksekliği.
    mutating func pan(dx: Float, dy: Float, height: Float) {
        let forward = simd_normalize(target - eye)
        let right = simd_normalize(simd_cross(forward, [0, 0, 1]))
        let up = simd_cross(right, forward)
        let scale = 2 * distance * tan(Self.fieldOfView / 2) / max(height, 1)
        target += (-right * dx + up * dy) * scale
    }

    func viewProjection(aspect: Float) -> simd_float4x4 {
        let forward = simd_normalize(target - eye)
        let side = simd_normalize(simd_cross(forward, [0, 0, 1]))
        let up = simd_cross(side, forward)
        let view = simd_float4x4(columns: (SIMD4(side.x, up.x, -forward.x, 0), SIMD4(side.y, up.y, -forward.y, 0),
                                           SIMD4(side.z, up.z, -forward.z, 0),
                                           SIMD4(-simd_dot(side, eye), -simd_dot(up, eye), simd_dot(forward, eye), 1)))
        let near = max(distance / 100, 0.5), far = distance * 4 + 1000
        let y = 1 / tan(Self.fieldOfView / 2), x = y / max(aspect, 0.01), z = far / (near - far)
        let projection = simd_float4x4(columns: (SIMD4(x, 0, 0, 0), SIMD4(0, y, 0, 0), SIMD4(0, 0, z, -1), SIMD4(0, 0, z * near, 0)))
        return projection * view
    }
}
