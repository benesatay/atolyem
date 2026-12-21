import SwiftUI
import AtolyemKit

/// Yol türlerinin önizlemedeki rengi ve adı. Renkler Studio'nun Önizleme sekmesindeki varsayılanlara yakındır; kullanıcı iki görüntüyü yan yana tanır.
enum ToolpathPalette {
    static func name(_ feature: Toolpath.Feature) -> String {
        switch feature {
        case .outerWall: "Dış duvar"
        case .innerWall: "İç duvar"
        case .overhangWall: "Sarkan duvar"
        case .floatingShell: "Yüzen dikey kabuk"
        case .sparseInfill: "Seyrek dolgu"
        case .solidInfill: "İç katı dolgu"
        case .topSurface: "Üst yüzey"
        case .bottomSurface: "Alt yüzey"
        case .bridge: "Köprü"
        case .gapInfill: "Boşluk dolgusu"
        case .support: "Destek"
        case .supportInterface: "Destek arayüzü"
        case .supportTransition: "Destek geçişi"
        case .brim: "Brim"
        case .skirt: "Etek"
        case .ironing: "Ütüleme"
        case .primeTower: "Temizleme kulesi"
        case .other: "Diğer"
        }
    }

    /// sRGB, 0…1.
    static func rgb(_ feature: Toolpath.Feature) -> SIMD3<Float> {
        switch feature {
        case .outerWall: [1.00, 0.49, 0.22]
        case .innerWall: [1.00, 0.88, 0.30]
        case .overhangWall: [0.15, 0.30, 1.00]
        case .floatingShell: [0.72, 0.55, 0.30]
        case .sparseInfill: [0.69, 0.19, 0.16]
        case .solidInfill: [0.59, 0.33, 0.80]
        case .topSurface: [0.94, 0.36, 0.36]
        case .bottomSurface: [0.40, 0.66, 1.00]
        case .bridge: [0.30, 0.50, 0.60]
        case .gapInfill: [0.95, 0.95, 0.95]
        case .support: [0.00, 0.85, 0.00]
        case .supportInterface: [0.00, 0.50, 0.05]
        case .supportTransition: [0.00, 0.30, 0.00]
        case .brim: [0.00, 0.53, 0.43]
        case .skirt: [0.00, 0.42, 0.53]
        case .ironing: [0.95, 0.60, 0.80]
        case .primeTower: [0.60, 0.60, 0.60]
        case .other: [0.50, 0.50, 0.50]
        }
    }

    static func color(_ feature: Toolpath.Feature) -> Color {
        let value = rgb(feature)
        return Color(.sRGB, red: Double(value.x), green: Double(value.y), blue: Double(value.z))
    }

    /// Çizicinin renk tablosu; sıra `Feature.rawValue`'dur, 32 girdi.
    static let table: [SIMD4<Float>] = (0..<32).map { index in
        Toolpath.Feature(rawValue: UInt8(index)).map { SIMD4(rgb($0), 1) } ?? SIMD4(0.5, 0.5, 0.5, 1)
    }
}
