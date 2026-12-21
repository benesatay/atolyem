import Foundation
import AtolyemKit

extension SliceSettings {
    /// 0,4 mm uç için Studio'nun A1 profillerindeki katman yükseklikleri.
    static let layerChoices: [Double] = [0.08, 0.12, 0.16, 0.20, 0.24, 0.28]
    static let infillChoices: [Int] = [0, 5, 10, 15, 20, 25, 30, 40, 50, 60, 75, 100]

    static func layerTitle(_ value: Double) -> String { String(format: "%.2f mm", value).replacingOccurrences(of: ".", with: ",") }
}

extension SliceSettings.SeamSlope {
    var title: String {
        switch self {
        case .none: "Yok"
        case .external: "Yalnız dış duvar"
        case .all: "Tüm duvarlar"
        }
    }
}

extension SliceSettings.Brim {
    var title: String {
        switch self {
        case .auto: "Otomatik"
        case .outer: "Yalnız dış"
        case .inner: "Yalnız iç"
        case .both: "Dış ve iç"
        case .ears: "Kulakçık"
        case .noBrim: "Yok"
        }
    }
}
